@tool
extends "res://scripts/world/landmark_site.gd"

var practice_phase := 0.0
var _ball: MeshInstance3D

func _build() -> void:
	add_to_group("stadiums")
	Geometry.box(self, Vector3(132, 0.12, 110), Vector3(0, 0.06, 0), Color("a0ada7"), true, 3)
	Geometry.box(self, Vector3(108, 0.04, 76), Vector3(0, 0.15, 0), Color("ad7868"))
	Geometry.box(self, Vector3(80, 0.04, 48), Vector3(0, 0.19, 0), Color("5d926c"))
	var seats: Array[Transform3D] = []
	var alternate: Array[Transform3D] = []
	for row: int in range(6):
		var height: float = 1 + row * 0.65
		for side: float in [-1.0, 1.0]:
			var x: float = side * (53 + row * 1.5)
			Geometry.box(self, Vector3(1.5, height, 82), Vector3(x, height / 2, 0), Color("879c9f"), true, 3)
			for z: int in range(-38, 39, 2):
				seats.append(Transform3D(Basis.IDENTITY, Vector3(x, height + 0.23, z)))
			for stand_x: float in [-27.0, 27.0]:
				var stand_z: float = side * (43 + row * 1.5)
				Geometry.box(self, Vector3(38, height, 1.5), Vector3(stand_x, height / 2, stand_z), Color("879c9f"), true, 3)
				for offset: int in range(-17, 18, 2):
					alternate.append(Transform3D(Basis.IDENTITY, Vector3(stand_x + offset, height + 0.23, stand_z)))
	Geometry.boxes(self, Vector3(1.1, 0.35, 0.9), seats, Color("477d98"))
	Geometry.boxes(self, Vector3(1.1, 0.35, 0.9), alternate, Color("d0aa70"))
	for side: float in [-1.0, 1.0]:
		_line(Vector3(80, 0.025, 0.12), Vector3(0, 0.225, side * 24))
		_line(Vector3(0.12, 0.025, 48), Vector3(side * 40, 0.225, 0))
		_line(Vector3(0.12, 0.025, 22), Vector3(side * 28, 0.225, 0))
		for goal_side: float in [-1.0, 1.0]:
			_line(Vector3(12, 0.025, 0.12), Vector3(side * 34, 0.225, goal_side * 11))
			Geometry.box(self, Vector3(0.14, 2.5, 0.14), Vector3(side * 40, 1.4, goal_side * 3.5), Color("e4e5d7"))
		Geometry.box(self, Vector3(0.14, 0.14, 7.1), Vector3(side * 40, 2.65, 0), Color("e4e5d7"))
	_line(Vector3(0.12, 0.025, 48), Vector3(0, 0.225, 0))
	var circle := TorusMesh.new()
	circle.inner_radius = 7.9
	circle.outer_radius = 8.05
	circle.rings = 32
	circle.ring_segments = 4
	Geometry.mesh(self, circle, Vector3(0, 0.23, 0), Color("e4e5d7"))
	for x: float in [-65.0, 65.0]:
		for z: float in [-51.0, 51.0]:
			Geometry.cylinder(self, 0.22, 24, Vector3(x, 12, z), Color("65818b"), true)
			Geometry.box(self, Vector3(5, 1.6, 0.35), Vector3(x, 24, z), Color("d5ded4"))
	Geometry.box(self, Vector3(24, 5, 0.7), Vector3(0, 12, -52), Color("2b495a"))
	for x: float in [-9.0, 9.0]:
		Geometry.box(self, Vector3(0.35, 10, 0.35), Vector3(x, 5, -52), Color("65818b"))
	Geometry.label(self, "HARBOR ARENA\nHOME 0 : 0 AWAY", Vector3(0, 12, -51.5), Color("abe3cb"), 32).visibility_range_end = 200
	var entry := Node3D.new()
	entry.position = Vector3(0, 0.04, 57)
	entry.rotation.x = atan2(0.12, 4)
	add_child(entry)
	Geometry.box(entry, Vector3(8, 0.05, 4), Vector3.ZERO, Color("a0ada7"), true, 3)
	for x: float in [-21.0, 21.0]:
		Geometry.box(self, Vector3(10, 3, 6), Vector3(x, 1.5, 53), Color("aebdb6"), true, 3)
		Geometry.box(self, Vector3(11, 0.3, 7), Vector3(x, 3.1, 53), Color("527988"))
		Geometry.label(self, "TICKETS / CONCOURSE", Vector3(x, 3.9, 56), Color("eadbb8"), 18).visibility_range_end = 65
	var ball_mesh := SphereMesh.new()
	ball_mesh.radius = 0.28
	ball_mesh.height = 0.56
	ball_mesh.radial_segments = 12
	ball_mesh.rings = 6
	_ball = Geometry.mesh(self, ball_mesh, Vector3(0, 0.48, 0), Color("e4e5d7"))
	_ball.add_to_group("practice_balls")
	set_physics_process(not Engine.is_editor_hint())
	if not Engine.is_editor_hint():
		WorldService.world_loaded.connect(reset_practice)

func _line(size: Vector3, at: Vector3) -> void:
	Geometry.box(self, size, at, Color("e4e5d7"))

func _physics_process(delta: float) -> void:
	if WorldService.paused:
		return
	practice_phase += delta
	_ball.position = Vector3(sin(practice_phase * 0.4) * 17, 0.48, sin(practice_phase * 0.8) * 8)
	_ball.rotation.z = practice_phase

func reset_practice() -> void:
	practice_phase = 0
	_ball.position = Vector3(0, 0.48, 0)
	_ball.rotation = Vector3.ZERO
