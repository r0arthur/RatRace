@tool
extends RefCounted
const International = preload("res://scripts/companies/international_layout.gd")

# Presentation bounds shared by the streets, camera and snapshot restoration.
const HALF_EXTENT := 110.0
const OVERHEAD_MIN := 100.0
const OVERHEAD_DEFAULT := 128.0
const OVERHEAD_MAX := 3500.0
const REGION_HEIGHT := 1260.0
const CITY_CENTERS: Array[Vector3] = [Vector3(-284, 0, 0), Vector3.ZERO, Vector3(284, 0, 0), Vector3(-568, 0, 0), Vector3(568, 0, 0), Vector3(0, 0, -568)]
const CITY_NAMES: Array[String] = ["Harbor Reach", "RatRace", "Meridian Bay", "Seabrook", "Eastport", "Northgate"]

static func is_ground_land(at: Vector3) -> bool:
	if International.is_land(at): return true
	for index: int in range(CITY_CENTERS.size()):
		var center: Vector3 = CITY_CENTERS[index]
		var north_edge: float = center.z - 109
		if index == 1:
			north_edge = -430
		elif index in [0, 2]:
			north_edge = -448
		elif index in [3, 4]:
			north_edge = -348
		if absf(at.x - center.x) <= 109 and at.z >= north_edge and at.z <= center.z + 109:
			return true
	return false

static func is_land(at: Vector3) -> bool:
	if is_ground_land(at):
		return true
	# Both roads include their sloped approaches and the elevated river span.
	if absf(at.z + 4) < 5.3 and absf(at.x) <= 678:
		return true
	if absf(at.x) < 5.3 and at.z >= -503 and at.z <= -385:
		return true
	return absf(at.z + 104) < 3.5 and absf(at.x) <= 678

static func safe_position(at: Vector3) -> Vector3:
	if International.is_land(at): return Vector3(at.x, clampf(at.y, 0, 200), at.z)
	var bounded := Vector3(clampf(at.x, -676, 676), clampf(at.y, 0, 20), clampf(at.z, -676, 108))
	if is_land(bounded):
		return bounded
	var nearest := Vector3.ZERO
	for center: Vector3 in CITY_CENTERS:
		if bounded.distance_squared_to(center) < bounded.distance_squared_to(nearest):
			nearest = center
	return nearest + Vector3(0, 0.2, 23)
const ROAD_X: Array[float] = [-82.0, -42.0, 0.0, 42.0, 82.0]
const ROAD_Z: Array[float] = [-84.0, -44.0, -4.0, 34.0, 74.0]

# x, z, floors, facade style. These are scenery, independent of world entities.
const BUILDINGS: Array[Vector4] = [
	Vector4(-62, -64, 19, 0), Vector4(-22, -64, 26, 1),
	Vector4(22, -64, 22, 2), Vector4(62, -64, 17, 0),
	Vector4(-62, -24, 14, 2), Vector4(-22, -24, 18, 0),
	Vector4(22, -24, 16, 1), Vector4(62, -24, 23, 2),
	Vector4(-62, 14, 13, 1), Vector4(62, 14, 18, 0),
	Vector4(-62, 54, 11, 2),
	Vector4(62, 54, 12, 1),
	Vector4(-22, 94, 10, 2),
	Vector4(22, 94, 9, 1), Vector4(62, 94, 7, 0),
	Vector4(-100, -64, 15, 0), Vector4(100, -64, 21, 1),
	Vector4(-100, -24, 20, 2), Vector4(100, -24, 12, 0),
	Vector4(-100, 14, 10, 1), Vector4(100, 14, 16, 2),
	Vector4(-100, 54, 8, 0), Vector4(100, 54, 11, 1),
]
