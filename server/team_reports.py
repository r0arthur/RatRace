"""Portable, unsigned excerpts of one synthetic objective's committed evidence."""
from copy import deepcopy
import hashlib
import json
from typing import Annotated, Literal
from pydantic import Field, StrictInt
from .contracts import Contract
from .coordination import Objective, ResearcherId

MAX_PAYLOAD = 262144
MAX_FILE = 524288
MAX_HISTORY = 128
REPORT_REASONS = {"shared_report_required", "report_epoch_not_found", "report_history_budget_exceeded", "report_objective_not_found"}
Count = Annotated[StrictInt, Field(ge=0, le=2147483647)]
EventId = Annotated[str, Field(pattern=r"^evt-[0-9]{6,10}$")]
ExecutionId = Annotated[str, Field(pattern=r"^researcher-[a-z0-9-]{1,40}:[a-f0-9]{40}$")]
ObjectiveId = Annotated[str, Field(pattern=r"^objective-[0-9]{4}$")]
RegionId = Annotated[str, Field(pattern=r"^region-[a-z0-9-]{1,60}$")]
RunId = Annotated[str, Field(pattern=r"^REG-[0-9]{4}$")]


class ReportRequest(Contract):
    objective_id: ObjectiveId
    epoch: Count | None = None


class Receipt(Contract):
    commit_id: Count
    epoch: Count
    generation: Count
    world_revision: Count
    sim_time: Count
    researcher_id: ResearcherId
    role: Literal["operator"]
    execution_id: ExecutionId
    operation: Literal["regional.start", "coordination.create", "coordination.transfer", "coordination.claim", "coordination.cancel", "coordination.complete"]
    target_id: Annotated[str, Field(pattern=r"^(objective-[0-9]{4}|region-[a-z0-9-]{1,60})$")]
    committed_event_ids: Annotated[list[EventId], Field(max_length=32)]


class ReportObjective(Objective):
    completed_event_id: Annotated[str, Field(max_length=100)] = Field(...)


class History(Contract):
    board_revision: Count
    objective: ReportObjective
    receipt: Receipt


class Evidence(Contract):
    commit_id: Count
    event_id: EventId
    event_type: Literal["regional.exercise_started", "regional.exercise_closed"]
    sim_time: Count
    actor_id: Literal["human-local", "regional-engine"]
    target_id: RegionId
    run_id: RunId
    source_action_id: ExecutionId | Literal[""]
    scenario_id: Literal["REGION-GRID-01", "REGION-COMMS-01", "REGION-CAPACITY-01"] | None


class ReportPayload(Contract):
    schema_version: Literal["1.0"]
    kind: Literal["team_session_report"]
    world_id: Literal["district-zero"]
    provenance: Literal["synthetic_backend_recording"]
    verification: Literal["consistency_only_unsigned"]
    epoch: Count
    generation: Count
    through_commit: Count
    objective: ReportObjective
    history: Annotated[list[History], Field(min_length=1, max_length=MAX_HISTORY)]
    start_receipt: Receipt
    root_event: Evidence
    closure_event: Evidence | None
    scenario_id: Literal["REGION-GRID-01", "REGION-COMMS-01", "REGION-CAPACITY-01"]


class ReportFile(Contract):
    schema_version: Literal["1.0"]
    payload_json: Annotated[str, Field(min_length=1, max_length=MAX_PAYLOAD)]
    sha256: Annotated[str, Field(pattern=r"^[a-f0-9]{64}$")]


def canonical(value):
    return json.dumps(value, sort_keys=True, separators=(",", ":"), ensure_ascii=False, allow_nan=False)


def validate_payload(value):
    data = ReportPayload.model_validate(value).model_dump()
    final, root, closure, start = [data[key] for key in ("objective", "root_event", "closure_event", "start_receipt")]
    if not (start["operation"] == "regional.start" and start["researcher_id"] == final["created_by"]): raise ValueError("report_evidence_mismatch")
    if not (root["event_type"] == "regional.exercise_started" and root["actor_id"] == "human-local"): raise ValueError("report_evidence_mismatch")
    if not (root["event_id"] == final["root_event_id"] and root["target_id"] == start["target_id"] == final["region_id"]): raise ValueError("report_evidence_mismatch")
    if not (root["run_id"] == final["run_id"] and root["commit_id"] == start["commit_id"] > 0): raise ValueError("report_evidence_mismatch")
    if not (root["source_action_id"] == start["execution_id"] and root["event_id"] in start["committed_event_ids"]): raise ValueError("report_evidence_mismatch")
    if not (root["sim_time"] == start["sim_time"]): raise ValueError("report_evidence_mismatch")
    if root["scenario_id"] != data["scenario_id"]: raise ValueError("report_evidence_mismatch")
    if not (start["epoch"] == data["epoch"] and start["generation"] == data["generation"]): raise ValueError("report_evidence_mismatch")
    if not (start["execution_id"].startswith(start["researcher_id"] + ":")): raise ValueError("report_evidence_mismatch")
    if closure:
        if closure["scenario_id"] is not None: raise ValueError("report_evidence_mismatch")
        if not (closure["event_type"] == "regional.exercise_closed" and closure["actor_id"] == "regional-engine" and not closure["source_action_id"]): raise ValueError("report_evidence_mismatch")
        if not (closure["run_id"] == final["run_id"] and closure["target_id"] == final["region_id"]): raise ValueError("report_evidence_mismatch")
        if not (closure["event_id"] != root["event_id"] and root["sim_time"] <= closure["sim_time"]): raise ValueError("report_evidence_mismatch")
        if not (root["commit_id"] <= closure["commit_id"] <= data["through_commit"]): raise ValueError("report_evidence_mismatch")
    previous, revision = None, 0
    last_commit, last_time, last_world = start["commit_id"], start["sim_time"], start["world_revision"]
    for entry in data["history"]:
        item, receipt = entry["objective"], entry["receipt"]
        if not (entry["board_revision"] > revision and last_commit < receipt["commit_id"] <= data["through_commit"]): raise ValueError("report_evidence_mismatch")
        if not (receipt["epoch"] == data["epoch"] and receipt["generation"] == data["generation"]): raise ValueError("report_evidence_mismatch")
        if not (receipt["world_revision"] >= last_world and receipt["sim_time"] >= last_time): raise ValueError("report_evidence_mismatch")
        if not (receipt["execution_id"].startswith(receipt["researcher_id"] + ":")): raise ValueError("report_evidence_mismatch")
        if not (receipt["target_id"] == final["id"] and not receipt["committed_event_ids"]): raise ValueError("report_evidence_mismatch")
        if not (all(item[key] == final[key] for key in ("id", "run_id", "region_id", "root_event_id", "created_by"))): raise ValueError("report_evidence_mismatch")
        if not (item["status"] == "COMPLETED" or not item["completed_event_id"]): raise ValueError("report_evidence_mismatch")
        if previous is None:
            if not (receipt["operation"] == "coordination.create" and item["status"] == "OPEN"): raise ValueError("report_evidence_mismatch")
            if not (item["created_by"] == item["owner_id"] == receipt["researcher_id"]): raise ValueError("report_evidence_mismatch")
        else:
            if not (previous["status"] == "OPEN"): raise ValueError("report_evidence_mismatch")
            operation = receipt["operation"]
            if operation in {"coordination.transfer", "coordination.claim"}:
                if not (item["status"] == "OPEN" and item["owner_id"] != previous["owner_id"]): raise ValueError("report_evidence_mismatch")
                if not (receipt["researcher_id"] == (previous["owner_id"] if operation == "coordination.transfer" else item["owner_id"])): raise ValueError("report_evidence_mismatch")
            else:
                if not (item["owner_id"] == previous["owner_id"] == receipt["researcher_id"]): raise ValueError("report_evidence_mismatch")
                if operation == "coordination.complete":
                    if not (closure and item["status"] == "COMPLETED" and item["completed_event_id"] == closure["event_id"]): raise ValueError("report_evidence_mismatch")
                    if not (receipt["commit_id"] >= closure["commit_id"] and receipt["sim_time"] >= closure["sim_time"]): raise ValueError("report_evidence_mismatch")
                else:
                    if not (operation == "coordination.cancel" and item["status"] == "CANCELLED"): raise ValueError("report_evidence_mismatch")
        previous, revision = item, entry["board_revision"]
        last_commit, last_time, last_world = receipt["commit_id"], receipt["sim_time"], receipt["world_revision"]
    if not (previous == final): raise ValueError("report_evidence_mismatch")
    return data


def validate_report(value):
    try:
        wrapper = ReportFile.model_validate(value).model_dump()
        text = wrapper["payload_json"]
        if len(text.encode()) > MAX_PAYLOAD or hashlib.sha256(text.encode()).hexdigest() != wrapper["sha256"]:
            raise ValueError("report_digest_mismatch")
        data = json.loads(text)
        if canonical(data) != text: raise ValueError("noncanonical_report_payload")
        return validate_payload(data)
    except (ValueError, TypeError, KeyError, AssertionError):
        raise ValueError("invalid_team_report") from None


def checked(body, digest):
    if hashlib.sha256(body.encode()).hexdigest() != digest:
        raise RuntimeError("Stored report evidence digest mismatch.")
    return json.loads(body)


def public_receipt(receipt):
    if receipt["status"] != "accepted" or receipt["researcher"]["role"] != "operator":
        raise RuntimeError("Report evidence is not an accepted operator command.")
    keys = ("commit_id", "epoch", "generation", "world_revision", "sim_time", "execution_id", "operation", "target_id", "committed_event_ids")
    return {**{key: deepcopy(receipt[key]) for key in keys}, "researcher_id": receipt["researcher"]["researcher_id"], "role": "operator"}


def build_report(storage, request):
    epoch = storage.epoch if request.epoch is None else request.epoch
    if epoch > storage.epoch: raise ValueError("report_epoch_not_found")
    connection = storage.connection
    if connection.execute("SELECT COUNT(*) FROM coordination_log").fetchone()[0] != (storage.coordination or {}).get("revision", 0):
        raise RuntimeError("Coordination report history is incomplete.")
    rows = connection.execute("""SELECT l.commit_id,l.body,l.digest,a.body,a.digest FROM coordination_log l
        JOIN commits c ON c.id=l.commit_id LEFT JOIN command_audit a ON a.commit_id=l.commit_id
        WHERE c.epoch=? AND EXISTS(SELECT 1 FROM json_each(l.body,'$.objectives') j WHERE json_extract(j.value,'$.id')=?)
        ORDER BY l.commit_id LIMIT ?""", (epoch, request.objective_id, MAX_HISTORY + 1)).fetchall()
    if len(rows) > MAX_HISTORY: raise ValueError("report_history_budget_exceeded")
    history, previous = [], None
    for commit_id, body, digest, audit_body, audit_digest in rows:
        board = checked(body, digest)
        item = next(item for item in board["objectives"] if item["id"] == request.objective_id)
        if item == previous: continue
        if audit_body is None: raise RuntimeError("Report command receipt is missing.")
        receipt = checked(audit_body, audit_digest)
        if receipt["commit_id"] != commit_id: raise RuntimeError("Report command commit mismatch.")
        history.append({"board_revision": board["revision"], "objective": deepcopy(item), "receipt": public_receipt(receipt)})
        previous = item
    if not history: raise ValueError("report_objective_not_found")
    if epoch == storage.epoch:
        current = next((item for item in (storage.coordination or {}).get("objectives", []) if item["id"] == request.objective_id), None)
        if current != previous: raise RuntimeError("Report objective checkpoint mismatch.")

    def event_proof(event_id):
        row = connection.execute("SELECT body,digest,position FROM events WHERE epoch=? AND event_id=?", (epoch, event_id)).fetchone()
        if row is None: raise RuntimeError("Report exercise evidence is missing.")
        event = checked(row[0], row[1])
        commit = connection.execute("SELECT id FROM commits WHERE epoch=? AND event_count>? ORDER BY id LIMIT 1", (epoch, row[2])).fetchone()
        if commit is None or event["event_id"] != event_id: raise RuntimeError("Report event commit mismatch.")
        return {"commit_id": commit[0], **{key: event[key] for key in ("event_id", "event_type", "sim_time", "actor_id", "target_id")},
                "run_id": event["payload"]["run_id"], "source_action_id": event.get("source_action_id") or "",
                "scenario_id": event["payload"].get("scenario_id")}, event

    root, root_raw = event_proof(previous["root_event_id"])
    # Export a closure for an OPEN/CANCELLED objective too, without claiming objective completion.
    closures = connection.execute("SELECT event_id FROM events WHERE epoch=? AND json_extract(body,'$.event_type')='regional.exercise_closed' AND json_extract(body,'$.payload.run_id')=? LIMIT 2",
                                  (epoch, previous["run_id"])).fetchall()
    if len(closures) > 1: raise RuntimeError("Ambiguous report closure evidence.")
    closure = event_proof(closures[0][0])[0] if closures else None
    start_row = connection.execute("SELECT body,digest FROM command_audit WHERE commit_id=?", (root["commit_id"],)).fetchone()
    if start_row is None: raise RuntimeError("Report start receipt is missing.")
    start = public_receipt(checked(*start_row))
    through = connection.execute("SELECT MAX(id) FROM commits WHERE epoch=?", (epoch,)).fetchone()[0]
    data = {"schema_version": "1.0", "kind": "team_session_report", "world_id": "district-zero",
            "provenance": "synthetic_backend_recording", "verification": "consistency_only_unsigned", "epoch": epoch,
            "generation": history[0]["receipt"]["generation"], "through_commit": through, "objective": previous, "history": history,
            "start_receipt": start, "root_event": root, "closure_event": closure, "scenario_id": root_raw["payload"]["scenario_id"]}
    try:
        data = validate_payload(data)
        text = canonical(data)
        if len(text.encode()) > MAX_PAYLOAD: raise ValueError("report_size_budget_exceeded")
        wrapper = {"schema_version": "1.0", "payload_json": text, "sha256": hashlib.sha256(text.encode()).hexdigest()}
        validate_report(wrapper)
        return wrapper
    except (ValueError, TypeError, KeyError, AssertionError):
        raise RuntimeError("Report evidence is inconsistent.") from None
