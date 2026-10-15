"""Validate company configuration, graph scopes and exported business traces."""
import json
import math
from pathlib import Path
from jsonschema import Draft202012Validator

ROOT = Path(__file__).resolve().parents[1]
data = json.loads((ROOT / "config/company_civilization.json").read_text())
schema = json.loads((ROOT / "schemas/company_civilization.schema.json").read_text())
Draft202012Validator.check_schema(schema)
Draft202012Validator(schema).validate(data)
assert data == json.loads((ROOT / "game/data/company_civilization.json").read_text())
countries = {r["id"]: r for r in data["countries"]}
cities = {r["id"]: r for r in data["cities"]}
companies = {r["id"]: r for r in data["companies"]}
employees = {r["id"]: r for r in data["employees"]}
profiles = {r["id"]: r for r in data["model_profiles"]}
assert len(companies) == 8 and len(employees) == 56 and len(profiles) == 8
assert len({r["name"] for r in employees.values()}) == 56
assert len({r["personality"] for r in employees.values()}) == 56
assert len({r["branding"]["exterior_style"] for r in companies.values()}) == 8
assert len({tuple(r["location"]) for r in companies.values()}) == 8

def minute(text):
    hour, minute = map(int, text.split(":"))
    assert 0 <= hour < 24 and 0 <= minute < 60
    return hour * 60 + minute

for company in companies.values():
    country = countries[company["country_id"]]
    assert cities[company["city_id"]]["country_id"] == country["id"]
    assert company["model_profile_id"] in profiles
    assert abs(company["location"][0] - country["center"][0]) < country["size"][0] / 2
    assert abs(company["location"][2] - country["center"][2]) < country["size"][1] / 2
    assert all(math.isfinite(x) for x in company["location"])
    assert minute(company["schedule"]["open"]) < minute(company["schedule"]["meeting"]) < minute(company["schedule"]["close"])
    assert {employees[e]["station"] for e in company["employee_ids"]} == set(range(7))
    for employee_id in company["employee_ids"]:
        employee = employees[employee_id]
        assert employee["company_id"] == company["id"]
        assert employee["employer_id"] == company["organization_id"]
        assert employee["security_profile"]["scope"] == company["id"]
        assert employee["brain_model_id"] in profiles
        schedule = employee["schedule"]
        assert minute(schedule["shift_start"]) <= minute(schedule["break"]) < minute(schedule["shift_end"])
        for link in employee["relationships"]:
            assert employees[link["other_employee_id"]]["company_id"] == company["id"]
print("PASS company schema, data copies, 8 buildings, 56 identities, model profiles, schedules and relationship scopes")

trace_path = ROOT / "artifacts/companies/trace.json"
if trace_path.exists():
    trace = json.loads(trace_path.read_text())
    event_schema = json.loads((ROOT / "schemas/event.schema.json").read_text())
    validator = Draft202012Validator(event_schema)
    known = {}
    for event in trace["events"]:
        validator.validate(event)
        assert event["payload"]["synthetic"] is True
        assert all(parent in known for parent in event["caused_by_event_ids"])
        known[event["event_id"]] = event
    state = trace["world"]["company_state"]
    for employee_id, person in state["employees"].items():
        assert len(person["memories"]) <= 32
        for memory in person["memories"]:
            note = known[memory["event_id"]]
            assert note["actor_id"] == employee_id and note["target_id"] == person["company_id"]
            assert memory["source_event_id"] in known
    for company in state["companies"].values():
        assert all(value > 0 for value in company["metrics"].values())
    assert trace["world"]["facilities"] == json.loads((ROOT / "config/world_seed.json").read_text())["facilities"]
    print(f"PASS {len(known)} causal business events, bounded independent memories, all company workflows and unchanged original facilities")
