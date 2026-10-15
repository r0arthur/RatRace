"""World authoring contracts, transaction boundaries and actual worker parity."""
from copy import deepcopy
import json
import pytest
from server.worker import ROOT, Worker
from server.tests.test_milestone4 import WORLD, api, action, run, SocketSession
from scripts.validate_builder import validate_fixture, validate_snapshot

API = "/v1/builder"

def example():
    return json.loads((ROOT / "config/builder_bank.json").read_text())

def request(authority, id, fixture):
    return {"request_id": id, "expected_revision": authority.state["revision"], "fixture": fixture}

def test_builder_http_lifecycle_authority_persistence_and_export():
    async def scenario():
        async with api() as (client, authority, app):
            initial = deepcopy(authority.state)
            assert (await client.get(API + "/catalog")).json()["author"]["role"] == "world_builder"
            assert (await client.get(API + "/fixture")).json()["entries"] == []
            packet = request(authority, "builder-bank", example())
            placed = (await client.post(API + "/fixture", json=packet)).json()
            assert placed["status"] == "accepted"
            assert placed["created_facility_ids"] == ["builder-community-bank"]
            assert (await client.post(API + "/fixture", json=packet)).json() == placed
            exported = (await client.get(API + "/fixture")).json()
            assert exported == example() and validate_fixture(exported) == 1
            assert validate_snapshot(authority.state) == 1
            bank = (await client.get(WORLD + "/entities/builder-community-bank")).json()
            assert bank["facility_type"] == "traditional" and bank["model_service_ids"] == []
            assert len(bank["resident_ids"]) == 2
            assert authority.state["world"]["facilities"][:len(initial["world"]["facilities"])] == initial["world"]["facilities"]
            root = (await client.post(WORLD + "/actions", json=action(authority.state, id="bank-conversation", target=bank["resident_ids"][0]))).json()["committed_event_ids"][0]
            report = action(authority.state, id="bank-concern", type="resident.request", target=bank["resident_ids"][0], payload={"topic": "report", "source_event_id": root})
            assert (await client.post(WORLD + "/actions", json=report)).json()["status"] == "accepted"
            assert list(authority.state["society"]["tickets"].values())[0]["facility_id"] == bank["id"]
            existing_society = deepcopy(authority.state["society"])
            office = example()
            office["entries"][0].update(key="model-office", plot_id="district-north-east", facility_type="ai_native", model_service_ids=["model-novamind-mock"])
            assert (await client.post(API + "/fixture", json=request(authority, "office", office))).json()["status"] == "accepted"
            assert authority.state["society"]["tickets"] == existing_society["tickets"]
            assert authority.state["society"]["conversations"] == existing_society["conversations"]
            for id, record in existing_society["residents"].items(): assert authority.state["society"]["residents"][id] == record
            exported = (await client.get(API + "/fixture")).json()
            saved = deepcopy(authority.state)
            assert validate_snapshot(saved) == 2
            assert (await client.post(WORLD + "/restore", json={"snapshot": saved})).status_code == 200
            assert authority.state == saved
            corrupt = deepcopy(saved)
            corrupt["world"]["builder_state"]["entries"]["community-bank"]["staff"][0]["brain_model_id"] = "private-model"
            assert (await client.post(WORLD + "/restore", json={"snapshot": corrupt})).status_code == 422
            assert authority.state == saved
            assert (await client.post(WORLD + "/reset")).status_code == 200
            assert (await client.get(API + "/fixture")).json()["entries"] == []
            assert (await client.post(API + "/fixture", json=request(authority, "import", exported))).json()["status"] == "accepted"
            assert (await client.get(API + "/fixture")).json() == exported
            path = ROOT / "artifacts/builder"
            (path / "backend_fixture.json").write_text(json.dumps(exported, indent=2))
            (path / "backend_snapshot.json").write_text(json.dumps(authority.state, indent=2))
    run(scenario())

@pytest.mark.parametrize("change", ["actor", "unknown_type", "traditional_core", "unknown_brain", "unknown_plot", "unknown_provider", "service_mismatch", "host_file", "runtime_state", "unknown_challenge", "empty_staff", "schedule", "duplicate_plot", "unknown_field"])
def test_builder_contract_and_policy_fail_closed(change):
    async def scenario():
        async with api() as (client, authority, app):
            fixture = example()
            entry = fixture["entries"][0]
            if change == "unknown_type": entry["facility_type"] = "other"
            if change == "traditional_core": entry["model_service_ids"] = ["model-maintenance-mock"]
            if change == "unknown_brain": entry["staff"][0]["brain_model_id"] = "foreign"
            if change == "unknown_plot": entry["plot_id"] = "ocean"
            if change == "unknown_provider": entry["dependencies"][0]["provider_facility_id"] = "https://external.example"
            if change == "service_mismatch": entry["dependencies"][0]["service"] = "water"
            if change == "host_file": entry["config_ref"] = "/etc/passwd"
            if change == "runtime_state": entry["process_state"] = {"service_capacity_pct": 0}
            if change == "unknown_challenge": entry["research_scenario_ids"] = ["external"]
            if change == "empty_staff": entry["staff"] = []
            if change == "schedule": entry["staff"][0]["schedule"]["shift_end"] = "02:00"
            if change == "duplicate_plot": fixture["entries"].append({**deepcopy(entry), "key": "collision"})
            if change == "unknown_field": fixture["credentials"] = "synthetic-rejected"
            packet = request(authority, "invalid", fixture)
            before = deepcopy(authority.state["world"])
            if change == "actor":
                packet["actor_id"] = "visitor"
                assert (await client.post(API + "/fixture", json=packet)).status_code == 422
            else:
                assert (await client.post(API + "/fixture", json=packet)).json()["status"] == "rejected"
            assert authority.state["world"] == before
    run(scenario())

def test_builder_atomic_batch_and_stale_authority():
    async def scenario():
        async with api() as (client, authority, app):
            assert (await client.post(API + "/fixture", json=request(authority, "first", example()))).json()["status"] == "accepted"
            batch = example()
            new = deepcopy(batch["entries"][0])
            new.update(key="new-office", plot_id="district-north-east")
            batch["entries"][0]["facility_name"] = "Conflicting existing name"
            batch["entries"].insert(0, new)
            before = deepcopy(authority.state["world"])
            assert (await client.post(API + "/fixture", json=request(authority, "batch", batch))).json()["status"] == "rejected"
            assert authority.state["world"] == before
            assert (await client.post(API + "/fixture", headers={"X-World-Generation": "-1"}, json=request(authority, "stale", {**example(), "entries": [new]}))).status_code == 409
            assert authority.state["world"] == before
    run(scenario())

def test_builder_local_remote_worker_parity_and_websocket_commit():
    async def scenario():
        local = Worker()
        async with api() as (client, authority, app):
            try:
                await local.start()
                packet = action(authority.state, id="builder-ws", type="builder.apply", target="district-zero", payload={"fixture": example()})
                offline = await local.call("action", action=packet)
                async with SocketSession(app) as socket:
                    await socket.receive()
                    await socket.send({"schema_version": "1.0", "request_id": "builder-ws", "kind": "action", "authority_id": authority.authority_id, "generation": authority.generation, "payload": packet})
                    messages = [await socket.receive(), await socket.receive()]
                    result = next(m for m in messages if m["kind"] == "result")
                    assert result["result"] == offline["result"]
                    assert result["snapshot"] == authority.state == offline["snapshot"]
                    assert validate_snapshot(result["snapshot"]) == 1
            finally:
                await local.close()
    run(scenario())
