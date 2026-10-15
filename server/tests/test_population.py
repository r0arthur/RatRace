from collections import OrderedDict
from copy import deepcopy
import json
import sqlite3
import pytest
from server.contracts import Action
from pydantic import ValidationError
from server.storage import DurableStore
from server.tests.test_milestone4 import WORLD, action, api, run
from server.tests.test_region_workers import workers_api
from server.worker import ROOT

PEOPLE = json.loads((ROOT / "config/population_simulation.json").read_text())["people"]
PERSON = PEOPLE[0]

def talk(authority, topic="work", id="personal-work"):
    return Action.model_validate(action(authority.state, id, "population.talk", PERSON["id"], {"topic": topic}))

def test_population_projection_requests_retry_and_private_replay():
    async def scenario():
        async with api() as (client, authority, _):
            assert len((await client.get("/v1/population")).json()["people"]) == 24
            assert len((await client.get("/v1/population?region_id=" + PERSON["region_id"])).json()["people"]) == 2
            assert (await client.get("/v1/population?region_id=unknown")).status_code == 422
            assert len((await client.get(WORLD + "/entities?type=population")).json()["entities"]) == 24
            assert (await client.get(WORLD + "/entities/" + PERSON["id"])).json()["name"] == PERSON["name"]
            facilities = deepcopy(authority.state["world"]["facilities"])
            packet = talk(authority)
            result = await authority.submit(packet)
            assert result["status"] == "accepted" and PERSON["name"] in result["reply"]
            saved = deepcopy(authority.state)
            assert await authority.submit(packet) == result and authority.state == saved
            await authority.submit(talk(authority, "check_in", "message"))
            for _ in range(2): await authority.tick()
            assert authority.entity(PERSON["id"])["rapport"] == 1
            assert authority.entity(PERSON["peer_id"])["memories"][-1]["verification"] == "approved_colleague_message"
            assert authority.state["world"]["facilities"] == facilities
            before = deepcopy(authority.state)
            await authority.call("region_compare", region_id="region-paris", scenario_id="REGION-GRID-01")
            assert authority.state == before
    run(scenario())

@pytest.mark.parametrize("change", [{"target_id": "unknown"}, {"actor_id": "r-daniel"}, {"payload": {"topic": "equipment.change"}},
                                    {"payload": {"topic": "work", "host_command": "invented"}}, {"payload": {"topic": 3}}])
def test_population_requests_cannot_expand_scope(change):
    async def scenario():
        async with api() as (_, authority, _):
            packet = talk(authority).model_dump()
            packet.update(change)
            before = deepcopy(authority.state["world"])
            events = deepcopy(authority.state["events"])
            if change.get("actor_id"):
                with pytest.raises(ValidationError): Action.model_validate(packet)
                return
            result = await authority.submit(Action.model_validate(packet))
            assert result["status"] == "rejected"
            assert authority.state["world"] == before and authority.state["events"] == events
    run(scenario())

def test_population_pending_messages_memories_and_breaks_survive_durable_restart(tmp_path):
    async def scenario():
        path = tmp_path / "world.sqlite3"
        async with workers_api(path) as (authority, _):
            packet = talk(authority, "check_in", "durable-message")
            result = await authority.submit(packet)
            await authority.submit(talk(authority, "break", "durable-break"))
            await authority.tick()
            saved = deepcopy(authority.state)
            assert authority.entity(PERSON["id"])["state"] == "RESTING"
        async with workers_api(path) as (authority, _):
            assert authority.state == saved and authority.recovered
            assert await authority.submit(packet) == result
            await authority.tick()
            assert authority.entity(PERSON["id"])["rapport"] == 1
            await authority.tick()
            assert authority.entity(PERSON["id"])["state"] == "WORKING"
            output = ROOT / "artifacts/population"
            (output / "backend_snapshot.json").write_text(json.dumps(authority.envelope(), indent=2))
    run(scenario())

def test_version_eight_checkpoint_migrates_once_and_preserves_archived_evidence(tmp_path):
    async def scenario():
        path = tmp_path / "world.sqlite3"
        legacy = json.loads((ROOT / "artifacts/population/legacy_v8.json").read_text())
        storage = DurableStore(path)
        storage.open()
        storage.commit(legacy, 0, OrderedDict(), "legacy_initialize")
        tip = storage.commit_id
        storage.close()
        async with workers_api(path) as (authority, _):
            assert authority.recovered and authority.state["save_version"] == 10
            assert authority.state["events"] == legacy["events"] and authority.state["actions"] == legacy["actions"]
            assert authority.state["world"]["population_state"]["origin_revision"] == legacy["revision"]
            assert authority.storage.commit_id == tip + 1 and authority.storage.epoch == 0
            assert authority.storage.page(0, 0, 1000)["events"] == legacy["events"]
            saved = deepcopy(authority.state)
        async with workers_api(path) as (authority, _):
            assert authority.state == saved and authority.storage.commit_id == tip + 1
    run(scenario())

@pytest.mark.parametrize("corruption", ["memory", "relationship", "peer_due", "capacity", "missing_state"])
def test_forged_personal_state_restore_is_atomic(corruption):
    async def scenario():
        async with api() as (client, authority, _):
            await authority.submit(talk(authority))
            saved = deepcopy(authority.state)
            invalid = deepcopy(saved)
            record = invalid["world"]["population_state"]["people"][PERSON["id"]]
            if corruption == "memory": record["memories"][0]["summary"] = "invented"
            elif corruption == "relationship": record["rapport"] = 5
            elif corruption == "peer_due": record["peer_due"] = invalid["sim_time"] + 2
            elif corruption == "capacity": record["capacity_pct"] = 100
            else: del invalid["world"]["population_state"]
            response = await client.post(WORLD + "/restore", json={"snapshot": invalid})
            assert response.status_code == 422 and authority.state == saved
    run(scenario())

def test_autonomous_population_matches_country_workers_and_local_clock():
    async def scenario():
        async with workers_api(mode="countries") as (distributed, _):
            async with workers_api(mode="local") as (local, _):
                for authority in (local, distributed):
                    packet = Action.model_validate(action(authority.state, "afternoon", "simulation.advance", "district-zero", {"minutes": 270}))
                    await authority.submit(packet)
                assert distributed.state == local.state
                for _ in range(4):
                    await local.tick()
                    await distributed.tick()
                    assert distributed.state == local.state
                    assert distributed.population_projection == local.population_projection
                assert any(event["event_type"] == "population.checkin_completed" for event in local.state["events"])
    run(scenario())
