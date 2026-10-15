@tool
extends RefCounted

const Seed = preload("res://scripts/data/world_seed.gd")
static var _configuration: Dictionary = {}

static func configuration() -> Dictionary:
	if _configuration.is_empty(): _configuration = Seed.read_json("res://data/company_civilization.json")
	return _configuration

static func vector(value: Array) -> Vector3:
	return Vector3(value[0], value[1], value[2])

static func country(id: String) -> Dictionary:
	for record: Dictionary in configuration().countries:
		if record.id == id: return record
	return {}

static func is_land(at: Vector3) -> bool:
	for record: Dictionary in configuration().countries:
		var center := vector(record.center)
		if record.size[0] > 0 and absf(at.x - center.x) <= float(record.size[0]) / 2 and absf(at.z - center.z) <= float(record.size[1]) / 2: return true
		var dock := vector(record.dock)
		if absf(at.x - dock.x) < 5 and at.z >= dock.z - 35 and at.z <= dock.z + 5: return true
	return false

static func route(trip: Dictionary) -> PackedVector3Array:
	var origin := country(trip.origin_country_id)
	var destination := country(trip.destination_country_id)
	if trip.mode == "ship":
		var ship_start := vector(origin.dock) + Vector3(9, 0, 0)
		var ship_end := vector(destination.dock) + Vector3(9, 0, 0)
		var start_sea := Vector3(ship_start.x, 0.3, 180.0 if origin.id in ["country-us", "country-china"] else ship_start.z + 25)
		var end_sea := Vector3(ship_end.x, 0.3, 180.0 if destination.id in ["country-us", "country-china"] else ship_end.z + 25)
		return PackedVector3Array([ship_start, start_sea, Vector3(850, 0.3, start_sea.z), Vector3(850, 0.3, end_sea.z), end_sea, ship_end])
	var start := vector(origin.hub)
	var end := vector(destination.hub)
	var altitude := 140.0 if trip.mode == "plane" else 85.0
	return PackedVector3Array([start, start + Vector3(0, 15, 15), start + Vector3(0, altitude, 60), end + Vector3(0, altitude, 60), end + Vector3(0, 15, 15), end])

static func along(path: PackedVector3Array, fraction: float) -> Vector3:
	var total := 0.0
	for index: int in range(path.size() - 1): total += path[index].distance_to(path[index + 1])
	var remaining := clampf(fraction, 0, 1) * total
	for index: int in range(path.size() - 1):
		var length := path[index].distance_to(path[index + 1])
		if remaining <= length: return path[index].lerp(path[index + 1], remaining / maxf(length, 0.001))
		remaining -= length
	return path[-1]
