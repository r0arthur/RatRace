"""Independent regional model, country-resource and replay evidence checks."""
from pathlib import Path
import json
from jsonschema import Draft202012Validator

ROOT = Path(__file__).resolve().parents[1]
CONFIG = json.loads((ROOT / "config/regional_simulation.json").read_text())
REGIONS = {r["id"]: r for r in CONFIG["regions"]}
COUNTRIES = {r["id"]: r for r in CONFIG["countries"]}
SERVICES = ["electricity", "telecom", "water", "healthcare", "administration", "business"]

def project(run, at):
    restored = run["natural_restore_at"] if run["restored_at"] < 0 else min(run["natural_restore_at"], run["restored_at"])
    down = at < restored
    aided = run["defense_enabled"] and 0 <= run["support_delivered_at"] <= at and down
    capacities = {"electricity": 100, "telecom": 100}
    capacities[run["source_service"]] = 0 if down else 100
    for target in ("water", "administration", "business"):
        capacities[target] = min(100 if aided and edge["redundancy"] else capacities[edge["from"]] for edge in CONFIG["edges"] if edge["to"] == target)
    water_restored = restored if run["source_service"] == "electricity" else run["started_at"]
    if run["source_service"] == "electricity" and run["support_delivered_at"] >= 0:
        water_restored = min(water_restored, run["support_delivered_at"])
    spent = min(max(0, at - run["started_at"]), water_restored - run["started_at"])
    reserve = max(0, 4 - spent)
    recovery = max(0, at - water_restored)
    if at >= water_restored: reserve = min(4, reserve + recovery)
    care = 100 if water_restored - run["started_at"] < 4 or at - run["started_at"] < 4 else min(100, 60 + recovery * 20)
    capacities["healthcare"] = care
    mode = "SUPPORTED" if aided else "SOURCE_OUTAGE" if down else "RECOVERY" if reserve < 4 or care < 100 else "NORMAL"
    return {"capacities": capacities, "hospital_reserve_minutes": reserve, "support_available": aided, "mode": mode}

def validate_evidence(ordered):
    validator = Draft202012Validator(json.loads((ROOT / "schemas/event.schema.json").read_text()))
    seen, occupied, roots = {}, {}, {}
    for event in ordered:
        validator.validate(event)
        assert event["event_id"] not in seen and all(p in seen for p in event["caused_by_event_ids"])
        seen[event["event_id"]] = event
        kind, data = event["event_type"], event["payload"]
        if not kind.startswith("regional."): continue
        id = data["run_id"]
        if kind == "regional.exercise_started":
            roots[id] = event
            assert event["actor_id"] == "human-local" and event["target_id"] in REGIONS
            region = REGIONS[event["target_id"]]
            assert region["mode"] == "aggregate_rehearsal" and data["country_id"] == region["country_id"]
            assert data["graph"] == CONFIG["edges"] and data["classification"] == "seeded_known"
        else:
            assert id in roots
            root = roots[id]
            country = root["payload"]["country_id"]
            if kind == "regional.support_assigned":
                slot = (country, data["team_slot"])
                assert slot not in occupied and 1 <= data["team_slot"] <= COUNTRIES[country]["team_slots"]
                assert event["target_id"] == country and data["country_id"] == country
                assert data["due"] == event["sim_time"] + 3
                occupied[slot] = id
            elif kind == "regional.support_delivered":
                slot = (country, data["team_slot"])
                assert occupied[slot] == id and data["country_id"] == country
                assert event["actor_id"] == f"team-{country}-{int(data['team_slot'])}" and event["target_id"] == root["target_id"]
                assert data["physical_control"] is False and data["operation"] == "fictional_continuity_support"
                assert len(event["caused_by_event_ids"]) == 1
                assigned = seen[event["caused_by_event_ids"][0]]
                assert assigned["event_type"] == "regional.support_assigned" and assigned["payload"]["due"] == event["sim_time"]
            elif kind in ("regional.support_released", "regional.support_cancelled"):
                if data["team_slot"]:
                    assert occupied.pop((country, data["team_slot"])) == id
                assert event["target_id"] == country
            elif kind == "regional.services_changed":
                assert event["target_id"] == root["target_id"]
                assert data["verification"] == "bounded_regional_service_model"
            elif kind == "regional.exercise_closed":
                assert data["state"] == "RESOLVED" and event["target_id"] == root["target_id"]
    assert not occupied

def validate_report(report):
    assert report["synthetic"] is True and report["classification"] == "seeded_known"
    assert report["simulation_mode"] == "aggregate_rehearsal" and report["isolation"] == "private_snapshot_copies"
    assert [c["variant"] for c in report["cases"]] == ["baseline", "defense_enabled", "defense_disabled"]
    initial = report["initial_snapshot"]
    for case in report["cases"]:
        assert case["horizon_minutes"] == 24 and [s["minute"] for s in case["samples"]] == list(range(25))
        assert case["replay"]["matches"] and case["replay"]["trace_digest"] == case["trace_digest"] and case["replay"]["regional_digest"] == case["regional_digest"]
        selected = [next(r for r in s["regions"] if r["id"] == report["region_id"]) for s in case["samples"]]
        minimum = {service: min(r["values"]["capacities"][service] for r in selected) for service in SERVICES}
        degraded = {service: sum(r["values"]["capacities"][service] < 100 for r in selected[1:]) for service in SERVICES}
        assert case["metrics"] == {"minimum_capacity_pct": minimum, "degraded_minutes": degraded}
        validate_evidence(initial["events"] + case["new_events"])
        if case["variant"] == "baseline":
            assert case["inputs"] == [] and all(pct == 100 for pct in minimum.values())
        else:
            assert len(case["inputs"]) == 1
            action = case["inputs"][0]["action"]
            assert action["target_id"] == report["region_id"] and action["payload"]["defense_enabled"] == (case["variant"] == "defense_enabled")
            run = next(r for r in case["final_runtime"]["runs"].values() if r["root_event_id"] in {e["event_id"] for e in case["new_events"]} and r["region_id"] == report["region_id"])
            assert run["phase"] == "RESOLVED" and run["minimum_capacity_pct"] == minimum and run["degraded_minutes"] == degraded
            for sample, record in zip(case["samples"], selected):
                assert record["values"] == project(run, initial["sim_time"] + sample["minute"])
            assert all(row["status"] == "NORMAL" for row in case["final_regions"] if row["mode"] == "aggregate_rehearsal")
        assert case["benchmark"]["logical_steps"] == 24 and case["benchmark"]["new_event_count"] == len(case["new_events"])
    return len(report["cases"])

if __name__ == "__main__":
    for name in ("comparison.json", "backend_comparison.json", "backend_telecom_comparison.json"):
        report = json.loads((ROOT / "artifacts/regions" / name).read_text())
        print(f"PASS {name}: {validate_report(report)} measured, country-scoped, replay-matched variants")
