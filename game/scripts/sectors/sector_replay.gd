class_name SectorReplay
extends RefCounted

const Adapter = preload("res://scripts/core/local_world_adapter.gd")
const Model = preload("res://scripts/sectors/sector_model.gd")
const Fixture = preload("res://scripts/builder/builder_fixture.gd")

static func ids(adapter: LocalWorldAdapter) -> Array:
	var result: Array = ["PWR-001", "TEL-001", "WTP-001", "HSP-001", "CIV-001", "AIC-001"]
	for key: String in adapter.builder.state.entries: result.append("builder-" + key)
	result.sort()
	return result

static func projection(adapter: LocalWorldAdapter) -> Dictionary:
	var services: Dictionary = {}
	for id: String in ids(adapter): services[id] = adapter.get_entity(id)
	return {"sim_time": adapter.sim_time, "facilities": services, "sector_state": adapter.sectors.state.duplicate(true), "physical_state": adapter.facilities.state.duplicate(true)}

static func sample(adapter: LocalWorldAdapter, minute: int) -> Dictionary:
	var capacities: Dictionary = {}
	for id: String in ids(adapter): capacities[id] = int(adapter.get_entity(id).process_state.get("service_capacity_pct", 100))
	return {"minute": minute, "capacities": capacities}

static func run(initial: Dictionary, scenario: String, variant: String, builders: bool) -> Dictionary:
	var adapter := Adapter.new()
	var error: String = adapter.restore(initial)
	if not error.is_empty():
		adapter.dispose()
		return {"error": error}
	var inputs: Array = []
	var started := Time.get_ticks_usec()
	if variant != "baseline":
		var serial := 0
		var id: String = "sector-compare-%s-%s-%d" % [scenario, variant, adapter.tick]
		while adapter._actions.has(id):
			serial += 1
			id += "-%d" % serial
		var action: Dictionary = {"schema_version": "1.0", "action_id": id, "actor_id": "human-local", "world_id": "district-zero", "target_id": "district-zero", "action_type": "sector.start", "expected_revision": adapter.revision, "payload": {"scenario_id": scenario, "defense_enabled": variant == "defense_enabled", "include_builder": builders}}
		var result: Dictionary = adapter.submit_action(action)
		if result.status != "accepted":
			adapter.dispose()
			return {"error": result.reason_code}
		inputs.append({"at_tick": adapter.tick, "action": action})
	var readings: Array = [sample(adapter, 0)]
	for minute: int in range(1, 33):
		adapter.step()
		readings.append(sample(adapter, minute))
	var minimum: Dictionary = {}
	var downtime: Dictionary = {}
	var organizations: Dictionary = {}
	for id: String in ids(adapter):
		minimum[id] = 100
		downtime[id] = 0
		for reading: Dictionary in readings:
			minimum[id] = mini(minimum[id], int(reading.capacities[id]))
			if int(reading.minute) > 0 and int(reading.capacities[id]) < 100: downtime[id] += 1
		if minimum[id] < 100: organizations[adapter.get_entity(id).organization_id] = true
	var recovery := 0
	for incident: Dictionary in adapter.sectors.state.incidents.values():
		if int(incident.started_at) >= int(initial.sim_time) and incident.resolved_at != null: recovery = maxi(recovery, int(incident.resolved_at) - int(initial.sim_time))
	var final: Dictionary = projection(adapter)
	var snapshot: Dictionary = adapter.snapshot()
	var case: Dictionary = {"variant": variant, "scenario_id": scenario, "include_builder": builders, "horizon_minutes": 32, "inputs": inputs, "samples": readings, "metrics": {"minimum_capacity_pct": minimum, "degraded_minutes": downtime, "organizations_affected": organizations.size(), "recovery_minutes": recovery}, "final_process": final, "process_digest": Fixture.signature(final), "trace_digest": Fixture.signature(snapshot), "new_events": adapter.events.slice(initial.events.size())}
	# Timing is observational and deliberately excluded from deterministic trace digests.
	case["benchmark"] = {"simulation_ms": (Time.get_ticks_usec() - started) / 1000.0, "logical_steps": 32, "new_event_count": case.new_events.size()}
	adapter.dispose()
	return case

static func replay(initial: Dictionary, case: Dictionary) -> Dictionary:
	if not case.get("inputs") is Array or case.inputs.size() > 1 or case.get("horizon_minutes") != 32: return {"matches": false, "error": "invalid_sector_replay_tape"}
	var adapter := Adapter.new()
	var error: String = adapter.restore(initial)
	if not error.is_empty():
		adapter.dispose()
		return {"matches": false, "error": error}
	for input: Variant in case.inputs:
		if not input is Dictionary or input.get("at_tick") != adapter.tick or not input.get("action") is Dictionary:
			adapter.dispose()
			return {"matches": false, "error": "invalid_sector_replay_timing"}
		var result: Dictionary = adapter.submit_action(input.action)
		if result.status != "accepted":
			adapter.dispose()
			return {"matches": false, "error": result.reason_code}
	for minute: int in range(32): adapter.step()
	var trace: String = Fixture.signature(adapter.snapshot())
	var process: String = Fixture.signature(projection(adapter))
	adapter.dispose()
	return {"matches": trace == case.get("trace_digest") and process == case.get("process_digest"), "trace_digest": trace, "process_digest": process}

static func compare(initial: Dictionary, scenario: String = "GRID-01", builders: bool = true) -> Dictionary:
	if scenario not in ["GRID-01", "COMMS-01"]: return {"error": "unknown_curated_scenario"}
	var report: Dictionary = {"schema_version": "1.0", "scenario_id": scenario, "synthetic": true, "classification": "seeded_known", "isolation": "private_snapshot_copies", "initial_snapshot": initial.duplicate(true), "controlled_variable": "Defense variants share the source scenario, scope and 32-minute horizon; only declared backup availability differs. The baseline has no disruption.", "cases": []}
	for variant: String in ["baseline", "defense_enabled", "defense_disabled"]:
		var case: Dictionary = run(initial, scenario, variant, builders)
		if case.has("error"): return case
		case["replay"] = replay(initial, case)
		if not case.replay.matches: return {"error": "sector_replay_mismatch"}
		report.cases.append(case)
	return report
