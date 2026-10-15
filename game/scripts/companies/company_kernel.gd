class_name CompanyKernel
extends RefCounted

const Journeys = preload("res://scripts/companies/researcher_travel.gd")
const Seed = preload("res://scripts/data/world_seed.gd")
const CONFIG_PATH := "res://data/company_civilization.json"
const TOOLS := {"support": "customer.support", "inference": "model.request", "research": "research.evaluate", "maintenance": "system.maintain", "meeting": "business.meeting", "message": "internal.message", "deployment": "model.deploy", "investigation": "security.investigate"}
const ACTIVITIES := {"support": "SUPPORTING", "inference": "SERVING_MODEL", "research": "RESEARCHING", "maintenance": "MAINTAINING", "meeting": "MEETING", "message": "COMMUNICATING", "deployment": "DEPLOYING", "investigation": "INVESTIGATING"}
const EVENT_TYPES: Array[String] = ["company.intent_created", "company.policy_allowed", "company.policy_denied", "company.task_assigned", "company.task_started", "company.task_completed", "company.task_blocked", "company.employee_memory_updated", "company.employee_state_changed", "company.conversation_started", "company.conversation_message", "company.conversation_ended", "company.model_assigned", "company.api_transaction", "company.internal_message", "company.meeting_completed", "company.deployment_changed", "company.incident_opened", "company.incident_investigated", "company.incident_resolved", "company.business_status_changed", "travel.departed", "travel.arrived", "travel.researcher_departed", "travel.researcher_arrived"]
var state: Dictionary
var config: Dictionary
var _record: Callable
var journeys := Journeys.new()
var _time := 0

func initialize(world: Dictionary, time: int, recorder: Callable, history: Array = []) -> void:
	config = Seed.read_json(CONFIG_PATH)
	_record = recorder
	_time = time
	if not world.has("company_state"):
		world.company_state = {"companies": {}, "employees": {}, "tasks": {}, "incidents": {}, "conversations": {}, "transactions": [], "communications": [], "sequence": 0, "country_id": "country-coastal", "travel": {}}
		for fixture: Dictionary in config.companies:
			var company := fixture.duplicate(true)
			company.merge({"status": "OPERATING", "security_status": "GREEN", "server_health": "HEALTHY", "deployment_status": "DEPLOYED", "deployment_revision": 1, "last_meeting_day": -1, "metrics": {"support": 0, "inference": 0, "research": 0, "maintenance": 0, "meeting": 0, "message": 0, "deployment": 0, "investigation": 0}})
			world.company_state.companies[company.id] = company
		for fixture: Dictionary in config.employees:
			var person := fixture.duplicate(true)
			person.merge({"state": "WORKING", "memories": [], "task_id": "", "completed_tasks": 0})
			world.company_state.employees[person.id] = person
	state = world.company_state
	journeys.initialize(state, config, history, recorder)
	# JSON files sort object keys. Canonical iteration keeps autonomous work replayable
	# across a disk save/load as well as an in-memory snapshot.
	for category: String in ["companies", "employees", "tasks", "incidents", "conversations"]:
		if not state.get(category) is Dictionary: continue
		var keys: Array = state[category].keys()
		keys.sort()
		var ordered: Dictionary = {}
		for key: String in keys: ordered[key] = state[category][key]
		state[category] = ordered

func entities() -> Array[Dictionary]:
	var result: Array[Dictionary] = []
	for company: Dictionary in state.companies.values():
		result.append(company)
		result.append({"id": company.organization_id, "name": company.name, "sector": "AI model services"})
	result.append_array(state.employees.values())
	result.append_array(config.countries)
	result.append_array(config.cities)
	return result

func _event(kind: String, actor: String, target: String, action: Variant, parents: Array, payload: Dictionary, outcome := "informational") -> Dictionary:
	return _record.call(kind, actor, target, action, parents, payload, outcome)

func _id(prefix: String) -> String:
	state.sequence = int(state.sequence) + 1
	return "%s-%06d" % [prefix, state.sequence]

func _remember(person: Dictionary, source: Dictionary, summary: String) -> void:
	var note := _event("company.employee_memory_updated", person.id, person.company_id, source.source_action_id, [source.event_id], {"summary": summary.left(600), "scope": person.company_id, "source_event_id": source.event_id})
	person.memories.append({"event_id": note.event_id, "source_event_id": source.event_id, "summary": summary.left(600), "at": _time})
	while person.memories.size() > 32: person.memories.pop_front()

func routine(person: Dictionary, time: int) -> String:
	var now := posmod(time, 1440)
	var start := _minute(person.schedule.shift_start)
	var finish := _minute(person.schedule.shift_end)
	var rest := _minute(person.schedule.break)
	if now < start or now >= finish: return "OFF_DUTY"
	if now >= rest and now < rest + 30: return "BREAK"
	return "WORKING"

static func _minute(value: String) -> int:
	var parts := value.split(":")
	return int(parts[0]) * 60 + int(parts[1])

func _profile(id: String) -> Dictionary:
	for profile: Dictionary in config.model_profiles:
		if profile.id == id: return profile
	return {}

func _member(company: String, tool: String) -> Dictionary:
	var preferred: String = {"customer.support": "support", "model.request": "engineer"}.get(tool, "")
	for person: Dictionary in state.employees.values():
		if person.company_id == company and person.job_key == preferred and tool in person.allowed_tools: return person
	for person: Dictionary in state.employees.values():
		if person.company_id == company and tool in person.allowed_tools: return person
	return {}

func _deny(actor: String, company: String, action: String, tool: String, reason: String, parents: Array = []) -> Dictionary:
	_event("company.policy_denied", actor, company, action, parents, {"tool": tool, "reason_code": reason}, "rejected")
	return {"status": "rejected", "reason_code": reason, "reply": "Denied: " + reason.replace("_", " ")}

func _enqueue(company: Dictionary, person: Dictionary, kind: String, action: Variant, parents: Array, text: String = "") -> Dictionary:
	if not TOOLS.has(kind): return {"status": "rejected", "reason_code": "unknown_company_tool"}
	var tool: String = TOOLS[kind]
	if person.is_empty() or person.company_id != company.id or person.security_profile.scope != company.id or tool not in person.allowed_tools:
		return _deny(person.get("id", "human-local"), company.id, str(action), tool, "employee_scope_or_permission_required", parents)
	var required: int = {"model.deploy": 3, "security.investigate": 3, "system.maintain": 2, "research.evaluate": 2}.get(tool, 1)
	if int(person.security_profile.clearance) < required:
		return _deny(person.id, company.id, str(action), tool, "employee_clearance_required", parents)
	if kind == "deployment" and (company.server_health != "HEALTHY" or company.security_status != "GREEN"):
		return _deny(person.id, company.id, str(action), tool, "deployment_requires_healthy_reviewed_system", parents)
	var count := 0
	for task: Dictionary in state.tasks.values():
		if task.company_id == company.id and task.status in ["PENDING", "ACTIVE"]: count += 1
	if count >= 12: return {"status": "rejected", "reason_code": "company_queue_capacity"}
	var memories: Array[String] = []
	if not person.memories.is_empty(): memories.append(person.memories[-1].event_id)
	var intent := _event("company.intent_created", person.id, company.id, action, parents, {"kind": kind, "tool": tool, "model_profile": person.brain_model_id, "planner": "goal_memory_policy", "memory_sources": memories, "reason": person.responsibilities})
	var allowed := _event("company.policy_allowed", person.id, company.id, action, [intent.event_id], {"tool": tool, "scope": company.id}, "accepted")
	var id := _id("JOB")
	var assigned := _event("company.task_assigned", person.id, company.id, action, [allowed.event_id], {"task_id": id, "kind": kind, "employee_id": person.id}, "accepted")
	state.tasks[id] = {"id": id, "company_id": company.id, "employee_id": person.id, "kind": kind, "status": "PENDING", "created_at": _time, "due": 0, "source_event_id": assigned.event_id, "started_event_id": "", "text": text.left(600), "participants": []}
	_remember(person, assigned, "Assigned " + kind + " work for " + company.name + ".")
	_prune_tasks(company.id)
	return {"status": "accepted", "reason_code": "company_tool_authorized", "task_id": id, "reply": "%s assigned to %s. The scoped offline workflow will process it during office hours." % [kind.capitalize(), person.name]}

func _prune_tasks(company_id: String) -> void:
	var ids: Array[String] = []
	for id: String in state.tasks:
		if state.tasks[id].company_id == company_id: ids.append(id)
	var remaining := ids.size()
	for id: String in ids:
		if remaining <= 64: break
		if state.tasks[id].status in ["COMPLETED", "BLOCKED"]:
			state.tasks.erase(id)
			remaining -= 1

func dispatch(action: Dictionary, time: int) -> Dictionary:
	_time = time
	var type: String = action.action_type
	var target: String = action.target_id
	var payload: Dictionary = action.payload
	if type == "travel.depart": return _depart(action)
	if type == "company.talk" or type == "company.end_conversation":
		return _talk(action)
	if type == "company.assign_model":
		var profile_employee: Dictionary = state.employees.get(target, {})
		var profile := _profile(str(payload.get("model_profile_id", "")))
		if profile_employee.is_empty() or profile.is_empty() or payload.get("company_id", "") != profile_employee.company_id:
			return {"status": "rejected", "reason_code": "invalid_model_assignment_scope"}
		profile_employee.brain_model_id = profile.id
		var changed := _event("company.model_assigned", "human-local", profile_employee.id, action.action_id, [], {"model_profile_id": profile.id, "mode": "offline", "company_id": profile_employee.company_id}, "accepted")
		_remember(profile_employee, changed, "My offline model profile is now " + profile.name + ".")
		return {"status": "accepted", "reply": "Employee model profile updated; memory retained.", "reason_code": "model_assignment_updated"}
	var company: Dictionary = state.companies.get(target, {})
	if company.is_empty(): return {"status": "rejected", "reason_code": "company_not_found"}
	if type == "company.incident":
		var incident_count := 0
		for incident: Dictionary in state.incidents.values():
			if incident.company_id == target and incident.status != "RESOLVED": incident_count += 1
		if incident_count >= 4: return {"status": "rejected", "reason_code": "incident_capacity"}
		var id := _id("INC")
		var opened := _event("company.incident_opened", "human-local", target, action.action_id, [], {"incident_id": id, "scenario": "synthetic_service_degradation"}, "accepted")
		state.incidents[id] = {"id": id, "company_id": target, "status": "OPEN", "source_event_id": opened.event_id, "investigation_event_id": ""}
		company.server_health = "NEEDS_MAINTENANCE"
		company.security_status = "AMBER"
		company.status = "DEGRADED"
		return {"status": "accepted", "reason_code": "synthetic_incident_created", "reply": "Synthetic service incident opened. Security and maintenance staff will investigate and repair it."}
	var kind: String = str(payload.get("kind", ""))
	if not TOOLS.has(kind): return {"status": "rejected", "reason_code": "unknown_company_tool"}
	var person: Dictionary = state.employees.get(str(payload.get("employee_id", "")), {}) if payload.has("employee_id") else _member(target, TOOLS[kind])
	if type == "company.assign_task":
		var manager: Dictionary = state.employees.get(str(payload.get("manager_id", "")), {})
		if manager.is_empty() or manager.company_id != target or "task.assign" not in manager.allowed_tools:
			return _deny(manager.get("id", "human-local"), target, action.action_id, "task.assign", "manager_permission_required")
	elif type != "company.request": return {"status": "rejected", "reason_code": "unknown_company_action"}
	if kind == "message":
		var receiver: Dictionary = state.employees.get(str(payload.get("receiver_id", "")), {})
		if receiver.is_empty() or receiver.company_id != target or person.is_empty() or person.company_id != target:
			return _deny(person.get("id", "human-local"), target, action.action_id, "internal.message", "same_company_receiver_required")
		return _enqueue(company, person, kind, action.action_id, [], receiver.id + "|" + str(payload.get("text", "Team service update")))
	return _enqueue(company, person, kind, action.action_id, [], str(payload.get("text", "Synthetic researcher request")))

func _talk(action: Dictionary) -> Dictionary:
	var person: Dictionary = state.employees.get(action.target_id, {})
	if person.is_empty(): return {"status": "rejected", "reason_code": "employee_not_found"}
	if action.action_type == "company.end_conversation":
		if state.conversations.has(person.id):
			_event("company.conversation_ended", "human-local", person.id, action.action_id, [state.conversations[person.id]], {}, "completed")
			state.conversations.erase(person.id)
		return {"status": "accepted", "reason_code": "conversation_closed"}
	var text: String = str(action.payload.get("text", "Hello"))
	if text.is_empty() or text.length() > 600: return {"status": "rejected", "reason_code": "message_length_limit"}
	var root: String = state.conversations.get(person.id, "")
	if root.is_empty():
		root = _event("company.conversation_started", "human-local", person.id, action.action_id, [], {"channel": "face_to_face"}, "accepted").event_id
		state.conversations[person.id] = root
	var previous := ""
	for memory: Dictionary in person.memories:
		if memory.summary.begins_with("Researcher said: "): previous = memory.summary.trim_prefix("Researcher said: ")
	var spoken := _event("company.conversation_message", "human-local", person.id, action.action_id, [root], {"text": text, "model_profile_id": person.brain_model_id, "mode": "offline"}, "accepted")
	_remember(person, spoken, "Researcher said: " + text)
	_set_activity(person, "IN_CONVERSATION", [spoken.event_id])
	var company: Dictionary = state.companies[person.company_id]
	var profile := _profile(person.brain_model_id)
	var reply := "I'm %s, %s at %s. My approach is %s. %s" % [person.name, person.role, company.name, person.personality, person.responsibilities]
	if text.to_lower().contains("remember"):
		reply = "I remember your earlier message: “%s”. My memory belongs to me and stays with my saved identity." % previous if not previous.is_empty() else "This is our first recorded conversation. I will retain this visit in my personal memory."
	elif text.to_lower().contains("security"):
		reply += " Our synthetic security status is " + company.security_status + ". Trust never replaces tool permissions."
	elif text.to_lower().contains("task"):
		reply += " My current task is " + (person.task_id if not person.task_id.is_empty() else "waiting for an assignment") + "."
	reply = {"reflective": "Let us examine this carefully. ", "precise": "Here is the scoped answer. ", "inquisitive": "Let's explore your question. "}.get(profile.tone, "") + reply
	return {"status": "accepted", "reason_code": "offline_employee_conversation", "reply": reply, "conversation_id": root}

func _set_activity(person: Dictionary, activity: String, parents: Array = []) -> void:
	if person.state == activity: return
	var before: String = person.state
	person.state = activity
	_event("company.employee_state_changed", person.id, person.company_id, null, parents, {"from": before, "to": activity})

func step(time: int) -> void:
	_time = time
	if not state.travel.is_empty() and state.travel.status == "IN_TRANSIT" and time >= int(state.travel.arrival_time):
		state.travel.status = "ARRIVED"
		state.country_id = state.travel.destination_country_id
		_event("travel.arrived", "human-local", state.country_id, null, [state.travel.source_event_id], {"trip_id": state.travel.id, "mode": state.travel.mode}, "completed")
	journeys.step(time)
	for company: Dictionary in state.companies.values():
		var office_open := posmod(time, 1440) >= _minute(company.schedule.open) and posmod(time, 1440) < _minute(company.schedule.close)
		var desired := ("OPERATING" if company.security_status == "GREEN" else "DEGRADED") if office_open else "CLOSED"
		if desired != company.status:
			company.status = desired
			_event("company.business_status_changed", company.id, company.id, null, [], {"status": desired})
		if office_open and time % 12 == 4:
			var rotation: Array[String] = ["support", "inference", "research", "maintenance", "message"]
			var kind: String = rotation[floori(float(time) / 12.0) % rotation.size()]
			var person := _member(company.id, TOOLS[kind])
			var text: String = company.id + "-research|Scheduled team update" if kind == "message" else "Scheduled synthetic customer/work request"
			_enqueue(company, person, kind, null, [], text)
		if office_open and time % 12 == 10:
			_enqueue(company, state.employees[company.id + "-reception"], "support", null, [], "Synthetic visitor reception")
		if office_open and time % 30 == 15:
			_enqueue(company, _member(company.id, "security.investigate"), "investigation", null, [], "Routine synthetic access-log review")
		if office_open and posmod(time, 1440) >= _minute(company.schedule.meeting) and int(company.last_meeting_day) != floori(float(time) / 1440.0):
			_enqueue(company, _member(company.id, "business.meeting"), "meeting", null, [])
			company.last_meeting_day = floori(float(time) / 1440.0)
		if office_open and company.security_status != "GREEN":
			for kind: String in ["investigation", "maintenance"]:
				var needed: bool = kind == "maintenance" and company.server_health != "HEALTHY"
				for incident: Dictionary in state.incidents.values():
					if incident.company_id == company.id and incident.status == "OPEN" and kind == "investigation": needed = true
				var pending := false
				for task: Dictionary in state.tasks.values():
					pending = pending or task.company_id == company.id and task.kind == kind and task.status in ["PENDING", "ACTIVE"]
				if needed and not pending: _enqueue(company, _member(company.id, TOOLS[kind]), kind, null, [])
	for task: Dictionary in state.tasks.values().duplicate():
		var person: Dictionary = state.employees[task.employee_id]
		if routine(person, time) != "WORKING" or state.conversations.has(person.id): continue
		if task.status == "PENDING" and person.task_id.is_empty():
			if task.kind == "meeting":
				var participants: Array[String] = []
				var available := true
				for id: String in state.companies[task.company_id].employee_ids:
					if state.employees[id].job_key in ["manager", "research", "engineer"]:
						participants.append(id)
						available = available and state.employees[id].task_id.is_empty() and routine(state.employees[id], time) == "WORKING" and not state.conversations.has(id)
				if not available: continue
				task.participants = participants
			else: task.participants = [person.id]
			task.status = "ACTIVE"
			task.due = time + {"meeting": 24, "deployment": 8, "maintenance": 8, "investigation": 8, "research": 8, "support": 4, "inference": 3, "message": 2}[task.kind]
			var started := _event("company.task_started", person.id, task.company_id, null, [task.source_event_id], {"task_id": task.id, "kind": task.kind}, "accepted")
			task.started_event_id = started.event_id
			for id: String in task.participants:
				state.employees[id].task_id = task.id
				_set_activity(state.employees[id], ACTIVITIES[task.kind], [started.event_id])
			if task.kind == "deployment": state.companies[task.company_id].deployment_status = "STAGING"
		elif task.status == "ACTIVE" and time >= int(task.due):
			_finish(task)
	for person: Dictionary in state.employees.values():
		var activity := routine(person, time)
		if state.conversations.has(person.id): activity = "IN_CONVERSATION"
		elif activity == "WORKING" and not person.task_id.is_empty(): activity = ACTIVITIES[state.tasks[person.task_id].kind]
		_set_activity(person, activity)

func _finish(task: Dictionary) -> void:
	var person: Dictionary = state.employees[task.employee_id]
	var company: Dictionary = state.companies[task.company_id]
	if (task.kind == "deployment" and (company.security_status != "GREEN" or company.server_health != "HEALTHY")) or (task.kind == "inference" and company.server_health != "HEALTHY"):
		task.status = "BLOCKED"
		if task.kind == "deployment": company.deployment_status = "DEPLOYED"
		var blocked := _event("company.task_blocked", person.id, company.id, null, [task.started_event_id], {"task_id": task.id, "reason_code": "deployment_interlock" if task.kind == "deployment" else "service_unavailable"}, "rejected")
		if task.kind == "inference":
			_event("company.api_transaction", person.id, company.id, null, [blocked.event_id], {"transaction_id": _id("API"), "status": "SERVICE_UNAVAILABLE", "endpoint": "synthetic://model/inference"}, "failed")
	else:
		task.status = "COMPLETED"
		company.metrics[task.kind] = int(company.metrics[task.kind]) + 1
		var finished := _event("company.task_completed", person.id, company.id, null, [task.started_event_id], {"task_id": task.id, "kind": task.kind}, "completed")
		company["last_result"] = "%s / %s / %s" % [task.id, person.name, {"support": "Synthetic customer case resolved", "inference": "Synthetic API response completed", "research": "Synthetic evaluation recorded", "maintenance": "Server maintenance completed", "meeting": "Team meeting completed", "message": "Colleague update delivered", "deployment": "Model deployment completed", "investigation": "Security review completed"}[task.kind]]
		match task.kind:
			"inference":
				var transaction := _event("company.api_transaction", person.id, company.id, null, [finished.event_id], {"transaction_id": _id("API"), "company_id": company.id, "model_profile_id": person.brain_model_id, "endpoint": "synthetic://model/inference", "status": "COMPLETED", "input": task.text, "output": "Offline synthetic response: request processed within the employee's scope."}, "completed")
				state.transactions.append(transaction.payload.duplicate(true))
				if state.transactions.size() > 64: state.transactions.pop_front()
			"message":
				var parts: PackedStringArray = task.text.split("|", true, 1)
				var receiver: Dictionary = state.employees.get(parts[0], {})
				if not receiver.is_empty() and receiver.company_id == company.id:
					var sent := _event("company.internal_message", person.id, receiver.id, null, [finished.event_id], {"text": parts[1] if parts.size() > 1 else "Team update", "company_id": company.id}, "completed")
					state.communications.append({"event_id": sent.event_id, "sender_id": person.id, "receiver_id": receiver.id, "text": sent.payload.text})
					if state.communications.size() > 64: state.communications.pop_front()
					_remember(receiver, sent, "Colleague " + person.name + " sent: " + sent.payload.text)
			"meeting": _event("company.meeting_completed", person.id, company.id, null, [finished.event_id], {"participants": task.participants, "agenda": "Service quality, research and maintenance"}, "completed")
			"deployment":
				company.deployment_status = "DEPLOYED"
				company.deployment_revision = int(company.deployment_revision) + 1
				_event("company.deployment_changed", person.id, company.id, null, [finished.event_id], {"status": "DEPLOYED", "revision": company.deployment_revision}, "completed")
			"maintenance": company.server_health = "HEALTHY"
			"investigation":
				for incident: Dictionary in state.incidents.values():
					if incident.company_id == company.id and incident.status == "OPEN":
						var investigated := _event("company.incident_investigated", person.id, company.id, null, [incident.source_event_id, finished.event_id], {"incident_id": incident.id, "finding": "seeded_synthetic_service_fault"}, "completed")
						incident.status = "INVESTIGATED"
						incident.investigation_event_id = investigated.event_id
		for incident: Dictionary in state.incidents.values():
			if incident.company_id == company.id and incident.status == "INVESTIGATED" and company.server_health == "HEALTHY":
				incident.status = "RESOLVED"
				_event("company.incident_resolved", person.id, company.id, null, [incident.investigation_event_id, finished.event_id], {"incident_id": incident.id}, "completed")
		var unresolved := false
		for incident: Dictionary in state.incidents.values(): unresolved = unresolved or incident.company_id == company.id and incident.status != "RESOLVED"
		if not unresolved: company.security_status = "GREEN"
		for id: String in task.participants:
			state.employees[id].completed_tasks = int(state.employees[id].completed_tasks) + 1
			_remember(state.employees[id], finished, "Completed " + task.kind + " workflow " + task.id + ".")
	for id: String in task.participants: state.employees[id].task_id = ""

func country(id: String) -> Dictionary:
	for value: Dictionary in config.countries:
		if value.id == id: return value
	return {}

func _depart(action: Dictionary) -> Dictionary:
	if not Journeys.owner(action.action_id).is_empty(): return journeys.depart(action, _time)
	var destination := country(str(action.payload.get("destination_country_id", "")))
	var mode: String = str(action.payload.get("mode", ""))
	if destination.is_empty() or action.target_id != destination.get("id", "") or mode not in ["ship", "plane", "helicopter"] or destination.id == state.country_id:
		return {"status": "rejected", "reason_code": "invalid_transport_route"}
	if not state.travel.is_empty() and state.travel.status == "IN_TRANSIT": return {"status": "rejected", "reason_code": "already_in_transit"}
	var origin := country(state.country_id)
	var boarding: Array = origin.dock if mode == "ship" else origin.hub
	var position: Variant = action.payload.get("position")
	if not position is Array or position.size() != 3: return {"status": "rejected", "reason_code": "boarding_position_required"}
	for value: Variant in position:
		if not (value is float or value is int) or not is_finite(float(value)): return {"status": "rejected", "reason_code": "invalid_boarding_position"}
	if Vector3(position[0], position[1], position[2]).distance_to(Vector3(boarding[0], boarding[1], boarding[2])) > 8:
		return {"status": "rejected", "reason_code": "walk_to_departure_terminal"}
	var id := _id("TRIP")
	var departed := _event("travel.departed", "human-local", destination.id, action.action_id, [], {"trip_id": id, "mode": mode, "origin_country_id": origin.id, "destination_country_id": destination.id}, "accepted")
	state.travel = {"id": id, "origin_country_id": origin.id, "destination_country_id": destination.id, "mode": mode, "status": "IN_TRANSIT", "departure_time": _time, "arrival_time": _time + {"ship": 36, "plane": 18, "helicopter": 24}[mode], "source_event_id": departed.event_id}
	return {"status": "accepted", "reason_code": "transport_boarded", "reply": "Boarded " + mode + " for " + destination.name + "."}

func validate_structure() -> String:
	if not state is Dictionary or not state.get("companies") is Dictionary or not state.get("employees") is Dictionary: return "Missing company records."
	if state.companies.size() != config.companies.size() or state.employees.size() != config.employees.size(): return "Invalid company roster."
	for key: String in ["tasks", "incidents", "conversations", "travel"]:
		if not state.get(key) is Dictionary: return "Invalid company runtime."
	for fixture: Dictionary in config.companies:
		var company: Variant = state.companies.get(fixture.id)
		if not company is Dictionary or company.get("id") != fixture.id or company.get("organization_id") != fixture.organization_id or not company.get("name") is String: return "Missing or invalid company record."
	for fixture: Dictionary in config.employees:
		var employee: Variant = state.employees.get(fixture.id)
		if not employee is Dictionary or employee.get("id") != fixture.id or not employee.get("name") is String: return "Missing or invalid employee record."
	return ""

func validate_restored(events: Dictionary, time: int, actions: Dictionary = {}) -> String:
	var structure := validate_structure()
	if not structure.is_empty(): return structure
	if not state.get("transactions") is Array or not state.get("communications") is Array or not (state.get("sequence") is int or state.get("sequence") is float): return "Invalid company ledger."
	if state.transactions.size() > 64 or state.communications.size() > 64 or country(str(state.get("country_id", ""))).is_empty(): return "Invalid company/country state."
	for fixture: Dictionary in config.companies:
		var company: Variant = state.companies.get(fixture.id)
		if not company is Dictionary: return "Missing company."
		for key: String in ["id", "organization_id", "country_id", "city_id", "employee_ids"]:
			if company.get(key) != fixture[key]: return "Changed company identity or scope."
		if company.get("security_status", "") not in ["GREEN", "AMBER"] or company.get("server_health", "") not in ["HEALTHY", "NEEDS_MAINTENANCE"] or company.get("status", "") not in ["OPERATING", "CLOSED", "DEGRADED"]: return "Invalid company status."
		if company.get("deployment_status", "") not in ["DEPLOYED", "STAGING"] or not (company.get("deployment_revision") is int or company.get("deployment_revision") is float) or not is_finite(float(company.deployment_revision)) or float(company.deployment_revision) != floorf(float(company.deployment_revision)) or float(company.deployment_revision) < 1: return "Invalid deployment state."
		if not company.get("schedule") is Dictionary or company.schedule != fixture.schedule: return "Invalid operating schedule."
		if not company.get("metrics") is Dictionary: return "Invalid company metrics."
		for kind: String in TOOLS:
			if not (company.metrics.get(kind) is int or company.metrics.get(kind) is float) or float(company.metrics[kind]) < 0 or float(company.metrics[kind]) != floorf(float(company.metrics[kind])): return "Invalid company metric."
	for fixture: Dictionary in config.employees:
		var person: Variant = state.employees.get(fixture.id)
		if not person is Dictionary: return "Missing employee."
		for key: String in ["id", "company_id", "employer_id", "allowed_tools", "security_profile", "relationships", "job_key"]:
			if person.get(key) != fixture[key]: return "Changed employee identity or permissions."
		if person.get("schedule") != fixture.schedule: return "Invalid employee schedule."
		if _profile(str(person.get("brain_model_id", ""))).is_empty() or not person.get("memories") is Array or person.memories.size() > 32: return "Invalid employee model/memory."
		for memory: Variant in person.memories:
			if not memory is Dictionary or not events.has(memory.get("event_id", "")) or not events.has(memory.get("source_event_id", "")): return "Unknown employee memory source."
			var source: Dictionary = events[memory.event_id]
			if source.event_type != "company.employee_memory_updated" or source.actor_id != person.id or source.target_id != person.company_id or source.payload.summary != memory.summary or source.payload.source_event_id != memory.source_event_id: return "Employee memory scope mismatch."
		if not str(person.get("task_id", "")).is_empty() and not state.tasks.has(person.task_id): return "Missing employee task."
	for task: Variant in state.tasks.values():
		if not task is Dictionary or not TOOLS.has(task.get("kind", "")) or not state.companies.has(task.get("company_id", "")) or not state.employees.has(task.get("employee_id", "")): return "Invalid company task."
		var person: Dictionary = state.employees[task.employee_id]
		if person.company_id != task.company_id or TOOLS[task.kind] not in person.allowed_tools: return "Unauthorized saved company task."
		if not events.has(task.get("source_event_id", "")) or events[task.source_event_id].event_type != "company.task_assigned" or events[task.source_event_id].payload.task_id != task.id or events[task.source_event_id].actor_id != task.employee_id: return "Invalid saved assignment source."
		if task.get("status", "") not in ["PENDING", "ACTIVE", "COMPLETED", "BLOCKED"] or not task.get("participants") is Array: return "Invalid saved task status."
		for id: Variant in task.participants:
			if not state.employees.has(id) or state.employees[id].company_id != task.company_id: return "Cross-company meeting participant."
	for id: String in state.conversations:
		if not state.employees.has(id) or not events.has(state.conversations[id]) or events[state.conversations[id]].event_type != "company.conversation_started" or events[state.conversations[id]].target_id != id: return "Invalid employee conversation."
	for incident: Variant in state.incidents.values():
		if not incident is Dictionary or not state.companies.has(incident.get("company_id", "")) or not events.has(incident.get("source_event_id", "")) or events[incident.source_event_id].event_type != "company.incident_opened" or events[incident.source_event_id].target_id != incident.company_id: return "Invalid synthetic incident."
	if not state.travel.is_empty():
		var trip: Dictionary = state.travel
		if country(str(trip.get("origin_country_id", ""))).is_empty() or country(str(trip.get("destination_country_id", ""))).is_empty() or trip.get("mode", "") not in ["ship", "plane", "helicopter"] or trip.get("status", "") not in ["IN_TRANSIT", "ARRIVED"]: return "Invalid saved trip."
		if not events.has(trip.get("source_event_id", "")) or events[trip.source_event_id].event_type != "travel.departed" or events[trip.source_event_id].payload.trip_id != trip.id: return "Missing travel provenance."
		if not (trip.get("departure_time") is int or trip.get("departure_time") is float) or not (trip.get("arrival_time") is int or trip.get("arrival_time") is float) or int(trip.arrival_time) <= int(trip.departure_time) or int(trip.departure_time) > time: return "Invalid travel clock."
	return journeys.validate_restored(events, actions, time)
