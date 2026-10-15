extends Node

const Seed = preload("res://scripts/data/world_seed.gd")
const Adapter = preload("res://scripts/core/local_world_adapter.gd")
const Layout = preload("res://scripts/world/city_layout.gd")
const SocietyTests = preload("res://tests/society_test.gd")
const InteriorTests = preload("res://tests/interior_test.gd")
var failures := 0
var checks := 0
var region_checked := false
var cameras_checked := false
var automation_checked := false
var development_checked := false

func check(condition: bool, description: String) -> void:
	checks += 1
	if condition:
		print("PASS ", description)
	else:
		failures += 1
		push_error("FAIL " + description)

func press_key(key: Key) -> void:
	var event := InputEventKey.new()
	event.keycode = key
	event.physical_keycode = key
	event.pressed = true
	Input.parse_input_event(event)
	event = event.duplicate() as InputEventKey
	event.pressed = false
	Input.parse_input_event(event)

func run(main: Node3D) -> void:
	# Bound the run even if a future change breaks an awaited interaction.
	get_tree().create_timer(110).timeout.connect(func() -> void:
		push_error("Integration test timed out.")
		get_tree().quit(1)
	)
	await get_tree().physics_frame
	await get_tree().physics_frame
	WorldService.set_paused(true)
	var player: ResearchPlayer = main.get_node("Researcher")
	var rig: ModeCamera = main.get_node("ModeCamera")
	var hud: DistrictHUD = main.get_node("HUD")
	var guide: ExplorationGuide
	for child: Node in hud.root.get_children():
		if child is ExplorationGuide:
			guide = child
	check(WorldService.load_error.is_empty(), "World seed loads offline")
	check(get_tree().get_nodes_in_group("facilities").size() == 3, "Three visible facilities")
	check(get_tree().get_nodes_in_group("residents").size() >= 3, "At least three resident actors")
	check(ProjectSettings.get_setting("rendering/renderer/rendering_method") == "gl_compatibility", "Compatibility renderer")
	check(guide != null and guide.visible, "First-visit guide appears in immersive mode")
	check(hud.reticle.visible, "Immersive reticle appears")
	await InteriorTests.new().run(main, check)
	var society_tests := SocietyTests.new()
	society_tests.run(check)
	await check_design(main)
	await check_automation(main, player)
	check(automation_checked, "Robot and vehicle plant acceptance runs to completion")
	await check_cameras(main, player)
	check(cameras_checked, "CCTV acceptance runs to completion")
	await check_developments(main, player)
	check(development_checked, "Stadium and construction acceptance runs to completion")
	await check_region(main, player)
	check(region_checked, "Regional acceptance runs to completion")
	var skyline: Array[Node] = get_tree().get_nodes_in_group("city_buildings")
	check(skyline.size() >= 20, "Dense city scenery loads around the research district")
	var highest_roof := 0.0
	for building: Node3D in skyline:
		highest_roof = maxf(highest_roof, building.get("roof_height"))
	check(Layout.OVERHEAD_MIN > highest_roof, "Closest overhead view clears the tallest skyline roof")
	# Test walkability in the expanded district and collision against an actual
	# tower facade, rather than only counting generated geometry.
	var tower: Node3D = skyline[0] as Node3D
	var wall_ray := PhysicsRayQueryParameters3D.create(tower.global_position + Vector3(5, 2, 14), tower.global_position + Vector3(5, 2, 0), 1)
	var tower_hit: Dictionary = main.get_world_3d().direct_space_state.intersect_ray(wall_ray)
	check(not tower_hit.is_empty() and tower.is_ancestor_of(tower_hit.collider), "New city towers have physical walls")
	var clear_routes := true
	for actor: ResidentView in get_tree().get_nodes_in_group("residents"):
		for index: int in range(actor.route.size()):
			var begin: Vector3 = actor.route[index] + Vector3(0, 1, 0)
			var end: Vector3 = actor.route[(index + 1) % actor.route.size()] + Vector3(0, 1, 0)
			var route_ray := PhysicsRayQueryParameters3D.create(begin, end, 1)
			var obstruction: Dictionary = main.get_world_3d().direct_space_state.intersect_ray(route_ray)
			if not obstruction.is_empty():
				clear_routes = false
				print("ROUTE_OBSTRUCTION ", actor.entity_id, " ", index, " ", obstruction.collider.get_path())
	check(clear_routes, "City furniture leaves every resident route unobstructed")
	for action: String in ["move_forward", "move_back", "move_left", "move_right", "interact", "toggle_mode", "inspect", "timeline", "community", "next_routine", "pause_world", "reset_world", "save_world", "load_world"]:
		check(InputMap.has_action(action), "Input action " + action)
	for entity_id: String in ["WTP-001", "AIC-001", "CIV-001"]:
		SceneCoordinator.select(entity_id)
		var entity: Dictionary = WorldService.get_entity(entity_id)
		check(hud.inspector_text.text.contains(entity.facility_type), "Inspector shows type for " + entity_id)
	check(WorldService.get_entity("CIV-001").model_service_ids.is_empty(), "Traditional office has no core model")
	check(guide.inspected_facility, "Inspecting a building advances the guide")

	var start: Vector3 = player.position
	Input.action_press("move_forward")
	await get_tree().create_timer(0.5).timeout
	Input.action_release("move_forward")
	check(player.position.z < start.z - 1, "WASD moves the player")
	# Walk into the central AquaCore facade, away from tanks and street props.
	player.position = Vector3(-21, 0.2, 14)
	player.velocity = Vector3.ZERO
	Input.action_press("move_forward")
	await get_tree().create_timer(1).timeout
	Input.action_release("move_forward")
	check(player.position.z > 11.5 and player.position.z < 13, "Building collision blocks walking through walls")
	player.velocity = Vector3.ZERO

	var resident: ResidentView = main.get_node("Residents/Daniel")
	player.position = resident.position + Vector3(0, 0, 1.5)
	main.call("interact")
	check(hud.dialogue.visible and SceneCoordinator.overlay_open, "Nearby E interaction opens resident dialogue")
	check(resident.in_conversation and not SceneCoordinator.movement_allowed(), "Conversation stops its resident and player input")
	check(WorldService.adapter.events[0].event_type == "conversation.started" and WorldService.get_entity("r-daniel").state == "IN_CONVERSATION", "Conversation creates a typed event and committed resident state")
	check(hud.event_count.text.ends_with(str(WorldService.adapter.events.size())), "Conversation appears in the event timeline")
	check(not guide.visible and not hud.reticle.visible, "Dialogue hides exploration guide and reticle")
	var facilities_before: Array = WorldService.list_entities("facilities")
	hud.dialogue_action("report")
	var report: Dictionary = {}
	for event: Dictionary in WorldService.adapter.events:
		if event.event_type == "resident.request": report = event
	check(not report.is_empty() and "evt-000001" in report.caused_by_event_ids, "Resident request preserves conversation provenance")
	check(WorldService.list_entities("facilities") == facilities_before, "A reported concern does not mutate facility operations")
	hud.close_overlay()
	check(not resident.in_conversation and guide.visible, "Closing dialogue restores exploration")

	SceneCoordinator.select("WTP-001")
	var pose: Vector3 = player.position
	var tick: int = WorldService.adapter.tick
	var events_before: Array[Dictionary] = WorldService.adapter.events.duplicate(true)
	# Give a real GUI button focus before Tab to guard against GUI interception.
	hud.focus_first(hud.root)
	for index: int in range(6):
		press_key(KEY_TAB)
		await get_tree().create_timer(0.72).timeout
		var expected: int = SceneCoordinator.Mode.OVERHEAD if index % 2 == 0 else SceneCoordinator.Mode.IMMERSIVE
		check(SceneCoordinator.mode == expected and not SceneCoordinator.transitioning, "Tab camera switch %d completes" % (index + 1))
		check(SceneCoordinator.selected_entity_id == "WTP-001" and player.position.distance_to(pose) < 0.25, "Camera switch preserves selection and avatar")
	check(WorldService.adapter.tick == tick and WorldService.adapter.events == events_before, "Camera switches preserve authoritative state")
	check(guide.visited_control_center and guide.steps.text.count("✓") == 3, "First-visit checklist completes")

	press_key(KEY_TAB)
	await get_tree().create_timer(0.72).timeout
	await get_tree().physics_frame
	var office: Node3D = main.get_node("RatRace/Buildings/CityOffice")
	var screen: Vector2 = rig.camera.unproject_position(office.global_position + Vector3(0, 2.5, 0))
	check(main.call("select_at", screen) == "CIV-001", "Overhead raycast selects the correct building")
	var height_before: float = rig.overhead_height
	rig.overhead_height = Layout.OVERHEAD_MAX
	await get_tree().process_frame
	await get_tree().physics_frame
	screen = rig.camera.unproject_position(office.global_position + Vector3(0, 2.5, 0))
	check(main.call("select_at", screen) == "CIV-001", "City selection works at maximum overhead zoom distance")
	rig.overhead_height = height_before
	var rooftop: Node3D = main.get_node("RatRace/Skyline/Tower02")
	await get_tree().process_frame
	var scenery_screen: Vector2 = rig.camera.unproject_position(rooftop.global_position + Vector3(0, 50, 0))
	var tower_id: String = main.call("select_at", scenery_screen)
	check(tower_id.begins_with("interior-tower-") and WorldService.get_entity(tower_id).is_empty(), "Tower interiors expose read-only inspection records")
	check(hud.directory.visible and not guide.visible and not hud.reticle.visible, "Overhead uses directory and selection cursor")
	press_key(KEY_TAB)
	await get_tree().create_timer(0.72).timeout

	var revision: int = WorldService.adapter.revision
	var denied: Dictionary = WorldService.submit_action({
		"schema_version": "1.0", "world_id": WorldService.adapter.world.world_id,
		"action_id": "denied-test", "actor_id": "unauthorized-actor", "target_id": "r-daniel",
		"action_type": "conversation.start", "payload": {"topic": "greeting"}
	})
	check(denied.status == "rejected" and WorldService.adapter.revision == revision, "Unauthorized actions cannot change state")
	var saved: Dictionary = WorldService.snapshot()
	var retry: Dictionary = saved.actions["act-000001"].duplicate(true)
	check(WorldService.submit_action(retry).status == "accepted" and WorldService.adapter.revision == revision, "Retrying an action is idempotent")
	retry.payload.topic = "job"
	check(WorldService.submit_action(retry).reason_code == "action_id_conflict", "Reusing an action ID with changed content is rejected")
	var corrupted: Dictionary = saved.duplicate(true)
	corrupted.events[1].caused_by_event_ids = ["missing-event"]
	check(not WorldService.restore(corrupted) and WorldService.snapshot() == saved, "Invalid snapshot provenance fails without changing world")

	# Preserve any pre-existing user save, including its exact bytes.
	var previous_save: PackedByteArray = PackedByteArray()
	var had_save: bool = FileAccess.file_exists(SaveService.SAVE_PATH)
	if had_save:
		previous_save = FileAccess.get_file_as_bytes(SaveService.SAVE_PATH)
	player.position = Vector3(0, 0.2, 86)
	player.velocity = Vector3.ZERO
	await get_tree().create_timer(0.25).timeout
	check(player.is_on_floor() and player.position.z > 85, "Outer city streets have walkable ground beyond the old boundary")
	SceneCoordinator.select("site-central-mall")
	var presentation: Dictionary = main.call("presentation_snapshot")
	check(SaveService.save_world(presentation), "Snapshot writes to user storage")
	main.call("reset_world")
	check(WorldService.adapter.events.is_empty() and player.position.distance_to(main.SPAWN) < 0.01, "Reset clears events and restores avatar")
	main.call("load_saved")
	check(WorldService.adapter.events == events_before, "Save/load restores exact event records")
	var saved_position := Vector3(presentation.player[0], presentation.player[1], presentation.player[2])
	check(player.position.distance_to(saved_position) < 0.01, "Save/load restores avatar position")
	check(player.position.z > 85, "Save/load preserves a position in the expanded city")
	check(SceneCoordinator.selected_entity_id == "site-central-mall", "Save/load restores a regional building selection")
	var original_action: Dictionary = saved.actions["act-000001"].duplicate(true)
	check(WorldService.submit_action(original_action) == saved.results["act-000001"] and WorldService.adapter.revision == revision, "Action retries remain idempotent after save/load")
	var resumed: Dictionary = WorldService.talk("r-daniel")
	check(resumed.status == "accepted" and resumed.action_id == "act-%06d" % (int(saved.action_counter) + 1), "New actions continue with unique IDs after save/load")
	if had_save:
		var file := FileAccess.open(SaveService.SAVE_PATH, FileAccess.WRITE)
		file.store_buffer(previous_save)
		file.close()
	else:
		DirAccess.remove_absolute(ProjectSettings.globalize_path(SaveService.SAVE_PATH))

	var seed: Dictionary = Seed.read_json(WorldService.SEED_PATH)
	var wrong_type: Dictionary = seed.duplicate(true)
	wrong_type.facilities[0].facility_type = "unrecognized"
	check(not Seed.validate(wrong_type).is_empty(), "Unknown facility types fail validation")
	var first := Adapter.new()
	var second := Adapter.new()
	check(first.load_world(seed).is_empty() and second.load_world(seed).is_empty(), "Independent test adapters load identical seeds")
	var action: Dictionary = saved.actions["act-000001"].duplicate(true)
	check(first.submit_action(action) == second.submit_action(action) and first.events == second.events, "Same seed and action produce deterministic results")
	main.call("reset_world")
	check(not guide.inspected_facility and guide.steps.text.count("✓") == 0, "Reset clears the first-visit checklist")
	await society_tests.run_ui(main, check, press_key)
	print("INTEGRATION: %d checks, %d failures" % [checks, failures])
	get_tree().quit(0 if failures == 0 else 1)

func check_design(main: Node3D) -> void:
	var avatars: Array[Node] = get_tree().get_nodes_in_group("human_avatars")
	check(avatars.size() == get_tree().get_nodes_in_group("regional_personnel").size() + get_tree().get_nodes_in_group("residents").size() + get_tree().get_nodes_in_group("company_employees").size() + 1, "Every person and the researcher use the new human models")
	var complete_models := true
	var colored_models := true
	var styles: Dictionary = {}
	for avatar: Node in avatars:
		styles[avatar.get("appearance")] = true
		for name: String in ["Head", "Torso", "Arm_L", "Arm_R", "Forearm_L", "Forearm_R", "Leg_L", "Leg_R", "Knee_L", "Knee_R"]:
			var part: MeshInstance3D = avatar.find_child(name, true, false) as MeshInstance3D
			if part == null:
				complete_models = false
			else:
				var material: StandardMaterial3D = part.mesh.surface_get_material(0) as StandardMaterial3D
				colored_models = colored_models and material != null and material.vertex_color_use_as_albedo
				colored_models = colored_models and not (part.mesh.surface_get_arrays(0)[Mesh.ARRAY_COLOR] as PackedColorArray).is_empty()
	check(complete_models, "Imported people retain faces, torsos and articulated arms and legs")
	check(colored_models and styles.size() == 6, "Skin, clothing and all six civilian or uniform styles retain their imported colors")
	var batching: Node = main.get_node("WorldVisualBatcher")
	check(batching.get("merged_sources") > 2000 and batching.get("batch_count") < batching.get("merged_sources") / 4.0, "Static city geometry is consolidated while original inspection nodes remain live")
	check(get_tree().get_nodes_in_group("industrial_detail_kits").size() >= 60, "Regional OT campuses have detailed local control cabinets")
	var actor: ResidentView = main.get_node("Residents/Sarah")
	# Earlier interior checks can leave Sarah seated. Arrange a real, validated
	# workstation aisle so this check measures walking rather than elapsed timing.
	var walk: PackedVector3Array = actor.workplace.station_path(actor.workstation)
	actor.global_position = walk[2]
	actor.velocity = Vector3.ZERO
	actor._path = PackedVector3Array([walk[3]])
	actor.waypoint = 0
	actor.indoor_activity = "walking"
	actor.avatar.activity_pose = "walking"
	actor.avatar.gait_phase = 0.0
	var leg: Node3D = actor.avatar.find_child("Leg_L", true, false) as Node3D
	var arm: Node3D = actor.avatar.find_child("Arm_L", true, false) as Node3D
	var pose: Transform3D = main.rig.camera.global_transform
	main.rig.set_process(false)
	main.rig.camera.global_position = actor.global_position + Vector3(0, 2, 5)
	main.rig.camera.look_at(actor.global_position + Vector3(0, 1, 0))
	await get_tree().process_frame
	var leg_start: float = leg.rotation.x
	var arm_start: float = arm.rotation.x
	WorldService.set_paused(false)
	await get_tree().create_timer(0.6).timeout
	check(absf(leg.rotation.x - leg_start) > 0.02 and absf(arm.rotation.x - arm_start) > 0.02, "Walking residents actually animate opposing limb joints")
	WorldService.set_paused(true)
	leg_start = leg.rotation.x
	arm_start = arm.rotation.x
	await get_tree().create_timer(0.15).timeout
	check(is_equal_approx(leg.rotation.x, leg_start) and is_equal_approx(arm.rotation.x, arm_start), "Simulation pause freezes the human gait")
	actor.in_conversation = true
	WorldService.set_paused(false)
	await get_tree().create_timer(0.15).timeout
	check(is_equal_approx(leg.rotation.x, leg_start) and is_equal_approx(arm.rotation.x, arm_start), "A conversation holds the human pose while the world runs")
	actor.in_conversation = false
	WorldService.set_paused(true)
	main.rig.camera.global_transform = pose
	main.rig.set_process(true)
	for resident: ResidentView in get_tree().get_nodes_in_group("residents"):
		resident.reset_pose()
	for person: Node in get_tree().get_nodes_in_group("regional_personnel"):
		person.call("reset_pose")

func check_region(main: Node3D, player: ResearchPlayer) -> void:
	check(get_tree().get_nodes_in_group("region_cities").size() == 6, "Six cities share the coastal region")
	check(get_tree().get_nodes_in_group("ports").size() == 6 and get_tree().get_nodes_in_group("rail_stations").size() == 6, "Every city has a port and a rail station")
	check(get_tree().get_nodes_in_group("road_bridges").size() == 5 and get_tree().get_nodes_in_group("rail_bridges").size() == 5, "All five intercity crossings have road and rail links")
	check(get_tree().get_nodes_in_group("buses").size() >= 3 and get_tree().get_nodes_in_group("ships").size() >= 3 and get_tree().get_nodes_in_group("trains").size() >= 2, "Buses, ships and trains spawn on regional routes")
	var communities: Array[String] = Layout.CITY_NAMES.duplicate()
	communities.append_array(["Pinehaven", "Riverbend Village", "Hillstead Village"])
	for city: Dictionary in WorldService.adapter.companies.config.cities: communities.append(city.name)
	for country: Dictionary in WorldService.adapter.companies.config.countries:
		if country.size[0] > 0: communities.append(country.name + " Community")
	for site: Node in get_tree().get_nodes_in_group("developing_communities"):
		communities.append(site.get("community"))
	for community: String in communities:
		var security := false
		var fire := false
		var police := false
		for office: Node in get_tree().get_nodes_in_group("security_offices"):
			if office.get("community") == community:
				security = true
		for station: Node in get_tree().get_nodes_in_group("fire_stations"):
			if station.get("community") == community:
				fire = true
		for office: Node in get_tree().get_nodes_in_group("police_offices"):
			if office.get("community") == community:
				police = true
		check(security and fire and police, "Police, security and fire services cover " + community)
	check(get_tree().get_nodes_in_group("police_offices").size() == communities.size(), "Every community has a separate police office")
	check(get_tree().get_nodes_in_group("fire_engines").size() == communities.size(), "Every community has a fire engine")
	check(get_tree().get_nodes_in_group("cars").size() >= 6, "Moving cars populate city streets and intercity bridges")
	check(get_tree().get_nodes_in_group("electricity_grids").size() == 1 and get_tree().get_nodes_in_group("power_pylons").size() >= 18, "Visible regional electricity grid connects the districts")
	check(get_tree().get_nodes_in_group("forests").size() == 2 and get_tree().get_nodes_in_group("settlements").size() == 6, "Forests, the original settlements and three international communities load")
	var categories: Array[String] = []
	var grid_site: Node3D
	for site: Node3D in get_tree().get_nodes_in_group("regional_sites"):
		var information: Dictionary = site.call("information")
		categories.append(information.category)
		if information.id == "site-grid":
			grid_site = site
	for category: String in ["ICS / Power", "ICS / Water", "ICS / Telecom", "Manufacturing", "Government", "Military", "Security services", "Shopping mall", "Market", "Fire service", "Police service"]:
		check(category in categories, "Regional site category " + category)
	var industrial_sectors: Array[String] = []
	var supported_entrances := true
	var unique_ids := true
	var seen_ids: Dictionary = {}
	for site: Node3D in get_tree().get_nodes_in_group("regional_sites"):
		var information: Dictionary = site.call("information")
		if seen_ids.has(information.id):
			unique_ids = false
		seen_ids[information.id] = true
		if not information.ot_sector.is_empty():
			if information.ot_sector not in industrial_sectors:
				industrial_sectors.append(information.ot_sector)
			var at: Vector3 = site.interaction_position()
			var ground_ray := PhysicsRayQueryParameters3D.create(at + Vector3(0, 2, 0), at - Vector3(0, 2, 0), 1)
			if main.get_world_3d().direct_space_state.intersect_ray(ground_ray).is_empty():
				supported_entrances = false
	for sector: String in ["Energy", "Water", "Wastewater", "Telecommunications", "Manufacturing", "Food processing", "Healthcare", "Pharmaceuticals", "Oil and gas", "Mining", "Ports and logistics", "Rail and transit", "Aviation", "Agriculture", "Waste and recycling", "Data centres", "District heating", "Building automation", "Road transport", "Automotive manufacturing"]:
		check(sector in industrial_sectors, "OT / ICS sector " + sector)
	check(supported_entrances, "All sector-specific OT entrances stand on physical land")
	check(unique_ids, "Inspectable regional sites have unique stable identifiers")
	check(get_tree().get_nodes_in_group("regional_personnel").size() >= 35, "Security staff, workers, vendors, shoppers and commuters inhabit the region")
	var state_before: Dictionary = WorldService.snapshot()
	player.position = grid_site.interaction_position()
	main.call("interact")
	check(SceneCoordinator.selected_entity_id == "site-grid" and main.hud.inspector_text.text.contains("ICS / Power"), "Nearby E inspects regional ICS infrastructure")
	check(WorldService.snapshot() == state_before, "Regional exterior inspection leaves authoritative operations unchanged")
	main.rig.show_region()
	await get_tree().create_timer(0.8).timeout
	check(main.rig.camera.position.y > 650, "Region overview includes the cities and inland settlements")
	main.rig.show_city(Vector3(-338, 0, -154))
	await get_tree().create_timer(0.8).timeout
	var factory: Node3D
	for site: Node3D in get_tree().get_nodes_in_group("regional_sites"):
		if site.get("entity_id") == "site-foundry":
			factory = site
	var factory_screen: Vector2 = main.rig.camera.unproject_position(factory.global_position + Vector3(0, 3, 0))
	check(main.call("select_at", factory_screen) == "site-foundry", "Overhead selection identifies manufacturing companies")
	SceneCoordinator.toggle_mode()
	await get_tree().create_timer(0.8).timeout
	var all_roads_supported := true
	for bus: Node3D in get_tree().get_nodes_in_group("buses"):
		var path: PackedVector3Array = bus.get("route")
		for index: int in range(path.size()):
			for fraction: float in [0.0, 0.25, 0.5, 0.75]:
				var at: Vector3 = path[index].lerp(path[(index + 1) % path.size()], fraction)
				var ray := PhysicsRayQueryParameters3D.create(at + Vector3(0, 2, 0), at - Vector3(0, 2, 0), 1)
				if main.get_world_3d().direct_space_state.intersect_ray(ray).is_empty():
					all_roads_supported = false
	check(all_roads_supported, "Every bus route segment has a road or bridge beneath it")
	var clear_shipping := true
	for ship: Node3D in get_tree().get_nodes_in_group("ships"):
		var path: PackedVector3Array = ship.get("route")
		for index: int in range(path.size()):
			for fraction: float in [0.0, 0.25, 0.5, 0.75]:
				var at: Vector3 = path[index].lerp(path[(index + 1) % path.size()], fraction)
				if Layout.is_ground_land(at):
					clear_shipping = false
		var river_ray := PhysicsRayQueryParameters3D.create(Vector3(142, 4.5, -4), Vector3(142, 0.5, -4), 1)
		if not main.get_world_3d().direct_space_state.intersect_ray(river_ray).is_empty():
			clear_shipping = false
	check(clear_shipping, "Shipping routes stay on water with clearance beneath the road bridges")
	var vehicles: Array[Node] = get_tree().get_nodes_in_group("regional_vehicles")
	var poses: Array[Vector3] = []
	var train_camera_poses: Dictionary = {}
	var joint_poses: Array[Transform3D] = []
	for joint: Node3D in get_tree().get_nodes_in_group("robot_motion_joints"):
		joint_poses.append(joint.transform)
	var carrier_poses: Array[Vector3] = []
	for carrier: Node3D in get_tree().get_nodes_in_group("assembly_car_bodies"):
		carrier_poses.append(carrier.global_position)
	for sensor: Node3D in get_tree().get_nodes_in_group("train_cameras"):
		train_camera_poses[sensor.entity_id] = {"global": sensor.global_position, "local": sensor.transform}
	for actor: Node3D in vehicles:
		poses.append(actor.position)
	var person_poses: Dictionary = {}
	for actor: Node3D in get_tree().get_nodes_in_group("regional_personnel"):
		person_poses[actor.entity_id] = actor.global_position
	await get_tree().create_timer(0.15).timeout
	var paused_traffic := true
	for index: int in range(vehicles.size()):
		if (vehicles[index] as Node3D).position.distance_to(poses[index]) > 0.01:
			paused_traffic = false
	check(paused_traffic, "Simulation pause also stops regional traffic")
	WorldService.set_paused(false)
	await get_tree().create_timer(6.3).timeout
	var moving_traffic := true
	for actor: Node3D in vehicles:
		if actor.get("distance_travelled") < 1:
			moving_traffic = false
	check(moving_traffic, "Every bus, train and ship advances along its route")
	var cameras_follow_trains := true
	for sensor: Node3D in get_tree().get_nodes_in_group("train_cameras"):
		var before: Dictionary = train_camera_poses[sensor.entity_id]
		if sensor.global_position.distance_to(before.global) < 1 or not sensor.transform.is_equal_approx(before.local):
			cameras_follow_trains = false
	check(cameras_follow_trains, "Train CCTV moves with its carriage while retaining its mounting position")
	var working_robots := true
	for robot: Node3D in get_tree().get_nodes_in_group("robots"):
		if robot.phase < 1 or (robot.robot_kind == 0 and robot.distance_travelled < 1):
			working_robots = false
	check(working_robots, "All robots advance their inspection, assembly or service demonstrations")
	var joints_move := true
	var joints: Array[Node] = get_tree().get_nodes_in_group("robot_motion_joints")
	for index: int in range(joints.size()):
		if (joints[index] as Node3D).transform.is_equal_approx(joint_poses[index]):
			joints_move = false
	check(joints_move, "Robot arms and sensor heads visibly articulate")
	var moving_lines := true
	for plant: Node3D in get_tree().get_nodes_in_group("automotive_plants"):
		if plant.conveyor_phase < 1:
			moving_lines = false
	check(moving_lines, "Both car manufacturing plants advance their conveyors")
	var cars_move := true
	var carriers: Array[Node] = get_tree().get_nodes_in_group("assembly_car_bodies")
	for index: int in range(carriers.size()):
		if (carriers[index] as Node3D).global_position.distance_to(carrier_poses[index]) < 1:
			cars_move = false
	check(cars_move, "Every car body moves along its assembly conveyor")
	var activities := true
	for actor: Node3D in get_tree().get_nodes_in_group("regional_personnel"):
		if actor.get("activity_cycles") < 1 and actor.global_position.distance_to(person_poses[actor.entity_id]) < 0.5:
			activities = false
			print("STALLED_PERSON ", actor.entity_id)
	check(activities, "Regional people progress through work, shopping and patrol activities")
	WorldService.set_paused(true)
	# Cross the join between the sloped eastern approach and the river deck.
	player.position = Vector3(108, 8.2, -4)
	player.velocity = Vector3.ZERO
	Input.action_press("sprint")
	Input.action_press("move_right")
	await get_tree().create_timer(0.8).timeout
	Input.action_release("move_right")
	Input.action_release("sprint")
	check(player.position.x > 111 and player.position.y > 7 and player.is_on_floor(), "Player can walk from the approach onto the river bridge")
	player.position = Vector3(284, 0.2, 23)
	player.velocity = Vector3.ZERO
	await get_tree().create_timer(0.25).timeout
	check(player.is_on_floor(), "Meridian Bay has physical walkable streets")
	check(main.call("_safe_position", [284.0, 0.2, 23.0], main.SPAWN).x > 280, "Snapshot restoration accepts positions in the other cities")
	var safe_water: Vector3 = main.call("_safe_position", [142.0, 0.2, 50.0], main.SPAWN)
	check(Layout.is_land(safe_water), "Invalid water positions recover to a city")
	var recovery: Vector3 = player.last_safe_position
	player.position.y = -8
	await get_tree().physics_frame
	await get_tree().physics_frame
	check(player.position.distance_to(recovery) < 1, "Falling into the sea returns the player to solid ground")
	main.call("reset_world")
	WorldService.set_paused(true)
	var reset_traffic := true
	for actor: Node3D in vehicles:
		if actor.get("distance_travelled") != 0:
			reset_traffic = false
	check(reset_traffic, "World reset restores every regional transport route")
	var reset_automation := true
	for robot: Node3D in get_tree().get_nodes_in_group("robots"):
		if robot.phase != 0 or robot.distance_travelled != 0:
			reset_automation = false
	for plant: Node3D in get_tree().get_nodes_in_group("automotive_plants"):
		if plant.conveyor_phase != 0:
			reset_automation = false
	check(reset_automation, "World reset restores robots and vehicle assembly lines")
	print("REGION_INVENTORY ", JSON.stringify({"cities": get_tree().get_nodes_in_group("region_cities").size(), "towers": get_tree().get_nodes_in_group("city_buildings").size(), "people": get_tree().get_nodes_in_group("regional_personnel").size() + get_tree().get_nodes_in_group("residents").size(), "sites": get_tree().get_nodes_in_group("regional_sites").size(), "security_offices": get_tree().get_nodes_in_group("security_offices").size(), "police_offices": get_tree().get_nodes_in_group("police_offices").size(), "fire_stations": get_tree().get_nodes_in_group("fire_stations").size(), "ot_sectors": industrial_sectors.size(), "vehicles": vehicles.size(), "cctv": get_tree().get_nodes_in_group("surveillance_cameras").size(), "street_cameras": get_tree().get_nodes_in_group("street_cameras").size(), "building_cameras": get_tree().get_nodes_in_group("building_cameras").size(), "train_cameras": get_tree().get_nodes_in_group("train_cameras").size(), "robots": get_tree().get_nodes_in_group("robots").size(), "ai_equipment": get_tree().get_nodes_in_group("ai_equipment").size(), "car_plants": get_tree().get_nodes_in_group("automotive_plants").size()}))
	region_checked = true

func check_cameras(main: Node3D, player: ResearchPlayer) -> void:
	var cameras: Array[Node] = get_tree().get_nodes_in_group("surveillance_cameras")
	var ids: Dictionary = {}
	var unique := true
	var street_camera: Node3D
	for sensor: Node3D in cameras:
		if ids.has(sensor.entity_id):
			unique = false
		ids[sensor.entity_id] = true
		if sensor.entity_id == "cctv-street-1--42-16":
			street_camera = sensor
	check(unique and not cameras.is_empty(), "CCTV records have unique identifiers")
	for index: int in range(Layout.CITY_CENTERS.size()):
		var coverage := 0
		for sensor: Node3D in get_tree().get_nodes_in_group("street_cameras"):
			if Vector2(sensor.global_position.x - Layout.CITY_CENTERS[index].x, sensor.global_position.z - Layout.CITY_CENTERS[index].z).length() < 112:
				coverage += 1
		check(coverage >= 10, Layout.CITY_NAMES[index] + " has street CCTV coverage")
	for place: Node3D in get_tree().get_nodes_in_group("settlements"):
		var homes := 0
		var streets := 0
		for sensor: Node3D in cameras:
			if sensor.entity_id.begins_with("cctv-" + place.entity_id + "-home-"):
				homes += 1
			if sensor.entity_id.begins_with("cctv-street-" + place.entity_id):
				streets += 1
		check(homes == 4 and streets >= 2, place.site_name + " has home and street cameras")
	var covered_buildings := true
	for group: String in ["facilities", "city_buildings", "regional_sites", "rail_stations"]:
		for building: Node3D in get_tree().get_nodes_in_group(group):
			var mounted := false
			for sensor: Node3D in get_tree().get_nodes_in_group("building_cameras"):
				if sensor.get_parent() == building:
					mounted = true
			covered_buildings = covered_buildings and mounted
	check(covered_buildings, "Every tower, facility, regional campus and station has building CCTV")
	for train: Node3D in get_tree().get_nodes_in_group("trains"):
		var mounted := 0
		for sensor: Node3D in get_tree().get_nodes_in_group("train_cameras"):
			if sensor.get_parent() == train:
				mounted += 1
		check(mounted == 3, train.route_name + " has CCTV on all three carriages")
	if street_camera == null:
		check(false, "Central street camera is available for interaction")
		return
	var state: Dictionary = WorldService.snapshot()
	player.position = street_camera.interaction_position()
	player.velocity = Vector3.ZERO
	main.call("interact")
	check(SceneCoordinator.selected_entity_id == street_camera.entity_id and main.hud.inspector_text.text.contains("CCTV / Street approach"), "Approaching street CCTV and pressing E opens its inspector")
	main.rig.show_city(street_camera.global_position * Vector3(1, 0, 1))
	await get_tree().create_timer(0.8).timeout
	await get_tree().physics_frame
	var screen: Vector2 = main.rig.camera.unproject_position(street_camera.global_position)
	check(main.call("select_at", screen) == street_camera.entity_id, "Overhead raycast selects the CCTV hardware")
	check(WorldService.snapshot() == state, "CCTV inspection preserves authoritative state")
	SceneCoordinator.toggle_mode()
	await get_tree().create_timer(0.8).timeout
	player.position = main.SPAWN
	player.velocity = Vector3.ZERO
	SceneCoordinator.select("")
	cameras_checked = true

func check_automation(main: Node3D, player: ResearchPlayer) -> void:
	var robots: Array[Node] = get_tree().get_nodes_in_group("robots")
	var equipment: Array[Node] = get_tree().get_nodes_in_group("ai_equipment")
	var unique := true
	var ids: Dictionary = {}
	for group: String in ["robots", "ai_equipment", "regional_sites", "surveillance_cameras", "construction_machines"]:
		for item: Node in get_tree().get_nodes_in_group(group):
			if ids.has(item.entity_id):
				unique = false
			ids[item.entity_id] = true
	check(unique, "Robots, equipment, campuses and CCTV have distinct identifiers")
	check(get_tree().get_nodes_in_group("automation_lobbies").size() == 6, "Each city has an open automation lobby")
	var covered_sites := true
	for site: Node3D in get_tree().get_nodes_in_group("ot_infrastructure"):
		var robot_found := false
		var equipment_found := false
		for robot: Node in robots:
			if robot.site_id == site.entity_id:
				robot_found = true
		for item: Node in equipment:
			if item.site_id == site.entity_id:
				equipment_found = true
		covered_sites = covered_sites and robot_found and equipment_found
	check(covered_sites, "Every regional OT / ICS campus has a robot and AI equipment")
	check(not get_tree().get_nodes_in_group("service_robots").is_empty() and not get_tree().get_nodes_in_group("industrial_robots").is_empty() and not get_tree().get_nodes_in_group("inspection_robots").is_empty(), "Service robots, assembly arms and inspection robots are present")
	var lobby: Node3D = get_tree().get_first_node_in_group("automation_lobbies")
	var lobby_size: Vector2 = lobby.get("footprint")
	player.position = lobby.global_position + Vector3(0, 0.2, lobby_size.y / 2 + 3)
	player.velocity = Vector3.ZERO
	Input.action_press("move_forward")
	await get_tree().create_timer(0.9).timeout
	Input.action_release("move_forward")
	check(player.position.z < lobby.global_position.z + lobby_size.y / 2 and player.is_on_floor(), "Researcher can walk inside the equipped tower lobby")
	check(get_tree().get_nodes_in_group("automotive_plants").size() == 2, "Two dedicated car manufacturing plants load")
	check(get_tree().get_nodes_in_group("assembly_car_bodies").size() == 12, "Car bodies occupy both plants' assembly conveyors")
	for plant: Node3D in get_tree().get_nodes_in_group("automotive_plants"):
		var arms := 0
		for robot: Node3D in robots:
			if robot.site_id == plant.entity_id and robot.robot_kind == 1:
				arms += 1
		check(arms == 6, plant.site_name + " has six assembly robot arms")
		check(main.call("_safe_position", [plant.position.x, 0.2, plant.position.z], main.SPAWN).distance_to(plant.position) < 1, plant.site_name + " supports restored researcher positions")
		player.position = plant.position + Vector3(0, 0.2, 21)
		player.velocity = Vector3.ZERO
		Input.action_press("move_forward")
		await get_tree().create_timer(0.9).timeout
		Input.action_release("move_forward")
		check(player.position.z < plant.position.z + 18 and player.is_on_floor(), "Researcher can enter " + plant.site_name + " through its assembly doorway")
	var phases: Array[float] = []
	for robot: Node3D in robots:
		phases.append(robot.phase)
	var line_phases: Array[float] = []
	for plant: Node3D in get_tree().get_nodes_in_group("automotive_plants"):
		line_phases.append(plant.conveyor_phase)
	await get_tree().create_timer(0.15).timeout
	var automation_paused := true
	for index: int in range(robots.size()):
		if robots[index].phase != phases[index]:
			automation_paused = false
	var plants: Array[Node] = get_tree().get_nodes_in_group("automotive_plants")
	for index: int in range(plants.size()):
		if plants[index].conveyor_phase != line_phases[index]:
			automation_paused = false
	check(automation_paused, "Simulation pause stops all robots and assembly conveyors")
	var state: Dictionary = WorldService.snapshot()
	var robot: Node3D = robots[0] as Node3D
	player.position = robot.interaction_position()
	player.velocity = Vector3.ZERO
	main.call("interact")
	check(SceneCoordinator.selected_entity_id == robot.entity_id and main.hud.inspector_text.text.contains("Robot /"), "Nearby E inspects a plant robot")
	var destinations: OptionButton = main.hud.root.find_child("RegionDestinations", true, false) as OptionButton
	check(destinations.item_count == Layout.CITY_NAMES.size() + 2 + get_tree().get_nodes_in_group("regional_destinations").size(), "Region destinations include both car manufacturing plants and landmarks")
	destinations.item_selected.emit(Layout.CITY_NAMES.size())
	await get_tree().create_timer(0.8).timeout
	check(main.rig.overhead_focus.distance_to((plants[0] as Node3D).global_position) < 0.1, "Choosing a car plant focuses its assembly campus")
	var item: Node3D = equipment[0] as Node3D
	main.rig.show_city(item.global_position * Vector3(1, 0, 1))
	await get_tree().create_timer(0.8).timeout
	await get_tree().physics_frame
	var screen: Vector2 = main.rig.camera.unproject_position(item.global_position + Vector3(0, 1.1, 0))
	check(main.call("select_at", screen) == item.entity_id and main.hud.inspector_text.text.contains("AI equipment /"), "Overhead selection identifies a plant AI compute cabinet")
	check(WorldService.snapshot() == state, "Robot and equipment inspection preserves authoritative operations")
	SceneCoordinator.toggle_mode()
	await get_tree().create_timer(0.8).timeout
	player.position = main.SPAWN
	player.velocity = Vector3.ZERO
	SceneCoordinator.select("")
	automation_checked = true

func check_developments(main: Node3D, player: ResearchPlayer) -> void:
	check(get_tree().get_nodes_in_group("stadiums").size() == 1, "Harbor Arena loads with the region")
	check(get_tree().get_nodes_in_group("construction_towers").size() == 2, "Two towers are visibly under construction")
	check(get_tree().get_nodes_in_group("construction_sites").size() == 3, "Tower and community construction sites load")
	check(get_tree().get_nodes_in_group("developing_communities").size() == 1, "Brookfield is a community under construction")
	var street_coverage := 0
	for camera: Node in get_tree().get_nodes_in_group("street_cameras"):
		if camera.get("entity_id").begins_with("cctv-street-build-brookfield-"):
			street_coverage += 1
	check(street_coverage >= 2, "Brookfield has street CCTV alongside its community services")
	var stages: Dictionary = {}
	for home: Node in get_tree().get_nodes_in_group("construction_homes"):
		stages[home.get_meta("construction_stage")] = true
	check(get_tree().get_nodes_in_group("construction_homes").size() == 8 and stages.size() == 3, "Brookfield has homes at foundation, frame and wall stages")
	check(get_tree().get_nodes_in_group("construction_workers").size() >= 20 and get_tree().get_nodes_in_group("scaffold_workers").size() == 4, "Construction crews work on the ground and scaffolding")
	for group: String in ["tower_cranes", "excavators", "dump_trucks", "bulldozers"]:
		check(not get_tree().get_nodes_in_group(group).is_empty(), "Construction machine type " + group)
	var supported := true
	for site: Node3D in get_tree().get_nodes_in_group("regional_destinations"):
		var at: Vector3 = site.interaction_position()
		var ray := PhysicsRayQueryParameters3D.create(at + Vector3.UP * 2, at - Vector3.UP * 2, 1)
		if main.get_world_3d().direct_space_state.intersect_ray(ray).is_empty() or not Layout.is_ground_land(at):
			supported = false
		check(main.call("_safe_position", [at.x, 0.2, at.z], main.SPAWN).distance_to(at) < 1, site.site_name + " accepts saved researcher positions")
	check(supported, "Every new landmark entrance has physical land and road access")
	var crane_clearance := true
	for crane: Node3D in get_tree().get_nodes_in_group("tower_cranes"):
		if crane.global_position.y + crane.mast_height + 1 > Layout.OVERHEAD_MIN:
			crane_clearance = false
	check(crane_clearance, "Closest overhead view clears construction crane tops")
	var stadium: Node3D = get_tree().get_first_node_in_group("stadiums")
	player.position = stadium.position + Vector3(0, 0.2, 59)
	player.velocity = Vector3.ZERO
	Input.action_press("move_forward")
	await get_tree().create_timer(1.2).timeout
	Input.action_release("move_forward")
	check(player.position.z < stadium.position.z + 54.5 and player.is_on_floor(), "Researcher can enter the stadium concourse through the public gate")
	var machines: Array[Node] = get_tree().get_nodes_in_group("construction_machines")
	var machine_poses: Array[Transform3D] = []
	for machine: Node3D in machines:
		machine_poses.append(machine.transform)
	var parts: Array[Node] = get_tree().get_nodes_in_group("construction_motion_parts")
	var part_poses: Array[Transform3D] = []
	for part: Node3D in parts:
		part_poses.append(part.transform)
	var ball: Node3D = get_tree().get_first_node_in_group("practice_balls")
	var ball_at: Vector3 = ball.position
	await get_tree().create_timer(0.15).timeout
	var paused := ball.position.is_equal_approx(ball_at)
	for index: int in range(machines.size()):
		paused = paused and (machines[index] as Node3D).transform.is_equal_approx(machine_poses[index])
	for index: int in range(parts.size()):
		paused = paused and (parts[index] as Node3D).transform.is_equal_approx(part_poses[index])
	check(paused, "Pause stops cranes, digging arms, trucks and stadium practice")
	WorldService.set_paused(false)
	await get_tree().create_timer(1.1).timeout
	WorldService.set_paused(true)
	var articulated := true
	for index: int in range(parts.size()):
		if (parts[index] as Node3D).transform.is_equal_approx(part_poses[index]):
			articulated = false
	check(articulated, "Crane booms, trolleys, hooks, digging arms and truck beds visibly animate")
	var deliveries_move := true
	for machine: Node3D in machines:
		if machine.route.size() > 1 and machine.distance_travelled < 1:
			deliveries_move = false
	check(deliveries_move, "Delivery trucks and bulldozer follow their work routes")
	check(ball.position.distance_to(ball_at) > 1, "Football practice moves the ball on the pitch")
	var state: Dictionary = WorldService.snapshot()
	var truck: Node3D = get_tree().get_first_node_in_group("dump_trucks")
	player.position = truck.interaction_position()
	player.velocity = Vector3.ZERO
	main.call("interact")
	check(SceneCoordinator.selected_entity_id == truck.entity_id and main.hud.inspector_text.text.contains("Construction / Dump truck"), "Nearby E inspects construction machinery")
	var destinations: OptionButton = main.hud.root.find_child("RegionDestinations", true, false) as OptionButton
	var stadium_index := -1
	for index: int in range(destinations.item_count):
		if destinations.get_item_text(index) == "Harbor Arena":
			stadium_index = index
	check(stadium_index >= 0, "Destination dropdown includes the stadium and development sites")
	if stadium_index < 0:
		return
	destinations.item_selected.emit(stadium_index)
	await get_tree().create_timer(0.8).timeout
	check(main.rig.overhead_focus.distance_to(stadium.global_position) < 0.1, "Choosing Harbor Arena focuses the stadium")
	await get_tree().physics_frame
	var screen: Vector2 = main.rig.camera.unproject_position(stadium.position + Vector3(0, 0.2, 0))
	check(main.call("select_at", screen) == stadium.entity_id, "Overhead selection identifies the stadium pitch")
	check(WorldService.snapshot() == state, "Stadium and machinery inspection preserve authoritative operations")
	SceneCoordinator.toggle_mode()
	await get_tree().create_timer(0.8).timeout
	main.call("reset_world")
	WorldService.set_paused(true)
	var reset: bool = stadium.practice_phase == 0
	for machine: Node3D in machines:
		reset = reset and machine.phase == 0 and machine.distance_travelled == 0
	check(reset, "Reset restores construction machinery and stadium practice")
	print("DEVELOPMENT_INVENTORY ", JSON.stringify({"stadiums": get_tree().get_nodes_in_group("stadiums").size(), "construction_towers": get_tree().get_nodes_in_group("construction_towers").size(), "developing_communities": get_tree().get_nodes_in_group("developing_communities").size(), "construction_homes": get_tree().get_nodes_in_group("construction_homes").size(), "workers": get_tree().get_nodes_in_group("construction_workers").size(), "machines": machines.size()}))
	development_checked = true
