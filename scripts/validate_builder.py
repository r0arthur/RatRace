"""Schema and semantic checks for portable authoring fixtures and their world records."""
from pathlib import Path
import json
from jsonschema import Draft202012Validator
from referencing import Registry, Resource

ROOT = Path(__file__).resolve().parents[1]

def load(path):
    return json.loads((ROOT / path).read_text())

def validator(name):
    resources = {}
    for path in (ROOT / "schemas").glob("*.schema.json"):
        schema = json.loads(path.read_text())
        schema["$id"] = path.resolve().as_uri()
        resources[schema["$id"]] = Resource.from_contents(schema)
    uri = (ROOT / "schemas" / name).resolve().as_uri()
    schema = load("schemas/" + name)
    schema["$id"] = uri
    return Draft202012Validator(schema, registry=Registry().with_resources(resources.items()))

def validate_fixture(fixture):
    validator("builder_fixture.schema.json").validate(fixture)
    assert len(json.dumps(fixture, ensure_ascii=False).encode()) <= 65536
    keys, plots = set(), set()
    providers = {p["id"]: p["service"] for p in load("config/world_builder.json")["providers"]}
    for entry in fixture["entries"]:
        assert entry["key"] not in keys and entry["plot_id"] not in plots
        keys.add(entry["key"])
        plots.add(entry["plot_id"])
        assert entry["organization_name"].strip() and entry["facility_name"].strip()
        seen = set()
        for dependency in entry["dependencies"]:
            assert providers[dependency["provider_facility_id"]] == dependency["service"]
            assert dependency["provider_facility_id"] not in seen
            seen.add(dependency["provider_facility_id"])
        for person in entry["staff"]:
            assert person["name"].strip()
            shift = person["schedule"]
            assert "00:15" <= shift["shift_start"] < shift["shift_end"] <= "23:44"
            assert shift["shift_start"] <= shift["break"] < shift["shift_end"]
    return len(keys)

def validate_snapshot(snapshot):
    validator("world.schema.json").validate(snapshot["world"])
    world = snapshot["world"]
    assert world["world_id"] == "district-zero"
    entries = world["builder_state"]["entries"]
    fixture = {"schema_version": "1.0", "world_id": "district-zero", "synthetic": True, "entries": list(entries.values())}
    validate_fixture(fixture)
    plots = {p["id"]: p for p in load("config/world_builder.json")["plots"]}
    facilities = {r["id"]: r for r in world["facilities"]}
    organizations = {r["id"]: r for r in world["organizations"]}
    residents = {r["id"]: r for r in world["residents"]}
    events = {event["event_id"]: event for event in snapshot["events"]}
    for key, entry in entries.items():
        assert entry["key"] == key
        facility = facilities["builder-" + key]
        organization = organizations["org-builder-" + key]
        assert organization == {"id": facility["organization_id"], "name": entry["organization_name"], "sector": entry["sector"]}
        assert facility["name"] == entry["facility_name"] and facility["facility_type"] == entry["facility_type"]
        assert facility["model_service_ids"] == entry["model_service_ids"]
        assert facility["research_scenario_ids"] == entry["research_scenario_ids"]
        assert facility["process_state"] == {"service_capacity_pct": 100, "simulation_mode": "configuration_only"}
        assert facility["location"] == {"district": "district-zero", "x": plots[entry["plot_id"]]["x"], "y": 0, "z": plots[entry["plot_id"]]["z"]}
        assert [s["kind"] for s in facility["systems"]] == ["IT"] + ["AI_SERVICE"] * len(entry["model_service_ids"])
        if facility["facility_type"] == "traditional": assert facility["model_service_ids"] == []
        assert facility["resident_ids"] == [f"resident-builder-{key}-{i}" for i in range(1, len(entry["staff"]) + 1)]
        for index, staff in enumerate(entry["staff"]):
            person = residents[facility["resident_ids"][index]]
            assert person["name"] == staff["name"] and person["role"] == staff["role"]
            assert person["brain_model_id"] == staff["brain_model_id"] and person["schedule"] == staff["schedule"]
            assert person["employer_id"] == organization["id"] and person["work_facility_id"] == facility["id"]
            assert person["allowed_tools"] == (["reply", "ticket.review", "ticket.approve"] if staff["role"] == "Reviewer" else ["reply", "ticket.propose"])
            assert person["id"] in snapshot["society"]["residents"]
        assert facility["dependencies"] == [{**d, "required": True} for d in entry["dependencies"]]
        assert [d for d in world["dependencies"] if d["to_facility_id"] == facility["id"]] == [{"from_facility_id": d["provider_facility_id"], "to_facility_id": facility["id"], "service": d["service"], "active": False} for d in entry["dependencies"]]
        event = events[world["builder_state"]["created_event_ids"][key]]
        validator("event.schema.json").validate(event)
        assert event["event_type"] == "builder.facility_created" and event["target_id"] == facility["id"]
        assert event["actor_id"] == "human-local" and event["payload"]["entry"] == entry
        assert event["payload"]["synthetic"] is True and len(event["payload"]["configuration_digest"]) == 64
    return len(entries)

if __name__ == "__main__":
    validator("world_builder.schema.json").validate(load("config/world_builder.json"))
    assert validate_fixture(load("config/builder_bank.json")) == 1
    print("PASS bank example: schema, model separation, staff, schedules and provider references")
    for name in ("fixture.json", "backend_fixture.json"):
        fixture = load("artifacts/builder/" + name)
        print(f"PASS {name}: {validate_fixture(fixture)} portable facilities")
    for name in ("snapshot.json", "backend_snapshot.json"):
        snapshot = load("artifacts/builder/" + name)
        print(f"PASS {name}: {validate_snapshot(snapshot)} materialized configurations with creation evidence")
