@tool
class_name FacilityView
extends Node3D

const Geometry = preload("res://scripts/world/prototype_geometry.gd")
const Industrial = preload("res://scripts/world/industrial_details.gd")
const Interior = preload("res://scripts/world/walkable_interior.gd")
const Seed = preload("res://scripts/data/world_seed.gd")
const Display = preload("res://scripts/facilities/plant_display.gd")
@export var entity_id := "WTP-001"
var record: Dictionary = {}
var entrance := Vector3.ZERO
var _highlight: MeshInstance3D
var _status_label: Label3D
var interior: WalkableInterior
var _water: Array[MeshInstance3D] = []
var _flow: Node3D
var _flow_speed := 1.0

func _ready() -> void:
	var source: Dictionary = Seed.read_json("res://data/world_seed.json")
	for facility: Dictionary in source.get("facilities", []):
		if facility.id == entity_id:
			record = facility
	if record.is_empty():
		push_error("Unknown facility: " + entity_id)
		return
	position = Vector3(record.location.x, record.location.y, record.location.z)
	entrance = position + Vector3(0, 0, 7)
	add_to_group("facilities")
	_build()
	if not Engine.is_editor_hint():
		SceneCoordinator.selection_changed.connect(_on_selection)
		WorldService.world_loaded.connect(_refresh)
		WorldService.facilities_changed.connect(_refresh)
		_refresh()

func _build() -> void:
	var slate := Color("294350")
	var stone := Color("c9c8b7")
	var accent := Color("53c7b0")
	match record.facility_type:
		"traditional": accent = Color("e6b965")
		"ai_native": accent = Color("a59bea")
	Geometry.box(self, Vector3(15, 0.12, 12), Vector3(0, 0.04, 0), Color("abb4ab"))
	match entity_id:
		"WTP-001":
			Industrial.enrich_water_core(self)
			interior = Interior.create(self, Vector3(9, 4, 7), Vector3(1, 0, 0), "AquaCore operations and engineering", "Office", "interior-WTP-001", entity_id, stone)
			Display.create(interior)
			Geometry.box(self, Vector3(9.5, 0.3, 7.5), Vector3(1, 4.1, 0), slate)
			Geometry.box(self, Vector3(8.5, 0.9, 0.08), Vector3(1, 2.7, 3.56), slate)
			for x: float in [-5.2, -1.8]:
				Geometry.cylinder(self, 1.45, 2.1, Vector3(x, 1.05, -5.2), Color("b2c9ca"), true)
				var water: MeshInstance3D = Geometry.cylinder(self, 1.30, 0.08, Vector3(x, 2.15, -5.2), Color("428eaa"))
				water.add_to_group("dynamic_visuals")
				_water.append(water)
			Geometry.box(self, Vector3(2, 0.5, 6), Vector3(-5.5, 0.3, 0.5), slate, true, 3)
			Geometry.box(self, Vector3(1.7, 0.05, 5.7), Vector3(-5.5, 0.58, 0.5), Color("428eaa"))
			_flow = Node3D.new()
			_flow.position = Vector3(-5.5, 0.68, 0.5)
			_flow.add_to_group("dynamic_visuals")
			add_child(_flow)
			for index: int in range(3):
				Geometry.box(_flow, Vector3(1.35, 0.03, 0.12), Vector3(0, 0, index * 1.5 - 1.5), Color("88ccda"))
			# Industrial control tower contrasts with the neighboring office skyline.
			Geometry.box(self, Vector3(3.4, 9, 3.4), Vector3(3.6, 8.7, -1), slate, true, 3)
			Geometry.box(self, Vector3(4.2, 2.6, 4.2), Vector3(3.6, 13.5, -1), Color("75afb5"), true, 3)
			Geometry.box(self, Vector3(4.6, 0.3, 4.6), Vector3(3.6, 15, -1), accent)
		"AIC-001":
			interior = Interior.create(self, Vector3(14, 4.8, 8), Vector3.ZERO, "NovaMind staff office", "Office", "interior-AIC-001", entity_id, slate)
			Geometry.box(self, Vector3(14.8, 0.3, 8.8), Vector3(0, 4.9, 0), accent)
			Geometry.box(self, Vector3(11, 42, 7), Vector3(0, 26, -0.6), Color("47677c"), true, 3)
			var shaft := Node3D.new()
			interior.roof.add_child(shaft)
			shaft.position.z = -0.6
			Geometry.facade(shaft, 11, 7, 14, 5, Color("85bcc9"))
			for x: float in [-5.55, 5.55]:
				Geometry.box(self, Vector3(0.26, 42, 7.2), Vector3(x, 26, -0.6), accent)
			Geometry.box(self, Vector3(11.8, 0.5, 7.8), Vector3(0, 47.1, -0.6), accent)
			Geometry.box(self, Vector3(7, 5, 5), Vector3(0, 49.8, -0.6), Color("799ba3"))
			Geometry.box(self, Vector3(7.5, 0.35, 5.5), Vector3(0, 52.5, -0.6), accent)
			Geometry.cylinder(self, 0.12, 7, Vector3(0, 56, -0.6), accent)
			for side: float in [-1.0, 1.0]:
				Geometry.box(self, Vector3(2.5, 2.7, 0.1), Vector3(side * 5, 1.6, 4.08), Color("75afb5"))
			Geometry.box(self, Vector3(5.2, 0.22, 2.2), Vector3(0, 3.3, 4.9), accent)
		"CIV-001":
			interior = Interior.create(self, Vector3(13, 4.5, 8), Vector3.ZERO, "City services office", "Office", "interior-CIV-001", entity_id, stone)
			Geometry.box(self, Vector3(14, 0.4, 9), Vector3(0, 4.7, 0), slate)
			for x: float in [-4.5, -2.5, 2.5, 4.5]:
				Geometry.box(self, Vector3(0.4, 3.2, 0.4), Vector3(x, 1.6, 4.4), Color("e5dfcc"), true, 3)
			Geometry.box(self, Vector3(12, 0.3, 2), Vector3(0, 3.7, 4.6), slate)
			Geometry.box(self, Vector3(9, 27, 6), Vector3(0, 18.3, -0.6), Color("bab9a7"), true, 3)
			var shaft := Node3D.new()
			interior.roof.add_child(shaft)
			shaft.position.z = -0.6
			Geometry.facade(shaft, 9, 6, 9, 4.8, Color("678c9c"))
			for x: float in [-4.6, 4.6]:
				Geometry.box(self, Vector3(0.35, 27, 6.3), Vector3(x, 18.3, -0.6), Color("ded9c4"))
			Geometry.box(self, Vector3(10, 0.6, 7), Vector3(0, 32.1, -0.6), accent)
			Geometry.box(self, Vector3(5, 4, 4), Vector3(0, 34.4, -0.6), slate)
			Geometry.box(self, Vector3(5.5, 0.3, 4.5), Vector3(0, 36.5, -0.6), accent)
	# Entrance labels remain at pedestrian height; a separate rooftop label
	# identifies the towers from control mode.
	Geometry.label(self, record.name, Vector3(0, 6.3, 5.5), Color.WHITE, 32)
	_status_label = Geometry.label(self, "%s  /  NORMAL" % record.facility_type.to_upper(), Vector3(0, 5.35, 5.5), accent, 22)
	var roof_height: float = {"WTP-001": 17.0, "AIC-001": 60.5, "CIV-001": 39.0}[entity_id]
	var rooftop: Label3D = Geometry.label(self, {"WTP-001": "AQUACORE", "AIC-001": "NOVAMIND", "CIV-001": "CITY OFFICE"}[entity_id], Vector3(0, roof_height, 0), accent, 32)
	rooftop.visibility_range_begin = 65.0
	Geometry.cylinder(self, 0.3, 0.06, Vector3(0, 0.13, 6.9), accent)
	var ring := TorusMesh.new()
	ring.inner_radius = 8.7
	ring.outer_radius = 8.86
	ring.rings = 32
	ring.ring_segments = 6
	_highlight = Geometry.mesh(self, ring, Vector3(0, 0.17, 0), accent)
	_highlight.visible = false
	_highlight.add_to_group("dynamic_visuals")
	Geometry.security_camera(self, Vector3(5.4, 3.8, 4.3 if entity_id != "WTP-001" else 3.8), "cctv-" + entity_id, record.name + " CCTV")
	interior.cover_upper_geometry()

func _on_selection(selected_id: String) -> void:
	_highlight.visible = selected_id == entity_id

func _refresh() -> void:
	var current: Dictionary = WorldService.get_entity(entity_id)
	_status_label.text = "%s  /  %s" % [record.facility_type.to_upper(), current.get("status", "UNKNOWN")]
	if entity_id != "WTP-001" and current.get("process_state", {}).has("service_capacity_pct"):
		_status_label.text += " / %d%%" % int(current.process_state.service_capacity_pct)
	if entity_id == "WTP-001" and current.has("process_state"):
		_status_label.text += " / " + current.process_state.mode.replace("_", " ")
		_status_label.modulate = Color("efb477") if int(current.process_state.service_capacity_pct) < 100 else Color("66dbc0")
		_flow_speed = float(current.process_state.service_capacity_pct) / 100
		for water: MeshInstance3D in _water:
			water.position.y = 1.5 + float(current.process_state.storage_level_pct) / 80.0 * 0.65
	_on_selection(SceneCoordinator.selected_entity_id)

func _process(delta: float) -> void:
	if Engine.is_editor_hint() or _flow == null or WorldService.paused: return
	for wave: Node3D in _flow.get_children():
		wave.position.z = wrapf(wave.position.z + delta * _flow_speed * 0.7, -2.6, 2.6)

func interaction_position() -> Vector3:
	return entrance
