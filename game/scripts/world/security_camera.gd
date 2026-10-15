@tool
extends Node3D

@export var entity_id := "cctv-local"
@export var camera_name := "Local CCTV"
@export_enum("Street", "Building", "Train") var camera_kind := 0
@export var moving_mount := false

func _ready() -> void:
	add_to_group("surveillance_cameras")
	add_to_group(["street_cameras", "building_cameras", "train_cameras"][camera_kind])
	var body := StaticBody3D.new()
	body.collision_layer = 2
	body.collision_mask = 0
	var collider := CollisionShape3D.new()
	var shape := BoxShape3D.new()
	shape.size = Vector3(0.5, 0.3, 0.65)
	collider.shape = shape
	body.add_child(collider)
	add_child(body)

func information() -> Dictionary:
	var mount: String = ["Street approach", "Building entrance", "Train carriage"][camera_kind]
	return {"id": entity_id, "name": camera_name, "category": "CCTV / " + mount, "status": "INSTALLED", "description": "Local simulated security camera. Coverage: " + mount.to_lower() + ". Inspectable camera placement; recording and remote feeds are not configured.", "record_kind": "camera"}

func interaction_position() -> Vector3:
	return global_position - Vector3(0, 3, 0)
