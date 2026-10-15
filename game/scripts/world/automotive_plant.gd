@tool
extends "res://scripts/world/regional_site.gd"

var conveyor_phase := 0.0
var _carriers: Array[Node3D] = []

func information() -> Dictionary:
	var record: Dictionary = super.information()
	record.status = "ASSEMBLY DEMO"
	return record

func _factory() -> void:
	add_to_group("automotive_plants")
	# Open assembly hall: solid rear and side walls, accessible front doorway,
	# roof strips and a clear central pedestrian aisle between two conveyors.
	_box(Vector3(44, 8, 0.5), Vector3(0, 4, -18), Color("81969c"))
	for x: float in [-22.0, 22.0]:
		_box(Vector3(0.5, 8, 36), Vector3(x, 4, 0), Color("81969c"))
		Geometry.box(self, Vector3(8, 0.4, 37), Vector3(x * 0.82, 8.1, 0), Color("527782"))
		_box(Vector3(16, 5, 0.4), Vector3(x * 0.64, 2.5, 18), Color("8eaaa9"))
	Geometry.box(self, Vector3(44, 0.5, 6), Vector3(0, 8.1, -15), Color("527782"))
	Geometry.box(self, Vector3(45, 1.1, 0.7), Vector3(0, 7.3, 18), Color("426879"))
	Geometry.label(self, "ROBOT ASSEMBLY / VEHICLE PLANT", Vector3(0, 6.6, 18.6), Color("e6dbb7"), 27).visibility_range_end = 180
	for x: float in [-7.0, 7.0]:
		_box(Vector3(3, 0.6, 27), Vector3(x, 0.35, 0), Color("536c78"))
		var rollers: Array[Transform3D] = []
		for z: int in range(-12, 13, 2):
			rollers.append(Transform3D(Basis.IDENTITY, Vector3(x, 0.69, z)))
		Geometry.boxes(self, Vector3(2.9, 0.15, 0.22), rollers, Color("a4b5b3"))
		for index: int in range(3):
			var carrier := Node3D.new()
			carrier.position = Vector3(x, 0, index * 8 - 12)
			carrier.add_to_group("assembly_car_bodies")
			add_child(carrier)
			_car_body(carrier, Color("b78067") if x < 0 else Color("72aba9"))
			_carriers.append(carrier)
	for x: float in [-17.0, 17.0]:
		var finished := Node3D.new()
		finished.position = Vector3(x, -0.55, 24)
		add_child(finished)
		_car_body(finished, Color("769cae"))
	Geometry.box(self, Vector3(3, 0.03, 34), Vector3(0, 0.17, 0), Color("c9b87b"))
	if not Engine.is_editor_hint():
		WorldService.world_loaded.connect(reset_line)
	set_physics_process(not Engine.is_editor_hint())

func _install_camera() -> void:
	Geometry.security_camera(self, Vector3(20.5, 6, 18.5), "cctv-" + entity_id, site_name + " Assembly CCTV")

func _physics_process(delta: float) -> void:
	if WorldService.paused:
		return
	conveyor_phase = fmod(conveyor_phase + delta * 1.8, 24.0)
	_update_line()

func reset_line() -> void:
	conveyor_phase = 0
	_update_line()

func _update_line() -> void:
	for index: int in range(_carriers.size()):
		_carriers[index].position.z = fmod(conveyor_phase + (index % 3) * 8, 24) - 12

func _car_body(parent: Node3D, paint: Color) -> void:
	Geometry.box(parent, Vector3(1.8, 0.65, 3.6), Vector3(0, 1.18, 0), paint)
	Geometry.box(parent, Vector3(1.55, 0.65, 1.9), Vector3(0, 1.8, -0.2), Color("668f9b"))
	Geometry.box(parent, Vector3(1.65, 0.12, 2.0), Vector3(0, 2.18, -0.2), paint)
	for x: float in [-0.88, 0.88]:
		for z: float in [-1.1, 1.1]:
			Geometry.box(parent, Vector3(0.2, 0.42, 0.55), Vector3(x, 0.98, z), Color("304855"))
	for detail: Node in parent.get_children():
		if detail is GeometryInstance3D:
			detail.visibility_range_end = 240.0
