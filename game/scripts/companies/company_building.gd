@tool
class_name CompanyBuilding
extends Node3D

const Geometry = preload("res://scripts/world/prototype_geometry.gd")
const Interior = preload("res://scripts/world/walkable_interior.gd")
const Door = preload("res://scripts/companies/company_door.gd")
const Employee = preload("res://scripts/companies/company_employee.gd")
const Terminal = preload("res://scripts/companies/company_terminal.gd")
var entity_id := ""
var record: Dictionary
var interior: WalkableInterior
var door: Node3D
var security_display: Label3D
var service_display: Label3D

func _ready() -> void:
	add_to_group("company_buildings")
	var primary := Color(record.branding.primary)
	interior = Interior.create(self, Vector3(38, 4.8, 34), Vector3.ZERO, record.name, "Campus", "interior-" + entity_id, entity_id, Color("aab8b5"))
	interior.add_to_group("company_rooms")
	_build_exterior(primary)
	_furnish(primary)
	Geometry.box(self, Vector3(40, 0.15, 38), Vector3(0, -0.03, 1), Color("bcc3b8"))
	Geometry.box(self, Vector3(7, 0.25, 2.8), Vector3(0, 3.4, 18.1), primary)
	var sign_label := Geometry.label(self, record.branding.wordmark + " COMPANY", Vector3(0, 4.12, 17.25), Color("e9eee5"), 38)
	sign_label.billboard = BaseMaterial3D.BILLBOARD_DISABLED
	sign_label.pixel_size = 0.015
	Geometry.label(self, "AI MODEL SERVICES / RESEARCH", Vector3(0, 2.95, 17.3), primary, 17).visibility_range_end = 80
	Geometry.label(self, record.community, Vector3(0, 6.3, 19), Color("e1eadf"), 22).visibility_range_end = 120
	Geometry.security_camera(self, Vector3(15, 3.7, 17.4), "cctv-" + entity_id, record.name + " Entrance CCTV")
	if not Engine.is_editor_hint():
		door = Door.new()
		door.position.z = 17.2
		add_child(door)
		_spawn_employees()
		WorldService.companies_changed.connect(_refresh)
		WorldService.world_loaded.connect(_refresh)
		_refresh()

func _build_exterior(primary: Color) -> void:
	var roof := interior.roof
	var stone := Color("aab8b5")
	var glass := Color("496d7c")
	match record.branding.exterior_style:
		"stepped_glass":
			for level: int in range(4):
				var width := 30.0 - level * 4
				Geometry.box(roof, Vector3(width, 9, 24 - level * 3), Vector3(0, 9.4 + level * 9, -2), glass, true, 3)
				Geometry.box(roof, Vector3(width + 0.6, 0.4, 24.6 - level * 3), Vector3(0, 14 + level * 9, -2), primary)
				var facade := Node3D.new()
				facade.position.z = -2
				roof.add_child(facade)
				Geometry.facade(facade, width, 24 - level * 3, 3, 4.9 + level * 9, Color("7dabb6"))
		"copper_courtyard":
			for side: float in [-1.0, 1.0]:
				Geometry.box(roof, Vector3(11, 23, 24), Vector3(side * 11, 16.5, -2), stone, true, 3)
				Geometry.box(roof, Vector3(12, 0.5, 25), Vector3(side * 11, 28.2, -2), primary)
			Geometry.box(roof, Vector3(12, 14, 10), Vector3(0, 12, -9), primary, true, 3)
		"twin_bridge":
			for side: float in [-1.0, 1.0]:
				Geometry.box(roof, Vector3(10, 35, 23), Vector3(side * 10, 22.5, -2), glass, true, 3)
				Geometry.box(roof, Vector3(10.6, 0.5, 23.6), Vector3(side * 10, 40.2, -2), primary)
			Geometry.box(roof, Vector3(16, 4.5, 6), Vector3(0, 29, -2), primary, true, 3)
		"spectrum_spire":
			Geometry.box(roof, Vector3(25, 32, 23), Vector3(0, 21, -2), glass, true, 3)
			for index: int in range(4):
				Geometry.box(roof, Vector3(1.3, 32, 1), Vector3(-9 + index * 6, 21, 10), [Color("709ccb"), Color("bf7465"), Color("d2b56e"), Color("75a68e")][index])
			Geometry.cylinder(roof, 0.3, 7, Vector3(0, 40.5, -2), primary)
		"terraced_canopy":
			Geometry.box(roof, Vector3(22, 29, 22), Vector3(0, 19.5, -2), glass, true, 3)
			for y: float in [14.0, 24.0, 34.0]:
				Geometry.box(roof, Vector3(33 - y / 3, 0.65, 28 - y / 4), Vector3(0, y, -2), primary)
		"brick_pixel":
			Geometry.box(roof, Vector3(34, 18, 25), Vector3(0, 14, -2), Color("a38772"), true, 3)
			var facade := Node3D.new()
			facade.position.z = -2
			roof.add_child(facade)
			Geometry.facade(facade, 34, 25, 6, 4.9, glass)
			for index: int in range(5):
				Geometry.box(roof, Vector3(5, 3 + index, 8), Vector3(-13 + index * 6, 25 + index * 1.5, -2), primary)
		"rounded_garden":
			Geometry.cylinder(roof, 13, 28, Vector3(0, 19, -2), glass, true)
			for y: float in [5.0, 14.0, 23.0, 33.2]:
				Geometry.cylinder(roof, 14, 0.5, Vector3(0, y, -2), primary)
		"steel_cross":
			Geometry.box(roof, Vector3(24, 31, 22), Vector3(0, 20.5, -2), Color("384c58"), true, 3)
			for side: float in [-1.0, 1.0]:
				var brace := Geometry.box(roof, Vector3(0.9, 36, 0.6), Vector3(0, 20.5, 9.4), primary)
				brace.rotation.z = side * 0.55
			Geometry.box(roof, Vector3(12, 7, 11), Vector3(0, 39.5, -2), primary)
	Geometry.box(roof, Vector3(39, 0.3, 35), Vector3(0, 4.95, 0), primary)
	Geometry.label(roof, record.branding.wordmark, Vector3(0, 48, -2), primary, 36).visibility_range_begin = 65

func _furnish(primary: Color) -> void:
	var furniture := interior.furnishings
	for z: float in [-8.0, 10.0]:
		var light := OmniLight3D.new()
		light.position = Vector3(0, 4.1, z)
		light.light_color = Color("ffe4be")
		light.light_energy = 0.7
		light.omni_range = 18
		furniture.add_child(light)
		Geometry.box(furniture, Vector3(4.5, 0.08, 0.75), Vector3(0, 4.55, z), Color("ece4cf"))
	interior._desk(Vector3(-11, 0, 6)) # Manager.
	Geometry.box(furniture, Vector3(3.4, 1.1, 0.9), Vector3(-10, 0.62, 12.1), primary, true)
	interior.stations.append({"at": Vector3(-10, 0, 11), "pose": "serving", "facing": 0.0, "duration": 9.0})
	for at: Vector3 in [Vector3(-11, 0, 1), Vector3(11, 0, -8), Vector3(-11, 0, -8), Vector3(11, 0, 8), Vector3(-11, 0, -13)]:
		interior._desk(at)
	for side: float in [-1.0, 1.0]:
		Geometry.box(furniture, Vector3(15, 2.8, 0.15), Vector3(side * 10.5, 1.4, 4), Color("758f96"), true, 3)
	for at: Vector3 in [Vector3(6.5, 1.4, -12.5), Vector3(6.5, 1.4, -1)]:
		Geometry.box(furniture, Vector3(0.15, 2.8, 5), at, Color("6c939d"), true, 3)
	Geometry.box(furniture, Vector3(10, 2.8, 0.15), Vector3(12, 1.4, -3.5), Color("6c939d"), true, 3)
	Geometry.box(furniture, Vector3(6, 0.1, 2.4), Vector3(-10, 0.86, -3.5), Color("b49a79"), true)
	for x: float in [-12.0, -10.0, -8.0]: interior._chair(Vector3(x, 0, -5.5))
	for x: float in [-15.0, 14.0, 16.0]:
		Geometry.box(furniture, Vector3(1.4, 2.5, 1.5), Vector3(x, 1.31, -14.5), Color("3c5362"), true)
		for y: float in [0.7, 1.3, 1.9, 2.4]:
			Geometry.box(furniture, Vector3(1.1, 0.07, 0.1), Vector3(x, y, -13.72), Color("81c8b2"))
	Geometry.cylinder(furniture, 0.65, 0.1, Vector3(11, 0.86, 14.1), Color("b49a79"))
	interior._chair(Vector3(11, 0, 13))
	for at: Vector3 in [Vector3(6, 0, 13), Vector3(8.5, 0, 13), Vector3(13.5, 0, 13), Vector3(6, 0, 15), Vector3(8.5, 0, 15), Vector3(13.5, 0, 15)]: interior._chair(at)
	for section: Array in [["RECEPTION / LOBBY", Vector3(-10, 2.8, 13)], ["AI EMPLOYEE WORKSPACES", Vector3(-11, 2.8, 0)], ["AI MODEL RESEARCH ROOM", Vector3(11, 2.8, -11)], ["SYNTHETIC SERVER SYSTEMS", Vector3(0, 2.9, -15.7)], ["TEAM MEETINGS", Vector3(-10, 2.8, -4)]]:
		Geometry.label(furniture, section[0], section[1], Color("d0e2d4"), 20).visibility_range_end = 40
	security_display = Geometry.label(furniture, "SECURITY / GREEN", Vector3(11, 2.7, 10.3), Color("83d6ba"), 20)
	service_display = Geometry.label(furniture, "MODEL SERVICES / DEPLOYED", Vector3(0, 3.6, -15.7), Color("95cbd3"), 19)
	for entry: Array in [["Reception", Vector3(3.8, 0, 12)], ["Research", Vector3(14, 0, -9.5)], ["Security", Vector3(15, 0, 9.5)]]:
		var terminal := Terminal.new()
		terminal.company_id = entity_id
		terminal.entity_id = entity_id + "-terminal-" + str(entry[0]).to_lower()
		terminal.terminal_kind = entry[0]
		terminal.position = entry[1]
		furniture.add_child(terminal)

func _spawn_employees() -> void:
	for id: String in record.employee_ids:
		var person := WorldService.get_entity(id)
		var actor := Employee.new()
		actor.entity_id = id
		actor.workplace = interior
		actor.station = int(person.station)
		actor.position = to_local(interior.outside()) + Vector3((actor.station - 3) * 0.65, 0, 0.5)
		add_child(actor)

func _refresh() -> void:
	var company := WorldService.get_entity(entity_id)
	security_display.text = "SECURITY / " + company.security_status
	security_display.modulate = Color("83d6ba") if company.security_status == "GREEN" else Color("e7b77c")
	service_display.text = "MODEL / %s r%d   SERVERS / %s" % [company.deployment_status, company.deployment_revision, company.server_health]

func interaction_position() -> Vector3:
	return interior.outside()
