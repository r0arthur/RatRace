class_name RegionMarker
extends Node3D

const Geometry = preload("res://scripts/world/prototype_geometry.gd")
var entity_id := ""
var caption: Label3D

func build(config: Dictionary) -> void:
	entity_id = config.id
	position = Vector3(config.center[0], 0, config.center[2])
	add_to_group("region_markers")
	Geometry.cylinder(self, 1.2, 0.2, Vector3(0, 5.9, 0), Color("66dbc0"))
	caption = Geometry.label(self, config.name, Vector3(0, 9, 0), Color("66dbc0"), 24)
	caption.no_depth_test = true
	caption.pixel_size = 0.09
	caption.visibility_range_end = 2400
	var body := StaticBody3D.new()
	body.collision_layer = 2
	var shape := CollisionShape3D.new()
	var sphere := SphereShape3D.new()
	sphere.radius = 1.5
	shape.shape = sphere
	body.position.y = 6
	body.add_child(shape)
	add_child(body)

func refresh(row: Dictionary) -> void:
	caption.text = "%s / %s\nCare %d%% / Business %d%%" % [row.name, "LIVE CORE" if row.mode == "linked_core" else row.status, row.values.capacities.healthcare, row.values.capacities.business]
	caption.modulate = Color("f2af70") if row.status == "DEGRADED" else Color("66dbc0")

func interaction_position() -> Vector3:
	return global_position
