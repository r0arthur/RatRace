extends Node3D

const Geometry = preload("res://scripts/world/prototype_geometry.gd")
const Layout = preload("res://scripts/world/city_layout.gd")
@export_enum("Bus", "Train", "Ship", "Car", "Fire engine") var vehicle_kind := 0
@export var route := PackedVector3Array()
@export var speed := 12.0
@export var route_name := "Coastal Express"
@export var paint := Color("d7a965")
@export var route_offset := 0
var waypoint := 1
var _waiting := 2.0
var distance_travelled := 0.0

func _ready() -> void:
	add_to_group("regional_vehicles")
	add_to_group(["buses", "trains", "ships", "cars", "fire_engines"][vehicle_kind])
	_build()
	WorldService.world_loaded.connect(reset_route)
	reset_route()

func reset_route() -> void:
	waypoint = (route_offset + 1) % maxi(1, route.size())
	_waiting = 2.0 if vehicle_kind != 2 else 0.0
	distance_travelled = 0.0
	if route.size() >= 2:
		position = route[route_offset % route.size()]
		_face(route[waypoint] - position)

func _physics_process(delta: float) -> void:
	if WorldService.paused or route.size() < 2:
		return
	if _waiting > 0:
		_waiting = maxf(0, _waiting - delta)
		return
	var target: Vector3 = route[waypoint]
	var direction: Vector3 = target - position
	var before: Vector3 = position
	position = position.move_toward(target, speed * delta)
	distance_travelled += before.distance_to(position)
	_face(direction)
	if position.distance_squared_to(target) < 0.01:
		if vehicle_kind != 2:
			for center: Vector3 in Layout.CITY_CENTERS:
				if absf(target.x - center.x) < 1.0:
					_waiting = 3.5
		waypoint = (waypoint + 1) % route.size()

func _face(direction: Vector3) -> void:
	if Vector2(direction.x, direction.z).length_squared() > 0.01:
		rotation.y = atan2(direction.x, direction.z)

func _build() -> void:
	match vehicle_kind:
		0:
			Geometry.box(self, Vector3(2.4, 2.5, 7.2), Vector3(0, 1.6, 0), paint)
			Geometry.box(self, Vector3(2.46, 0.85, 6.4), Vector3(0, 2.2, 0), Color("304e60"))
			Geometry.box(self, Vector3(2.5, 0.2, 7.3), Vector3(0, 2.9, 0), Color("d6ded6"))
			Geometry.box(self, Vector3(2.22, 1, 0.09), Vector3(0, 2.05, 3.65), Color("78a9b7"))
			Geometry.box(self, Vector3(1.9, 0.22, 0.1), Vector3(0, 0.85, 3.68), Color("efe2bb"))
			_wheels(1.23, [-2.35, 2.35])
		1:
			for z: float in [-10.0, 0.0, 10.0]:
				Geometry.box(self, Vector3(2.8, 2.8, 9.4), Vector3(0, 1.7, z), paint)
				Geometry.box(self, Vector3(2.86, 0.85, 8.3), Vector3(0, 2.25, z), Color("375868"))
				Geometry.box(self, Vector3(2.9, 0.2, 9.5), Vector3(0, 3.2, z), Color("e4e6db"))
				Geometry.box(self, Vector3(1.6, 0.22, 0.4), Vector3(0, 0.6, z + 5), Color("263944"))
				Geometry.security_camera(self, Vector3(1.58, 2.7, z + 2.8), "cctv-train-" + route_name.to_lower().replace(" ", "-") + "-%d" % int(z), route_name + " Carriage CCTV", 2, PI / 2, true)
			Geometry.box(self, Vector3(2.5, 1.1, 0.12), Vector3(0, 2.05, 14.8), Color("78a9b7"))
		2:
			Geometry.box(self, Vector3(5.2, 1.6, 13.5), Vector3(0, 0.5, 0), Color("334c5b"))
			Geometry.box(self, Vector3(5.5, 0.25, 13.8), Vector3(0, 1.4, 0), Color("e3dcc1"))
			Geometry.box(self, Vector3(4.3, 1.5, 5), Vector3(0, 2.25, -2), paint)
			Geometry.box(self, Vector3(4.4, 0.55, 5.1), Vector3(0, 2.7, -2), Color("6d9caa"))
			Geometry.box(self, Vector3(4.5, 0.22, 5.2), Vector3(0, 3.1, -2), Color("e3dcc1"))
			Geometry.cylinder(self, 0.24, 1.2, Vector3(0, 3.7, -3), Color("a66348"))
			for x: float in [-1.8, 1.8]:
				Geometry.box(self, Vector3(0.12, 0.9, 5), Vector3(x, 1.95, 4.2), Color("dde0ce"))
			# A small opaque wake follows the hull without expensive particles.
			Geometry.box(self, Vector3(3.4, 0.02, 6), Vector3(0, 0.08, -9.5), Color("b1d9d5"))
		3:
			Geometry.box(self, Vector3(1.8, 0.7, 3.9), Vector3(0, 0.65, 0), paint)
			Geometry.box(self, Vector3(1.6, 0.65, 2.0), Vector3(0, 1.3, -0.2), Color("6e9caa"))
			Geometry.box(self, Vector3(1.65, 0.13, 2), Vector3(0, 1.65, -0.2), paint)
			Geometry.box(self, Vector3(1.4, 0.18, 0.07), Vector3(0, 0.8, 1.97), Color("ead7a6"))
			_wheels(0.92, [-1.2, 1.2])
		4:
			Geometry.box(self, Vector3(2.4, 2.5, 6.2), Vector3(0, 1.6, 0), Color("b85249"))
			Geometry.box(self, Vector3(2.45, 0.75, 2.0), Vector3(0, 2.1, 1.9), Color("6e9cab"))
			Geometry.box(self, Vector3(2.5, 0.2, 6.3), Vector3(0, 2.9, 0), Color("d2d7c8"))
			for x: float in [-0.65, 0.65]:
				Geometry.box(self, Vector3(0.13, 0.13, 5.8), Vector3(x, 3.15, -0.2), Color("a7b9bd"))
			for z: float in [-2.5, -1.5, -0.5, 0.5, 1.5, 2.5]:
				Geometry.box(self, Vector3(1.4, 0.1, 0.1), Vector3(0, 3.15, z), Color("a7b9bd"))
			Geometry.box(self, Vector3(1.5, 0.2, 0.35), Vector3(0, 3.2, 2.6), Color("d39b6f"))
			_wheels(1.25, [-2.0, 2.0])
	var label: Label3D = Geometry.label(self, route_name, Vector3(0, 4.6, 0), Color("e9e9cf"), 23)
	label.visibility_range_end = 90.0

func _wheels(width: float, wheel_z: Array) -> void:
	for x: float in [-width, width]:
		for z: float in wheel_z:
			Geometry.box(self, Vector3(0.16, 0.82, 0.96), Vector3(x, 0.5, z), Color("26343e"))
