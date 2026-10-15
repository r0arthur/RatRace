extends Node3D

const Geometry = preload("res://scripts/world/prototype_geometry.gd")
var entity_id := ""
var company_id := ""
var terminal_kind := "Reception"

func _ready() -> void:
	add_to_group("company_terminals")
	Geometry.box(self, Vector3(0.85, 0.9, 0.5), Vector3(0, 0.5, 0), Color("506d7a"), true, 3)
	Geometry.box(self, Vector3(0.9, 0.6, 0.09), Vector3(0, 1.25, 0), Color("76bcbb"))
	Geometry.label(self, terminal_kind + "\nE  RESEARCH TERMINAL", Vector3(0, 1.95, 0), Color("b6dccd"), 17).visibility_range_end = 20

func interaction_position() -> Vector3:
	return global_position + Vector3(0, 0, 0.9)

func information() -> Dictionary:
	return {"id": entity_id, "name": terminal_kind + " Terminal", "category": "Company research terminal", "status": "AVAILABLE", "description": "Company services, employee tools, model profiles and synthetic incident workflows.", "company_id": company_id}
