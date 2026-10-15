extends Node

const Geography = preload("res://scripts/companies/international_layout.gd")
var checks := 0
var failures := 0

func _ready() -> void:
	call_deferred("_run")

func check(condition: bool, description: String) -> void:
	checks += 1
	if condition: print("PASS ", description)
	else:
		failures += 1
		push_error("FAIL " + description)

func _run() -> void:
	get_tree().create_timer(220).timeout.connect(func() -> void: get_tree().quit(1))
	await get_tree().physics_frame
	await get_tree().physics_frame
	var main: Node3D = $Main
	WorldService.set_paused(true)
	var buildings := get_tree().get_nodes_in_group("company_buildings")
	check(buildings.size() == 8 and get_tree().get_nodes_in_group("company_employees").size() == 56, "Eight campuses and all 56 named AI employee bodies load")
	check(get_tree().get_nodes_in_group("company_terminals").size() == 24 and get_tree().get_nodes_in_group("company_doors").size() == 8, "Every company has an automatic door plus reception, research and security terminals")
	check(get_tree().get_nodes_in_group("international_cities").size() == 6, "Six associated cities load on the three separated country islands")
	var styles: Dictionary = {}
	for building: CompanyBuilding in buildings: styles[building.record.branding.exterior_style] = true
	check(styles.size() == 8, "Every company uses a distinct exterior design and configured branding")
	var space := main.get_world_3d().direct_space_state
	var paths_clear := true
	var shape := CapsuleShape3D.new()
	shape.radius = 0.31
	shape.height = 1.8
	for employee: CompanyEmployee in get_tree().get_nodes_in_group("company_employees"):
		var path: PackedVector3Array = employee.get("_path")
		for index: int in range(path.size() - 1):
			var sweep := PhysicsShapeQueryParameters3D.new()
			sweep.shape = shape
			sweep.collision_mask = 1
			sweep.transform.origin = path[index] + Vector3.UP * 0.9
			sweep.motion = path[index + 1] - path[index]
			if space.cast_motion(sweep)[0] < 0.99:
				paths_clear = false
				print("COMPANY_PATH_BLOCKED ", employee.entity_id, " ", index)
	check(paths_clear, "Full employee capsules fit the entrances, lobby aisles and research-room openings")
	WorldService.set_paused(false)
	for building: CompanyBuilding in buildings:
		main.player.global_position = building.interior.outside() + Vector3.UP * 0.15
		main.player.velocity = Vector3.ZERO
		main.player.camera_yaw = 0
		Input.action_press("move_forward")
		await get_tree().create_timer(1.3).timeout
		Input.action_release("move_forward")
		check(building.interior.contains(main.player.global_position) and main.player.is_on_floor(), "Researcher enters " + building.record.name + " through its sliding door")
		Input.action_press("move_back")
		await get_tree().create_timer(1.3).timeout
		Input.action_release("move_back")
		check(not building.interior.contains(main.player.global_position), "Researcher exits " + building.record.name + " through its sliding door")
	await get_tree().create_timer(12).timeout
	WorldService.set_paused(true)
	var reached := 0
	for employee: CompanyEmployee in get_tree().get_nodes_in_group("company_employees"):
		if employee.indoor_visits > 0 and employee.workplace.contains(employee.global_position): reached += 1
		else: print("COMPANY_EMPLOYEE_STALLED ", employee.entity_id, " ", employee.global_position)
	check(reached == 56, "All 56 AI employees physically reach their indoor work areas")
	var entrance: CompanyBuilding = buildings[0]
	main.player.global_position = entrance.interior.outside() + Vector3.UP * 0.15
	main.player.velocity = Vector3.ZERO
	Input.action_press("move_forward")
	await get_tree().create_timer(1.3).timeout
	Input.action_release("move_forward")
	check(entrance.interior.contains(main.player.global_position), "Automatic doors remain usable by the researcher while business time is paused")
	var researcher: CompanyEmployee
	for employee: CompanyEmployee in get_tree().get_nodes_in_group("company_employees"):
		if employee.entity_id == "company-gpt-research": researcher = employee
	main.player.global_position = researcher.global_position + Vector3(0, 0.15, -1.3)
	main.player.velocity = Vector3.ZERO
	main.interact()
	check(main.hud.businesses != null and main.hud.businesses.visible and main.hud.businesses.conversation_reply.text.contains(researcher.entity_id) == false and main.hud.businesses.conversation_reply.text.contains("Rowan Ellis"), "Nearby E opens a named employee's personality-based conversation")
	main.hud.businesses.talk("My synthetic evaluation project is Beacon.")
	main.hud.businesses.talk("What do you remember from my previous visit?")
	check(main.hud.businesses.conversation_reply.text.contains("Beacon"), "In-world employee dialogue retrieves that employee's personal memory")
	var remembered_pose: Vector3 = researcher.global_position
	var saved_conversation := WorldService.snapshot()
	var event_count := WorldService.adapter.events.size()
	check(WorldService.restore(saved_conversation), "An active company conversation restores")
	WorldService.set_paused(true)
	check(main.hud.businesses.visible and WorldService.adapter.events.size() == event_count and main.hud.businesses.conversation_reply.text.contains("restored"), "Company conversation UI resumes without creating or ending its saved source")
	researcher.restore_pose(remembered_pose)
	var path: PackedVector3Array = researcher.get("_path")
	check(path.is_empty(), "A restored conversation holds the employee's indoor pose")
	main.hud.close_overlay()
	WorldService.set_paused(false)
	await get_tree().create_timer(1.2).timeout
	WorldService.set_paused(true)
	path = researcher.get("_path")
	check(path.size() == 1 and researcher.global_position.distance_to(remembered_pose) < 0.5, "Returning to work resumes at the saved desk instead of walking through room walls")
	var terminal: Node3D
	for item: Node3D in get_tree().get_nodes_in_group("company_terminals"):
		if item.entity_id == "company-gpt-terminal-research": terminal = item
	main.player.global_position = terminal.interaction_position()
	main.player.velocity = Vector3.ZERO
	main.interact()
	check(main.hud.businesses.visible and main.hud.businesses.company_id == "company-gpt", "The research terminal opens the correct company's business controls")
	main.hud.businesses.request("research")
	check(main.hud.businesses.result_label.text.contains("assigned"), "A research-terminal control creates a permission-checked employee task")
	main.hud.close_overlay()
	# Transport is projected from authoritative progress; accelerate its clock.
	Engine.time_scale = 4
	Engine.physics_ticks_per_second = 60
	var modes: Array[String] = ["ship", "plane", "helicopter"]
	var destinations: Array[String] = ["country-us", "country-china", "country-france"]
	for index: int in range(modes.size()):
		var mode := modes[index]
		var state: Dictionary = WorldService.adapter.companies.state
		var origin := Geography.country(state.country_id)
		main.player.global_position = Geography.vector(origin.dock if mode == "ship" else origin.hub) + Vector3.UP * 0.1
		main.player.velocity = Vector3.ZERO
		var result: Dictionary = main.get_node("TravelController").board(destinations[index], mode)
		check(result.status == "accepted", "The researcher boards an international " + mode)
		WorldService.set_paused(false)
		await get_tree().create_timer(6).timeout
		WorldService.set_paused(true)
		var controller: Node3D = main.get_node("TravelController")
		check(controller.vehicle != null and main.player.controls_locked and main.player.global_position.distance_to(controller.vehicle.passenger_position()) < 0.2, "The researcher rides the moving " + mode + " rather than switching country instantly")
		var at: Vector3 = main.player.global_position
		await get_tree().create_timer(0.3).timeout
		check(main.player.global_position.distance_to(at) < 0.01, "Pause holds the " + mode + " journey")
		var saved := WorldService.snapshot()
		check(WorldService.restore(saved), "A paused " + mode + " journey restores authoritative progress")
		WorldService.set_paused(true)
		await get_tree().process_frame
		await get_tree().process_frame
		check(main.player.controls_locked and main.player.global_position.distance_to(at) < 0.25, "The saved " + mode + " places the researcher back aboard the same route")
		WorldService.set_paused(false)
		await get_tree().create_timer(38).timeout
		WorldService.set_paused(true)
		await get_tree().physics_frame
		check(WorldService.adapter.companies.state.country_id == destinations[index] and not main.player.controls_locked and main.player.is_on_floor(), "The " + mode + " arrives on walkable ground in its destination country")
	Engine.time_scale = 1
	Engine.physics_ticks_per_second = 60
	print("COMPANY_SCENE_TESTS ", checks, " checks, ", failures, " failures")
	get_tree().quit(0 if failures == 0 else 1)
