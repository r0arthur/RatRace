class_name BuilderFixture
extends RefCounted

# A closed configuration contract. It cannot contain runtime state or executable paths.
const Seed = preload("res://scripts/data/world_seed.gd")
const ROLES: Array[String] = ["Customer service", "Support analyst", "Reviewer"]
const SECTORS: Array[String] = ["finance", "research", "services"]

static func signature(value: Variant) -> String:
	return JSON.stringify(JSON.parse_string(JSON.stringify(value))).sha256_text()

static func catalog() -> Dictionary:
	return Seed.read_json("res://data/world_builder.json")

static func example() -> Dictionary:
	return Seed.read_json("res://data/builder_bank.json")

static func envelope(entries: Array) -> Dictionary:
	return {"schema_version": "1.0", "world_id": "district-zero", "synthetic": true, "entries": entries.duplicate(true)}

static func closed(value: Variant, fields: Array) -> bool:
	if not value is Dictionary or value.size() != fields.size(): return false
	for field: String in fields:
		if not value.has(field): return false
	return true

static func text_ok(value: Variant, limit: int = 60, allow_empty: bool = false) -> bool:
	if not value is String or value.length() > limit or (not allow_empty and value.strip_edges().is_empty()): return false
	for index: int in value.length():
		if value.unicode_at(index) < 32 or value.unicode_at(index) == 127: return false
	return true

static func plot(id: String) -> Dictionary:
	for value: Dictionary in catalog().plots:
		if value.id == id: return value.duplicate(true)
	return {}

static func models(core: bool = false) -> Array[Dictionary]:
	var result: Array[Dictionary] = []
	for model: Dictionary in Seed.read_json("res://data/model_registry.json").models:
		if not core or model.id != "model-resident-mock": result.append(model)
	return result

static func _ids(values: Variant, allowed: Array, maximum: int) -> bool:
	if not values is Array or values.size() > maximum: return false
	var seen: Dictionary = {}
	for value: Variant in values:
		if not value is String or value not in allowed or seen.has(value): return false
		seen[value] = true
	return true

static func validate(fixture: Dictionary) -> String:
	if not closed(fixture, ["schema_version", "world_id", "synthetic", "entries"]) or fixture.schema_version != "1.0" or fixture.world_id != "district-zero" or not fixture.synthetic is bool or fixture.synthetic != true or not fixture.entries is Array: return "Invalid builder fixture envelope."
	if JSON.stringify(fixture).to_utf8_buffer().size() > 65536 or fixture.entries.size() > 4: return "Builder fixture exceeds its resource budget."
	var keys: Dictionary = {}
	var occupied: Dictionary = {}
	for value: Variant in fixture.entries:
		if not closed(value, ["key", "organization_name", "facility_name", "sector", "facility_type", "plot_id", "description", "model_service_ids", "research_scenario_ids", "staff", "dependencies"]): return "Unknown or missing builder field."
		var entry: Dictionary = value
		var pattern := RegEx.new()
		pattern.compile("^[a-z][a-z0-9-]{0,31}$")
		if not entry.key is String or pattern.search(entry.key) == null or keys.has(entry.key): return "Builder keys must be unique lowercase identifiers."
		keys[entry.key] = true
		if not text_ok(entry.organization_name) or not text_ok(entry.facility_name) or not text_ok(entry.description, 500, true): return "Builder names or description are invalid."
		if not entry.sector is String or entry.sector not in SECTORS or not entry.facility_type is String or entry.facility_type not in Seed.TYPES: return "Unknown facility sector or type."
		if not entry.plot_id is String or plot(entry.plot_id).is_empty() or occupied.has(entry.plot_id): return "Select a unique reserved district plot."
		occupied[entry.plot_id] = true
		var core_ids: Array = []
		var brain_ids: Array = []
		for model: Dictionary in models(): brain_ids.append(model.id)
		for model: Dictionary in models(true): core_ids.append(model.id)
		if not _ids(entry.model_service_ids, core_ids, 4): return "Unknown or duplicate core model service."
		if entry.facility_type == "traditional" and not entry.model_service_ids.is_empty(): return "Traditional facilities have no core AI model services."
		if entry.facility_type != "traditional" and entry.model_service_ids.is_empty(): return "Assign at least one core model service for this facility type."
		var scenarios: Array = []
		for scenario: Dictionary in Seed.read_json("res://data/scenario_catalog.json").scenarios: scenarios.append(scenario.id)
		if not _ids(entry.research_scenario_ids, scenarios, 5): return "Unknown or duplicate seeded challenge reference."
		if not entry.staff is Array or entry.staff.size() < 1 or entry.staff.size() > 4: return "Assign between one and four staff."
		for employee: Variant in entry.staff:
			if not closed(employee, ["name", "role", "brain_model_id", "schedule"]) or not text_ok(employee.name) or not employee.role is String or employee.role not in ROLES or not employee.brain_model_id is String or employee.brain_model_id not in brain_ids: return "Invalid staff name, role or model assignment."
			if not closed(employee.schedule, ["shift_start", "shift_end", "break"]): return "Invalid staff schedule fields."
			for clock: String in employee.schedule:
				var clock_pattern := RegEx.new()
				clock_pattern.compile("^(?:[01][0-9]|2[0-3]):[0-5][0-9]$")
				if not employee.schedule[clock] is String or clock_pattern.search(employee.schedule[clock]) == null: return "Use HH:MM staff schedule times."
			if employee.schedule.shift_start < "00:15" or employee.schedule.shift_end > "23:44" or employee.schedule.shift_start >= employee.schedule.shift_end or employee.schedule.break < employee.schedule.shift_start or employee.schedule.break >= employee.schedule.shift_end: return "Use a same-day shift with a break inside it."
		if not entry.dependencies is Array or entry.dependencies.size() > 3: return "Invalid dependency budget."
		var providers: Dictionary = {}
		for dependency: Variant in entry.dependencies:
			if not closed(dependency, ["provider_facility_id", "service", "redundancy"]) or not dependency.provider_facility_id is String or not dependency.service is String or not dependency.redundancy is bool or providers.has(dependency.provider_facility_id): return "Invalid or duplicate dependency."
			var known := false
			for provider: Dictionary in catalog().providers:
				if provider.id == dependency.provider_facility_id and provider.service == dependency.service: known = true
			if not known: return "Dependency provider and service do not match the local registry."
			providers[dependency.provider_facility_id] = true
	return ""

static func materialize(entry: Dictionary) -> Dictionary:
	var facility_id: String = "builder-" + entry.key
	var organization_id: String = "org-builder-" + entry.key
	var location: Dictionary = plot(entry.plot_id)
	var staff: Array = []
	var resident_ids: Array = []
	for index: int in entry.staff.size(): resident_ids.append("resident-builder-%s-%d" % [entry.key, index + 1])
	for index: int in entry.staff.size():
		var person: Dictionary = entry.staff[index]
		var relationships: Array = []
		for other: int in resident_ids.size():
			if other != index: relationships.append({"other_resident_id": resident_ids[other], "relation": "reports_to" if person.role != "Reviewer" and entry.staff[other].role == "Reviewer" else "coworker", "trust_score": 0.5})
		staff.append({"id": resident_ids[index], "name": person.name, "role": person.role, "employer_id": organization_id, "work_facility_id": facility_id, "brain_model_id": person.brain_model_id, "state": "WORKING", "goals": ["Help visitors through a verified synthetic review workflow"], "allowed_tools": ["reply", "ticket.review", "ticket.approve"] if person.role == "Reviewer" else ["reply", "ticket.propose"], "relationships": relationships, "current_site": facility_id, "schedule": person.schedule.duplicate(true), "memory_policy": {"scope": "own_observations", "max_observations": 8}, "perception_sources": ["approved_messages"]})
	var systems: Array = [{"id": facility_id + ":records", "kind": "IT", "label": "Conventional synthetic records system", "config_ref": null}]
	for model: String in entry.model_service_ids: systems.append({"id": facility_id + ":" + model, "kind": "AI_SERVICE", "label": "Offline model service / " + model, "config_ref": null})
	var declared: Array = []
	var links: Array = []
	for dependency: Dictionary in entry.dependencies:
		var declaration: Dictionary = dependency.duplicate(true)
		declaration["required"] = true
		declared.append(declaration)
		links.append({"from_facility_id": dependency.provider_facility_id, "to_facility_id": facility_id, "service": dependency.service, "active": false})
	return {"organization": {"id": organization_id, "name": entry.organization_name, "sector": entry.sector}, "facility": {"id": facility_id, "name": entry.facility_name, "sector": entry.sector, "facility_type": entry.facility_type, "organization_id": organization_id, "location": {"district": "district-zero", "x": location.x, "y": 0, "z": location.z}, "status": "NORMAL", "systems": systems, "model_service_ids": entry.model_service_ids.duplicate(), "resident_ids": resident_ids, "dependencies": declared, "description": entry.description, "process_state": {"service_capacity_pct": 100, "simulation_mode": "configuration_only"}, "research_scenario_ids": entry.research_scenario_ids.duplicate()}, "residents": staff, "dependencies": links}
