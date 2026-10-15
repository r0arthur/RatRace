@tool
class_name WalkableInterior
extends Node3D

const Geometry = preload("res://scripts/world/prototype_geometry.gd")
var entity_id := ""
var owner_entity_id := ""
var room_name := "Office"
var room_size := Vector3(12, 4.5, 9)
var layout := "Office"
var entry_lane := 1.05
var stations: Array[Dictionary] = []
var roof: Node3D
var furnishings: Node3D
var _visibility_timer := 0.0

static func create(parent: Node3D, size: Vector3, at: Vector3, title: String, kind: String, id: String, owner_id: String = "", wall_color: Color = Color("a7b5b5")) -> WalkableInterior:
	var room := WalkableInterior.new()
	room.entity_id = id
	room.owner_entity_id = owner_id
	room.room_name = title
	room.room_size = size
	room.layout = kind
	room.entry_lane = 1.05 if size.x >= 9 else 0.0
	room.position = at
	parent.add_child(room)
	room._build(wall_color)
	return room

func _ready() -> void:
	add_to_group("walkable_interiors")
	set_process(not Engine.is_editor_hint())

func _build(wall_color: Color) -> void:
	roof = Node3D.new()
	roof.name = "RoofAndUpperFloors"
	roof.add_to_group("interior_batch_scope")
	add_child(roof)
	furnishings = Node3D.new()
	furnishings.name = "Furniture"
	furnishings.add_to_group("interior_batch_scope")
	add_child(furnishings)
	var w := room_size.x
	var d := room_size.z
	var h := room_size.y
	Geometry.box(self, Vector3(w, 0.12, d), Vector3(0, 0, 0), Color("d2cbc0"), true)
	Geometry.box(self, Vector3(w, h, 0.25), Vector3(0, h / 2, -d / 2), wall_color, true, 3)
	for side: float in [-1.0, 1.0]:
		Geometry.box(self, Vector3(0.25, h, d), Vector3(side * w / 2, h / 2, 0), wall_color, true, 3)
		var span := (w - 3.8) / 2
		Geometry.box(self, Vector3(span, h, 0.25), Vector3(side * (1.9 + span / 2), h / 2, d / 2), wall_color, true, 3)
		Geometry.box(self, Vector3(0.12, 2.9, 0.35), Vector3(side * 1.9, 1.45, d / 2), Color("344c59"))
	Geometry.box(self, Vector3(3.8, h - 2.9, 0.25), Vector3(0, 2.9 + (h - 2.9) / 2, d / 2), wall_color, true, 3)
	Geometry.box(roof, Vector3(w + 0.3, 0.2, d + 0.3), Vector3(0, h, 0), Color("c9c9bd"), true)
	Geometry.box(furnishings, Vector3(2.5, 0.025, d - 0.4), Vector3(0, 0.073, 0), Color("8a9ca2"))
	var light := OmniLight3D.new()
	light.position = Vector3(0, h - 0.5, 0)
	light.light_color = Color("ffe8c5")
	light.light_energy = 0.8
	light.omni_range = maxf(w, d) * 0.65
	furnishings.add_child(light)
	if layout == "Mall":
		_build_mall()
	elif layout == "Campus":
		pass # A company supplies its own reception, research and work zones.
	elif layout == "Home":
		var seat := Vector3(-w * 0.27, 0, -d * 0.23)
		_chair(seat)
		Geometry.box(furnishings, Vector3(1.2, 0.1, 0.7), seat + Vector3(0, 0.85, 1), Color("b29470"), true)
		Geometry.box(furnishings, Vector3(1.6, 0.55, 2.2), Vector3(w * 0.28, 0.34, -d * 0.26), Color("c9c2a6"), true)
		Geometry.box(furnishings, Vector3(1.45, 0.08, 1.8), Vector3(w * 0.28, 0.66, -d * 0.26), Color("8eaca7"))
		Geometry.box(furnishings, Vector3(1.8, 0.9, 0.6), Vector3(-w * 0.25, 0.5, d * 0.25), Color("c0b69e"), true)
		stations.append({"at": seat, "pose": "drinking", "facing": 0.0, "duration": 10.0})
	else:
		for z: float in [-d * 0.30, d * 0.14]:
			for x: float in [-w * 0.29, w * 0.29]:
				_desk(Vector3(x, 0, z))
		Geometry.box(furnishings, Vector3(1.4, 2.1, 0.45), Vector3(-w * 0.32, 1.1, -d / 2 + 0.45), Color("697e83"), true)
		Geometry.label(furnishings, "RECORDS / STAFF", Vector3(0, 2.45, -d / 2 + 0.3), Color("294350"), 18).visibility_range_end = 30
	Geometry.label(self, "OPEN  /  " + layout.to_upper(), Vector3(0, 3.15, d / 2 + 0.3), Color("e1e6d6"), 18).visibility_range_end = 45

func _desk(at: Vector3) -> void:
	var desk_at := at + Vector3(0, 0.85, 1.05)
	Geometry.box(furnishings, Vector3(1.7, 0.1, 0.85), desk_at, Color("b29470"), true)
	for side: float in [-1.0, 1.0]:
		Geometry.box(furnishings, Vector3(0.08, 0.76, 0.7), desk_at + Vector3(side * 0.72, -0.42, 0), Color("4d646c"))
	Geometry.box(furnishings, Vector3(0.75, 0.44, 0.08), at + Vector3(0, 1.22, 1.25), Color("273c49"))
	Geometry.box(furnishings, Vector3(0.64, 0.33, 0.015), at + Vector3(0, 1.22, 1.2), Color("77b7ba"))
	Geometry.box(furnishings, Vector3(0.55, 0.04, 0.2), at + Vector3(0, 0.92, 0.82), Color("344753"))
	_chair(at)
	stations.append({"at": at, "pose": "typing", "facing": 0.0, "duration": 9.0})

func _chair(at: Vector3) -> void:
	Geometry.box(furnishings, Vector3(0.65, 0.1, 0.58), at + Vector3(0, 0.5, 0), Color("496b74"))
	Geometry.box(furnishings, Vector3(0.65, 0.65, 0.1), at + Vector3(0, 0.8, -0.32), Color("496b74"))
	Geometry.cylinder(furnishings, 0.065, 0.46, at + Vector3(0, 0.23, 0), Color("6a7e83"))
	Geometry.box(furnishings, Vector3(0.58, 0.06, 0.58), at + Vector3(0, 0.1, 0), Color("43555e"))

func _build_mall() -> void:
	for z: float in [-room_size.z * 0.25, room_size.z * 0.16]:
		for side: float in [-1.0, 1.0]:
			var x := side * room_size.x * 0.30
			Geometry.box(furnishings, Vector3(3.2, 1.05, 0.85), Vector3(x, 0.59, z), Color("ab9274"), true)
			Geometry.box(furnishings, Vector3(0.45, 0.3, 0.25), Vector3(x - 0.7, 1.27, z), Color("354f5a"))
			Geometry.label(furnishings, "BOOKS" if z < 0 else "FOOD / GIFTS", Vector3(x, 2.7, z - 1.5), Color("325a6b"), 21).visibility_range_end = 35
			stations.append({"at": Vector3(x, 0, z + 1.25), "pose": "browsing", "facing": PI, "duration": 6.0})
			stations.append({"at": Vector3(x, 0, z - 1.25), "pose": "serving", "facing": 0.0, "duration": 10.0})
			for level: float in [0.5, 1.1, 1.7]:
				Geometry.box(furnishings, Vector3(0.6, 0.1, 3), Vector3(side * (room_size.x / 2 - 0.65), level, z), Color("788e8b"))
				for offset: float in [-0.8, 0.0, 0.8]:
					Geometry.box(furnishings, Vector3(0.3, 0.35, 0.4), Vector3(side * (room_size.x / 2 - 0.65), level + 0.2, z + offset), Color("c49268") if offset < 0 else Color("8bb09b"))
	var cafe := Vector3(room_size.x * 0.30, 0, room_size.z * 0.36)
	Geometry.cylinder(furnishings, 0.65, 0.1, cafe + Vector3(0, 0.86, 0), Color("b59e7c"))
	Geometry.cylinder(furnishings, 0.1, 0.8, cafe + Vector3(0, 0.4, 0), Color("677d82"))
	_chair(cafe - Vector3(0, 0, 1.0))
	stations.append({"at": cafe - Vector3(0, 0, 1.0), "pose": "drinking", "facing": 0.0, "duration": 8.0})

func outside() -> Vector3:
	return to_global(Vector3(entry_lane, 0.1, room_size.z / 2 + 3.2))

func contains(at: Vector3) -> bool:
	var local := to_local(at)
	return absf(local.x) < room_size.x / 2 - 0.15 and absf(local.z) < room_size.z / 2 - 0.15 and local.y < room_size.y

func station_path(index: int, exiting: bool = false) -> PackedVector3Array:
	var station: Vector3 = stations[index % stations.size()].at
	var path := PackedVector3Array([outside(), to_global(Vector3(entry_lane, 0.1, room_size.z / 2 - 1)), to_global(Vector3(entry_lane, 0.1, station.z)), to_global(station + Vector3.UP * 0.1)])
	if exiting:
		path.reverse()
	return path

func cover_upper_geometry() -> void:
	# Roofs and upper floors lift in overhead mode; their colliders remain.
	for child: Node in get_parent().get_children():
		if child == self or not child is Node3D or child is Label3D or child.is_in_group("dynamic_visuals") or child.is_in_group("surveillance_cameras") or child.is_in_group("robots") or child.is_in_group("ai_equipment"):
			continue
		var at := to_local((child as Node3D).global_position)
		if at.y >= room_size.y - 0.05 and absf(at.x) <= room_size.x / 2 + 1.2 and absf(at.z) <= room_size.z / 2 + 1.2:
			child.reparent(roof, true)

func _process(delta: float) -> void:
	_visibility_timer -= delta
	if _visibility_timer > 0 or roof == null:
		return
	_visibility_timer = 0.2
	var camera := get_viewport().get_camera_3d()
	if camera == null: return
	furnishings.visible = camera.global_position.distance_squared_to(global_position) < 32400
	var researcher := get_tree().get_first_node_in_group("research_player") as Node3D
	var inside := researcher != null and contains(researcher.global_position)
	roof.visible = not (SceneCoordinator.mode == SceneCoordinator.Mode.OVERHEAD and (inside or SceneCoordinator.selected_entity_id == entity_id or (not owner_entity_id.is_empty() and SceneCoordinator.selected_entity_id == owner_entity_id)))

func information() -> Dictionary:
	return {"id": entity_id, "name": room_name, "category": layout + " / Walkable ground floor", "record_kind": "site", "status": "OPEN", "description": "Enter through the open doorway. Staff and visitors use desks, service counters and activity stops."}

func interaction_position() -> Vector3:
	return outside()
