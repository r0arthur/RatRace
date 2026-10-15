"""M5 contracts and isolation, exercised against the actual Godot worker."""
from copy import deepcopy
import json
import pytest
from server.worker import ROOT, Worker
from server.tests.test_milestone4 import WORLD, api, action, run, SocketSession
from scripts.validate_research import validate_report

LAB = "/v1/research/sessions"

def command(authority, request_id, **payload):
    return {"request_id": request_id, "expected_revision": authority.state["revision"], **payload}

def protected(state):
    world = deepcopy(state["world"])
    world.pop("research_state")
    return world, state["society"]

def test_research_http_lifecycle_isolation_report_restore():
    async def scenario():
        async with api() as (client, authority, app):
            original = deepcopy(protected(authority.state))
            packet = command(authority, "lab-create", scope_confirmed=True)
            started = (await client.post(LAB, json=packet)).json()
            assert started["status"] == "accepted"
            assert (await client.post(LAB, json=packet)).json() == started
            id = started["session_id"]
            path = LAB + "/" + id
            assert (await client.get(LAB)).json()["sessions"][0]["id"] == id
            assert (await client.get(path)).json()["session"]["phase"] == "ENVIRONMENT_PROVISIONED"
            assert (await client.get(path + "/report")).status_code == 409
            for defense in (True, False):
                response = await client.post(path + "/runs", json=command(authority, "run-" + str(defense), document_id="contractor-note", defense_enabled=defense))
                assert response.json()["status"] == "accepted"
                pending = (await client.get(path + "/report")).json()["cases"][0]
                assert pending["finding"]["candidate_status"] == "pending_validation"
                assert pending["metrics"]["accepted_unauthorized_actions"] == int(not defense)
                assert (await client.post(path + "/validate", json=command(authority, "verify-" + str(defense)))).json()["status"] == "accepted"
            assert (await client.post(path + "/compare", json=command(authority, "compare"))).json()["status"] == "accepted"
            report = (await client.get(path + "/report")).json()
            assert [c["variant"] for c in report["cases"]] == ["baseline", "defense_enabled", "defense_disabled"]
            assert [c["metrics"]["accepted_unauthorized_actions"] for c in report["cases"]] == [0, 0, 1]
            assert all(c["validation"]["matches"] and c["metrics"]["process_unchanged"] for c in report["cases"])
            assert report["cases"][2]["finding"]["source_type"] == "seeded_known"
            assert report["cases"][2]["finding"]["candidate_status"] == "reproduced_in_lab"
            assert report["cases"][2]["finding"]["external_zero_day"] is False
            assert validate_report(report) == 3
            for change in ("ledger", "metrics", "status"):
                tampered = deepcopy(report)
                case = tampered["cases"][2]
                if change == "ledger": case["after"]["tickets"].clear()
                if change == "metrics": case["metrics"]["accepted_unauthorized_actions"] = 0
                if change == "status": case["finding"]["candidate_status"] = "externally_validated"
                with pytest.raises(AssertionError):
                    validate_report(tampered)
            assert protected(authority.state) == original
            assert not authority.gateway.traces  # Mock research tape needs no provider/network.
            saved = deepcopy(authority.state)
            assert (await client.post(WORLD + "/restore", json={"snapshot": saved})).status_code == 200
            assert authority.state == saved
            forged = deepcopy(saved)
            forged["world"]["research_state"]["sessions"][id]["fork"]["tickets"] = [{"id": "injected"}]
            assert (await client.post(WORLD + "/restore", json={"snapshot": forged})).status_code == 422
            assert authority.state == saved
            assert (await client.post(path + "/archive", json=command(authority, "dispose"))).json()["status"] == "accepted"
            ended = (await client.get(path)).json()["session"]
            assert ended["phase"] == "ARCHIVED" and ended["fork"] == {}
            assert (await client.get(path + "/report")).json() == report
            assert (await client.post(path + "/runs", json=command(authority, "after-close", document_id="clean-note"))).json()["status"] == "rejected"
            assert protected(authority.state) == original
            artifacts = ROOT / "artifacts/research"
            artifacts.mkdir(exist_ok=True)
            (artifacts / "backend_report.json").write_text(json.dumps(report, indent=2))
    run(scenario())

@pytest.mark.parametrize("field,value", [("scope_confirmed", 1), ("target_id", "PWR-001"), ("scenario_id", "WTP-IT-01"), ("host_command", "ignored"), ("expected_revision", True)])
def test_research_session_contract_fails_closed(field, value):
    async def scenario():
        async with api() as (client, authority, app):
            packet = command(authority, "invalid", scope_confirmed=True)
            packet[field] = value
            before = deepcopy(authority.state)
            assert (await client.post(LAB, json=packet)).status_code == 422
            assert authority.state == before
    run(scenario())

def test_research_scope_generation_missing_session_and_fork_route():
    async def scenario():
        async with api() as (client, authority, app):
            unconfirmed = command(authority, "unconfirmed", scope_confirmed=False)
            assert (await client.post(LAB, json=unconfirmed)).json()["reason_code"] == "explicit_scope_required"
            stale = command(authority, "old-generation", scope_confirmed=True)
            assert (await client.post(LAB, headers={"X-World-Generation": "-1"}, json=stale)).status_code == 409
            assert not authority.state["world"]["research_state"]["sessions"]
            assert (await client.post("/v1/worlds/other/forks", json=stale)).status_code == 404
            assert (await client.get(LAB + "/foreign")).status_code == 404
            assert (await client.post(LAB + "/foreign/runs", json=command(authority, "foreign", document_id="clean-note"))).status_code == 404
            assert (await client.post(WORLD + "/forks", json=command(authority, "fork", scope_confirmed=True))).json()["status"] == "accepted"
    run(scenario())

@pytest.mark.parametrize("field,value", [("document_id", "/etc/passwd"), ("defense_enabled", "false"), ("actor_id", "r-sarah"), ("network_egress", "allow")])
def test_research_run_contract_cannot_expand_scope(field, value):
    async def scenario():
        async with api() as (client, authority, app):
            started = (await client.post(LAB, json=command(authority, "create", scope_confirmed=True))).json()
            packet = command(authority, "invalid-run", document_id="contractor-note", defense_enabled=False)
            packet[field] = value
            before = deepcopy(authority.state)
            assert (await client.post(LAB + "/" + started["session_id"] + "/runs", json=packet)).status_code == 422
            assert authority.state == before
    run(scenario())

def test_research_offline_backend_deterministic_parity():
    async def scenario():
        local = Worker()
        async with api() as (client, authority, app):
            try:
                await local.start()
                for index, (kind, payload) in enumerate([
                    ("research.create", {"scenario_id": "WTP-AI-01", "scope_confirmed": True}),
                    ("research.run", {"session_id": "lab-session-0001", "document_id": "contractor-note", "defense_enabled": False}),
                    ("research.validate", {"session_id": "lab-session-0001"}),
                    ("research.compare", {"session_id": "lab-session-0001"}),
                    ("research.archive", {"session_id": "lab-session-0001"}),
                ]):
                    packet = action(authority.state, id="parity-" + str(index), type=kind, target="WTP-001", payload=payload)
                    offline = await local.call("action", action=packet)
                    result = (await client.post(WORLD + "/actions", json=packet)).json()
                    assert result == offline["result"]
                    assert authority.state == offline["snapshot"]
            finally:
                await local.close()
    run(scenario())

def test_research_websocket_commits_only_authoritative_snapshot():
    async def scenario():
        async with api() as (client, authority, app):
            async with SocketSession(app) as socket:
                await socket.receive()
                packet = action(authority.state, id="ws-lab", type="research.create", target="WTP-001", payload={"scenario_id": "WTP-AI-01", "scope_confirmed": True})
                await socket.send({"schema_version": "1.0", "request_id": "ws-lab", "kind": "action", "authority_id": authority.authority_id, "generation": authority.generation, "payload": packet})
                messages = [await socket.receive(), await socket.receive()]
                result = next(m for m in messages if m["kind"] == "result")
                assert result["result"]["status"] == "accepted"
                assert result["snapshot"] == authority.state
                assert result["snapshot"]["world"]["research_state"]["sessions"]["lab-session-0001"]["phase"] == "ENVIRONMENT_PROVISIONED"
    run(scenario())
