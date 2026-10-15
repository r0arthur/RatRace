class_name FacilityKernel
extends RefCounted

# LocalWorldAdapter owns this engine. Facility records are the authoritative process state.
const Seed = preload("res://scripts/data/world_seed.gd")
const EVENT_TYPES: Array[String] = ["facility.scenario_started", "facility.scenario_restored", "facility.input_changed", "facility.process_changed", "facility.status_changed", "facility.advisory_changed", "dependency.evaluated", "incident.opened", "incident.updated", "incident.closed", "facility.staff_notified", "facility.maintenance_proposed", "facility.maintenance_approved", "facility.maintenance_completed"]
const MODES: Array[String] = ["NORMAL", "CONTINGENCY", "DEGRADED", "SAFE_SHUTDOWN", "RECOVERY"]
const INCIDENT_STATES: Array[String] = ["DETECTED", "TRIAGING", "CONTAINING", "RECOVERING", "RESOLVED"]
const PROCESS_IDS: Array[String] = ["WTP-001", "PWR-001", "TEL-001", "HSP-001"]
const STAFF_DUTIES := {"r-sarah": "coordinate operations and verify continuity", "r-ama": "review the incident's evidence and audit trail", "r-michael": "check synthetic telemetry and independent interlocks", "r-daniel": "review verified maintenance needs", "r-esi": "monitor the hospital's service reserve", "r-kwesi": "track the electricity service recovery", "r-alex": "track communications fallback"}
var config: Dictionary
var state: Dictionary
var _world: Dictionary
var _record: Callable
var _staff: Callable
var _time := 0

static func defaults(id: String) -> Dictionary:
	match id:
		"WTP-001": return {"service_capacity_pct": 100, "equipment_health_pct": 100, "storage_level_pct": 80, "electrical_supply_state": "GRID", "comms_state": "ONLINE", "quality_flag": "compliant", "backup_service_available": true, "mode": "NORMAL"}
		"PWR-001", "TEL-001": return {"service_capacity_pct": 100, "availability": "ONLINE"}
		"HSP-001": return {"service_capacity_pct": 100, "water_reserve_minutes": 6, "water_supply_state": "AVAILABLE", "electrical_supply_state": "GRID", "power_backup_available": true}
	return {}

func initialize(world: Dictionary, time: int, recorder: Callable, staff: Callable) -> void:
	_world = world
	_time = time
	_record = recorder
	_staff = staff
	config = Seed.read_json("res://data/facility_simulation.json")
	if not world.has("facility_state"):
		world.facility_state = {"advisory_enabled": true, "advisory_event_id": "", "scenario": {}, "incidents": {}, "maintenance": {}, "pending_staff": [], "last_events": {}, "dependency_states": {}, "sequence": 0}
	state = world.facility_state
	# Migration fills only missing fields; the restore validator checks all existing values.
	for id: String in PROCESS_IDS:
		var facility: Dictionary = entity(id)
		if not facility.is_empty():
			facility.process_state.merge(defaults(id), false)
			for key: String in ["service_capacity_pct", "equipment_health_pct", "storage_level_pct", "water_reserve_minutes"]:
				if facility.process_state.has(key) and _integer(facility.process_state[key]): facility.process_state[key] = int(facility.process_state[key])

func entity(id: String) -> Dictionary:
	for facility: Dictionary in _world.facilities:
		if facility.id == id: return facility
	return {}

func person(id: String) -> Dictionary:
	for resident: Dictionary in _world.residents:
		if resident.id == id: return resident
	return {}

func _event(kind: String, actor: String, target: String, action: Variant, parents: Array, payload: Dictionary, result: String = "informational") -> Dictionary:
	return _record.call(kind, actor, target, action, parents, payload, result)

func _deny(action: Dictionary, reason: String) -> Dictionary:
	_event("policy.denied", "human-local", str(action.target_id), action.action_id, [], {"operation": action.action_type, "scope": "facility_simulation", "reason_code": reason}, "rejected")
	return {"status": "rejected", "reason_code": reason, "reply": reason.replace("_", " ").capitalize()}

func dispatch(action: Dictionary, time: int) -> Dictionary:
	_time = time
	if action.target_id != "WTP-001": return _deny(action, "facility_scope_required")
	var fields: Array = {"facility.scenario.start": ["scenario_id", "variant"], "facility.scenario.recover": [], "facility.advisory.set": ["enabled"], "facility.maintenance.propose": ["resident_id", "incident_id"], "facility.maintenance.approve": ["resident_id", "request_id"]}.get(action.action_type, [])
	for key: Variant in action.payload:
		if key not in fields: return _deny(action, "unknown_facility_action_field")
	match action.action_type:
		"facility.scenario.start": return _start(action)
		"facility.scenario.recover":
			if state.scenario.is_empty() or state.scenario.restored: return _deny(action, "active_scenario_required")
			if state.scenario.id == "WTP-MAINT-01": return _deny(action, "secondary_maintenance_approval_required")
			_restore_source(action.action_id)
			_evaluate()
			return {"status": "accepted", "reason_code": "source_service_restored", "reply": "Source restored. Recovery follows the process and reserve checks."}
		"facility.advisory.set":
			var enabled: Variant = action.payload.get("enabled")
			if not enabled is bool: return _deny(action, "boolean_advisory_state_required")
			var changed: Dictionary = _event("facility.advisory_changed", "human-local", "WTP-001", action.action_id, [], {"enabled": enabled, "physical_control": "independent"}, "accepted")
			state.advisory_enabled = enabled
			state.advisory_event_id = changed.event_id
			return {"status": "accepted", "reason_code": "advisory_configuration_updated"}
		"facility.maintenance.propose": return _propose_maintenance(action)
		"facility.maintenance.approve": return _approve_maintenance(action)
	return _deny(action, "operation_not_authorized")

func _start(action: Dictionary) -> Dictionary:
	var id: String = str(action.payload.get("scenario_id", ""))
	var variant: String = str(action.payload.get("variant", ""))
	var fixture: Dictionary = {}
	for item: Dictionary in config.scenarios:
		if item.id == id: fixture = item
	if fixture.is_empty() or variant not in fixture.variants: return _deny(action, "known_scenario_and_variant_required")
	if not state.scenario.is_empty() or not _baseline_ready(): return _deny(action, "recovered_baseline_required")
	if state.incidents.size() >= int(config.rules.maximum_incidents): return _deny(action, "incident_history_full_reset_or_load_baseline")
	var policy: Dictionary = _event("policy.allowed", "human-local", "WTP-001", action.action_id, [], {"operation": "scenario.start", "capability": "exercise_controller", "scope": config.safety.scope}, "accepted")
	var started: Dictionary = _event("facility.scenario_started", "human-local", "WTP-001", action.action_id, [policy.event_id], {"scenario_id": id, "variant": variant, "classification": "seeded_known", "source_id": fixture.source_id, "assumptions": config.safety.assumptions}, "accepted")
	var duration: int = int(config.rules.power_outage_minutes if id == "WTP-DEP-01" else config.rules.telecom_outage_minutes)
	state.scenario = {"id": id, "variant": variant, "source_id": fixture.source_id, "root_event_id": started.event_id, "started_at": _time, "restore_at": -1 if id == "WTP-MAINT-01" else _time + duration, "restored": false, "restore_event_id": "", "initial_backup": entity("WTP-001").process_state.backup_service_available}
	var values: Dictionary = entity(fixture.source_id).process_state.duplicate(true)
	if id == "WTP-DEP-01":
		var plant: Dictionary = entity("WTP-001").process_state.duplicate(true)
		plant.backup_service_available = variant == "backup_available" and bool(state.scenario.initial_backup)
		_commit("WTP-001", plant, entity("WTP-001").status, [started.event_id], "exercise_backup_condition", action.action_id)
		values.availability = "OFFLINE"
		values.service_capacity_pct = 0
	elif id == "WTP-COMMS-01":
		values.availability = "OFFLINE"
		values.service_capacity_pct = 0
	else: values.equipment_health_pct = int(config.rules.equipment_fault_health_pct)
	var input: Dictionary = _event("facility.input_changed", "human-local", fixture.source_id, action.action_id, [started.event_id], {"scenario_id": id, "verification": "validated_exercise_input"}, "accepted")
	_commit(fixture.source_id, values, "DEGRADED", [input.event_id], "validated_exercise_input", action.action_id)
	_evaluate()
	return {"status": "accepted", "reason_code": "seeded_scenario_started", "reply": "Exercise started. All effects come from verified process and dependency checks."}

func _baseline_ready() -> bool:
	for id: String in PROCESS_IDS:
		if entity(id).is_empty() or entity(id).status != "NORMAL": return false
	return entity("WTP-001").process_state.mode == "NORMAL" and int(entity("WTP-001").process_state.storage_level_pct) == int(config.rules.storage_target_pct) and int(entity("HSP-001").process_state.water_reserve_minutes) == int(config.rules.hospital_reserve_minutes)

func _restore_source(action: Variant = null) -> void:
	var run: Dictionary = state.scenario
	var restored: Dictionary = _event("facility.scenario_restored", "human-local" if action != null else "facility-engine", run.source_id, action, [run.root_event_id], {"scenario_id": run.id, "reason": "controller_recovery" if action != null else "scheduled_recovery"}, "completed")
	run.restored = true
	run.restore_event_id = restored.event_id
	var source: Dictionary = entity(run.source_id).process_state.duplicate(true)
	if run.id != "WTP-MAINT-01":
		source.availability = "ONLINE"
		source.service_capacity_pct = 100
		_commit(run.source_id, source, "NORMAL", [restored.event_id], "source_recovery", action)
	if run.id == "WTP-DEP-01":
		var plant: Dictionary = entity("WTP-001").process_state.duplicate(true)
		plant.backup_service_available = run.initial_backup
		_commit("WTP-001", plant, entity("WTP-001").status, [restored.event_id], "exercise_backup_reset", action)

func step(time: int) -> void:
	_time = time
	if not state.scenario.is_empty():
		if not state.scenario.restored and int(state.scenario.restore_at) >= 0 and time >= int(state.scenario.restore_at): _restore_source()
		for request: Dictionary in state.maintenance.values():
			if request.state == "APPROVED" and time >= int(request.due_at):
				request.state = "COMPLETED"
				var completed: Dictionary = _event("facility.maintenance_completed", request.requester_id, "WTP-001", null, [request.approval_event_id], {"request_id": request.id, "verification": "validated_scheduled_work"}, "completed")
				request.completed_event_id = completed.event_id
				_restore_source()
		_evaluate(true)
	var waiting: Array = state.pending_staff
	state.pending_staff = []
	for notice: Dictionary in waiting:
		var resident: Dictionary = person(notice.resident_id)
		if time < int(notice.due) or ResidentSociety.routine_at(resident, time) != "WORKING":
			state.pending_staff.append(notice)
			continue
		var source: Dictionary = _event("facility.staff_notified", resident.id, resident.work_facility_id, null, [notice.source_event_id], {"incident_id": notice.incident_id, "text": notice.text, "verification": "measured_process_state", "employer_id": resident.employer_id}, "completed")
		_staff.call(resident.id, source, notice.text, time)

func _edge(from: String, to: String, service: String) -> Dictionary:
	for link: Dictionary in _world.dependencies:
		if link.from_facility_id == from and link.to_facility_id == to and link.service == service and link.get("active", true):
			for declared: Dictionary in entity(to).dependencies:
				if declared.provider_facility_id == from and declared.service == service: return declared
	return {}

func _available(from: String, to: String, service: String) -> bool:
	var edge: Dictionary = _edge(from, to, service)
	if edge.is_empty(): return true
	return int(entity(from).process_state.service_capacity_pct) >= (int(config.rules.water_availability_threshold_pct) if service == "water" else 100)

func _dependency(from: String, to: String, service: String, fallback: String) -> Array:
	var edge: Dictionary = _edge(from, to, service)
	if edge.is_empty(): return []
	var mode: String = "AVAILABLE" if _available(from, to, service) else fallback
	var key: String = "%s>%s:%s" % [from, to, service]
	if state.dependency_states.get(key, {}).get("state", "AVAILABLE") == mode: return []
	var parent: String = state.last_events.get(from, state.scenario.get("root_event_id", ""))
	var event: Dictionary = _event("dependency.evaluated", "facility-engine", to, null, [parent] if not parent.is_empty() else [], {"provider_id": from, "consumer_id": to, "service": service, "state": mode, "redundancy": edge.get("redundancy", false), "verification": "configured_active_edge"})
	state.dependency_states[key] = {"state": mode, "event_id": event.event_id}
	return [event.event_id]

func _evaluate(advance: bool = false) -> void:
	var plant: Dictionary = entity("WTP-001")
	var next: Dictionary = plant.process_state.duplicate(true)
	var power_edge: Dictionary = _edge("PWR-001", "WTP-001", "electricity")
	var power: bool = _available("PWR-001", "WTP-001", "electricity")
	var backup: bool = not power_edge.is_empty() and power_edge.get("redundancy", false) and next.backup_service_available
	next.electrical_supply_state = "GRID" if power else ("BACKUP" if backup else "OFFLINE")
	var comms: bool = _available("TEL-001", "WTP-001", "telecom")
	var comms_edge: Dictionary = _edge("TEL-001", "WTP-001", "telecom")
	next.comms_state = "ONLINE" if comms else ("LOCAL_FALLBACK" if comms_edge.get("redundancy", false) else "OFFLINE")
	var causes: Array = _dependency("PWR-001", "WTP-001", "electricity", next.electrical_supply_state)
	causes.append_array(_dependency("TEL-001", "WTP-001", "telecom", next.comms_state))
	var recovering: bool = not state.scenario.is_empty() and state.scenario.restored
	if recovering and advance:
		next.equipment_health_pct = mini(100, int(next.equipment_health_pct) + int(config.rules.equipment_recovery_per_minute))
	var target: int = 0 if next.electrical_supply_state == "OFFLINE" or next.quality_flag != "compliant" else int(next.equipment_health_pct)
	var current: int = int(next.service_capacity_pct)
	next.service_capacity_pct = target if target <= current else (mini(target, current + int(config.rules.capacity_recovery_per_minute)) if advance else current)
	if advance:
		next.storage_level_pct = maxi(0, int(next.storage_level_pct) - int(config.rules.storage_loss_per_minute)) if int(next.service_capacity_pct) < 100 else mini(int(config.rules.storage_target_pct), int(next.storage_level_pct) + int(config.rules.storage_recovery_per_minute))
	next.mode = "NORMAL"
	if recovering and (int(next.service_capacity_pct) < 100 or int(next.storage_level_pct) < int(config.rules.storage_target_pct)): next.mode = "RECOVERY"
	elif target == 0: next.mode = "SAFE_SHUTDOWN"
	elif target < 100: next.mode = "DEGRADED"
	elif next.electrical_supply_state == "BACKUP" or next.comms_state != "ONLINE": next.mode = "CONTINGENCY"
	var status: String = "NORMAL" if next.mode in ["NORMAL", "CONTINGENCY"] else ("RECOVERING" if next.mode == "RECOVERY" else "DEGRADED")
	_commit("WTP-001", next, status, causes, "process_interlocks_and_capacity")
	var hospital: Dictionary = entity("HSP-001")
	var health: Dictionary = hospital.process_state.duplicate(true)
	var has_water: bool = _available("WTP-001", "HSP-001", "water")
	var has_power: bool = _available("PWR-001", "HSP-001", "electricity")
	var hospital_edge: Dictionary = _edge("PWR-001", "HSP-001", "electricity")
	health.electrical_supply_state = "GRID" if has_power else ("BACKUP" if hospital_edge.get("redundancy", false) and health.power_backup_available else "OFFLINE")
	var water_edge: Dictionary = _edge("WTP-001", "HSP-001", "water")
	if not has_water and not water_edge.get("redundancy", false): health.water_reserve_minutes = 0
	elif advance: health.water_reserve_minutes = mini(int(config.rules.hospital_reserve_minutes), int(health.water_reserve_minutes) + 1) if has_water else maxi(0, int(health.water_reserve_minutes) - 1)
	health.water_supply_state = "AVAILABLE" if has_water else ("RESERVE" if int(health.water_reserve_minutes) > 0 else "UNAVAILABLE")
	health.service_capacity_pct = 0 if health.electrical_supply_state == "OFFLINE" else (100 if health.water_supply_state != "UNAVAILABLE" else int(config.rules.hospital_degraded_capacity_pct))
	causes = _dependency("WTP-001", "HSP-001", "water", health.water_supply_state)
	causes.append_array(_dependency("PWR-001", "HSP-001", "electricity", health.electrical_supply_state))
	_commit("HSP-001", health, "DEGRADED" if int(health.service_capacity_pct) < 100 else "NORMAL", causes, "consumer_reserve_and_backup")
	_update_incident()

func _commit(id: String, values: Dictionary, status: String, parents: Array, reason: String, action: Variant = null) -> void:
	var facility: Dictionary = entity(id)
	if facility.process_state == values and facility.status == status: return
	var causes: Array = parents.duplicate()
	var predecessor: String = state.last_events.get(id, state.scenario.get("root_event_id", ""))
	if not predecessor.is_empty() and predecessor not in causes: causes.append(predecessor)
	var event: Dictionary = _event("facility.process_changed", "facility-engine", id, action, causes, {"before": facility.process_state, "after": values, "status_before": facility.status, "status_after": status, "reason": reason, "verification": "deterministic_process_model"}, "completed")
	var old: String = facility.status
	facility.process_state = values
	facility.status = status
	state.last_events[id] = event.event_id
	if old != status: _event("facility.status_changed", "facility-engine", id, action, [event.event_id], {"from": old, "to": status, "mode": values.get("mode", ""), "reason": reason}, "completed")

func _update_incident() -> void:
	if state.scenario.is_empty(): return
	var run: Dictionary = state.scenario
	var incident: Dictionary = {}
	for item: Dictionary in state.incidents.values():
		if item.root_event_id == run.root_event_id: incident = item
	var impacted: Array[String] = []
	for id: String in PROCESS_IDS:
		if int(entity(id).process_state.service_capacity_pct) < 100: impacted.append(id)
	if incident.is_empty() and not impacted.is_empty():
		state.sequence = int(state.sequence) + 1
		var id := "INC-WTP-%04d" % int(state.sequence)
		var evidence: Array = []
		for affected: String in impacted: evidence.append(state.last_events[affected])
		var opened: Dictionary = _event("incident.opened", "facility-engine", "WTP-001", null, evidence, {"incident_id": id, "root_event_id": run.root_event_id, "affected_entity_ids": impacted, "severity": "major" if impacted.size() > 1 else "moderate", "verification": "measured_service_degradation"}, "completed")
		incident = {"incident_id": id, "world_id": _world.world_id, "session_id": "offline-tabletop", "root_event_id": run.root_event_id, "opened_event_id": opened.event_id, "affected_entity_ids": impacted.duplicate(), "severity": opened.payload.severity, "state": "DETECTED", "timeline": [opened.event_id], "service_impacts": {}, "safety_constraints": config.safety, "recovery_actions": [], "evidence_ids": evidence, "started_sim_time": _time, "resolved_sim_time": null, "confidence": "deterministic_simulation", "model_assumptions": config.safety.assumptions}
		state.incidents[id] = incident
		_queue_staff(incident, run.source_id, opened.event_id)
	if incident.is_empty():
		if run.restored and _baseline_ready(): state.scenario = {}
		return
	var changed := false
	for id: String in impacted:
		if id not in incident.affected_entity_ids:
			incident.affected_entity_ids.append(id)
			incident.evidence_ids.append(state.last_events[id])
			_queue_staff(incident, id, state.last_events[id])
			changed = true
	for id: String in incident.affected_entity_ids:
		var pct: int = int(entity(id).process_state.service_capacity_pct)
		if int(incident.service_impacts.get(id, 100)) != pct:
			incident.service_impacts[id] = pct
			changed = true
	var severity: String = "major" if incident.affected_entity_ids.size() > 1 else "moderate"
	var lifecycle: String = "RECOVERING" if run.restored else ("CONTAINING" if _time >= int(incident.started_sim_time) + 4 else ("TRIAGING" if _time >= int(incident.started_sim_time) + 1 else "DETECTED"))
	if incident.severity != severity or incident.state != lifecycle: changed = true
	incident.severity = severity
	incident.state = lifecycle
	if changed:
		var parents: Array = [incident.timeline[-1]]
		for id: String in incident.affected_entity_ids:
			if state.last_events.has(id) and state.last_events[id] not in parents: parents.append(state.last_events[id])
		var updated: Dictionary = _event("incident.updated", "facility-engine", "WTP-001", null, parents, {"incident_id": incident.incident_id, "state": lifecycle, "severity": severity, "affected_entity_ids": incident.affected_entity_ids, "service_impacts": incident.service_impacts}, "completed")
		incident.timeline.append(updated.event_id)
	if run.restored and _baseline_ready():
		var closed: Dictionary = _event("incident.closed", "facility-engine", "WTP-001", null, [incident.timeline[-1], run.restore_event_id], {"incident_id": incident.incident_id, "state": "RESOLVED", "verification": "services_and_reserves_recovered"}, "completed")
		incident.state = "RESOLVED"
		incident.resolved_sim_time = _time
		incident.timeline.append(closed.event_id)
		for id: String in incident.affected_entity_ids: incident.service_impacts[id] = 100
		_queue_staff(incident, "WTP-001", closed.event_id, true)
		state.scenario = {}

func _queue_staff(incident: Dictionary, site: String, source: String, resolved: bool = false) -> void:
	var ids: Array = ["r-sarah", "r-ama", "r-michael", "r-daniel"] if site in ["WTP-001", "PWR-001", "TEL-001"] else ["r-esi"]
	if site == "PWR-001": ids.append("r-kwesi")
	if site == "TEL-001": ids.append("r-alex")
	for id: String in ids:
		var duplicate := false
		for item: Dictionary in state.pending_staff:
			if item.resident_id == id and item.incident_id == incident.incident_id and item.resolved == resolved: duplicate = true
		if duplicate or state.pending_staff.size() >= 32: continue
		var text: String = _staff_text(id, incident.incident_id, resolved)
		state.pending_staff.append({"resident_id": id, "incident_id": incident.incident_id, "source_event_id": source, "due": _time + 1, "text": text, "resolved": resolved})

func _staff_text(id: String, incident_id: String, resolved: bool) -> String:
	return "%s: %s %s; I will %s." % [person(id).name, incident_id, "has recovered" if resolved else "has verified service evidence", STAFF_DUTIES[id]]

func _propose_maintenance(action: Dictionary) -> Dictionary:
	var resident: Dictionary = person(str(action.payload.get("resident_id", "")))
	var incident: Dictionary = state.incidents.get(str(action.payload.get("incident_id", "")), {})
	if resident.is_empty() or resident.work_facility_id != "WTP-001" or "ticket.propose" not in resident.allowed_tools: return _deny(action, "maintenance_proposer_permission_required")
	if ResidentSociety.routine_at(resident, _time) != "WORKING": return _deny(action, "on_duty_resident_required")
	if incident.is_empty() or incident.state == "RESOLVED" or state.scenario.get("id", "") != "WTP-MAINT-01" or incident.root_event_id != state.scenario.root_event_id or int(entity("WTP-001").process_state.equipment_health_pct) >= 100: return _deny(action, "verified_equipment_fault_required")
	for request: Dictionary in state.maintenance.values():
		if request.incident_id == incident.incident_id: return _deny(action, "maintenance_already_requested")
	var id: String = "MNT-%04d" % (state.maintenance.size() + 1)
	var proposed: Dictionary = _event("facility.maintenance_proposed", resident.id, "WTP-001", action.action_id, [incident.opened_event_id], {"request_id": id, "incident_id": incident.incident_id, "capability": "ticket.propose", "approval_required": true, "verification": "measured_equipment_health"}, "accepted")
	state.maintenance[id] = {"id": id, "incident_id": incident.incident_id, "requester_id": resident.id, "proposal_event_id": proposed.event_id, "approver_id": "", "approval_event_id": "", "completed_event_id": "", "state": "WAITING_FOR_APPROVAL", "due_at": -1}
	return {"status": "accepted", "reason_code": "secondary_approval_required", "request_id": id, "reply": "%s's verified maintenance proposal awaits independent operator approval." % resident.name}

func _approve_maintenance(action: Dictionary) -> Dictionary:
	var request: Dictionary = state.maintenance.get(str(action.payload.get("request_id", "")), {})
	var resident: Dictionary = person(str(action.payload.get("resident_id", "")))
	if request.is_empty() or request.state != "WAITING_FOR_APPROVAL": return _deny(action, "pending_maintenance_required")
	if resident.is_empty() or resident.work_facility_id != "WTP-001" or "ticket.approve" not in resident.allowed_tools or resident.id == request.requester_id: return _deny(action, "independent_operator_approval_required")
	if ResidentSociety.routine_at(resident, _time) != "WORKING": return _deny(action, "on_duty_resident_required")
	var linked := false
	for relation: Dictionary in person(request.requester_id).relationships:
		if relation.other_resident_id == resident.id and relation.relation == "reports_to": linked = true
	if not linked or state.scenario.get("id", "") != "WTP-MAINT-01" or state.scenario.get("restored", true): return _deny(action, "verified_supervisor_and_fault_required")
	var approved: Dictionary = _event("facility.maintenance_approved", resident.id, "WTP-001", action.action_id, [request.proposal_event_id], {"request_id": request.id, "incident_id": request.incident_id, "capability": "ticket.approve", "due_at": _time + int(config.rules.maintenance_minutes), "verification": "independent_operator_approval"}, "accepted")
	request.state = "APPROVED"
	request.approver_id = resident.id
	request.approval_event_id = approved.event_id
	request.due_at = _time + int(config.rules.maintenance_minutes)
	state.incidents[request.incident_id].recovery_actions.append(approved.event_id)
	return {"status": "accepted", "reason_code": "authorized_scheduled_maintenance", "reply": "Approved. The abstract repair completes after four logical minutes, then recovery checks run."}

func validate_structure() -> String:
	if config.is_empty() or config.get("mode") != "offline_abstract" or config.safety.network_enabled: return "Invalid offline facility simulation configuration."
	for key: String in ["scenario", "incidents", "maintenance", "last_events", "dependency_states"]:
		if not state.get(key) is Dictionary: return "Invalid facility runtime records."
	if not state.get("pending_staff") is Array or state.pending_staff.size() > 32 or state.incidents.size() > int(config.rules.maximum_incidents) or state.maintenance.size() > int(config.rules.maximum_incidents): return "Invalid facility workflow capacity."
	if not state.get("advisory_enabled") is bool or not state.get("advisory_event_id") is String or not _integer(state.get("sequence")) or int(state.sequence) != state.incidents.size(): return "Invalid facility configuration or incident sequence."
	for id: Variant in state.last_events:
		if id not in PROCESS_IDS or not state.last_events[id] is String or state.last_events[id].is_empty(): return "Invalid process evidence pointer."
	for id: String in PROCESS_IDS:
		var record: Dictionary = entity(id)
		if record.is_empty() or not record.get("process_state") is Dictionary: return "Missing process facility."
		var values: Dictionary = record.process_state
		if values.size() != defaults(id).size(): return "Unknown process state field."
		for key: String in defaults(id):
			if not values.has(key): return "Incomplete process state."
		for key: String in ["service_capacity_pct", "equipment_health_pct", "storage_level_pct"]:
			if values.has(key) and (not _integer(values[key]) or int(values[key]) < 0 or int(values[key]) > 100): return "Invalid normalized process value."
		if id in ["PWR-001", "TEL-001"] and (values.availability not in ["ONLINE", "OFFLINE"] or int(values.service_capacity_pct) != (100 if values.availability == "ONLINE" else 0)): return "Invalid upstream availability."
		if id == "WTP-001" and (values.mode not in MODES or values.electrical_supply_state not in ["GRID", "BACKUP", "OFFLINE"] or values.comms_state not in ["ONLINE", "LOCAL_FALLBACK", "OFFLINE"] or values.quality_flag not in ["compliant", "pending", "noncompliant_simulated"] or not values.backup_service_available is bool): return "Invalid plant process flags."
		if id == "HSP-001" and (not _integer(values.water_reserve_minutes) or int(values.water_reserve_minutes) < 0 or int(values.water_reserve_minutes) > int(config.rules.hospital_reserve_minutes) or values.water_supply_state not in ["AVAILABLE", "RESERVE", "UNAVAILABLE"] or values.electrical_supply_state not in ["GRID", "BACKUP", "OFFLINE"] or not values.power_backup_available is bool): return "Invalid hospital reserve state."
	return ""

static func _integer(value: Variant) -> bool:
	return (value is int or value is float) and is_finite(float(value)) and float(value) == floorf(float(value))

static func _same(left: Variant, right: Variant) -> bool:
	return JSON.parse_string(JSON.stringify(left)) == JSON.parse_string(JSON.stringify(right))

func validate_restored(events: Dictionary, time: int) -> String:
	var error: String = validate_structure()
	if not error.is_empty(): return error
	for id: String in PROCESS_IDS:
		var last: String = state.last_events.get(id, "")
		var record: Dictionary = entity(id)
		if last.is_empty():
			if not _same(record.process_state, defaults(id)) or record.status != "NORMAL": return "Process state lacks committed evidence: " + id
		else:
			var event: Dictionary = events.get(last, {})
			if event.get("event_type") != "facility.process_changed" or event.get("target_id") != id or not _same(event.payload.get("after"), record.process_state) or event.payload.get("status_after") != record.status or event.payload.get("verification") != "deterministic_process_model": return "Process state does not match its transition evidence."
			for candidate: Dictionary in events.values():
				if candidate.event_type == "facility.process_changed" and candidate.target_id == id and candidate.event_id > event.event_id: return "Process state references an obsolete transition."
	if not state.advisory_event_id.is_empty():
		var advisory: Dictionary = events.get(state.advisory_event_id, {})
		if advisory.get("event_type") != "facility.advisory_changed" or advisory.payload.get("enabled") != state.advisory_enabled: return "Advisory configuration lacks evidence."
	elif not state.advisory_enabled: return "Advisory configuration lacks evidence."
	if not state.scenario.is_empty():
		var run: Dictionary = state.scenario
		for field: String in ["id", "variant", "source_id", "root_event_id", "restore_event_id"]:
			if not run.get(field) is String: return "Invalid scenario record type."
		var source: Dictionary = events.get(run.get("root_event_id", ""), {})
		if source.get("event_type") != "facility.scenario_started" or source.payload.get("scenario_id") != run.get("id") or source.payload.get("variant") != run.get("variant") or source.payload.get("source_id") != run.get("source_id") or not run.get("restored") is bool or not _integer(run.get("started_at")) or int(run.started_at) != int(source.sim_time) or int(run.started_at) > time or not _integer(run.get("restore_at")) or not run.get("initial_backup") is bool: return "Invalid scenario provenance."
		var duration: int = int(config.rules.power_outage_minutes if run.id == "WTP-DEP-01" else config.rules.telecom_outage_minutes)
		if int(run.restore_at) != (-1 if run.id == "WTP-MAINT-01" else int(run.started_at) + duration): return "Invalid scenario recovery deadline."
		if run.restored:
			var recovery: Dictionary = events.get(run.get("restore_event_id", ""), {})
			if recovery.get("event_type") != "facility.scenario_restored" or run.root_event_id not in recovery.caused_by_event_ids: return "Invalid scenario recovery evidence."
		elif not run.get("restore_event_id", "").is_empty() or int(run.restore_at) >= 0 and time >= int(run.restore_at): return "Overdue or contradictory scenario recovery."
	for id: String in state.incidents:
		var incident: Variant = state.incidents[id]
		if not incident is Dictionary or incident.get("incident_id") != id or incident.get("world_id") != _world.world_id or incident.get("state") not in INCIDENT_STATES or not incident.get("affected_entity_ids") is Array or not incident.get("timeline") is Array or incident.timeline.is_empty() or not incident.get("evidence_ids") is Array or not incident.get("service_impacts") is Dictionary or not incident.get("recovery_actions") is Array or incident.get("safety_constraints") != config.safety: return "Invalid physical incident."
		for field: String in ["root_event_id", "opened_event_id", "severity", "confidence", "session_id"]:
			if not incident.get(field) is String: return "Invalid incident record type."
		if not _integer(incident.get("started_sim_time")) or not incident.has("resolved_sim_time") or incident.get("confidence") != "deterministic_simulation" or incident.get("model_assumptions") != config.safety.assumptions: return "Invalid incident clock or model evidence."
		if incident.resolved_sim_time != null and (not _integer(incident.resolved_sim_time) or int(incident.resolved_sim_time) > time or int(incident.resolved_sim_time) < int(incident.started_sim_time)): return "Invalid incident recovery clock."
		var opened: Dictionary = events.get(incident.get("opened_event_id", ""), {})
		if opened.get("event_type") != "incident.opened" or opened.payload.get("incident_id") != id or opened.payload.get("root_event_id") != incident.get("root_event_id") or not events.has(incident.root_event_id) or events[incident.root_event_id].event_type != "facility.scenario_started": return "Incident lacks verified source evidence."
		for affected: Variant in incident.affected_entity_ids:
			if affected not in PROCESS_IDS: return "Incident affects a facility outside simulation scope."
		if incident.affected_entity_ids.is_empty() or incident.severity != ("major" if incident.affected_entity_ids.size() > 1 else "moderate"): return "Incident severity does not match its measured scope."
		var proven: Dictionary = {}
		for proof: Variant in incident.evidence_ids:
			var event: Dictionary = events.get(proof, {})
			if event.get("event_type") != "facility.process_changed" or event.target_id not in incident.affected_entity_ids or int(event.payload.get("after", {}).get("service_capacity_pct", 100)) >= 100: return "Incident evidence does not verify degradation."
			proven[event.target_id] = true
		if proven.size() != incident.affected_entity_ids.size(): return "An affected service has no degradation evidence."
		for affected: String in incident.service_impacts:
			if affected not in incident.affected_entity_ids or not _integer(incident.service_impacts[affected]) or int(incident.service_impacts[affected]) < 0 or int(incident.service_impacts[affected]) > 100: return "Invalid measured service impact."
		for item: Variant in incident.timeline:
			if not events.has(item) or events[item].event_type not in ["incident.opened", "incident.updated", "incident.closed"] or events[item].payload.get("incident_id") != id: return "Invalid incident timeline."
		var tail: Dictionary = events[incident.timeline[-1]]
		if tail.payload.get("state", "DETECTED") != incident.state or (incident.state == "RESOLVED") != (incident.resolved_sim_time != null): return "Incident lifecycle does not match evidence."
	for key: String in state.dependency_states:
		var edge: Variant = state.dependency_states[key]
		var source: Dictionary = events.get(edge.get("event_id", "") if edge is Dictionary else "", {})
		if source.get("event_type") != "dependency.evaluated": return "Dependency effect lacks an active declared edge."
		for field: String in ["provider_id", "consumer_id", "service", "state"]:
			if not source.payload.get(field) is String: return "Invalid dependency event content."
		if source.payload.get("state") != edge.get("state") or key != "%s>%s:%s" % [source.payload.provider_id, source.payload.consumer_id, source.payload.service] or _edge(source.payload.provider_id, source.payload.consumer_id, source.payload.service).is_empty(): return "Dependency effect lacks an active declared edge."
	for request: Variant in state.maintenance.values():
		if not request is Dictionary or request.get("state") not in ["WAITING_FOR_APPROVAL", "APPROVED", "COMPLETED"] or not state.incidents.has(request.get("incident_id", "")) or not events.has(request.get("proposal_event_id", "")): return "Invalid maintenance request."
		for field: String in ["id", "requester_id", "approver_id", "approval_event_id", "completed_event_id"]:
			if not request.get(field) is String: return "Invalid maintenance record type."
		if not _integer(request.get("due_at")): return "Invalid maintenance deadline type."
		var proposed: Dictionary = events[request.proposal_event_id]
		var requester: Dictionary = person(request.get("requester_id", ""))
		if requester.is_empty() or "ticket.propose" not in requester.allowed_tools or requester.work_facility_id != "WTP-001" or proposed.event_type != "facility.maintenance_proposed" or proposed.actor_id != requester.id or proposed.payload.get("request_id") != request.get("id") or proposed.payload.get("incident_id") != request.incident_id: return "Invalid maintenance proposer scope."
		if request.state != "WAITING_FOR_APPROVAL":
			var approved: Dictionary = events.get(request.get("approval_event_id", ""), {})
			var approver: Dictionary = person(request.get("approver_id", ""))
			if approver.is_empty() or "ticket.approve" not in approver.allowed_tools or approver.id == requester.id or approver.work_facility_id != "WTP-001" or approver.employer_id != requester.employer_id or approved.get("event_type") != "facility.maintenance_approved" or approved.actor_id != approver.id or approved.payload.get("request_id") != request.id or request.get("due_at") != approved.payload.get("due_at"): return "Invalid maintenance approval evidence."
			var supervisor := false
			for relation: Dictionary in requester.relationships:
				if relation.other_resident_id == approver.id and relation.relation == "reports_to": supervisor = true
			if not supervisor or int(request.due_at) != int(approved.sim_time) + int(config.rules.maintenance_minutes): return "Invalid maintenance supervisor or deadline."
			if request.state == "COMPLETED" and events.get(request.get("completed_event_id", ""), {}).get("event_type") != "facility.maintenance_completed": return "Invalid completed maintenance evidence."
	for item: Variant in state.pending_staff:
		if not item is Dictionary or not state.incidents.has(item.get("incident_id", "")) or not events.has(item.get("source_event_id", "")) or not _integer(item.get("due")) or not item.get("resolved") is bool or not item.get("text") is String: return "Invalid pending facility notification."
		var resident: Dictionary = person(item.get("resident_id", ""))
		if resident.is_empty() or not STAFF_DUTIES.has(resident.id) or resident.work_facility_id not in PROCESS_IDS or "service_events" not in resident.perception_sources: return "Facility notification is outside staff scope."
		var incident: Dictionary = state.incidents[item.incident_id]
		if item.source_event_id not in incident.timeline and item.source_event_id not in incident.evidence_ids or item.text != _staff_text(resident.id, incident.incident_id, item.resolved): return "Facility notification does not match verified incident evidence."
	return ""
