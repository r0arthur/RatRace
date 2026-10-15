@tool
extends Node3D

const Geometry = preload("res://scripts/world/prototype_geometry.gd")
const Robot = preload("res://scripts/world/robot_actor.gd")
const Equipment = preload("res://scripts/world/ai_equipment.gd")

func _ready() -> void:
	for site: Node3D in get_tree().get_nodes_in_group("ot_infrastructure"):
		if site.is_in_group("automotive_plants"):
			_vehicle_assembly(site)
			continue
		var size: Vector2 = site.get("footprint")
		var front: float = size.y / 2 + 3.5
		_equipment(site, Vector3(-size.x / 2 + 3, 0.15, front), "edge", 0)
		_equipment(site, Vector3(-size.x / 2 + 5.5, 0.15, front), "workstation", 1)
		var start := Vector3(-size.x / 2 + 8, 0.15, front)
		_robot(site, start, "inspection", 0, PackedVector3Array([start, start + Vector3(5, 0, 0), start + Vector3(5, 0, 2), start + Vector3(0, 0, 2)]))
		if site.get("site_kind") == 3:
			_robot(site, Vector3(size.x / 2 - 4, 0.15, front + 1), "handling-arm", 1)
			_equipment(site, Vector3(size.x / 2 - 7, 0.15, front), "vision", 2)
	for building: Node3D in get_tree().get_nodes_in_group("automation_lobbies"):
		var size: Vector2 = building.get("footprint")
		var id: String = "lobby-%d-%d" % [int(building.global_position.x), int(building.global_position.z)]
		building.set_meta("automation_site_id", id)
		_equipment(building, Vector3(-size.x / 2 + 1.5, 0.15, 0), "edge", 0)
		_equipment(building, Vector3(size.x / 2 - 1.5, 0.15, 0), "workstation", 1)
		_robot(building, Vector3(0, 0.15, size.y / 2 - 1.5), "service", 2)
	for facility: FacilityView in get_tree().get_nodes_in_group("facilities"):
		if facility.entity_id == "AIC-001":
			_equipment(facility, Vector3(-5.8, 0.15, 0), "compute-a", 0)
			_equipment(facility, Vector3(5.8, 0.15, 0), "compute-b", 0)
			_equipment(facility, Vector3(-5.8, 0.15, -2.5), "workstation", 1)
			_robot(facility, Vector3(0, 0.15, 2.5), "service", 2)
		elif facility.entity_id == "WTP-001":
			_equipment(facility, Vector3(-7, 0.15, 4), "edge", 0)
			_equipment(facility, Vector3(-7, 0.15, 1.5), "workstation", 1)
			var start := Vector3(-7, 0.15, -2)
			_robot(facility, start, "inspection", 0, PackedVector3Array([start, start + Vector3(0, 0, -5)]))

func _vehicle_assembly(plant: Node3D) -> void:
	for side: float in [-1.0, 1.0]:
		for index: int in range(3):
			_robot(plant, Vector3(side * 9.3, 0.15, -8 + index * 8), "assembly-%d-%d" % [int(side), index], 1, PackedVector3Array(), -side * PI / 2)
		_equipment(plant, Vector3(side * 7, 0.15, 11), "quality-%d" % int(side), 2)
	_equipment(plant, Vector3(-17, 0.15, 10), "edge", 0)
	_equipment(plant, Vector3(17, 0.15, 10), "workstation", 1)
	var start := Vector3(-2, 0.15, 14)
	_robot(plant, start, "inspection", 0, PackedVector3Array([start, Vector3(-2, 0.15, -12)]))

func _identity(site: Node3D) -> String:
	return str(site.get_meta("automation_site_id")) if site.has_meta("automation_site_id") else str(site.get("entity_id"))

func _robot(site: Node3D, at: Vector3, suffix: String, kind: int, route: PackedVector3Array = PackedVector3Array(), yaw: float = 0) -> Node3D:
	var robot := Node3D.new()
	robot.set_script(Robot)
	robot.set("entity_id", "robot-" + _identity(site) + "-" + suffix)
	robot.set("robot_name", ["Inspection robot", "Assembly robot arm", "Service robot"][kind])
	robot.set("robot_kind", kind)
	robot.set("site_id", _identity(site))
	robot.set("route", route)
	robot.position = at
	robot.rotation.y = yaw
	site.add_child(robot)
	return robot

func _equipment(site: Node3D, at: Vector3, suffix: String, kind: int) -> void:
	var equipment := Node3D.new()
	equipment.set_script(Equipment)
	equipment.set("entity_id", "equipment-" + _identity(site) + "-" + suffix)
	equipment.set("equipment_name", ["AI edge compute cabinet", "AI operator workstation", "Machine vision quality station"][kind])
	equipment.set("equipment_kind", kind)
	equipment.set("site_id", _identity(site))
	equipment.position = at
	site.add_child(equipment)
