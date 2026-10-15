import asyncio
from contextlib import asynccontextmanager
from copy import deepcopy
import json
import sqlite3
import time
import httpx
import pytest
from server.app import create_app
from server.authority import Authority
from server.contracts import Action
from server.regional_stream import RegionalSubscription
from server.tests.test_milestone4 import action, run
from server.worker import ROOT, Worker

CITY = "region-harbor-reach"

@asynccontextmanager
async def workers_api(path=None, mode="countries"):
    authority = Authority(storage_path=path, region_workers=mode)
    app = create_app(authority=authority, ticking=False)
    async with app.router.lifespan_context(app):
        async with httpx.AsyncClient(transport=httpx.ASGITransport(app=app, client=("127.0.0.1", 3000)), base_url="http://127.0.0.1") as client:
            yield authority, client

async def start_region(authority, city=CITY, id="start", defense=True):
    packet = action(authority.state, id, "regional.start", city, {"scenario_id": "REGION-GRID-01", "defense_enabled": defense})
    result = await authority.submit(Action.model_validate(packet))
    assert result["status"] == "accepted"
    return packet, result

def test_country_workers_match_every_local_tick_and_causal_event(tmp_path):
    async def scenario():
        async with workers_api(tmp_path / "world.sqlite3") as (distributed, client):
            async with workers_api(mode="local") as (local, _):
                countries = ["region-harbor-reach", "region-san-francisco", "region-hangzhou", "region-paris"]
                for index, city in enumerate(countries):
                    await start_region(distributed, city, str(index), index != 2)
                    await start_region(local, city, str(index), index != 2)
                timings = {"local_ms": [], "country_processes_ms": []}
                for _ in range(16):
                    for authority, key in ((local, "local_ms"), (distributed, "country_processes_ms")):
                        started = time.perf_counter()
                        await authority.tick()
                        timings[key].append(round((time.perf_counter() - started) * 1000, 2))
                    assert distributed.state == local.state
                    assert distributed.region_projection == local.region_projection
                assert all(run["phase"] == "RESOLVED" for run in distributed.state["world"]["regional_state"]["runs"].values())
                status = (await client.get("/v1/workers/status")).json()
                assert status["committed_ticks"] == 16 and all(row["completed_jobs"] > 0 for row in status["workers"])
                assert sum(row["region_count"] for row in status["workers"]) == 11
                assert distributed.storage.page(0, 0, 1000)["events"] == distributed.state["events"]
                output = ROOT / "artifacts/region_workers"
                output.mkdir(exist_ok=True)
                (output / "parity.json").write_text(json.dumps({"scope": "Actual local Godot subprocesses and SQLite commits; four concurrent countries, 16 ticks, exact full snapshot/event parity at every tick. Timings include central verification and SQLite only in the country-process case; not a scaling benchmark.", "status": status, "exact_snapshots_matched": 16, "timings": timings}, indent=2))
    run(scenario())

def test_worker_exit_recovers_without_duplicate_clock_events_or_stream_updates(tmp_path):
    async def scenario():
        path = tmp_path / "world.sqlite3"
        async with workers_api(path) as (authority, client):
            coastal = [row["id"] for row in authority.region_projection["regions"] if row["country_id"] == "country-coastal"]
            listener = RegionalSubscription(coastal)
            listener.offer(authority)
            authority.region_listeners.add(listener)
            packet, result = await start_region(authority)
            await authority.tick()
            await authority.tick()
            packets = []
            while not listener.queue.empty(): packets.append(listener.queue.get_nowait())
            # Record a single baseline and current supported state for the UI preview.
            worker = authority.region_workers.workers["country-coastal"]
            worker.process.kill()
            await worker.process.wait()
            prior = deepcopy(authority.state)
            await authority.tick()
            recovered = listener.queue.get_nowait()
            assert authority.state["tick"] == prior["tick"] + 1
            assert authority.region_workers.restarts["country-coastal"] == 1
            assert authority.available() and listener.queue.empty()
            assert len({event["event_id"] for event in authority.state["events"]}) == len(authority.state["events"])
            assert (await authority.submit(Action.model_validate(packet))) == result
            assert authority.state["world"]["regional_state"]["runs"]["REG-0001"]["support_status"] == "DELIVERED"
            status = (await client.get("/v1/workers/status")).json()
            saved = deepcopy(authority.state)
            output = ROOT / "artifacts/region_workers"
            output.mkdir(exist_ok=True)
            (output / "stream_fixture.json").write_text(json.dumps({"coastal_packets": packets + [recovered], "world_envelope": authority.envelope(), "worker_status": status}, indent=2))
            with sqlite3.connect(output / "acceptance.sqlite3") as backup:
                authority.storage.connection.backup(backup)
            authority.region_listeners.discard(listener)
        async with workers_api(path) as (authority, _):
            assert authority.state == saved and authority.recovered
            assert (await authority.submit(Action.model_validate(packet))) == result
            assert all(row["restarts"] == 0 for row in authority.worker_status()["workers"])
            await authority.tick()
            assert authority.state["tick"] == saved["tick"] + 1
    run(scenario())

@pytest.mark.parametrize("failure", ["stale_stage", "wrong_country", "missing_sample", "unknown_field", "non_object", "timeout"])
def test_bad_or_timed_out_pure_reply_restarts_once_and_replays_safely(monkeypatch, failure):
    async def scenario():
        async with workers_api() as (authority, _):
            await start_region(authority)
            worker = authority.region_workers.workers["country-coastal"]
            original = worker.call
            if failure == "timeout":
                worker.timeout = 0.02
                async def delayed_read():
                    await asyncio.sleep(10)
                monkeypatch.setattr(worker, "_read", delayed_read)
            else:
                async def corrupted(op, **payload):
                    response = await original(op, **payload)
                    if failure == "stale_stage": response["stage_id"] = "previous-epoch"
                    elif failure == "wrong_country": response["country_id"] = "country-france"
                    elif failure == "missing_sample": response["samples"] = {}
                    elif failure == "non_object": return []
                    else: response["events"] = [{"event_id": "invented"}]
                    return response
                monkeypatch.setattr(worker, "call", corrupted)
            before = deepcopy(authority.state)
            await authority.tick()
            assert authority.state["tick"] == before["tick"] + 1 and authority.available()
            assert authority.region_workers.restarts["country-coastal"] == 1
    run(scenario())

@pytest.mark.parametrize("failure", ["repeated_exit", "forged_values"])
def test_failed_tick_aborts_all_partitions_and_keeps_last_durable_snapshot(monkeypatch, tmp_path, failure):
    async def scenario():
        path = tmp_path / "world.sqlite3"
        async with workers_api(path) as (authority, client):
            await start_region(authority)
            await start_region(authority, "region-paris", "france")
            before = deepcopy(authority.state)
            tip = authority.storage.commit_id
            listener = RegionalSubscription([CITY])
            listener.offer(authority)
            listener.queue.get_nowait()
            authority.region_listeners.add(listener)
            original = Worker.call
            async def fail_region(worker, op, **payload):
                if op == "sample" and payload["country_id"] == "country-coastal":
                    if failure == "repeated_exit": raise RuntimeError("synthetic worker exit")
                    response = await original(worker, op, **payload)
                    response["samples"]["REG-0001"]["values"]["capacities"]["water"] = 13
                    return response
                return await original(worker, op, **payload)
            with monkeypatch.context() as patch:
                patch.setattr(Worker, "call", fail_region)
                with pytest.raises(RuntimeError): await authority.tick()
            assert authority.state == before and authority.storage.commit_id == tip and listener.queue.empty()
            assert (await authority.worker.call("snapshot"))["snapshot"] == before
            assert not authority.available() and (await client.get("/health")).status_code == 503
            assert (await client.get("/v1/workers/status")).json()["aborted_ticks"] == 1
            output = ROOT / "artifacts/region_workers"
            output.mkdir(exist_ok=True)
            (output / ("failure_" + failure + ".json")).write_text(json.dumps({"failure": failure, "snapshot_unchanged": authority.state == before, "central_snapshot_unchanged": (await authority.worker.call("snapshot"))["snapshot"] == before, "commit_id_before": tip, "commit_id_after": authority.storage.commit_id, "subscriber_queue_empty": listener.queue.empty(), "status": authority.worker_status()}, indent=2))
            with pytest.raises(RuntimeError): await authority.tick()
            authority.region_listeners.discard(listener)
        async with workers_api(path) as (authority, _):
            assert authority.state == before and authority.recovered
            await authority.tick()
            assert authority.state["tick"] == before["tick"] + 1
    run(scenario())

def test_staged_protocol_fences_wrong_frame_reset_and_partial_samples():
    async def scenario():
        async with workers_api() as (authority, _):
            await start_region(authority)
            before = deepcopy(authority.state)
            response = await authority.worker.call("stage_tick", stage_id="isolated-stage")
            assert not response["error"] and response["snapshot"] == before
            for op, payload in [("reset", {}), ("stage_samples", {"stage_id": "old", "frame": 1, "samples": {}}),
                                ("stage_samples", {"stage_id": "isolated-stage", "frame": 2, "samples": {}}),
                                ("stage_samples", {"stage_id": "isolated-stage", "frame": 1, "samples": {}})]:
                reply = await authority.worker.call(op, **payload)
                assert reply["error"] and reply["snapshot"] == before
            assert not (await authority.worker.call("stage_abort", stage_id="isolated-stage"))["error"]
            await authority.tick()
            assert authority.state["tick"] == before["tick"] + 1
    run(scenario())

def test_pause_speed_reset_restore_and_private_compare_keep_worker_parity():
    async def scenario():
        async with workers_api() as (authority, _):
            await start_region(authority)
            saved = deepcopy(authority.state)
            await authority.control("control", {"paused": True, "simulation_speed": 4})
            frozen = deepcopy(authority.state)
            await authority.tick()
            assert authority.state == frozen and authority.region_workers.committed_ticks == 0
            await authority.control("control", {"paused": False, "simulation_speed": 4})
            await authority.tick()
            assert authority.state["tick"] == saved["tick"] + 4
            assert authority.region_workers.jobs["country-coastal"] == 4
            await authority.control("reset", {}, "reset")
            assert authority.generation == 1 and authority.state["tick"] == 0
            await authority.control("restore", {"snapshot": saved}, "restore")
            assert authority.generation == 2 and authority.state == saved
            before = deepcopy(authority.state)
            await authority.call("region_compare", region_id="region-paris", scenario_id="REGION-COMMS-01")
            assert authority.state == before
            await authority.tick()
            assert authority.state["tick"] == saved["tick"] + 1
    run(scenario())

@pytest.mark.parametrize("change", [{"country_id": "country-france"}, {"config_digest": "wrong"}, {"jobs": [{}]}, {"frame": True}, {"op": "reset"}])
def test_pure_worker_rejects_scope_and_protocol_changes(change):
    async def scenario():
        async with workers_api() as (authority, _):
            pool = authority.region_workers
            worker = pool.workers["country-coastal"]
            packet = {"op": "sample", "stage_id": "test", "frame": 1, "sim_time": 500, "country_id": "country-coastal", "config_digest": pool.digest, "jobs": []}
            packet.update(change)
            op = packet.pop("op")
            assert (await worker.call(op, **packet))["error"]
            assert authority.state["tick"] == 0
    run(scenario())

def test_worker_mode_configuration_fails_closed():
    with pytest.raises(ValueError): Authority(region_workers="remote-host")

def test_pool_shutdown_reaps_all_processes():
    async def scenario():
        async with workers_api() as (authority, _):
            processes = [authority.worker.process] + [worker.process for worker in authority.region_workers.workers.values()]
        assert all(process.returncode is not None for process in processes)
    run(scenario())

def test_country_team_queue_release_and_manual_recovery_match_local():
    async def scenario():
        async with workers_api() as (distributed, _):
            async with workers_api(mode="local") as (local, _):
                for index, city in enumerate([CITY, "region-meridian-bay", "region-seabrook", "region-paris"]):
                    for authority in (local, distributed): await start_region(authority, city, str(index))
                assert distributed.state["world"]["regional_state"]["runs"]["REG-0003"]["support_status"] == "QUEUED"
                for _ in range(3):
                    for authority in (local, distributed): await authority.tick()
                    assert local.state == distributed.state
                for authority in (local, distributed):
                    packet = action(authority.state, "recover", "regional.recover", CITY, {})
                    packet["payload"] = {}
                    assert (await authority.submit(Action.model_validate(packet)))["status"] == "accepted"
                for _ in range(13):
                    for authority in (local, distributed): await authority.tick()
                    assert local.state == distributed.state
                assert distributed.state["world"]["regional_state"]["runs"]["REG-0003"]["support_status"] == "RELEASED"
    run(scenario())

def test_four_speed_tick_failure_on_third_frame_exposes_no_partial_progress(monkeypatch, tmp_path):
    async def scenario():
        async with workers_api(tmp_path / "world.sqlite3") as (authority, _):
            await start_region(authority)
            await authority.control("control", {"simulation_speed": 4})
            before = deepcopy(authority.state)
            tip = authority.storage.commit_id
            original = authority.region_workers._sample_country
            async def fail_third(country, frame, jobs):
                assert (await authority.worker.call("snapshot"))["snapshot"] == before
                if frame["frame"] == 3: raise RuntimeError("synthetic late failure")
                return await original(country, frame, jobs)
            monkeypatch.setattr(authority.region_workers, "_sample_country", fail_third)
            with pytest.raises(RuntimeError): await authority.tick()
            assert authority.state == before and authority.storage.commit_id == tip
            assert (await authority.worker.call("snapshot"))["snapshot"] == before
    run(scenario())

def test_durable_failure_after_distributed_calculation_exposes_no_acknowledgement(tmp_path):
    async def scenario():
        path = tmp_path / "world.sqlite3"
        async with workers_api(path) as (authority, _):
            await start_region(authority)
            before = deepcopy(authority.state)
            tip = authority.storage.commit_id
            authority.storage.connection.execute("CREATE TRIGGER reject_commit BEFORE INSERT ON commits BEGIN SELECT RAISE(ABORT, 'synthetic disk failure'); END")
            with pytest.raises(RuntimeError): await authority.tick()
            assert authority.state == before and authority.storage.commit_id == tip
            assert authority.region_workers.committed_ticks == 0 and not authority.available()
        with sqlite3.connect(path) as connection: connection.execute("DROP TRIGGER reject_commit")
        async with workers_api(path) as (authority, _):
            assert authority.state == before and authority.recovered
    run(scenario())
