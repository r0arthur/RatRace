"""Real worker restart, SQLite transaction failure, and ASGI regional interest streams."""
import asyncio
from contextlib import asynccontextmanager
from copy import deepcopy
import hashlib
import json
import os
import sqlite3
import sys
import httpx
import pytest
from server.app import create_app
from server.authority import Authority
from server.contracts import Action
from server.regional_stream import RegionalSubscription
from server.storage import DurableStore, encode
from server.worker import ROOT
from server.tests.test_builder import example
from server.tests.test_milestone4 import WORLD, SocketSession, action, api, run

CITY = "region-harbor-reach"

@asynccontextmanager
async def durable_api(path):
    authority = Authority(storage_path=path)
    app = create_app(authority=authority, ticking=False)
    async with app.router.lifespan_context(app):
        async def stamp(request):
            request.headers.setdefault("X-Authority-Id", authority.authority_id)
            request.headers.setdefault("X-World-Generation", str(authority.generation))
        async with httpx.AsyncClient(transport=httpx.ASGITransport(app=app, client=("127.0.0.1", 3000)),
                                     base_url="http://127.0.0.1", event_hooks={"request": [stamp]}) as client:
            yield client, authority, app

def regional_action(authority, id="start-region"):
    return action(authority.state, id, "regional.start", CITY, {"scenario_id": "REGION-GRID-01", "defense_enabled": True})

def test_restart_preserves_active_region_builder_research_clock_and_idempotency(tmp_path):
    async def scenario():
        path = tmp_path / "world.sqlite3"
        async with durable_api(path) as (client, authority, app):
            first_id = authority.authority_id
            assert not (await client.get("/v1/storage/status")).json()["recovered"]
            await client.post("/v1/builder/fixture", json={"request_id": "bank", "expected_revision": authority.state["revision"], "fixture": example()})
            lab = (await client.post("/v1/research/sessions", json={"request_id": "lab", "expected_revision": authority.state["revision"], "scope_confirmed": True})).json()
            assert lab["status"] == "accepted"
            lab_path = "/v1/research/sessions/" + lab["session_id"]
            assert (await client.post(lab_path + "/runs", json={"request_id": "lab-run", "expected_revision": authority.state["revision"], "document_id": "contractor-note", "defense_enabled": False})).json()["status"] == "accepted"
            assert (await client.post(lab_path + "/validate", json={"request_id": "lab-validate", "expected_revision": authority.state["revision"]})).json()["status"] == "accepted"
            lab_report = (await client.get(lab_path + "/report")).json()
            packet = regional_action(authority)
            result = (await client.post(WORLD + "/actions", json=packet)).json()
            assert result["status"] == "accepted"
            await client.post(WORLD + "/actions", json=action(authority.state, "advance", "simulation.advance", "district-zero", {"minutes": 3}))
            await authority.control("control", {"paused": True, "simulation_speed": 4}, "pause-once")
            saved = deepcopy(authority.state)
            status = authority.storage_status()
            assert saved["world"]["regional_state"]["runs"]["REG-0001"]["support_status"] == "DELIVERED"
        async with durable_api(path) as (client, authority, app):
            assert authority.recovered and authority.authority_id != first_id
            assert authority.state == saved
            assert (await client.get(lab_path + "/report")).json() == lab_report
            assert authority.storage_status()["commit_id"] == status["commit_id"]
            assert (await client.post(WORLD + "/actions", json=packet)).json() == result
            before = deepcopy(authority.state)
            await authority.control("control", {"paused": True, "simulation_speed": 4}, "pause-once")
            await authority.tick()
            assert authority.state == before
            with pytest.raises(ValueError):
                await authority.control("control", {"paused": False}, "pause-once")
            assert (await client.post(WORLD + "/actions", json=packet, headers={"X-Authority-Id": first_id})).status_code == 409
            assert (await client.post("/v1/regions/" + CITY + "/recover", json={"request_id": "recover", "expected_revision": authority.state["revision"]})).json()["status"] == "accepted"
            archive = (await client.get("/v1/storage/events?limit=1")).json()
            assert archive["events"] == authority.state["events"][:1] and archive["next_cursor"] == 1
            output = ROOT / "artifacts/durability"
            output.mkdir(exist_ok=True)
            (output / "restart.json").write_text(json.dumps({"before": status, "after": authority.storage_status(), "exact_snapshot_recovered": True, "action_retry_matched": True}, indent=2))
    run(scenario())

def test_reset_and_restore_archive_distinct_epochs_and_restart(tmp_path):
    async def scenario():
        path = tmp_path / "world.sqlite3"
        async with durable_api(path) as (client, authority, app):
            await authority.submit(Action.model_validate(regional_action(authority)))
            saved = deepcopy(authority.state)
            await authority.control("reset", {}, "reset-once")
            assert authority.generation == 1 and authority.storage.epoch == 1
            assert authority.storage.page(0, 0, 1000)["events"] == saved["events"]
            assert authority.storage.page(1, 0, 1000)["events"] == []
            await authority.control("restore", {"snapshot": saved}, "restore-once")
            assert authority.generation == 2 and authority.storage.epoch == 2
            assert authority.storage.page(2, 0, 1000)["events"] == saved["events"]
            assert (await client.get("/v1/storage/events?epoch=0&after=999999")).json()["resync_required"]
            for query in ("epoch=-1", "epoch=3", "after=-1", "limit=1001"):
                assert (await client.get("/v1/storage/events?" + query)).status_code == 422
            tip = authority.storage.commit_id
            invalid = deepcopy(saved)
            invalid["world"]["regional_state"]["regions"][CITY]["values"]["capacities"]["water"] = 13
            assert (await client.post(WORLD + "/restore", json={"snapshot": invalid})).status_code == 422
            assert authority.storage.commit_id == tip
        async with durable_api(path) as (client, authority, app):
            assert authority.state == saved and authority.generation == 2 and authority.storage.epoch == 2
            await authority.control("reset", {}, "reset-once")
            assert authority.state == saved  # A persisted command retry cannot reset a second time.
            output = ROOT / "artifacts/durability"
            output.mkdir(exist_ok=True)
            with sqlite3.connect(output / "acceptance.sqlite3") as backup:
                authority.storage.connection.backup(backup)
    run(scenario())

def test_failed_sql_transaction_hides_worker_advance_and_recovers_last_commit(tmp_path):
    async def scenario():
        path = tmp_path / "world.sqlite3"
        async with durable_api(path) as (client, authority, app):
            saved = deepcopy(authority.state)
            tip = authority.storage.commit_id
            authority.storage.connection.execute("CREATE TRIGGER reject_commit BEFORE INSERT ON commits BEGIN SELECT RAISE(ABORT, 'synthetic disk failure'); END")
            response = await client.post(WORLD + "/actions", json=regional_action(authority))
            assert response.status_code == 503
            assert authority.state == saved and authority.storage.commit_id == tip
            assert authority.storage.page(0, 0, 1000)["events"] == []  # Event inserts roll back with checkpoint.
            assert (await client.get("/health")).status_code == 503
            assert (await client.post(WORLD + "/actions", json=regional_action(authority, "another"))).status_code == 503
        with sqlite3.connect(path) as connection:
            connection.execute("DROP TRIGGER reject_commit")
        async with durable_api(path) as (client, authority, app):
            assert authority.state == saved and authority.recovered
            assert (await client.post(WORLD + "/actions", json=regional_action(authority))).json()["status"] == "accepted"
    run(scenario())

def test_process_exit_without_shutdown_recovers_acknowledged_action(tmp_path):
    async def scenario():
        path = tmp_path / "world.sqlite3"
        code = """
import asyncio, os, sys
from server.authority import Authority
from server.contracts import Action
async def main():
    authority = Authority(storage_path=sys.argv[1])
    await authority.start()
    result = await authority.submit(Action(action_id='crash-action', world_id='district-zero', actor_id='human-local', target_id='region-harbor-reach', action_type='regional.start', expected_revision=0, payload={'scenario_id':'REGION-COMMS-01', 'defense_enabled':True}))
    assert result['status'] == 'accepted'
    os._exit(0)
asyncio.run(main())
"""
        process = await asyncio.create_subprocess_exec(sys.executable, "-c", code, str(path), cwd=ROOT)
        assert await asyncio.wait_for(process.wait(), 15) == 0
        async with durable_api(path) as (client, authority, app):
            assert "crash-action" in authority.state["actions"]
            assert authority.state["world"]["regional_state"]["runs"]["REG-0001"]["scenario_id"] == "REGION-COMMS-01"
            assert authority.storage.page(0, 0, 1000)["events"] == authority.state["events"]
    run(scenario())

@pytest.mark.parametrize("corruption", ["digest", "archive", "version", "domain", "missing_checkpoint"])
def test_corrupt_durable_data_fails_startup_without_reseeding(tmp_path, corruption):
    async def scenario():
        path = tmp_path / "world.sqlite3"
        async with durable_api(path) as (client, authority, app):
            await authority.submit(Action.model_validate(regional_action(authority)))
        with sqlite3.connect(path) as connection:
            if corruption == "digest": connection.execute("UPDATE checkpoint SET digest='tampered'")
            elif corruption == "archive": connection.execute("UPDATE events SET body='{}' WHERE position=0")
            elif corruption == "version": connection.execute("PRAGMA user_version=999")
            elif corruption == "missing_checkpoint": connection.execute("DELETE FROM checkpoint")
            else:
                saved = json.loads(connection.execute("SELECT body FROM checkpoint").fetchone()[0])
                saved["snapshot"]["world"]["regional_state"]["regions"][CITY]["values"]["capacities"]["water"] = 13
                body = encode(saved)
                digest = hashlib.sha256(body.encode()).hexdigest()
                connection.execute("UPDATE checkpoint SET body=?, digest=?", (body, digest))
                connection.execute("UPDATE commits SET digest=? WHERE id=?", (digest, saved["commit_id"]))
        with pytest.raises((RuntimeError, ValueError)):
            async with durable_api(path): pass
        with sqlite3.connect(path) as connection:
            assert connection.execute("SELECT COUNT(*) FROM events").fetchone()[0] > 0
    run(scenario())

def test_storage_excludes_second_writer_and_releases_lease(tmp_path):
    first, second = DurableStore(tmp_path / "world.sqlite3"), DurableStore(tmp_path / "world.sqlite3")
    try:
        assert first.open() is None
        with pytest.raises(RuntimeError): second.open()
        first.close()
        assert second.open() is None
    finally:
        first.close()
        second.close()


class RegionSocket(SocketSession):
    async def __aenter__(self):
        scope = {"type": "websocket", "asgi": {"version": "3.0"}, "scheme": "ws", "path": "/v1/regions/stream",
                 "raw_path": b"/v1/regions/stream", "query_string": b"", "headers": self.headers,
                 "client": (self.host, 3000), "server": ("127.0.0.1", 8765), "subprotocols": [], "root_path": ""}
        self.task = asyncio.create_task(self.app(scope, self.incoming.get, self.outgoing.put))
        await self.incoming.put({"type": "websocket.connect"})
        assert (await self.outgoing.get())["type"] == "websocket.accept"
        return self

def subscription(ids, kind="subscribe"):
    return {"schema_version": "1.0", "kind": kind, "request_id": "interest", "region_ids": ids}

def test_region_stream_selected_deltas_clock_resubscribe_and_reset():
    async def scenario():
        async with api() as (client, authority, app):
            async with RegionSocket(app) as ws:
                assert (await ws.receive())["kind"] == "regions_ready"
                await ws.send(subscription([CITY]))
                baseline = await ws.receive()
                coastal_ids = [row["id"] for row in authority.region_projection["regions"] if row["country_id"] == "country-coastal"]
                coastal = RegionalSubscription(coastal_ids)
                coastal.offer(authority)
                authority.region_listeners.add(coastal)
                assert baseline["kind"] == "regions_baseline" and len(baseline["regions"]) == 1
                assert "snapshot" not in baseline and "events" not in baseline and baseline["runs"] == {}
                result = await authority.submit(Action.model_validate(regional_action(authority)))
                delta = await ws.receive()
                assert delta["kind"] == "regions_delta" and delta["base_sequence"] == baseline["sequence"]
                assert [r["id"] for r in delta["regions"]] == [CITY] and delta["runs"]["REG-0001"]["phase"] == "ACTIVE"
                await authority.submit(Action.model_validate(action(authority.state, "advance", "simulation.advance", "district-zero", {"minutes": 3})))
                delivery = await ws.receive()
                assert delivery["runs"]["REG-0001"]["support_status"] == "DELIVERED"
                await authority.submit(Action.model_validate(action(authority.state, "other-country", "regional.start", "region-paris", {"scenario_id": "REGION-COMMS-01", "defense_enabled": False})))
                unrelated = await ws.receive()
                assert unrelated["regions"] == [] and unrelated["runs"] == {} and unrelated["world_revision"] == authority.state["revision"]
                coastal_packets = []
                while not coastal.queue.empty(): coastal_packets.append(coastal.queue.get_nowait())
                authority.region_listeners.discard(coastal)
                confirmed_world = authority.envelope()
                full_bytes = len(json.dumps(confirmed_world).encode())
                await ws.send(subscription(["region-paris"]))
                france = await ws.receive()
                assert france["kind"] == "regions_baseline" and set(france["runs"]) == {"REG-0002"}
                await ws.send(subscription(["region-paris"], "resync"))
                assert (await ws.receive())["kind"] == "regions_baseline"
                await authority.control("reset", {})
                reset = await ws.receive()
                assert reset["kind"] == "regions_baseline" and reset["generation"] == 1 and reset["runs"] == {}
                path = ROOT / "artifacts/durability"
                path.mkdir(exist_ok=True)
                (path / "stream_fixture.json").write_text(json.dumps({"baseline": baseline, "delta": delta, "delivery": delivery, "unrelated": unrelated, "france": france, "reset": reset, "coastal_packets": coastal_packets, "world_envelope": confirmed_world}, indent=2))
                (path / "payload_sizes.json").write_text(json.dumps({"full_snapshot_bytes": full_bytes, "one_city_baseline_bytes": len(json.dumps(baseline).encode()), "one_city_delta_bytes": len(json.dumps(delta).encode()), "unrelated_delta_bytes": len(json.dumps(unrelated).encode()), "scope": "Actual ASGI packets; full snapshot and unrelated delta measured at the same revision after two regional rehearsals. Initial baseline and outage delta are earlier packets."}, indent=2))
            assert not authority.region_listeners
    run(scenario())

@pytest.mark.parametrize("change", [{"region_ids": [CITY, CITY]}, {"region_ids": []}, {"region_ids": ["unknown"]},
                                    {"region_ids": "all"}, {"kind": "action"}, {"host_command": "exec"}, {"schema_version": "2.0"}])
def test_invalid_interest_cannot_change_authority(change):
    async def scenario():
        async with api() as (client, authority, app):
            before = deepcopy(authority.state)
            async with RegionSocket(app) as ws:
                await ws.receive()
                await ws.send({**subscription([CITY]), **change})
                assert (await ws.receive())["kind"] == "regions_error"
                assert authority.state == before
                await ws.send(subscription([CITY]))
                assert (await ws.receive())["kind"] == "regions_baseline"
    run(scenario())

def test_slow_region_consumer_receives_complete_replacement_baseline():
    async def scenario():
        async with api() as (client, authority, app):
            listener = RegionalSubscription([CITY])
            listener.offer(authority)
            authority.region_listeners.add(listener)
            for _ in range(6): await authority.tick()
            packets = []
            while not listener.queue.empty(): packets.append(listener.queue.get_nowait())
            assert packets[0]["kind"] == "regions_baseline" and packets[0]["reason"] == "backpressure"
            assert packets[0]["sequence"] > 1
            for prior, current in zip(packets, packets[1:]): assert current["base_sequence"] == prior["sequence"]
            assert packets[-1]["sim_time"] == authority.state["sim_time"]
            assert len(packets) <= 4
            authority.region_listeners.discard(listener)
    run(scenario())

def test_region_stream_requires_same_session_boundary(monkeypatch):
    async def scenario():
        async with api() as (client, authority, app):
            monkeypatch.setenv("AI_CIV_BACKEND_TOKEN", "synthetic-test-session")
            ws = RegionSocket(app)
            with pytest.raises(AssertionError): await ws.__aenter__()
            await asyncio.wait_for(ws.task, 5)
            async with RegionSocket(app, headers=[(b"authorization", b"Bearer synthetic-test-session")]) as accepted:
                assert (await accepted.receive())["kind"] == "regions_ready"
                await accepted.send(subscription([CITY]))
                assert (await accepted.receive())["kind"] == "regions_baseline"
    run(scenario())

@pytest.mark.parametrize("kind", ["binary", "oversized"])
def test_region_stream_rejects_invalid_transport_frames(kind):
    async def scenario():
        async with api() as (client, authority, app):
            before = deepcopy(authority.state)
            async with RegionSocket(app) as ws:
                await ws.receive()
                packet = {"type": "websocket.receive", "bytes": b"binary"} if kind == "binary" else {"type": "websocket.receive", "text": "x" * 65537}
                await ws.incoming.put(packet)
                closed = await asyncio.wait_for(ws.outgoing.get(), 5)
                assert closed["type"] == "websocket.close" and closed["code"] == (1003 if kind == "binary" else 1009)
            assert authority.state == before and not authority.region_listeners
    run(scenario())
