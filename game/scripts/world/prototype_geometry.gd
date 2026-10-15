@tool
class_name PrototypeGeometry
extends RefCounted

const Surfaces = preload("res://scripts/world/urban_materials.gd")
const CCTV = preload("res://scripts/world/security_camera.gd")

static func security_camera(parent: Node3D, at: Vector3, id: String, title: String, kind: int = 1, yaw: float = 0, moving: bool = false) -> Node3D:
	var sensor := Node3D.new()
	sensor.set_script(CCTV)
	sensor.set("entity_id", id)
	sensor.set("camera_name", title)
	sensor.set("camera_kind", kind)
	sensor.set("moving_mount", moving)
	sensor.position = at
	sensor.rotation = Vector3(0.12, yaw, 0)
	parent.add_child(sensor)
	if moving:
		box(sensor, Vector3(0.5, 0.25, 0.62), Vector3.ZERO, Color("c7d0cc"))
		box(sensor, Vector3(0.21, 0.15, 0.04), Vector3(0, 0, 0.33), Color("243a48"))
		box(sensor, Vector3(0.09, 0.17, 0.44), Vector3(0, -0.18, -0.12), Color("536e7c"))
	return sensor

# Keep repeated facade details in one draw submission per batch rather than
# creating a node for each window. See Godot's MultiMesh documentation.
static func boxes(parent: Node3D, size: Vector3, transforms: Array[Transform3D], color: Color, finish: int = 0) -> MultiMeshInstance3D:
	var shape := BoxMesh.new()
	shape.size = size
	return instances(parent, shape, transforms, color, 340, finish)

static func instances(parent: Node3D, shape: Mesh, transforms: Array[Transform3D], color: Color, max_distance: float = 340.0, finish: int = 0) -> MultiMeshInstance3D:
	var batch := MultiMesh.new()
	batch.transform_format = MultiMesh.TRANSFORM_3D
	batch.mesh = shape
	batch.instance_count = transforms.size()
	for index: int in range(transforms.size()):
		batch.set_instance_transform(index, transforms[index])
	var view := MultiMeshInstance3D.new()
	view.multimesh = batch
	view.material_override = material(color, finish)
	view.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	view.visibility_range_end = max_distance
	parent.add_child(view)
	return view

static func facade(parent: Node3D, width: float, depth: float, floors: int, base: float, glass: Color, doorway: bool = false) -> void:
	var windows: Array[Transform3D] = []
	var warm_windows: Array[Transform3D] = []
	var front_columns := maxi(2, int(width / 2.0))
	var side_columns := maxi(2, int(depth / 2.0))
	for floor_index: int in range(floors):
		var y: float = base + floor_index * 3.0 + 1.45
		for side: float in [-1.0, 1.0]:
			for column_index: int in range(front_columns):
				var x: float = (column_index + 0.5) * width / front_columns - width / 2.0
				if doorway and floor_index == 0 and side > 0 and absf(x) < 2.8:
					continue
				var pose := Transform3D(Basis.IDENTITY, Vector3(x, y, side * (depth / 2.0 + 0.045)))
				if (floor_index * 7 + column_index * 3 + int(side)) % 13 == 0:
					warm_windows.append(pose)
				else:
					windows.append(pose)
			for column_index: int in range(side_columns):
				var z: float = (column_index + 0.5) * depth / side_columns - depth / 2.0
				windows.append(Transform3D(Basis(Vector3.UP, PI / 2.0), Vector3(side * (width / 2.0 + 0.045), y, z)))
	boxes(parent, Vector3(1.75, 2.5, 0.065), windows, glass, 1)
	boxes(parent, Vector3(1.75, 2.5, 0.065), warm_windows, Color("8a8269"), 1)
	var bands: Array[Transform3D] = []
	for floor_index: int in range(floors + 1):
		if doorway and floor_index == 0: continue
		bands.append(Transform3D(Basis.IDENTITY, Vector3(0, base + floor_index * 3.0, 0)))
	boxes(parent, Vector3(width + 0.18, 0.1, depth + 0.18), bands, Color("374957"), 2)

static func material(color: Color, finish: int = 0) -> Material:
	return Surfaces.surface(color, finish)

static func mesh(parent: Node3D, shape: Mesh, at: Vector3, color: Color) -> MeshInstance3D:
	var view := MeshInstance3D.new()
	view.mesh = shape
	view.material_override = material(color)
	view.set_meta("static_batchable", true)
	parent.add_child(view)
	view.position = at
	return view

static func box(parent: Node3D, size: Vector3, at: Vector3, color: Color, solid: bool = false, layer: int = 1) -> MeshInstance3D:
	var shape := BoxMesh.new()
	shape.size = size
	var view: MeshInstance3D = mesh(parent, shape, at, color)
	view.material_override = material(color, Surfaces.box_finish(size, color))
	if solid:
		var body := StaticBody3D.new()
		body.collision_layer = layer
		body.collision_mask = 0
		parent.add_child(body)
		body.position = at
		var collision := CollisionShape3D.new()
		var bounds := BoxShape3D.new()
		bounds.size = size
		collision.shape = bounds
		body.add_child(collision)
	return view

static func cylinder(parent: Node3D, radius: float, height: float, at: Vector3, color: Color, solid: bool = false) -> MeshInstance3D:
	var shape := CylinderMesh.new()
	shape.top_radius = radius
	shape.bottom_radius = radius
	shape.height = height
	shape.radial_segments = 16
	shape.rings = 1
	var view: MeshInstance3D = mesh(parent, shape, at, color)
	if solid:
		var body := StaticBody3D.new()
		body.collision_layer = 3
		body.collision_mask = 0
		parent.add_child(body)
		body.position = at
		var collision := CollisionShape3D.new()
		var bounds := CylinderShape3D.new()
		bounds.radius = radius
		bounds.height = height
		collision.shape = bounds
		body.add_child(collision)
	return view

static func label(parent: Node3D, text: String, at: Vector3, color: Color = Color.WHITE, size: int = 40) -> Label3D:
	var result := Label3D.new()
	result.text = text
	result.font_size = size
	result.pixel_size = 0.0075
	result.modulate = color
	result.outline_size = 4
	result.billboard = BaseMaterial3D.BILLBOARD_ENABLED
	result.no_depth_test = false
	parent.add_child(result)
	result.position = at
	return result
