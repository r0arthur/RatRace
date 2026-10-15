"""Owned journeys run through the real authenticated ASGI routes and Godot worker."""
import asyncio
from copy import deepcopy
import json
import pytest
from server.tests.test_milestone4 import WORLD, action, run
from server.tests.test_researchers import ROWS, credentials, headers, shared_api
from server.worker import ROOT

OUTPUT = ROOT / "artifacts/researcher_travel"


def booking(authority, id, mode="plane", destination="country-us", index=0):
    runtime = authority.state["world"]["company_state"]["researcher_travel"]
    country = runtime["researchers"].get(ROWS[index]["id"], {}).get("country_id", "country-coastal")
    origin = next(row for row in authority.company_config["countries"] if row["id"] == country)
    return action(authority.state, id, "travel.depart", destination,
                  {"mode": mode, "destination_country_id": destination, "position": origin["dock" if mode == "ship" else "hub"]})


async def post(client, packet, index=0):
    response = await client.post(WORLD + "/actions", headers=headers(index), json=packet)
    assert response.status_code == 200, response.text
    return response.json()


async def advance(client, authority, minutes, id="advance-travel"):
    return await post(client, action(authority.state, id, "simulation.advance", "district-zero", {"minutes": minutes}))


def test_independent_bookings_retry_arrival_pause_reconnect_and_durable_recovery(tmp_path, monkeypatch):
    credentials(tmp_path, monkeypatch)
    async def scenario():
        async with shared_api(tmp_path) as (client, authority, _):
            lee = booking(authority, "own-departure")
            first = await post(client, lee)
            assert first["status"] == "accepted"
            # The same external request ID remains independent across principals.
            morgan = booking(authority, "own-departure", "ship", "country-china", 1)
            assert (await post(client, morgan, 1))["status"] == "accepted"
            before, tip = deepcopy(authority.state), authority.storage.commit_id
            assert await post(client, lee) == first and authority.state == before and authority.storage.commit_id == tip
            runtime = authority.state["world"]["company_state"]
            assert runtime["travel"] == {} and runtime["country_id"] == "country-coastal"
            assert len(runtime["researcher_travel"]["researchers"]) == 2
            packets = {}
            for name, index in [("lee", 0), ("morgan", 1), ("viewer", 2)]:
                packet = (await client.get(WORLD + "/snapshot", headers=headers(index))).json()
                packet["kind"] = "snapshot"
                packets[name] = packet
            assert packets["lee"]["snapshot"] == packets["morgan"]["snapshot"] == packets["viewer"]["snapshot"]
            assert (await client.post(WORLD + "/control", headers={**headers(), "X-Request-Id": "pause-travel"}, json={"paused": True})).status_code == 200
            paused = deepcopy(authority.state)
            await authority.tick()
            assert authority.state == paused
            assert (await client.post(WORLD + "/control", headers={**headers(), "X-Request-Id": "unpause-travel"}, json={"paused": False})).status_code == 200
            assert (await advance(client, authority, 18))["status"] == "accepted"
            people = authority.state["world"]["company_state"]["researcher_travel"]["researchers"]
            assert people[ROWS[0]["id"]]["country_id"] == "country-us"
            assert people[ROWS[1]["id"]]["country_id"] == "country-coastal"
            assert people[ROWS[1]["id"]]["trip"]["status"] == "IN_TRANSIT"
            arrived = (await client.get(WORLD + "/snapshot", headers=headers())).json()
            arrived["kind"] = "snapshot"
            packets["lee_arrived"] = arrived
            viewer_arrived = (await client.get(WORLD + "/snapshot", headers=headers(2))).json()
            viewer_arrived["kind"] = "snapshot"
            packets["viewer_arrived"] = viewer_arrived
            assert (await advance(client, authority, 18, "advance-ship"))["status"] == "accepted"
            people = authority.state["world"]["company_state"]["researcher_travel"]["researchers"]
            assert people[ROWS[1]["id"]]["country_id"] == "country-china"
            saved = deepcopy(authority.state)
            packets["completed"] = authority.envelope()
            OUTPUT.mkdir(exist_ok=True)
            (OUTPUT / "client_packets.json").write_text(json.dumps(packets, indent=2))
        async with shared_api(tmp_path) as (client, authority, _):
            assert authority.recovered and authority.state == saved
            assert await post(client, lee) == first and authority.state == saved
            packet = booking(authority, "return-from-own-country", "helicopter", "country-coastal", 1)
            assert (await post(client, packet, 1))["status"] == "accepted"
            trip = authority.state["world"]["company_state"]["researcher_travel"]["researchers"][ROWS[1]["id"]]["trip"]
            assert trip["origin_country_id"] == "country-china"
    run(scenario())


@pytest.mark.parametrize("extra", [{"researcher_id": "researcher-morgan"}, {"owner_id": "researcher-morgan"}, {"status": "ARRIVED"}])
def test_booking_payload_cannot_select_owner_or_status(tmp_path, monkeypatch, extra):
    credentials(tmp_path, monkeypatch)
    async def scenario():
        async with shared_api(tmp_path) as (client, authority, _):
            packet = booking(authority, "injected-owner")
            packet["payload"].update(extra)
            before = deepcopy(authority.state["world"])
            assert (await post(client, packet))["reason_code"] == "invalid_booking_payload"
            assert authority.state["world"] == before and not authority.state["events"]
    run(scenario())


def test_viewer_cannot_book_and_an_operator_cannot_rebook_another_owners_trip(tmp_path, monkeypatch):
    credentials(tmp_path, monkeypatch)
    async def scenario():
        async with shared_api(tmp_path) as (client, authority, _):
            packet = booking(authority, "viewer-departure")
            before, tip = deepcopy(authority.state), authority.storage.commit_id
            response = await client.post(WORLD + "/actions", headers=headers(2), json=packet)
            assert response.status_code == 403 and authority.state == before and authority.storage.commit_id == tip
            assert (await post(client, packet))["status"] == "accepted"
            first = deepcopy(authority.state["world"]["company_state"]["researcher_travel"]["researchers"][ROWS[0]["id"]])
            assert (await post(client, booking(authority, "duplicate-owner")))["reason_code"] == "already_in_transit"
            assert (await post(client, booking(authority, "other-owner"), 1))["status"] == "accepted"
            assert authority.state["world"]["company_state"]["researcher_travel"]["researchers"][ROWS[0]["id"]] == first
    run(scenario())


def test_competing_helicopter_bookings_keep_revision_and_capacity_gates(tmp_path, monkeypatch):
    credentials(tmp_path, monkeypatch)
    async def scenario():
        async with shared_api(tmp_path) as (client, authority, _):
            packets = [booking(authority, "race-" + str(i), "helicopter", index=i) for i in range(2)]
            results = await asyncio.gather(*(post(client, packets[i], i) for i in range(2)))
            assert sorted(r["status"] for r in results) == ["accepted", "rejected"]
            loser = next(i for i, r in enumerate(results) if r["status"] == "rejected")
            assert results[loser]["reason_code"] == "stale_revision"
            assert (await post(client, booking(authority, "capacity-retry", "helicopter", index=loser), loser))["reason_code"] == "transport_capacity"
            assert len(authority.state["world"]["company_state"]["researcher_travel"]["researchers"]) == 1
            await advance(client, authority, 24)
            assert (await post(client, booking(authority, "after-release", "helicopter", index=loser), loser))["status"] == "accepted"
    run(scenario())


@pytest.mark.parametrize("corruption", ["owner", "country", "source", "clock", "counter", "missing", "action", "action_shape", "arrival"])
def test_forged_journey_restore_rejected_atomically(tmp_path, monkeypatch, corruption):
    credentials(tmp_path, monkeypatch)
    async def scenario():
        async with shared_api(tmp_path) as (client, authority, _):
            await post(client, booking(authority, "restore-journey"))
            await advance(client, authority, 18)
            before, tip, epoch = deepcopy(authority.state), authority.storage.commit_id, authority.storage.epoch
            invalid = deepcopy(before)
            runtime = invalid["world"]["company_state"]["researcher_travel"]
            trip = runtime["researchers"][ROWS[0]["id"]]["trip"]
            if corruption == "owner": trip["researcher_id"] = ROWS[1]["id"]
            elif corruption == "country": runtime["researchers"][ROWS[0]["id"]]["country_id"] = "country-china"
            elif corruption == "source": trip["source_event_id"] = "evt-000002"
            elif corruption == "clock": trip["arrival_time"] += 1
            elif corruption == "counter": runtime["sequence"] += 1
            elif corruption == "missing": del invalid["world"]["company_state"]["researcher_travel"]
            elif corruption == "action": invalid["actions"][invalid["events"][0]["source_action_id"]]["payload"]["position"] = [0, 0, 0]
            elif corruption == "action_shape": invalid["actions"][invalid["events"][0]["source_action_id"]]["payload"] = []
            elif corruption == "arrival": next(e for e in invalid["events"] if e["event_type"] == "travel.researcher_arrived")["payload"]["researcher_id"] = ROWS[1]["id"]
            response = await client.post(WORLD + "/restore", headers={**headers(), "X-Request-Id": "invalid-restore"}, json={"snapshot": invalid})
            assert response.status_code == 422 and authority.state == before
            assert authority.storage.commit_id == tip and authority.storage.epoch == epoch
    run(scenario())


def test_reset_and_valid_restore_replace_bookings_at_new_generation(tmp_path, monkeypatch):
    credentials(tmp_path, monkeypatch)
    async def scenario():
        async with shared_api(tmp_path) as (client, authority, _):
            await post(client, booking(authority, "reset-booking"))
            saved, generation = deepcopy(authority.state), authority.generation
            assert (await client.post(WORLD + "/reset", headers={**headers(), "X-Request-Id": "reset-travel"})).status_code == 200
            assert not authority.state["world"]["company_state"]["researcher_travel"]["researchers"] and authority.generation == generation + 1
            assert (await client.post(WORLD + "/restore", headers={**headers(), "X-Request-Id": "restore-travel"}, json={"snapshot": saved})).status_code == 200
            assert authority.state == saved and authority.generation == generation + 2
    run(scenario())


def test_real_v9_checkpoint_migrates_once_with_unchanged_history(tmp_path, monkeypatch):
    from collections import OrderedDict
    from server.storage import DurableStore
    credentials(tmp_path, monkeypatch)
    async def scenario():
        old = json.loads((OUTPUT / "legacy_v9_shared.json").read_text())["operator"]["snapshot"]
        legacy = deepcopy(old)
        store = DurableStore(tmp_path / "shared.sqlite3")
        store.open()
        store.commit(legacy, 0, OrderedDict(), "legacy_initialize")
        tip = store.commit_id
        store.close()
        async with shared_api(tmp_path) as (client, authority, _):
            assert authority.state["save_version"] == 10 and authority.state["events"] == legacy["events"]
            assert authority.state["actions"] == legacy["actions"] and authority.state["world"]["company_state"]["travel"] == legacy["world"]["company_state"]["travel"]
            assert authority.storage.commit_id == tip + 1 and authority.storage.epoch == 0
            assert (await post(client, booking(authority, "still-on-old-ship")))["reason_code"] == "already_in_transit"
            saved = deepcopy(authority.state)
        async with shared_api(tmp_path) as (_, authority, _):
            assert authority.state == saved and authority.storage.commit_id == tip + 2  # one rejected command receipt
    run(scenario())


def test_owned_journeys_match_country_workers_at_every_tick(tmp_path):
    from server.contracts import Action
    from server.researchers import Researcher
    from server.tests.test_region_workers import workers_api
    async def scenario():
        async with workers_api(tmp_path / "countries.sqlite3") as (distributed, _):
            async with workers_api(tmp_path / "local.sqlite3", mode="local") as (local, _):
                for index, mode in enumerate(["plane", "helicopter"]):
                    principal = Researcher(ROWS[index]["id"], ROWS[index]["name"], "operator", True)
                    for authority in [distributed, local]:
                        assert (await authority.submit(Action.model_validate(booking(authority, "parity-" + mode, mode, index=index)), researcher=principal))["status"] == "accepted"
                matched = 0
                for _ in range(24):
                    await distributed.tick()
                    await local.tick()
                    assert distributed.state == local.state
                    matched += 1
                people = local.state["world"]["company_state"]["researcher_travel"]["researchers"]
                assert all(row["trip"]["status"] == "ARRIVED" for row in people.values())
                (OUTPUT / "worker_parity.json").write_text(json.dumps({"matched_ticks": matched, "researchers": sorted(people), "scope": "Actual local Godot country subprocesses; exact full snapshot/event parity at every tick, including two owned arrivals. No performance claim."}, indent=2))
    run(scenario())
