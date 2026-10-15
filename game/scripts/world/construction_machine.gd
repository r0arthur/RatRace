@tool
extends Node3D

const Geometry = preload("res://scripts/world/prototype_geometry.gd")
const YELLOW := Color("d5a14e")
const STEEL := Color("435f70")
@export var entity_id := "machine-local"
@export var machine_name := "Construction machine"
@export var site_id := ""
@export_enum("Tower crane", "Excavator", "Dump truck", "Bulldozer") var machine_kind := 0
@export var mast_height := 58.0
@export var route := PackedVector3Array()
var phase := 0.0
var distance_travelled := 0.0
var _start := Transform3D.IDENTITY
var _waypoint := 1
var _boom: Node3D
var _trolley: Node3D
var _hook: Node3D
var _cable: MeshInstance3D
var _arm: Node3D
var _stick: Node3D
var _bed: Node3D

func _ready() -> void:
	add_to_group("construction_machines")
	add_to_group(["tower_cranes", "excavators", "dump_trucks", "bulldozers"][machine_kind])
	_start = transform
	match machine_kind:
		0: _crane()
		1: _excavator()
		2: _truck()
		3: _bulldozer()
	var body := StaticBody3D.new()
	body.collision_layer = 2
	body.collision_mask = 0
	var collider := CollisionShape3D.new()
	var bounds := BoxShape3D.new()
	bounds.size = Vector3(2.4, mast_height, 2.4) if machine_kind == 0 else Vector3(3, 2.8, 4.5)
	collider.shape = bounds
	body.position.y = bounds.size.y / 2
	body.add_child(collider)
	add_child(body)
	if machine_kind != 0:
		_limit_detail(self)
	_animate()
	set_physics_process(not Engine.is_editor_hint())
	if not Engine.is_editor_hint():
		WorldService.world_loaded.connect(reset_pose)

func _physics_process(delta: float) -> void:
	if WorldService.paused:
		return
	phase += delta
	if route.size() > 1:
		var direction: Vector3 = route[_waypoint] - position
		var before: Vector3 = position
		position = position.move_toward(route[_waypoint], delta * 1.7)
		distance_travelled += before.distance_to(position)
		if direction.length_squared() > 0.01:
			rotation.y = atan2(direction.x, direction.z)
		if position.distance_squared_to(route[_waypoint]) < 0.01:
			_waypoint = (_waypoint + 1) % route.size()
	_animate()

func _animate() -> void:
	if _boom != null:
		_boom.rotation.y = sin(phase * 0.28) * 0.4
		_trolley.position.x = 13 + sin(phase * 0.45) * 7
		var drop: float = minf(mast_height * 0.5, 18.0) + sin(phase * 0.7) * 2
		_hook.position.y = -drop
		_cable.position.y = -drop / 2
		_cable.scale.y = drop
	if _arm != null:
		_arm.rotation.x = 1.05 + sin(phase) * 0.18
		_stick.rotation.x = 1.2 + cos(phase) * 0.2
	if _bed != null:
		_bed.rotation.x = -maxf(0, sin(phase * 0.7)) * 0.5

func reset_pose() -> void:
	transform = _start
	phase = 0
	distance_travelled = 0
	_waypoint = 1
	_animate()

func information() -> Dictionary:
	return {"id": entity_id, "name": machine_name, "category": "Construction / " + ["Tower crane", "Excavator", "Dump truck", "Bulldozer"][machine_kind], "status": "WORKING DEMO", "description": "Scripted construction activity: " + ["slewing boom, moving trolley and suspended material load.", "articulated digging arm and bucket.", "material delivery route and tipping bed.", "grading route with a front blade."][machine_kind] + " Building stages stay fixed during the demonstration.", "site_id": site_id, "record_kind": "machine"}

func interaction_position() -> Vector3:
	return global_position + Vector3(2, 0, 0)

func _tracks() -> void:
	for x: float in [-1.1, 1.1]:
		Geometry.box(self, Vector3(0.5, 0.65, 3.5), Vector3(x, 0.4, 0), STEEL)
	Geometry.box(self, Vector3(2.3, 0.5, 2.5), Vector3(0, 0.9, 0), YELLOW)

func _excavator() -> void:
	_tracks()
	Geometry.box(self, Vector3(1.15, 1.4, 1.5), Vector3(-0.5, 1.65, -0.6), Color("7297a4"))
	Geometry.box(self, Vector3(1.3, 0.2, 1.65), Vector3(-0.5, 2.45, -0.6), YELLOW)
	_arm = Node3D.new()
	_arm.position = Vector3(0.4, 1.3, 0.7)
	_arm.add_to_group("construction_motion_parts")
	add_child(_arm)
	Geometry.box(_arm, Vector3(0.4, 2.6, 0.45), Vector3(0, 1.3, 0), YELLOW)
	_stick = Node3D.new()
	_stick.position.y = 2.6
	_stick.add_to_group("construction_motion_parts")
	_arm.add_child(_stick)
	Geometry.box(_stick, Vector3(0.3, 1.7, 0.35), Vector3(0, 0.85, 0), YELLOW)
	Geometry.box(_stick, Vector3(1.15, 0.65, 0.8), Vector3(0, 1.85, 0.2), STEEL)

func _truck() -> void:
	Geometry.box(self, Vector3(2.5, 0.65, 5.4), Vector3(0, 0.85, 0), STEEL)
	Geometry.box(self, Vector3(2.5, 1.65, 1.7), Vector3(0, 1.75, 1.8), YELLOW)
	Geometry.box(self, Vector3(2.15, 0.7, 0.08), Vector3(0, 2.05, 2.7), Color("759da9"))
	for x: float in [-1.28, 1.28]:
		for z: float in [-1.8, -0.2, 1.9]:
			Geometry.box(self, Vector3(0.28, 0.75, 0.75), Vector3(x, 0.45, z), Color("304955"))
	_bed = Node3D.new()
	_bed.position = Vector3(0, 1.15, -2.4)
	_bed.add_to_group("construction_motion_parts")
	add_child(_bed)
	Geometry.box(_bed, Vector3(2.5, 0.15, 3.4), Vector3(0, 0, 1.7), YELLOW)
	for x: float in [-1.22, 1.22]:
		Geometry.box(_bed, Vector3(0.15, 0.85, 3.4), Vector3(x, 0.42, 1.7), YELLOW)
	Geometry.box(_bed, Vector3(2.5, 0.85, 0.15), Vector3(0, 0.42, 3.35), YELLOW)
	Geometry.box(_bed, Vector3(2.25, 0.55, 3.05), Vector3(0, 0.33, 1.7), Color("aa926f"))

func _bulldozer() -> void:
	_tracks()
	Geometry.box(self, Vector3(1.5, 1.4, 1.6), Vector3(0, 1.65, -0.3), Color("7099a4"))
	Geometry.box(self, Vector3(1.7, 0.2, 1.8), Vector3(0, 2.45, -0.3), YELLOW)
	Geometry.box(self, Vector3(3.4, 0.95, 0.28), Vector3(0, 0.55, 2.1), Color("9eaa9e"))
	for x: float in [-0.7, 0.7]:
		Geometry.box(self, Vector3(0.15, 0.2, 1.5), Vector3(x, 0.55, 1.35), YELLOW)

func _crane() -> void:
	Geometry.box(self, Vector3(4, 0.7, 4), Vector3(0, 0.35, 0), STEEL)
	var braces: Array[Transform3D] = []
	for x: float in [-0.95, 0.95]:
		for z: float in [-0.95, 0.95]:
			Geometry.box(self, Vector3(0.16, mast_height, 0.16), Vector3(x, mast_height / 2, z), YELLOW)
	for y: int in range(0, int(mast_height) - 3, 4):
		for side: float in [-0.95, 0.95]:
			braces.append(_beam(Vector3(-0.95, y, side), Vector3(0.95, y + 4, side)))
			braces.append(_beam(Vector3(side, y, -0.95), Vector3(side, y + 4, 0.95)))
	_lattice(self, braces)
	_boom = Node3D.new()
	_boom.position.y = mast_height
	_boom.add_to_group("construction_motion_parts")
	add_child(_boom)
	for y: float in [-0.65, 0.65]:
		for z: float in [-0.65, 0.65]:
			Geometry.box(_boom, Vector3(42, 0.13, 0.13), Vector3(10, y, z), YELLOW)
	braces.clear()
	for x: int in range(-11, 29, 3):
		for side: float in [-0.65, 0.65]:
			braces.append(_beam(Vector3(x, -0.65, side), Vector3(x + 3, 0.65, side)))
	_lattice(_boom, braces)
	Geometry.box(_boom, Vector3(4.5, 2.5, 3), Vector3(-8, 0, 0), STEEL)
	Geometry.box(_boom, Vector3(2.1, 1.9, 1.8), Vector3(-1, -1.5, 1.5), Color("91b1b4"))
	_trolley = Node3D.new()
	_trolley.add_to_group("construction_motion_parts")
	_boom.add_child(_trolley)
	Geometry.box(_trolley, Vector3(1.3, 0.35, 1.5), Vector3(0, -0.85, 0), STEEL)
	_cable = Geometry.box(_trolley, Vector3(0.06, 1, 0.06), Vector3.ZERO, STEEL)
	_hook = Node3D.new()
	_hook.add_to_group("construction_motion_parts")
	_trolley.add_child(_hook)
	Geometry.box(_hook, Vector3(0.45, 0.7, 0.45), Vector3.ZERO, YELLOW)
	Geometry.box(_hook, Vector3(2, 0.7, 1.6), Vector3(0, -1, 0), Color("aa9678"))

func _beam(begin: Vector3, end: Vector3) -> Transform3D:
	var pose := Transform3D(Basis.IDENTITY, (begin + end) / 2).looking_at(end, Vector3.UP)
	pose.basis.z *= begin.distance_to(end)
	return pose

func _lattice(parent: Node3D, poses: Array[Transform3D]) -> void:
	var mesh := BoxMesh.new()
	mesh.size = Vector3(0.1, 0.1, 1)
	Geometry.instances(parent, mesh, poses, YELLOW, 0)

func _limit_detail(parent: Node) -> void:
	if parent is GeometryInstance3D:
		parent.visibility_range_end = 260
	for child: Node in parent.get_children():
		_limit_detail(child)
