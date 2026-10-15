"""Independently check retained SQLite transactions and reconstruct selected-region packets."""
import hashlib
import json
from pathlib import Path
import sqlite3
from urllib.parse import quote

ROOT = Path(__file__).resolve().parents[1]

def digest(text):
    return hashlib.sha256(text.encode()).hexdigest()

def validate_database(path):
    with sqlite3.connect("file:" + quote(str(path.resolve())) + "?mode=ro", uri=True) as db:
        assert db.execute("PRAGMA quick_check").fetchone()[0] == "ok"
        assert db.execute("PRAGMA user_version").fetchone()[0] == 1
        body, saved_digest = db.execute("SELECT body,digest FROM checkpoint WHERE id=1").fetchone()
        assert digest(body) == saved_digest
        checkpoint = json.loads(body)
        commits = db.execute("SELECT id,epoch,generation,revision,tick,event_count,digest FROM commits ORDER BY id").fetchall()
        assert [row[0] for row in commits] == list(range(1, len(commits) + 1))
        tip = commits[-1]
        snapshot = checkpoint["snapshot"]
        assert tip == (checkpoint["commit_id"], checkpoint["epoch"], checkpoint["generation"], snapshot["revision"], snapshot["tick"], len(snapshot["events"]), saved_digest)
        epochs = {}
        for epoch, position, event_id, event_body, event_digest in db.execute("SELECT * FROM events ORDER BY epoch,position"):
            event = json.loads(event_body)
            assert digest(event_body) == event_digest and event["event_id"] == event_id
            events = epochs.setdefault(epoch, [])
            assert position == len(events) and event_id not in {e["event_id"] for e in events}
            assert all(parent in {e["event_id"] for e in events} for parent in event["caused_by_event_ids"])
            events.append(event)
        assert epochs.get(checkpoint["epoch"], []) == snapshot["events"]
        for previous, current in zip(commits, commits[1:]):
            assert previous[1] <= current[1] <= previous[1] + 1
            assert current[2] == current[1]
            if current[1] == previous[1]: assert current[5] >= previous[5]
        assert all(count <= len(epochs.get(epoch, [])) for _, epoch, _, _, _, count, _ in commits)
        return len(commits), sum(map(len, epochs.values()))

def validate_stream(fixture):
    rows, runs, sequence = {}, {}, 0
    for packet in fixture["coastal_packets"]:
        assert packet["schema_version"] == "1.0" and "snapshot" not in packet and "events" not in packet
        assert len(packet["region_ids"]) == 6 and packet["sequence"] == sequence + 1 and packet["base_sequence"] == sequence
        sequence = packet["sequence"]
        if packet["kind"] == "regions_baseline": rows, runs = {}, {}
        else:
            assert packet["kind"] == "regions_delta"
            for id in packet["removed_run_ids"]: runs.pop(id, None)
        for row in packet["regions"]:
            assert row["id"] in packet["region_ids"] and row["country_id"] == "country-coastal"
            rows[row["id"]] = row
        for id, run in packet["runs"].items():
            assert run["region_id"] in packet["region_ids"] and run["country_id"] == "country-coastal"
            runs[id] = run
        assert set(rows) == set(packet["region_ids"])
    snapshot = fixture["world_envelope"]["snapshot"]
    runtime = snapshot["world"]["regional_state"]
    for id, row in rows.items():
        if row["mode"] != "linked_core": assert row["values"] == runtime["regions"][id]["values"]
    assert runs == {id: run for id, run in runtime["runs"].items() if run["region_id"] in rows}
    assert snapshot["revision"] == packet["world_revision"] and snapshot["sim_time"] == packet["sim_time"]
    assert fixture["unrelated"]["regions"] == [] and fixture["unrelated"]["runs"] == {}
    assert fixture["reset"]["generation"] == packet["generation"] + 1 and fixture["reset"]["runs"] == {}
    return sequence, len(rows)

if __name__ == "__main__":
    artifacts = ROOT / "artifacts/durability"
    commits, events = validate_database(artifacts / "acceptance.sqlite3")
    print(f"PASS durable archive: {commits} atomic checkpoints, {events} scoped archived events")
    packets, regions = validate_stream(json.loads((artifacts / "stream_fixture.json").read_text()))
    print(f"PASS incremental reconstruction: {packets} packets, {regions} selected cities match authoritative state")
