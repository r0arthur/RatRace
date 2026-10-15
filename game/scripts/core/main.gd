extends Node3D

const Layout = preload("res://scripts/world/city_layout.gd")
const Catalog = preload("res://scripts/world/regional_catalog.gd")
const VISIBLE_FACILITIES: Array[String] = ["WTP-001", "AIC-001", "CIV-001"]
const SPAWN := Vector3(0, 0.2, 23)
var nearby: Node3D
var _prompt_timer := 0.0
@onready var player: ResearchPlayer = $Researcher
@onready var rig: ModeCamera = $ModeCamera
@onready var hud: DistrictHUD = $HUD

func _ready() -> void:
	rig.player = player
	WorldService.world_loaded.connect(_reset_views)
	hud.save_requested.connect(save)
	hud.load_requested.connect(load_saved)
	SaveService.presentation_restored.connect(_restore_presentation)
	hud.reset_requested.connect(reset_world)
	hud.shadows_changed.connect(func(value: bool) -> void: $Sun.shadow_enabled = value)
	hud.region_requested.connect(rig.show_region)
	hud.city_focus_requested.connect(rig.show_city)
	rig.region_view_changed.connect(hud.set_region_view)
	SceneCoordinator.update_mouse()
	if not WorldService.load_error.is_empty():
		hud.show_notice(WorldService.load_error)
	if "--integration-test" in OS.get_cmdline_user_args():
		var tests := load("res://tests/integration_test.gd").new() as Node
		add_child(tests)
		tests.call_deferred("run", self)

func _physics_process(delta: float) -> void:
	if SceneCoordinator.mode == SceneCoordinator.Mode.OVERHEAD:
		return
	_prompt_timer -= delta
	if _prompt_timer > 0: return
	_prompt_timer = 0.1
	nearby = find_nearby()
	if nearby == null:
		hud.set_prompt("Approach a resident or building  /  E")
	else:
		var entity: Dictionary = entity_information(nearby.entity_id)
		hud.set_prompt("E  %s %s" % ["Talk to" if nearby is ResidentView or nearby is CompanyEmployee or not PopulationModel.person(nearby.entity_id).is_empty() else "Inspect", entity.get("name", nearby.entity_id)])

func find_nearby() -> Node3D:
	var nearest: Node3D = null
	var distance := 4.0
	for group: String in ["residents", "facilities", "regional_sites", "regional_personnel", "surveillance_cameras", "robots", "ai_equipment", "construction_machines", "walkable_interiors", "company_buildings", "company_employees", "company_terminals", "facility_terminals", "process_sites", "region_markers"]:
		for node: Node3D in get_tree().get_nodes_in_group(group):
			if node is WalkableInterior and not node.owner_entity_id.is_empty(): continue
			var current: float = player.global_position.distance_to(node.interaction_position())
			if current < distance:
				nearest = node
				distance = current
	return nearest

func interact() -> void:
	if SceneCoordinator.overlay_open or SceneCoordinator.transitioning:
		return
	if SceneCoordinator.mode == SceneCoordinator.Mode.OVERHEAD:
		hud.refresh_inspector(SceneCoordinator.selected_entity_id)
		return
	nearby = find_nearby()
	if nearby == null:
		hud.show_notice("Move closer to a resident or building entrance.")
		return
	SceneCoordinator.select(nearby.entity_id)
	if nearby is ResidentView:
		hud.open_dialogue(nearby.entity_id)
	elif nearby is CompanyEmployee:
		hud.show_companies(WorldService.get_entity(nearby.entity_id).company_id, nearby.entity_id)
	elif not PopulationModel.person(nearby.entity_id).is_empty():
		hud.show_population(nearby.entity_id)
	elif nearby.is_in_group("company_terminals"):
		hud.show_companies(nearby.company_id)
	elif nearby.is_in_group("company_buildings"):
		hud.show_companies(nearby.entity_id)
	elif nearby.is_in_group("process_sites"):
		hud.show_sectors()
	elif nearby.is_in_group("region_markers"):
		hud.show_regions(nearby.entity_id)
	elif nearby.is_in_group("facility_terminals") or nearby.entity_id == "WTP-001":
		hud.show_facility()

func _input(event: InputEvent) -> void:
	if event.is_action_pressed("toggle_mode") and not event.is_echo() and not SceneCoordinator.overlay_open:
		SceneCoordinator.toggle_mode()
		get_viewport().set_input_as_handled()
	elif event.is_action_pressed("escape"):
		if SceneCoordinator.overlay_open:
			hud.close_overlay()
		else:
			hud.show_menu()
		get_viewport().set_input_as_handled()

func _unhandled_input(event: InputEvent) -> void:
	if event.is_echo() or SceneCoordinator.overlay_open:
		return
	if event.is_action_pressed("interact"):
		interact()
	elif event.is_action_pressed("inspect"):
		hud.toggle_inspector()
	elif event.is_action_pressed("timeline"):
		hud.toggle_timeline()
	elif event.is_action_pressed("community"):
		hud.show_community()
	elif event.is_action_pressed("companies"):
		hud.show_companies()
	elif event.is_action_pressed("research_lab"):
		hud.show_research()
	elif event.is_action_pressed("sector_operations"):
		hud.show_sectors()
	elif event.is_action_pressed("regional_operations"):
		hud.show_regions()
	elif event.is_action_pressed("world_builder"):
		hud.show_builder()
	elif event.is_action_pressed("facility_operations"):
		hud.show_facility()
	elif event.is_action_pressed("next_routine"):
		WorldService.advance_routine()
	elif event.is_action_pressed("pause_world"):
		WorldService.set_paused(not WorldService.paused)
	elif event.is_action_pressed("reset_world"):
		reset_world()
	elif event.is_action_pressed("save_world"):
		save()
	elif event.is_action_pressed("load_world"):
		load_saved()
	elif event.is_action_pressed("select_next"):
		var ids: Array = VISIBLE_FACILITIES.duplicate()
		for key: String in WorldService.adapter.builder.state.entries: ids.append("builder-" + key)
		var index: int = ids.find(SceneCoordinator.selected_entity_id)
		SceneCoordinator.select(ids[(index + 1) % ids.size()])
	elif event is InputEventMouseButton and event.pressed and event.button_index == MOUSE_BUTTON_LEFT:
		var at: Vector2 = get_viewport().get_mouse_position()
		if SceneCoordinator.mode == SceneCoordinator.Mode.IMMERSIVE and Input.mouse_mode == Input.MOUSE_MODE_CAPTURED:
			at = get_viewport().get_visible_rect().size / 2
		select_at(at)

func select_at(screen_position: Vector2) -> String:
	var origin: Vector3 = rig.camera.project_ray_origin(screen_position)
	var direction: Vector3 = rig.camera.project_ray_normal(screen_position)
	var ray := PhysicsRayQueryParameters3D.create(origin, origin + direction * 4500, 11)
	var hit: Dictionary = get_world_3d().direct_space_state.intersect_ray(ray)
	if hit.is_empty():
		return ""
	var node: Node = hit.collider
	while node != null:
		if node.is_in_group("builder_facilities"):
			SceneCoordinator.select(node.entity_id)
			return node.entity_id
		if node is CompanyEmployee or node.is_in_group("company_buildings") or node.is_in_group("company_terminals") or node.is_in_group("region_markers"):
			SceneCoordinator.select(node.entity_id)
			return node.entity_id
		if node is WalkableInterior and node.owner_entity_id.is_empty():
			SceneCoordinator.select(node.entity_id)
			return node.entity_id
		if node is FacilityView or node is ResidentView or node.is_in_group("regional_sites") or node.is_in_group("regional_personnel") or node.is_in_group("surveillance_cameras") or node.is_in_group("robots") or node.is_in_group("ai_equipment") or node.is_in_group("construction_machines") or node.is_in_group("facility_terminals") or node.is_in_group("process_sites"):
			SceneCoordinator.select(node.entity_id)
			return node.entity_id
		node = node.get_parent()
	return ""

func reset_world() -> void:
	if WorldService.reset_to_seed():
		hud.show_notice("World restored to seed. Events cleared.")

func _reset_views() -> void:
	player.position = SPAWN
	player.velocity = Vector3.ZERO
	player.last_safe_position = SPAWN
	for resident: ResidentView in get_tree().get_nodes_in_group("residents"):
		resident.reset_pose()
	rig.reset_rig()
	SceneCoordinator.select("")

func presentation_snapshot() -> Dictionary:
	var poses: Dictionary = {}
	for resident: ResidentView in get_tree().get_nodes_in_group("residents"):
		poses[resident.entity_id] = {"position": _vector_array(resident.position), "waypoint": resident.waypoint}
	var company_poses: Dictionary = {}
	for employee: CompanyEmployee in get_tree().get_nodes_in_group("company_employees"):
		company_poses[employee.entity_id] = _vector_array(employee.global_position)
	return {"player": _vector_array(player.position), "residents": poses, "company_employees": company_poses, "selected_entity_id": SceneCoordinator.selected_entity_id, "camera_yaw": rig.yaw, "camera_pitch": rig.pitch}

func _vector_array(value: Vector3) -> Array[float]:
	return [value.x, value.y, value.z]

func save() -> void:
	SaveService.save_world(presentation_snapshot())

func load_saved() -> void:
	var result: Dictionary = SaveService.load_world()
	if not result.get("ok", false):
		return
	_restore_presentation(result.presentation)

func _restore_presentation(saved: Dictionary) -> void:
	player.position = _safe_position(saved.get("player", []), SPAWN)
	var poses: Dictionary = saved.get("residents", {}) if saved.get("residents", {}) is Dictionary else {}
	for resident: ResidentView in get_tree().get_nodes_in_group("residents"):
		var pose: Dictionary = poses.get(resident.entity_id, {}) if poses.get(resident.entity_id, {}) is Dictionary else {}
		resident.position = _safe_position(pose.get("position", []), resident.start_position)
		resident.waypoint = 0
		resident.call("_refresh_activity")
	var selected: String = str(saved.get("selected_entity_id", ""))
	var company_poses: Dictionary = saved.get("company_employees", {}) if saved.get("company_employees", {}) is Dictionary else {}
	for employee: CompanyEmployee in get_tree().get_nodes_in_group("company_employees"):
		employee.restore_pose(_safe_position(company_poses.get(employee.entity_id, []), employee.spawn_position))
	if not entity_information(selected).is_empty():
		SceneCoordinator.select(selected)
	rig.yaw = float(saved.get("camera_yaw", 0))
	rig.pitch = clampf(float(saved.get("camera_pitch", -0.28)), -0.9, 0.1)

func entity_information(entity_id: String) -> Dictionary:
	var entity: Dictionary = WorldService.get_entity(entity_id)
	return Catalog.lookup(get_tree(), entity_id) if entity.is_empty() else entity

func _safe_position(value: Variant, fallback: Vector3) -> Vector3:
	if not value is Array or value.size() != 3:
		return fallback
	for coordinate: Variant in value:
		if not coordinate is float and not coordinate is int:
			return fallback
		if not is_finite(float(coordinate)):
			return fallback
	return Layout.safe_position(Vector3(value[0], value[1], value[2]))
