"""Independently check portable report checksums/joins; optionally inspect one file."""
import hashlib
import json
from pathlib import Path
import re
import sys

ROOT = Path(__file__).resolve().parents[1]
OBJECTIVE = {"id", "run_id", "region_id", "root_event_id", "created_by", "owner_id", "status", "completed_event_id"}
RECEIPT = {"commit_id", "epoch", "generation", "world_revision", "sim_time", "researcher_id", "role", "execution_id", "operation", "target_id", "committed_event_ids"}
EVENT = {"commit_id", "event_id", "event_type", "sim_time", "actor_id", "target_id", "run_id", "source_action_id", "scenario_id"}


def require(condition):
    if not condition: raise ValueError("Invalid team report evidence.")


def read_report(path):
    require(path.stat().st_size <= 524288)
    wrapper = json.loads(path.read_bytes())
    require(set(wrapper) == {"schema_version", "payload_json", "sha256"} and wrapper["schema_version"] == "1.0")
    text = wrapper["payload_json"]
    require(len(text.encode()) <= 262144 and hashlib.sha256(text.encode()).hexdigest() == wrapper["sha256"])
    data = json.loads(text)
    require(json.dumps(data, sort_keys=True, separators=(",", ":"), ensure_ascii=False, allow_nan=False) == text)
    require(set(data) == {"schema_version", "kind", "world_id", "provenance", "verification", "epoch", "generation", "through_commit", "objective", "history", "start_receipt", "root_event", "closure_event", "scenario_id"})
    require(data["schema_version"] == "1.0" and data["kind"] == "team_session_report" and data["world_id"] == "district-zero")
    require(data["provenance"] == "synthetic_backend_recording" and data["verification"] == "consistency_only_unsigned")
    require(all(type(data[key]) is int and 0 <= data[key] <= 2147483647 for key in ("epoch", "generation", "through_commit")))
    final, root, start, closure = [data[key] for key in ("objective", "root_event", "start_receipt", "closure_event")]
    require(set(final) == OBJECTIVE and set(root) == EVENT and set(start) == RECEIPT)
    require(data["scenario_id"] in {"REGION-GRID-01", "REGION-COMMS-01", "REGION-CAPACITY-01"})
    require(root["event_id"] == final["root_event_id"] and root["run_id"] == final["run_id"] and root["target_id"] == final["region_id"])
    require(root["event_type"] == "regional.exercise_started" and root["actor_id"] == "human-local" and root["scenario_id"] == data["scenario_id"])
    require(start["operation"] == "regional.start" and start["role"] == "operator" and start["researcher_id"] == final["created_by"])
    require(start["epoch"] == data["epoch"] and start["generation"] == data["generation"])
    require(root["event_id"] in start["committed_event_ids"] and root["source_action_id"] == start["execution_id"] and root["commit_id"] == start["commit_id"])
    if closure:
        require(set(closure) == EVENT)
        require(closure["event_type"] == "regional.exercise_closed" and closure["actor_id"] == "regional-engine" and closure["scenario_id"] is None)
        require(closure["run_id"] == final["run_id"] and closure["target_id"] == final["region_id"] and not closure["source_action_id"])
        require(root["commit_id"] <= closure["commit_id"] <= data["through_commit"] and closure["sim_time"] >= root["sim_time"])
    require(1 <= len(data["history"]) <= 128)
    previous, revision, last_commit = None, 0, start["commit_id"]
    for entry in data["history"]:
        require(set(entry) == {"board_revision", "objective", "receipt"})
        item, receipt = entry["objective"], entry["receipt"]
        require(set(item) == OBJECTIVE and set(receipt) == RECEIPT)
        require(all(type(receipt[key]) is int and 0 <= receipt[key] <= 2147483647 for key in ("commit_id", "epoch", "generation", "world_revision", "sim_time")))
        require(re.fullmatch(r"researcher-[a-z0-9-]{1,40}:[a-f0-9]{40}", receipt["execution_id"]) is not None)
        require(item["status"] in {"OPEN", "COMPLETED", "CANCELLED"})
        require(entry["board_revision"] > revision and last_commit < receipt["commit_id"] <= data["through_commit"])
        require(receipt["epoch"] == data["epoch"] and receipt["generation"] == data["generation"] and receipt["role"] == "operator")
        require(receipt["target_id"] == final["id"] and not receipt["committed_event_ids"] and receipt["execution_id"].startswith(receipt["researcher_id"] + ":"))
        require(all(item[key] == final[key] for key in ("id", "run_id", "region_id", "root_event_id", "created_by")))
        if previous is None:
            require(receipt["operation"] == "coordination.create" and item["status"] == "OPEN" and item["owner_id"] == final["created_by"] == receipt["researcher_id"])
        else:
            require(previous["status"] == "OPEN")
            operation = receipt["operation"]
            if operation in {"coordination.transfer", "coordination.claim"}:
                require(item["status"] == "OPEN" and item["owner_id"] != previous["owner_id"])
                require(receipt["researcher_id"] == (previous["owner_id"] if operation == "coordination.transfer" else item["owner_id"]))
            else:
                require(item["owner_id"] == previous["owner_id"] == receipt["researcher_id"])
                if operation == "coordination.complete":
                    require(closure and item["status"] == "COMPLETED" and item["completed_event_id"] == closure["event_id"] and receipt["commit_id"] >= closure["commit_id"])
                else: require(operation == "coordination.cancel" and item["status"] == "CANCELLED")
        if item["status"] != "COMPLETED": require(not item["completed_event_id"])
        previous, revision, last_commit = item, entry["board_revision"], receipt["commit_id"]
    require(previous == final)
    require(not any(key in text for key in ('"token"', '"request_id"', '"snapshot"', '"private_key"', '"display_name"')))
    return data


def validate():
    output = ROOT / "artifacts/team_reports"
    report = read_report(output / "completed.json")
    require(read_report(output / "archived.json") == report)
    require(read_report(output / "open.json")["objective"]["status"] == "OPEN")
    packets = json.loads((output / "client_packets.json").read_text())
    world, reply = packets["world"], packets["result"]
    require(not packets["tcp_tested"] and world["session"]["role"] == "viewer")
    require(world["snapshot"] == reply["snapshot"] and world["collaboration"] == reply["collaboration"])
    receipts = {row["commit_id"]: row for row in world["collaboration"]["receipts"]}
    for receipt in [report["start_receipt"], *[step["receipt"] for step in report["history"]]]:
        actual = receipts[receipt["commit_id"]]
        require(receipt["researcher_id"] == actual["researcher"]["researcher_id"] and actual["status"] == "accepted")
        require(all(value == actual[key] for key, value in receipt.items() if key not in {"researcher_id", "role"}))
    events = {event["event_id"]: event for event in world["snapshot"]["events"]}
    for proof in [report["root_event"], report["closure_event"]]:
        actual = events[proof["event_id"]]
        require(all(proof[key] == actual[key] for key in ("event_type", "actor_id", "target_id", "sim_time")))
        require(proof["run_id"] == actual["payload"]["run_id"] and proof["scenario_id"] == actual["payload"].get("scenario_id"))
        require(any(proof["event_id"] in row["committed_event_ids"] and row["commit_id"] == proof["commit_id"] for row in receipts.values()))
    print("PASS team reports: checksums, bounded ownership transitions, receipt/event joins, viewer export, epoch-preserved archive and unchanged world; unsigned synthetic records")


if __name__ == "__main__":
    try:
        if len(sys.argv) == 2:
            data = read_report(Path(sys.argv[1]))
            print("PASS internal consistency / unsigned synthetic report / " + data["objective"]["id"])
        else: validate()
    except (ValueError, KeyError, TypeError, OSError):
        raise SystemExit("Team report validation failed; no world state was changed.") from None
