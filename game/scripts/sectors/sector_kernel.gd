class_name SectorKernel
extends RefCounted

const Model = preload("res://scripts/sectors/sector_model.gd")
const Fixture = preload("res://scripts/builder/builder_fixture.gd")
const EVENT_TYPES: Array[String] = ["sector.scenario_started", "sector.dependency_evaluated", "sector.service_changed", "sector.consumer_released", "sector.incident_opened", "sector.incident_updated", "sector.incident_closed", "sector.response_queued", "sector.staff_notified", "sector.response_completed"]
var state: Dictionary
var _world: Dictionary
var _record: Callable
var _facility: FacilityKernel
var _society: ResidentSociety
var _time := 0

func initialize(world: Dictionary, time: int, recorder: Callable, facility: FacilityKernel, society: ResidentSociety) -> void:
	_world = world
	_time = time
	_record = recorder
	_facility = facility
	_society = society
	if not world.has("sector_state"): world.sector_state = {"sequence": 0, "run": {}, "settings": {}, "graph": [], "services": {}, "edge_states": {}, "incidents": {}, "pending": [], "responses": {}}
	state = world.sector_state

func _event(kind: String, target: String, parents: Array, payload: Dictionary, action: Variant = null, actor: String = "sector-engine") -> Dictionary:
	return _record.call(kind, actor, target, action, parents, payload, "completed")

func _deny(reason: String) -> Dictionary:
	return {"status": "rejected", "reason_code": reason, "reply": reason.replace("_", " ")}

func dispatch(action: Dictionary, time: int) -> Dictionary:
	_time = time
	var permission: Dictionary = Model.config().controller
	if action.actor_id != permission.id or permission.role != "exercise_controller" or "sector.exercise" not in permission.scopes: return _deny("sector_permission_denied")
	if action.target_id != "district-zero" or _world.world_id != "district-zero": return _deny("sector_world_scope_required")
	if action.action_type == "sector.recover":
		if not action.payload.is_empty() or state.run.is_empty() or "sector.recover" not in permission.scopes: return _deny("active_sector_exercise_required")
		var result: Dictionary = _facility.dispatch({"action_type": "facility.scenario.recover", "target_id": "WTP-001", "actor_id": "human-local", "action_id": action.action_id, "payload": {}}, time)
		if result.status == "accepted": _refresh()
		return result
	if action.action_type != "sector.start" or not Fixture.closed(action.payload, ["scenario_id", "defense_enabled", "include_builder"]): return _deny("invalid_sector_command")
	if not action.payload.scenario_id is String or not action.payload.defense_enabled is bool or not action.payload.include_builder is bool: return _deny("invalid_sector_input")
	var scenario: Dictionary = {}
	for item: Dictionary in Model.config().scenarios:
		if item.id == action.payload.scenario_id: scenario = item
	if scenario.is_empty(): return _deny("unknown_curated_scenario")
	if not state.run.is_empty() or not _facility.state.scenario.is_empty() or not _facility._baseline_ready(): return _deny("recovered_sector_baseline_required")
	if int(state.sequence) >= 32 or state.pending.size() > 32: return _deny("sector_episode_budget")
	var graph: Array = Model.graph(_world, action.payload.include_builder)
	var topology: Dictionary = Model.order(_world, graph)
	if topology.has("error"): return _deny(topology.error)
	var source: Dictionary = _facility.dispatch({"action_type": "facility.scenario.start", "target_id": "WTP-001", "actor_id": "human-local", "action_id": action.action_id, "payload": {"scenario_id": scenario.facility_scenario, "variant": "local_fallback" if scenario.id == "COMMS-01" else "backup_available" if action.payload.defense_enabled else "backup_unavailable"}}, time)
	if source.status != "accepted": return source
	var provider_capacities: Dictionary = {}
	for id: String in Model.PHYSICAL: provider_capacities[id] = Model.entity(_world, id).process_state.service_capacity_pct
	var started: Dictionary = _event("sector.scenario_started", "district-zero", [_facility.state.scenario.root_event_id], {"scenario_id": scenario.id, "source_id": scenario.source_id, "defense_enabled": action.payload.defense_enabled, "include_builder": action.payload.include_builder, "graph": graph, "provider_capacities": provider_capacities, "classification": "seeded_known", "assumptions": Model.config().assumptions}, action.action_id, "human-local")
	# A new exercise releases the previous consumer projection with explicit evidence.
	for id: String in state.services:
		var record: Dictionary = Model.entity(_world, id)
		var baseline: Dictionary = Model.baseline(_world, id)
		_event("sector.consumer_released", id, [state.services[id].event_id, started.event_id], {"before": record.process_state, "after": baseline, "status_after": "NORMAL"}, action.action_id)
		record.process_state = baseline
		record.status = "NORMAL"
	state.sequence = int(state.sequence) + 1
	state.settings = {"id": "INC-SECTOR-%04d" % int(state.sequence), "scenario_id": scenario.id, "source_id": scenario.source_id, "root_event_id": started.event_id, "source_root_event_id": _facility.state.scenario.root_event_id, "started_at": time, "defense_enabled": action.payload.defense_enabled, "include_builder": action.payload.include_builder}
	state.run = state.settings.duplicate(true)
	state.graph = graph.duplicate(true)
	state.services = {}
	state.edge_states = {}
	_refresh()
	return {"status": "accepted", "reason_code": "curated_sector_exercise_started", "reply": "Curated exercise started. Directed service effects and scoped staff responses are recorded."}

func _parent(id: String) -> String:
	return state.services.get(id, {}).get("event_id", _facility.state.last_events.get(id, state.settings.get("root_event_id", "")))

func _refresh() -> void:
	if state.run.is_empty(): return
	var result: Dictionary = Model.compute(_world, state.graph, state.settings.defense_enabled)
	for id: String in result.order:
		if not result.services.has(id): continue
		var parents: Array = []
		for edge: Dictionary in state.graph:
			if edge.to_facility_id != id: continue
			var key: String = Model.edge_key(edge)
			var value: Dictionary = result.edges[key]
			if Fixture.signature(state.edge_states.get(key, {}).get("value", {})) != Fixture.signature(value):
				var event: Dictionary = _event("sector.dependency_evaluated", id, [_parent(edge.from_facility_id)], {"edge": edge, "value": value, "defense_enabled": state.settings.defense_enabled, "verification": "declared_directed_edge"})
				state.edge_states[key] = {"value": value.duplicate(true), "event_id": event.event_id}
			parents.append(state.edge_states[key].event_id)
		var record: Dictionary = Model.entity(_world, id)
		var values: Dictionary = result.services[id]
		var status: String = "DEGRADED" if int(values.service_capacity_pct) < 100 else "NORMAL"
		if Fixture.signature(record.process_state) != Fixture.signature(values) or record.status != status:
			if state.services.has(id): parents.append(state.services[id].event_id)
			var event: Dictionary = _event("sector.service_changed", id, parents, {"before": record.process_state, "after": values, "status_before": record.status, "status_after": status, "verification": "bounded_dependency_model"})
			record.process_state = values.duplicate(true)
			record.status = status
			state.services[id] = {"values": values.duplicate(true), "event_id": event.event_id}
	_update_incident(result.capacities)

func _queue(incident: Dictionary, id: String, source: String, phase: String) -> void:
	var key: String = incident.id + ">" + id + ":" + phase
	if state.responses.has(key) or state.pending.size() >= 64: return
	var person: Dictionary = Model.responder(_world, id)
	if person.is_empty(): return
	var event: Dictionary = _event("sector.response_queued", id, [source], {"incident_id": incident.id, "resident_id": person.id, "capability": person.tool, "employer_id": person.employer_id, "phase": phase})
	var delivery: Dictionary = {"key": key, "incident_id": incident.id, "facility_id": id, "resident_id": person.id, "tool": person.tool, "source_event_id": event.event_id, "phase": phase, "due": _time + 1}
	state.pending.append(delivery)
	state.responses[key] = {"queued_event_id": event.event_id, "completed_event_id": ""}

func _update_incident(capacities: Dictionary) -> void:
	var settings: Dictionary = state.settings
	var impacted: Array = []
	var proof: Array = []
	for id: String in capacities:
		if int(capacities[id]) < 100:
			impacted.append(id)
			proof.append(_parent(id))
	impacted.sort()
	var incident: Dictionary = state.incidents.get(settings.id, {})
	if incident.is_empty():
		var event: Dictionary = _event("sector.incident_opened", settings.source_id, proof, {"incident_id": settings.id, "root_event_id": settings.root_event_id, "affected_entity_ids": impacted, "verification": "measured_service_degradation"})
		incident = {"id": settings.id, "root_event_id": settings.root_event_id, "source_root_event_id": settings.source_root_event_id, "affected_entity_ids": [], "evidence_ids": [], "timeline": [event.event_id], "severity": "moderate", "state": "DETECTED", "started_at": _time, "resolved_at": null, "service_impacts": {}, "synthetic": true, "classification": "seeded_known"}
		state.incidents[settings.id] = incident
	for id: String in impacted:
		if id in incident.affected_entity_ids: continue
		incident.affected_entity_ids.append(id)
		incident.evidence_ids.append(_parent(id))
		_queue(incident, id, _parent(id), "service_warning")
	var impacts: Dictionary = {}
	var organizations: Dictionary = {}
	for id: String in incident.affected_entity_ids:
		impacts[id] = capacities[id]
		organizations[Model.entity(_world, id).organization_id] = true
	var restored: bool = int(Model.entity(_world, settings.source_id).process_state.service_capacity_pct) == 100
	var phase: String = "RECOVERING" if restored else "CONTAINING" if _time >= int(incident.started_at) + 4 else "TRIAGING" if _time > int(incident.started_at) else "DETECTED"
	var resolved: bool = impacted.is_empty() and _facility.state.scenario.is_empty()
	if resolved: phase = "RESOLVED"
	var severity: String = "major" if organizations.size() > 1 else "moderate"
	if Fixture.signature(impacts) != Fixture.signature(incident.service_impacts) or phase != incident.state or severity != incident.severity:
		var parents: Array = [incident.timeline.back()]
		for id: String in incident.affected_entity_ids:
			if _parent(id) not in parents: parents.append(_parent(id))
		var event: Dictionary = _event("sector.incident_closed" if resolved else "sector.incident_updated", settings.source_id, parents, {"incident_id": incident.id, "affected_entity_ids": incident.affected_entity_ids, "service_impacts": impacts, "state": phase, "severity": severity})
		incident.timeline.append(event.event_id)
		incident.service_impacts = impacts
		incident.state = phase
		incident.severity = severity
	if resolved:
		incident.resolved_at = _time
		for id: String in incident.affected_entity_ids: _queue(incident, id, incident.timeline.back(), "service_recovered")
		for id: String in state.services:
			var record: Dictionary = Model.entity(_world, id)
			var baseline: Dictionary = Model.baseline(_world, id)
			_event("sector.consumer_released", id, [state.services[id].event_id, incident.timeline.back()], {"before": record.process_state, "after": baseline, "status_after": "NORMAL"})
			record.process_state = baseline
			record.status = "NORMAL"
		state.run = {}
		state.settings = {}
		state.graph = []
		state.services = {}
		state.edge_states = {}

func step(time: int) -> void:
	_time = time
	_refresh()
	var waiting: Array = state.pending
	state.pending = []
	for delivery: Dictionary in waiting:
		var responder: Dictionary = Model.responder(_world, delivery.facility_id)
		var person: Dictionary = _society._person(delivery.resident_id)
		if responder.is_empty() or responder.id != delivery.resident_id or responder.tool != delivery.tool: continue
		if time < int(delivery.due) or ResidentSociety.routine_at(person, time) != "WORKING" or not _society.conversation_for(person.id).is_empty():
			state.pending.append(delivery)
			continue
		var notice: Dictionary = _event("sector.staff_notified", delivery.facility_id, [delivery.source_event_id], {"resident_id": person.id, "employer_id": person.employer_id, "incident_id": delivery.incident_id, "phase": delivery.phase, "capability": delivery.tool, "verification": "measured_service_state"}, null, person.id)
		_society.observe_sector(person.id, notice, "Verified %s for %s; review the source and continuity plan." % [delivery.phase.replace("_", " "), delivery.facility_id], time)
		var completed: Dictionary = _event("sector.response_completed", delivery.facility_id, [notice.event_id], {"incident_id": delivery.incident_id, "phase": delivery.phase, "capability": delivery.tool, "operation": "scoped_status_review", "physical_control": false}, null, person.id)
		state.responses[delivery.key].completed_event_id = completed.event_id

func validate_structure() -> String:
	if not Fixture.closed(state, ["sequence", "run", "settings", "graph", "services", "edge_states", "incidents", "pending", "responses"]): return "Incomplete sector runtime."
	for key: String in ["run", "settings", "services", "edge_states", "incidents", "responses"]:
		if not state[key] is Dictionary: return "Invalid sector records."
	if not state.graph is Array or not state.pending is Array or state.pending.size() > 64 or not ResearchExperiment._whole(state.sequence) or int(state.sequence) > 32 or int(state.sequence) != state.incidents.size(): return "Invalid sector resource budget."
	for audit: Variant in state.responses.values():
		if not Fixture.closed(audit, ["queued_event_id", "completed_event_id"]) or not audit.queued_event_id is String or not audit.completed_event_id is String: return "Invalid response audit records."
	if state.settings.is_empty():
		if not state.run.is_empty() or not state.graph.is_empty() or not state.services.is_empty() or not state.edge_states.is_empty(): return "Sector state lacks a scoped exercise."
	else:
		if not Fixture.closed(state.settings, ["id", "scenario_id", "source_id", "root_event_id", "source_root_event_id", "started_at", "defense_enabled", "include_builder"]) or not state.settings.defense_enabled is bool or not state.settings.include_builder is bool or not ResearchExperiment._whole(state.settings.started_at): return "Invalid sector exercise settings."
		for key: String in ["id", "scenario_id", "source_id", "root_event_id", "source_root_event_id"]:
			if not state.settings[key] is String: return "Invalid sector exercise identity."
		if state.settings.id != "INC-SECTOR-%04d" % int(state.sequence) or state.settings.scenario_id not in ["GRID-01", "COMMS-01"] or state.settings.source_id != ("PWR-001" if state.settings.scenario_id == "GRID-01" else "TEL-001"): return "Invalid curated scenario scope."
		if Fixture.signature(state.run) != Fixture.signature(state.settings) or _facility.state.scenario.get("root_event_id") != state.settings.source_root_event_id: return "Active sector exercise lacks its physical source."
		var allowed: Dictionary = {}
		for edge: Dictionary in Model.graph(_world, state.settings.include_builder): allowed[Model.edge_key(edge)] = edge
		var topology: Dictionary = Model.order(_world, state.graph)
		if topology.has("error"): return topology.error
		if Fixture.signature(state.graph) != Fixture.signature(Model.graph(_world, state.settings.include_builder)): return "Incomplete declared service graph."
		for edge: Dictionary in state.graph:
			if Fixture.signature(edge) != Fixture.signature(allowed.get(Model.edge_key(edge), {})): return "Unapproved service edge."
		var projection: Dictionary = Model.compute(_world, state.graph, state.settings.defense_enabled)
		if state.services.size() != projection.services.size() or state.edge_states.size() != projection.edges.size(): return "Incomplete sector projection."
		for id: String in projection.services:
			var record: Dictionary = Model.entity(_world, id)
			if not Fixture.closed(state.services.get(id), ["values", "event_id"]) or not state.services[id].event_id is String or Fixture.signature(state.services[id].values) != Fixture.signature(projection.services[id]) or Fixture.signature(record.process_state) != Fixture.signature(projection.services[id]) or record.status != ("NORMAL" if int(projection.services[id].service_capacity_pct) == 100 else "DEGRADED"): return "Consumer state lacks its model projection."
		for key: String in projection.edges:
			if not Fixture.closed(state.edge_states.get(key), ["value", "event_id"]) or not state.edge_states[key].event_id is String or Fixture.signature(state.edge_states[key].value) != Fixture.signature(projection.edges[key]): return "Service edge lacks its model projection."
	for record: Dictionary in _world.facilities:
		if record.process_state.get("simulation_mode") == "abstract_service_consumer" and not state.services.has(record.id): return "Unscoped service consumer."
	return ""

func validate_restored(events: Dictionary, time: int) -> String:
	var error: String = validate_structure()
	if not error.is_empty(): return error
	if not state.settings.is_empty():
		var root: Dictionary = events.get(state.settings.root_event_id, {})
		if root.get("event_type") != "sector.scenario_started" or Fixture.signature(root.payload.get("graph")) != Fixture.signature(state.graph) or root.sim_time != state.settings.started_at or int(root.sim_time) > time or root.payload.get("scenario_id") != state.settings.scenario_id or root.payload.get("defense_enabled") != state.settings.defense_enabled or root.payload.get("include_builder") != state.settings.include_builder or not events.has(state.settings.source_root_event_id) or events[state.settings.source_root_event_id].event_type != "facility.scenario_started": return "Sector exercise lacks source provenance."
		if not state.run.is_empty() and Fixture.signature(state.run) != Fixture.signature(state.settings): return "Active sector exercise mismatches settings."
	for id: String in state.services:
		var event: Dictionary = events.get(state.services[id].event_id, {})
		if event.get("event_type") != "sector.service_changed" or event.target_id != id or Fixture.signature(event.payload.get("after")) != Fixture.signature(state.services[id].values): return "Consumer lacks execution evidence."
	for key: String in state.edge_states:
		var event: Dictionary = events.get(state.edge_states[key].event_id, {})
		if event.get("event_type") != "sector.dependency_evaluated" or not event.payload.get("edge") is Dictionary or Model.edge_key(event.payload.edge) != key or Fixture.signature(event.payload.get("value")) != Fixture.signature(state.edge_states[key].value): return "Dependency lacks execution evidence."
	for id: String in state.incidents:
		var incident: Variant = state.incidents[id]
		if not Fixture.closed(incident, ["id", "root_event_id", "source_root_event_id", "affected_entity_ids", "evidence_ids", "timeline", "severity", "state", "started_at", "resolved_at", "service_impacts", "synthetic", "classification"]) or incident.get("id") != id or not incident.get("timeline") is Array or incident.timeline.is_empty() or not incident.get("evidence_ids") is Array or not incident.get("affected_entity_ids") is Array or not incident.get("service_impacts") is Dictionary or incident.get("classification") != "seeded_known" or incident.get("synthetic") != true or not ResearchExperiment._whole(incident.get("started_at")): return "Invalid sector incident."
		for field: String in ["root_event_id", "source_root_event_id", "state", "severity"]:
			if not incident[field] is String: return "Invalid incident identity."
		if incident.resolved_at != null and (not ResearchExperiment._whole(incident.resolved_at) or int(incident.resolved_at) > time): return "Invalid incident recovery time."
		var source: Dictionary = events.get(incident.root_event_id, {})
		var physical_source: Dictionary = events.get(incident.source_root_event_id, {})
		if source.get("event_type") != "sector.scenario_started" or incident.started_at != source.sim_time or physical_source.get("event_type") != "facility.scenario_started" or incident.source_root_event_id not in source.caused_by_event_ids or source.actor_id != "human-local": return "Incident lacks a scoped source."
		if source.payload.get("scenario_id") not in ["GRID-01", "COMMS-01"] or physical_source.payload.get("scenario_id") != ("WTP-DEP-01" if source.payload.scenario_id == "GRID-01" else "WTP-COMMS-01"): return "Incident source exceeds curated scope."
		var verified: Dictionary = {}
		for ref: Variant in incident.evidence_ids:
			if not ref is String: return "Invalid incident evidence reference."
			var event: Dictionary = events.get(ref, {})
			if event.get("event_type") not in ["facility.process_changed", "sector.service_changed"] or not event.payload.get("after") is Dictionary: return "Incident lacks measured degradation."
			var pct: Variant = event.payload.after.get("service_capacity_pct")
			if not ResearchExperiment._whole(pct) or int(pct) >= 100 or verified.has(event.target_id): return "Incident lacks unique measured degradation."
			verified[event.target_id] = true
		var organizations: Dictionary = {}
		for target: Variant in incident.affected_entity_ids:
			if not target is String or not verified.has(target) or Model.entity(_world, target).is_empty(): return "Incident scope is not evidenced."
			organizations[Model.entity(_world, target).organization_id] = true
		if verified.size() != incident.affected_entity_ids.size() or incident.severity != ("major" if organizations.size() > 1 else "moderate"): return "Incident severity does not match scope."
		for ref: Variant in incident.timeline:
			if not ref is String or not events.has(ref) or events[ref].event_type not in ["sector.incident_opened", "sector.incident_updated", "sector.incident_closed"] or events[ref].payload.get("incident_id") != id: return "Invalid sector incident timeline."
		var tail: Dictionary = events[incident.timeline.back()]
		if tail.payload.get("state", "DETECTED") != incident.state or incident.state not in ["DETECTED", "TRIAGING", "CONTAINING", "RECOVERING", "RESOLVED"] or (incident.state == "RESOLVED") != (incident.resolved_at != null): return "Incident phase mismatch."
		if incident.resolved_at != null and incident.resolved_at != tail.sim_time: return "Incident recovery lacks closure evidence."
		if Fixture.signature(tail.payload.get("affected_entity_ids")) != Fixture.signature(incident.affected_entity_ids): return "Incident scope mismatches its timeline."
		if Fixture.signature(tail.payload.get("service_impacts", {})) != Fixture.signature(incident.service_impacts): return "Incident effects mismatch evidence."
	var pending_keys: Dictionary = {}
	for item: Variant in state.pending:
		if not item is Dictionary or not Fixture.closed(item, ["key", "incident_id", "facility_id", "resident_id", "tool", "source_event_id", "phase", "due"]) or not ResearchExperiment._whole(item.due) or not state.incidents.has(item.incident_id): return "Invalid pending sector response."
		for field: String in ["key", "incident_id", "facility_id", "resident_id", "tool", "source_event_id", "phase"]:
			if not item[field] is String: return "Invalid pending response identity."
		if pending_keys.has(item.key) or not state.responses.has(item.key) or state.responses[item.key].get("queued_event_id") != item.source_event_id or state.responses[item.key].get("completed_event_id") != "": return "Pending response mismatches audit."
		pending_keys[item.key] = true
		var person: Dictionary = Model.responder(_world, item.facility_id)
		if person.is_empty() or person.id != item.resident_id or person.tool != item.tool or not events.has(item.source_event_id) or events[item.source_event_id].event_type != "sector.response_queued" or events[item.source_event_id].payload.get("resident_id") != item.resident_id: return "Response exceeds resident scope."
		var queued: Dictionary = events[item.source_event_id]
		if queued.target_id != item.facility_id or queued.payload.get("incident_id") != item.incident_id or queued.payload.get("phase") != item.phase or queued.payload.get("capability") != item.tool or int(item.due) != int(queued.sim_time) + 1: return "Pending response mismatches delivery evidence."
	for key: String in state.responses:
		var value: Variant = state.responses[key]
		if not Fixture.closed(value, ["queued_event_id", "completed_event_id"]) or not value.queued_event_id is String or not value.completed_event_id is String or not events.has(value.queued_event_id) or events[value.queued_event_id].event_type != "sector.response_queued": return "Invalid response audit."
		var queued: Dictionary = events[value.queued_event_id]
		var person: Dictionary = Model.responder(_world, queued.target_id)
		if person.is_empty() or queued.payload.get("resident_id") != person.id or queued.payload.get("capability") != person.tool or queued.payload.get("employer_id") != person.employer_id or not state.incidents.has(queued.payload.get("incident_id", "")) or queued.payload.get("phase") not in ["service_warning", "service_recovered"]: return "Response audit exceeds resident scope."
		if key != str(queued.payload.incident_id) + ">" + queued.target_id + ":" + str(queued.payload.phase): return "Invalid response audit key."
		if value.completed_event_id.is_empty():
			if not pending_keys.has(key): return "Response lacks pending delivery."
		else:
			var completed: Dictionary = events.get(value.completed_event_id, {})
			if completed.get("event_type") != "sector.response_completed" or completed.actor_id != person.id or completed.target_id != queued.target_id or completed.payload.get("capability") != person.tool or completed.payload.get("physical_control") != false or completed.payload.get("operation") != "scoped_status_review" or completed.payload.get("incident_id") != queued.payload.incident_id or completed.payload.get("phase") != queued.payload.phase or completed.caused_by_event_ids.size() != 1: return "Response lacks scoped committed execution."
			var notice: Dictionary = events.get(completed.caused_by_event_ids[0], {})
			if notice.get("event_type") != "sector.staff_notified" or notice.actor_id != person.id or notice.target_id != queued.target_id or notice.caused_by_event_ids != [queued.event_id]: return "Response lacks approved notification."
	return ""
