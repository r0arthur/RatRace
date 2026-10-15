"""Measure bounded durable authority work and exact restart recovery using a temporary DB."""
import asyncio
from copy import deepcopy
import json
from pathlib import Path
import statistics
import tempfile
import time
from server.authority import Authority
from server.contracts import Action
from server.gateway import Gateway, MockProvider

ROOT = Path(__file__).resolve().parents[1]

async def measure():
    with tempfile.TemporaryDirectory(prefix="civilization-durable-benchmark-") as directory:
        path = Path(directory) / "world.sqlite3"
        authority = Authority(Gateway(MockProvider()), storage_path=path)
        samples = []
        try:
            await authority.start()
            started = time.perf_counter()
            result = await authority.submit(Action(action_id="benchmark-region", world_id="district-zero", actor_id="human-local", target_id="region-harbor-reach", action_type="regional.start", expected_revision=authority.state["revision"], payload={"scenario_id": "REGION-GRID-01", "defense_enabled": True}))
            action_ms = (time.perf_counter() - started) * 1000
            assert result["status"] == "accepted"
            for _ in range(12):
                started = time.perf_counter()
                await authority.tick()
                samples.append((time.perf_counter() - started) * 1000)
            saved = deepcopy(authority.state)
            status = authority.storage_status()
        finally:
            await authority.close()
        recovered = Authority(Gateway(MockProvider()), storage_path=path)
        try:
            started = time.perf_counter()
            await recovered.start()
            restart_ms = (time.perf_counter() - started) * 1000
            assert recovered.state == saved and recovered.recovered
        finally:
            await recovered.close()
        return {"synthetic": True, "ticks": len(samples), "action_with_commit_ms": action_ms,
                "tick_with_commit_median_ms": statistics.median(samples), "tick_with_commit_max_ms": max(samples),
                "worker_start_and_restore_ms": restart_ms, "database_bytes_after_close": path.stat().st_size,
                "snapshot_json_bytes": len(json.dumps(saved).encode()), "exact_restart_match": True,
                "storage": status, "limits": "12 ticks, one regional rehearsal, actual Godot and SQLite on this machine; no render FPS or sustained throughput measurement."}

if __name__ == "__main__":
    report = asyncio.run(measure())
    output = ROOT / "artifacts/durability"
    output.mkdir(exist_ok=True)
    (output / "benchmark.json").write_text(json.dumps(report, indent=2))
    print(json.dumps(report, indent=2))
