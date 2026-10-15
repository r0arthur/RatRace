@tool
class_name PlantDisplay
extends Node3D

const Geometry = preload("res://scripts/world/prototype_geometry.gd")
var entity_id := "WTP-001"
var _readings: Label3D
var _status: Label3D
var _bars: Dictionary = {}
var _lights: Array[MeshInstance3D] = []

static func create(room: WalkableInterior) -> PlantDisplay:
	var display := PlantDisplay.new()
	display.name = "OperationsHMI"
	room.furnishings.add_child(display)
	display._build()
	if not Engine.is_editor_hint(): display._refresh()
	return display

func _ready() -> void:
	add_to_group("facility_terminals")
	add_to_group("dynamic_visuals")
	if not Engine.is_editor_hint():
		WorldService.facilities_changed.connect(_refresh)
		WorldService.world_loaded.connect(_refresh)

func _label(text: String, at: Vector3, size: int, color: Color = Color("d9eee7")) -> Label3D:
	var result: Label3D = Geometry.label(self, text, at, color, size)
	result.billboard = BaseMaterial3D.BILLBOARD_DISABLED
	result.pixel_size = 0.0045
	result.outline_size = 2
	result.visibility_range_end = 40
	return result

func _build() -> void:
	Geometry.box(self, Vector3(4.4, 1.75, 0.14), Vector3(0.9, 2.83, -3.24), Color("273c49"), true, 3)
	Geometry.box(self, Vector3(4.2, 1.55, 0.025), Vector3(0.9, 2.83, -3.14), Color("102b36"))
	_label("AQUACORE  /  OPERATIONS", Vector3(0.9, 3.45, -3.1), 40, Color("66dbc0"))
	_status = _label("NORMAL / CONTROL INDEPENDENT", Vector3(0.9, 3.15, -3.1), 30)
	_readings = _label("SERVICE 100%   HEALTH 100%   STORAGE 80%\nGRID  /  COMMS ONLINE", Vector3(0.9, 2.38, -3.1), 30)
	for index: int in range(3):
		var bar: MeshInstance3D = Geometry.box(self, Vector3(1.1, 0.12, 0.04), Vector3(-0.5 + index * 1.4, 2.83, -3.08), Color("66dbc0"))
		_bars[["service_capacity_pct", "equipment_health_pct", "storage_level_pct"][index]] = bar
		_lights.append(Geometry.cylinder(self, 0.075, 0.08, Vector3(-0.5 + index * 1.4, 3.03, -3.02), Color("66dbc0")))
	# A visitor-facing terminal sits beside the entrance aisle, clear of desk routes.
	Geometry.box(self, Vector3(1.15, 0.85, 0.45), Vector3(-0.6, 0.51, 2.53), Color("829ca0"), true, 3)
	Geometry.box(self, Vector3(0.9, 0.52, 0.08), Vector3(-0.6, 1.23, 2.53), Color("254653"))
	Geometry.box(self, Vector3(0.8, 0.42, 0.02), Vector3(-0.6, 1.23, 2.59), Color("66c4b2"))
	_label("E  OPERATIONS", Vector3(-0.6, 1.65, 2.6), 23, Color("294350"))
	_label("RECEPTION / ENGINEERING", Vector3(0, 3.62, 3.35), 19, Color("334e59"))

func _refresh() -> void:
	if _readings == null: return
	var current: Dictionary = WorldService.get_entity(entity_id)
	if current.is_empty(): return
	var values: Dictionary = current.process_state
	_status.text = values.mode.replace("_", " ") + " / " + ("ADVISORY ONLINE" if WorldService.adapter.facilities.state.advisory_enabled else "CONVENTIONAL CONTROL")
	_readings.text = "SERVICE %d%%   HEALTH %d%%   STORAGE %d%%\n%s  /  COMMS %s" % [values.service_capacity_pct, values.equipment_health_pct, values.storage_level_pct, values.electrical_supply_state, values.comms_state]
	_status.modulate = Color("f2af70") if int(values.service_capacity_pct) < 100 else Color("66dbc0")
	var index := 0
	for key: String in _bars:
		_bars[key].scale.x = maxf(0.01, float(values[key]) / 100)
		_lights[index].material_override = Geometry.material(Color("e99f67") if int(values[key]) < 75 else Color("66dbc0"))
		index += 1

func interaction_position() -> Vector3:
	return to_global(Vector3(-0.6, 0.1, 3.1))
