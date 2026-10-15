class_name ProcessSite
extends Node3D

const Geometry = preload("res://scripts/world/prototype_geometry.gd")
var entity_id := ""
const Interior = preload("res://scripts/world/walkable_interior.gd")
const Resident = preload("res://scenes/npcs/ResidentView.tscn")
var interior: WalkableInterior
var staff: ResidentView
var detailed := true
var _stream_timer := 0.0
var caption: Label3D

func build() -> void:
	add_to_group("process_sites")
	var facility: Dictionary = WorldService.get_entity(entity_id)
	position = Vector3(facility.location.x, 0, facility.location.z)
	add_to_group("dynamic_visuals")
	Geometry.box(self, Vector3(1.8, 0.12, 1.8), Vector3(0, 0.12, 0), Color("93a89e"))
	Geometry.box(self, Vector3(1.2, 1.9, 0.65), Vector3(0, 1.1, 0), Color("4e6972"), true, 3)
	Geometry.box(self, Vector3(0.95, 0.55, 0.03), Vector3(0, 1.45, 0.36), Color("649a9a"))
	Geometry.label(self, facility.name + "\nSERVICE MONITOR", Vector3(0, 4.2, 0), Color("e4eee7"), 24)
	caption = Geometry.label(self, "AVAILABLE", Vector3(0, 2.8, 0), Color("66dbc0"), 20)
	var offset: Vector3 = {"PWR-001": Vector3.ZERO, "TEL-001": Vector3(10, 0, -5), "HSP-001": Vector3(10, 0, -4)}[entity_id]
	interior = Interior.create(self, Vector3(10, 4.2, 6), offset, facility.name + " / Continuity office", "Office", "interior-sector-" + entity_id, entity_id)
	if entity_id != "HSP-001": interior.rotation.y = PI
	staff = Resident.instantiate()
	staff.entity_id = {"PWR-001": "r-kwesi", "TEL-001": "r-alex", "HSP-001": "r-esi"}[entity_id]
	var at: Vector3 = interior.outside()
	staff.position = at + Vector3.UP * 0.1
	staff.route = PackedVector3Array([at, at + Vector3(2, 0, 0)])
	staff.break_point = at + Vector3(2, 0, 1)
	staff.off_duty_point = at + Vector3(3, 0, 1)
	get_parent().add_child(staff)
	staff.assign_interior(interior, 0)

func interaction_position() -> Vector3:
	return global_position + Vector3(0, 0.1, 1.4)

func refresh() -> void:
	var values: Dictionary = WorldService.get_entity(entity_id).process_state
	caption.text = "%d%%  /  %s" % [values.service_capacity_pct, values.get("availability", values.get("water_supply_state", "AVAILABLE"))]
	caption.modulate = Color("f2af70") if int(values.service_capacity_pct) < 100 else Color("66dbc0")

func stream_at(viewpoint: Vector3) -> void:
	detailed = viewpoint.distance_squared_to(interior.global_position) < 32400
	interior.visible = detailed
	staff.visible = detailed
	staff.set_physics_process(detailed)
	# Room and staff colliders stay registered; only presentation work is suspended.

func _process(delta: float) -> void:
	_stream_timer -= delta
	if _stream_timer > 0 or interior == null: return
	_stream_timer = 0.5
	var player: Node3D = get_tree().get_first_node_in_group("research_player")
	var camera: Camera3D = get_viewport().get_camera_3d()
	if camera == null or player == null: return
	stream_at(camera.global_position if SceneCoordinator.mode == SceneCoordinator.Mode.OVERHEAD else player.global_position)
