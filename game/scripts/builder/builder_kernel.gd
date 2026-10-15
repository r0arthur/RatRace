class_name BuilderKernel
extends RefCounted

const Fixture = preload("res://scripts/builder/builder_fixture.gd")
const Seed = preload("res://scripts/data/world_seed.gd")
const EVENT_TYPES: Array[String] = ["builder.facility_created"]
var state: Dictionary
var _world: Dictionary
var _record: Callable
var _add_people: Callable

func initialize(world: Dictionary, recorder: Callable, add_people: Callable) -> void:
	_world = world
	_record = recorder
	_add_people = add_people
	if not world.has("builder_state"): world.builder_state = {"entries": {}, "created_event_ids": {}}
	state = world.builder_state

func export_fixture() -> Dictionary:
	var entries: Array = []
	var keys: Array = state.entries.keys()
	keys.sort()
	for key: String in keys: entries.append(state.entries[key].duplicate(true))
	return Fixture.envelope(entries)

func _deny(reason: String) -> Dictionary:
	return {"status": "rejected", "reason_code": reason, "reply": reason.replace("_", " ")}

func apply(action: Dictionary) -> Dictionary:
	var author: Dictionary = Fixture.catalog().author
	if author.role != "world_builder" or action.actor_id != author.id or "scenario.author" not in author.scopes or "builder.apply" not in author.scopes: return _deny("builder_permission_denied")
	if action.action_type != "builder.apply" or action.target_id != _world.world_id or not Fixture.closed(action.payload, ["fixture"]) or not action.payload.fixture is Dictionary: return _deny("invalid_builder_action")
	var incoming: Dictionary = action.payload.fixture
	var error: String = Fixture.validate(incoming)
	if not error.is_empty(): return {"status": "rejected", "reason_code": "invalid_builder_fixture", "reply": error}
	if incoming.world_id != _world.world_id: return _deny("builder_world_scope_mismatch")
	var new_entries: Array[Dictionary] = []
	var candidate: Dictionary = _world.duplicate(true)
	var occupied: Dictionary = {}
	for entry: Dictionary in state.entries.values(): occupied[entry.plot_id] = true
	for entry: Dictionary in incoming.entries:
		if state.entries.has(entry.key):
			if Fixture.signature(entry) != Fixture.signature(state.entries[entry.key]): return _deny("builder_key_conflicts_with_existing_configuration")
			continue
		if occupied.has(entry.plot_id): return _deny("builder_plot_occupied")
		occupied[entry.plot_id] = true
		new_entries.append(entry.duplicate(true))
		var records: Dictionary = Fixture.materialize(entry)
		candidate.organizations.append(records.organization)
		candidate.facilities.append(records.facility)
		candidate.residents.append_array(records.residents)
		candidate.dependencies.append_array(records.dependencies)
	if state.entries.size() + new_entries.size() > 4: return _deny("builder_facility_budget_exhausted")
	error = Seed.validate(candidate)
	if not error.is_empty(): return {"status": "rejected", "reason_code": "builder_reference_conflict", "reply": error}
	# Everything is validated before the first mutation; built-in state is retained.
	var created: Array = []
	for entry: Dictionary in new_entries:
		var records: Dictionary = Fixture.materialize(entry)
		_world.organizations.append(records.organization)
		_world.facilities.append(records.facility)
		_world.residents.append_array(records.residents)
		_world.dependencies.append_array(records.dependencies)
		_add_people.call(records.residents)
		state.entries[entry.key] = entry.duplicate(true)
		var event: Dictionary = _record.call("builder.facility_created", "human-local", records.facility.id, action.action_id, [], {"entry": entry, "configuration_digest": Fixture.signature(entry), "resident_ids": records.facility.resident_ids, "scope": "reserved_district_plot", "operational_model": "configuration_only"}, "accepted")
		state.created_event_ids[entry.key] = event.event_id
		created.append(records.facility.id)
	return {"status": "accepted", "reason_code": "builder_configuration_added" if not created.is_empty() else "builder_configuration_already_present", "created_facility_ids": created, "reply": "%d facilities placed. Their staff use the existing scoped conversation workflow." % created.size()}

func validate_structure() -> String:
	if not Fixture.closed(state, ["entries", "created_event_ids"]) or not state.entries is Dictionary or not state.created_event_ids is Dictionary or state.entries.size() != state.created_event_ids.size(): return "Invalid builder runtime."
	if not state.entries.is_empty() and _world.world_id != "district-zero": return "Saved builder content belongs to RatRace."
	for value: Variant in state.entries.values():
		if not value is Dictionary: return "Invalid builder entry record."
	var error: String = Fixture.validate(export_fixture())
	if not error.is_empty(): return error
	var expected: Dictionary = {}
	var links: Dictionary = {}
	for key: String in state.entries:
		var entry: Variant = state.entries[key]
		if not entry is Dictionary or entry.key != key or not state.created_event_ids.get(key) is String: return "Invalid builder identity or provenance pointer."
		var records: Dictionary = Fixture.materialize(entry)
		expected[records.organization.id] = records.organization
		expected[records.facility.id] = records.facility
		for person: Dictionary in records.residents: expected[person.id] = person
		for link: Dictionary in records.dependencies: links[link.from_facility_id + ">" + link.to_facility_id + ":" + link.service] = link
	var found: Dictionary = {}
	for category: String in ["organizations", "facilities", "residents"]:
		for record: Dictionary in _world[category]:
			var owned: bool = record.id.begins_with("builder-") or record.id.begins_with("org-builder-") or record.id.begins_with("resident-builder-")
			if not owned: continue
			if not expected.has(record.id): return "Builder entity lacks its configuration."
			var actual: Dictionary = record.duplicate(true)
			var template: Dictionary = expected[record.id].duplicate(true)
			var sector_services: Variant = _world.get("sector_state", {}).get("services", {})
			if category == "facilities" and sector_services is Dictionary and sector_services.has(record.id):
				for field: String in ["status", "process_state"]:
					actual.erase(field)
					template.erase(field)
			if category == "residents":
				for field: String in ["state", "current_site"]:
					actual.erase(field)
					template.erase(field)
			if Fixture.signature(actual) != Fixture.signature(template): return "Builder entity does not match its approved configuration."
			found[record.id] = true
	if found.size() != expected.size(): return "A configured builder entity is missing."
	var actual_links: Dictionary = {}
	for link: Dictionary in _world.dependencies:
		if str(link.to_facility_id).begins_with("builder-") or str(link.from_facility_id).begins_with("builder-"):
			var id: String = link.from_facility_id + ">" + link.to_facility_id + ":" + link.service
			if actual_links.has(id): return "Duplicate builder dependency."
			actual_links[id] = link
	if Fixture.signature(actual_links) != Fixture.signature(links): return "Builder dependencies do not match configuration."
	return ""

func validate_restored(events: Dictionary) -> String:
	var error: String = validate_structure()
	if not error.is_empty(): return error
	for key: String in state.entries:
		var event: Dictionary = events.get(state.created_event_ids[key], {})
		if event.get("event_type") != "builder.facility_created" or event.get("target_id") != "builder-" + key or event.get("actor_id") != "human-local" or event.payload.get("configuration_digest") != Fixture.signature(state.entries[key]) or Fixture.signature(event.payload.get("entry")) != Fixture.signature(state.entries[key]): return "Builder configuration lacks matching creation evidence."
	return ""
