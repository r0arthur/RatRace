class_name BuilderFacility
extends Node3D

const Geometry = preload("res://scripts/world/prototype_geometry.gd")
const Interior = preload("res://scripts/world/walkable_interior.gd")
var entity_id := ""
var record: Dictionary
var interior: WalkableInterior
var caption: Label3D
var highlight: MeshInstance3D

func _ready() -> void:
	add_to_group("facilities")
	add_to_group("builder_facilities")
	record = WorldService.get_entity(entity_id)
	position = Vector3(record.location.x, 0, record.location.z)
	var accent: Color = {"traditional": Color("e6b965"), "hybrid": Color("53c7b0"), "ai_native": Color("a59bea")}[record.facility_type]
	Geometry.box(self, Vector3(16, 0.10, 13), Vector3(0, 0.04, 1), Color("abb4ab"))
	interior = Interior.create(self, Vector3(14, 4.5, 8), Vector3.ZERO, record.name + " / Staff office", "Office", "interior-" + entity_id, entity_id)
	Geometry.box(interior.roof, Vector3(14.6, 0.28, 8.6), Vector3(0, 4.62, 0), Color("294350"))
	Geometry.box(self, Vector3(13, 0.65, 0.10), Vector3(0, 3.85, 4.2), accent)
	Geometry.label(self, record.name, Vector3(0, 5.5, 2), Color.WHITE, 24)
	caption = Geometry.label(self, "%s / CORE AI: %d\nAI STAFF: %d" % [record.facility_type.to_upper(), record.model_service_ids.size(), record.resident_ids.size()], Vector3(0, 4.85, 4.6), accent, 16)
	var ring := TorusMesh.new()
	ring.inner_radius = 9.0
	ring.outer_radius = 9.12
	ring.rings = 32
	ring.ring_segments = 5
	highlight = Geometry.mesh(self, ring, Vector3(0, 0.14, 0), accent)
	SceneCoordinator.selection_changed.connect(func(id: String) -> void: highlight.visible = id == entity_id)
	highlight.visible = SceneCoordinator.selected_entity_id == entity_id
	interior.cover_upper_geometry()

func interaction_position() -> Vector3:
	return global_position + Vector3(0, 0.2, 5.5)

func _process(_delta: float) -> void:
	var current: Dictionary = WorldService.get_entity(entity_id)
	if current.is_empty(): return
	caption.text = "%s / CORE AI: %d\nAI STAFF: %d / SERVICE: %d%%" % [current.facility_type.to_upper(), current.model_service_ids.size(), current.resident_ids.size(), current.process_state.get("service_capacity_pct", 100)]
