class_name SectorModel
extends RefCounted

const Seed = preload("res://scripts/data/world_seed.gd")
const Fixture = preload("res://scripts/builder/builder_fixture.gd")
const PHYSICAL: Array[String] = ["PWR-001", "TEL-001", "WTP-001", "HSP-001"]

static func config() -> Dictionary:
	return Seed.read_json("res://data/sector_simulation.json")

static func entity(world: Dictionary, id: String) -> Dictionary:
	for value: Dictionary in world.facilities:
		if value.id == id: return value
	return {}

static func graph(world: Dictionary, builders: bool) -> Array:
	var edges: Array = config().edges.duplicate(true)
	if builders:
		var keys: Array = world.builder_state.entries.keys()
		keys.sort()
		for key: String in keys:
			var entry: Dictionary = world.builder_state.entries[key]
			for dependency: Dictionary in entry.dependencies:
				edges.append({"from_facility_id": dependency.provider_facility_id, "to_facility_id": "builder-" + entry.key, "service": dependency.service, "redundancy": dependency.redundancy})
	return edges

static func edge_key(edge: Dictionary) -> String:
	return str(edge.get("from_facility_id", "")) + ">" + str(edge.get("to_facility_id", "")) + ":" + str(edge.get("service", ""))

static func order(world: Dictionary, edges: Array) -> Dictionary:
	if edges.size() > 32: return {"error": "dependency_edge_budget"}
	var nodes: Dictionary = {}
	var seen: Dictionary = {}
	for value: Variant in edges:
		if not Fixture.closed(value, ["from_facility_id", "to_facility_id", "service", "redundancy"]): return {"error": "invalid_dependency_fields"}
		for key: String in ["from_facility_id", "to_facility_id", "service"]:
			if not value[key] is String: return {"error": "invalid_dependency_identity"}
		if not value.redundancy is bool or entity(world, value.from_facility_id).is_empty() or entity(world, value.to_facility_id).is_empty() or seen.has(edge_key(value)): return {"error": "invalid_dependency_reference"}
		seen[edge_key(value)] = true
		nodes[value.from_facility_id] = true
		nodes[value.to_facility_id] = true
	if nodes.size() > 10: return {"error": "dependency_node_budget"}
	var remaining: Array = nodes.keys()
	remaining.sort()
	var ordered: Array = []
	for hop: int in range(10):
		var ready: Array = []
		for id: String in remaining:
			var blocked := false
			for edge: Dictionary in edges:
				if edge.to_facility_id == id and edge.from_facility_id not in ordered: blocked = true
			if not blocked: ready.append(id)
		if ready.is_empty(): break
		for id: String in ready:
			ordered.append(id)
			remaining.erase(id)
	return {"order": ordered} if remaining.is_empty() else {"error": "dependency_cycle_denied"}

static func compute(world: Dictionary, edges: Array, defense: bool) -> Dictionary:
	var topology: Dictionary = order(world, edges)
	if topology.has("error"): return topology
	var capacities: Dictionary = {}
	var services: Dictionary = {}
	var evaluated: Dictionary = {}
	for id: String in PHYSICAL: capacities[id] = int(entity(world, id).process_state.service_capacity_pct)
	for id: String in topology.order:
		if id in PHYSICAL: continue # Only the existing facility engine writes these providers.
		var capacity := 100
		var backup := false
		var unmet: Array = []
		for edge: Dictionary in edges:
			if edge.to_facility_id != id: continue
			var source: int = int(capacities.get(edge.from_facility_id, 100))
			var fallback: bool = source < 100 and edge.redundancy and defense
			var effective: int = 100 if fallback else source
			var mode: String = "BACKUP" if fallback else ("AVAILABLE" if source == 100 else "UNAVAILABLE" if source == 0 else "PARTIAL")
			evaluated[edge_key(edge)] = {"mode": mode, "source_capacity_pct": source, "effective_capacity_pct": effective}
			capacity = mini(capacity, effective)
			backup = backup or fallback
			if effective < 100 and edge.service not in unmet: unmet.append(edge.service)
		capacities[id] = capacity
		services[id] = {"service_capacity_pct": capacity, "simulation_mode": "abstract_service_consumer", "mode": "DEGRADED" if capacity < 100 else "BACKUP" if backup else "NORMAL", "unmet_services": unmet}
	return {"services": services, "edges": evaluated, "capacities": capacities, "order": topology.order}

static func baseline(world: Dictionary, id: String) -> Dictionary:
	if id.begins_with("builder-"):
		return Fixture.materialize(world.builder_state.entries[id.trim_prefix("builder-")]).facility.process_state
	for value: Dictionary in Seed.read_json("res://data/world_seed.json").facilities:
		if value.id == id: return value.process_state.duplicate(true)
	return {}

static func responder(world: Dictionary, id: String) -> Dictionary:
	var specified: Dictionary = config().responders.get(id, {})
	for person: Dictionary in world.residents:
		if person.work_facility_id != id: continue
		var tool: String = specified.get("tool", "reply")
		if (specified.is_empty() or person.id == specified.id) and tool in person.allowed_tools and ("service_events" in person.get("perception_sources", []) or "approved_messages" in person.get("perception_sources", [])):
			return {"id": person.id, "tool": tool, "employer_id": person.employer_id}
	return {}
