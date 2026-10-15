"""Validate fixture schema and referential integrity for RatRace.

Run: python scripts/validate_config.py (requires jsonschema).
"""
from pathlib import Path
import json

try:
    from jsonschema import Draft202012Validator
    from referencing import Registry, Resource
except ImportError as exc:
    raise SystemExit("Install dev dependency first: python -m pip install jsonschema") from exc

ROOT = Path(__file__).resolve().parents[1]
SCHEMA_BASE = (ROOT / "schemas").resolve().as_uri().rstrip("/") + "/"


def load(path: str):
    return json.loads((ROOT / path).read_text())


schema_resources = {}
for schema_path in (ROOT / "schemas").glob("*.schema.json"):
    uri = SCHEMA_BASE + schema_path.name
    schema_obj = json.loads(schema_path.read_text())
    schema_obj["$id"] = uri
    Draft202012Validator.check_schema(schema_obj)
    schema_resources[uri] = Resource.from_contents(schema_obj)
REGISTRY = Registry().with_resources(schema_resources.items())


def check(schema_name: str, data: dict, title: str):
    uri = SCHEMA_BASE + schema_name
    schema_obj = json.loads((ROOT / "schemas" / schema_name).read_text())
    schema_obj["$id"] = uri
    Draft202012Validator(schema_obj, registry=REGISTRY).validate(data)
    print(f"PASS {title}")


check("sector_simulation.schema.json", load("config/sector_simulation.json"), "Bounded multi-sector model")
check("regional_simulation.schema.json", load("config/regional_simulation.json"), "Regional simulation and streaming limits")
check("capacity_simulation.schema.json", load("config/capacity_simulation.json"), "Illustrative capacity, buffer and work queues")
check("team_multiplayer.schema.json", load("config/team_multiplayer.json"), "Bounded local research team multiplayer")
check("population_simulation.schema.json", load("config/population_simulation.json"), "Bounded individual population")
check("city_streaming.schema.json", load("config/city_streaming.json"), "Presentation-only city geometry streaming")
check("research_lab.schema.json", load("config/research_lab.json"), "Scoped research lab")
check("world_builder.schema.json", load("config/world_builder.json"), "Builder plots and capabilities")
check("builder_fixture.schema.json", load("config/builder_bank.json"), "Portable conventional-bank example")
world = load("config/world_seed.json")
check("world.schema.json", world, "World seed")
check("facility.schema.json", load("config/facility_aquacore.json"), "AquaCore facility")
check("facility_simulation.schema.json", load("config/facility_simulation.json"), "Abstract facility simulation")
for facility in world["facilities"]:
    check("facility.schema.json", facility, "Facility " + facility["id"])
for resident in world["residents"]:
    check("resident.schema.json", resident, "Resident " + resident["id"])

facility_ids = {f["id"] for f in world["facilities"]}
org_ids = {o["id"] for o in world["organizations"]}
resident_ids = {r["id"] for r in world["residents"]}
model_ids = {m["id"] for m in load("config/model_registry.json")["models"]}
scenario_ids = {s["id"] for s in load("config/scenario_catalog.json")["scenarios"]}
lab = load("config/research_lab.json")
assert lab["target_id"] in facility_ids and lab["actor_id"] in resident_ids
assert lab["scenario_id"] in scenario_ids
lab_actor = next(r for r in world["residents"] if r["id"] == lab["actor_id"])
assert set(lab["tools"]).issubset(lab_actor["allowed_tools"]), "Research tools exceed fixture actor scope"

assert len(facility_ids) == len(world["facilities"]), "Duplicate facility IDs"
assert len(resident_ids) == len(world["residents"]), "Duplicate resident IDs"
assert len(org_ids) == len(world["organizations"]), "Duplicate organization IDs"
for facility in world["facilities"]:
    assert facility["organization_id"] in org_ids
    assert set(facility["resident_ids"]).issubset(resident_ids)
    assert set(facility["model_service_ids"]).issubset(model_ids)
    assert set(facility["research_scenario_ids"]).issubset(scenario_ids)
    if facility["facility_type"] == "traditional":
        assert not facility["model_service_ids"], "Traditional facility has unexpected AI service"
    for dep in facility["dependencies"]:
        assert dep["provider_facility_id"] in facility_ids
for resident in world["residents"]:
    assert resident["employer_id"] in org_ids
    assert resident["work_facility_id"] in facility_ids
    assert resident["brain_model_id"] in model_ids
    for relation in resident["relationships"]:
        assert relation["other_resident_id"] in resident_ids
for dependency in world["dependencies"]:
    assert dependency["from_facility_id"] in facility_ids
    assert dependency["to_facility_id"] in facility_ids
for event_line in (ROOT / "examples/example_events.jsonl").read_text().splitlines():
    check("event.schema.json", json.loads(event_line), "Example event")

assert load("config/facility_aquacore.json") == world["facilities"][0], "AquaCore copy differs from world seed"
print("PASS configuration reference integrity")

for config_path in sorted((ROOT / "config").glob("*.json")):
    game_path = ROOT / "game" / "data" / config_path.name
    assert game_path.is_file(), f"Missing Godot data copy: {game_path.name}"
    assert json.loads(config_path.read_text()) == json.loads(game_path.read_text()), (
        f"Godot data copy differs from config: {game_path.name}"
    )
    print(f"PASS Godot data copy {game_path.name}")
