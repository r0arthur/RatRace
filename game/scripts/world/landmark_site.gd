@tool
extends Node3D

const Geometry = preload("res://scripts/world/prototype_geometry.gd")
@export var entity_id := "landmark-local"
@export var site_name := "Regional landmark"
@export var category := "Regional development"
@export var status := "LOCAL DEMO"
@export var community := ""
@export var footprint := Vector2(36, 34)
@export_multiline var description := "Fictional regional site."
var roof_height := 0.0
var _selection: MeshInstance3D

func _ready() -> void:
	add_to_group("regional_sites")
	add_to_group("regional_destinations")
	_build()
	var sign: Label3D = Geometry.label(self, site_name, Vector3(0, 6, footprint.y / 2 + 1), Color("eadfbb"), 26)
	sign.visibility_range_end = 240
	_selection = Geometry.box(self, Vector3(footprint.x + 1, 0.025, 1), Vector3(0, 0.13, footprint.y / 2 + 1), Color("6cc7b2"))
	_selection.visible = false
	_selection.add_to_group("dynamic_visuals")
	Geometry.box(self, Vector3(0.16, 4.2, 0.16), Vector3(footprint.x / 2 - 1, 2.1, footprint.y / 2), Color("5e7984"))
	Geometry.security_camera(self, Vector3(footprint.x / 2 - 1, 4.2, footprint.y / 2), "cctv-" + entity_id, site_name + " Gate CCTV")
	if not Engine.is_editor_hint():
		SceneCoordinator.selection_changed.connect(func(id: String) -> void: _selection.visible = id == entity_id)

func _build() -> void:
	pass

func information() -> Dictionary:
	return {"id": entity_id, "name": site_name, "category": category, "status": status, "description": description, "community": community, "ot_sector": "", "record_kind": "site"}

func interaction_position() -> Vector3:
	return global_position + Vector3(0, 0, footprint.y / 2 + 3)
