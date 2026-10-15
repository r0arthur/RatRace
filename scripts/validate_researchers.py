"""Independently join shared-client projections, command receipts and durable events."""
import hashlib
import json
from pathlib import Path
import sqlite3

ROOT = Path(__file__).resolve().parents[1]


def validate():
    output = ROOT / "artifacts/researchers"
    clients = json.loads((output / "two_clients.json").read_text())
    operator, viewer = clients["operator"], clients["viewer"]
    assert operator["snapshot"] == viewer["snapshot"] and operator["authority_id"] == viewer["authority_id"]
    assert operator["session"]["researcher_id"] != viewer["session"]["researcher_id"]
    assert operator["session"]["can_mutate"] and not viewer["session"]["can_mutate"]
    assert operator["snapshot"]["tick"] == 8 and operator["snapshot"]["save_version"] == 10
    assert operator["collaboration"] == viewer["collaboration"]
    audit = json.loads((output / "audit.json").read_text())
    snapshot = operator["snapshot"]
    events = {event["event_id"]: event for event in snapshot["events"]}
    with sqlite3.connect(output / "acceptance.sqlite3") as connection:
        assert connection.execute("PRAGMA quick_check").fetchone()[0] == "ok"
        stored = []
        for commit_id, body, digest in connection.execute("SELECT commit_id, body, digest FROM command_audit ORDER BY commit_id"):
            assert hashlib.sha256(body.encode()).hexdigest() == digest
            receipt = json.loads(body)
            assert receipt["commit_id"] == commit_id and receipt["researcher"]["role"] == "operator"
            execution = receipt["researcher"]["researcher_id"] + ":" + hashlib.sha256(receipt["request_id"].encode()).hexdigest()[:40]
            assert receipt["execution_id"] == execution
            action = snapshot["actions"][execution]
            result = snapshot["results"][execution]
            assert receipt["operation"] == action["action_type"] and receipt["target_id"] == action["target_id"]
            assert receipt["committed_event_ids"] == result["committed_event_ids"]
            assert receipt["status"] == result["status"] and receipt["reason_code"] == result["reason_code"]
            assert all(id in events for id in receipt["committed_event_ids"])
            assert any(events[id]["source_action_id"] == execution for id in receipt["committed_event_ids"])
            tip = connection.execute("SELECT epoch, generation, revision FROM commits WHERE id=?", (commit_id,)).fetchone()
            assert tip == (receipt["epoch"], receipt["generation"], receipt["world_revision"])
            stored.append(receipt)
        assert stored == audit["receipts"] and len(stored) == 2
        body, digest = connection.execute("SELECT body,digest FROM checkpoint").fetchone()
        assert hashlib.sha256(body.encode()).hexdigest() == digest and json.loads(body)["snapshot"] == snapshot
    projected = [{**r, "committed_event_count": len(r["committed_event_ids"]), "committed_event_ids": r["committed_event_ids"][:32]} for r in stored]
    assert operator["collaboration"]["receipts"] == projected
    assert all(len(r["committed_event_ids"]) <= 32 for r in projected)
    regional = json.loads((output / "regional_packet.json").read_text())
    assert regional["region_ids"] == ["region-harbor-reach"] and len(regional["regions"]) == 1
    assert "snapshot" not in regional and "events" not in regional
    assert regional["regions"][0]["process"]["queues"]["business"]["pending"] == 290
    serialized = json.dumps(clients) + json.dumps(audit)
    assert '"token"' not in serialized and '"authorization"' not in serialized.lower()
    print("PASS shared researchers: identical two-client world, distinct confirmed roles, two namespaced durable receipts joined to actions/events/checkpoint, bounded history, scoped regional projection and no credentials")


if __name__ == "__main__": validate()
