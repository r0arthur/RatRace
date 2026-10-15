@tool
extends Node3D

const Geometry = preload("res://scripts/world/prototype_geometry.gd")
const Industrial = preload("res://scripts/world/industrial_details.gd")
const Interior = preload("res://scripts/world/walkable_interior.gd")
@export var entity_id := "site-local"
@export var site_name := "Regional site"
@export_enum("Power", "Water", "Telecom", "Manufacturing", "Government", "Military", "Security", "Town", "Village", "Mall", "Market", "Fire", "OilGas", "Healthcare", "Waste", "Agriculture", "DataCentre", "Logistics", "Aviation", "Energy", "Mining", "Police") var site_kind := 0
@export var community := ""
@export var ot_sector := ""
@export var footprint := Vector2(26, 22)
@export_multiline var description := "Fictional local site."
var _selection: Node3D
var interiors: Array[WalkableInterior] = []

func _ready() -> void:
	add_to_group("regional_sites")
	Geometry.box(self, Vector3(footprint.x + 4, 0.12, footprint.y + 4), Vector3(0, 0.06, 0), Color("a4b2a9"))
	match site_kind:
		0: _power()
		1: _water()
		2: _telecom()
		3: _factory()
		4: _government()
		5: _military()
		6: _security()
		7, 8: _settlement()
		9: _mall()
		10: _market()
		11: _fire_station()
		12: _oil_gas()
		13: _healthcare()
		14: _waste()
		15: _agriculture()
		16: _data_centre()
		17: _logistics()
		18: _aviation()
		19: _energy()
		20: _mining()
		21: _police()
	if not ot_sector.is_empty() or site_kind in [0, 1, 2, 3]:
		_control_equipment()
	if site_kind == 6:
		add_to_group("security_offices")
	elif site_kind == 11:
		add_to_group("fire_stations")
	elif site_kind == 21:
		add_to_group("police_offices")
	var sign_label: Label3D = Geometry.label(self, site_name, Vector3(0, 8.5, footprint.y / 2 + 1), Color("ede4c5"), 28)
	sign_label.visibility_range_end = 220.0
	var category_label: Label3D = Geometry.label(self, information().category, Vector3(0, 7.4, footprint.y / 2 + 1), Color("92d2c4"), 21)
	category_label.visibility_range_end = 180.0
	_selection = Node3D.new()
	_selection.add_to_group("dynamic_visuals")
	add_child(_selection)
	for side: float in [-1.0, 1.0]:
		Geometry.box(_selection, Vector3(footprint.x + 5, 0.03, 0.2), Vector3(0, 0.15, side * (footprint.y / 2 + 2.5)), Color("69c2b0"))
		Geometry.box(_selection, Vector3(0.2, 0.03, footprint.y + 5), Vector3(side * (footprint.x / 2 + 2.5), 0.15, 0), Color("69c2b0"))
	_selection.visible = false
	_install_camera()
	for room: WalkableInterior in interiors:
		room.cover_upper_geometry()
	if not Engine.is_editor_hint():
		SceneCoordinator.selection_changed.connect(func(selected: String) -> void: _selection.visible = selected == entity_id)

func information() -> Dictionary:
	var category: String = ["ICS / Power", "ICS / Water", "ICS / Telecom", "Manufacturing", "Government", "Military", "Security services", "Country town", "Village", "Shopping mall", "Market", "Fire service", "Oil and gas", "Healthcare", "Waste management", "Agriculture", "Data centre", "Logistics", "Aviation", "Energy", "Mining", "Police service"][site_kind]
	if not ot_sector.is_empty():
		category = "OT / ICS / " + ot_sector
	return {"id": entity_id, "name": site_name, "category": category, "description": description, "community": community, "ot_sector": ot_sector, "status": "OPEN GROUND FLOOR" if not interiors.is_empty() else "LOCAL SITE", "record_kind": "site"}

func interaction_position() -> Vector3:
	return global_position + Vector3(0, 0, footprint.y / 2 + 3)

func _box(size: Vector3, at: Vector3, color: Color) -> void:
	if size.x >= 6 and size.z >= 6 and size.y >= 3.5:
		var kind := "Mall" if site_kind == 9 else ("Home" if site_kind == 8 or (site_kind == 7 and size.x == 8) else "Office")
		var h := minf(size.y, 4.5)
		var room := Interior.create(self, Vector3(size.x, h, size.z), at - Vector3.UP * size.y / 2, site_name, kind, "interior-" + entity_id + "-%d" % interiors.size(), entity_id, color)
		interiors.append(room)
		if size.y > h:
			Geometry.box(room.roof, Vector3(size.x, size.y - h, size.z), Vector3(0, h + (size.y - h) / 2, 0), color, true, 3)
	else:
		Geometry.box(self, size, at, color, true, 3)

func _power() -> void:
	_box(Vector3(12, 4.5, 7), Vector3(0, 2.25, 6), Color("8d9fa7"))
	for x: float in [-8.0, 0.0, 8.0]:
		_box(Vector3(4, 2.8, 5), Vector3(x, 1.4, -4), Color("677f88"))
		for z: float in [-5.0, -3.0]:
			Geometry.cylinder(self, 0.28, 3.8, Vector3(x, 4.5, z), Color("bdc7b7"))
		Geometry.box(self, Vector3(4.5, 0.2, 5.4), Vector3(x, 2.9, -4), Color("d1b378"))
	_fence()

func _water() -> void:
	_box(Vector3(10, 5, 8), Vector3(0, 2.5, 6), Color("8da6ad"))
	for x: float in [-6.5, 6.5]:
		Geometry.cylinder(self, 3.8, 2.1, Vector3(x, 1.05, -3), Color("99b6b6"), true)
		Geometry.cylinder(self, 3.45, 0.1, Vector3(x, 2.15, -3), Color("478f9e"))
	_fence()

func _telecom() -> void:
	_box(Vector3(12, 5, 9), Vector3(0, 2.5, 2), Color("8195a0"))
	for x: float in [-1.8, 1.8]:
		_box(Vector3(0.35, 28, 0.35), Vector3(x, 14, -3), Color("667f8c"))
	for y: float in [7.0, 14.0, 21.0, 27.0]:
		Geometry.box(self, Vector3(4.2, 0.28, 0.5), Vector3(0, y, -3), Color("a7b8b7"))
		Geometry.box(self, Vector3(1, 2.2, 0.5), Vector3(2.6, y, -3), Color("d7dcd0"))
	Geometry.cylinder(self, 0.13, 5, Vector3(0, 30, -3), Color("d3b777"))

func _factory() -> void:
	_box(Vector3(26, 7, 20), Vector3(0, 3.5, 0), Color("7b8f96"))
	for x: float in [-8.5, 0.0, 8.5]:
		var roof := PrismMesh.new()
		roof.size = Vector3(8.8, 2.4, 21)
		roof.left_to_right = 0.2
		Geometry.mesh(self, roof, Vector3(x, 8, 0), Color("4d6875"))
		if x != 0:
			Geometry.box(self, Vector3(5, 3.8, 0.12), Vector3(x, 1.9, 10.1), Color("3c5866"))
	for x: float in [-9.0, -5.0]:
		Geometry.cylinder(self, 0.7, 17, Vector3(x, 8.5, -7), Color("9e8873"))
	Geometry.box(self, Vector3(24, 1.1, 0.1), Vector3(0, 5.4, 10.15), Color("96b7bd"))
	for x: float in [-9.0, 9.0]:
		_box(Vector3(5, 2.8, 3), Vector3(x, 1.4, footprint.y / 2 + 1), Color("ba9868"))

func _government() -> void:
	_box(Vector3(18, 10, 12), Vector3(0, 5, 0), Color("b8b6a3"))
	Geometry.facade(interiors[0].roof, 18, 12, 3, 1, Color("668b9c"), true)
	Geometry.box(self, Vector3(20, 0.45, 14), Vector3(0, 10.3, 0), Color("bca878"))
	for x: float in [-6.0, -3.0, 3.0, 6.0]:
		_box(Vector3(0.5, 4, 0.5), Vector3(x, 2, 7.5), Color("d2d2bc"))
	Geometry.box(self, Vector3(16, 0.3, 3), Vector3(0, 4.2, 7.5), Color("7a8b8c"))
	Geometry.cylinder(self, 0.08, 8, Vector3(-10, 4, 8), Color("6b7d88"))
	Geometry.box(self, Vector3(2.4, 1.3, 0.04), Vector3(-8.8, 7, 8), Color("4e909d"))

func _military() -> void:
	for x: float in [-13.0, 13.0]:
		_box(Vector3(16, 5, 12), Vector3(x, 2.5, -7), Color("788674"))
		Geometry.box(self, Vector3(17, 0.35, 13), Vector3(x, 5.2, -7), Color("526657"))
	_box(Vector3(12, 5.5, 9), Vector3(0, 2.75, 10), Color("849487"))
	for x: float in [-23.0, 23.0]:
		_box(Vector3(4, 9, 4), Vector3(x, 4.5, -15), Color("677d78"))
		Geometry.box(self, Vector3(5, 0.35, 5), Vector3(x, 9.2, -15), Color("485f61"))
	_fence()

func _security() -> void:
	_box(Vector3(12, 5, 9), Vector3(0, 2.5, 0), Color("8fa7af"))
	Geometry.box(self, Vector3(12.4, 0.3, 9.4), Vector3(0, 5.1, 0), Color("3e657e"))
	Geometry.box(self, Vector3(10, 0.55, 0.1), Vector3(0, 3.5, 4.6), Color("487c9b"))

func _fence() -> void:
	for x: float in [-footprint.x / 2, footprint.x / 2]:
		_box(Vector3(0.16, 1.8, footprint.y), Vector3(x, 0.9, 0), Color("698280"))
	_box(Vector3(footprint.x, 1.8, 0.16), Vector3(0, 0.9, -footprint.y / 2), Color("698280"))
	for x: float in [-footprint.x / 3, footprint.x / 3]:
		_box(Vector3(footprint.x / 3, 1.8, 0.16), Vector3(x, 0.9, footprint.y / 2), Color("698280"))

func _settlement() -> void:
	add_to_group("settlements")
	for x: float in [-18.0, 18.0] if site_kind == 7 else [-12.0, 12.0]:
		for z: float in [-12.0, 12.0]:
			Geometry.box(self, Vector3(12, 0.06, 12), Vector3(x, 0.05, z), Color("889779"))
			_box(Vector3(8, 3.6, 7), Vector3(x, 1.8, z), Color("c5b798") if x < 0 else Color("aebdae"))
			var roof := PrismMesh.new()
			roof.size = Vector3(9, 2.5, 8)
			Geometry.mesh(self, roof, Vector3(x, 4.7, z), Color("a4745c"))
			Geometry.security_camera(self, Vector3(x + 3.3, 3, z + 3.8), "cctv-" + entity_id + "-home-%d-%d" % [int(x), int(z)], site_name + " Home CCTV")
			for offset: float in [-2.5, 2.5]:
				Geometry.box(self, Vector3(1.1, 1.2, 0.1), Vector3(x + offset, 2, z + 3.55), Color("85b7c0"))
	if site_kind == 7:
		_box(Vector3(10, 5, 12), Vector3(31, 2.5, 0), Color("c0b99e"))
		Geometry.box(self, Vector3(11, 0.35, 13), Vector3(31, 5.2, 0), Color("788b80"))
		Geometry.label(self, "TOWN MARKET", Vector3(31, 6.2, 6.8), Color("e4dfc3"), 23)

func _mall() -> void:
	_box(Vector3(26, 8, 20), Vector3(0, 4, 0), Color("adae9e"))
	Geometry.box(self, Vector3(27, 0.35, 21), Vector3(0, 8.2, 0), Color("537f87"))
	Geometry.box(self, Vector3(10, 3, 9), Vector3(0, 9.7, 0), Color("7bafbb"))
	Geometry.box(self, Vector3(10.7, 0.25, 9.7), Vector3(0, 11.3, 0), Color("d0c79e"))
	for x: float in [-9.0, -4.5, 0.0, 4.5, 9.0]:
		if x != 0:
			Geometry.box(self, Vector3(3.5, 3.2, 0.13), Vector3(x, 2.1, 10.1), Color("6b99a8"))
		Geometry.box(self, Vector3(4.1, 0.2, 2), Vector3(x, 3.8, 10.6), Color("bb8e6e"))
	Geometry.box(self, Vector3(24, 0.85, 0.1), Vector3(0, 6.4, 10.2), Color("5e949d"))
	Geometry.label(self, "FOOD / SHOPS / SERVICES", Vector3(0, 5, 10.4), Color("e6dcc2"), 23)

func _market() -> void:
	for x: float in [-8.0, 8.0]:
		for z: float in [-6.0, 6.0]:
			_box(Vector3(5.2, 1.0, 3.1), Vector3(x, 0.5, z), Color("a5845e"))
			for corner: float in [-2.6, 2.6]:
				Geometry.box(self, Vector3(0.12, 2.8, 0.12), Vector3(x + corner, 1.4, z), Color("6b817f"))
			Geometry.box(self, Vector3(6, 0.25, 4), Vector3(x, 2.9, z), Color("c38764") if x < 0 else Color("639887"))
			for basket: float in [-1.5, 0, 1.5]:
				Geometry.box(self, Vector3(1.1, 0.45, 1), Vector3(x + basket, 1.25, z), Color("bdb279") if z < 0 else Color("78955f"))

func _fire_station() -> void:
	_box(Vector3(18, 5.5, 13), Vector3(0, 2.75, 0), Color("b3937d"))
	Geometry.box(self, Vector3(19, 0.3, 14), Vector3(0, 5.6, 0), Color("964e46"))
	for x: float in [-5.5, 0.0, 5.5]:
		if x != 0:
			Geometry.box(self, Vector3(4.5, 3.7, 0.12), Vector3(x, 1.85, 6.58), Color("5b7380"))
		Geometry.box(self, Vector3(4.5, 0.3, 0.15), Vector3(x, 3.9, 6.65), Color("c25148"))
	_box(Vector3(4, 12, 4), Vector3(11, 6, -3), Color("a68574"))
	Geometry.box(self, Vector3(4.5, 0.3, 4.5), Vector3(11, 12.2, -3), Color("994f45"))
	Geometry.label(self, "FIRE / RESCUE", Vector3(0, 4.8, 6.7), Color("efe0bc"), 27)

func _control_equipment() -> void:
	add_to_group("ot_infrastructure")
	for z: float in [-4.0, 0.0, 4.0]:
		Industrial.cabinet(self, Vector3(footprint.x / 2 - 1.5, 0, z))
	Industrial.enrich(self, site_kind)
	Geometry.label(self, "OT CONTROL / SIMULATED", Vector3(footprint.x / 2 - 1.5, 3, 0), Color("a7d8bd"), 18).visibility_range_end = 60.0

func _oil_gas() -> void:
	for x: float in [-8.0, 0.0, 8.0]:
		Geometry.cylinder(self, 3.2, 5.5, Vector3(x, 2.75, -3), Color("b2b6a4"), true)
		Geometry.cylinder(self, 3.4, 0.22, Vector3(x, 5.6, -3), Color("7d939a"))
	_box(Vector3(13, 4.5, 7), Vector3(0, 2.25, 8), Color("8a9c9a"))
	Geometry.cylinder(self, 0.7, 18, Vector3(-12, 9, -6), Color("a2a89b"))
	Geometry.box(self, Vector3(26, 0.55, 0.55), Vector3(0, 2.5, -7), Color("b69e73"))

func _healthcare() -> void:
	_box(Vector3(23, 13, 15), Vector3(0, 6.5, 0), Color("b8c1b7"))
	Geometry.facade(interiors[0].roof, 23, 15, 4, 1, Color("77a5b2"), true)
	Geometry.box(self, Vector3(24, 0.3, 16), Vector3(0, 13.2, 0), Color("698b91"))
	Geometry.box(self, Vector3(6, 0.7, 6), Vector3(0, 13.7, 0), Color("9faaa0"))
	Geometry.box(self, Vector3(3.6, 1.0, 0.1), Vector3(0, 10.5, 7.7), Color("68ad9c"))

func _waste() -> void:
	_box(Vector3(15, 6, 11), Vector3(-5, 3, 0), Color("7c9290"))
	for z: float in [-6.0, 1.0, 8.0]:
		_box(Vector3(8, 3, 4.5), Vector3(8, 1.5, z), Color("a79d75"))
	Geometry.box(self, Vector3(16, 0.35, 12), Vector3(-5, 6.2, 0), Color("5d7f78"))

func _agriculture() -> void:
	for x: float in [-10.0, 10.0]:
		_box(Vector3(12, 4, 19), Vector3(x, 2, -1), Color("78aa9f"))
		var roof := PrismMesh.new()
		roof.size = Vector3(13, 3, 20)
		Geometry.mesh(self, roof, Vector3(x, 5.4, -1), Color("93b9b0"))
	for x: float in [-16.0, -8.0, 0.0, 8.0, 16.0]:
		Geometry.box(self, Vector3(3.5, 0.28, 7), Vector3(x, 0.15, 13), Color("6e9257"))
	Geometry.box(self, Vector3(38, 0.2, 0.2), Vector3(0, 0.6, 9), Color("7c9d9b"))

func _data_centre() -> void:
	_box(Vector3(18, 7, 14), Vector3(0, 3.5, 0), Color("718a9a"))
	Geometry.box(self, Vector3(19, 0.35, 15), Vector3(0, 7.2, 0), Color("9baea9"))
	for x: float in [-5.0, 0.0, 5.0]:
		Geometry.box(self, Vector3(3.3, 1.8, 4), Vector3(x, 8.2, 0), Color("5b7484"))
	Geometry.box(self, Vector3(11, 1.4, 0.1), Vector3(0, 3.8, 7.1), Color("8fb8bc"))

func _logistics() -> void:
	_box(Vector3(17, 6, 13), Vector3(-5, 3, -2), Color("8498a3"))
	for z: float in [-7.0, 0.0, 7.0]:
		_box(Vector3(6, 3, 5), Vector3(9, 1.5, z), Color("ab805e"))
	Geometry.box(self, Vector3(18, 0.3, 14), Vector3(-5, 6.2, -2), Color("5b7989"))

func _aviation() -> void:
	Geometry.box(self, Vector3(12, 0.08, 75), Vector3(5, 0.1, 0), Color("43555f"))
	var markings: Array[Transform3D] = []
	for z: int in range(-33, 34, 7):
		markings.append(Transform3D(Basis.IDENTITY, Vector3(5, 0.15, z)))
	Geometry.boxes(self, Vector3(0.4, 0.02, 3.5), markings, Color("d8dcc6"))
	_box(Vector3(12, 7, 17), Vector3(-17, 3.5, 9), Color("99b1b1"))
	_box(Vector3(6, 22, 6), Vector3(-18, 11, -17), Color("92a5a9"))
	Geometry.box(self, Vector3(9, 4, 9), Vector3(-18, 23, -17), Color("73a0ae"))
	Geometry.box(self, Vector3(9.6, 0.4, 9.6), Vector3(-18, 25.2, -17), Color("556f7c"))

func _energy() -> void:
	_box(Vector3(14, 5, 10), Vector3(0, 2.5, 5), Color("889c9d"))
	for x: float in [-8.0, 8.0]:
		Geometry.cylinder(self, 0.22, 23, Vector3(x, 11.5, -4), Color("bcc7bb"))
		Geometry.box(self, Vector3(3.5, 1.8, 2), Vector3(x, 23, -4), Color("d0d2bf"))
		Geometry.box(self, Vector3(15, 0.45, 0.25), Vector3(x, 23, -2.9), Color("d0d2bf"))
		Geometry.box(self, Vector3(0.45, 15, 0.25), Vector3(x, 23, -2.9), Color("d0d2bf"))

func _mining() -> void:
	_box(Vector3(13, 6, 12), Vector3(4, 3, 2), Color("9c907b"))
	for x: float in [-10.0, -3.0]:
		var ore := SphereMesh.new()
		ore.radius = 3.5
		ore.height = 4.8
		ore.radial_segments = 9
		ore.rings = 5
		Geometry.mesh(self, ore, Vector3(x, 1.3, -4), Color("8a8777"))
	Geometry.box(self, Vector3(20, 0.5, 1.5), Vector3(0, 3.3, 7), Color("667e88"))
	for x: float in [-8.0, 8.0]:
		Geometry.box(self, Vector3(0.4, 3, 0.4), Vector3(x, 1.5, 7), Color("728a8c"))

func _police() -> void:
	_box(Vector3(16, 6, 12), Vector3(0, 3, 0), Color("b2bdbe"))
	Geometry.box(self, Vector3(17, 0.4, 13), Vector3(0, 6.2, 0), Color("44677e"))
	Geometry.box(self, Vector3(13, 0.8, 0.12), Vector3(0, 4.5, 6.15), Color("416e8d"))
	for x: float in [-5.0, 5.0]:
		Geometry.box(self, Vector3(3, 2, 0.1), Vector3(x, 2.5, 6.1), Color("76a2b0"))
	Geometry.label(self, "POLICE", Vector3(0, 5.3, 6.25), Color("e4e9d0"), 31)

func _install_camera() -> void:
	if site_kind == 8:
		return # Each village house already has an entrance camera.
	var mounts: Array[Vector3] = [Vector3(5.5,3.8,9.7), Vector3(4.5,4.2,10.2), Vector3(5.5,4.2,6.7), Vector3(11.5,5.5,10.2), Vector3(8.3,5,6.2), Vector3(5.5,4.7,14.7), Vector3(5.5,4.2,4.7), Vector3(35,4.7,6.2), Vector3(15.5,3,15.7), Vector3(11.5,5.5,10.2), Vector3(10.5,2.7,8.2), Vector3(8.2,4.8,6.7), Vector3(5.7,3.8,11.7), Vector3(10.8,6,7.7), Vector3(2.2,5,5.7), Vector3(15.5,3.5,8.7), Vector3(8.4,5.5,7.2), Vector3(2.8,5.2,4.7), Vector3(-11.5,5.2,17.7), Vector3(6.2,4.2,10.2), Vector3(9.8,5,8.2), Vector3(7.4,5.2,6.2)]
	Geometry.security_camera(self, mounts[site_kind], "cctv-" + entity_id, site_name + " CCTV")
