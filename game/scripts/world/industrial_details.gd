@tool
extends RefCounted

const Geometry = preload("res://scripts/world/prototype_geometry.gd")

static func cabinet(parent: Node3D, at: Vector3) -> void:
	var kit := Node3D.new()
	kit.position = at
	kit.add_to_group("industrial_detail_kits")
	parent.add_child(kit)
	Geometry.box(kit, Vector3(1.3, 2.3, 1.1), Vector3(0, 1.15, 0), Color("8a9694"), true, 3)
	Geometry.box(kit, Vector3(1.12, 2.05, 0.05), Vector3(0, 1.16, 0.58), Color("aab5af")).material_override = Geometry.material(Color("aab5af"), 2)
	Geometry.box(kit, Vector3(0.52, 0.36, 0.05), Vector3(0, 1.65, 0.62), Color("29404b"))
	Geometry.box(kit, Vector3(0.41, 0.24, 0.025), Vector3(0, 1.65, 0.66), Color("67968d"))
	Geometry.box(kit, Vector3(0.045, 0.3, 0.08), Vector3(0.45, 1.03, 0.64), Color("455b60"))
	var vents: Array[Transform3D] = []
	for index: int in range(6):
		vents.append(Transform3D(Basis.IDENTITY, Vector3(0, 0.4 + index * 0.075, 0.63)))
	Geometry.boxes(kit, Vector3(0.65, 0.025, 0.025), vents, Color("536368"), 2).visibility_range_end = 85
	for y: float in [0.45, 1.8]:
		Geometry.cylinder(kit, 0.035, 0.2, Vector3(-0.57, y, 0.62), Color("61767b"))
	Geometry.box(kit, Vector3(0.2, 0.13, 0.03), Vector3(-0.36, 1.03, 0.65), Color("c7ad65"))
	Geometry.label(kit, "LOCAL HMI", Vector3(0, 2.55, 0.6), Color("c3d6cc"), 16).visibility_range_end = 25

static func enrich(parent: Node3D, kind: int) -> void:
	if kind == 0:
		var fins: Array[Transform3D] = []
		for x: float in [-8.0, 0.0, 8.0]:
			for index: int in range(9):
				fins.append(Transform3D(Basis.IDENTITY, Vector3(x - 1.5 + index * 0.375, 1.45, -1.35)))
		Geometry.boxes(parent, Vector3(0.12, 2.1, 0.3), fins, Color("536d71"), 2)
	elif kind == 1:
		pipe(parent, Vector3(-6.5, 0.75, -7.3), Vector3(6.5, 0.75, -7.3), 0.16)
		for x: float in [-6.5, 6.5]:
			pipe(parent, Vector3(x, 0.75, -7.3), Vector3(x, 0.75, -5.9), 0.16)
			_rail(parent, Vector3(x, 2.9, -3), 3.95)
			pump(parent, Vector3(x, 0.2, -8.8))
	elif kind == 12:
		pipe(parent, Vector3(-9, 1.4, -7.2), Vector3(9, 1.4, -7.2), 0.19)
		for x: float in [-8.0, 0.0, 8.0]:
			pipe(parent, Vector3(x, 1.4, -7.2), Vector3(x, 1.4, -5.5), 0.16)
			valve(parent, Vector3(x, 1.7, -7.3))
	elif kind == 3 and not parent.is_in_group("automotive_plants"):
		for x: float in [-7.0, 7.0]:
			Geometry.box(parent, Vector3(3, 1.1, 2.2), Vector3(x, 9.5, -3), Color("788683"))
			var fan := CylinderMesh.new()
			fan.top_radius = 0.65
			fan.bottom_radius = 0.65
			fan.height = 0.08
			fan.radial_segments = 16
			Geometry.mesh(parent, fan, Vector3(x, 10.1, -3), Color("405459"))

static func enrich_water_core(parent: Node3D) -> void:
	pipe(parent, Vector3(-5.2, 0.75, -6.9), Vector3(-1.8, 0.75, -6.9), 0.1)
	pump(parent, Vector3(-3.5, 0.15, -7.1))
	valve(parent, Vector3(-3.5, 1.05, -6.9))

static func pipe(parent: Node3D, begin: Vector3, end: Vector3, radius: float) -> void:
	var cylinder := CylinderMesh.new()
	cylinder.top_radius = radius
	cylinder.bottom_radius = radius
	cylinder.height = begin.distance_to(end)
	cylinder.radial_segments = 16
	cylinder.rings = 1
	var view: MeshInstance3D = Geometry.mesh(parent, cylinder, (begin + end) / 2, Color("798f91"))
	view.quaternion = Quaternion(Vector3.UP, (end - begin).normalized())
	view.material_override = Geometry.material(Color("798f91"), 2)

static func pump(parent: Node3D, at: Vector3) -> void:
	Geometry.box(parent, Vector3(1.7, 0.18, 1.0), at, Color("697d7a"))
	pipe(parent, at + Vector3(-0.5, 0.48, 0), at + Vector3(0.5, 0.48, 0), 0.3)
	Geometry.box(parent, Vector3(0.5, 0.38, 0.55), at + Vector3(0.65, 0.36, 0), Color("4c7180"))

static func valve(parent: Node3D, at: Vector3) -> void:
	var ring := TorusMesh.new()
	ring.inner_radius = 0.19
	ring.outer_radius = 0.24
	ring.rings = 16
	ring.ring_segments = 5
	var wheel: MeshInstance3D = Geometry.mesh(parent, ring, at, Color("ab6e52"))
	wheel.rotation.x = PI / 2
	wheel.visibility_range_end = 90
	Geometry.box(parent, Vector3(0.04, 0.4, 0.04), at, Color("ab6e52"))
	Geometry.box(parent, Vector3(0.4, 0.04, 0.04), at, Color("ab6e52"))

static func _rail(parent: Node3D, at: Vector3, radius: float) -> void:
	var ring := TorusMesh.new()
	ring.inner_radius = radius - 0.035
	ring.outer_radius = radius
	ring.rings = 32
	ring.ring_segments = 4
	Geometry.mesh(parent, ring, at, Color("647c82"))
	for index: int in range(8):
		var angle: float = index * TAU / 8
		Geometry.cylinder(parent, 0.035, 0.8, at + Vector3(cos(angle) * radius, -0.4, sin(angle) * radius), Color("647c82"))
