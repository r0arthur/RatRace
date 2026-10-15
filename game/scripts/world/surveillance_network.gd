@tool
extends Node3D

const Geometry = preload("res://scripts/world/prototype_geometry.gd")
const Layout = preload("res://scripts/world/city_layout.gd")

func _ready() -> void:
	for city: int in range(Layout.CITY_CENTERS.size()):
		for road_x: float in [-42.0, 42.0]:
			for z: float in [-64.0, -24.0, 16.0, 56.0, 94.0]:
				var at: Vector3 = Layout.CITY_CENTERS[city] + Vector3(road_x + 8, 4.4, z)
				Geometry.security_camera(self, at, "cctv-street-%d-%d-%d" % [city, int(road_x), int(z)], Layout.CITY_NAMES[city] + " Street CCTV", 0, -PI / 2)
	for settlement: Node3D in get_tree().get_nodes_in_group("settlements"):
		var offsets: Array[Vector3] = [Vector3(8, 4.4, -20), Vector3(8, 4.4, 20)]
		var yaw := -PI / 2
		if settlement.get("site_kind") == 8:
			var side := 1.0 if settlement.position.x < 0 else -1.0
			offsets = [Vector3(side * 12, 4.4, 6), Vector3(side * 34, 4.4, 6)]
			yaw = PI
		for index: int in range(offsets.size()):
			Geometry.security_camera(self, settlement.global_position + offsets[index], "cctv-street-%s-%d" % [settlement.get("entity_id"), index], settlement.get("site_name") + " Street CCTV", 0, yaw)
	for site: Node3D in get_tree().get_nodes_in_group("developing_communities"):
		for z: float in [-30.0, 30.0]:
			Geometry.security_camera(self, site.global_position + Vector3(6, 4.4, z), "cctv-street-%s-%d" % [site.get("entity_id"), int(z)], site.get("community") + " Street CCTV", 0, -PI / 2)
	call_deferred("_batch_hardware")

func _batch_hardware() -> void:
	# All static hardware shares a few draw calls, even with cameras on every
	# city building. Train cameras keep local meshes so they follow their cars.
	var bodies: Array[Transform3D] = []
	var lenses: Array[Transform3D] = []
	var brackets: Array[Transform3D] = []
	var poles: Array[Transform3D] = []
	for sensor: Node3D in get_tree().get_nodes_in_group("surveillance_cameras"):
		if sensor.get("moving_mount"):
			continue
		var pose: Transform3D = global_transform.affine_inverse() * sensor.global_transform
		bodies.append(pose)
		lenses.append(pose.translated_local(Vector3(0, 0, 0.33)))
		brackets.append(pose.translated_local(Vector3(0, -0.18, -0.12)))
		if sensor.get("camera_kind") == 0:
			poles.append(Transform3D(Basis.IDENTITY, pose.origin - Vector3(0, 2.2, 0)))
	_hardware(Vector3(0.5, 0.25, 0.62), bodies, Color("c7d0cc"))
	_hardware(Vector3(0.21, 0.15, 0.04), lenses, Color("243a48"))
	_hardware(Vector3(0.09, 0.17, 0.44), brackets, Color("536e7c"))
	_hardware(Vector3(0.13, 4.4, 0.13), poles, Color("536e7c"))

func _hardware(size: Vector3, poses: Array[Transform3D], color: Color) -> void:
	var mesh := BoxMesh.new()
	mesh.size = size
	Geometry.instances(self, mesh, poses, color, 0)
