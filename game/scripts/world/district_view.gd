@tool
extends Node3D

const Geometry = preload("res://scripts/world/prototype_geometry.gd")
const Layout = preload("res://scripts/world/city_layout.gd")
const Building = preload("res://scenes/world/CityBuilding.tscn")
const ASPHALT := Color("303c47")
const PAVEMENT := Color("b8bfc0")
const METAL := Color("324755")

func _ready() -> void:
	var streets := Node3D.new()
	streets.name = "Streets"
	add_child(streets)
	Geometry.box(streets, Vector3(224, 0.6, 224), Vector3(0, -0.3, 0), Color("8b9892"), true)
	for x: float in Layout.ROAD_X:
		if x == 0.0:
			# Civic square terminates the boulevard; no road through City Office.
			_avenue(streets, x, -8, 106)
			_avenue(streets, x, -106, -30)
		else:
			_avenue(streets, x, -106, 106)
	for z: float in Layout.ROAD_Z:
		Geometry.box(streets, Vector3(212, 0.04, 8), Vector3(0, 0.025, z), ASPHALT)
		for side: float in [-1.0, 1.0]:
			Geometry.box(streets, Vector3(212, 0.08, 2), Vector3(0, 0.045, z + side * 5.2), PAVEMENT)
		var lines: Array[Transform3D] = []
		for x: int in range(-102, 103, 5):
			if _near_avenue(x, 8):
				continue
			lines.append(Transform3D(Basis.IDENTITY, Vector3(x, 0.07, z)))
		Geometry.boxes(streets, Vector3(2.6, 0.02, 0.13), lines, Color("e5cc91"))
		for x: float in Layout.ROAD_X:
			_crossing(streets, Vector3(x, 0, z))
	_build_city()
	_build_plazas()
	_build_street_furniture()
	_build_boundaries()

func _avenue(parent: Node3D, x: float, start: float, end: float) -> void:
	var length: float = end - start
	var center: float = (start + end) / 2.0
	Geometry.box(parent, Vector3(10, 0.04, length), Vector3(x, 0.02, center), ASPHALT)
	for side: float in [-1.0, 1.0]:
		Geometry.box(parent, Vector3(2.4, 0.08, length), Vector3(x + side * 6.4, 0.045, center), PAVEMENT)
	var lines: Array[Transform3D] = []
	for z: int in range(int(start) + 3, int(end), 5):
		var junction := false
		for road_z: float in Layout.ROAD_Z:
			if absf(z - road_z) < 7:
				junction = true
		if not junction:
			for offset: float in [-0.18, 0.18]:
				lines.append(Transform3D(Basis.IDENTITY, Vector3(x + offset, 0.055, z)))
	Geometry.boxes(parent, Vector3(0.1, 0.02, 2.6), lines, Color("e5cc91"))

func _near_avenue(x: float, distance: float) -> bool:
	for road_x: float in Layout.ROAD_X:
		if absf(x - road_x) < distance:
			return true
	return false

func _crossing(parent: Node3D, center: Vector3) -> void:
	# Clear the continuous pavement strips where the two roads intersect.
	Geometry.box(parent, Vector3(10, 0.02, 12.4), center + Vector3(0, 0.105, 0), ASPHALT)
	Geometry.box(parent, Vector3(15, 0.02, 8), center + Vector3(0, 0.105, 0), ASPHALT)
	var stripes: Array[Transform3D] = []
	for index: int in range(6):
		for side: float in [-1.0, 1.0]:
			stripes.append(Transform3D(Basis.IDENTITY, center + Vector3(-3.7 + index * 1.45, 0.125, side * 6.7)))
	Geometry.boxes(parent, Vector3(0.65, 0.02, 2.2), stripes, Color("e6e6dc"))

func _build_city() -> void:
	var city := Node3D.new()
	city.name = "Skyline"
	add_child(city)
	var index := 0
	for spec: Vector4 in Layout.BUILDINGS:
		var tower: Node3D = Building.instantiate()
		tower.name = "Tower%02d" % (index + 1)
		tower.position = Vector3(spec.x, 0, spec.y)
		tower.set("floors", int(spec.z))
		tower.set("facade_style", int(spec.w))
		tower.set("automation_lobby", index == 1)
		tower.set("footprint", Vector2(10, 16) if absf(spec.x) > 90 else Vector2(17 + (index % 3), 16))
		if index == 8:
			tower.set("tower_name", "MERIDIAN")
		elif index == 9:
			tower.set("tower_name", "CENTRAL EXCHANGE")
		city.add_child(tower)
		index += 1

func _build_plazas() -> void:
	var plaza := Node3D.new()
	plaza.name = "PublicSpaces"
	add_child(plaza)
	Geometry.box(plaza, Vector3(27, 0.08, 31), Vector3(22, 0.05, 54), Color("c9ccc3"))
	Geometry.box(plaza, Vector3(19, 0.06, 21), Vector3(22, 0.11, 54), Color("789183"))
	for offset: float in [-6.5, 6.5]:
		Geometry.box(plaza, Vector3(25, 0.04, 2), Vector3(22, 0.16, 54 + offset), PAVEMENT)
	Geometry.box(plaza, Vector3(2, 0.04, 29), Vector3(22, 0.16, 54), PAVEMENT)
	Geometry.box(plaza, Vector3(7, 0.55, 7), Vector3(22, 0.35, 54), Color("d2d2c2"), true)
	Geometry.box(plaza, Vector3(6.3, 0.05, 6.3), Vector3(22, 0.65, 54), Color("4e9ea9"))
	Geometry.box(plaza, Vector3(0.8, 6, 0.8), Vector3(22, 3.65, 54), METAL)
	Geometry.box(plaza, Vector3(2.4, 1.4, 2.4), Vector3(22, 6.9, 54), Color("75c8bc"))
	for x: float in [13.0, 31.0]:
		for z: float in [44.0, 64.0]:
			_tree(plaza, Vector3(x, 0, z))
	for z: float in [46.0, 62.0]:
		_bench(plaza, Vector3(27, 0, z))
	Geometry.box(plaza, Vector3(22, 0.06, 4), Vector3(0, 0.07, -10.3), Color("c9ccc3"))
	Geometry.box(plaza, Vector3(0.8, 3.6, 0.6), Vector3(-8, 1.8, 29), METAL)
	Geometry.box(plaza, Vector3(3.3, 1.7, 0.3), Vector3(-8, 2.8, 29), Color("3e6a72"))
	var street_sign: Label3D = Geometry.label(plaza, "DISTRICT\nZERO", Vector3(-8, 2.8, 29.18), Color("e7efdf"), 28)
	street_sign.billboard = BaseMaterial3D.BILLBOARD_DISABLED
	street_sign.pixel_size = 0.012

func _build_street_furniture() -> void:
	var props := Node3D.new()
	props.name = "StreetFurniture"
	add_child(props)
	for x: float in [-34.0, 34.0, -74.0, 74.0]:
		for z: float in [-73.0, -33.0, 24.0, 64.0]:
			_tree(props, Vector3(x, 0, z))
	for x: float in [-8.0, 8.0, -50.0, 50.0, -90.0, 90.0]:
		for z: float in [-72.0, -32.0, 26.0, 66.0]:
			_lamp(props, Vector3(x, 0, z))
	for at: Vector3 in [Vector3(-25, 0, 24), Vector3(26, 0, 25), Vector3(-10, 0, -11)]:
		_bench(props, at)
	for x: float in [-42.0, 42.0, -82.0, 82.0]:
		for index: int in range(4):
			var paint: Color = [Color("acb7b9"), Color("4b8190"), Color("b2765d"), Color("596779")][index]
			_car(props, Vector3(x + 3.1, 0, -64 + index * 40), paint)
	_bus_stop(props, Vector3(8, 0, 42))
	_bus(props, Vector3(2.7, 0, 50))
	for x: float in [-8.0, 8.0]:
		_lamp(props, Vector3(x, 0, -11))

func _tree(parent: Node3D, at: Vector3) -> void:
	Geometry.box(parent, Vector3(2.6, 0.38, 2.6), at + Vector3(0, 0.19, 0), Color("737d79"), true)
	Geometry.cylinder(parent, 0.2, 2.8, at + Vector3(0, 1.4, 0), Color("80654d"))
	var canopy := SphereMesh.new()
	canopy.radius = 1.55
	canopy.height = 3.4
	canopy.radial_segments = 10
	canopy.rings = 5
	Geometry.mesh(parent, canopy, at + Vector3(0, 3.5, 0), Color("658777"))

func _lamp(parent: Node3D, at: Vector3) -> void:
	Geometry.cylinder(parent, 0.09, 5.8, at + Vector3(0, 2.9, 0), METAL)
	Geometry.box(parent, Vector3(1.7, 0.15, 0.28), at + Vector3(0.6, 5.7, 0), METAL)
	Geometry.box(parent, Vector3(0.8, 0.08, 0.24), at + Vector3(1.0, 5.58, 0), Color("e9d5aa"))

func _bench(parent: Node3D, at: Vector3) -> void:
	Geometry.box(parent, Vector3(3.4, 0.18, 0.7), at + Vector3(0, 0.55, 0), Color("9c7658"), true)
	Geometry.box(parent, Vector3(3.4, 0.5, 0.12), at + Vector3(0, 0.95, -0.28), Color("9c7658"))
	for x: float in [-1.3, 1.3]:
		Geometry.box(parent, Vector3(0.16, 0.5, 0.6), at + Vector3(x, 0.25, 0), METAL)

func _car(parent: Node3D, at: Vector3, paint: Color) -> void:
	Geometry.box(parent, Vector3(1.8, 0.8, 3.7), at + Vector3(0, 0.65, 0), paint, true)
	Geometry.box(parent, Vector3(1.55, 0.65, 1.9), at + Vector3(0, 1.32, -0.1), Color("6f9ba9"))
	Geometry.box(parent, Vector3(1.7, 0.12, 1.9), at + Vector3(0, 1.65, -0.1), paint)
	for x: float in [-0.94, 0.94]:
		for z: float in [-1.1, 1.1]:
			Geometry.box(parent, Vector3(0.16, 0.52, 0.6), at + Vector3(x, 0.35, z), Color("24313a"))
	Geometry.box(parent, Vector3(1.45, 0.17, 0.06), at + Vector3(0, 0.7, 1.87), Color("e5cf9e"))

func _bus_stop(parent: Node3D, at: Vector3) -> void:
	for z: float in [-2.7, 2.7]:
		Geometry.box(parent, Vector3(0.13, 2.9, 0.13), at + Vector3(0.9, 1.45, z), METAL)
	Geometry.box(parent, Vector3(2.8, 0.18, 6.3), at + Vector3(0, 3, 0), METAL)
	Geometry.box(parent, Vector3(0.12, 2.2, 5.8), at + Vector3(1, 1.5, 0), Color("75999b"), true)
	var street_sign: Label3D = Geometry.label(parent, "METRO / 01", at + Vector3(-0.2, 3.4, 0), Color("e6d9ab"), 24)
	street_sign.billboard = BaseMaterial3D.BILLBOARD_DISABLED
	street_sign.rotation.y = -PI / 2.0
	_bench(parent, at + Vector3(0, 0, 0.8))

func _bus(parent: Node3D, at: Vector3) -> void:
	Geometry.box(parent, Vector3(2.4, 2.7, 7.6), at + Vector3(0, 1.7, 0), Color("4a8588"), true)
	Geometry.box(parent, Vector3(2.46, 0.95, 6.6), at + Vector3(0, 2.4, 0), Color("365462"))
	Geometry.box(parent, Vector3(2.5, 0.2, 7.7), at + Vector3(0, 3.1, 0), Color("d2d6cc"))
	Geometry.box(parent, Vector3(2.2, 0.95, 0.08), at + Vector3(0, 2.35, -3.84), Color("759fab"))
	for x: float in [-1.24, 1.24]:
		for z: float in [-2.5, 2.5]:
			Geometry.box(parent, Vector3(0.14, 0.85, 1), at + Vector3(x, 0.55, z), Color("24313a"))

func _build_boundaries() -> void:
	var bounds := Node3D.new()
	bounds.name = "DistrictBoundary"
	add_child(bounds)
	for x: float in [-Layout.HALF_EXTENT, Layout.HALF_EXTENT]:
		# Openings lead to the regional road and rail bridges.
		for span: Vector2 in [Vector2(-98, -11), Vector2(3, 110)]:
			Geometry.box(bounds, Vector3(0.5, 1.2, span.y - span.x), Vector3(x, 0.6, (span.x + span.y) / 2), Color("687879"), true)
	for x: float in [-60.0, 60.0]:
		Geometry.box(bounds, Vector3(104, 1.2, 0.5), Vector3(x, 0.6, -Layout.HALF_EXTENT), Color("687879"), true)
	for x: float in [-77.0, 77.0]:
		Geometry.box(bounds, Vector3(70, 1.2, 0.5), Vector3(x, 0.6, Layout.HALF_EXTENT), Color("687879"), true)
