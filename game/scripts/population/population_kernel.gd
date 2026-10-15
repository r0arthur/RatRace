class_name PopulationKernel
extends RefCounted

const Model = preload("res://scripts/population/population_model.gd")
const Fixture = preload("res://scripts/builder/builder_fixture.gd")
const EVENT_TYPES: Array[String] = ["population.conversation", "population.break_planned", "population.checkin_planned", "population.checkin_completed", "population.activity_changed"]
var state: Dictionary
var _record: Callable
var _time := 0
var _services: Dictionary = {}
var _cursor := 0

func _baseline_services() -> Dictionary:
	var values: Dictionary = {}
	for person: Dictionary in Model.config().people: values[person.region_id + ":" + person.service] = {"capacity": 100, "event_id": ""}
	return values

func _seed(time: int, revision: int) -> Dictionary:
	var people: Dictionary = {}
	for person: Dictionary in Model.config().people:
		var record: Dictionary = {"mode": "WORKING", "break_at": -1, "break_until": -1, "checkin_at": -1, "peer_due": -1, "peer_event_id": "", "contact_at": time, "rapport": 0, "last_event_id": "", "memories": []}
		record.mode = Model.plan(person, record, time, int(_service(person).capacity)).state
		people[person.id] = record
	return {"started_at": time, "origin_revision": revision, "requests": 0, "people": people}

func initialize(world: Dictionary, time: int, recorder: Callable) -> void:
	_record = recorder
	_time = time
	_cursor = 0
	_services = _baseline_services()
	if not world.has("population_state"): world.population_state = _seed(time, 0)
	state = world.population_state

func migrate(world: Dictionary, time: int, events: Array) -> void:
	_time = time
	_sync(events)
	world.population_state = _seed(time, events.size())
	state = world.population_state

func _service(person: Dictionary) -> Dictionary:
	return _services[person.region_id + ":" + person.service]

func _observe(event: Dictionary) -> void:
	if not event.get("target_id") is String or not event.get("payload") is Dictionary: return
	var after: Variant = event.payload.get("after")
	if event.event_type == "regional.services_changed":
		if not after is Dictionary or not after.get("capacities") is Dictionary: return
		for service: String in ["administration", "business"]:
			if not LocalWorldAdapter.whole_number(after.capacities.get(service)) or int(after.capacities[service]) < 0 or int(after.capacities[service]) > 100: continue
			var key: String = event.target_id + ":" + service
			if _services.has(key): _services[key] = {"capacity": int(event.payload.after.capacities[service]), "event_id": event.event_id}
	elif event.event_type in ["facility.process_changed", "sector.service_changed"] and event.target_id in ["CIV-001", "AIC-001"]:
		if not after is Dictionary or not LocalWorldAdapter.whole_number(after.get("service_capacity_pct")) or int(after.service_capacity_pct) < 0 or int(after.service_capacity_pct) > 100: return
		var service: String = "administration" if event.target_id == "CIV-001" else "business"
		_services["region-district-zero:" + service] = {"capacity": int(event.payload.after.service_capacity_pct), "event_id": event.event_id}

func _sync(events: Array) -> void:
	for index: int in range(_cursor, events.size()): _observe(events[index])
	_cursor = events.size()

func entity(id: String, time: int) -> Dictionary:
	var person: Dictionary = Model.person(id)
	if person.is_empty(): return {}
	var record: Dictionary = state.people[id]
	var result: Dictionary = person.duplicate(true)
	result.merge(Model.plan(person, record, time, int(_service(person).capacity)), true)
	result.merge({"record_kind": "population", "category": person.role, "status": result.state, "memories": record.memories.duplicate(true), "rapport": record.rapport, "peer_due": record.peer_due, "service_event_id": _service(person).event_id, "description": "Named synthetic individual / " + result.goal + ". Personal decisions cannot operate facility equipment."})
	return result

func summaries(time: int, region_id: String = "") -> Array:
	var result: Array = []
	for person: Dictionary in Model.config().people:
		if region_id.is_empty() or person.region_id == region_id: result.append(entity(person.id, time))
	return result

func _parents(id: String, additional: Array = []) -> Array:
	var result: Array = []
	for value: String in [state.people[id].last_event_id] + additional:
		if not value.is_empty() and value not in result: result.append(value)
	return result

func _spec(kind: String, id: String, topic: String = "", autonomous: bool = false) -> Dictionary:
	var person: Dictionary = Model.person(id)
	if person.is_empty(): return {"error": "unknown_population_person"}
	var record: Dictionary = state.people[id]
	var plan: Dictionary = Model.plan(person, record, _time, int(_service(person).capacity))
	var payload: Dictionary = {"region_id": person.region_id}
	var actor := "human-local"
	var parents: Array = _parents(id)
	match kind:
		"population.conversation":
			if topic not in ["greeting", "work"]: return {"error": "unknown_population_topic"}
			payload.merge({"topic": topic, "reply": "%s: I'm a %s %s. My goal is %s. Energy %d/100; colleague rapport %d/5. I remember only scoped synthetic observations." % [person.name, person.personality, person.role.to_lower(), plan.goal.to_lower(), plan.energy, record.rapport]})
		"population.break_planned":
			if plan.state not in ["WORKING", "WAITING_SERVICE"] or int(record.break_at) >= 0 and _time < int(record.break_at) + 30: return {"error": "personal_break_unavailable"}
			if autonomous and (plan.state != "WORKING" or int(plan.energy) > 45): return {"error": "personal_energy_threshold_not_met"}
			if autonomous: actor = id
			payload.merge({"until": _time + 3, "initiative": "personal_need" if autonomous else "researcher_suggestion", "reply": person.name + ": I'll take a three-minute personal break. This does not change local services."})
		"population.checkin_planned":
			if plan.state not in ["WORKING", "WAITING_SERVICE"] or int(record.peer_due) >= 0 or int(record.checkin_at) >= 0 and _time < int(record.checkin_at) + 15: return {"error": "colleague_checkin_unavailable"}
			if autonomous and (int(state.people[person.peer_id].peer_due) >= 0 or plan.state != "WORKING" or int(plan.social_need) < (35 if person.personality == "sociable" else 45)): return {"error": "personal_social_threshold_not_met"}
			if autonomous: actor = id
			payload.merge({"peer_id": person.peer_id, "due": _time + 2, "initiative": "personal_need" if autonomous else "researcher_suggestion", "reply": person.name + ": I'll send my local colleague a check-in in two minutes. No operational tool is involved."})
		"population.checkin_completed":
			if int(record.peer_due) != _time: return {"error": "colleague_checkin_not_due"}
			actor = id
			parents = _parents(id, [record.peer_event_id, state.people[person.peer_id].last_event_id])
			payload.merge({"peer_id": person.peer_id, "request_event_id": record.peer_event_id, "channel": "approved_local_message"})
		"population.activity_changed":
			if plan.state == record.mode: return {"error": "population_activity_unchanged"}
			actor = id
			parents = _parents(id, [_service(person).event_id])
			payload.merge({"from": record.mode, "to": plan.state, "capacity_pct": plan.capacity_pct, "service_event_id": _service(person).event_id})
		_: return {"error": "unknown_population_operation"}
	return {"payload": payload, "actor": actor, "parents": parents}

func _remember(id: String, event: Dictionary, summary: String, verification: String) -> void:
	var record: Dictionary = state.people[id]
	record.last_event_id = event.event_id
	record.memories.append({"event_id": event.event_id, "sim_time": int(event.sim_time), "summary": summary, "verification": verification})
	while record.memories.size() > 8: record.memories.pop_front()

func _apply(event: Dictionary) -> void:
	var id: String = event.target_id
	var record: Dictionary = state.people[id]
	var payload: Dictionary = event.payload
	match event.event_type:
		"population.conversation":
			state.requests = int(state.requests) + 1
			record.contact_at = _time
			_remember(id, event, "Researcher asked about " + payload.topic + ".", "unverified_request")
		"population.break_planned":
			if event.source_action_id != null: state.requests = int(state.requests) + 1
			record.break_at = _time
			record.break_until = int(payload.until)
			_remember(id, event, "Chose a bounded personal break.", "personal_decision")
		"population.checkin_planned":
			if event.source_action_id != null: state.requests = int(state.requests) + 1
			record.checkin_at = _time
			record.peer_due = int(payload.due)
			record.peer_event_id = event.event_id
			_remember(id, event, "Planned a message to " + Model.person(payload.peer_id).name + ".", "personal_decision")
		"population.checkin_completed":
			record.peer_due = -1
			record.peer_event_id = ""
			for receiver: String in [id, payload.peer_id]:
				state.people[receiver].contact_at = _time
				state.people[receiver].rapport = mini(5, int(state.people[receiver].rapport) + 1)
				_remember(receiver, event, "Completed a check-in within the configured colleague pair.", "approved_colleague_message")
		"population.activity_changed":
			record.mode = payload.to
			_remember(id, event, "Goal changed to " + payload.to.to_lower().replace("_", " ") + ".", "measured_service" if payload.to == "WAITING_SERVICE" or payload.from == "WAITING_SERVICE" else "daily_schedule")

func _emit(kind: String, id: String, spec: Dictionary, action: Variant = null) -> Dictionary:
	var event: Dictionary = _record.call(kind, spec.actor, id, action, spec.parents, spec.payload, "completed")
	_apply(event)
	return event

func dispatch(action: Dictionary, time: int, events: Array) -> Dictionary:
	_time = time
	_sync(events)
	if action.action_type != "population.talk" or action.actor_id != "human-local" or not Fixture.closed(action.payload, ["topic"]) or not action.payload.topic is String: return {"status": "rejected", "reason_code": "invalid_population_request"}
	if int(state.requests) >= 128: return {"status": "rejected", "reason_code": "population_request_budget"}
	var kind: String = {"greeting": "population.conversation", "work": "population.conversation", "break": "population.break_planned", "check_in": "population.checkin_planned"}.get(action.payload.topic, "")
	var spec: Dictionary = _spec(kind, action.target_id, action.payload.topic)
	if spec.has("error"): return {"status": "rejected", "reason_code": spec.error}
	_emit(kind, action.target_id, spec, action.action_id)
	return {"status": "accepted", "reason_code": "scoped_personal_decision", "reply": spec.payload.reply}

func step(time: int, events: Array) -> void:
	_time = time
	_sync(events)
	for person: Dictionary in Model.config().people:
		if int(state.people[person.id].peer_due) == time:
			_emit("population.checkin_completed", person.id, _spec("population.checkin_completed", person.id))
		var rest: Dictionary = _spec("population.break_planned", person.id, "", true)
		if not rest.has("error"): _emit("population.break_planned", person.id, rest)
		else:
			var social: Dictionary = _spec("population.checkin_planned", person.id, "", true)
			if not social.has("error"): _emit("population.checkin_planned", person.id, social)
		var spec: Dictionary = _spec("population.activity_changed", person.id)
		if not spec.has("error"): _emit("population.activity_changed", person.id, spec)

func validate_restored(events: Array, actions: Dictionary, time: int, start: int) -> String:
	var structure: String = validate_structure()
	if not structure.is_empty(): return structure
	if not Fixture.closed(state, ["started_at", "origin_revision", "requests", "people"]) or not state.people is Dictionary: return "Invalid population runtime."
	for key: String in ["started_at", "origin_revision", "requests"]:
		if not LocalWorldAdapter.whole_number(state[key]) or int(state[key]) < 0: return "Invalid population origin."
	if int(state.started_at) < start or int(state.started_at) > time or int(state.origin_revision) > events.size() or int(state.requests) > 128: return "Invalid population history boundary."
	var replay := PopulationKernel.new()
	replay._services = replay._baseline_services()
	for index: int in range(int(state.origin_revision)):
		if events[index].event_type.begins_with("population.") or int(events[index].sim_time) > int(state.started_at): return "Population migration hides personal history."
		replay._observe(events[index])
	replay.state = replay._seed(int(state.started_at), int(state.origin_revision))
	var seen_actions: Dictionary = {}
	var error := ""
	for index: int in range(int(state.origin_revision), events.size()):
		var event: Dictionary = events[index]
		replay._observe(event)
		if event.event_type not in EVENT_TYPES: continue
		if not event.target_id is String or Model.person(event.target_id).is_empty() or not LocalWorldAdapter.whole_number(event.sim_time) or int(event.sim_time) < int(state.started_at): return "Population event exceeds configured scope."
		replay._time = int(event.sim_time)
		var topic := ""
		if event.source_action_id != null and not event.source_action_id is String: return "Invalid population input identity."
		var autonomous: bool = event.source_action_id == null and event.event_type in ["population.break_planned", "population.checkin_planned"]
		if event.event_type in ["population.conversation", "population.break_planned", "population.checkin_planned"] and not autonomous:
			var action: Dictionary = actions.get(event.source_action_id, {})
			if action.get("action_type") != "population.talk" or action.get("actor_id") != "human-local" or action.get("target_id") != event.target_id or not Fixture.closed(action.get("payload"), ["topic"]) or not action.payload.topic is String or seen_actions.has(event.source_action_id) or int(replay.state.requests) >= 128: return "Population request lacks scoped input evidence."
			topic = action.payload.topic
			var expected: String = {"greeting": "population.conversation", "work": "population.conversation", "break": "population.break_planned", "check_in": "population.checkin_planned"}.get(topic, "")
			if expected != event.event_type: return "Population decision mismatches its input."
			seen_actions[event.source_action_id] = true
		elif event.source_action_id != null: return "Automatic population event has an input actor."
		var spec: Dictionary = replay._spec(event.event_type, event.target_id, topic, autonomous)
		if spec.has("error"): return "Population decision is not reproducible."
		var expected_payload: Dictionary = spec.payload.duplicate(true)
		expected_payload.synthetic = true
		if event.actor_id != spec.actor or event.caused_by_event_ids != spec.parents or event.result != "completed" or Fixture.signature(event.payload) != Fixture.signature(expected_payload): return "Population event lacks deterministic decision evidence."
		replay._apply(event)
	if Fixture.signature(state) != Fixture.signature(replay.state): error = "Population records or memories lack replay evidence."
	for person: Dictionary in Model.config().people:
		if not error.is_empty(): break
		var record: Dictionary = replay.state.people[person.id]
		if int(record.peer_due) >= 0 and int(record.peer_due) <= time or record.mode != Model.plan(person, record, time, int(replay._service(person).capacity)).state: error = "Population progress mismatches the shared clock."
	if error.is_empty():
		_services = replay._services
		_cursor = events.size()
		_time = time
	return error

func validate_structure() -> String:
	if not Fixture.closed(state, ["started_at", "origin_revision", "requests", "people"]) or not state.people is Dictionary or state.people.size() != 24: return "Invalid population runtime."
	for key: String in ["started_at", "origin_revision", "requests"]:
		if not LocalWorldAdapter.whole_number(state[key]) or int(state[key]) < 0: return "Invalid population history boundary."
	for person: Dictionary in Model.config().people:
		var record: Variant = state.people.get(person.id)
		if not Fixture.closed(record, ["mode", "break_at", "break_until", "checkin_at", "peer_due", "peer_event_id", "contact_at", "rapport", "last_event_id", "memories"]): return "Invalid individual record."
		if record.mode not in ["WORKING", "RESTING", "WAITING_SERVICE", "COMMUTING", "OFF_DUTY"] or not record.peer_event_id is String or not record.last_event_id is String or not record.memories is Array or record.memories.size() > 8: return "Invalid individual memory or intent."
		for key: String in ["break_at", "break_until", "checkin_at", "peer_due", "contact_at", "rapport"]:
			if not LocalWorldAdapter.whole_number(record[key]) or int(record[key]) < -1: return "Invalid individual clock."
		if int(record.rapport) < 0 or int(record.rapport) > 5: return "Invalid colleague relationship."
	return ""
