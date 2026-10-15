extends Node

const Main = preload("res://scenes/core/Main.tscn")
const Fixture = preload("res://scripts/builder/builder_fixture.gd")
const Seed = preload("res://scripts/data/world_seed.gd")
const Local = preload("res://scripts/core/local_world_adapter.gd")
const Remote = preload("res://scripts/core/remote_world_adapter.gd")
var checks := 0
var failures := 0
var remote := Remote.new()
var backend := Local.new()
var main: Node3D

func _ready() -> void:
	call_deferred("_run")

func check(ok: bool, message: String) -> void:
	checks += 1
	if ok: print("PASS ", message)
	else:
		failures += 1
		push_error("FAIL " + message)

func _packet() -> Dictionary:
	var saved: Dictionary = backend.snapshot()
	saved.merge({"paused": true, "simulation_speed": 1, "clock_remainder": 0.0})
	return {"schema_version": "1.0", "authority_id": "builder-scene", "generation": 0, "snapshot": saved}

func _ack() -> void:
	var command: Dictionary = remote._queue.pop_front()
	command.payload.expected_revision = backend.revision
	var result: Dictionary = backend.submit_action(command.payload)
	var packet: Dictionary = _packet()
	packet.merge({"kind": "result", "request_id": command.request_id, "result": result})
	remote._handle(packet)

func _run() -> void:
	get_tree().create_timer(55).timeout.connect(func() -> void: get_tree().quit(1))
	WorldService.set_paused(true)
	main = Main.instantiate()
	add_child(main)
	await get_tree().physics_frame
	await get_tree().physics_frame
	var space := main.get_world_3d().direct_space_state
	for plot: Dictionary in Fixture.catalog().plots:
		var shape := BoxShape3D.new()
		shape.size = Vector3(14.5, 3, 8.5)
		var query := PhysicsShapeQueryParameters3D.new()
		query.shape = shape
		query.collision_mask = 1
		query.transform.origin = Vector3(plot.x, 2.1, plot.z)
		var collisions: Array = space.intersect_shape(query)
		check(collisions.is_empty(), plot.name + " has a clear reserved building footprint")
		if not collisions.is_empty():
			for collision: Dictionary in collisions: print("PLOT_COLLISION ", plot.id, " ", collision.collider.get_path())
	main.hud.show_menu()
	await get_tree().process_frame
	check(main.hud.menu.size.y <= get_viewport().get_visible_rect().size.y, "scrolling menu keeps builder access and settings within the viewport")
	main.hud.close_overlay()
	var key := InputEventKey.new()
	key.keycode = KEY_G
	key.physical_keycode = KEY_G
	key.pressed = true
	Input.parse_input_event(key)
	key = key.duplicate() as InputEventKey
	key.pressed = false
	Input.parse_input_event(key)
	await get_tree().process_frame
	await get_tree().process_frame
	check(main.hud.builder != null and main.hud.builder.visible, "G opens the builder from the walkable world")
	var panel: BuilderPanel = main.hud.builder
	check(panel.size.x <= get_viewport().get_visible_rect().size.x and panel.size.y <= get_viewport().get_visible_rect().size.y, "builder form fits the configured viewport")
	check(Fixture.signature(panel.draft()) == Fixture.signature(Fixture.example()), "bank example is editable in the form")
	panel.validate_draft()
	check(panel.result_label.text.contains("Core models: 0") and panel.result_label.text.contains("AI staff: 2"), "draft review distinguishes core services from employee brains")
	var before: Dictionary = WorldService.snapshot()
	check(WorldService.snapshot() == before and get_tree().get_nodes_in_group("builder_facilities").is_empty(), "draft validation creates no scenery or domain state")
	panel.place_draft()
	await get_tree().physics_frame
	check(get_tree().get_nodes_in_group("builder_facilities").size() == 1, "confirmed placement creates a building")
	var bank: BuilderFacility = get_tree().get_first_node_in_group("builder_facilities")
	check(bank.caption.text.contains("TRADITIONAL / CORE AI: 0") and bank.caption.text.contains("AI STAFF: 2"), "building sign preserves the conventional bank classification")
	check(bank.interior.stations.size() == 4, "created bank has a furnished walkable staff interior")
	var supported := true
	var clear := true
	var capsule := CapsuleShape3D.new()
	capsule.radius = 0.31
	capsule.height = 1.8
	for index: int in range(4):
		var path: PackedVector3Array = bank.interior.station_path(index)
		for at: Vector3 in path:
			if space.intersect_ray(PhysicsRayQueryParameters3D.create(at + Vector3.UP, at - Vector3.UP, 1)).is_empty(): supported = false
		for step: int in range(path.size() - 1):
			var sweep := PhysicsShapeQueryParameters3D.new()
			sweep.shape = capsule
			sweep.collision_mask = 1
			sweep.transform.origin = path[step] + Vector3.UP * 0.9
			sweep.motion = path[step + 1] - path[step]
			if space.cast_motion(sweep)[0] < 0.99: clear = false
	check(supported and clear, "bank doorway and all four workstations have floors and capsule clearance")
	var staff: Array[ResidentView] = []
	for actor: ResidentView in get_tree().get_nodes_in_group("residents"):
		if actor.entity_id.begins_with("resident-builder-"): staff.append(actor)
	check(staff.size() == 2 and staff[0].workplace == bank.interior, "AI staff receive bodies and the correct workplace")
	main.hud.close_overlay()
	main.player.global_position = staff[0].global_position + Vector3(0, 0, 0.6)
	main.interact()
	check(main.hud.dialogue.visible and main.hud.resident_id == staff[0].entity_id, "walking to new staff and pressing E opens ordinary conversation")
	main.hud.dialogue_action("report")
	check(WorldService.adapter.society.tickets.size() == 1 and WorldService.adapter.society.tickets.values()[0].facility_id == bank.entity_id, "new staff create a scoped synthetic review ticket")
	check(WorldService.get_entity("WTP-001").process_state.service_capacity_pct == 100 and WorldService.get_entity(bank.entity_id).process_state.service_capacity_pct == 100, "bank conversation cannot change plant or bank process state")
	main.hud.close_overlay()
	WorldService.advance_minutes(3)
	check(WorldService.adapter.society.tickets.values()[0].status == "ACKNOWLEDGED", "new reviewer participates in existing society responses")
	SceneCoordinator.reduce_motion = true
	main.rig.show_city(bank.global_position)
	await get_tree().create_timer(0.3).timeout
	await get_tree().physics_frame
	var screen: Vector2 = main.rig.camera.unproject_position(bank.global_position + Vector3(6, 3, 4))
	var picked: String = main.select_at(screen)
	check(picked == bank.entity_id, "overhead selection identifies the created bank: " + picked)
	check(main.hud.inspector_text.text.contains("traditional") and main.hud.inspector_text.text.contains("Core model services: 0"), "overhead inspector agrees with the bank sign")
	check(main.hud.builder_destinations.item_count == 1 and get_tree().get_nodes_in_group("builder_dependency_links").size() == 2, "placed building and configured links are reachable from overhead controls")
	main.hud.show_builder()
	panel.export_fixture()
	var exported: Dictionary = JSON.parse_string(FileAccess.get_file_as_string(panel.EXPORT_PATH))
	check(Fixture.signature(exported) == Fixture.signature(Fixture.example()), "UI export contains the repeatable conventional-bank fixture")
	var count: int = get_tree().get_nodes_in_group("residents").size()
	panel.place_import()
	check(get_tree().get_nodes_in_group("residents").size() == count, "same-world import cannot duplicate staff bodies")
	main.save()
	main.reset_world()
	await get_tree().process_frame
	check(get_tree().get_nodes_in_group("builder_facilities").is_empty() and main.hud.builder_destinations.item_count == 0, "reset removes authored scenery, staff and destinations")
	main.load_saved()
	WorldService.set_paused(true)
	await get_tree().physics_frame
	check(get_tree().get_nodes_in_group("builder_facilities").size() == 1 and WorldService.adapter.society.tickets.size() == 1, "scene save/load reconstructs the bank and its workflow")
	main.hud.close_overlay()
	var fixture: Dictionary = Seed.read_json("res://data/world_seed.json")
	backend.load_world(fixture)
	remote.load_world(fixture)
	WorldService.adapter = remote
	WorldService.authority_mode = "remote"
	remote.received.connect(WorldService._remote_received)
	remote.completed.connect(WorldService._remote_completed)
	remote.connection_changed.connect(func(_value: String) -> void: WorldService.authority_changed.emit())
	var packet: Dictionary = _packet()
	packet["kind"] = "snapshot"
	remote._handle(packet)
	await get_tree().process_frame
	main.hud.show_builder()
	panel.load_example()
	panel.place_draft()
	check(remote.builder.state.entries.is_empty() and get_tree().get_nodes_in_group("builder_facilities").is_empty() and panel.apply_button.disabled, "pending remote placement creates neither a local entity nor a body")
	_ack()
	await get_tree().physics_frame
	check(remote.builder.state.entries.size() == 1 and get_tree().get_nodes_in_group("builder_facilities").size() == 1 and not panel.apply_button.disabled, "backend confirmation creates the shared bank once")
	remote._disconnect("Backend disconnected / read-only")
	panel.refresh()
	check(panel.apply_button.disabled and panel.import_button.disabled, "disconnected builder cannot mutate the cached world")
	panel.export_fixture()
	check(JSON.parse_string(FileAccess.get_file_as_string(panel.EXPORT_PATH)).entries.size() == 1, "confirmed cached configuration remains exportable while disconnected")
	main.hud.close_overlay()
	WorldService.use_local()
	main.queue_free()
	await get_tree().process_frame
	print("BUILDER_SCENE_TESTS ", checks, " checks, ", failures, " failures")
	get_tree().quit(0 if failures == 0 else 1)
