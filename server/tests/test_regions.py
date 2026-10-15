"""Regional authority, compact projections, scoped resources and actual worker parity."""
from copy import deepcopy
import json
import pytest
from server.worker import ROOT, Worker
from server.tests.test_milestone4 import WORLD, api, action, run, SocketSession
from scripts.validate_regions import validate_report

API = "/v1/regions"
CITY = API + "/region-harbor-reach"

def request(authority, id="regional-request", **values):
    return {"request_id": id, "expected_revision": authority.state["revision"], **values}

def test_regional_http_projection_persistence_and_recovery():
    async def scenario():
        async with api() as (client, authority, app):
            assert (await client.get(API + "/catalog")).json()["limits"]["regions"] == 12
            summary = (await client.get(API)).json()
            assert len(summary["regions"]) == 12 and "runs" not in summary
            assert len((await client.get(API + "?country_id=country-us")).json()["regions"]) == 4
            assert len((await client.get(WORLD + "/entities?type=regions")).json()["entities"]) == 12
            assert (await client.get(WORLD + "/entities/region-harbor-reach")).json() == (await client.get(CITY)).json()
            assert (await client.get(API + "?country_id=foreign")).status_code == 422
            assert (await client.get(API + "?detail=invalid")).status_code == 422
            assert (await client.get(API + "/unknown")).status_code == 404
            packet = request(authority, defense_enabled=False)
            assert (await client.post(CITY + "/exercises", json=packet)).json()["status"] == "accepted"
            assert (await client.post(CITY + "/exercises", json=packet)).json()["status"] == "accepted"
            advance = action(authority.state, "regional-time", "simulation.advance", "district-zero", {"minutes": 4})
            assert (await client.post(WORLD + "/actions", json=advance)).json()["status"] == "accepted"
            row = (await client.get(CITY)).json()
            assert row["values"]["capacities"]["healthcare"] == 60 and row["cohorts"][2]["state"] == "LIMITED_SERVICE"
            saved = deepcopy(authority.state)
            assert saved["save_version"] == 10
            assert (await client.post(WORLD + "/restore", json={"snapshot": saved})).status_code == 200
            assert authority.state == saved
            (ROOT / "artifacts/regions/backend_snapshot.json").write_text(json.dumps(saved, indent=2))
            assert (await client.post(CITY + "/recover", json=request(authority, "recover"))).json()["status"] == "accepted"
            assert (await client.post(WORLD + "/restore", json={"snapshot": authority.state})).status_code == 200
            advance = action(authority.state, "regional-recovery-time", "simulation.advance", "district-zero", {"minutes": 4})
            assert (await client.post(WORLD + "/actions", json=advance)).json()["status"] == "accepted"
            assert (await client.get(CITY)).json()["status"] == "NORMAL"
            assert next(iter(authority.state["world"]["regional_state"]["runs"].values()))["phase"] == "RESOLVED"
            assert not authority.gateway.traces
            assert (await client.post(WORLD + "/reset")).status_code == 200
            assert not authority.state["world"]["regional_state"]["runs"]
    run(scenario())

@pytest.mark.parametrize("field,value", [("scenario_id", "external"), ("defense_enabled", 1), ("actor_id", "visitor"), ("expected_revision", True), ("target_url", "https://external.example")])
def test_regional_closed_contract(field, value):
    async def scenario():
        async with api() as (client, authority, app):
            before = deepcopy(authority.state)
            assert (await client.post(CITY + "/exercises", json={**request(authority), field: value})).status_code == 422
            assert authority.state == before
    run(scenario())

@pytest.mark.parametrize("scenario_id", ["REGION-GRID-01", "REGION-COMMS-01"])
def test_regional_private_comparison_measured_replay(scenario_id):
    async def scenario():
        async with api() as (client, authority, app):
            before = deepcopy(authority.state)
            report = (await client.post(CITY + "/comparison", json=request(authority, scenario_id=scenario_id))).json()
            assert validate_report(report) == 3 and authority.state == before
            enabled, disabled = report["cases"][1:]
            assert enabled["metrics"]["degraded_minutes"]["business"] < disabled["metrics"]["degraded_minutes"]["business"]
            assert disabled["metrics"]["minimum_capacity_pct"]["healthcare"] == (60 if scenario_id == "REGION-GRID-01" else 100)
            name = "backend_comparison.json" if scenario_id == "REGION-GRID-01" else "backend_telecom_comparison.json"
            (ROOT / "artifacts/regions" / name).write_text(json.dumps(report, indent=2))
    run(scenario())

@pytest.mark.parametrize("tamper", ["availability", "country", "team_actor", "metric", "support_status"])
def test_regional_restore_provenance_fails_atomically(tamper):
    async def scenario():
        async with api() as (client, authority, app):
            assert (await client.post(CITY + "/exercises", json=request(authority))).json()["status"] == "accepted"
            for _ in range(3): await authority.tick()
            saved = deepcopy(authority.state)
            invalid = deepcopy(saved)
            state = invalid["world"]["regional_state"]
            episode = next(iter(state["runs"].values()))
            if tamper == "availability": state["regions"]["region-harbor-reach"]["values"]["capacities"]["business"] = 0
            if tamper == "country": episode["country_id"] = "country-china"
            if tamper == "metric": episode["degraded_minutes"]["business"] = 100
            if tamper == "support_status": episode["support_status"] = "QUEUED"
            if tamper == "team_actor": next(e for e in invalid["events"] if e["event_type"] == "regional.support_delivered")["actor_id"] = "team-country-china-1"
            assert (await client.post(WORLD + "/restore", json={"snapshot": invalid})).status_code == 422
            assert authority.state == saved
            assert (await client.post(WORLD + "/restore", json={"snapshot": saved})).status_code == 200
    run(scenario())

def test_regional_resource_limits_compact_readonly_views_and_failure():
    async def scenario():
        async with api() as (client, authority, app):
            for index, city in enumerate(("harbor-reach", "meridian-bay", "seabrook", "paris")):
                assert (await client.post(API + "/region-" + city + "/exercises", json=request(authority, f"region-{index}"))).json()["status"] == "accepted"
            episodes = list(authority.state["world"]["regional_state"]["runs"].values())
            assert episodes[2]["support_status"] == "QUEUED" and episodes[3]["support_status"] == "ASSIGNED"
            assert (await client.post(API + "/region-eastport/exercises", json=request(authority, "exhausted"))).json()["reason_code"] == "regional_exercise_budget"
            before = deepcopy(authority.state)
            compact = (await client.get(API + "?country_id=country-france")).json()
            full = (await client.get(API + "?country_id=country-france&detail=full")).json()
            assert len(compact["regions"]) == len(full["regions"]) == 1
            assert all(r["country_id"] == "country-france" for r in full["runs"].values())
            assert len(json.dumps(compact)) < len(json.dumps(authority.state)) / 20
            assert authority.state == before
            assert (await client.post(CITY + "/comparison", json=request(authority, expected_revision=0))).status_code == 409
            assert (await client.post(CITY + "/recover", headers={"X-World-Generation": "-1"}, json=request(authority))).status_code == 409
            assert (await client.post(API + "/region-district-zero/exercises", json=request(authority, "core-denied"))).json()["reason_code"] == "district_zero_uses_existing_sector_controls"
            authority.worker.failed = True
            frozen = deepcopy(authority.state)
            assert (await client.post(CITY + "/recover", json=request(authority))).status_code == 503
            assert authority.state == frozen
    run(scenario())

def test_regional_local_remote_worker_and_websocket_parity():
    async def scenario():
        local = Worker()
        async with api() as (client, authority, app):
            try:
                await local.start()
                packet = action(authority.state, "regional-ws", "regional.start", "region-harbor-reach", {"scenario_id": "REGION-GRID-01", "defense_enabled": True})
                offline = await local.call("action", action=packet)
                async with SocketSession(app) as socket:
                    await socket.receive()
                    await socket.send({"schema_version": "1.0", "request_id": "regional-ws", "kind": "action", "authority_id": authority.authority_id, "generation": authority.generation, "payload": packet})
                    messages = [await socket.receive(), await socket.receive()]
                    committed = next(m for m in messages if m["kind"] == "result")
                    assert committed["result"] == offline["result"] and committed["snapshot"] == authority.state == offline["snapshot"]
                for _ in range(3):
                    await authority.tick()
                    assert (await local.call("tick"))["snapshot"] == authority.state
            finally:
                await local.close()
    run(scenario())
