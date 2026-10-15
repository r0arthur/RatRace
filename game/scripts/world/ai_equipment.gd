@tool
extends Node3D

const Geometry = preload("res://scripts/world/prototype_geometry.gd")
@export var entity_id := "equipment-local"
@export var equipment_name := "AI equipment"
@export_enum("Edge compute", "Workstation", "Machine vision") var equipment_kind := 0
@export var site_id := ""

func _ready() -> void:
	add_to_group("ai_equipment")
	match equipment_kind:
		0: _rack()
		1: _workstation()
		2: _vision()
	for child: Node in get_children():
		if child is GeometryInstance3D:
			child.visibility_range_end = 200.0

func information() -> Dictionary:
	var purpose: String = ["Compute cabinet for local inspection and equipment monitoring.", "Operator desk for reviewing robot and equipment activity.", "Visual inspection station beside an assembly or handling bay."][equipment_kind]
	return {"id": entity_id, "name": equipment_name, "category": "AI equipment / " + ["Edge compute", "Workstation", "Machine vision"][equipment_kind], "status": "DEMO EQUIPMENT", "description": purpose + " Demonstration hardware with mock displays and no active AI service.", "site_id": site_id, "record_kind": "equipment"}

func interaction_position() -> Vector3:
	return global_position + global_basis.z * 1.3

func _rack() -> void:
	Geometry.box(self, Vector3(0.95, 2.3, 0.85), Vector3(0, 1.15, 0), Color("3b5868"), true, 3)
	Geometry.box(self, Vector3(0.82, 2.06, 0.04), Vector3(0, 1.18, 0.46), Color("233d4d"))
	var trays: Array[Transform3D] = []
	var lights: Array[Transform3D] = []
	for index: int in range(7):
		trays.append(Transform3D(Basis.IDENTITY, Vector3(0, 0.4 + index * 0.25, 0.49)))
		lights.append(Transform3D(Basis.IDENTITY, Vector3(0.28, 0.4 + index * 0.25, 0.52)))
	Geometry.boxes(self, Vector3(0.7, 0.16, 0.04), trays, Color("607f8d")).visibility_range_end = 200
	Geometry.boxes(self, Vector3(0.06, 0.07, 0.025), lights, Color("67d5b0")).visibility_range_end = 200
	Geometry.label(self, "EDGE COMPUTE", Vector3(0, 2.65, 0), Color("a7d8cb"), 18).visibility_range_end = 35

func _workstation() -> void:
	Geometry.box(self, Vector3(1.8, 0.15, 0.95), Vector3(0, 0.9, 0), Color("7c959a"), true, 3)
	for x: float in [-0.72, 0.72]:
		Geometry.box(self, Vector3(0.12, 0.85, 0.65), Vector3(x, 0.43, 0), Color("527081"))
	Geometry.box(self, Vector3(0.15, 0.35, 0.15), Vector3(0, 1.15, -0.15), Color("3c596d"))
	Geometry.box(self, Vector3(1.2, 0.8, 0.12), Vector3(0, 1.6, -0.15), Color("294c62"), true, 2)
	Geometry.box(self, Vector3(1.05, 0.63, 0.03), Vector3(0, 1.6, -0.07), Color("59a99f"))
	Geometry.box(self, Vector3(0.75, 0.06, 0.25), Vector3(0, 1.01, 0.22), Color("365567"))
	var label: Label3D = Geometry.label(self, "AI / LOCAL DEMO", Vector3(0, 2.25, 0), Color("b8ded1"), 18)
	label.visibility_range_end = 35

func _vision() -> void:
	Geometry.box(self, Vector3(0.65, 0.16, 0.65), Vector3(0, 0.08, 0), Color("537581"), true, 3)
	Geometry.box(self, Vector3(0.12, 2.5, 0.12), Vector3(0, 1.35, 0), Color("759599"))
	Geometry.box(self, Vector3(0.5, 0.36, 0.6), Vector3(0, 2.65, 0.1), Color("a9c5bd"), true, 2)
	Geometry.box(self, Vector3(0.28, 0.2, 0.04), Vector3(0, 2.65, 0.43), Color("31596e"))
	Geometry.label(self, "VISION / QUALITY", Vector3(0, 3.1, 0), Color("a7d8cb"), 18).visibility_range_end = 35
