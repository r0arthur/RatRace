import asyncio
from copy import deepcopy
import json
from types import SimpleNamespace
import pytest
from pydantic import ValidationError
from server.contracts import TeamPose
from server.researchers import Researchers, Researcher
from server.team import Team, RULES
from server.tests.test_researchers import credentials, headers, socket_headers, shared_api, command, ROWS
from server.tests.test_milestone4 import WORLD, SocketSession, action, run
from server.worker import ROOT


class Clock:
    value = 100.0
    def __call__(self): return self.value
    def advance(self, seconds=0.1): self.value += seconds


def pose(team, peer, sequence=1, position=None, **changes):
    data = {"schema_version": "1.0", "kind": "pose", "authority_id": team.authority.authority_id,
            "generation": team.generation, "session_id": peer.session_id, "sequence": sequence,
            "position": position if position is not None else [2.0, 0.2, 23.0], "yaw": 0.5, "view": "immersive", "moving": True}
    data.update(changes)
    return TeamPose.model_validate(data)


def setup_team(tmp_path, monkeypatch):
    path = credentials(tmp_path, monkeypatch)
    directory = Researchers(path)
    clock = Clock()
    authority = SimpleNamespace(authority_id="synthetic-authority", generation=0, available=lambda: True)
    return Team(authority, directory, clock), clock, [row[0] for row in directory.entries]


@pytest.mark.parametrize("field,value", [("sequence", True), ("sequence", 0), ("sequence", 1.5), ("sequence", 2147483648),
    ("position", [True, 0.2, 23]), ("position", [float("nan"), 0, 0]), ("position", [0, float("inf"), 0]),
    ("position", [1, 2]), ("yaw", True), ("yaw", float("nan")), ("yaw", 4), ("moving", 1),
    ("view", "admin"), ("session_id", "invented"), ("generation", -1), ("researcher_id", "researcher-lee"), ("role", "operator")])
def test_pose_contract_rejects_invalid_values_and_identity_claims(tmp_path, monkeypatch, field, value):
    team, _, people = setup_team(tmp_path, monkeypatch)
    peer = team.join(people[2])
    with pytest.raises(ValidationError): pose(team, peer, **{field: value})


def test_presence_slots_replacement_fencing_expiry_and_world_reset(tmp_path, monkeypatch):
    team, clock, people = setup_team(tmp_path, monkeypatch)
    first, viewer = team.join(people[0]), team.join(people[2])
    assert first.slot != viewer.slot and first.position != viewer.position and len(team.peers) == 2
    team.update(viewer, pose(team, viewer))
    prior = deepcopy(team.packet(first)); sequence = team.sequence
    with pytest.raises(ValueError, match="stale_pose"): team.update(viewer, pose(team, viewer))
    assert team.packet(first) == prior and team.sequence == sequence
    with pytest.raises(ValueError, match="rate_limited"): team.update(viewer, pose(team, viewer, 2))
    clock.advance()
    with pytest.raises(ValueError, match="out_of_bounds"): team.update(viewer, pose(team, viewer, 2, [3001, 0, 0]))
    assert team.packet(first) == prior
    replacement = team.join(people[2])
    assert replacement.session_id != viewer.session_id and replacement.position == viewer.position
    assert viewer.queue.get_nowait()["kind"] == "team_replaced" and viewer.queue.empty()
    with pytest.raises(ValueError, match="replaced"): team.update(viewer, pose(team, viewer, 2))
    team.leave(viewer)
    assert team.peers[people[2].id] is replacement
    old_id = replacement.session_id
    team.authority.generation = 1
    with pytest.raises(ValueError, match="resync"): team.update(replacement, pose(team, replacement, 2))
    assert replacement.session_id != old_id and replacement.sequence == 0 and replacement.position == RULES["spawns"][replacement.slot]
    team.update(replacement, pose(team, replacement))
    clock.advance(RULES["expiry_seconds"])
    assert team.expire() == 2 and not team.peers
    fresh = team.join(people[2])
    assert fresh.position == RULES["spawns"][fresh.slot] and fresh.session_id != replacement.session_id


def test_full_presence_baselines_coalesce_backpressure_with_bounded_members(tmp_path, monkeypatch):
    rows = [{"id": "researcher-" + str(i), "name": "Member " + str(i), "role": "operator" if i == 0 else "viewer",
             "token": "synthetic_member_credential_000000000" + str(i)} for i in range(8)]
    path = credentials(tmp_path, monkeypatch, rows)
    directory = Researchers(path); clock = Clock()
    team = Team(SimpleNamespace(authority_id="scope", generation=0), directory, clock)
    peers = [team.join(person) for person, _ in directory.entries]
    for step in range(100):
        clock.advance()
        team.update(peers[0], pose(team, peers[0], step+1, [step * 0.1, 0.2, 23]))
        assert all(peer.queue.qsize() <= RULES["queue_capacity"] for peer in peers)
    assert len(team.peers) == 8 and len(json.dumps(team.packet(peers[0])).encode()) < 32768
    with pytest.raises(ValueError, match="scope_denied"):
        team.join(Researcher("researcher-outsider", "Outsider", "operator", True))
    for peer in peers:
        packets = []
        while not peer.queue.empty(): packets.append(peer.queue.get_nowait())
        assert packets[-1] == team.packet(peer)


class TeamSocket(SocketSession):
    async def __aenter__(self):
        scope = {"type": "websocket", "asgi": {"version": "3.0"}, "scheme": "ws", "path": "/v1/team/stream",
                 "raw_path": b"/v1/team/stream", "query_string": b"", "headers": self.headers,
                 "client": (self.host, 3000), "server": ("127.0.0.1", 8765), "subprotocols": [], "root_path": ""}
        self.task = asyncio.create_task(self.app(scope, self.incoming.get, self.outgoing.put))
        await self.incoming.put({"type": "websocket.connect"})
        assert (await self.outgoing.get())["type"] == "websocket.accept"
        return self


def test_actual_team_sockets_move_viewer_without_mutating_authoritative_world(tmp_path, monkeypatch):
    credentials(tmp_path, monkeypatch)
    async def scenario():
        async with shared_api(tmp_path) as (client, authority, app):
            clock = Clock(); app.state.team.clock = clock
            before, tip = deepcopy(authority.state), authority.storage.commit_id
            async with SocketSession(app, headers=socket_headers()) as op_world:
                async with SocketSession(app, headers=socket_headers(2)) as view_world:
                    world_packets = [await op_world.receive(), await view_world.receive()]
                    async with TeamSocket(app, headers=socket_headers()) as operator:
                        first = await operator.receive()
                        async with TeamSocket(app, headers=socket_headers(2)) as viewer:
                            op_join, view_join = await operator.receive(), await viewer.receive()
                            assert len(op_join["members"]) == len(view_join["members"]) == 2
                            assert op_join["members"] == view_join["members"]
                            peer = app.state.team.peers[ROWS[2]["id"]]
                            await viewer.send(pose(app.state.team, peer, position=[4, 0.2, 20], view="overhead").model_dump())
                            op_moved, view_moved = await operator.receive(), await viewer.receive()
                            assert op_moved["members"] == view_moved["members"]
                            sam = next(row for row in op_moved["members"] if row["profile"]["researcher_id"] == ROWS[2]["id"])
                            assert sam["position"] == [4, 0.2, 20] and sam["profile"]["role"] == "viewer"
                            await view_world.send(command(authority, "action", action(authority.state, "denied-team-action", "simulation.advance", "district-zero", {"minutes": 1})))
                            assert (await view_world.receive())["result"]["reason_code"] == "researcher_read_only"
                            assert authority.state == before and authority.storage.commit_id == tip and not authority.storage.audit_page()["receipts"]
                            await viewer.send({**pose(app.state.team, peer, 2).model_dump(), "role": "operator"})
                            assert (await viewer.receive())["kind"] == "team_rejected"
                            assert authority.state == before
                            output = ROOT / "artifacts/team"; output.mkdir(exist_ok=True)
                            (output / "two_clients.json").write_text(json.dumps({"operator_world": world_packets[0], "viewer_world": world_packets[1], "first": first,
                                "operator_join": op_join, "viewer_join": view_join, "operator_moved": op_moved, "viewer_moved": view_moved}, indent=2))
                        left = await operator.receive()
                        assert len(left["members"]) == 1 and left["members"][0]["profile"]["researcher_id"] == ROWS[0]["id"]
                        (output / "left.json").write_text(json.dumps(left, indent=2))
                        async with TeamSocket(app, headers=socket_headers(2)) as rejoined:
                            await operator.receive()
                            returned = await rejoined.receive()
                            assert returned["session_id"] != view_join["session_id"]
                            assert next(p for p in returned["members"] if p["profile"]["researcher_id"] == ROWS[2]["id"])["sequence"] == 0
            assert not app.state.team.peers and authority.state == before and authority.storage.commit_id == tip
            assert not any(row["token"] in (output / "two_clients.json").read_text() for row in ROWS)
            (output / "domain_isolation.json").write_text(json.dumps({"after": authority.envelope(), "commit_before": tip,
                "commit_after": authority.storage.commit_id, "receipt_count": len(authority.storage.audit_page()["receipts"])}, indent=2))
    run(scenario())


def test_duplicate_identity_replaces_old_connection_without_removing_new_peer(tmp_path, monkeypatch):
    credentials(tmp_path, monkeypatch)
    async def scenario():
        async with shared_api(tmp_path) as (_, authority, app):
            before = deepcopy(authority.state)
            async with TeamSocket(app, headers=socket_headers()) as old:
                first = await old.receive()
                async with TeamSocket(app, headers=socket_headers()) as current:
                    assert (await old.receive())["kind"] == "team_replaced"
                    second = await current.receive()
                    assert first["session_id"] != second["session_id"] and len(second["members"]) == 1
                    assert app.state.team.peers[ROWS[0]["id"]].session_id == second["session_id"]
            assert authority.state == before and not app.state.team.peers
    run(scenario())


def test_team_rejects_unauthenticated_or_legacy_session(tmp_path, monkeypatch):
    credentials(tmp_path, monkeypatch)
    async def scenario():
        async with shared_api(tmp_path) as (_, _, app):
            socket = TeamSocket(app)
            with pytest.raises(AssertionError):
                async with socket: pass
            await socket.task
        monkeypatch.delenv("AI_CIV_RESEARCHERS_FILE")
        from server.app import create_app
        app = create_app(ticking=False)
        async with app.router.lifespan_context(app):
            socket = TeamSocket(app)
            with pytest.raises(AssertionError):
                async with socket: pass
            await socket.task
    run(scenario())


def test_team_presence_is_not_recovered_as_ghost_players(tmp_path, monkeypatch):
    credentials(tmp_path, monkeypatch)
    async def scenario():
        async with shared_api(tmp_path) as (client, authority, app):
            async with TeamSocket(app, headers=socket_headers()) as socket:
                initial = await socket.receive()
                point = next(row for row in authority.company_config["countries"] if row["id"] == "country-coastal")["dock"]
                response = await client.post(WORLD + "/actions", headers=headers(), json=action(authority.state, "team-travel", "travel.depart", "country-us",
                    {"destination_country_id": "country-us", "mode": "ship", "position": point}))
                assert response.json()["status"] == "accepted"
                op = (await client.get(WORLD + "/snapshot", headers=headers())).json()
                view = (await client.get(WORLD + "/snapshot", headers=headers(2))).json()
                op["kind"] = view["kind"] = "snapshot"
                (ROOT / "artifacts/team/travel_fixture.json").write_text(json.dumps({"operator": op, "viewer": view}, indent=2))
                saved = deepcopy(authority.state)
        async with shared_api(tmp_path) as (_, authority, app):
            assert authority.state == saved and not app.state.team.peers
            async with TeamSocket(app, headers=socket_headers()) as socket:
                assert (await socket.receive())["session_id"] != initial["session_id"]
    run(scenario())
