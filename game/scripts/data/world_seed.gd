class_name WorldSeed
extends RefCounted

const TYPES: Array[String] = ["traditional", "hybrid", "ai_native"]
const STATUSES: Array[String] = ["NORMAL", "DEGRADED", "INCIDENT", "RECOVERING", "UNKNOWN"]
const STATES: Array[String] = ["OFF_DUTY", "COMMUTING", "WORKING", "BREAK", "IN_CONVERSATION", "INVESTIGATING", "WAITING_FOR_APPROVAL", "RESPONDING_TO_EVENT", "RECOVERING"]

static func valid_time(value: Variant) -> bool:
	if not value is String or value.length() != 5 or value[2] != ":":
		return false
	var pieces: PackedStringArray = value.split(":")
	return pieces[0].is_valid_int() and pieces[1].is_valid_int() and int(pieces[0]) >= 0 and int(pieces[0]) < 24 and int(pieces[1]) >= 0 and int(pieces[1]) < 60

static func read_json(path: String) -> Dictionary:
	if not FileAccess.file_exists(path):
		return {}
	var parser := JSON.new()
	if parser.parse(FileAccess.get_file_as_string(path)) != OK or not parser.data is Dictionary:
		return {}
	return parser.data

static func validate(world: Dictionary) -> String:
	for field: String in ["schema_version", "world_id", "seed", "sim_start_time", "simulation_mode", "facilities", "organizations", "residents", "dependencies"]:
		if not world.has(field):
			return "World is missing %s." % field
	if world.schema_version != "1.0" or world.simulation_mode != "offline":
		return "Only offline schema 1.0 worlds are supported."
	if not world.sim_start_time is float and not world.sim_start_time is int:
		return "Invalid simulation clock."
	if float(world.sim_start_time) < 0.0:
		return "Invalid simulation clock."
	var ids: Dictionary = {}
	var groups: Dictionary = {}
	for category: String in ["organizations", "facilities", "residents"]:
		if not world[category] is Array:
			return "Invalid %s list." % category
		groups[category] = {}
		for value: Variant in world[category]:
			if not value is Dictionary or not value.get("id", null) is String:
				return "Invalid entity record."
			var record: Dictionary = value
			var entity_id: String = record.id
			if entity_id.is_empty() or ids.has(entity_id):
				return "Empty or duplicate entity ID: %s." % entity_id
			if not record.get("name", null) is String:
				return "Missing entity name: %s." % entity_id
			ids[entity_id] = true
			groups[category][entity_id] = record
	for value: Dictionary in world.facilities:
		if not value.get("process_state") is Dictionary or not value.get("dependencies") is Array:
			return "Invalid facility process/dependency records."
		for dependency: Variant in value.dependencies:
			if not dependency is Dictionary or not groups.facilities.has(dependency.get("provider_facility_id", "")) or not dependency.get("service") is String or not dependency.get("redundancy", false) is bool:
				return "Invalid declared facility dependency."
		if not value.get("facility_type", "") in TYPES or not value.get("status", "") in STATUSES:
			return "Unknown facility type/status: %s." % value.id
		if not groups.organizations.has(value.get("organization_id", "")):
			return "Unknown employer for %s." % value.id
		if not value.get("location", null) is Dictionary:
			return "Missing facility location."
		for axis: String in ["x", "y", "z"]:
			if not value.location.get(axis, null) is float and not value.location.get(axis, null) is int:
				return "Invalid facility coordinates."
		if not value.get("model_service_ids", null) is Array or not value.get("resident_ids", null) is Array:
			return "Missing facility services/residents."
		if value.facility_type == "traditional" and not value.model_service_ids.is_empty():
			return "Traditional facilities cannot have core model services."
		for resident_id: String in value.resident_ids:
			if not groups.residents.has(resident_id):
				return "Unknown resident: %s." % resident_id
	for value: Dictionary in world.residents:
		if not groups.organizations.has(value.get("employer_id", "")) or not groups.facilities.has(value.get("work_facility_id", "")):
			return "Unknown resident employer/workplace."
		if not value.get("role", null) is String or not value.get("allowed_tools", null) is Array:
			return "Missing resident role/permissions."
		if not value.get("state", "") in STATES or not value.get("relationships", null) is Array:
			return "Invalid resident state/relationships."
		for relation: Variant in value.relationships:
			if not relation is Dictionary or not groups.residents.has(relation.get("other_resident_id", "")) or not relation.get("relation") is String:
				return "Invalid resident relationship endpoint."
		var schedule: Variant = value.get("schedule", {})
		if not schedule is Dictionary:
			return "Invalid resident schedule."
		for key: String in ["shift_start", "shift_end", "break"]:
			if not valid_time(schedule.get(key, {"shift_start": "09:00", "shift_end": "17:00", "break": "12:30"}[key])):
				return "Invalid resident schedule time."
		var start: String = schedule.get("shift_start", "09:00")
		var finish: String = schedule.get("shift_end", "17:00")
		var rest: String = schedule.get("break", "12:30")
		if start < "00:15" or finish > "23:44" or start >= finish or rest < start or rest >= finish:
			return "Resident schedules must use a same-day shift with a break inside it."
	for value: Variant in world.dependencies:
		if not value is Dictionary:
			return "Invalid dependency."
		if not groups.facilities.has(value.get("from_facility_id", "")) or not groups.facilities.has(value.get("to_facility_id", "")):
			return "Unknown dependency endpoint."
	return ""
