extends Node

const Model = preload("res://scripts/population/population_model.gd")
const Remote = preload("res://scripts/core/remote_world_adapter.gd")
const Fixture = preload("res://scripts/builder/builder_fixture.gd")
var checks := 0
var failures := 0

func _ready() -> void:
	WorldService.set_paused(true)
	call_deferred("_run")

func check(ok: bool, description: String) -> void:
	checks += 1
	if ok: print("PASS ", description)
	else:
		failures += 1
		push_error("FAIL " + description)

func clear_path(actor: Node3D) -> bool:
	var shape := CapsuleShape3D.new()
	shape.radius = 0.31
	shape.height = 1.8
	var steps: Array = actor.activity_steps
	for index: int in range(steps.size()):
		var query := PhysicsShapeQueryParameters3D.new()
		query.shape = shape
		query.collision_mask = 1
		query.transform.origin = steps[index].at + Vector3.UP * 0.9
		query.motion = steps[(index + 1) % steps.size()].at - steps[index].at
		if actor.get_world_3d().direct_space_state.cast_motion(query)[0] < 0.99: return false
	return true

func _run() -> void:
	await get_tree().process_frame
	await get_tree().physics_frame
	var actors: Dictionary = {}
	for actor: Node in get_tree().get_nodes_in_group("regional_personnel"): actors[actor.entity_id] = actor
	for profile: Dictionary in Model.config().people:
		check(actors.has(profile.id) and actors[profile.id].workplace != null and actors[profile.id].workplace.entity_id == profile.room_id and clear_path(actors[profile.id]), "existing body, office and clear capsule path bind to " + profile.name)
	var profile: Dictionary = Model.config().people[0]
	var actor: Node3D = actors[profile.id]
	check(actor.person_name == profile.name and actor.information().record_kind == "population", "existing body exposes authoritative name and personal record")
	$Main.hud.show_population(profile.id)
	var panel: PopulationPanel = $Main.hud.population
	await get_tree().process_frame
	await get_tree().process_frame
	check(panel.visible and panel.details.text.contains(profile.name) and panel.details.text.contains("Energy"), "population panel shows the selected individual's plan and needs")
	check(panel.size.x <= 970 and panel.size.y <= 690, "individual panel fits its fixed operations layout")
	var facilities: String = Fixture.signature(WorldService.adapter.world.facilities)
	panel.request("work")
	check(panel.outcome.text.contains(profile.name) and panel.memories.text.contains("unverified request"), "offline dialogue creates visible scoped memory")
	panel.request("break")
	check(WorldService.get_entity(profile.id).state == "RESTING" and actor._personal_mode == "RESTING", "personal decision changes the existing body's presentation goal")
	check(actor.activity_steps.any(func(step: Dictionary) -> bool: return step.pose == "drinking" and step.duration > 10) and clear_path(actor), "rest uses an existing physical chair and clear return path")
	WorldService.advance_minutes(3)
	panel.refresh()
	check(WorldService.get_entity(profile.id).state == "WORKING" and actor.activity_steps.any(func(step: Dictionary) -> bool: return step.pose == "typing" and step.duration > 10) and clear_path(actor), "authoritative break deadline restores a clear desk goal")
	panel.request("check_in")
	var streamer: RegionStreaming = $Main.get_node("RegionStreaming")
	streamer.set_enabled(true)
	var saved: Dictionary = WorldService.adapter.snapshot()
	streamer.stream_at(Vector3(9000, 300, 9000), Vector3(9000, 0, 9000))
	check(not actor.is_physics_processing() and WorldService.adapter.snapshot() == saved, "suspending the body's updates cannot mutate personal state")
	WorldService.advance_minutes(2)
	check(WorldService.get_entity(profile.id).rapport == 1, "colleague messages complete while the body is suspended")
	streamer.stream_at(actor.global_position + Vector3(0, 10, 0), actor.global_position)
	check(actor.is_physics_processing() and actor._personal_mode == "WORKING", "resumed body follows the confirmed personal goal")
	streamer.set_enabled(false)
	check(Fixture.signature(WorldService.adapter.world.facilities) == facilities, "physical goals and conversations preserve facility authority")
	$Main.hud.close_overlay()
	actor.global_position = actor.workplace.outside() + Vector3(0, 0, 3)
	$Main.player.global_position = actor.global_position + Vector3(0, 0.3, 1)
	SceneCoordinator.transitioning = false
	$Main.interact()
	check(panel.visible and panel.selected_person() == profile.id, "nearby E opens the same individual's panel")
	$Main.hud.close_overlay()
	$Main.hud.show_regions(profile.region_id)
	$Main.hud.show_population("", profile.region_id)
	check(panel.city.get_item_metadata(panel.city.selected) == profile.region_id and panel.person.item_count == 2, "city view opens its own two configured people")
	saved = WorldService.adapter.snapshot()
	var remote := Remote.new()
	remote._handle({"kind": "snapshot", "schema_version": "1.0", "snapshot": saved, "authority_id": "population-test", "generation": 0})
	WorldService.adapter.dispose()
	WorldService.adapter = remote
	WorldService.authority_mode = "remote"
	remote.received.connect(WorldService._remote_received)
	remote.completed.connect(WorldService._remote_completed)
	remote.connected = true
	panel.refresh()
	panel.request("work")
	check(remote.snapshot() == saved and panel.talk_button.disabled, "remote request waits for confirmation without personal prediction")
	remote._disconnect("Test disconnected / read-only")
	panel.refresh()
	check(panel.break_button.disabled and panel.checkin_button.disabled and panel.connection.text.contains("read-only"), "backend disconnect leaves personal plans read-only")
	remote.close()
	WorldService.use_local()
	WorldService.set_paused(true)
	print("POPULATION_SCENE_TESTS ", checks, " checks, ", failures, " failures")
	get_tree().quit(0 if failures == 0 else 1)
