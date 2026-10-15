"""Validate exported AquaCore process evidence, causal edges and comparison metrics."""
from pathlib import Path
import json

ROOT = Path(__file__).resolve().parents[1]
SCOPE = {"WTP-001", "PWR-001", "TEL-001", "HSP-001"}
report_path = ROOT / "artifacts/aquacore/comparison.json"
if not report_path.exists():
    raise SystemExit("Run bash scripts/launch.sh test-aquacore to generate the comparison first.")
report = json.loads(report_path.read_text())
assert report["synthetic"] is True and report["isolation"] == "private_snapshot_copies"
assert [case["variant"] for case in report["cases"]] == ["baseline", "backup_available", "backup_unavailable"]
initial = report["initial_snapshot"]
assert initial["save_version"] in (4, 5, 6, 7, 8, 9, 10)
declared = {(edge["from_facility_id"], edge["to_facility_id"], edge["service"])
            for edge in initial["world"]["dependencies"] if edge.get("active", True)}

for case in report["cases"]:
    known = {event["event_id"]: event for event in initial["events"]}
    processes = {facility["id"]: facility["process_state"]
                 for facility in initial["world"]["facilities"] if facility["id"] in SCOPE}
    incident_count = 0
    for event in case["new_events"]:
        assert event["event_id"] == f"evt-{len(known) + 1:06d}"
        assert event["world_id"] == initial["world"]["world_id"]
        assert event["payload"]["synthetic"] is True
        assert all(parent in known for parent in event["caused_by_event_ids"])
        if event["event_type"] == "facility.process_changed":
            assert event["target_id"] in SCOPE
            assert event["payload"]["before"] == processes[event["target_id"]]
            values = event["payload"]["after"]
            for field in ("service_capacity_pct", "equipment_health_pct", "storage_level_pct"):
                if field in values:
                    assert isinstance(values[field], (int, float)) and values[field] == int(values[field])
                    assert 0 <= values[field] <= 100
            processes[event["target_id"]] = values
        elif event["event_type"] == "dependency.evaluated":
            data = event["payload"]
            assert (data["provider_id"], data["consumer_id"], data["service"]) in declared
            assert data["consumer_id"] == event["target_id"]
            assert data["verification"] == "configured_active_edge"
        elif event["event_type"] == "incident.opened":
            incident_count += 1
            data = event["payload"]
            assert set(data["affected_entity_ids"]) <= SCOPE
            assert known[data["root_event_id"]]["event_type"] == "facility.scenario_started"
            assert data["verification"] == "measured_service_degradation"
            for parent in event["caused_by_event_ids"]:
                proof = known[parent]
                assert proof["event_type"] == "facility.process_changed"
                assert proof["target_id"] in data["affected_entity_ids"]
                assert proof["payload"]["after"]["service_capacity_pct"] < 100
        known[event["event_id"]] = event
    assert case["replay"]["matches"] is True
    assert len(case["samples"]) == case["horizon_minutes"] + 1
    metrics = case["metrics"]
    assert metrics["minimum_plant_capacity_pct"] == min(s["plant_capacity_pct"] for s in case["samples"])
    assert metrics["minimum_hospital_capacity_pct"] == min(s["hospital_capacity_pct"] for s in case["samples"])
    assert metrics["plant_degraded_minutes"] == sum(s["plant_capacity_pct"] < 100 for s in case["samples"][1:])
    assert metrics["hospital_degraded_minutes"] == sum(s["hospital_capacity_pct"] < 100 for s in case["samples"][1:])
    for entity_id in SCOPE:
        assert processes[entity_id] == case["final_process"]["facilities"][entity_id]["process_state"]
    assert incident_count == (0 if case["variant"] == "baseline" else 1)
    print(f"PASS {case['variant']}: {len(case['new_events'])} causal events, validated dependencies, process projection and comparison metrics")

assert report["cases"][0]["metrics"]["affected_facilities"] == []
assert report["cases"][1]["metrics"]["minimum_plant_capacity_pct"] == 100
assert report["cases"][1]["metrics"]["minimum_hospital_capacity_pct"] == 100
assert report["cases"][2]["metrics"]["minimum_plant_capacity_pct"] == 0
assert report["cases"][2]["metrics"]["minimum_hospital_capacity_pct"] == 60
print("PASS baseline vs working/failed backup has measured, bounded service consequences")

for name in ("active_snapshot", "maintenance_snapshot"):
    snapshot = json.loads((ROOT / "artifacts/aquacore" / f"{name}.json").read_text())
    assert snapshot["save_version"] in (4, 5, 6, 7, 8, 9, 10)
    assert snapshot["world"]["facility_state"]["incidents"]
    for incident in snapshot["world"]["facility_state"]["incidents"].values():
        assert incident["confidence"] == "deterministic_simulation"
        assert incident["safety_constraints"]["network_enabled"] is False
    print(f"PASS {name} includes synthetic incident, process and workflow evidence")
