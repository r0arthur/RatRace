class_name RegionalKernel
extends RefCounted

const Model = preload("res://scripts/regions/regional_model.gd")
const Fixture = preload("res://scripts/builder/builder_fixture.gd")
const EVENT_TYPES: Array[String] = ["regional.exercise_started", "regional.source_restored", "regional.support_requested", "regional.support_assigned", "regional.support_delivered", "regional.support_released", "regional.support_cancelled", "regional.services_changed", "regional.exercise_closed"]
const RUN_FIELDS: Array[String] = ["id", "region_id", "country_id", "scenario_id", "source_service", "started_at", "natural_restore_at", "restored_at", "root_event_id", "source_event_id", "defense_enabled", "phase", "resolved_at", "closed_event_id", "support_status", "support_requested_event_id", "support_event_id", "allocation_event_id", "delivery_event_id", "support_due", "support_delivered_at", "team_slot", "minimum_capacity_pct", "degraded_minutes", "last_sample_at"]
var state: Dictionary
var _world: Dictionary
var _record: Callable
var _time := 0

func initialize(world: Dictionary, time: int, recorder: Callable) -> void:
	_world = world
	_time = time
	_record = recorder
	if not world.has("regional_state"):
		var records: Dictionary = {}
		for item: Dictionary in Model.config().regions: records[item.id] = {"run_id": "", "values": {} if item.mode == "linked_core" else Model.baseline(), "event_id": ""}
		world.regional_state = {"sequence": 0, "regions": records, "runs": {}}
	state = world.regional_state

func summaries(country_id: String = "") -> Array:
	return Model.summary(_world, state, _time, country_id)

func _event(kind: String, target: String, parents: Array, payload: Dictionary, action: Variant = null, actor: String = "regional-engine") -> Dictionary:
	return _record.call(kind, actor, target, action, parents, payload, "completed")

func _deny(reason: String) -> Dictionary:
	return {"status": "rejected", "reason_code": reason, "reply": reason.replace("_", " ")}

func dispatch(action: Dictionary, time: int) -> Dictionary:
	_time = time
	var controller: Dictionary = Model.config().controller
	if action.actor_id != controller.id or controller.role != "exercise_controller" or "regional.exercise" not in controller.scopes: return _deny("regional_permission_denied")
	var region: Dictionary = Model.region(action.target_id)
	if region.is_empty(): return _deny("unknown_region")
	if region.mode == "linked_core": return _deny("district_zero_uses_existing_sector_controls")
	if action.action_type == "regional.recover":
		var current: String = state.regions[region.id].run_id
		if not action.payload.is_empty() or current.is_empty() or "regional.recover" not in controller.scopes: return _deny("active_regional_exercise_required")
		var run: Dictionary = state.runs[current]
		if int(run.restored_at) >= 0: return _deny("regional_source_already_restored")
		_restore_source(run, action.action_id, "human-local", "controller_request")
		step(time)
		return {"status": "accepted", "reason_code": "regional_source_restored", "reply": "Regional source restored; consumer recovery continues on the shared clock."}
	if action.action_type != "regional.start" or not Fixture.closed(action.payload, ["scenario_id", "defense_enabled"]) or not action.payload.scenario_id is String or not action.payload.defense_enabled is bool: return _deny("invalid_regional_command")
	var scenario: Dictionary = Model.scenario(action.payload.scenario_id)
	if scenario.is_empty(): return _deny("unknown_regional_scenario")
	if not state.regions[region.id].run_id.is_empty(): return _deny("region_exercise_already_active")
	if state.runs.values().filter(func(run: Dictionary) -> bool: return run.phase != "RESOLVED").size() >= 4 or int(state.sequence) >= 24: return _deny("regional_exercise_budget")
	state.sequence = int(state.sequence) + 1
	var id: String = "REG-%04d" % int(state.sequence)
	var root_payload: Dictionary = {"run_id": id, "region_id": region.id, "country_id": region.country_id, "scenario_id": scenario.id, "defense_enabled": action.payload.defense_enabled, "graph": Model.config().edges, "classification": "seeded_known", "simulation_mode": "aggregate_rehearsal"}
	if scenario.id == CapacityModel.SCENARIO:
		root_payload["process_model"] = CapacityModel.config().duplicate(true)
		root_payload["process_model_digest"] = Fixture.signature(CapacityModel.config())
	var root: Dictionary = _event("regional.exercise_started", region.id, [], root_payload, action.action_id, "human-local")
	var run: Dictionary = {"id": id, "region_id": region.id, "country_id": region.country_id, "scenario_id": scenario.id, "source_service": scenario.source_service, "started_at": time, "natural_restore_at": time + int(scenario.duration_minutes), "restored_at": -1, "root_event_id": root.event_id, "source_event_id": root.event_id, "defense_enabled": action.payload.defense_enabled, "phase": "ACTIVE", "resolved_at": -1, "closed_event_id": "", "support_status": "NONE", "support_requested_event_id": "", "support_event_id": "", "allocation_event_id": "", "delivery_event_id": "", "support_due": -1, "support_delivered_at": -1, "team_slot": 0, "minimum_capacity_pct": Model.baseline().capacities, "degraded_minutes": {}, "last_sample_at": time}
	for service: String in Model.SERVICES: run.degraded_minutes[service] = 0
	state.runs[id] = run
	state.regions[region.id].run_id = id
	if run.defense_enabled:
		var requested: Dictionary = _event("regional.support_requested", region.country_id, [root.event_id], {"run_id": id, "region_id": region.id, "operation": "fictional_continuity_support"})
		run.support_requested_event_id = requested.event_id
		run.support_event_id = requested.event_id
		run.support_status = "QUEUED"
	_allocate()
	_refresh(run)
	return {"status": "accepted", "reason_code": "regional_exercise_started", "reply": "Regional rehearsal started; support and service changes are recorded."}

func _allocate() -> void:
	var occupied: Dictionary = {}
	for run: Dictionary in state.runs.values():
		if run.support_status in ["ASSIGNED", "DELIVERED"]: occupied[run.country_id + ":" + str(int(run.team_slot))] = true
	var ids: Array = state.runs.keys()
	ids.sort()
	for id: String in ids:
		var run: Dictionary = state.runs[id]
		if run.support_status != "QUEUED" or int(run.restored_at) >= 0: continue
		for slot: int in range(1, int(Model.country(run.country_id).team_slots) + 1):
			var key: String = run.country_id + ":" + str(slot)
			if occupied.has(key): continue
			run.team_slot = slot
			run.support_due = _time + 3
			var assigned: Dictionary = _event("regional.support_assigned", run.country_id, [run.support_requested_event_id], {"run_id": id, "region_id": run.region_id, "country_id": run.country_id, "team_slot": slot, "due": run.support_due, "operation": "fictional_continuity_support"})
			run.allocation_event_id = assigned.event_id
			run.support_event_id = assigned.event_id
			run.support_status = "ASSIGNED"
			occupied[key] = true
			break

func _restore_source(run: Dictionary, action: Variant = null, actor: String = "regional-engine", reason: String = "scheduled_recovery") -> void:
	run.restored_at = _time
	var restored: Dictionary = _event("regional.source_restored", run.region_id, [run.root_event_id], {"run_id": run.id, "source_service": run.source_service, "restored_at": _time, "reason": reason}, action, actor)
	run.source_event_id = restored.event_id
	if run.support_status in ["QUEUED", "ASSIGNED", "DELIVERED"]:
		var delivered: bool = run.support_status == "DELIVERED"
		var release: Dictionary = _event("regional.support_released" if delivered else "regional.support_cancelled", run.country_id, [run.support_event_id, restored.event_id], {"run_id": run.id, "region_id": run.region_id, "team_slot": run.team_slot, "reason": "source_restored"})
		run.support_status = "RELEASED" if delivered else "CANCELLED"
		run.support_event_id = release.event_id

func _refresh(run: Dictionary, sample: Dictionary = {}) -> void:
	var record: Dictionary = state.regions[run.region_id]
	var measured: Dictionary = Model.measure(run, _time) if sample.is_empty() else sample
	var values: Dictionary = measured.values
	run.minimum_capacity_pct = measured.minimum_capacity_pct
	run.degraded_minutes = measured.degraded_minutes
	run.last_sample_at = int(measured.last_sample_at)
	if Fixture.signature(values) != Fixture.signature(record.values):
		var parents: Array = [run.source_event_id]
		if not run.support_event_id.is_empty(): parents.append(run.support_event_id)
		if not record.event_id.is_empty(): parents.append(record.event_id)
		var event: Dictionary = _event("regional.services_changed", run.region_id, parents, {"run_id": run.id, "before": record.values, "after": values, "verification": "bounded_regional_service_model"})
		record.values = values
		record.event_id = event.event_id
	if int(run.restored_at) >= 0: run.phase = "RECOVERING"
	if values.mode == "NORMAL":
		run.phase = "RESOLVED"
		run.resolved_at = _time
		var closed: Dictionary = _event("regional.exercise_closed", run.region_id, [record.event_id], {"run_id": run.id, "state": "RESOLVED", "minimum_capacity_pct": run.minimum_capacity_pct, "degraded_minutes": run.degraded_minutes, "resolved_at": _time})
		run.closed_event_id = closed.event_id
		record.run_id = ""

func prepare_step(time: int) -> void:
	_time = time
	var ids: Array = state.runs.keys()
	ids.sort()
	for id: String in ids:
		var run: Dictionary = state.runs[id]
		if run.phase == "RESOLVED": continue
		if int(run.restored_at) < 0 and time >= int(run.natural_restore_at): _restore_source(run)
		if run.support_status == "ASSIGNED" and time >= int(run.support_due):
			run.support_delivered_at = time
			var delivered: Dictionary = _event("regional.support_delivered", run.region_id, [run.allocation_event_id], {"run_id": run.id, "country_id": run.country_id, "team_slot": run.team_slot, "operation": "fictional_continuity_support", "physical_control": false}, null, "team-" + run.country_id + "-" + str(int(run.team_slot)))
			run.support_status = "DELIVERED"
			run.delivery_event_id = delivered.event_id
			run.support_event_id = delivered.event_id
	_allocate()

func sample_jobs() -> Array:
	var jobs: Array = []
	var ids: Array = state.runs.keys()
	ids.sort()
	for id: String in ids:
		var run: Dictionary = state.runs[id]
		if run.phase == "RESOLVED": continue
		var job: Dictionary = {}
		for key: String in ["id", "region_id", "country_id", "scenario_id", "source_service", "started_at", "natural_restore_at", "restored_at", "defense_enabled", "support_delivered_at"]:
			job[key] = run[key]
		jobs.append(job)
	return jobs

func apply_samples(samples: Dictionary) -> String:
	var jobs: Array = sample_jobs()
	if samples.size() != jobs.size(): return "incomplete_regional_samples"
	# Validate all results before emitting any event. The first distributed slice
	# deliberately recomputes bounded samples centrally; it makes no speedup claim.
	for job: Dictionary in jobs:
		if not samples.has(job.id) or Fixture.signature(samples[job.id]) != Fixture.signature(Model.measure(job, _time)):
			return "unverified_regional_sample"
	for job: Dictionary in jobs: _refresh(state.runs[job.id], samples[job.id])
	return ""

func step(time: int) -> void:
	prepare_step(time)
	for job: Dictionary in sample_jobs(): _refresh(state.runs[job.id])

func validate_structure(time: int = -1) -> String:
	if not Fixture.closed(state, ["sequence", "regions", "runs"]) or not state.regions is Dictionary or not state.runs is Dictionary or not ResearchExperiment._whole(state.sequence) or int(state.sequence) > 24 or int(state.sequence) != state.runs.size() or state.regions.size() != 12: return "Invalid regional runtime."
	var active: Dictionary = {}
	var slots: Dictionary = {}
	for id: String in state.runs:
		var run: Variant = state.runs[id]
		if not Fixture.closed(run, RUN_FIELDS): return "Invalid regional exercise records."
		for field: String in ["id", "region_id", "country_id", "scenario_id", "source_service", "root_event_id", "source_event_id", "phase", "closed_event_id", "support_status", "support_requested_event_id", "support_event_id", "allocation_event_id", "delivery_event_id"]:
			if not run[field] is String: return "Invalid regional exercise identity."
		for field: String in ["started_at", "natural_restore_at", "last_sample_at", "team_slot"]:
			if not ResearchExperiment._whole(run[field]): return "Invalid regional exercise clock."
		for field: String in ["restored_at", "resolved_at", "support_due", "support_delivered_at"]:
			if not LocalWorldAdapter.whole_number(run[field]) or int(run[field]) < -1: return "Invalid regional deadline."
		var region: Dictionary = Model.region(run.region_id)
		var scenario: Dictionary = Model.scenario(run.scenario_id)
		var now: int = time if time >= 0 else int(run.last_sample_at)
		if run.id != id or region.is_empty() or region.mode == "linked_core" or region.country_id != run.country_id or scenario.is_empty() or scenario.source_service != run.source_service or not run.defense_enabled is bool: return "Regional exercise exceeds configured scope."
		if int(run.team_slot) > int(Model.country(run.country_id).team_slots): return "Regional team slot exceeds country capacity."
		if int(run.started_at) > now or int(run.natural_restore_at) != int(run.started_at) + int(scenario.duration_minutes) or int(run.last_sample_at) > now or int(run.last_sample_at) < int(run.started_at): return "Regional exercise clock mismatch."
		if run.phase not in ["ACTIVE", "RECOVERING", "RESOLVED"] or run.support_status not in ["NONE", "QUEUED", "ASSIGNED", "DELIVERED", "RELEASED", "CANCELLED"]: return "Invalid regional exercise phase."
		if not run.minimum_capacity_pct is Dictionary or not run.degraded_minutes is Dictionary or run.minimum_capacity_pct.size() != 6 or run.degraded_minutes.size() != 6: return "Invalid regional metrics."
		if (run.phase == "RESOLVED") != (int(run.resolved_at) >= 0) or int(run.last_sample_at) != (int(run.resolved_at) if run.phase == "RESOLVED" else now): return "Regional progress mismatches the shared clock."
		if int(run.restored_at) >= 0 and (int(run.restored_at) < int(run.started_at) or int(run.restored_at) > mini(now, int(run.natural_restore_at))) or int(run.restored_at) < 0 and now >= int(run.natural_restore_at): return "Invalid regional source recovery."
		if int(run.support_delivered_at) >= 0 and (int(run.support_delivered_at) != int(run.support_due) or int(run.support_due) > now or not run.defense_enabled or int(run.support_due) > Model.restore_at(run)): return "Invalid regional support delivery."
		if run.support_status in ["ASSIGNED", "DELIVERED"]:
			var slot: String = run.country_id + ":" + str(int(run.team_slot))
			if slots.has(slot) or int(run.team_slot) < 1 or int(run.team_slot) > int(Model.country(run.country_id).team_slots): return "Regional team slot conflict."
			slots[slot] = true
		if run.phase != "RESOLVED":
			if active.has(run.region_id): return "Overlapping regional exercises."
			active[run.region_id] = id
		var minimum: Dictionary = Model.baseline().capacities
		var degraded: Dictionary = {}
		for service: String in Model.SERVICES: degraded[service] = 0
		var elapsed: int = int(run.last_sample_at) - int(run.started_at)
		if elapsed > 24: return "Regional exercise exceeds its bounded horizon."
		for at: int in range(int(run.started_at), int(run.last_sample_at) + 1):
			var capacities: Dictionary = Model.compute(run, at).capacities
			for service: String in Model.SERVICES:
				minimum[service] = mini(int(minimum[service]), int(capacities[service]))
				if at > int(run.started_at) and int(capacities[service]) < 100: degraded[service] += 1
		if Fixture.signature(minimum) != Fixture.signature(run.minimum_capacity_pct) or Fixture.signature(degraded) != Fixture.signature(run.degraded_minutes): return "Regional metrics lack measured samples."
	if active.size() > 4: return "Regional concurrency budget exceeded."
	for index: int in range(1, int(state.sequence) + 1):
		if not state.runs.has("REG-%04d" % index): return "Regional episode identity mismatch."
	for config: Dictionary in Model.config().regions:
		var record: Variant = state.regions.get(config.id)
		if not Fixture.closed(record, ["run_id", "values", "event_id"]) or not record.run_id is String or not record.event_id is String: return "Invalid regional projection."
		if record.run_id != active.get(config.id, ""): return "Regional projection lacks its active exercise."
		var at: int = time if time >= 0 or record.run_id.is_empty() else int(state.runs[record.run_id].last_sample_at)
		var expected: Dictionary = {} if config.mode == "linked_core" else Model.baseline() if record.run_id.is_empty() else Model.compute(state.runs[record.run_id], at)
		if Fixture.signature(record.values) != Fixture.signature(expected): return "Regional projection mismatches the deterministic model."
	return ""

func validate_restored(events: Dictionary, time: int) -> String:
	_time = time
	var error: String = validate_structure(time)
	if not error.is_empty(): return error
	for id: String in state.runs:
		var run: Dictionary = state.runs[id]
		var root: Dictionary = events.get(run.root_event_id, {})
		if run.scenario_id == CapacityModel.SCENARIO and (Fixture.signature(root.get("payload", {}).get("process_model")) != Fixture.signature(CapacityModel.config()) or root.get("payload", {}).get("process_model_digest") != Fixture.signature(CapacityModel.config())): return "Capacity exercise lacks its fixed model assumptions."
		if root.get("event_type") != "regional.exercise_started" or root.target_id != run.region_id or root.actor_id != "human-local" or root.sim_time != run.started_at or root.payload.get("run_id") != id or root.payload.get("country_id") != run.country_id or root.payload.get("scenario_id") != run.scenario_id or root.payload.get("defense_enabled") != run.defense_enabled or Fixture.signature(root.payload.get("graph")) != Fixture.signature(Model.config().edges): return "Regional exercise lacks scoped input evidence."
		if int(run.restored_at) >= 0:
			var restored: Dictionary = events.get(run.source_event_id, {})
			if restored.get("event_type") != "regional.source_restored" or restored.target_id != run.region_id or restored.sim_time != run.restored_at or restored.payload.get("run_id") != id or run.root_event_id not in restored.caused_by_event_ids: return "Regional source lacks recovery evidence."
			if restored.payload.get("reason") == "controller_request":
				if restored.actor_id != "human-local": return "Regional recovery lacks controller authority."
			elif restored.payload.get("reason") == "scheduled_recovery":
				if restored.actor_id != "regional-engine" or run.restored_at != run.natural_restore_at: return "Regional scheduled recovery lacks its deadline."
			else: return "Unknown regional recovery source."
		elif run.source_event_id != run.root_event_id: return "Regional source evidence mismatch."
		if run.defense_enabled:
			var requested: Dictionary = events.get(run.support_requested_event_id, {})
			if requested.get("event_type") != "regional.support_requested" or requested.target_id != run.country_id or requested.payload.get("run_id") != id or requested.caused_by_event_ids != [run.root_event_id]: return "Regional support lacks country scope."
			if run.support_status == "NONE": return "Regional defense lacks its request."
		else:
			if run.support_status != "NONE" or not run.support_event_id.is_empty() or int(run.support_delivered_at) >= 0: return "Unapproved regional defense."
		if int(run.team_slot) > 0:
			var allocation: Dictionary = events.get(run.allocation_event_id, {})
			if allocation.get("event_type") != "regional.support_assigned" or allocation.target_id != run.country_id or allocation.payload.get("run_id") != id or allocation.payload.get("team_slot") != run.team_slot or allocation.payload.get("due") != run.support_due or int(run.support_due) != int(allocation.sim_time) + 3 or allocation.caused_by_event_ids != [run.support_requested_event_id]: return "Regional allocation lacks bounded country evidence."
			if allocation.sim_time < run.started_at: return "Regional allocation predates its request."
		if int(run.support_delivered_at) >= 0:
			var delivery: Dictionary = events.get(run.delivery_event_id, {})
			if delivery.get("event_type") != "regional.support_delivered" or delivery.target_id != run.region_id or delivery.actor_id != "team-" + run.country_id + "-" + str(int(run.team_slot)) or delivery.sim_time != run.support_delivered_at or delivery.payload.get("country_id") != run.country_id or delivery.payload.get("physical_control") != false or delivery.payload.get("operation") != "fictional_continuity_support" or delivery.caused_by_event_ids != [run.allocation_event_id]: return "Regional support lacks permitted execution."
		if run.phase == "RESOLVED":
			var closed: Dictionary = events.get(run.closed_event_id, {})
			if closed.get("event_type") != "regional.exercise_closed" or closed.target_id != run.region_id or closed.sim_time != run.resolved_at or closed.payload.get("run_id") != id or Fixture.signature(closed.payload.get("minimum_capacity_pct")) != Fixture.signature(run.minimum_capacity_pct) or Fixture.signature(closed.payload.get("degraded_minutes")) != Fixture.signature(run.degraded_minutes): return "Regional exercise lacks measured closure."
		var expected_phase: String = "RESOLVED" if Model.compute(run, int(run.last_sample_at)).mode == "NORMAL" else "RECOVERING" if int(run.restored_at) >= 0 else "ACTIVE"
		if run.phase != expected_phase: return "Regional phase mismatches process recovery."
		if run.support_status == "NONE":
			if int(run.team_slot) != 0 or int(run.support_due) != -1 or not run.allocation_event_id.is_empty() or not run.delivery_event_id.is_empty(): return "Unrequested regional team allocation."
		elif run.support_status == "QUEUED":
			if run.support_event_id != run.support_requested_event_id or int(run.team_slot) != 0 or int(run.support_due) != -1 or int(run.restored_at) >= 0: return "Regional queue lacks request evidence."
		elif run.support_status == "ASSIGNED":
			if run.support_event_id != run.allocation_event_id or int(run.support_delivered_at) >= 0 or time >= int(run.support_due) or int(run.restored_at) >= 0: return "Regional assignment is overdue or contradictory."
		elif run.support_status == "DELIVERED":
			if run.support_event_id != run.delivery_event_id or int(run.support_delivered_at) < 0 or int(run.restored_at) >= 0: return "Regional delivery mismatches its audit."
		else:
			var released: Dictionary = events.get(run.support_event_id, {})
			var expected: String = "regional.support_released" if run.support_status == "RELEASED" else "regional.support_cancelled"
			var previous: String = run.delivery_event_id if run.support_status == "RELEASED" else run.allocation_event_id if int(run.team_slot) > 0 else run.support_requested_event_id
			if released.get("event_type") != expected or released.target_id != run.country_id or released.payload.get("run_id") != id or released.caused_by_event_ids != [previous, run.source_event_id] or int(run.restored_at) < 0 or (run.support_status == "RELEASED") != (int(run.support_delivered_at) >= 0): return "Regional support release lacks source evidence."
	# Restored historical allocations must respect country capacity, too.
	for left: Dictionary in state.runs.values():
		if int(left.team_slot) == 0: continue
		for right: Dictionary in state.runs.values():
			if left.id >= right.id or left.country_id != right.country_id or int(left.team_slot) != int(right.team_slot): continue
			var left_at: int = int(events[left.allocation_event_id].sim_time)
			var right_at: int = int(events[right.allocation_event_id].sim_time)
			if maxi(left_at, right_at) < mini(Model.restore_at(left), Model.restore_at(right)): return "Regional historical team allocations overlap."
	for region: String in state.regions:
		var record: Dictionary = state.regions[region]
		if record.event_id.is_empty():
			if not record.run_id.is_empty(): return "Regional process lacks evidence."
			continue
		var event: Dictionary = events.get(record.event_id, {})
		if event.get("event_type") != "regional.services_changed" or event.target_id != region or Fixture.signature(event.payload.get("after")) != Fixture.signature(record.values): return "Regional process lacks measured evidence."
	return ""
