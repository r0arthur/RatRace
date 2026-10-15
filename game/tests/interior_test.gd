extends RefCounted

func run(main: Node3D, check: Callable) -> void:
	var tree := main.get_tree()
	var space := main.get_world_3d().direct_space_state
	var rooms := tree.get_nodes_in_group("walkable_interiors")
	check.call(rooms.size() >= 150, "Ground-floor interiors cover towers, offices, malls and homes")
	var open_doors := true
	var supported := true
	for room: WalkableInterior in rooms:
		var path := room.station_path(0)
		var ray := PhysicsRayQueryParameters3D.create(path[0] + Vector3.UP, path[1] + Vector3.UP, 1)
		if not space.intersect_ray(ray).is_empty():
			open_doors = false
			print("INTERIOR_DOOR_BLOCKED ", room.entity_id)
		for at: Vector3 in path:
			var floor_ray := PhysicsRayQueryParameters3D.create(at + Vector3.UP, at - Vector3.UP, 1)
			if space.intersect_ray(floor_ray).is_empty(): supported = false
	check.call(open_doors, "Every furnished ground floor has a physically open doorway")
	check.call(supported, "All entry and workstation waypoints have physical floors")
	var clear_routes := true
	var capsule_routes := true
	var shape := CapsuleShape3D.new()
	shape.radius = 0.31
	shape.height = 1.8
	for actor: Node3D in tree.get_nodes_in_group("regional_personnel"):
		if actor.workplace == null: continue
		var steps: Array = actor.activity_steps
		for index: int in range(steps.size()):
			var sweep := PhysicsShapeQueryParameters3D.new()
			sweep.shape = shape
			sweep.collision_mask = 1
			sweep.transform.origin = steps[index].at + Vector3.UP * 0.9
			sweep.motion = steps[(index + 1) % steps.size()].at - steps[index].at
			var clearance := space.cast_motion(sweep)
			if clearance[0] < 0.99:
				capsule_routes = false
				print("INTERIOR_CAPSULE_BLOCKED ", actor.entity_id, " ", index)
			var ray := PhysicsRayQueryParameters3D.create(steps[index].at + Vector3.UP, steps[(index + 1) % steps.size()].at + Vector3.UP, 1)
			var hit := space.intersect_ray(ray)
			if not hit.is_empty():
				clear_routes = false
				print("INTERIOR_ROUTE_BLOCKED ", actor.entity_id, " ", index, " ", hit.collider.get_path())
	check.call(clear_routes, "Staff and shopper routes pass through doors and around furniture")
	check.call(capsule_routes, "Activity paths clear a full human collision capsule")
	var core_clear := true
	for actor: ResidentView in tree.get_nodes_in_group("residents"):
		check.call(actor.workplace != null, actor.entity_id + " is assigned to their authoritative workplace")
		var path: PackedVector3Array = actor.get("_path")
		for index: int in range(path.size() - 1):
			if not space.intersect_ray(PhysicsRayQueryParameters3D.create(path[index] + Vector3.UP, path[index + 1] + Vector3.UP, 1)).is_empty():
				core_clear = false
				print("CORE_INTERIOR_ROUTE_BLOCKED ", actor.entity_id, " ", index)
	check.call(core_clear, "Resident work routes reach clear office workstations")
	var operations: Array = WorldService.snapshot().world.facilities.duplicate(true)
	WorldService.set_paused(false)
	var player: ResearchPlayer = main.player
	player.camera_yaw = 0
	var chosen: Array[WalkableInterior] = []
	var kinds: Dictionary = {}
	for room: WalkableInterior in rooms:
		var kind := room.layout
		if room.owner_entity_id.begins_with("police-"): kind = "Police"
		elif room.owner_entity_id.begins_with("fire-"): kind = "Fire"
		elif room.owner_entity_id.begins_with("security-"): kind = "Security"
		elif room.owner_entity_id == "WTP-001": kind = "AquaCore"
		elif room.owner_entity_id == "AIC-001": kind = "NovaMind"
		elif room.owner_entity_id == "CIV-001": kind = "City office"
		if not kinds.has(kind):
			kinds[kind] = true
			chosen.append(room)
	for room: WalkableInterior in chosen:
		player.global_position = room.outside() + Vector3.UP * 0.15
		player.velocity = Vector3.ZERO
		Input.action_press("move_forward")
		await tree.create_timer(1.2).timeout
		Input.action_release("move_forward")
		check.call(room.contains(player.global_position) and player.is_on_floor(), "Researcher walks through " + room.room_name + " doorway")
		Input.action_press("move_back")
		await tree.create_timer(1.2).timeout
		Input.action_release("move_back")
		check.call(not room.contains(player.global_position) and player.is_on_floor(), "Researcher exits " + room.room_name + " without teleporting")
	await tree.create_timer(4).timeout
	WorldService.set_paused(true)
	var working := false
	var shopping := false
	for actor: Node3D in tree.get_nodes_in_group("regional_personnel"):
		working = working or actor.indoor_visits > 0 and actor.workplace != null and actor.workplace.layout == "Office"
		shopping = shopping or actor.indoor_visits > 0 and actor.workplace != null and actor.workplace.layout == "Mall"
	check.call(working, "Office workers physically enter and reach activity stops")
	check.call(shopping, "Mall visitors physically enter and use shop counters")
	var daniel: ResidentView = main.get_node("Residents/Daniel")
	check.call(daniel.workplace.contains(daniel.global_position) and daniel.indoor_activity == "typing", "Daniel reaches his desk and works inside AquaCore")
	var at := daniel.global_position
	await tree.create_timer(0.15).timeout
	check.call(daniel.global_position.distance_to(at) < 0.01, "Pause holds indoor resident activities")
	check.call(WorldService.snapshot().world.facilities == operations, "Indoor work and commerce leave authoritative facility operations unchanged")
	var had_save := FileAccess.file_exists(SaveService.SAVE_PATH)
	var previous_save := FileAccess.get_file_as_bytes(SaveService.SAVE_PATH) if had_save else PackedByteArray()
	player.global_position = daniel.workplace.station_path(0)[1]
	player.velocity = Vector3.ZERO
	var indoor_pose := player.global_position
	check.call(SaveService.save_world(main.presentation_snapshot()), "Indoor researcher and resident positions can be saved")
	main.reset_world()
	main.load_saved()
	WorldService.set_paused(true)
	check.call(player.global_position.is_equal_approx(indoor_pose) and daniel.workplace.contains(daniel.global_position), "Loading restores researcher and resident inside the same office")
	if had_save:
		var file := FileAccess.open(SaveService.SAVE_PATH, FileAccess.WRITE)
		file.store_buffer(previous_save)
		file.close()
	else:
		DirAccess.remove_absolute(ProjectSettings.globalize_path(SaveService.SAVE_PATH))
	for index: int in range(5):
		if WorldService.get_entity("r-daniel").state == "BREAK": break
		WorldService.advance_routine()
	WorldService.set_paused(false)
	await tree.create_timer(24).timeout
	WorldService.set_paused(true)
	check.call(not daniel.workplace.contains(daniel.global_position) and daniel.global_position.distance_to(daniel.break_point) < 1, "Daily break exits through the office door and stays at the outdoor break point")
	var tower: WalkableInterior
	for room: WalkableInterior in rooms:
		if room.owner_entity_id.is_empty():
			tower = room
			break
	SceneCoordinator.select(tower.entity_id)
	SceneCoordinator.toggle_mode()
	await tree.create_timer(0.8).timeout
	var lifted := not tower.roof.visible
	var roof_batches := 0
	for view: Node3D in main.get_node("WorldVisualBatcher").get_children():
		if view.get_meta("interior_scope_id", 0) == tower.roof.get_instance_id():
			roof_batches += 1
			lifted = lifted and not view.visible
	check.call(lifted and roof_batches > 0, "Overhead selection lifts the tower roof, upper floors and their rendered batches")
	SceneCoordinator.toggle_mode()
	await tree.create_timer(0.8).timeout
	check.call(tower.roof.visible, "Returning to walking mode restores the building roof")
	main.reset_world()
	WorldService.set_paused(true)
