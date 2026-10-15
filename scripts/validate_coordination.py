"""Join authenticated commands, board history and domain closure independently."""
import json
from pathlib import Path

ROOT = Path(__file__).resolve().parents[1]


def validate():
    fixture = json.loads((ROOT / "artifacts/coordination/two_clients.json").read_text())
    assert not fixture["tcp_tested"] and fixture["metadata_preserved_world"] and fixture["completion_preserved_world"]
    created, transferred, ready, completed = [fixture[key] for key in ("created", "transferred", "ready", "completed")]
    assert created["snapshot"] == transferred["snapshot"]
    assert ready["snapshot"] == completed["snapshot"] == fixture["viewer"]["snapshot"]
    boards = [packet["collaboration"]["coordination"] for packet in (created, transferred, ready, completed)]
    assert [board["revision"] for board in boards] == [1, 2, 2, 3]
    items = [board["objectives"][0] for board in boards]
    assert [item["status"] for item in items] == ["OPEN", "OPEN", "OPEN", "COMPLETED"]
    assert [item["owner_id"] for item in items] == ["researcher-lee", "researcher-morgan", "researcher-morgan", "researcher-morgan"]
    assert items[0]["phase"] == "ACTIVE" and items[2]["phase"] == "RESOLVED"
    assert len(fixture["logs"]) == 3
    audit = {row["commit_id"]: row for row in fixture["receipts"]}
    for index, entry in enumerate(fixture["logs"]):
        receipt = audit[entry["commit_id"]]
        assert entry["board"]["revision"] == index + 1
        assert receipt["operation"] == "coordination." + ["create", "transfer", "complete"][index]
        assert receipt["researcher"]["researcher_id"] == ["researcher-lee", "researcher-lee", "researcher-morgan"][index]
        assert receipt["committed_event_ids"] == [] and receipt["target_id"] == items[0]["id"]
    snapshot = completed["snapshot"]
    run = snapshot["world"]["regional_state"]["runs"][items[0]["run_id"]]
    events = {event["event_id"]: event for event in snapshot["events"]}
    root, closure = events[items[0]["root_event_id"]], events[items[3]["completed_event_id"]]
    assert root["event_type"] == "regional.exercise_started" and closure["event_type"] == "regional.exercise_closed"
    assert closure["event_id"] == run["closed_event_id"] and run["phase"] == "RESOLVED"
    assert root["source_action_id"].startswith("researcher-lee:")
    assert any(receipt["execution_id"] == root["source_action_id"] and root["event_id"] in receipt["committed_event_ids"] for receipt in audit.values())
    assert snapshot["save_version"] == 10 and '"token"' not in json.dumps(fixture)
    print("PASS coordination: same two-client world, authenticated starter, durable handover receipts, explicit completion from real closure evidence, no metadata-only domain effects")


if __name__ == "__main__": validate()
