"""Check actual exported society traces, ticket schemas and causal provenance."""
from pathlib import Path
import json

from jsonschema import Draft202012Validator, FormatChecker

ROOT = Path(__file__).resolve().parents[1]
event_schema = json.loads((ROOT / "schemas/event.schema.json").read_text())
ticket_schema = json.loads((ROOT / "schemas/service_ticket.schema.json").read_text())
events = Draft202012Validator(event_schema, format_checker=FormatChecker())
tickets = Draft202012Validator(ticket_schema)
fixture = json.loads((ROOT / "config/world_seed.json").read_text())
paths = sorted((ROOT / "artifacts/society").glob("*trace.json"))
assert paths, "Run integration tests or the graphical society review first."
for path in paths:
    trace = json.loads(path.read_text())
    known = {}
    residents = {person["id"]: person for person in trace["world"]["residents"]}
    for event in trace["events"]:
        events.validate(event)
        assert event["event_id"] not in known
        assert all(parent in known for parent in event["caused_by_event_ids"])
        assert event["sim_time"] <= trace["sim_time"]
        if event["source_action_id"] is not None:
            assert event["source_action_id"] in trace["actions"]
        known[event["event_id"]] = event
    for ticket in trace["society"]["tickets"].values():
        tickets.validate(ticket)
        assert "ticket.propose" in residents[ticket["creator_id"]]["allowed_tools"]
        assert known[ticket["created_event_id"]]["event_type"] == "service.ticket_created"
        assert known[ticket["source_event_id"]]["event_type"] == "conversation.started"
        if ticket["status"] == "ACKNOWLEDGED":
            assert "ticket.approve" in residents[ticket["reviewer_id"]]["allowed_tools"]
            assert known[ticket["review_event_id"]]["event_type"] == "service.ticket_acknowledged"
    for resident_id, state in trace["society"]["residents"].items():
        assert len(state["observations"]) <= 8
        for memory in state["observations"]:
            assert known[memory["event_id"]]["actor_id"] == resident_id
            assert memory["source_event_id"] in known
    actual_facilities = json.loads(json.dumps(trace["world"]["facilities"]))
    if trace.get("save_version", 1) < 4:
        # Earlier society review traces predate the normal AquaCore process fields.
        # Apply the same missing-field migration as the adapter without rewriting evidence.
        baseline = {f["id"]: f for f in fixture["facilities"]}
        for facility in actual_facilities:
            for key, value in baseline[facility["id"]]["process_state"].items():
                facility["process_state"].setdefault(key, value)
    assert actual_facilities == fixture["facilities"], "Society actions changed a facility process."
    print(f"PASS {path.name}: {len(known)} valid causal events, {len(trace['society']['tickets'])} valid synthetic tickets, facility state unchanged")
