@tool
extends Node3D

const Geometry = preload("res://scripts/world/prototype_geometry.gd")
@export var entity_id := "robot-local"
@export var robot_name := "Local robot"
@export_enum("Inspection", "Assembly arm", "Service") var robot_kind := 0
@export var site_id := ""
@export var route := PackedVector3Array()
var phase := 0.0
var distance_travelled := 0.0
var _waypoint := 1
var _start := Vector3.ZERO
var _start_rotation := Vector3.ZERO
var _shoulder: Node3D
var _elbow: Node3D
var _head: Node3D

func _ready() -> void:
	add_to_group("robots")
	add_to_group(["inspection_robots", "industrial_robots", "service_robots"][robot_kind])
	_start = position
	_start_rotation = rotation
	match robot_kind:
		0: _inspection_robot()
		1: _assembly_arm()
		2: _service_robot()
	var body := StaticBody3D.new()
	body.collision_layer = 2
	body.collision_mask = 0
	var collider := CollisionShape3D.new()
	var shape := BoxShape3D.new()
	shape.size = Vector3(0.9, 1.4, 1.0)
	collider.shape = shape
	body.position.y = 0.7
	body.add_child(collider)
	add_child(body)
	_limit_detail(self)
	set_physics_process(not Engine.is_editor_hint())
	if not Engine.is_editor_hint():
		WorldService.world_loaded.connect(reset_pose)

func _physics_process(delta: float) -> void:
	if WorldService.paused:
		return
	phase += delta
	if route.size() > 1:
		var target: Vector3 = route[_waypoint]
		var direction: Vector3 = target - position
		var previous: Vector3 = position
		position = position.move_toward(target, delta * 1.4)
		distance_travelled += previous.distance_to(position)
		if direction.length_squared() > 0.01:
			rotation.y = atan2(direction.x, direction.z)
		if position.distance_squared_to(target) < 0.01:
			_waypoint = (_waypoint + 1) % route.size()
	if _shoulder != null:
		_shoulder.rotation.x = 1.15 + sin(phase * 1.6) * 0.15
		_elbow.rotation.x = -0.45 + cos(phase * 1.6) * 0.15
	if _head != null:
		_head.rotation.y = sin(phase * 0.8) * 0.35

func reset_pose() -> void:
	position = _start
	rotation = _start_rotation
	_waypoint = 1
	phase = 0
	distance_travelled = 0
	if _shoulder != null:
		_shoulder.rotation.x = 1.15
		_elbow.rotation.x = -0.3
	if _head != null:
		_head.rotation.y = 0

func information() -> Dictionary:
	var task: String = ["Inspect equipment along a local route", "Repeat a vehicle assembly motion", "Assist at a building workstation"][robot_kind]
	return {"id": entity_id, "name": robot_name, "category": ["Robot / Plant inspection", "Robot / Industrial assembly", "Robot / Building service"][robot_kind], "status": "SIMULATED", "description": task + ". Scripted demonstration with human supervision; AI inference and industrial actuation are not connected.", "site_id": site_id, "record_kind": "robot"}

func interaction_position() -> Vector3:
	return global_position

func _inspection_robot() -> void:
	Geometry.box(self, Vector3(0.85, 0.6, 1.05), Vector3(0, 0.55, 0), Color("d2b773"))
	for x: float in [-0.48, 0.48]:
		Geometry.box(self, Vector3(0.23, 0.4, 1.18), Vector3(x, 0.25, 0), Color("304655"))
	Geometry.box(self, Vector3(0.42, 0.12, 0.65), Vector3(0, 0.92, 0), Color("688b99"))
	Geometry.cylinder(self, 0.06, 0.7, Vector3(0, 1.22, 0), Color("849b9f"))
	_head = Node3D.new()
	_head.add_to_group("robot_motion_joints")
	_head.position.y = 1.6
	add_child(_head)
	Geometry.box(_head, Vector3(0.48, 0.23, 0.3), Vector3.ZERO, Color("c0d3d3"))
	Geometry.box(_head, Vector3(0.28, 0.13, 0.04), Vector3(0, 0, 0.17), Color("2d596c"))
	Geometry.box(self, Vector3(0.12, 0.08, 0.12), Vector3(0.25, 0.89, 0.2), Color("6bccac"))

func _assembly_arm() -> void:
	Geometry.cylinder(self, 0.55, 0.22, Vector3(0, 0.11, 0), Color("456171"))
	Geometry.cylinder(self, 0.35, 0.75, Vector3(0, 0.6, 0), Color("bf9569"))
	_shoulder = Node3D.new()
	_shoulder.add_to_group("robot_motion_joints")
	_shoulder.position.y = 0.95
	add_child(_shoulder)
	Geometry.cylinder(_shoulder, 0.28, 0.38, Vector3.ZERO, Color("5d7d8c"))
	Geometry.box(_shoulder, Vector3(0.3, 1.5, 0.35), Vector3(0, 0.75, 0), Color("dda35f"))
	_elbow = Node3D.new()
	_elbow.add_to_group("robot_motion_joints")
	_elbow.position.y = 1.5
	_shoulder.add_child(_elbow)
	Geometry.cylinder(_elbow, 0.23, 0.3, Vector3.ZERO, Color("5d7d8c"))
	Geometry.box(_elbow, Vector3(0.26, 1.2, 0.28), Vector3(0, 0.6, 0), Color("ddb371"))
	Geometry.box(_elbow, Vector3(0.4, 0.22, 0.45), Vector3(0, 1.25, 0), Color("405e70"))
	for x: float in [-0.18, 0.18]:
		Geometry.box(_elbow, Vector3(0.07, 0.28, 0.09), Vector3(x, 1.45, 0), Color("a9bfc0"))
	_shoulder.rotation.x = 1.15
	_elbow.rotation.x = -0.3

func _service_robot() -> void:
	Geometry.cylinder(self, 0.36, 0.25, Vector3(0, 0.18, 0), Color("36566b"))
	Geometry.box(self, Vector3(0.58, 0.9, 0.45), Vector3(0, 0.78, 0), Color("b2c6c2"))
	Geometry.box(self, Vector3(0.36, 0.36, 0.04), Vector3(0, 0.9, 0.25), Color("5ab7ae"))
	for x: float in [-0.37, 0.37]:
		Geometry.box(self, Vector3(0.12, 0.7, 0.15), Vector3(x, 0.85, 0), Color("7d9a9f"))
	_head = Node3D.new()
	_head.add_to_group("robot_motion_joints")
	_head.position.y = 1.5
	add_child(_head)
	Geometry.box(_head, Vector3(0.55, 0.35, 0.4), Vector3.ZERO, Color("cad5cc"))
	Geometry.box(_head, Vector3(0.42, 0.15, 0.04), Vector3(0, 0, 0.23), Color("334f68"))
	for x: float in [-0.12, 0.12]:
		Geometry.box(_head, Vector3(0.06, 0.06, 0.02), Vector3(x, 0, 0.26), Color("7fdccb"))

func _limit_detail(node: Node) -> void:
	if node is GeometryInstance3D:
		node.visibility_range_end = 240.0
	for child: Node in node.get_children():
		_limit_detail(child)
