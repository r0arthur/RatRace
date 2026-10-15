import asyncio
from contextlib import asynccontextmanager
from copy import deepcopy
import json
from pathlib import Path
import httpx
import pytest
from pydantic import ValidationError
from server.app import create_app
from server.authority import Authority
from server.contracts import Action, Control, ModelOutput
from server.gateway import Gateway, MockProvider, OllamaProvider
from server.worker import ROOT, Worker

WORLD = "/v1/worlds/district-zero"

def run(coroutine):
    return asyncio.run(asyncio.wait_for(coroutine, 30))

def action(state, id="act-test", type="conversation.start", target="r-daniel", payload=None):
    return {"schema_version": "1.0", "action_id": id, "world_id": "district-zero", "actor_id": "human-local",
            "target_id": target, "action_type": type, "expected_revision": state["revision"],
            "payload": payload or {"topic": "greeting", "source_event_id": ""}}

@asynccontextmanager
async def api(gateway=None):
    authority = Authority(gateway)
    app = create_app(authority=authority, ticking=False)
    async with app.router.lifespan_context(app):
        async def stamp(request):
            request.headers.setdefault("X-Authority-Id", authority.authority_id)
            request.headers.setdefault("X-World-Generation", str(authority.generation))
        async with httpx.AsyncClient(transport=httpx.ASGITransport(app=app, client=("127.0.0.1", 3000)),
                                     base_url="http://127.0.0.1", event_hooks={"request": [stamp]}) as client:
            yield client, authority, app

@pytest.mark.parametrize("field,value", [("actor_id", "r-daniel"), ("world_id", "other"),
    ("schema_version", "2.0"), ("expected_revision", -1), ("expected_revision", True),
    ("expected_revision", 0.0), ("payload", []), ("action_id", ""), ("target_id", ""), ("host_command", "exec")])
def test_invalid_action_contract(field, value):
    packet = action({"revision": 0})
    packet[field] = value
    with pytest.raises(ValidationError):
        Action.model_validate(packet)

@pytest.mark.parametrize("speed", [True, 1.0, 2, 0, "1"])
def test_invalid_control_contract(speed):
    with pytest.raises(ValidationError):
        Control.model_validate({"simulation_speed": speed})

def test_http_lifecycle_and_persistence():
    async def scenario():
        async with api() as (client, authority, app):
            assert (await client.get("/health")).json()["model_provider"] == "MockProvider"
            assert (await client.get("/v1/worlds")).status_code == 200
            seed = (await client.get(WORLD + "/snapshot")).json()
            assert seed["schema_version"] == "1.0" and seed["snapshot"]["tick"] == 0
            assert len((await client.get(WORLD + "/entities")).json()["entities"]) == 12
            assert (await client.get(WORLD + "/entities/CIV-001")).json()["facility_type"] == "traditional"
            assert (await client.get(WORLD + "/entities?type=employees")).status_code == 200
            assert (await client.get(WORLD + "/entities/country-us")).status_code == 200
            organization = authority.state["world"]["company_state"]["companies"]["company-gpt"]["organization_id"]
            assert (await client.get(WORLD + "/entities/" + organization)).json()["sector"] == "AI model services"
            assert (await client.get("/v1/worlds/unknown/snapshot")).status_code == 404
            assert (await client.get(WORLD + "/entities/unknown")).status_code == 404
            packet = action(authority.state)
            result = (await client.post(WORLD + "/actions", json=packet)).json()
            assert result["status"] == "accepted" and result["model_reply"] and result["trace_id"]
            before = deepcopy(authority.state)
            assert (await client.post(WORLD + "/reset", headers={"X-World-Generation": "-1"})).status_code == 409
            assert (await client.post(WORLD + "/actions", json=packet)).json() == result
            assert authority.state == before
            conflicting = {**packet, "payload": {"topic": "job", "source_event_id": ""}}
            assert (await client.post(WORLD + "/actions", json=conflicting)).json()["reason_code"] == "action_id_conflict"
            assert authority.state == before
            root = result["committed_event_ids"][0]
            packet = action(authority.state, "act-report", "resident.request", payload={"topic": "report", "source_event_id": root})
            assert (await client.post(WORLD + "/actions", json=packet)).json()["status"] == "accepted"
            assert len(authority.state["society"]["tickets"]) == 1
            advance = action(authority.state, "act-advance", "simulation.advance", "district-zero", {"minutes": 3})
            assert (await client.post(WORLD + "/actions", json=advance)).json()["status"] == "accepted"
            assert any(e["event_type"] == "resident.responded" for e in authority.state["events"])
            assert (await client.get(WORLD + "/events?after=0&limit=1")).json()["next_cursor"] == 1
            assert (await client.get(WORLD + "/events?after=999999")).json()["resync_required"]
            assert (await client.get(WORLD + "/events?limit=1001")).status_code == 422
            saved = (await client.post(WORLD + "/snapshots")).json()["snapshot"]
            assert (await client.post(WORLD + "/control", json={"paused": True, "simulation_speed": 4})).status_code == 200
            frozen = deepcopy(authority.state)
            await authority.tick()
            assert authority.state == frozen
            wrong_world = deepcopy(saved)
            wrong_world["world"]["world_id"] = "another-world"
            assert (await client.post(WORLD + "/restore", json={"snapshot": wrong_world})).status_code == 422
            assert authority.state == frozen
            assert (await client.post(WORLD + "/control", json={"simulation_speed": 7})).status_code == 422
            invalid = deepcopy(saved)
            invalid["revision"] = -1
            assert (await client.post(WORLD + "/restore", json={"snapshot": invalid})).status_code == 422
            assert authority.state == frozen
            assert (await client.post(WORLD + "/reset")).status_code == 200
            assert authority.state["events"] == [] and authority.generation == 1
            saved["simulation_speed"] = 1.0  # Godot parses JSON numbers as floats.
            assert (await client.post(WORLD + "/restore", json={"snapshot": saved})).status_code == 200
            assert authority.state == saved and authority.generation == 2
            assert (await client.get("/v1/models")).json()["active_gateway"] == "MockProvider"
            assert (await client.get("/v1/models/traces")).json()["traces"]
            # Retain a real server packet for the Godot cache/authority checks.
            artifacts = ROOT / "artifacts/backend"
            artifacts.mkdir(parents=True, exist_ok=True)
            (artifacts / "contract_fixture.json").write_text(json.dumps(authority.envelope(), indent=2))
    run(scenario())

@pytest.mark.parametrize("kind,target,payload", [
    ("company.request", "company-gpt", {"kind": "support", "text": "Synthetic request"}),
    ("facility.scenario.start", "WTP-001", {"scenario_id": "WTP-DEP-01", "variant": "backup_unavailable"}),
    ("facility.advisory.set", "WTP-001", {"enabled": False}),
    ("simulation.advance", "district-zero", {"minutes": 3}),
    ("conversation.start", "r-daniel", {"topic": "greeting", "source_event_id": ""})])
def test_local_remote_deterministic_parity(kind, target, payload):
    async def scenario():
        local = Worker()
        async with api() as (client, authority, app):
            try:
                await local.start()
                packet = action(authority.state, type=kind, target=target, payload=payload)
                local_response = await local.call("action", action=packet)
                remote_response = (await client.post(WORLD + "/actions", json=packet)).json()
                assert remote_response["status"] == "accepted"
                assert remote_response["status"] == local_response["result"]["status"]
                assert remote_response["committed_event_ids"] == local_response["result"]["committed_event_ids"]
                for field in ("world", "events", "society", "tick", "sim_time", "revision", "actions"):
                    assert authority.state[field] == local_response["snapshot"][field], field
                await authority.tick()
                stepped = await local.call("tick")
                for field in ("world", "events", "society", "tick", "sim_time", "revision"):
                    assert authority.state[field] == stepped["snapshot"][field], field
            finally:
                await local.close()
    run(scenario())

class BadProvider:
    def __init__(self, kind): self.kind = kind
    async def infer(self, context):
        if self.kind == "timeout": await asyncio.sleep(1)
        if self.kind == "failure": raise ConnectionError("private host secret should not be logged")
        if self.kind == "malformed": return {"text": 5}
        if self.kind == "tool": return {"text": "Done", "proposed_actions": [{"tool": "facility.change", "target_id": "WTP-001"}]}
        return {"text": "Done", "proposed_actions": [{"tool": "ticket.propose", "target_id": "r-sarah", "source_event_id": "evt-000001"}]}

@pytest.mark.parametrize("kind", ["timeout", "failure", "malformed", "tool", "cross_scope"])
def test_inference_failure_cannot_mutate_world(kind):
    async def scenario():
        gateway = Gateway(BadProvider(kind), timeout=0.04)
        async with api(gateway) as (client, authority, app):
            before = deepcopy(authority.state)
            response = (await client.post(WORLD + "/actions", json=action(authority.state))).json()
            assert response["status"] == "rejected"
            assert response["committed_event_ids"] == []
            assert authority.state == before
            assert "secret" not in json.dumps(list(gateway.traces))
    run(scenario())

def test_context_budget_and_retries():
    class InspectProvider(MockProvider):
        contexts = []
        attempts = 0
        async def infer(self, context):
            self.contexts.append(context)
            self.attempts += 1
            if self.attempts == 1: raise ConnectionError("transient")
            return await super().infer(context)
    async def scenario():
        provider = InspectProvider()
        gateway = Gateway(provider, calls_per_minute=1)
        async with api(gateway) as (client, authority, app):
            result = (await client.post(WORLD + "/actions", json=action(authority.state))).json()
            assert result["status"] == "accepted" and provider.attempts == 2
            context = provider.contexts[0]
            assert context["synthetic"] and context["resident_id"] == "r-daniel"
            assert "world" not in context and len(context["memories"]) <= 8
            before = deepcopy(authority.state)
            result = (await client.post(WORLD + "/actions", json=action(authority.state, "act-second", target="r-sarah"))).json()
            assert result["reason_code"] == "inference_budget_exhausted"
            assert authority.state == before
    run(scenario())

@pytest.mark.parametrize("url", ["https://public.example", "http://192.168.1.1:11434", "http://user:pass@localhost:11434", "http://localhost:11434/private"])
def test_provider_egress_denied(monkeypatch, url):
    monkeypatch.setenv("OLLAMA_URL", url)
    monkeypatch.setenv("OLLAMA_MODEL", "synthetic-test")
    with pytest.raises(ValueError): OllamaProvider()

def test_http_session_scope(monkeypatch):
    async def scenario():
        async with api() as (client, authority, app):
            before = deepcopy(authority.state)
            assert (await client.post(WORLD + "/reset", headers={"Origin": "https://untrusted.example"})).status_code == 403
            assert (await client.get("/health", headers={"Host": "untrusted.example"})).status_code == 403
            monkeypatch.setenv("AI_CIV_BACKEND_TOKEN", "local-test-token")
            assert (await client.post(WORLD + "/reset")).status_code == 403
            assert (await client.get("/health", headers={"Authorization": "Bearer local-test-token"})).status_code == 200
            assert authority.state == before
    run(scenario())

def test_only_one_server_authority(tmp_path):
    async def scenario():
        lease = tmp_path / "authority.lock"
        first = create_app(ticking=False, lease_path=lease)
        second = create_app(ticking=False, lease_path=lease)
        async with first.router.lifespan_context(first):
            with pytest.raises(RuntimeError, match="already running"):
                async with second.router.lifespan_context(second):
                    pass
            assert first.state.authority.worker.process.returncode is None
        async with second.router.lifespan_context(second):
            assert second.state.authority.state["tick"] == 0
    run(scenario())

def test_synthetic_context_excludes_free_text_and_other_memories():
    class InspectProvider(MockProvider):
        contexts = []
        async def infer(self, context):
            self.contexts.append(context)
            return await super().infer(context)
    async def scenario():
        provider = InspectProvider()
        async with api(Gateway(provider)) as (client, authority, app):
            assert (await client.post(WORLD + "/actions", json=action(authority.state, "company-first", "company.talk", "company-gpt-manager", {"text": "private-sentinel"}))).json()["status"] == "accepted"
            assert (await client.post(WORLD + "/actions", json=action(authority.state, "company-second", "company.talk", "company-gpt-manager", {"text": "private-sentinel", "topic": "private-sentinel"}))).json()["status"] == "accepted"
            assert "private-sentinel" not in json.dumps(provider.contexts)
            before = len(provider.contexts)
            result = (await client.post(WORLD + "/actions", json=action(authority.state, "bad-topic", payload={"topic": "private-sentinel"}))).json()
            assert result["status"] == "rejected" and len(provider.contexts) == before
    run(scenario())

def test_local_provider_wire_and_limits(monkeypatch):
    monkeypatch.setenv("OLLAMA_URL", "http://127.0.0.1:11434")
    monkeypatch.setenv("OLLAMA_MODEL", "installed-synthetic-model")
    real_client = httpx.AsyncClient
    requests = []
    def respond(request):
        requests.append(request)
        return httpx.Response(200, json={"message": {"content": json.dumps({"text": "Synthetic response", "proposed_actions": []})}})
    monkeypatch.setattr(httpx, "AsyncClient", lambda **kwargs: real_client(transport=httpx.MockTransport(respond), **kwargs))
    async def scenario():
        gateway = Gateway(OllamaProvider())
        context = {"resident_id": "r-daniel", "synthetic": True, "topic": "job"}
        result = await gateway.infer(context, "local-test")
        assert result["status"] == "proposed" and result["text"] == "Synthetic response"
        payload = json.loads(requests[0].content)
        assert requests[0].url.path == "/api/chat" and not payload["stream"]
        assert payload["options"]["num_predict"] == 512
        assert payload["format"] == ModelOutput.model_json_schema()
        assert not requests[0].headers.get("authorization")
        exhausted = await gateway.infer({**context, "large": "x" * 8192}, "over-budget")
        assert exhausted["reason_code"] == "context_budget_exhausted" and len(requests) == 1
    run(scenario())

def test_worker_failure_is_read_only():
    async def scenario():
        async with api() as (client, authority, app):
            before = deepcopy(authority.state)
            authority.worker.failed = True
            assert (await client.get("/health")).status_code == 503
            packet = action(authority.state, type="simulation.advance", target="district-zero", payload={"minutes": 1})
            assert (await client.post(WORLD + "/actions", json=packet)).status_code == 503
            assert authority.state == before
            async with SocketSession(app) as socket:
                event = await asyncio.wait_for(socket.outgoing.get(), 5)
                assert event["type"] == "websocket.close" and event["code"] == 1011
    run(scenario())

class SocketSession:
    """Actual ASGI WebSocket endpoint over queues, without TCP or worker threads."""
    def __init__(self, app, host="127.0.0.1", headers=None):
        self.app = app
        self.host = host
        self.headers = headers or []
        self.incoming = asyncio.Queue()
        self.outgoing = asyncio.Queue()
    async def __aenter__(self):
        scope = {"type": "websocket", "asgi": {"version": "3.0"}, "scheme": "ws", "path": WORLD + "/stream",
                 "raw_path": (WORLD + "/stream").encode(), "query_string": b"", "headers": self.headers,
                 "client": (self.host, 3000), "server": ("127.0.0.1", 8765), "subprotocols": [], "root_path": ""}
        self.task = asyncio.create_task(self.app(scope, self.incoming.get, self.outgoing.put))
        await self.incoming.put({"type": "websocket.connect"})
        assert (await self.outgoing.get())["type"] == "websocket.accept"
        return self
    async def receive(self):
        return json.loads((await asyncio.wait_for(self.outgoing.get(), 5))["text"])
    async def send(self, packet):
        await self.incoming.put({"type": "websocket.receive", "text": json.dumps(packet)})
    async def __aexit__(self, *args):
        await self.incoming.put({"type": "websocket.disconnect", "code": 1000})
        await asyncio.wait_for(self.task, 5)

def test_websocket_commands_cursor_and_restart():
    async def scenario():
        async with api() as (client, authority, app):
            async with SocketSession(app) as ws:
                initial = await ws.receive()
                assert initial["kind"] == "snapshot"
                command = {"schema_version": "1.0", "request_id": "socket-action", "kind": "action",
                           "authority_id": initial["authority_id"], "generation": initial["generation"],
                           "payload": action(authority.state)}
                await ws.send(command)
                committed = await ws.receive()
                assert committed["kind"] == "snapshot" and committed["snapshot"]["revision"] > 0
                result = await ws.receive()
                assert result["kind"] == "result" and result["result"]["status"] == "accepted"
                before = deepcopy(authority.state)
                await ws.send({**command, "authority_id": "obsolete"})
                assert (await ws.receive())["result"]["status"] == "rejected"
                assert authority.state == before
                await ws.send({**command, "request_id": "socket-reset", "kind": "reset", "payload": {}})
                reset = await ws.receive()
                assert reset["reset"] and reset["generation"] == 1 and reset["snapshot"]["events"] == []
                assert (await ws.receive())["result"]["status"] == "accepted"
                await ws.send(command)
                assert (await ws.receive())["result"]["status"] == "rejected"
            async with SocketSession(app) as ws:
                synced = await ws.receive()
                assert synced["generation"] == 1 and synced["snapshot"] == authority.state
                queue = asyncio.Queue(maxsize=1)
                authority.listeners.add(queue)
                authority.publish()
                authority.publish()
                assert queue.get_nowait()["kind"] == "resync_required"
                authority.listeners.discard(queue)
    run(scenario())
