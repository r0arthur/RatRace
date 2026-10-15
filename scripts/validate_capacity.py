"""Independently evaluate the fictional stock/queue recurrence from recorded inputs."""
import json
from pathlib import Path
from jsonschema import Draft202012Validator

ROOT = Path(__file__).resolve().parents[1]
RULES = json.loads((ROOT / "config/capacity_simulation.json").read_text())
REGIONS = json.loads((ROOT / "config/regional_simulation.json").read_text())

def evaluate(run, time):
    start = int(run["started_at"])
    recovery = min(run["natural_restore_at"], run["restored_at"]) if run["restored_at"] >= 0 else run["natural_restore_at"]
    target = {"electricity": 40, "telecom": 100, "water": 40, "administration": 40, "business": 40, "healthcare": 100}
    target["electricity"] = 40 if start < recovery else 100
    stock = 400
    totals = {"produced": 0, "requested": 0, "delivered": 0, "spilled": 0}
    offices = {name: {"pending": 0, "submitted": 0, "completed": 0, "discarded": 0, "peak_pending": 0} for name in ["administration", "business"]}
    history = [{"minute": 0, "buffer_units": 400, "care_capacity_pct": 100, "administration_pending": 0, "business_pending": 0}]
    down, aided = start < recovery, False
    complete = False
    for step in range(1, min(24, time - start) + 1):
        down = start + step < recovery
        aided = run["defense_enabled"] and run["support_delivered_at"] >= 0 and start + step >= run["support_delivered_at"] and down
        target["electricity"] = 40 if down else 100
        for destination in ["water", "administration", "business"]:
            inputs = [100 if aided and edge["redundancy"] else target[edge["from"]] for edge in REGIONS["edges"] if edge["to"] == destination]
            target[destination] = min(min(inputs), target[destination] + 20)
        production = target["water"] + (min(80, 400 - stock) if target["water"] == 100 else 0)
        delivered = min(100, stock + production)
        remaining = stock + production - delivered
        spill = max(0, remaining - 400)
        stock = min(400, remaining)
        for key, value in [("produced", production), ("requested", 100), ("delivered", delivered), ("spilled", spill)]: totals[key] += value
        target["healthcare"] = delivered
        for name, office in offices.items():
            completed = min(office["pending"] + 100, 150 * target[name] // 100)
            waiting = office["pending"] + 100 - completed
            office["submitted"] += 100
            office["completed"] += completed
            office["discarded"] += max(0, waiting - 800)
            office["pending"] = min(800, waiting)
            office["peak_pending"] = max(office["peak_pending"], office["pending"])
            assert office["submitted"] == office["completed"] + office["discarded"] + office["pending"]
        assert 400 + totals["produced"] == stock + totals["delivered"] + totals["spilled"]
        history.append({"minute": step, "buffer_units": stock, "care_capacity_pct": delivered, "administration_pending": offices["administration"]["pending"], "business_pending": offices["business"]["pending"]})
        complete = not down and all(value == 100 for value in target.values()) and stock == 400 and all(office["pending"] == 0 for office in offices.values())
        if complete: break
    values = {"capacities": target, "hospital_reserve_minutes": stock // 100, "support_available": bool(aided), "mode": "NORMAL" if complete else "SUPPORTED" if aided else "SOURCE_OUTAGE" if down else "RECOVERY"}
    process = {"model_id": RULES["model_id"], "scenario_id": RULES["scenario_id"], "region_id": run["region_id"], "run_id": run["id"], "units": RULES["units"], "elapsed_minutes": len(history)-1, "buffer_units": stock, "buffer_capacity_units": 400, "water_produced_units": totals["produced"], "care_requested_units": totals["requested"], "care_delivered_units": totals["delivered"], "water_spilled_units": totals["spilled"], "care_unserved_units": totals["requested"]-totals["delivered"], "queues": offices, "history": history, "mass_balance_ok": True}
    return values, process

def validate_report(report):
    assert report["scenario_id"] == RULES["scenario_id"] and report["isolation"] == "private_snapshot_copies"
    for case in report["cases"]:
        assert case["replay"]["matches"] and len(case["samples"]) == 25
        if case["variant"] == "baseline":
            assert not case["metrics"]["capacity"]["exercised"]
            continue
        run = max((run for run in case["final_runtime"]["runs"].values() if run["region_id"] == report["region_id"]), key=lambda run: run["id"])
        root = next(event for event in case["new_events"] if event["event_id"] == run["root_event_id"])
        assert root["payload"]["process_model"] == RULES and len(root["payload"]["process_model_digest"]) == 64
        for sample in case["samples"]:
            row = next(row for row in sample["regions"] if row["id"] == report["region_id"])
            expected, process = evaluate(run, run["started_at"] + sample["minute"])
            assert row["values"] == expected and row["process"] == process
        final = next(row for row in case["final_regions"] if row["id"] == report["region_id"])["process"]
        assert case["metrics"]["capacity"]["recovery_minutes"] == final["elapsed_minutes"]
        assert case["metrics"]["capacity"]["care_unserved_units"] == final["care_unserved_units"]
        assert all(office["pending"] == 0 for office in final["queues"].values())
    enabled, disabled = report["cases"][1:]
    assert enabled["metrics"]["capacity"]["recovery_minutes"] == 8
    assert disabled["metrics"]["capacity"]["recovery_minutes"] == 15
    assert disabled["metrics"]["capacity"]["care_unserved_units"] == 80

def validate():
    assert RULES == json.loads((ROOT / "game/data/capacity_simulation.json").read_text())
    Draft202012Validator(json.loads((ROOT / "schemas/capacity_simulation.schema.json").read_text())).validate(RULES)
    output = ROOT / "artifacts/capacity"
    for filename in ["comparison.json", "backend_comparison.json"]: validate_report(json.loads((output / filename).read_text()))
    fixture = json.loads((output / "stream_fixture.json").read_text())
    run = fixture["world_envelope"]["snapshot"]["world"]["regional_state"]["runs"]["REG-0001"]
    previous = 0
    for packet in fixture["packets"]:
        assert packet["base_sequence"] == previous and packet["sequence"] == previous + 1
        previous = packet["sequence"]
        assert "snapshot" not in packet and "events" not in packet and packet["region_ids"] == [run["region_id"]]
        for row in packet["regions"]:
            if "process" not in row: continue
            values, process = evaluate(run, packet["sim_time"])
            assert row["values"] == values and row["process"] == process
    parity = json.loads((output / "worker_parity.json").read_text())
    assert parity["matched_full_snapshots"] == parity["matched_event_sequences"] == 18 and parity["countries"] == 4
    print("PASS capacity model: independent stock/queue recurrence, 100 pressure samples, source recovery, complete closure, ten stream packets and four-country worker parity")

if __name__ == "__main__": validate()
