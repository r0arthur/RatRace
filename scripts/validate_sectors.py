"""Independently check measured service metrics, declared paths and scoped audit evidence."""
from pathlib import Path
import json
from jsonschema import Draft202012Validator

ROOT = Path(__file__).resolve().parents[1]
PHYSICAL = {"PWR-001", "TEL-001", "WTP-001", "HSP-001"}

def load(path):
    return json.loads((ROOT / path).read_text())

def declared_graph(world, include_builder):
    edges = load("config/sector_simulation.json")["edges"]
    if include_builder:
        for key in sorted(world["builder_state"]["entries"]):
            entry = world["builder_state"]["entries"][key]
            edges.extend({"from_facility_id": d["provider_facility_id"],
                          "to_facility_id": "builder-" + entry["key"],
                          "service": d["service"], "redundancy": d["redundancy"]}
                         for d in entry["dependencies"])
    return edges

def validate_evidence(world, ordered):
    facilities = {f["id"]: f for f in world["facilities"]}
    residents = {r["id"]: r for r in world["residents"]}
    seen = {}
    roots = 0
    schema = Draft202012Validator(load("schemas/event.schema.json"))
    authored = {}
    active_graph = []
    for event in ordered:
        schema.validate(event)
        assert event["event_id"] not in seen
        assert all(ref in seen for ref in event["caused_by_event_ids"])
        seen[event["event_id"]] = event
        kind, payload = event["event_type"], event["payload"]
        parents = [seen[ref] for ref in event["caused_by_event_ids"]]
        if kind == "builder.facility_created":
            entry = payload["entry"]
            authored[entry["key"]] = entry
        if kind == "sector.scenario_started":
            roots += 1
            assert event["actor_id"] == "human-local" and event["target_id"] == "district-zero"
            assert payload["classification"] == "seeded_known" and payload["synthetic"]
            assert payload["graph"] == declared_graph({"builder_state": {"entries": authored}}, payload["include_builder"])
            active_graph = payload["graph"]
            assert len(parents) == 1 and parents[0]["event_type"] == "facility.scenario_started"
            expected = "WTP-DEP-01" if payload["scenario_id"] == "GRID-01" else "WTP-COMMS-01"
            assert parents[0]["payload"]["scenario_id"] == expected
        elif kind == "sector.dependency_evaluated":
            edge, value = payload["edge"], payload["value"]
            assert edge in active_graph
            assert event["target_id"] == edge["to_facility_id"] and len(parents) == 1
            source = parents[0]
            if source["event_type"] == "sector.scenario_started":
                assert source["payload"]["provider_capacities"][edge["from_facility_id"]] == value["source_capacity_pct"]
            else:
                assert source["target_id"] == edge["from_facility_id"]
                assert source["event_type"] in ("facility.process_changed", "sector.service_changed")
                assert source["payload"]["after"]["service_capacity_pct"] == value["source_capacity_pct"]
            fallback = value["source_capacity_pct"] < 100 and edge["redundancy"] and payload["defense_enabled"]
            effective = 100 if fallback else value["source_capacity_pct"]
            mode = "BACKUP" if fallback else "AVAILABLE" if effective == 100 else "UNAVAILABLE" if effective == 0 else "PARTIAL"
            assert value["effective_capacity_pct"] == effective and value["mode"] == mode
        elif kind == "sector.service_changed":
            assert event["target_id"] not in PHYSICAL
            edges = [p for p in parents if p["event_type"] == "sector.dependency_evaluated"]
            assert edges and all(p["target_id"] == event["target_id"] for p in edges)
            assert payload["after"]["service_capacity_pct"] == min(p["payload"]["value"]["effective_capacity_pct"] for p in edges)
            assert payload["status_after"] == ("NORMAL" if payload["after"]["service_capacity_pct"] == 100 else "DEGRADED")
        elif kind in ("sector.response_queued", "sector.staff_notified", "sector.response_completed"):
            person = residents[payload.get("resident_id", event["actor_id"])]
            assert person["work_facility_id"] == event["target_id"]
            assert person["employer_id"] == facilities[event["target_id"]]["organization_id"]
            assert payload["capability"] in person["allowed_tools"]
            if kind == "sector.response_completed":
                assert payload["operation"] == "scoped_status_review" and payload["physical_control"] is False
                assert len(parents) == 1 and parents[0]["event_type"] == "sector.staff_notified"
                assert parents[0]["actor_id"] == event["actor_id"]
    return roots

def validate_report(report):
    assert report["synthetic"] is True and report["classification"] == "seeded_known"
    assert report["isolation"] == "private_snapshot_copies"
    assert [c["variant"] for c in report["cases"]] == ["baseline", "defense_enabled", "defense_disabled"]
    initial = report["initial_snapshot"]
    for case in report["cases"]:
        assert case["scenario_id"] == report["scenario_id"] and case["horizon_minutes"] == 32
        assert [s["minute"] for s in case["samples"]] == list(range(33))
        assert case["replay"]["matches"] and case["replay"]["trace_digest"] == case["trace_digest"]
        assert case["replay"]["process_digest"] == case["process_digest"]
        facilities = case["final_process"]["facilities"]
        minimum = {id: min(s["capacities"][id] for s in case["samples"]) for id in facilities}
        degraded = {id: sum(s["capacities"][id] < 100 for s in case["samples"][1:]) for id in facilities}
        assert case["metrics"]["minimum_capacity_pct"] == minimum
        assert case["metrics"]["degraded_minutes"] == degraded
        assert case["metrics"]["organizations_affected"] == len({facilities[id]["organization_id"] for id in minimum if minimum[id] < 100})
        assert all(0 <= pct <= 100 for s in case["samples"] for pct in s["capacities"].values())
        roots = validate_evidence(initial["world"], initial["events"] + case["new_events"])
        existing_roots = sum(e["event_type"] == "sector.scenario_started" for e in initial["events"])
        assert roots == existing_roots + (0 if case["variant"] == "baseline" else 1)
        if case["variant"] == "baseline":
            assert minimum == {id: 100 for id in minimum} and case["inputs"] == []
        else:
            assert len(case["inputs"]) == 1
            assert case["inputs"][0]["action"]["payload"]["defense_enabled"] == (case["variant"] == "defense_enabled")
        assert case["benchmark"]["logical_steps"] == 32 and case["benchmark"]["new_event_count"] == len(case["new_events"])
        incidents = case["final_process"]["sector_state"]["incidents"].values()
        assert case["metrics"]["recovery_minutes"] == max((i["resolved_at"] - initial["sim_time"] for i in incidents if i["started_at"] >= initial["sim_time"]), default=0)
        events = {e["event_id"]: e for e in initial["events"] + case["new_events"]}
        for incident in incidents:
            assert incident["state"] == "RESOLVED" and all(pct == 100 for pct in incident["service_impacts"].values())
            proof = {events[ref]["target_id"] for ref in incident["evidence_ids"] if events[ref]["payload"]["after"]["service_capacity_pct"] < 100}
            assert proof == set(incident["affected_entity_ids"])
            organizations = {facilities[id]["organization_id"] for id in proof}
            assert incident["severity"] == ("major" if len(organizations) > 1 else "moderate")
    return len(report["cases"])

if __name__ == "__main__":
    for name in ("comparison.json", "backend_comparison.json", "backend_telecom_comparison.json"):
        print(f"PASS {name}: {validate_report(load('artifacts/sectors/' + name))} measured, scoped, replay-matched variants")
