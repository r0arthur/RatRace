@tool
extends "res://scripts/world/landmark_site.gd"

@export_enum("Tower", "Community") var development_kind := 0
@export var frame_floors := 11

func _build() -> void:
	add_to_group("construction_sites")
	Geometry.box(self, Vector3(footprint.x, 0.1, footprint.y), Vector3(0, 0.05, 0), Color("b3a488"))
	if development_kind == 0:
		add_to_group("city_buildings")
		add_to_group("construction_towers")
		roof_height = frame_floors * 3 + 2
		_frame(self, 20, 18, frame_floors)
		for y: float in [6.0, 12.0]:
			Geometry.box(self, Vector3(2.2, 0.25, 16), Vector3(12.3, y, 0), Color("ba9d6c"), true, 3)
			Geometry.box(self, Vector3(0.1, 0.8, 16), Vector3(13.3, y + 0.5, 0), Color("d2a25f"))
		var poles: Array[Transform3D] = []
		for z: float in [-7.0, 0.0, 7.0]:
			for x: float in [11.4, 13.3]:
				poles.append(Transform3D(Basis.IDENTITY, Vector3(x, 6, z)))
		Geometry.boxes(self, Vector3(0.12, 12.8, 0.12), poles, Color("8b9990"))
		Geometry.box(self, Vector3(20, 9, 0.16), Vector3(0, 5.5, -9), Color("709fa8"))
	else:
		add_to_group("developing_communities")
		Geometry.box(self, Vector3(7, 0.035, footprint.y), Vector3(0, 0.12, 0), Color("65726d"))
		Geometry.box(self, Vector3(footprint.x, 0.035, 7), Vector3(0, 0.12, 0), Color("65726d"))
		var index := 0
		for x: float in [-44.0, -20.0, 20.0, 44.0]:
			for z: float in [-21.0, 21.0]:
				var home := Node3D.new()
				home.position = Vector3(x, 0, z)
				home.add_to_group("construction_homes")
				home.set_meta("construction_stage", ["FOUNDATION", "FRAME", "WALLS"][index % 3])
				add_child(home)
				_frame(home, 13, 10, 0 if index % 3 == 0 else 1)
				if index % 3 == 2:
					Geometry.box(home, Vector3(13, 2.8, 0.3), Vector3(0, 1.55, -5), Color("b99579"), true, 3)
					for side: float in [-1.0, 1.0]:
						Geometry.box(home, Vector3(0.3, 2.8, 10), Vector3(side * 6.5, 1.55, 0), Color("b99579"), true, 3)
				index += 1
		Geometry.box(self, Vector3(1.8, 0.04, 32), Vector3(-8, 0.13, -8), Color("725e47"))
		Geometry.box(self, Vector3(0.5, 0.22, 26), Vector3(-8, 0.2, -8), Color("7babb0"))
	_fence()
	_materials()

func _frame(parent: Node3D, width: float, depth: float, floors: int) -> void:
	Geometry.box(parent, Vector3(width + 2, 0.35, depth + 2), Vector3(0, 0.2, 0), Color("a8ada6"), true, 3)
	var columns: Array[Transform3D] = []
	var slabs: Array[Transform3D] = []
	for floor_index: int in range(floors):
		var level: float = floor_index * 3 + 0.4
		slabs.append(Transform3D(Basis.IDENTITY, Vector3(0, level + 3, 0)))
		for x: float in [-width / 2, 0.0, width / 2]:
			for z: float in [-depth / 2, depth / 2]:
				columns.append(Transform3D(Basis.IDENTITY, Vector3(x, level + 1.5, z)))
	Geometry.boxes(parent, Vector3(0.4, 3, 0.4), columns, Color("9bacae")).visibility_range_end = 0
	Geometry.boxes(parent, Vector3(width + 1, 0.25, depth + 1), slabs, Color("b7b8ae")).visibility_range_end = 0
	if floors == 0:
		for x: float in [-width / 2, width / 2]:
			Geometry.box(parent, Vector3(0.16, 0.9, depth), Vector3(x, 0.6, 0), Color("a49a81"))

func _fence() -> void:
	for side: float in [-1.0, 1.0]:
		Geometry.box(self, Vector3(0.15, 1.3, footprint.y), Vector3(side * footprint.x / 2, 0.65, 0), Color("778c85"), true, 3)
		Geometry.box(self, Vector3(footprint.x / 2 - 4, 1.3, 0.15), Vector3(side * (footprint.x / 4 + 2), 0.65, footprint.y / 2), Color("778c85"), true, 3)
	Geometry.box(self, Vector3(footprint.x, 1.3, 0.15), Vector3(0, 0.65, -footprint.y / 2), Color("778c85"), true, 3)
	Geometry.label(self, "CONSTRUCTION / SITE ENTRANCE", Vector3(0, 2.2, footprint.y / 2), Color("e9c88b"), 19).visibility_range_end = 80

func _materials() -> void:
	var beams: Array[Transform3D] = []
	for index: int in range(6):
		beams.append(Transform3D(Basis.IDENTITY, Vector3(-footprint.x / 2 + 5, 0.25 + floorf(index / 2.0) * 0.22, footprint.y / 2 - 5 + (index % 2) * 0.4)))
	Geometry.boxes(self, Vector3(6, 0.2, 0.25), beams, Color("6a818d"))
	Geometry.box(self, Vector3(3, 1.4, 2.5), Vector3(footprint.x / 2 - 5, 0.7, footprint.y / 2 - 5), Color("ba996c"), true, 3)
