extends Node3D

const Geometry = preload("res://scripts/world/prototype_geometry.gd")
var mode := "plane"
var rotor: Node3D

func _ready() -> void:
	add_to_group("international_vehicles")
	add_to_group("dynamic_visuals")
	match mode:
		"ship":
			Geometry.box(self, Vector3(8, 2, 22), Vector3(0, 0, 0), Color("364c5a"))
			Geometry.box(self, Vector3(8.2, 0.25, 22.2), Vector3(0, 1.1, 0), Color("d4d8c8"))
			Geometry.box(self, Vector3(6, 2.2, 7), Vector3(0, 2.3, -4), Color("d0c4a1"))
			Geometry.box(self, Vector3(6.1, 0.8, 7.1), Vector3(0, 2.7, -4), Color("668f9e"))
			for side: float in [-1.0, 1.0]: Geometry.box(self, Vector3(0.1, 1.1, 18), Vector3(side * 3.9, 1.8, 0), Color("b2c2bf"))
		"plane":
			Geometry.box(self, Vector3(2.7, 2.5, 14), Vector3(0, 1.4, 0), Color("d3ded8"))
			Geometry.box(self, Vector3(17, 0.25, 3.4), Vector3(0, 0.9, -0.5), Color("73969f"))
			Geometry.box(self, Vector3(7, 0.2, 2.6), Vector3(0, 1.8, -6), Color("73969f"))
			Geometry.box(self, Vector3(0.3, 3, 3), Vector3(0, 3.1, -6), Color("597d8e"))
			Geometry.box(self, Vector3(2.8, 0.7, 1.5), Vector3(0, 1.9, 5.8), Color("6b9ca9"))
			for side: float in [-1.0, 1.0]:
				Geometry.cylinder(self, 0.55, 2.4, Vector3(side * 5, 0.25, 0), Color("435d6b")).rotation.x = PI / 2
				for z: float in [-3.0, -1.0, 1.0, 3.0]: Geometry.box(self, Vector3(0.05, 0.4, 0.6), Vector3(side * 1.37, 1.95, z), Color("6d9caa"))
		"helicopter":
			Geometry.box(self, Vector3(2.7, 2.3, 4.5), Vector3(0, 1.5, 0), Color("7c9aa4"))
			Geometry.box(self, Vector3(2.75, 0.9, 2), Vector3(0, 1.9, 1.35), Color("5e909f"))
			Geometry.box(self, Vector3(0.65, 0.65, 5), Vector3(0, 1.8, -4.5), Color("516d7b"))
			for side: float in [-1.0, 1.0]: Geometry.box(self, Vector3(0.12, 0.12, 5.5), Vector3(side * 1.5, 0.2, 0), Color("48626d"))
			rotor = Node3D.new()
			rotor.position.y = 3.3
			add_child(rotor)
			Geometry.box(rotor, Vector3(11, 0.12, 0.3), Vector3.ZERO, Color("394f5d"))
			Geometry.box(rotor, Vector3(0.3, 0.12, 11), Vector3.ZERO, Color("394f5d"))
	Geometry.label(self, "INTERNATIONAL " + mode.to_upper(), Vector3(0, 5.5, 0), Color("e2e8d4"), 23).visibility_range_end = 150

func _process(delta: float) -> void:
	if rotor != null and not WorldService.paused: rotor.rotation.y += delta * 18

func passenger_position() -> Vector3:
	return to_global(Vector3(0, 1.3, 4 if mode == "ship" else 0))
