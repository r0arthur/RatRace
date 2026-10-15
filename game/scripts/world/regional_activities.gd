@tool
extends Node3D

const Geometry = preload("res://scripts/world/prototype_geometry.gd")
const Layout = preload("res://scripts/world/city_layout.gd")
const Site = preload("res://scripts/world/regional_site.gd")
const Person = preload("res://scripts/world/regional_person.gd")
const Vehicle = preload("res://scripts/world/transit_vehicle.gd")
var _person_index := 0
var _pylons: Dictionary = {}
var _wires: Array[Transform3D] = []

func _ready() -> void:
	_grid()
	var mall: Node3D = _site("site-central-mall", "Central Market Mall", 9, Vector3(-22, 0, 54))
	var market: Node3D = _site("site-harbor-market", "Harbor Open Market", 10, Vector3(-306, 0, 54))
	var galleria: Node3D = _site("site-meridian-mall", "Meridian Galleria", 9, Vector3(306, 0, 54))
	if Engine.is_editor_hint():
		return
	for shop: Node3D in [mall, galleria]:
		for index: int in range(5):
			var at: Vector3 = shop.position + Vector3(-10 + index * 4, 0.2, 14 + index % 2)
			_person("Shopper %02d" % (_person_index + 1), "Shopper", 1, at, PackedVector3Array([at, at + Vector3(6, 0, 0), at + Vector3(6, 0, 3), at + Vector3(0, 0, 3)]))
	for x: float in [-8.0, 8.0]:
		for z: float in [-6.0, 6.0]:
			var at: Vector3 = market.position + Vector3(x, 0.2, z + 2.4)
			_person("Market vendor %02d" % (_person_index + 1), "Market vendor", 3, at, PackedVector3Array([at, at + Vector3(1.5, 0, 0)]))
	for index: int in range(4):
		var at: Vector3 = market.position + Vector3(-2 + index, 0.2, -10 + index * 4)
		_person("Market visitor %02d" % (_person_index + 1), "Market customer", 1, at, PackedVector3Array([at, at + Vector3(0, 0, 8), at + Vector3(3, 0, 8), at + Vector3(3, 0, 0)]))
	for center: Vector3 in Layout.CITY_CENTERS:
		var dock_at: Vector3 = center + Vector3(-7, 0.2, 88)
		_person("Port worker %02d" % (_person_index + 1), "Loading and deliveries", 2, dock_at, PackedVector3Array([dock_at, dock_at + Vector3(14, 0, 0), dock_at + Vector3(14, 0, 17), dock_at + Vector3(0, 0, 17)]))
		for offset: float in [0.0, 5.0]:
			var at: Vector3 = center + Vector3(36, 0.2, 15 + offset)
			_person("Commuter %02d" % (_person_index + 1), "Office commuter", 4, at, PackedVector3Array([at, at + Vector3(0, 0, 12), at + Vector3(2, 0, 12), at + Vector3(2, 0, 0)]))
	_person("Park visitor", "Taking a break", 5, Vector3(30, 0.2, 47), PackedVector3Array([Vector3(30, 0.2, 47), Vector3(30.8, 0.2, 47)]))
	_cars()

func _site(id: String, title: String, kind: int, at: Vector3) -> Node3D:
	var view := Node3D.new()
	view.set_script(Site)
	view.set("entity_id", id)
	view.set("site_name", title)
	view.set("site_kind", kind)
	view.set("footprint", Vector2(28, 22))
	view.set("description", "Shopping mall with storefronts, shoppers and services." if kind == 9 else "Public market with covered stalls, local vendors and customers.")
	view.position = at
	add_child(view)
	return view

func _person(title: String, role: String, activity: int, at: Vector3, path: PackedVector3Array) -> void:
	var actor := CharacterBody3D.new()
	actor.set_script(Person)
	actor.set("entity_id", "activity-person-%02d" % _person_index)
	actor.set("person_name", title)
	actor.set("role", role)
	actor.set("activity_kind", activity)
	actor.set("route", path)
	actor.set("uniform", [Color("9b8c72"), Color("75968d"), Color("bd9569"), Color("92869e")][_person_index % 4])
	actor.position = at
	add_child(actor)
	_person_index += 1

func _cars() -> void:
	var index := 0
	for center: Vector3 in Layout.CITY_CENTERS:
		for offset: float in [-42.0, 42.0]:
			var x: float = center.x + offset
			_car(PackedVector3Array([Vector3(x + 2.5, 0.12, center.z + 70), Vector3(x + 2.5, 0.12, center.z - 68), Vector3(x - 2.5, 0.12, center.z - 68), Vector3(x - 2.5, 0.12, center.z + 70)]), index)
			index += 1
	for bridge_side: float in [-1.0, 1.0]:
		var path := PackedVector3Array([
			Vector3(bridge_side * 284, 0.15, -2), Vector3(bridge_side * 200, 0.15, -2),
			Vector3(bridge_side * 174, 7.8, -2), Vector3(bridge_side * 110, 7.8, -2),
			Vector3(bridge_side * 84, 0.15, -2), Vector3(0, 0.15, -2)
		])
		for waypoint: int in range(path.size() - 1, -1, -1):
			path.append(path[waypoint] + Vector3(0, 0, -4))
		_car(path, index)
		index += 1

func _car(path: PackedVector3Array, index: int) -> void:
	var car := Node3D.new()
	car.set_script(Vehicle)
	car.set("vehicle_kind", 3)
	car.set("route", path)
	car.set("route_offset", index % path.size())
	car.set("speed", 9.0 + index % 4)
	car.set("route_name", "")
	car.set("paint", [Color("a6b5b6"), Color("a77659"), Color("598a9c"), Color("8e8a77")][index % 4])
	add_child(car)

func _grid() -> void:
	var grid := Node3D.new()
	grid.name = "ElectricityGrid"
	grid.add_to_group("electricity_grids")
	add_child(grid)
	for x: float in [-376.0, -108.0, 392.0]:
		var path := PackedVector3Array()
		for z: float in [-225.0, -145.0, -75.0, 5.0, 85.0]:
			path.append(Vector3(x, 0, z))
		_grid_line(grid, path)
	for x: float in [-676.0, 676.0]:
		_grid_line(grid, PackedVector3Array([Vector3(x, 0, -100), Vector3(x, 0, -20), Vector3(x, 0, 85)]))
	_grid_line(grid, PackedVector3Array([Vector3(-676, 0, 85), Vector3(-460, 0, 85), Vector3(-376, 0, 85)]))
	_grid_line(grid, PackedVector3Array([Vector3(392, 0, 85), Vector3(460, 0, 85), Vector3(676, 0, 85)]))
	_grid_line(grid, PackedVector3Array([Vector3(108, 0, -145), Vector3(108, 0, -300), Vector3(108, 0, -420), Vector3(108, 0, -525), Vector3(108, 0, -670)]))
	_grid_line(grid, PackedVector3Array([Vector3(-108, 0, -410), Vector3(-108, 0, -325), Vector3(-108, 0, -225)]))
	_grid_line(grid, PackedVector3Array([Vector3(-376, 0, -145), Vector3(-176, 0, -145), Vector3(-108, 0, -145), Vector3(108, 0, -145), Vector3(176, 0, -145), Vector3(392, 0, -145)]))
	var conductor := BoxMesh.new()
	conductor.size = Vector3(0.07, 0.07, 1)
	Geometry.instances(grid, conductor, _wires, Color("5e727c"), 0)

func _grid_line(grid: Node3D, path: PackedVector3Array) -> void:
	for at: Vector3 in path:
		if not _pylons.has(at):
			_pylons[at] = true
			var pylon := Node3D.new()
			pylon.position = at
			pylon.add_to_group("power_pylons")
			grid.add_child(pylon)
			Geometry.box(pylon, Vector3(2.8, 1, 2.8), Vector3(0, 0.5, 0), Color("7e9598"), true)
			for x: float in [-0.8, 0.8]:
				Geometry.box(pylon, Vector3(0.25, 25, 0.25), Vector3(x, 12.5, 0), Color("59717c"))
			for y: float in [18.0, 23.0]:
				Geometry.box(pylon, Vector3(7, 0.25, 0.3), Vector3(0, y, 0), Color("59717c"))
				for x: float in [-2.7, 2.7]:
					Geometry.cylinder(pylon, 0.16, 0.8, Vector3(x, y + 0.5, 0), Color("c7cdbb"))
	for index: int in range(path.size() - 1):
		for offset: float in [-2.7, 2.7]:
			for section: int in range(8):
				var from_fraction: float = section / 8.0
				var to_fraction: float = (section + 1) / 8.0
				var begin: Vector3 = path[index].lerp(path[index + 1], from_fraction) + Vector3(offset, 23.8 - sin(from_fraction * PI) * 2.3, 0)
				var end: Vector3 = path[index].lerp(path[index + 1], to_fraction) + Vector3(offset, 23.8 - sin(to_fraction * PI) * 2.3, 0)
				var pose := Transform3D(Basis.IDENTITY, (begin + end) / 2).looking_at(end, Vector3.UP)
				pose.basis = Basis(pose.basis.x, pose.basis.y, pose.basis.z * begin.distance_to(end))
				_wires.append(pose)
