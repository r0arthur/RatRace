from copy import deepcopy
import json
import pytest
from server.contracts import Action
from server.tests.test_milestone4 import WORLD, action, api, run
from server.tests.test_region_workers import workers_api
from server.tests.test_durability_streaming import RegionSocket, subscription
from server.worker import ROOT

CITY = "region-harbor-reach"
SCENARIO = "REGION-CAPACITY-01"

async def start(authority, city=CITY, defense=False, id="capacity-start"):
    packet = Action.model_validate(action(authority.state, id, "regional.start", city, {"scenario_id": SCENARIO, "defense_enabled": defense}))
    result = await authority.submit(packet)
    assert result["status"] == "accepted"
    return packet, result

def test_capacity_http_scope_metrics_and_private_comparison():
    async def scenario():
        async with api() as (client, authority, _):
            assert SCENARIO in {row["id"] for row in (await client.get("/v1/regions/catalog")).json()["scenarios"]}
            before = deepcopy(authority.state)
            response = await client.post("/v1/regions/" + CITY + "/comparison", json={"request_id": "capacity-compare", "expected_revision": authority.state["revision"], "scenario_id": SCENARIO})
            assert response.status_code == 200
            report = response.json()
            assert all(case["replay"]["matches"] for case in report["cases"])
            assert report["cases"][1]["metrics"]["capacity"]["recovery_minutes"] == 8
            assert report["cases"][2]["metrics"]["capacity"]["recovery_minutes"] == 15
            assert authority.state == before
            packet, result = await start(authority)
            assert await authority.submit(packet) == result
            for _ in range(8): await authority.tick()
            row = (await client.get("/v1/regions/" + CITY)).json()
            assert row["values"]["capacities"]["electricity"] == 100 and row["values"]["capacities"]["water"] == 60
            assert row["process"]["queues"]["business"]["pending"] == 290
            assert row["process"]["mass_balance_ok"] and len(row["process"]["history"]) == 9
            path = ROOT / "artifacts/capacity"
            (path / "backend_comparison.json").write_text(json.dumps(report, indent=2))
    run(scenario())

@pytest.mark.parametrize("field,value", [("capacity_pct", 90), ("target_url", "https://external.example"), ("buffer_units", 9999)])
def test_capacity_parameters_are_fixed_and_not_user_commands(field, value):
    async def scenario():
        async with api() as (client, authority, _):
            before = deepcopy(authority.state)
            response = await client.post("/v1/regions/" + CITY + "/exercises", json={"request_id": "capacity-invalid", "expected_revision": authority.state["revision"], "scenario_id": SCENARIO, "defense_enabled": False, field: value})
            assert response.status_code == 422 and authority.state == before
    run(scenario())

def test_country_capacity_workers_match_every_local_snapshot_and_event():
    async def scenario():
        async with workers_api() as (distributed, _):
            async with workers_api(mode="local") as (local, _):
                for index, city in enumerate([CITY, "region-paris", "region-hangzhou", "region-san-francisco"]):
                    for authority in (local, distributed): await start(authority, city, bool(index % 2), "country-" + str(index))
                for _ in range(18):
                    await local.tick()
                    await distributed.tick()
                    assert local.state == distributed.state
                    assert local.region_projection == distributed.region_projection
                assert all(row["phase"] == "RESOLVED" for row in distributed.state["world"]["regional_state"]["runs"].values())
                assert all(row["completed_jobs"] > 0 for row in distributed.worker_status()["workers"])
                (ROOT / "artifacts/capacity/worker_parity.json").write_text(json.dumps({"matched_full_snapshots": 18, "matched_event_sequences": 18, "countries": 4, "status": distributed.worker_status()}, indent=2))
    run(scenario())

def test_capacity_recovery_survives_durable_restart_and_pure_worker_exit(tmp_path):
    async def scenario():
        path = tmp_path / "world.sqlite3"
        async with workers_api(path) as (authority, _):
            packet, result = await start(authority)
            for _ in range(8): await authority.tick()
            saved = deepcopy(authority.state)
            assert authority.region_projection["runs"]["REG-0001"]["phase"] == "RECOVERING"
        async with workers_api(path) as (authority, _):
            assert authority.recovered and authority.state == saved
            assert await authority.submit(packet) == result
            worker = authority.region_workers.workers["country-coastal"]
            worker.process.kill()
            await worker.process.wait()
            await authority.tick()
            assert authority.state["tick"] == saved["tick"] + 1 and authority.region_workers.restarts["country-coastal"] == 1
            for _ in range(7): await authority.tick()
            row = next(row for row in authority.region_projection["regions"] if row["id"] == CITY)
            assert row["process"]["elapsed_minutes"] == 15 and row["process"]["care_unserved_units"] == 80
            assert row["process"]["queues"]["business"]["pending"] == 0
            (ROOT / "artifacts/capacity/backend_snapshot.json").write_text(json.dumps(authority.envelope(), indent=2))
    run(scenario())

@pytest.mark.parametrize("corruption", ["projection", "assumptions", "digest", "minimum", "delivery"])
def test_capacity_tamper_rejection_is_atomic(corruption):
    async def scenario():
        async with api() as (client, authority, _):
            await start(authority, defense=True)
            for _ in range(4): await authority.tick()
            saved = deepcopy(authority.state)
            invalid = deepcopy(saved)
            runtime = invalid["world"]["regional_state"]
            if corruption == "projection": runtime["regions"][CITY]["values"]["capacities"]["water"] = 100
            elif corruption == "minimum": runtime["runs"]["REG-0001"]["minimum_capacity_pct"]["water"] = 100
            elif corruption == "delivery": runtime["runs"]["REG-0001"]["support_delivered_at"] = 1
            elif corruption == "digest": invalid["events"][0]["payload"]["process_model_digest"] = "invented"
            else: invalid["events"][0]["payload"]["process_model"]["buffer_capacity_units"] += 1
            response = await client.post(WORLD + "/restore", json={"snapshot": invalid})
            assert response.status_code == 422 and authority.state == saved
    run(scenario())

def test_capacity_subscription_carries_bounded_confirmed_history():
    async def scenario():
        async with api() as (_, authority, app):
            async with RegionSocket(app) as ws:
                await ws.receive()
                await ws.send(subscription([CITY]))
                baseline = await ws.receive()
                await start(authority)
                first = await ws.receive()
                packets = [baseline, first]
                for _ in range(8):
                    await authority.tick()
                    packets.append(await ws.receive())
                row = packets[-1]["regions"][0]
                assert row["process"]["elapsed_minutes"] == 8 and len(row["process"]["history"]) == 9
                assert len(json.dumps(packets[-1]).encode()) < 65536
                assert "snapshot" not in packets[-1] and "events" not in packets[-1]
                (ROOT / "artifacts/capacity/stream_fixture.json").write_text(json.dumps({"packets": packets, "world_envelope": authority.envelope()}, indent=2))
    run(scenario())
