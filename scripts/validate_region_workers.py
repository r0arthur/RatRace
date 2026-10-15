"""Independently reconstruct worker subscription evidence and its durable checkpoint."""
import json
from pathlib import Path
from validate_durability import validate_database

ROOT = Path(__file__).resolve().parents[1]

def validate():
    output = ROOT / "artifacts/region_workers"
    parity = json.loads((output / "parity.json").read_text())
    assert parity["exact_snapshots_matched"] == parity["status"]["committed_ticks"] == 16
    assert len(parity["status"]["workers"]) == 4
    assert sum(row["region_count"] for row in parity["status"]["workers"]) == 11
    assert all(row["completed_jobs"] > 0 and row["ready"] for row in parity["status"]["workers"])
    for key in ("local_ms", "country_processes_ms"):
        assert len(parity["timings"][key]) == 16 and all(value >= 0 for value in parity["timings"][key])
    fixture = json.loads((output / "stream_fixture.json").read_text())
    rows, runs, sequence = {}, {}, 0
    for packet in fixture["coastal_packets"]:
        assert packet["sequence"] == sequence + 1 and packet["base_sequence"] == sequence
        sequence = packet["sequence"]
        assert "snapshot" not in packet and "events" not in packet and len(packet["region_ids"]) == 6
        if packet["kind"] == "regions_baseline": rows, runs = {}, {}
        else:
            assert packet["kind"] == "regions_delta"
            for id in packet["removed_run_ids"]: runs.pop(id, None)
        rows.update({row["id"]: row for row in packet["regions"]})
        runs.update(packet["runs"])
        assert set(rows) == set(packet["region_ids"])
    snapshot = fixture["world_envelope"]["snapshot"]
    runtime = snapshot["world"]["regional_state"]
    assert packet["world_revision"] == snapshot["revision"] and packet["sim_time"] == snapshot["sim_time"]
    assert runs == {id: run for id, run in runtime["runs"].items() if run["region_id"] in rows}
    for id, row in rows.items():
        if row["mode"] != "linked_core": assert row["values"] == runtime["regions"][id]["values"]
    assert "1 recoveries" in packet["execution"] and sum(row["restarts"] for row in fixture["worker_status"]["workers"]) == 1
    commits, events = validate_database(output / "acceptance.sqlite3")
    for name in ("repeated_exit", "forged_values"):
        failure = json.loads((output / ("failure_" + name + ".json")).read_text())
        assert failure["snapshot_unchanged"] and failure["central_snapshot_unchanged"] and failure["subscriber_queue_empty"]
        assert failure["commit_id_before"] == failure["commit_id_after"] and not failure["status"]["available"]
    print(f"PASS country workers: 16 exact snapshot/event matches, {sequence} reconstructed packets, {commits} durable checkpoints, {events} archived events, two atomic failure records")

if __name__ == "__main__": validate()
