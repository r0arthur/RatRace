"""Actual authority exercises, private comparisons and scoped snapshot restoration."""
from copy import deepcopy
import json
import pytest
from server.worker import ROOT, Worker
from server.tests.test_milestone4 import WORLD, api, action, run, SocketSession
from server.tests.test_builder import example
from scripts.validate_sectors import validate_report

API = "/v1/sectors"

def request(authority, id="sector-start", **values):
    return {"request_id": id, "expected_revision": authority.state["revision"], **values}

def facility(authority, id):
    return next(f for f in authority.state["world"]["facilities"] if f["id"] == id)

async def bank(client, authority):
    result = await client.post("/v1/builder/fixture", json=request(authority, "bank", fixture=example()))
    assert result.json()["status"] == "accepted"

def test_sector_http_lifecycle_persistence_and_scoped_recovery():
    async def scenario():
        async with api() as (client, authority, app):
            assert (await client.get(API + "/catalog")).json()["controller"]["role"] == "exercise_controller"
            assert (await client.get(API + "/status")).json()["sector_state"]["sequence"] == 0
            await bank(client, authority)
            packet = request(authority, defense_enabled=False)
            result = (await client.post(API + "/exercises", json=packet)).json()
            assert result["status"] == "accepted"
            assert (await client.post(API + "/exercises", json=packet)).json() == result
            assert facility(authority, "builder-community-bank")["process_state"]["service_capacity_pct"] == 0
            assert facility(authority, "builder-community-bank")["model_service_ids"] == []
            advance = action(authority.state, "six-minutes", "simulation.advance", "district-zero", {"minutes": 6})
            assert (await client.post(WORLD + "/actions", json=advance)).json()["status"] == "accepted"
            assert facility(authority, "HSP-001")["process_state"]["service_capacity_pct"] == 60
            runtime = (await client.get(API + "/status")).json()["sector_state"]
            incident = next(iter(runtime["incidents"].values()))
            assert incident["severity"] == "major" and "HSP-001" in incident["affected_entity_ids"]
            assert any(r["completed_event_id"] for r in runtime["responses"].values())
            saved = deepcopy(authority.state)
            assert saved["save_version"] == 10
            assert (await client.post(WORLD + "/restore", json={"snapshot": saved})).status_code == 200
            assert authority.state == saved
            (ROOT / "artifacts/sectors/backend_snapshot.json").write_text(json.dumps(saved, indent=2))
            assert (await client.post(API + "/recover", json=request(authority, "recover"))).json()["status"] == "accepted"
            advance = action(authority.state, "recover-minutes", "simulation.advance", "district-zero", {"minutes": 28})
            assert (await client.post(WORLD + "/actions", json=advance)).json()["status"] == "accepted"
            assert next(iter(authority.state["world"]["sector_state"]["incidents"].values()))["state"] == "RESOLVED"
            assert facility(authority, "builder-community-bank")["process_state"]["simulation_mode"] == "configuration_only"
            assert not authority.gateway.traces  # Service effects never need inference.
            assert (await client.post(WORLD + "/reset")).status_code == 200
            assert (await client.get(API + "/status")).json()["sector_state"]["sequence"] == 0
    run(scenario())

@pytest.mark.parametrize("field,value", [("scenario_id", "external"), ("defense_enabled", 1), ("include_builder", "true"), ("expected_revision", True), ("actor_id", "visitor"), ("host_command", "execute")])
def test_sector_strict_contract(field, value):
    async def scenario():
        async with api() as (client, authority, app):
            before = deepcopy(authority.state)
            assert (await client.post(API + "/exercises", json={**request(authority), field: value})).status_code == 422
            assert authority.state == before
    run(scenario())

@pytest.mark.parametrize("scenario_id", ["GRID-01", "COMMS-01"])
def test_private_sector_comparison_measured_replay_and_unchanged_authority(scenario_id):
    async def scenario():
        async with api() as (client, authority, app):
            await bank(client, authority)
            before = deepcopy(authority.state)
            generation = authority.generation
            report = (await client.post(API + "/comparison", json=request(authority, "compare", scenario_id=scenario_id))).json()
            assert validate_report(report) == 3
            assert authority.state == before and authority.generation == generation
            cases = {c["variant"]: c for c in report["cases"]}
            disabled = cases["defense_disabled"]["metrics"]["minimum_capacity_pct"]
            enabled = cases["defense_enabled"]["metrics"]["minimum_capacity_pct"]
            assert disabled["builder-community-bank"] == 0
            if scenario_id == "GRID-01":
                assert disabled["HSP-001"] == 60 and enabled["HSP-001"] == 100 and enabled["builder-community-bank"] == 100
            else:
                assert disabled["HSP-001"] == enabled["HSP-001"] == 100
                assert enabled["builder-community-bank"] == 0  # No telecom redundancy was declared.
            name = "backend_comparison.json" if scenario_id == "GRID-01" else "backend_telecom_comparison.json"
            (ROOT / "artifacts/sectors" / name).write_text(json.dumps(report, indent=2))
    run(scenario())

@pytest.mark.parametrize("tamper", ["availability", "missing_edge", "severity", "response_actor", "malformed_evidence"])
def test_sector_restore_rejects_forged_evidence_atomically(tamper):
    async def scenario():
        async with api() as (client, authority, app):
            await bank(client, authority)
            assert (await client.post(API + "/exercises", json=request(authority, defense_enabled=False))).json()["status"] == "accepted"
            await authority.tick()
            saved = deepcopy(authority.state)
            invalid = deepcopy(saved)
            runtime = invalid["world"]["sector_state"]
            if tamper == "availability": runtime["services"]["CIV-001"]["values"]["service_capacity_pct"] = 100
            if tamper == "missing_edge": runtime["graph"].pop()
            if tamper == "severity": next(iter(runtime["incidents"].values()))["severity"] = "critical"
            if tamper == "malformed_evidence": next(iter(runtime["incidents"].values()))["evidence_ids"] = [{}]
            if tamper == "response_actor":
                event = next(e for e in invalid["events"] if e["event_type"] == "sector.response_completed")
                event["actor_id"] = "r-daniel"
            assert (await client.post(WORLD + "/restore", json={"snapshot": invalid})).status_code == 422
            assert authority.state == saved
            assert (await client.post(WORLD + "/restore", json={"snapshot": saved})).status_code == 200
    run(scenario())

def test_sector_stale_authority_active_topology_and_worker_failure():
    async def scenario():
        async with api() as (client, authority, app):
            await bank(client, authority)
            before = deepcopy(authority.state)
            assert (await client.post(API + "/comparison", json=request(authority, expected_revision=0))).status_code == 409
            assert (await client.post(API + "/exercises", headers={"X-World-Generation": "-1"}, json=request(authority))).status_code == 409
            assert authority.state == before
            assert (await client.post(API + "/exercises", json=request(authority))).json()["status"] == "accepted"
            world = deepcopy(authority.state["world"])
            result = (await client.post("/v1/builder/fixture", json=request(authority, "locked", fixture=example()))).json()
            assert result["reason_code"] == "active_sector_exercise_requires_fixed_topology" and authority.state["world"] == world
            authority.worker.failed = True
            frozen = deepcopy(authority.state)
            assert (await client.post(API + "/recover", json=request(authority, "failure"))).status_code == 503
            assert authority.state == frozen
    run(scenario())

def test_sector_local_remote_worker_parity_and_websocket_commit():
    async def scenario():
        local = Worker()
        async with api() as (client, authority, app):
            try:
                await local.start()
                await bank(client, authority)
                assert (await local.call("restore", snapshot=authority.state))["error"] == ""
                packet = action(authority.state, "sector-ws", "sector.start", "district-zero", {"scenario_id": "GRID-01", "defense_enabled": False, "include_builder": True})
                offline = await local.call("action", action=packet)
                async with SocketSession(app) as socket:
                    await socket.receive()
                    await socket.send({"schema_version": "1.0", "request_id": "sector-ws", "kind": "action", "authority_id": authority.authority_id, "generation": authority.generation, "payload": packet})
                    messages = [await socket.receive(), await socket.receive()]
                    result = next(m for m in messages if m["kind"] == "result")
                    assert result["result"] == offline["result"] and result["snapshot"] == authority.state == offline["snapshot"]
                await authority.tick()
                assert (await local.call("tick"))["snapshot"] == authority.state
            finally:
                await local.close()
    run(scenario())

def test_sector_comparison_after_history_and_additional_business_creation():
    async def scenario():
        async with api() as (client, authority, app):
            await bank(client, authority)
            assert (await client.post(API + "/exercises", json=request(authority, defense_enabled=False))).json()["status"] == "accepted"
            advance = action(authority.state, "complete-exercise", "simulation.advance", "district-zero", {"minutes": 32})
            assert (await client.post(WORLD + "/actions", json=advance)).json()["status"] == "accepted"
            fixture = example()
            fixture["entries"][0].update(key="a-second-bank", plot_id="district-north-east")
            assert (await client.post("/v1/builder/fixture", json=request(authority, "second-bank", fixture=fixture))).json()["status"] == "accepted"
            saved = deepcopy(authority.state)
            assert (await client.post(WORLD + "/restore", json={"snapshot": saved})).status_code == 200
            report = (await client.post(API + "/comparison", json=request(authority, "compare-history"))).json()
            assert validate_report(report) == 3 and authority.state == saved
            assert report["cases"][2]["metrics"]["organizations_affected"] == 7
    run(scenario())
