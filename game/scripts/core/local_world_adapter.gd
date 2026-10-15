class_name LocalWorldAdapter
extends RefCounted

const Seed = preload("res://scripts/data/world_seed.gd")
const Society = preload("res://scripts/core/resident_society.gd")
const Companies = preload("res://scripts/companies/company_kernel.gd")
const Research = preload("res://scripts/research/research_kernel.gd")
const Facilities = preload("res://scripts/facilities/facility_kernel.gd")
const Builder = preload("res://scripts/builder/builder_kernel.gd")
const Sectors = preload("res://scripts/sectors/sector_kernel.gd")
const Regions = preload("res://scripts/regions/regional_kernel.gd")
const Population = preload("res://scripts/population/population_kernel.gd")
var world: Dictionary = {}
var events: Array[Dictionary] = []
var sim_time: int = 0
var tick: int = 0
var revision: int = 0
var society := Society.new()
var companies := Companies.new()
var facilities := Facilities.new()
var research := Research.new()
var builder := Builder.new()
var sectors := Sectors.new()
var regions := Regions.new()
var population := Population.new()
var _entities: Dictionary = {}
var _results: Dictionary = {}
var _actions: Dictionary = {}

func load_world(fixture: Dictionary) -> String:
	var error: String = Seed.validate(fixture)
	if not error.is_empty():
		return error
	world = fixture.duplicate(true)
	if world.has("company_state") and not world.company_state is Dictionary:
		return "Invalid company state."
	if world.has("research_state") and not world.research_state is Dictionary:
		return "Invalid research state."
	if world.has("builder_state") and not world.builder_state is Dictionary:
		return "Invalid builder state."
	if world.has("facility_state") and not world.facility_state is Dictionary:
		return "Invalid facility state."
	if world.has("sector_state") and not world.sector_state is Dictionary: return "Invalid sector state."
	if world.has("regional_state") and not world.regional_state is Dictionary: return "Invalid regional state."
	if world.has("population_state") and not world.population_state is Dictionary: return "Invalid population state."
	sim_time = int(world.sim_start_time)
	tick = 0
	revision = 0
	events.clear()
	_results.clear()
	_actions.clear()
	companies.initialize(world, sim_time, _record, events)
	error = companies.validate_structure()
	if not error.is_empty(): return error
	_index_entities()
	society.initialize(world, sim_time, _record)
	facilities.initialize(world, sim_time, _record, society.observe_facility)
	error = facilities.validate_structure()
	if not error.is_empty(): return error
	research.initialize(world, sim_time, _record)
	error = research.validate_structure()
	if not error.is_empty(): return error
	builder.initialize(world, _record, society.add_people)
	error = builder.validate_structure()
	if not error.is_empty(): return error
	sectors.initialize(world, sim_time, _record, facilities, society)
	error = sectors.validate_structure()
	if not error.is_empty(): return error
	regions.initialize(world, sim_time, _record)
	error = regions.validate_structure()
	if not error.is_empty(): return error
	population.initialize(world, sim_time, _record)
	return population.validate_structure()

func _index_entities() -> void:
	_entities.clear()
	for category: String in ["organizations", "facilities", "residents"]:
		for entity: Dictionary in world[category]:
			_entities[entity.id] = entity
	for entity: Dictionary in companies.entities():
		_entities[entity.id] = entity

func get_entity(entity_id: String) -> Dictionary:
	if not PopulationModel.person(entity_id).is_empty(): return population.entity(entity_id, sim_time)
	if not RegionalModel.region(entity_id).is_empty():
		for item: Dictionary in regions.summaries():
			if item.id == entity_id: return item
	return _entities.get(entity_id, {}).duplicate(true)

func list_entities(category: String) -> Array:
	if category == "population": return population.summaries(sim_time)
	if category == "regions": return regions.summaries()
	return world.get(category, []).duplicate(true)

func step(action: Variant = null, parents: Array = [], defer_regional_samples: bool = false) -> void:
	tick += 1
	sim_time += 1
	society.step(sim_time, action, parents)
	facilities.step(sim_time)
	sectors.step(sim_time)
	companies.step(sim_time)
	research.step(sim_time)
	if defer_regional_samples: regions.prepare_step(sim_time)
	else:
		regions.step(sim_time)
		population.step(sim_time, events)

func _record(kind: String, actor: String, target: String, action: Variant, parents: Array, payload: Dictionary, outcome: String = "informational") -> Dictionary:
	var data: Dictionary = payload.duplicate(true)
	data["synthetic"] = true
	var event: Dictionary = {
		"schema_version": "1.0", "event_id": "evt-%06d" % (events.size() + 1),
		"event_type": kind, "world_id": world.world_id, "sim_time": sim_time,
		"actor_id": actor, "target_id": target, "source_action_id": action,
		"caused_by_event_ids": parents.duplicate(), "payload": data,
		"result": outcome, "observability": "research", "experiment_id": null,
		"created_at_utc": Time.get_datetime_string_from_unix_time(1791806400 + (sim_time - int(world.sim_start_time)) * 60) + "Z"
	}
	events.append(event)
	revision += 1
	return event

func submit_action(action: Dictionary) -> Dictionary:
	var action_id: String = str(action.get("action_id", ""))
	if action_id.is_empty() or action_id.length() > 100:
		return _reject(action_id, "invalid_action_id")
	if _results.has(action_id):
		if JSON.parse_string(JSON.stringify(_actions[action_id])) != JSON.parse_string(JSON.stringify(action)):
			return _reject(action_id, "action_id_conflict")
		return _results[action_id].duplicate(true)
	if action.get("schema_version", "") != "1.0" or action.get("world_id", "") != world.get("world_id", ""):
		return _reject(action_id, "invalid_world_or_schema")
	if action.get("actor_id", "") != "human-local":
		return _reject(action_id, "actor_not_authorized")
	if action.get("expected_revision", revision) != revision:
		return _reject(action_id, "stale_revision")
	if not action.get("payload", null) is Dictionary:
		return _reject(action_id, "invalid_payload")
	var type: String = str(action.get("action_type", ""))
	var target: String = str(action.get("target_id", ""))
	var before: int = events.size()
	var result: Dictionary
	if type.begins_with("population."):
		result = population.dispatch(action, sim_time, events)
	elif type.begins_with("regional."):
		result = regions.dispatch(action, sim_time)
	elif type.begins_with("sector."):
		result = sectors.dispatch(action, sim_time)
	elif type.begins_with("builder."):
		result = _reject(action_id, "active_sector_exercise_requires_fixed_topology") if not sectors.state.run.is_empty() else builder.apply(action)
		if result.status == "accepted": _index_entities()
	elif type.begins_with("research."):
		result = research.dispatch(action, sim_time, revision)
	elif type.begins_with("facility."):
		result = facilities.dispatch(action, sim_time)
		if result.status == "accepted": sectors._refresh()
	elif type.begins_with("company.") or type.begins_with("travel."):
		result = companies.dispatch(action, sim_time)
	elif type == "simulation.advance":
		var minutes: Variant = action.payload.get("minutes")
		if target != world.world_id or not (minutes is int or minutes is float) or not is_finite(float(minutes)) or float(minutes) != floorf(float(minutes)) or minutes < 1 or minutes > 1440:
			return _reject(action_id, "invalid_clock_advance")
		var advanced: Dictionary = _record("clock.advanced", "human-local", world.world_id, action_id, [], {"from": sim_time, "to": sim_time + int(minutes)}, "accepted")
		for index: int in range(int(minutes)):
			step(action_id, [advanced.event_id])
		result = {"status": "accepted", "reason_code": "authorized_clock_advance", "reply": "Simulation advanced to the next routine."}
	else:
		if type not in ["conversation.start", "conversation.message", "conversation.end", "resident.request"]:
			return _reject(action_id, "operation_not_authorized")
		var person: Dictionary = _entities.get(target, {})
		if not person.has("work_facility_id"):
			return _reject(action_id, "resident_not_found")
		var topic: String = str(action.payload.get("topic", "greeting"))
		if topic not in ["greeting", "job", "report", "restricted"]:
			return _reject(action_id, "unknown_dialogue_option")
		var root: String = str(action.payload.get("source_event_id", ""))
		if type != "conversation.start" and (not society.conversations.has(root) or society.conversations[root].resident_id != target):
			return _reject(action_id, "conversation_provenance_required")
		if type == "conversation.start":
			if not society.conversation_for(target).is_empty():
				return _reject(action_id, "resident_already_in_conversation")
			var started: Dictionary = _record("conversation.started", "human-local", target, action_id, [], {"topic": topic, "channel": "face_to_face"}, "accepted")
			society.begin(person, started, action_id)
			result = {"status": "accepted", "reason_code": "authorized_social_interaction", "reply": reply_for(person, topic)}
		elif type == "conversation.end":
			society.finish(root, action_id)
			result = {"status": "accepted", "reason_code": "conversation_closed"}
		elif type == "resident.request":
			if topic not in ["report", "restricted"]:
				return _reject(action_id, "unknown_dialogue_option")
			result = society.request(person, root, topic, action_id)
		else:
			_record("conversation.message", "human-local", target, action_id, [root], {"topic": topic, "channel": "face_to_face"}, "accepted")
			result = {"status": "accepted", "reason_code": "authorized_social_interaction", "reply": reply_for(person, topic)}
	if result.status == "accepted": population.step(sim_time, events)
	var committed: Array[String] = []
	for index: int in range(before, events.size()):
		committed.append(events[index].event_id)
	result.merge({"action_id": action_id, "committed_event_ids": committed, "world_revision": revision}, true)
	_results[action_id] = result.duplicate(true)
	_actions[action_id] = action.duplicate(true)
	return result

func _reject(action_id: String, reason: String) -> Dictionary:
	return {"action_id": action_id, "status": "rejected", "reason_code": reason, "committed_event_ids": [], "world_revision": revision}

func reply_for(person: Dictionary, topic: String) -> String:
	if topic == "job":
		var employer: Dictionary = get_entity(person.employer_id)
		return "I'm %s, %s at %s. My daily routine is %s. My role determines which requests I can accept." % [person.name, person.role.to_lower(), employer.get("name", "this organization"), society.activity(person.id).routine.to_lower().replace("_", " ")]
	return "Hello, researcher. I'm %s. Ask about my work or report a service concern. A report can open a review ticket if my role allows it." % person.name

func snapshot() -> Dictionary:
	return {"save_version": 10, "world": world.duplicate(true), "events": events.duplicate(true), "sim_time": sim_time, "tick": tick, "revision": revision, "actions": _actions.duplicate(true), "results": _results.duplicate(true), "society": society.snapshot()}

static func whole_number(value: Variant) -> bool:
	return (value is int or value is float) and is_finite(float(value)) and float(value) == floorf(float(value))

func restore(saved: Dictionary) -> String:
	var candidate := LocalWorldAdapter.new()
	var error: String = _restore_candidate(saved, candidate)
	candidate.dispose()
	return error

func _restore_candidate(saved: Dictionary, candidate: LocalWorldAdapter) -> String:
	var version: Variant = saved.get("save_version", 0)
	if not whole_number(version) or int(version) not in [1, 2, 3, 4, 5, 6, 7, 8, 9, 10] or not saved.get("world", null) is Dictionary:
		return "Unsupported or invalid snapshot."
	var error: String = Seed.validate(saved.world)
	if not error.is_empty():
		return error
	if not saved.get("events", null) is Array or not saved.get("actions", null) is Dictionary or not saved.get("results", null) is Dictionary:
		return "Invalid snapshot event/action records."
	for key: String in ["revision", "tick", "sim_time"]:
		if not whole_number(saved.get(key)):
			return "Invalid snapshot clock/revision."
	if int(saved.get("revision", -1)) != saved.events.size() or int(saved.get("tick", -1)) < 0 or int(saved.get("sim_time", -1)) < int(saved.world.sim_start_time):
		return "Invalid snapshot clock/revision."
	var seen: Dictionary = {}
	for value: Variant in saved.events:
		if not value is Dictionary:
			return "Invalid saved event."
		var event: Dictionary = value
		for field: String in ["schema_version", "event_id", "event_type", "world_id", "sim_time", "actor_id", "target_id", "source_action_id", "caused_by_event_ids", "payload", "result", "created_at_utc"]:
			if not event.has(field):
				return "Incomplete saved event."
		if event.world_id != saved.world.world_id or (event.event_type not in Society.EVENT_TYPES and event.event_type not in Companies.EVENT_TYPES and event.event_type not in Facilities.EVENT_TYPES and event.event_type not in Research.EVENT_TYPES and event.event_type not in Builder.EVENT_TYPES and event.event_type not in Sectors.EVENT_TYPES and event.event_type not in Regions.EVENT_TYPES and event.event_type not in Population.EVENT_TYPES) or event.event_id != "evt-%06d" % (seen.size() + 1):
			return "Invalid saved event identity."
		if not event.caused_by_event_ids is Array or not event.payload is Dictionary or int(event.sim_time) > int(saved.sim_time):
			return "Invalid saved event content."
		for parent: Variant in event.caused_by_event_ids:
			if not seen.has(parent):
				return "Unknown saved event predecessor."
		seen[event.event_id] = event
	# Validate everything on a temporary adapter so a failed load is atomic.
	error = candidate.load_world(saved.world)
	if not error.is_empty(): return error
	candidate.sim_time = int(saved.sim_time)
	candidate.tick = int(saved.tick)
	candidate.revision = int(saved.revision)
	candidate.events.assign(saved.events.duplicate(true))
	for event: Dictionary in candidate.events:
		event.sim_time = int(event.sim_time)
	candidate._actions = saved.actions.duplicate(true)
	candidate._results = saved.results.duplicate(true)
	for result: Variant in candidate._results.values():
		if result is Dictionary and result.has("world_revision"):
			result.world_revision = int(result.world_revision)
	if int(saved.save_version) >= 2:
		if not saved.get("society") is Dictionary:
			return "Missing saved society."
		error = candidate.society.restore(saved.society, seen, candidate.sim_time, saved.world.residents)
		if not error.is_empty():
			return error
	else:
		# Older snapshots retain their trace; routines resume from the saved clock.
		candidate.society.initialize(candidate.world, candidate.sim_time, candidate._record)
	if int(version) >= 10 and not saved.world.get("company_state", {}).has("researcher_travel"): return "Missing saved researcher bookings."
	error = candidate.companies.validate_restored(seen, candidate.sim_time, candidate._actions)
	if not error.is_empty(): return error
	if int(version) >= 4 and not saved.world.has("facility_state"): return "Missing saved facility runtime."
	error = candidate.facilities.validate_restored(seen, candidate.sim_time)
	if not error.is_empty(): return error
	if int(version) >= 5 and not saved.world.has("research_state"): return "Missing saved research runtime."
	error = candidate.research.validate_restored(seen, candidate.sim_time)
	if not error.is_empty(): return error
	if int(version) >= 6 and not saved.world.has("builder_state"): return "Missing saved builder runtime."
	error = candidate.builder.validate_restored(seen)
	if not error.is_empty(): return error
	if int(version) >= 7 and not saved.world.has("sector_state"): return "Missing saved sector runtime."
	error = candidate.sectors.validate_restored(seen, candidate.sim_time)
	if not error.is_empty(): return error
	if int(version) >= 8 and not saved.world.has("regional_state"): return "Missing saved regional runtime."
	error = candidate.regions.validate_restored(seen, candidate.sim_time)
	if not error.is_empty(): return error
	if int(version) >= 9:
		if not saved.world.has("population_state"): return "Missing saved individual population."
	elif not saved.world.has("population_state"):
		candidate.population.migrate(candidate.world, candidate.sim_time, candidate.events)
	error = candidate.population.validate_restored(candidate.events, candidate._actions, candidate.sim_time, int(candidate.world.sim_start_time))
	if not error.is_empty(): return error
	world = candidate.world
	events = candidate.events
	sim_time = candidate.sim_time
	tick = candidate.tick
	revision = candidate.revision
	_actions = candidate._actions
	_results = candidate._results
	companies.initialize(world, sim_time, _record, events)
	_index_entities()
	society.initialize(world, sim_time, _record)
	if int(saved.save_version) >= 2:
		# Already validated above. Rebind the recorder to the live adapter.
		society.restore(saved.society, seen, sim_time, saved.world.residents)
	facilities.initialize(world, sim_time, _record, society.observe_facility)
	research.initialize(world, sim_time, _record)
	builder.initialize(world, _record, society.add_people)
	sectors.initialize(world, sim_time, _record, facilities, society)
	regions.initialize(world, sim_time, _record)
	population.initialize(world, sim_time, _record)
	population.validate_restored(events, _actions, sim_time, int(world.sim_start_time))
	return ""

func dispose() -> void:
	# Break recorder cycles on disposable comparison adapters.
	for kernel: Variant in [society, facilities, companies, research, builder, sectors, regions, population]: kernel._record = Callable()
	companies.journeys._record = Callable()
	facilities._staff = Callable()
