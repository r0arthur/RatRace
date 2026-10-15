class_name FacilityReplay
extends RefCounted

const Adapter = preload("res://scripts/core/local_world_adapter.gd")
const PROCESS_IDS: Array[String] = ["WTP-001", "PWR-001", "TEL-001", "HSP-001"]
const HORIZON := 32

static func projection(adapter: LocalWorldAdapter) -> Dictionary:
	var records: Dictionary = {}
	for id: String in PROCESS_IDS: records[id] = adapter.get_entity(id)
	return {"sim_time": adapter.sim_time, "facilities": records, "runtime": adapter.facilities.state.duplicate(true)}

static func digest(value: Variant) -> String:
	# JSON numbers normalize equally for in-memory and file-restored experiments.
	return JSON.stringify(JSON.parse_string(JSON.stringify(value))).sha256_text()

static func sample(adapter: LocalWorldAdapter, minute: int) -> Dictionary:
	var plant: Dictionary = adapter.get_entity("WTP-001").process_state
	var hospital: Dictionary = adapter.get_entity("HSP-001").process_state
	return {"minute": minute, "plant_capacity_pct": plant.service_capacity_pct, "plant_mode": plant.mode, "supply": plant.electrical_supply_state, "storage_pct": plant.storage_level_pct, "hospital_capacity_pct": hospital.service_capacity_pct, "hospital_reserve_minutes": hospital.water_reserve_minutes}

static func run(initial: Dictionary, variant: String, horizon: int = HORIZON) -> Dictionary:
	var adapter := Adapter.new()
	var error: String = adapter.restore(initial)
	if not error.is_empty(): return {"error": error}
	var actions: Array = []
	if variant != "baseline":
		var id: String = "aquacore-comparison-%s-%d" % [variant, adapter.sim_time]
		var action: Dictionary = {"schema_version": "1.0", "action_id": id, "world_id": adapter.world.world_id, "actor_id": "human-local", "target_id": "WTP-001", "action_type": "facility.scenario.start", "expected_revision": adapter.revision, "payload": {"scenario_id": "WTP-DEP-01", "variant": variant}}
		var result: Dictionary = adapter.submit_action(action)
		if result.status != "accepted": return {"error": result.reason_code}
		actions.append({"at_tick": adapter.tick, "action": action})
	var samples: Array = [sample(adapter, 0)]
	for minute: int in range(1, horizon + 1):
		adapter.step()
		samples.append(sample(adapter, minute))
	var min_plant := 100
	var min_hospital := 100
	var plant_minutes := 0
	var hospital_minutes := 0
	for reading: Dictionary in samples:
		min_plant = mini(min_plant, int(reading.plant_capacity_pct))
		min_hospital = mini(min_hospital, int(reading.hospital_capacity_pct))
		if int(reading.minute) > 0:
			if int(reading.plant_capacity_pct) < 100: plant_minutes += 1
			if int(reading.hospital_capacity_pct) < 100: hospital_minutes += 1
	var affected: Dictionary = {}
	var recovery_minutes := 0
	for incident: Dictionary in adapter.facilities.state.incidents.values():
		for id: String in incident.affected_entity_ids: affected[id] = true
		if incident.resolved_sim_time != null: recovery_minutes = maxi(recovery_minutes, int(incident.resolved_sim_time) - int(initial.sim_time))
	return {"variant": variant, "horizon_minutes": horizon, "inputs": actions, "samples": samples, "metrics": {"minimum_plant_capacity_pct": min_plant, "minimum_hospital_capacity_pct": min_hospital, "plant_degraded_minutes": plant_minutes, "hospital_degraded_minutes": hospital_minutes, "affected_facilities": affected.keys(), "recovery_minutes": recovery_minutes}, "final_process": projection(adapter), "process_digest": digest(projection(adapter)), "trace_digest": digest(adapter.snapshot()), "new_events": adapter.events.slice(initial.events.size())}

static func replay(initial: Dictionary, recorded: Dictionary) -> Dictionary:
	var adapter := Adapter.new()
	var error: String = adapter.restore(initial)
	if not error.is_empty(): return {"matches": false, "error": error}
	if not recorded.get("inputs") is Array or recorded.get("inputs", []).size() > 8 or not Adapter.whole_number(recorded.get("horizon_minutes")) or int(recorded.horizon_minutes) < 1 or int(recorded.horizon_minutes) > 120: return {"matches": false, "error": "Invalid replay input tape."}
	for input: Variant in recorded.inputs:
		if not input is Dictionary or input.get("at_tick") != adapter.tick or not input.get("action") is Dictionary: return {"matches": false, "error": "Invalid replay action timing."}
		var result: Dictionary = adapter.submit_action(input.action)
		if result.status != "accepted": return {"matches": false, "error": result.reason_code}
	for minute: int in range(int(recorded.horizon_minutes)): adapter.step()
	var hash_value: String = digest(adapter.snapshot())
	return {"matches": hash_value == recorded.get("trace_digest") and digest(projection(adapter)) == recorded.get("process_digest"), "trace_digest": hash_value, "process_digest": digest(projection(adapter))}

static func compare(initial: Dictionary) -> Dictionary:
	var report: Dictionary = {"schema_version": "1.0", "scenario_id": "WTP-DEP-01", "synthetic": true, "isolation": "private_snapshot_copies", "initial_snapshot": initial.duplicate(true), "cases": [], "controlled_variable": "plant backup availability; the outage, starting snapshot and 32-minute horizon are equal"}
	for variant: String in ["baseline", "backup_available", "backup_unavailable"]:
		var experiment: Dictionary = run(initial, variant)
		if experiment.has("error"): return {"error": experiment.error}
		experiment["replay"] = replay(initial, experiment)
		report.cases.append(experiment)
	return report
