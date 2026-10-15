@tool
extends Node3D

const Geometry = preload("res://scripts/world/prototype_geometry.gd")
const Interior = preload("res://scripts/world/walkable_interior.gd")
@export var floors := 16
@export var footprint := Vector2(17, 16)
@export_enum("Glass", "Stone", "Copper") var facade_style := 0
@export var tower_name := ""
@export var automation_lobby := false
var roof_height := 0.0

func _ready() -> void:
	add_to_group("city_buildings")
	set_meta("presentation_only", true)
	var walls: Color = [Color("2f414b"), Color("aaa294"), Color("716454")][facade_style]
	var glass: Color = [Color("355564"), Color("49606a"), Color("465861")][facade_style]
	var trim: Color = [Color("899b9c"), Color("c3b69f"), Color("a48060")][facade_style]
	var width := footprint.x
	var depth := footprint.y
	var height := floors * 3.0
	roof_height = height + 6.0
	Geometry.box(self, Vector3(width + 3, 0.14, depth + 3), Vector3(0, 0.07, 0), Color("b3b9b7"))
	var room := Interior.create(self, Vector3(width + 1.8, 4.5, depth + 1.8), Vector3.ZERO, (tower_name if not tower_name.is_empty() else "City Tower") + " Office", "Office", "interior-tower-%d-%d" % [int(global_position.x), int(global_position.z)], "", Color("435361"))
	if automation_lobby:
		add_to_group("automation_lobbies")
	Geometry.box(self, Vector3(width + 2.1, 0.25, depth + 2.1), Vector3(0, 4.5, 0), trim)
	var upper_floors: int = 4 if floors >= 18 else 0
	var base_floors: int = floors - upper_floors
	var base_height: float = base_floors * 3.0
	var upper_width: float = width * (0.76 if facade_style == 1 else 0.86) if upper_floors > 0 else width
	var upper_depth: float = depth * 0.82 if upper_floors > 0 else depth
	var shell: MeshInstance3D = Geometry.box(self, Vector3(width, base_height, depth), Vector3(0, 4.6 + base_height / 2, 0), walls, true)
	shell.material_override = Geometry.material(walls, 5 if facade_style == 1 else 3)
	Geometry.facade(room.roof, width, depth, base_floors, 4.6, glass)
	if upper_floors > 0:
		var upper: MeshInstance3D = Geometry.box(self, Vector3(upper_width, upper_floors * 3.0, upper_depth), Vector3(0, 4.6 + base_height + upper_floors * 1.5, 0), walls, true)
		upper.material_override = shell.material_override
		Geometry.facade(room.roof, upper_width, upper_depth, upper_floors, 4.6 + base_height, glass)
		Geometry.box(self, Vector3(width + 0.3, 0.2, depth + 0.3), Vector3(0, 4.6 + base_height, 0), trim)
	Geometry.box(self, Vector3(upper_width + 0.5, 0.4, upper_depth + 0.5), Vector3(0, height + 4.8, 0), trim)
	Geometry.box(self, Vector3(upper_width * 0.55, 2.4, upper_depth * 0.55), Vector3(0, height + 6.2, -1), walls)
	for x: float in [-width * 0.38, width * 0.38]:
		for side: float in [-1.0, 1.0]:
			var pilaster: MeshInstance3D = Geometry.box(self, Vector3(0.13, base_height, 0.14), Vector3(x, 4.6 + base_height / 2, side * (depth / 2 + 0.09)), trim)
			pilaster.material_override = Geometry.material(trim, 2)
		Geometry.box(self, Vector3(2.3, 0.7, 1.8), Vector3(x * 0.72, height + 5.35, upper_depth * 0.25), Color("788984"))
	if floors >= 20:
		Geometry.box(self, Vector3(width * 0.36, 4.5, depth * 0.36), Vector3(0, height + 9.5, -1), glass)
		Geometry.cylinder(self, 0.12, 5, Vector3(0, height + 13, -1), trim)
		roof_height = height + 15.5
	# Ground-level storefronts and a shaded entrance make the towers read as
	# buildings from the pavement, not just distant skyline boxes.
	var storefronts: Array[Transform3D] = []
	for x: float in [-width * 0.32, width * 0.32]:
		storefronts.append(Transform3D(Basis.IDENTITY, Vector3(x, 1.8, depth / 2.0 + 0.95)))
	if not automation_lobby:
		Geometry.boxes(self, Vector3(width * 0.24, 2.8, 0.06), storefronts, glass, 1)
	Geometry.box(self, Vector3(4.8, 0.2, 2), Vector3(0, 3.4, depth / 2.0 + 1.6), trim)
	if not tower_name.is_empty():
		var street_sign: Label3D = Geometry.label(self, tower_name, Vector3(0, 3.75, depth / 2.0 + 1.1), Color("e3ecec"), 24)
		street_sign.billboard = BaseMaterial3D.BILLBOARD_DISABLED
		street_sign.pixel_size = 0.012
	Geometry.security_camera(self, Vector3(width / 2 - 0.5, 3.6, depth / 2 + 1.1), "cctv-tower-%d-%d" % [int(global_position.x), int(global_position.z)], "Tower entrance CCTV")
	room.cover_upper_geometry()
