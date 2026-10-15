extends Node3D

const Geometry = preload("res://scripts/world/prototype_geometry.gd")
var opening := 1.0
var occupants: Dictionary = {}
var leaves: Array[Node3D] = []

func _ready() -> void:
	add_to_group("company_doors")
	add_to_group("dynamic_visuals")
	for side: float in [-1.0, 1.0]:
		var leaf := Node3D.new()
		add_child(leaf)
		Geometry.box(leaf, Vector3(1.8, 2.65, 0.10), Vector3(0, 1.33, 0), Color("5c8895"), true, 3)
		Geometry.box(leaf, Vector3(0.07, 2.65, 0.13), Vector3(-side * 0.85, 1.33, 0), Color("bbc9c5"))
		leaf.set_meta("side", side)
		leaves.append(leaf)
	var sensor := Area3D.new()
	sensor.collision_layer = 0
	sensor.collision_mask = 12
	var shape := CollisionShape3D.new()
	var sphere := SphereShape3D.new()
	sphere.radius = 4.8
	shape.shape = sphere
	shape.position.y = 1
	sensor.add_child(shape)
	add_child(sensor)
	sensor.body_entered.connect(func(body: Node3D) -> void: occupants[body.get_instance_id()] = true)
	sensor.body_exited.connect(func(body: Node3D) -> void: occupants.erase(body.get_instance_id()))
	_update_leaves()

func _physics_process(delta: float) -> void:
	opening = move_toward(opening, 1.0 if not occupants.is_empty() else 0.0, delta * 2.5)
	_update_leaves()

func _update_leaves() -> void:
	for leaf: Node3D in leaves:
		leaf.position.x = float(leaf.get_meta("side")) * lerpf(0.95, 2.9, opening)
