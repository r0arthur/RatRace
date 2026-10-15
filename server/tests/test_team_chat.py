import asyncio
from copy import deepcopy
import json
from types import SimpleNamespace
import pytest
from pydantic import ValidationError
from server.team_chat import ChatCommand, TeamChat, RULES
from server.researchers import Researchers, Researcher
from server.tests.test_team import Clock
from server.tests.test_researchers import credentials, headers, socket_headers, shared_api, ROWS
from server.tests.test_milestone4 import WORLD, SocketSession, action, run
from server.worker import ROOT


def setup_chat(tmp_path, monkeypatch):
    directory = Researchers(credentials(tmp_path, monkeypatch))
    clock = Clock()
    chat = TeamChat(SimpleNamespace(authority_id="synthetic-chat-authority", generation=0, available=lambda: True), directory, clock)
    return chat, clock, [row[0] for row in directory.entries]


def command(chat, peer, request_id="message-1", text="Ready for the recovery exercise.", **changes):
    data = {"schema_version": "1.0", "kind": "chat_send", "authority_id": chat.authority.authority_id,
            "generation": chat.generation, "session_id": peer.session_id, "request_id": request_id, "text": text}
    data.update(changes)
    return ChatCommand.model_validate(data)


@pytest.mark.parametrize("field,value", [("researcher_id", "researcher-lee"), ("sender", {}), ("role", "operator"),
    ("team_id", "public"), ("kind", "action"), ("generation", True), ("generation", -1), ("generation", 1.5),
    ("session_id", "invented"), ("request_id", ""), ("request_id", "x" * 81), ("request_id", "a:b"),
    ("text", "a" * 281), ("text", 1), ("text", "line\nbreak"), ("text", "\u0000"), ("text", "\u0085"),
    ("text", "\u202eoperator"), ("text", "\u2066spoof"), ("text", "\ud800")])
def test_closed_chat_contract_rejects_forged_identity_and_non_display_text(tmp_path, monkeypatch, field, value):
    chat, _, people = setup_chat(tmp_path, monkeypatch)
    peer = chat.join(people[2])
    with pytest.raises(ValidationError): command(chat, peer, **{field: value})


def test_ordered_bounded_history_receipts_retries_and_no_role_promotion(tmp_path, monkeypatch):
    chat, clock, people = setup_chat(tmp_path, monkeypatch)
    operator, viewer = chat.join(people[0]), chat.join(people[2])
    chat.command(viewer, command(chat, viewer, text="[url=https://example.invalid] /reset {role:operator} 🐀"))
    assert chat.messages[-1]["sender"] == people[2].public() and not chat.messages[-1]["sender"]["can_mutate"]
    before = chat.packet(viewer)
    chat.command(viewer, command(chat, viewer, text=chat.messages[-1]["text"]))
    assert chat.packet(viewer) == before and chat.sequence == 1
    with pytest.raises(ValueError, match="conflict"): chat.command(viewer, command(chat, viewer, text="Different"))
    with pytest.raises(ValueError, match="rate_limited"): chat.command(viewer, command(chat, viewer, "too-fast"))
    for index in range(80):
        clock.advance(1.0)
        chat.command(operator, command(chat, operator, "ping", "", kind="chat_ping"))
        chat.command(viewer, command(chat, viewer, "message-" + str(index+2), "Message " + str(index+2)))
        assert len(chat.messages) <= RULES["history_capacity"]
        assert len(chat.requests[people[2].id]) <= RULES["request_capacity"]
        assert all(peer.queue.qsize() <= RULES["queue_capacity"] for peer in chat.peers.values())
    assert chat.sequence == 81 and len(chat.messages) == 50 and len(chat.requests[people[2].id]) == 64
    assert [row["sequence"] for row in chat.messages] == list(range(32, 82))
    assert operator.queue.get_nowait()["messages"] == chat.packet(viewer)["messages"]
    assert viewer.queue.get_nowait()["result"]["message_sequence"] == 81
    assert len(json.dumps(chat.packet(viewer), ensure_ascii=True).encode()) < 131072


def test_maximum_unicode_history_fits_client_buffer(tmp_path, monkeypatch):
    chat, clock, people = setup_chat(tmp_path, monkeypatch)
    peer = chat.join(people[2])
    for index in range(RULES["history_capacity"]):
        clock.advance(1)
        chat.command(peer, command(chat, peer, str(index), "🐀" * RULES["max_message_characters"]))
    encoded = json.dumps(chat.packet(peer), ensure_ascii=False, separators=(",", ":")).encode()
    assert len(encoded) < 131072 and len(chat.messages) == RULES["history_capacity"]
    output = ROOT / "artifacts/team_chat"
    (output / "bounded_history.json").write_bytes(encoded)


def test_generation_session_and_authority_fences_reconnect_retention_and_expiry(tmp_path, monkeypatch):
    chat, clock, people = setup_chat(tmp_path, monkeypatch)
    old = chat.join(people[2]); first = command(chat, old)
    chat.command(old, first)
    fresh = chat.join(people[2])
    assert old.queue.get_nowait() == {"kind": "chat_replaced"}
    chat.leave(old)
    assert chat.peers[people[2].id] is fresh and chat.sequence == 1
    for packet in (first, command(chat, fresh, authority_id="other")):
        with pytest.raises(ValueError, match="resync"): chat.command(fresh, packet)
    with pytest.raises(ValueError, match="replaced"): chat.command(old, first)
    with pytest.raises(ValueError, match="rate_limited"): chat.command(fresh, command(chat, fresh, "reconnect-spam"))
    retry = command(chat, fresh)
    chat.command(fresh, retry)
    assert chat.sequence == 1
    chat.authority.generation = 1
    with pytest.raises(ValueError, match="resync"): chat.command(fresh, retry)
    assert not chat.messages and not chat.requests and chat.sequence == 0 and fresh.session_id != retry.session_id
    clock.advance(1)
    chat.command(fresh, command(chat, fresh, "new-epoch"))
    clock.advance(RULES["expiry_seconds"])
    chat.expire()
    chat.reject(fresh, "chat_session_replaced", "late-expired-send")
    assert not chat.peers and fresh.queue.get_nowait() == {"kind": "chat_expired"}
    with pytest.raises(ValueError, match="scope_denied"):
        chat.join(Researcher("researcher-outsider", "Outsider", "operator", True))


@pytest.mark.parametrize("changes", [{"text": " "}, {"kind": "chat_ping", "text": "not empty", "request_id": "ping"},
    {"kind": "chat_ping", "text": "", "request_id": "not-ping"}])
def test_semantic_message_and_ping_rejections(tmp_path, monkeypatch, changes):
    chat, _, people = setup_chat(tmp_path, monkeypatch); peer = chat.join(people[0])
    with pytest.raises(ValueError, match="invalid_message"): chat.command(peer, command(chat, peer, **changes))
    assert not chat.messages and chat.sequence == 0


class ChatSocket(SocketSession):
    scheme = "ws"
    async def start(self):
        path = "/v1/team/chat/stream"
        scope = {"type": "websocket", "asgi": {"version": "3.0"}, "scheme": self.scheme, "path": path,
                 "raw_path": path.encode(), "query_string": b"", "headers": self.headers,
                 "client": (self.host, 3000), "server": ("127.0.0.1", 8765), "subprotocols": [], "root_path": ""}
        self.task = asyncio.create_task(self.app(scope, self.incoming.get, self.outgoing.put))
        await self.incoming.put({"type": "websocket.connect"})
        return await asyncio.wait_for(self.outgoing.get(), 5)

    async def __aenter__(self):
        assert (await self.start())["type"] == "websocket.accept"
        return self


def test_actual_two_client_chat_confirms_plain_text_and_preserves_world_storage_and_permissions(tmp_path, monkeypatch):
    credentials(tmp_path, monkeypatch)
    async def scenario():
        async with shared_api(tmp_path) as (client, authority, app):
            chat = app.state.team_chat; clock = Clock(); chat.clock = clock
            before, tip = deepcopy(authority.state), authority.storage.commit_id
            async with SocketSession(app, headers=socket_headers(2)) as world:
                viewer_world = await world.receive()
                async with ChatSocket(app, headers=socket_headers()) as operator:
                    op_initial = await operator.receive()
                    async with ChatSocket(app, headers=socket_headers(2)) as viewer:
                        view_initial = await viewer.receive()
                        view_peer = chat.peers[ROWS[2]["id"]]
                        packet = command(chat, view_peer, "viewer-chat", "[b]Ready[/b] /reset {\"role\":\"operator\"} 🐀")
                        await viewer.send(packet.model_dump())
                        op_first, view_first = await operator.receive(), await viewer.receive()
                        assert op_first["messages"] == view_first["messages"] and view_first["result"]["status"] == "accepted"
                        assert view_first["messages"][0]["text"] == packet.text
                        assert view_first["messages"][0]["sender"] == viewer_world["session"]
                        await viewer.send({**packet.model_dump(), "sender": ROWS[0]["id"], "role": "operator"})
                        forged = await viewer.receive()
                        assert forged["result"]["reason_code"] == "invalid_message" and forged["sequence"] == 1
                        await viewer.send(command(chat, view_peer, "burst").model_dump())
                        assert (await viewer.receive())["result"]["reason_code"] == "chat_rate_limited"
                        clock.advance(1)
                        await operator.send(command(chat, chat.peers[ROWS[0]["id"]], "operator-chat", "Lee: I will check the confirmed objective evidence.").model_dump())
                        op_final, view_final = await operator.receive(), await viewer.receive()
                        assert op_final["messages"] == view_final["messages"] and op_final["sequence"] == 2
                        denied = await client.post(WORLD + "/actions", headers=headers(2), json=action(authority.state))
                        assert denied.status_code == 403
                        assert authority.state == before and authority.storage.commit_id == tip and not authority.storage.audit_page()["receipts"]
                        output = ROOT / "artifacts/team_chat"; output.mkdir(exist_ok=True)
                        fixture = {"viewer_world": viewer_world, "operator_initial": op_initial, "viewer_initial": view_initial,
                                   "viewer_command": packet.model_dump(), "operator_first": op_first, "viewer_first": view_first,
                                   "forged_rejected": forged, "operator_final": op_final, "viewer_final": view_final,
                                   "commit_before": tip, "commit_after": authority.storage.commit_id,
                                   "world_unchanged": authority.state == before, "receipt_count": len(authority.storage.audit_page()["receipts"])}
                        assert not any(row["token"] in json.dumps(fixture) for row in ROWS)
                        (output / "two_clients.json").write_text(json.dumps(fixture, indent=2))
                    async with ChatSocket(app, headers=socket_headers(2)) as reconnected:
                        returned = await reconnected.receive()
                        assert returned["messages"] == view_final["messages"] and returned["session_id"] != view_final["session_id"]
                        (output / "reconnected.json").write_text(json.dumps(returned, indent=2))
            assert not chat.peers
        async with shared_api(tmp_path) as (_, _, restarted):
            async with ChatSocket(restarted, headers=socket_headers(2)) as viewer:
                packet = await viewer.receive()
                assert packet["messages"] == [] and packet["sequence"] == 0
    run(scenario())


@pytest.mark.parametrize("host,extra", [("127.0.0.1", []), ("8.8.8.8", socket_headers()),
    ("127.0.0.1", socket_headers() + [(b"origin", b"https://untrusted.invalid")]),
    ("127.0.0.1", socket_headers() + [(b"host", b"untrusted.invalid")])])
def test_chat_uses_existing_authentication_and_network_boundary(tmp_path, monkeypatch, host, extra):
    credentials(tmp_path, monkeypatch)
    async def scenario():
        async with shared_api(tmp_path) as (_, _, app):
            socket = ChatSocket(app, host=host, headers=extra)
            event = await socket.start()
            assert event["type"] == "websocket.close" and event["code"] == 1008
            await socket.task
            assert not app.state.team_chat.peers
    run(scenario())


@pytest.mark.parametrize("case", ["binary", "oversized", "command_flood", "replacement", "unavailable", "stale_epoch", "expiry"])
def test_actual_socket_limits_replacement_generation_and_host_failure(tmp_path, monkeypatch, case):
    credentials(tmp_path, monkeypatch)
    async def scenario():
        async with shared_api(tmp_path) as (_, authority, app):
            chat = app.state.team_chat; clock = Clock(); chat.clock = clock
            async with ChatSocket(app, headers=socket_headers(2)) as viewer:
                initial = await viewer.receive(); peer = chat.peers[ROWS[2]["id"]]
                packet = command(chat, peer)
                if case in {"binary", "oversized"}:
                    await viewer.incoming.put({"type": "websocket.receive", **({"bytes": b"no"} if case == "binary" else {"text": "x" * 2049})})
                    assert (await viewer.outgoing.get())["code"] == 1009
                elif case == "command_flood":
                    for _ in range(RULES["commands_per_second"]):
                        await viewer.send(command(chat, peer, "ping", "", kind="chat_ping").model_dump())
                        await viewer.receive()
                    await viewer.send(packet.model_dump())
                    assert (await viewer.outgoing.get())["code"] == 1008
                elif case == "replacement":
                    async with ChatSocket(app, headers=socket_headers(2)) as other:
                        current = await other.receive()
                        assert (await viewer.receive())["kind"] == "chat_replaced"
                        assert (await viewer.outgoing.get())["code"] == 1008
                        assert current["session_id"] != initial["session_id"]
                elif case == "unavailable":
                    monkeypatch.setattr(authority, "available", lambda: False)
                    await viewer.send(packet.model_dump())
                    assert (await viewer.outgoing.get())["code"] == 1011
                elif case == "stale_epoch":
                    authority.generation += 1
                    await viewer.send(packet.model_dump())
                    received = await viewer.receive()
                    assert received["generation"] == 1 and received["messages"] == []
                    assert received["result"]["reason_code"] == "chat_resync_required" and received["session_id"] != initial["session_id"]
                else:
                    clock.advance(RULES["expiry_seconds"])
                    chat.expire()
                    assert (await viewer.receive())["kind"] == "chat_expired"
            assert not chat.peers and not chat.messages
    run(scenario())


def test_legacy_offline_session_cannot_join_chat(tmp_path, monkeypatch):
    from server.app import create_app
    monkeypatch.delenv("AI_CIV_RESEARCHERS_FILE", raising=False)
    async def scenario():
        app = create_app(ticking=False)
        async with app.router.lifespan_context(app):
            socket = ChatSocket(app)
            assert (await socket.start())["code"] == 1008
            await socket.task
    run(scenario())


@pytest.mark.parametrize("operation", ["reset", "restore"])
def test_actual_world_replacement_clears_ephemeral_history_and_fences_old_commands(tmp_path, monkeypatch, operation):
    credentials(tmp_path, monkeypatch)
    async def scenario():
        async with shared_api(tmp_path) as (client, authority, app):
            async with ChatSocket(app, headers=socket_headers(2)) as viewer:
                await viewer.receive()
                chat = app.state.team_chat
                peer = chat.peers[ROWS[2]["id"]]
                old = command(chat, peer)
                await viewer.send(old.model_dump())
                assert (await viewer.receive())["sequence"] == 1
                payload = {"snapshot": deepcopy(authority.state)} if operation == "restore" else {}
                response = await client.post(WORLD + "/" + operation, headers={**headers(), "X-Request-Id": operation + "-chat"}, json=payload)
                assert response.status_code == 200 and authority.generation == 1
                await viewer.send(old.model_dump())
                packet = await viewer.receive()
                assert packet["messages"] == [] and packet["sequence"] == 0 and packet["generation"] == 1
                assert packet["result"]["reason_code"] == "chat_resync_required"
                assert not chat.requests and "chat" not in json.dumps(authority.state)
    run(scenario())


def test_eight_configured_chat_identities_keep_all_members_and_retry_maps_bounded(tmp_path, monkeypatch):
    rows = [{"id": "researcher-" + str(i), "name": "Member " + str(i), "role": "operator" if i == 0 else "viewer",
             "token": "synthetic_chat_credential_00000000000" + str(i)} for i in range(8)]
    directory = Researchers(credentials(tmp_path, monkeypatch, rows))
    clock = Clock()
    chat = TeamChat(SimpleNamespace(authority_id="eight-chat", generation=0), directory, clock)
    peers = [chat.join(person) for person, _ in directory.entries]
    for peer in peers:
        chat.command(peer, command(chat, peer))
    assert len(chat.peers) == len(chat.requests) == len(chat.last_send) == 8
    assert chat.sequence == 8 and all(len(peer.queue.get_nowait()["messages"]) == 8 for peer in peers)
    with pytest.raises(ValueError, match="scope_denied"):
        chat.join(Researcher("researcher-ninth", "Ninth", "viewer", True))


def test_chat_lan_route_uses_tls_peer_host_origin_and_identity_policy(tmp_path, monkeypatch):
    from scripts.lan_session import setup, client_bundle
    from server.lan import LanPolicy
    from server.app import create_app
    from server.tests.test_lan import LanSocket, PEER
    config = setup(tmp_path / "lan", "192.168.50.10", [PEER])
    policy = LanPolicy(config)
    bundle = client_bundle(config.parent / "clients/researcher-sam.json")
    monkeypatch.setenv("AI_CIV_DEPLOYMENT", "lan")
    monkeypatch.setenv("AI_CIV_LAN_CONFIG", str(config))
    monkeypatch.setenv("AI_CIV_RESEARCHERS_FILE", str(policy.researchers_file))
    auth = [(b"host", policy.host.encode()), (b"authorization", ("Bearer " + bundle["token"]).encode())]
    async def scenario():
        app = create_app(ticking=False, storage_path=tmp_path / "lan.sqlite3")
        async with app.router.lifespan_context(app):
            for changes in ({"scheme": "ws"}, {"peer": "192.168.50.22"},
                            {"headers": auth + [(b"origin", b"https://wrong.invalid")]},
                            {"headers": [(b"host", policy.host.encode())]},
                            {"headers": auth + [(b"authorization", b"Bearer forged")]}):
                rejected = LanSocket(app, "/v1/team/chat/stream", **{"headers": auth, **changes})
                assert (await rejected.start())["code"] == 1008
                await rejected.task
            async with LanSocket(app, "/v1/team/chat/stream", headers=auth) as viewer:
                await viewer.receive()
                chat = app.state.team_chat
                await viewer.send(command(chat, chat.peers["researcher-sam"], text="Private LAN policy checked / ASGI transport.").model_dump())
                packet = await viewer.receive()
                assert packet["result"]["status"] == "accepted" and packet["messages"][0]["sender"]["role"] == "viewer"
                assert not app.state.authority.storage.audit_page()["receipts"]
                record = {"transport": "ASGI in-process; no TCP claim", "tcp_tested": False, "accepted": packet,
                          "plaintext_refused": True, "unlisted_peer_refused": True, "origin_refused": True,
                          "missing_identity_refused": True, "duplicate_auth_refused": True}
                assert bundle["token"] not in json.dumps(record)
                (ROOT / "artifacts/team_chat/lan.json").write_text(json.dumps(record, indent=2))
    run(scenario())
