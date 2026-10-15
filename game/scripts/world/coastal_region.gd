@tool
extends Node3D

const Geometry = preload("res://scripts/world/prototype_geometry.gd")
const Layout = preload("res://scripts/world/city_layout.gd")
const Building = preload("res://scenes/world/CityBuilding.tscn")
const Vehicle = preload("res://scripts/world/transit_vehicle.gd")
const Water = preload("res://assets/materials/coastal_water.gdshader")
const ROAD := Color("303c47")
const CONCRETE := Color("a8b4b4")
const STEEL := Color("486271")
var _city_labels: Array[Label3D] = []

func _ready() -> void:
	_build_water()
	for index: int in range(Layout.CITY_CENTERS.size()):
		var city := Node3D.new()
		city.name = Layout.CITY_NAMES[index].replace(" ", "")
		city.position = Layout.CITY_CENTERS[index]
		city.add_to_group("region_cities")
		add_child(city)
		if index != 1:
			_build_city(city, index)
		_city_label(city, Layout.CITY_NAMES[index])
		_dock(city, index)
		_station(city, Layout.CITY_NAMES[index])
	for x: float in [-426.0, -142.0, 142.0, 426.0]:
		_road_bridge(x)
	_road_bridge(0, true)
	_build_railway()
	if not Engine.is_editor_hint():
		_build_traffic()
		SceneCoordinator.mode_changed.connect(_refresh_labels)
		_refresh_labels()

func _build_water() -> void:
	var surface := MeshInstance3D.new()
	surface.name = "SeaAndRivers"
	var plane := PlaneMesh.new()
	plane.size = Vector2(14000, 14000)
	surface.mesh = plane
	var water_material := ShaderMaterial.new()
	water_material.shader = Water
	surface.material_override = water_material
	surface.position.y = -0.22
	surface.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(surface)
	# River mouths retain a clear blue-green channel between the three shores.
	for x: float in [-142.0, 142.0]:
		var river_label: Label3D = Geometry.label(self, "WEST RIVER" if x < 0 else "EAST RIVER", Vector3(x, 3, 70), Color("b3dfdf"), 28)
		river_label.visibility_range_begin = 180.0
		river_label.no_depth_test = true

func _build_city(city: Node3D, index: int) -> void:
	Geometry.box(city, Vector3(224, 0.6, 224), Vector3(0, -0.3, 0), Color("8a9893"), true)
	for x: float in Layout.ROAD_X:
		Geometry.box(city, Vector3(10, 0.04, 212), Vector3(x, 0.02, 0), ROAD)
		for side: float in [-1.0, 1.0]:
			Geometry.box(city, Vector3(2.2, 0.07, 212), Vector3(x + side * 6.1, 0.05, 0), CONCRETE)
	for z: float in Layout.ROAD_Z:
		Geometry.box(city, Vector3(212, 0.04, 8), Vector3(0, 0.03, z), ROAD)
		for side: float in [-1.0, 1.0]:
			Geometry.box(city, Vector3(212, 0.07, 2.2), Vector3(0, 0.05, z + side * 5.1), CONCRETE)
		for x: float in Layout.ROAD_X:
			Geometry.box(city, Vector3(10, 0.02, 12.4), Vector3(x, 0.105, z), ROAD)
			Geometry.box(city, Vector3(14.4, 0.02, 8), Vector3(x, 0.105, z), ROAD)
	var markings: Array[Transform3D] = []
	for x: float in Layout.ROAD_X:
		for z: int in range(-98, 100, 5):
			var junction := false
			for road_z: float in Layout.ROAD_Z:
				if absf(z - road_z) < 8:
					junction = true
			if not junction:
				markings.append(Transform3D(Basis.IDENTITY, Vector3(x, 0.065, z)))
	Geometry.boxes(city, Vector3(0.15, 0.02, 2.5), markings, Color("e4ce9b"))
	var count := 0
	for x: float in [-62.0, -22.0, 22.0, 62.0]:
		for z: float in [-64.0, -24.0, 16.0]:
			var tower: Node3D = Building.instantiate()
			tower.name = "Block%02d" % count
			tower.position = Vector3(x, 0, z)
			tower.set("floors", 7 + (count * 3) % 10 if index == 0 else 14 + (count * 5) % 13)
			tower.set("facade_style", 2 if index == 0 else count % 2)
			tower.set("footprint", Vector2(19, 17))
			tower.set("automation_lobby", count == 1)
			city.add_child(tower)
			count += 1
	# An open waterfront has room for port warehouses and cargo, not another
	# row of towers hiding the sea from pedestrians.
	for x: float in [-62.0, 62.0]:
		Geometry.box(city, Vector3(26, 5, 20), Vector3(x, 2.5, 57), Color("7d9097"), true)
		Geometry.box(city, Vector3(27, 0.35, 21), Vector3(x, 5.2, 57), STEEL)
		Geometry.box(city, Vector3(5, 3.5, 0.08), Vector3(x, 1.8, 67.1), Color("3e5c6a"))
		Geometry.security_camera(city, Vector3(x + 10, 3.8, 67.4), "cctv-warehouse-" + city.name + "-%d" % int(x), "Warehouse CCTV")
	for x: float in [-110.0, 110.0]:
		for span: Vector2 in [Vector2(-98, -11), Vector2(3, 110)]:
			Geometry.box(city, Vector3(0.5, 1.2, span.y - span.x), Vector3(x, 0.6, (span.x + span.y) / 2), STEEL, true)
	for x: float in [-60.0, 60.0]:
		Geometry.box(city, Vector3(104, 1.2, 0.5), Vector3(x, 0.6, -110), STEEL, true)
	for x: float in [-77.0, 77.0]:
		Geometry.box(city, Vector3(70, 1.2, 0.5), Vector3(x, 0.6, 110), STEEL, true)

func _city_label(city: Node3D, city_name: String) -> void:
	var label: Label3D = Geometry.label(city, city_name.to_upper(), Vector3(0, 105, 0), Color("e8e4cd"), 90)
	label.pixel_size = 0.28
	label.visibility_range_begin = 280.0
	label.no_depth_test = true
	_city_labels.append(label)
	var street_sign: Label3D = Geometry.label(city, city_name + "\nCOASTAL LINE", Vector3(9, 5, 10), Color("e7dcb5"), 28)
	street_sign.visibility_range_end = 130.0

func _refresh_labels() -> void:
	for label: Label3D in _city_labels:
		label.visible = SceneCoordinator.mode == SceneCoordinator.Mode.OVERHEAD

func _road_bridge(x: float, northern: bool = false) -> void:
	var bridge := Node3D.new()
	bridge.name = "WestRiverBridge" if x < 0 else "EastRiverBridge"
	bridge.position = Vector3(0, 0, -444) if northern else Vector3(x, 0, -4)
	bridge.rotation.y = PI / 2 if northern else 0.0
	bridge.add_to_group("road_bridges")
	add_child(bridge)
	Geometry.box(bridge, Vector3(64, 0.45, 12), Vector3(0, 7.35, 0), CONCRETE, true)
	Geometry.box(bridge, Vector3(64, 0.025, 9), Vector3(0, 7.59, 0), ROAD)
	for side: float in [-1.0, 1.0]:
		Geometry.box(bridge, Vector3(64, 1.2, 0.22), Vector3(0, 8.18, side * 5.8), STEEL, true)
	for ramp_side: float in [-1.0, 1.0]:
		var ramp := Node3D.new()
		bridge.add_child(ramp)
		ramp.position = Vector3(ramp_side * 45, 3.7, 0)
		ramp.rotation.z = -ramp_side * atan2(7.5, 26)
		Geometry.box(ramp, Vector3(Vector2(26, 7.5).length(), 0.4, 12), Vector3.ZERO, CONCRETE, true)
		Geometry.box(ramp, Vector3(Vector2(26, 7.5).length(), 0.025, 9), Vector3(0, 0.22, 0), ROAD)
		for side: float in [-1.0, 1.0]:
			Geometry.box(ramp, Vector3(Vector2(26, 7.5).length(), 1.1, 0.22), Vector3(0, 0.8, side * 5.8), STEEL, true)
	for pillar_x: float in [-20.0, 20.0]:
		for side: float in [-1.0, 1.0]:
			Geometry.box(bridge, Vector3(1.2, 24, 1.2), Vector3(pillar_x, 11.5, side * 6.3), Color("7d969c"))
			_cable(bridge, Vector3(pillar_x, 23, side * 6.3), Vector3(0, 12, side * 6.3))
			_cable(bridge, Vector3(pillar_x, 23, side * 6.3), Vector3(signf(pillar_x) * 32, 8.5, side * 6.3))
		Geometry.box(bridge, Vector3(1.4, 1, 14), Vector3(pillar_x, 23, 0), Color("7d969c"))
	for beam_x: float in [-28.0, -12.0, 0.0, 12.0, 28.0]:
		for side: float in [-1.0, 1.0]:
			Geometry.box(bridge, Vector3(0.1, 7, 0.1), Vector3(beam_x, 11.6, side * 6.3), Color("bac7c2"))
	var lines: Array[Transform3D] = []
	for line_x: int in range(-30, 31, 5):
		lines.append(Transform3D(Basis.IDENTITY, Vector3(line_x, 7.62, 0)))
	Geometry.boxes(bridge, Vector3(2.8, 0.02, 0.12), lines, Color("e3c98c"))

func _cable(parent: Node3D, begin: Vector3, end: Vector3) -> void:
	var beam := Node3D.new()
	parent.add_child(beam)
	beam.position = (begin + end) / 2
	var direction: Vector3 = end - begin
	beam.rotation.z = atan2(direction.y, direction.x)
	Geometry.box(beam, Vector3(direction.length(), 0.13, 0.13), Vector3.ZERO, Color("c9d5cb"))

func _build_railway() -> void:
	var railway := Node3D.new()
	railway.name = "CoastalRailway"
	railway.add_to_group("railways")
	add_child(railway)
	Geometry.box(railway, Vector3(1356, 0.7, 7), Vector3(0, 6.05, -104), CONCRETE, true)
	for z: float in [-105.0, -103.0]:
		Geometry.box(railway, Vector3(1356, 0.14, 0.13), Vector3(0, 6.55, z), Color("748f9c"))
	var sleepers: Array[Transform3D] = []
	for x: int in range(-676, 677, 3):
		sleepers.append(Transform3D(Basis.IDENTITY, Vector3(x, 6.43, -104)))
	Geometry.boxes(railway, Vector3(0.25, 0.14, 3.2), sleepers, Color("4c5c64"))
	for x: int in range(-672, 673, 24):
		if x == 0:
			continue
		Geometry.box(railway, Vector3(1.2, 6.2, 3), Vector3(x, 2.9, -104), Color("8ca2a5"))
	for x: float in [-426.0, -142.0, 142.0, 426.0]:
		var span := Node3D.new()
		span.position = Vector3(x, 0, -104)
		span.add_to_group("rail_bridges")
		railway.add_child(span)
		for z: float in [-3.3, 3.3]:
			Geometry.box(span, Vector3(64, 0.4, 0.3), Vector3(0, 10, z), STEEL)
			for beam_x: float in [-30.0, -15.0, 0.0, 15.0, 30.0]:
				Geometry.box(span, Vector3(0.25, 4, 0.25), Vector3(beam_x, 8.1, z), STEEL)
				_cable(span, Vector3(beam_x, 6.4, z), Vector3(minf(32, beam_x + 15), 10, z))
	var northern := Node3D.new()
	northern.name = "NorthernRailLink"
	northern.add_to_group("rail_bridges")
	railway.add_child(northern)
	Geometry.box(northern, Vector3(7, 0.7, 570), Vector3(10, 6.05, -389), CONCRETE, true)
	for x: float in [-1.0, 1.0]:
		Geometry.box(northern, Vector3(0.13, 0.14, 570), Vector3(10 + x, 6.55, -389), Color("748f9c"))
	var northern_sleepers: Array[Transform3D] = []
	for z: int in range(-672, -105, 3):
		northern_sleepers.append(Transform3D(Basis.IDENTITY, Vector3(10, 6.43, z)))
	Geometry.boxes(northern, Vector3(3.2, 0.14, 0.25), northern_sleepers, Color("4c5c64"))
	for z: int in range(-660, -110, 24):
		Geometry.box(northern, Vector3(0.9, 6.2, 1.2), Vector3(14, 2.9, z), CONCRETE)

func _station(city: Node3D, city_name: String) -> void:
	var station := Node3D.new()
	station.name = "CoastalStation"
	station.position = Vector3(0, 0, -104)
	if city.position.z < -500:
		station.position.x = 10
		station.rotation.y = PI / 2
	station.add_to_group("rail_stations")
	city.add_child(station)
	Geometry.box(station, Vector3(32, 0.4, 7), Vector3(0, 6.2, 6.8), CONCRETE, true)
	for x: float in [-13.0, 0.0, 13.0]:
		Geometry.box(station, Vector3(0.16, 3.6, 0.16), Vector3(x, 8.1, 8.8), STEEL)
	Geometry.box(station, Vector3(34, 0.3, 10), Vector3(0, 10, 6.4), STEEL)
	Geometry.security_camera(station, Vector3(13, 9.5, 8.5), "cctv-station-" + city_name.to_lower().replace(" ", "-"), city_name + " Platform CCTV", 1, PI)
	Geometry.label(station, city_name + " / RAIL", Vector3(0, 11, 7), Color("ebdfb5"), 28)
	for step: int in range(16):
		var height: float = (step + 1) * 0.4
		Geometry.box(station, Vector3(5, height, 1.5), Vector3(20, height / 2, 25 - step * 1.1), CONCRETE)
	Geometry.box(station, Vector3(17, 0.4, 5), Vector3(22, 6.2, 7), CONCRETE, true)
	var accessible_ramp := Node3D.new()
	station.add_child(accessible_ramp)
	accessible_ramp.position = Vector3(27, 3.1, 18)
	accessible_ramp.rotation.x = atan2(6.4, 23)
	Geometry.box(accessible_ramp, Vector3(5, 0.3, Vector2(6.4, 23).length()), Vector3.ZERO, CONCRETE, true)

func _dock(city: Node3D, index: int) -> void:
	var port := Node3D.new()
	port.name = "WaterfrontPort"
	port.add_to_group("ports")
	city.add_child(port)
	Geometry.box(port, Vector3(72, 0.3, 36), Vector3(0, -0.1, 109), CONCRETE, true)
	Geometry.box(port, Vector3(12, 0.3, 29), Vector3(0, -0.1, 140), Color("8c9f9e"), true)
	for x: float in [-28.0, 28.0]:
		for z: float in [99.0, 114.0]:
			Geometry.box(port, Vector3(10, 2.7, 4.5), Vector3(x, 1.35, z), Color("a27059") if index == 0 else Color("537e8c"))
	for x: float in [-15.0, 15.0]:
		Geometry.cylinder(port, 0.26, 1, Vector3(x, 0.5, 123), STEEL)
	Geometry.label(port, Layout.CITY_NAMES[index] + " / PORT", Vector3(0, 5, 105), Color("d5e0cb"), 30)
	if index == 0:
		Geometry.box(port, Vector3(0.7, 16, 0.7), Vector3(30, 8, 120), Color("caa36d"))
		Geometry.box(port, Vector3(20, 0.65, 0.65), Vector3(23, 16, 120), Color("caa36d"))
		Geometry.box(port, Vector3(0.1, 9, 0.1), Vector3(13, 11.5, 120), STEEL)

func _build_traffic() -> void:
	var road := PackedVector3Array([Vector3(-568, 0.15, -2)])
	var coastal: Array[float] = [-568, -284, 0, 284, 568]
	for index: int in range(coastal.size() - 1):
		var begin: float = coastal[index]
		var end: float = coastal[index + 1]
		road.append_array(PackedVector3Array([Vector3(begin + 84, 0.15, -2), Vector3(begin + 110, 7.8, -2), Vector3(end - 110, 7.8, -2), Vector3(end - 84, 0.15, -2), Vector3(end, 0.15, -2)]))
	var bus_route: PackedVector3Array = road.duplicate()
	for index: int in range(road.size() - 1, -1, -1):
		bus_route.append(road[index] + Vector3(0, 0, -4))
	_vehicle(0, bus_route, 13, "01 / COASTAL EXPRESS", Color("d4a75f"))
	var second_route: PackedVector3Array = bus_route.duplicate()
	for index: int in range(road.size()):
		second_route[index] = bus_route[index + road.size()]
		second_route[index + road.size()] = bus_route[index]
	_vehicle(0, second_route, 13, "02 / COASTAL RETURN", Color("5ba8a4"))
	var northern := PackedVector3Array([Vector3(2, 0.15, -267), Vector3(2, 0.15, -386), Vector3(2, 7.8, -412), Vector3(2, 7.8, -476), Vector3(2, 0.15, -502), Vector3(2, 0.15, -568)])
	for index: int in range(northern.size() - 1, -1, -1):
		northern.append(northern[index] + Vector3(-4, 0, 0))
	_vehicle(0, northern, 11, "03 / PINEHAVEN - NORTHGATE", Color("a38bb3"))
	_vehicle(1, PackedVector3Array([Vector3(-568, 6.65, -104), Vector3(-284, 6.65, -104), Vector3(0, 6.65, -104), Vector3(284, 6.65, -104), Vector3(568, 6.65, -104), Vector3(284, 6.65, -104), Vector3(0, 6.65, -104), Vector3(-284, 6.65, -104)]), 22, "COASTAL RAIL", Color("e1c88d"))
	_vehicle(1, PackedVector3Array([Vector3(10, 6.65, -104), Vector3(10, 6.65, -350), Vector3(10, 6.65, -672), Vector3(10, 6.65, -350)]), 20, "NORTHGATE RAIL", Color("8cbcb7"))
	_vehicle(2, PackedVector3Array([Vector3(136, -0.1, 150), Vector3(136, -0.1, -800), Vector3(-136, -0.1, -800), Vector3(-136, -0.1, 170)]), 7, "RIVER CARGO", Color("ab775b"))
	_vehicle(2, PackedVector3Array([Vector3(-568, -0.1, 175), Vector3(568, -0.1, 175), Vector3(620, -0.1, 220), Vector3(-620, -0.1, 220)]), 10, "COASTAL FERRY", Color("e7d6a2"))
	_vehicle(2, PackedVector3Array([Vector3(45, -0.1, -444), Vector3(136, -0.1, -444), Vector3(136, -0.1, 160), Vector3(160, -0.1, 160), Vector3(160, -0.1, -444)]), 8, "NORTHGATE FERRY", Color("9cbdc3"))

func _vehicle(kind: int, path: PackedVector3Array, velocity: float, title: String, paint: Color) -> void:
	var actor := Node3D.new()
	actor.set_script(Vehicle)
	actor.set("vehicle_kind", kind)
	actor.set("route", path)
	actor.set("speed", velocity)
	actor.set("route_name", title)
	actor.set("paint", paint)
	add_child(actor)
