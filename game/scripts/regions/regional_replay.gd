class_name RegionalReplay
extends RefCounted

const Local = preload("res://scripts/core/local_world_adapter.gd")
const Model = preload("res://scripts/regions/regional_model.gd")
const Fixture = preload("res://scripts/builder/builder_fixture.gd")

static func run(initial: Dictionary, region_id: String, scenario_id: String, variant: String) -> Dictionary:
	var adapter := Local.new()
	var error: String = adapter.restore(initial)
	if not error.is_empty():
		adapter.dispose()
		return {"error": error}
	var inputs: Array = []
	var started: int = Time.get_ticks_usec()
	if variant != "baseline":
		var action: Dictionary = {"schema_version": "1.0", "action_id": "regional-compare-%s-%s-%d" % [region_id, variant, adapter.tick], "world_id": adapter.world.world_id, "actor_id": "human-local", "target_id": region_id, "action_type": "regional.start", "expected_revision": adapter.revision, "payload": {"scenario_id": scenario_id, "defense_enabled": variant == "defense_enabled"}}
		var serial := 0
		while adapter._actions.has(action.action_id):
			serial += 1
			action.action_id += "-%d" % serial
		var result: Dictionary = adapter.submit_action(action)
		if result.status != "accepted":
			adapter.dispose()
			return {"error": result.reason_code}
		inputs.append({"at_tick": adapter.tick, "action": action})
	var readings: Array = []
	for minute: int in range(25):
		if minute > 0: adapter.step()
		readings.append({"minute": minute, "regions": adapter.regions.summaries()})
	var snapshots: Dictionary = adapter.snapshot()
	var record: Dictionary = adapter.get_entity(region_id)
	var minimum: Dictionary = Model.baseline().capacities
	var degraded: Dictionary = {}
	for service: String in Model.SERVICES:
		degraded[service] = 0
		for reading: Dictionary in readings:
			for row: Dictionary in reading.regions:
				if row.id != region_id: continue
				minimum[service] = mini(int(minimum[service]), int(row.values.capacities[service]))
				if reading.minute > 0 and int(row.values.capacities[service]) < 100: degraded[service] += 1
	var case: Dictionary = {"variant": variant, "region_id": region_id, "scenario_id": scenario_id, "horizon_minutes": 24, "inputs": inputs, "samples": readings, "metrics": {"minimum_capacity_pct": minimum, "degraded_minutes": degraded}, "final_regions": adapter.regions.summaries(), "final_runtime": adapter.regions.state.duplicate(true), "new_events": adapter.events.slice(initial.events.size()), "trace_digest": Fixture.signature(snapshots), "regional_digest": Fixture.signature(adapter.regions.state), "benchmark": {"simulation_ms": (Time.get_ticks_usec() - started) / 1000.0, "logical_steps": 24, "new_event_count": adapter.events.size() - initial.events.size()}}
	if scenario_id == CapacityModel.SCENARIO:
		var metrics: Dictionary = {"peak_pending": {"administration": 0, "business": 0}, "care_unserved_units": 0, "recovery_minutes": 0, "balances_valid": true, "exercised": variant != "baseline"}
		if variant != "baseline":
			var created_id: String = "REG-%04d" % int(adapter.regions.state.sequence)
			for reading: Dictionary in readings:
				for row: Dictionary in reading.regions:
					if row.id != region_id or not row.has("process") or row.process.run_id != created_id: continue
					metrics.balances_valid = metrics.balances_valid and CapacityModel.valid_projection(row.process)
					metrics.care_unserved_units = int(row.process.care_unserved_units)
					metrics.recovery_minutes = int(row.process.elapsed_minutes)
					for service: String in CapacityModel.OFFICES: metrics.peak_pending[service] = int(row.process.queues[service].peak_pending)
		case.metrics["capacity"] = metrics
	adapter.dispose()
	return case

static func replay(initial: Dictionary, case: Dictionary) -> Dictionary:
	if not case.get("inputs") is Array or case.inputs.size() > 1 or case.get("horizon_minutes") != 24: return {"matches": false, "error": "invalid_regional_replay"}
	var adapter := Local.new()
	var error: String = adapter.restore(initial)
	if not error.is_empty():
		adapter.dispose()
		return {"matches": false, "error": error}
	for input: Variant in case.inputs:
		if not input is Dictionary or input.get("at_tick") != adapter.tick or not input.get("action") is Dictionary:
			adapter.dispose()
			return {"matches": false, "error": "invalid_regional_replay_timing"}
		var result: Dictionary = adapter.submit_action(input.action)
		if result.status != "accepted":
			adapter.dispose()
			return {"matches": false, "error": result.reason_code}
	for minute: int in range(24): adapter.step()
	var trace: String = Fixture.signature(adapter.snapshot())
	var regional: String = Fixture.signature(adapter.regions.state)
	adapter.dispose()
	return {"matches": trace == case.get("trace_digest") and regional == case.get("regional_digest"), "trace_digest": trace, "regional_digest": regional}

static func compare(initial: Dictionary, region_id: String = "region-harbor-reach", scenario_id: String = "REGION-GRID-01") -> Dictionary:
	var region: Dictionary = Model.region(region_id)
	if region.is_empty() or region.mode == "linked_core" or Model.scenario(scenario_id).is_empty(): return {"error": "invalid_regional_comparison_scope"}
	for run: Dictionary in initial.world.get("regional_state", {}).get("runs", {}).values():
		if run.phase != "RESOLVED": return {"error": "idle_regional_baseline_required"}
	var report: Dictionary = {"schema_version": "1.0", "synthetic": true, "classification": "seeded_known", "simulation_mode": "aggregate_rehearsal", "isolation": "private_snapshot_copies", "region_id": region_id, "scenario_id": scenario_id, "initial_snapshot": initial.duplicate(true), "controlled_variable": "Defense variants share source, region and horizon; enabled support requires a country-owned team. Baseline has no disruption.", "cases": []}
	for variant: String in ["baseline", "defense_enabled", "defense_disabled"]:
		var case: Dictionary = run(initial, region_id, scenario_id, variant)
		if case.has("error"): return case
		case["replay"] = replay(initial, case)
		if not case.replay.matches: return {"error": "regional_replay_mismatch"}
		report.cases.append(case)
	return report
