import asyncio
from contextlib import asynccontextmanager
from copy import deepcopy
import json
import os
import sqlite3
import httpx
import pytest
from server.app import create_app
from server.researchers import Researchers
from server.tests.test_milestone4 import WORLD, SocketSession, action, run
from server.tests.test_durability_streaming import RegionSocket, subscription
from server.worker import ROOT

ROWS = [
    {"id": "researcher-lee", "name": "Lee", "role": "operator", "token": "synthetic_lee_credential_123456789012345"},
    {"id": "researcher-morgan", "name": "Morgan", "role": "operator", "token": "synthetic_morgan_credential_1234567890"},
    {"id": "researcher-sam", "name": "Sam", "role": "viewer", "token": "synthetic_sam_credential_123456789012345"},
]


def credentials(tmp_path, monkeypatch, rows=None):
    path = tmp_path / "researchers.json"
    path.write_text(json.dumps({"schema_version": "1.0", "researchers": rows if rows is not None else ROWS}))
    path.chmod(0o600)
    monkeypatch.setenv("AI_CIV_RESEARCHERS_FILE", str(path))
    return path


@asynccontextmanager
async def shared_api(tmp_path):
    app = create_app(ticking=False, storage_path=tmp_path / "shared.sqlite3")
    async with app.router.lifespan_context(app):
        authority = app.state.authority
        async def stamp(request):
            request.headers.setdefault("X-Authority-Id", authority.authority_id)
            request.headers.setdefault("X-World-Generation", str(authority.generation))
        async with httpx.AsyncClient(transport=httpx.ASGITransport(app=app, client=("127.0.0.1", 3000)),
                                     base_url="http://127.0.0.1", event_hooks={"request": [stamp]}) as client:
            yield client, authority, app


def headers(index=0):
    return {"Authorization": "Bearer " + ROWS[index]["token"]}


def socket_headers(index=0):
    return [(b"authorization", ("Bearer " + ROWS[index]["token"]).encode())]


def regional(authority, id="shared-start", city="region-harbor-reach"):
    return action(authority.state, id, "regional.start", city, {"scenario_id": "REGION-CAPACITY-01", "defense_enabled": False})


@pytest.mark.parametrize("corruption", ["extra", "role", "duplicate_id", "duplicate_token", "no_operator", "short_token", "permissions", "oversized"])
def test_researcher_configuration_fails_closed(tmp_path, monkeypatch, corruption):
    rows = deepcopy(ROWS)
    if corruption == "extra": rows[0]["can_mutate"] = True
    elif corruption == "role": rows[0]["role"] = "admin"
    elif corruption == "duplicate_id": rows[1]["id"] = rows[0]["id"]
    elif corruption == "duplicate_token": rows[1]["token"] = rows[0]["token"]
    elif corruption == "no_operator":
        for row in rows: row["role"] = "viewer"
    elif corruption == "short_token": rows[0]["token"] = "short"
    path = credentials(tmp_path, monkeypatch, rows)
    if corruption == "permissions": path.chmod(0o644)
    if corruption == "oversized": path.write_text(" " * 17000)
    with pytest.raises(ValueError, match="credentials could not be loaded"):
        Researchers(path)


def test_shared_sessions_require_durable_provenance(tmp_path, monkeypatch):
    credentials(tmp_path, monkeypatch)
    async def scenario():
        app = create_app(ticking=False)
        with pytest.raises(ValueError, match="durable storage"):
            async with app.router.lifespan_context(app): pass
    run(scenario())


def test_viewer_http_gate_covers_all_mutation_routes_before_parsing(tmp_path, monkeypatch):
    credentials(tmp_path, monkeypatch)
    async def scenario():
        async with shared_api(tmp_path) as (client, authority, _):
            before, tip = deepcopy(authority.state), authority.storage.commit_id
            for route in [WORLD + "/actions", WORLD + "/control", WORLD + "/reset", WORLD + "/restore",
                          WORLD + "/forks", "/v1/conversations/r-daniel/messages", "/v1/builder/fixture",
                          "/v1/research/sessions", "/v1/research/sessions/RS-0001/runs", "/v1/research/sessions/RS-0001/validate",
                          "/v1/research/sessions/RS-0001/compare", "/v1/research/sessions/RS-0001/archive",
                          "/v1/sectors/exercises", "/v1/sectors/recover", "/v1/regions/region-harbor-reach/exercises",
                          "/v1/regions/region-harbor-reach/recover"]:
                response = await client.post(route, headers={**headers(2), "X-Researcher-Role": "operator"}, json={})
                assert response.status_code == 403 and response.json()["detail"] == "researcher_read_only", route
            for route in ["/health", "/v1/session", "/v1/researchers", "/v1/researchers/audit", WORLD + "/snapshot",
                          "/v1/regions?detail=full", "/v1/population", "/v1/builder/fixture"]:
                response = await client.get(route, headers=headers(2))
                assert response.status_code == 200, (route, response.text)
                assert not any(row["token"] in response.text for row in ROWS)
            assert (await client.post(WORLD + "/snapshots", headers=headers(2))).status_code == 200
            assert authority.state == before and authority.storage.commit_id == tip and not authority.storage.audit_page()["receipts"]
            viewer = (await client.get("/v1/session", headers=headers(2))).json()["session"]
            assert viewer["researcher_id"] == "researcher-sam" and not viewer["can_mutate"]
            for query in ["after=-1", "limit=201", "limit=0"]:
                assert (await client.get("/v1/researchers/audit?" + query, headers=headers(2))).status_code == 422
    run(scenario())


def test_shared_authentication_has_no_anonymous_or_global_token_fallback(tmp_path, monkeypatch):
    credentials(tmp_path, monkeypatch)
    monkeypatch.setenv("AI_CIV_BACKEND_TOKEN", "synthetic_global_credential_123456789012345")
    async def scenario():
        async with shared_api(tmp_path) as (client, authority, app):
            for candidate in [{}, {"Authorization": "Bearer wrong"}, {"Authorization": "Bearer " + os.environ["AI_CIV_BACKEND_TOKEN"]}]:
                assert (await client.get("/health", headers=candidate)).status_code == 403
            assert (await client.get("/health", headers=headers())).status_code == 200
            packet = regional(authority)
            packet["actor_id"] = "researcher-morgan"
            assert (await client.post(WORLD + "/actions", headers=headers(), json=packet)).status_code == 422
            ws = SocketSession(app, headers=[(b"authorization", b"Bearer incorrect")])
            with pytest.raises(AssertionError):
                async with ws: pass
            await ws.task
    run(scenario())


def test_action_ids_are_owned_by_identity_and_retry_across_restart(tmp_path, monkeypatch):
    credentials(tmp_path, monkeypatch)
    async def scenario():
        requests, results = [], []
        async with shared_api(tmp_path) as (client, authority, _):
            for index in [0, 1]:
                packet = action(authority.state, "same-request-id", "population.talk", "region-district-zero-civic", {"topic": "work"})
                # Select an actual configured individual instead of inventing an identity.
                packet["target_id"] = authority.population_projection[0]["id"]
                result = (await client.post(WORLD + "/actions", headers=headers(index), json=packet)).json()
                assert result["status"] == "accepted" and result["action_id"] == "same-request-id"
                requests.append(packet); results.append(result)
            assert len(authority.state["actions"]) == 2
            assert all(key.startswith("researcher-") and len(key) <= 100 for key in authority.state["actions"])
            assert results[0]["committed_event_ids"] != results[1]["committed_event_ids"]
            tip = authority.storage.commit_id
            for index in [0, 1]:
                assert (await client.post(WORLD + "/actions", headers=headers(index), json=requests[index])).json() == results[index]
            assert authority.storage.commit_id == tip and len(authority.storage.audit_page()["receipts"]) == 2
            changed = {**requests[0], "payload": {"topic": "greeting"}}
            assert (await client.post(WORLD + "/actions", headers=headers(), json=changed)).json()["reason_code"] == "action_id_conflict"
            saved = deepcopy(authority.state)
        async with shared_api(tmp_path) as (client, authority, _):
            assert authority.state == saved
            for index in [0, 1]:
                assert (await client.post(WORLD + "/actions", headers=headers(index), json=requests[index])).json() == results[index]
            receipts = (await client.get("/v1/researchers/audit", headers=headers(2))).json()["receipts"]
            assert [r["researcher"]["researcher_id"] for r in receipts] == [row["id"] for row in ROWS[:2]]
    run(scenario())


def test_shared_controls_are_scoped_durable_and_generation_fenced(tmp_path, monkeypatch):
    credentials(tmp_path, monkeypatch)
    async def scenario():
        async with shared_api(tmp_path) as (client, authority, _):
            assert (await client.post(WORLD + "/control", headers=headers(), json={"paused": True})).status_code == 422
            first = (await client.post(WORLD + "/reset", headers={**headers(), "X-Request-Id": "same-control"})).json()
            assert first["request_id"] == "same-control" and authority.generation == 1
            await client.post(WORLD + "/reset", headers={**headers(1), "X-Request-Id": "same-control"})
            assert authority.generation == 2
            before = deepcopy(authority.state)
            assert (await client.post(WORLD + "/reset", headers={**headers(), "X-Request-Id": "same-control"})).json() == first
            assert authority.state == before and authority.generation == 2
            assert (await client.post(WORLD + "/reset", headers={**headers(), "X-World-Generation": "0", "X-Request-Id": "new"})).status_code == 409
        async with shared_api(tmp_path) as (client, authority, _):
            tip = authority.storage.commit_id
            assert (await client.post(WORLD + "/reset", headers={**headers(), "X-Request-Id": "same-control"})).json() == first
            assert authority.generation == 2 and authority.storage.commit_id == tip
    run(scenario())


def test_two_operators_cannot_advance_the_same_revision_twice(tmp_path, monkeypatch):
    credentials(tmp_path, monkeypatch)
    async def scenario():
        async with shared_api(tmp_path) as (client, authority, _):
            packet = action(authority.state, "advance-shared", "simulation.advance", "district-zero", {"minutes": 1})
            responses = await asyncio.gather(*[client.post(WORLD + "/actions", headers=headers(index), json=packet) for index in [0, 1]])
            results = [r.json() for r in responses]
            assert sorted(r["status"] for r in results) == ["accepted", "rejected"]
            assert any(r["reason_code"] == "stale_revision" for r in results)
            assert authority.state["tick"] == 1 and len(authority.storage.audit_page()["receipts"]) == 1
    run(scenario())


def test_failed_audit_insert_cannot_publish_or_acknowledge_world_changes(tmp_path, monkeypatch):
    credentials(tmp_path, monkeypatch)
    async def scenario():
        async with shared_api(tmp_path) as (client, authority, _):
            before, tip = deepcopy(authority.state), authority.storage.commit_id
            queue = asyncio.Queue(); authority.listeners.add(queue)
            authority.storage.connection.execute("CREATE TRIGGER reject_audit BEFORE INSERT ON command_audit BEGIN SELECT RAISE(ABORT, 'synthetic audit failure'); END")
            response = await client.post(WORLD + "/actions", headers=headers(), json=regional(authority))
            assert response.status_code == 503 and authority.state == before and authority.storage.commit_id == tip
            assert queue.empty() and not authority.storage.audit_page()["receipts"] and authority.worker.failed
            authority.listeners.discard(queue)
        with sqlite3.connect(tmp_path / "shared.sqlite3") as connection:
            connection.execute("DROP TRIGGER reject_audit")
        async with shared_api(tmp_path) as (client, authority, _):
            assert authority.state == before
            assert (await client.post(WORLD + "/actions", headers=headers(), json=regional(authority))).json()["status"] == "accepted"
    run(scenario())


def command(authority, kind, payload=None, id="shared-command"):
    return {"schema_version": "1.0", "kind": kind, "request_id": id, "authority_id": authority.authority_id,
            "generation": authority.generation, "payload": payload or {}}


def test_actual_two_client_streams_share_world_with_distinct_permissions(tmp_path, monkeypatch):
    credentials(tmp_path, monkeypatch)
    async def scenario():
        async with shared_api(tmp_path) as (client, authority, app):
            async with SocketSession(app, headers=socket_headers()) as operator:
                async with SocketSession(app, headers=socket_headers(2)) as viewer:
                    initial_op, initial_view = await operator.receive(), await viewer.receive()
                    assert initial_op["snapshot"] == initial_view["snapshot"]
                    assert initial_op["session"]["can_mutate"] and not initial_view["session"]["can_mutate"]
                    await operator.send(command(authority, "action", regional(authority)))
                    op_packet, view_packet = await operator.receive(), await viewer.receive()
                    result = await operator.receive()
                    assert result["result"]["status"] == "accepted" and op_packet["snapshot"] == view_packet["snapshot"] == authority.state
                    assert op_packet["collaboration"]["receipts"][-1]["researcher"]["researcher_id"] == ROWS[0]["id"]
                    for kind in ["action", "control", "reset", "restore"]:
                        before, tip = deepcopy(authority.state), authority.storage.commit_id
                        await viewer.send(command(authority, kind))
                        denied = await viewer.receive()
                        assert denied["result"]["reason_code"] == "researcher_read_only"
                        assert authority.state == before and authority.storage.commit_id == tip
                    await viewer.send(command(authority, "snapshot"))
                    assert (await viewer.receive())["snapshot"] == authority.state
                    await operator.send(command(authority, "action", action(authority.state, "shared-advance", "simulation.advance", "district-zero", {"minutes": 8}), "advance-envelope"))
                    op_packet, view_packet = await operator.receive(), await viewer.receive()
                    assert (await operator.receive())["result"]["status"] == "accepted"
                    assert op_packet["snapshot"] == view_packet["snapshot"] and op_packet["snapshot"]["tick"] == 8
                    output = ROOT / "artifacts/researchers"
                    output.mkdir(exist_ok=True)
                    (output / "two_clients.json").write_text(json.dumps({"operator": op_packet, "viewer": view_packet}, indent=2))
                    for row in ROWS: assert row["token"] not in json.dumps([op_packet, view_packet])
            # Each regional socket retains only its own explicit city interest.
            async with RegionSocket(app, headers=socket_headers(2)) as feed:
                assert (await feed.receive())["kind"] == "regions_ready"
                await feed.send(subscription(["region-harbor-reach"]))
                packet = await feed.receive()
                assert packet["region_ids"] == ["region-harbor-reach"] and len(packet["regions"]) == 1
                assert "snapshot" not in packet and "events" not in packet
                (output / "regional_packet.json").write_text(json.dumps(packet, indent=2))
            (output / "audit.json").write_text(json.dumps(authority.storage.audit_page(), indent=2))
            with sqlite3.connect(output / "acceptance.sqlite3") as backup:
                authority.storage.connection.backup(backup)
    run(scenario())


def test_role_downgrade_on_restart_denies_old_mutation_retry(tmp_path, monkeypatch):
    path = credentials(tmp_path, monkeypatch)
    async def scenario():
        async with shared_api(tmp_path) as (client, authority, _):
            packet = regional(authority)
            assert (await client.post(WORLD + "/actions", headers=headers(), json=packet)).json()["status"] == "accepted"
            saved = deepcopy(authority.state)
        rows = deepcopy(ROWS); rows[0]["role"] = "viewer"
        path.write_text(json.dumps({"schema_version": "1.0", "researchers": rows}))
        async with shared_api(tmp_path) as (client, authority, _):
            assert (await client.post(WORLD + "/actions", headers=headers(), json=packet)).status_code == 403
            assert authority.state == saved and len(authority.storage.audit_page()["receipts"]) == 1
    run(scenario())


def test_typed_route_and_restored_world_keep_separate_archived_researcher_receipts(tmp_path, monkeypatch):
    credentials(tmp_path, monkeypatch)
    async def scenario():
        async with shared_api(tmp_path) as (client, authority, _):
            response = await client.post("/v1/regions/region-harbor-reach/exercises", headers=headers(1),
                                         json={"request_id": "typed-start", "expected_revision": 0, "scenario_id": "REGION-CAPACITY-01", "defense_enabled": False})
            assert response.json()["status"] == "accepted"
            saved = deepcopy(authority.state)
            await client.post(WORLD + "/reset", headers={**headers(), "X-Request-Id": "archive-reset"})
            await client.post(WORLD + "/restore", headers={**headers(), "X-Request-Id": "archive-restore"}, json={"snapshot": saved})
            receipts = authority.storage.audit_page()["receipts"]
            assert [r["epoch"] for r in receipts] == [0, 1, 2]
            assert receipts[0]["researcher"]["researcher_id"] == ROWS[1]["id"]
            assert authority.storage.page(0, 0, 100)["events"] == saved["events"]
            assert authority.storage.page(2, 0, 100)["events"] == saved["events"]
        async with shared_api(tmp_path) as (_, authority, _):
            assert authority.state == saved and authority.generation == 2
            assert authority.storage.audit_page()["receipts"] == receipts
    run(scenario())


def test_shared_setup_preserves_private_credentials_without_printing_them(tmp_path, monkeypatch, capsys):
    from scripts.shared_session import prepare
    path = tmp_path / "researchers.json"
    prepare(path)
    original = path.read_bytes()
    prepare(path)
    assert path.read_bytes() == original and path.stat().st_mode & 0o777 == 0o600
    displayed = capsys.readouterr().out
    for row in json.loads(original)["researchers"]:
        assert row["token"] not in displayed


@pytest.mark.parametrize("corruption", ["delete", "alter"])
def test_missing_or_altered_command_provenance_blocks_restart(tmp_path, monkeypatch, corruption):
    credentials(tmp_path, monkeypatch)
    async def scenario():
        async with shared_api(tmp_path) as (client, authority, _):
            await client.post(WORLD + "/actions", headers=headers(), json=regional(authority))
        with sqlite3.connect(tmp_path / "shared.sqlite3") as connection:
            if corruption == "delete": connection.execute("DELETE FROM command_audit")
            else: connection.execute("UPDATE command_audit SET body='{}'")
        with pytest.raises(RuntimeError, match="could not be opened or validated"):
            async with shared_api(tmp_path): pass
    run(scenario())
