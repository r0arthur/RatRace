"""Bounded team objectives, derived only from committed regional exercise evidence."""
from copy import deepcopy
from typing import Annotated, Literal
from pydantic import Field, StrictInt
from .contracts import Contract

Identifier = Annotated[str, Field(min_length=1, max_length=100)]
ResearcherId = Annotated[str, Field(pattern=r"^researcher-[a-z0-9-]{1,40}$")]


class CoordinationCommand(Contract):
    operation: Literal["create", "transfer", "claim", "complete", "cancel"]
    expected_revision: Annotated[StrictInt, Field(ge=0, le=2147483647)]
    expected_world_revision: Annotated[StrictInt, Field(ge=0)]
    objective_id: Annotated[str, Field(max_length=100)] = ""
    run_id: Annotated[str, Field(max_length=100)] = ""
    owner_id: Annotated[str, Field(max_length=100)] = ""


class Objective(Contract):
    id: Annotated[str, Field(pattern=r"^objective-[0-9]{4}$")]
    run_id: Identifier
    region_id: Identifier
    root_event_id: Identifier
    created_by: ResearcherId
    owner_id: ResearcherId
    status: Literal["OPEN", "COMPLETED", "CANCELLED"]
    completed_event_id: Annotated[str, Field(max_length=100)] = ""


class Board(Contract):
    schema_version: Literal["1.0"] = "1.0"
    revision: Annotated[StrictInt, Field(ge=0, le=2147483647)] = 0
    sequence: Annotated[StrictInt, Field(ge=0, le=9999)] = 0
    objectives: Annotated[list[Objective], Field(max_length=16)] = []


def validate_board(value, snapshot):
    board = Board.model_validate(value).model_dump()
    if board["sequence"] > board["revision"]:
        raise ValueError("Invalid coordination sequence.")
    ids, runs = set(), set()
    exercises = snapshot["world"]["regional_state"]["runs"]
    for item in board["objectives"]:
        run = exercises.get(item["run_id"], {})
        if (item["id"] in ids or item["run_id"] in runs or not 1 <= int(item["id"].split("-")[1]) <= board["sequence"]
                or item["region_id"] != run.get("region_id") or item["root_event_id"] != run.get("root_event_id")
                or (item["status"] == "COMPLETED" and (run.get("phase") != "RESOLVED" or not item["completed_event_id"] or item["completed_event_id"] != run.get("closed_event_id")))
                or (item["status"] != "COMPLETED" and item["completed_event_id"])):
            raise ValueError("Invalid coordination evidence or identity.")
        ids.add(item["id"]); runs.add(item["run_id"])
    return board


def project(board, snapshot):
    rows = []
    runs = snapshot["world"]["regional_state"]["runs"]
    for item in board["objectives"]:
        run = runs[item["run_id"]]
        rows.append({**deepcopy(item), "phase": run["phase"], "closure_event_id": run["closed_event_id"]})
    return {**deepcopy(board), "objectives": rows}


def transition(board, command, researcher, directory, snapshot, storage):
    current = deepcopy(board)
    runs = snapshot["world"]["regional_state"]["runs"]
    operators = {person["researcher_id"] for person in directory if person["role"] == "operator"}
    if current["revision"] >= 2147483647:
        raise ValueError("coordination_budget_exhausted")
    if command.operation == "create":
        if command.objective_id or command.owner_id or not command.run_id:
            raise ValueError("invalid_coordination_fields")
        if len(current["objectives"]) >= 16 or current["sequence"] >= 9999:
            raise ValueError("objective_budget_exhausted")
        run = runs.get(command.run_id)
        if not run:
            raise ValueError("exercise_not_found")
        if any(item["run_id"] == command.run_id for item in current["objectives"]):
            raise ValueError("exercise_already_tracked")
        event = next((event for event in snapshot["events"] if event["event_id"] == run["root_event_id"]), {})
        if not storage.authored_event(event, researcher.id):
            raise ValueError("exercise_starter_required")
        current["sequence"] += 1
        item = {"id": "objective-%04d" % current["sequence"], "run_id": run["id"], "region_id": run["region_id"],
                "root_event_id": run["root_event_id"], "created_by": researcher.id, "owner_id": researcher.id,
                "status": "OPEN", "completed_event_id": ""}
        current["objectives"].append(item)
    else:
        if command.run_id or (command.operation != "transfer" and command.owner_id):
            raise ValueError("invalid_coordination_fields")
        item = next((row for row in current["objectives"] if row["id"] == command.objective_id), None)
        if item is None: raise ValueError("objective_not_found")
        if item["status"] != "OPEN": raise ValueError("objective_already_closed")
        if command.operation == "claim":
            if item["owner_id"] in operators: raise ValueError("objective_owner_still_authorized")
            item["owner_id"] = researcher.id
        else:
            if item["owner_id"] != researcher.id: raise ValueError("objective_owner_required")
            if command.operation == "transfer":
                if command.owner_id not in operators or command.owner_id == item["owner_id"]:
                    raise ValueError("operator_recipient_required")
                item["owner_id"] = command.owner_id
            elif command.operation == "cancel": item["status"] = "CANCELLED"
            elif command.operation == "complete":
                run = runs[item["run_id"]]
                if run["phase"] != "RESOLVED" or not run["closed_event_id"]:
                    raise ValueError("confirmed_closure_required")
                item["status"], item["completed_event_id"] = "COMPLETED", run["closed_event_id"]
    current["revision"] += 1
    return validate_board(current, snapshot), item["id"]
