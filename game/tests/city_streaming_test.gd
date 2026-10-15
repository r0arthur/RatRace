extends Node

const Fixture = preload("res://scripts/builder/builder_fixture.gd")
var checks := 0
var failures := 0
var geometry: CityGeometryStreaming
var main: Node3D

func _ready() -> void:
	WorldService.set_paused(true)
	call_deferred("_run")

func check(ok: bool, description: String) -> void:
	checks += 1
	if ok: print("PASS ", description)
	else:
		failures += 1
		push_error("FAIL " + description)

func settle(focus: Vector3, player: Vector3, overview: bool = false, selected: String = "") -> bool:
	var deadline: int = Time.get_ticks_msec() + 15000
	while Time.get_ticks_msec() < deadline:
		geometry.stream_at(focus, player, overview, selected)
		geometry._finish_loads()
		var stats: Dictionary = geometry.statistics()
		if stats.pending_loads == 0 and stats.wanted_regions.all(func(id: String) -> bool: return is_instance_valid(geometry.chunks[id].root)): return true
		await get_tree().process_frame
	return false

func geometry_digest(id: String) -> String:
	var values: Array = []
	for node: Node3D in geometry.renderers(id):
		var content: Array = [node.get_class(), node.global_transform, node.get_meta("interior_scope_id", 0), node.get("material_override").get_class()]
		if node is MeshInstance3D:
			for index: int in range(node.mesh.get_surface_count()): content.append(node.mesh.surface_get_arrays(index))
		elif node is MultiMeshInstance3D:
			content.append(node.multimesh.instance_count)
			for index: int in range(node.multimesh.instance_count): content.append(node.multimesh.get_instance_transform(index))
		values.append(content)
	return var_to_bytes(values).hex_encode().sha256_text()

func _run() -> void:
	main = $Main
	geometry = main.get_node("CityGeometryStreaming")
	await get_tree().physics_frame
	await get_tree().physics_frame
	check(not geometry.enabled and not geometry.prepared, "legacy headless checks retain their complete physical scene")
	var original: String = Fixture.signature(WorldService.adapter.snapshot())
	var rooms: int = get_tree().get_nodes_in_group("walkable_interiors").size()
	var identities: int = get_tree().get_nodes_in_group("surveillance_cameras").size()
	geometry.set_enabled(true)
	var deadline: int = Time.get_ticks_msec() + 30000
	while not geometry.prepared and Time.get_ticks_msec() < deadline: await get_tree().process_frame
	check(geometry.prepared and geometry.chunks.size() == 12, "twelve existing cities have real serialized geometry chunks")
	if not geometry.prepared:
		get_tree().quit(1)
		return
	geometry.set_process(false)
	check(geometry.statistics().released_source_meshes > 10000, "packed batches release duplicate original mesh resources")
	check(get_tree().get_nodes_in_group("city_skyline_proxies").size() == 12, "each city retains a cheap skyline representation")
	check(await settle(Vector3.ZERO, Vector3.ZERO), "nearby city detail settles through bounded asynchronous loads")
	check(geometry.statistics().loaded_regions.size() <= 6 and geometry.statistics().resident_detail_nodes < geometry.statistics().total_detail_nodes, "distance frees distant rendering nodes under the configured budget")
	main.hud.show_regions("region-harbor-reach")
	var panel: RegionalPanel = main.hud.regions
	panel.refresh()
	await get_tree().process_frame
	await get_tree().process_frame
	check(panel.geometry_streaming.button_pressed and panel.connection_label.text.contains("City detail"), "K panel exposes geometry streaming and confirmed load status")
	check(panel.size.x <= 1280 and panel.size.y <= 800, "geometry controls preserve the operations panel viewport bounds")
	if panel.size.x > 1280 or panel.size.y > 800: print("CITY_PANEL_SIZE ", panel.size)
	main.hud.close_overlay()
	check(Fixture.signature(WorldService.adapter.snapshot()) == original, "packing and unloading never modify authoritative world state")
	check(get_tree().get_nodes_in_group("walkable_interiors").size() == rooms and get_tree().get_nodes_in_group("surveillance_cameras").size() == identities, "collision rooms and inspection identities remain registered")
	check(not is_instance_valid(geometry.chunks["region-paris"].root) and geometry._proxies["region-paris"].visible, "Paris detail is freed while its skyline remains visible")
	var paris: Node3D
	for building: Node3D in get_tree().get_nodes_in_group("company_buildings"):
		if building.entity_id == "company-mistral": paris = building
	check(paris != null and not main.entity_information(paris.interior.entity_id).is_empty(), "unloaded city preserves walkable-room inspection records")
	var room: WalkableInterior = paris.interior
	var ray := PhysicsRayQueryParameters3D.create(room.to_global(Vector3(0, 2, -room.room_size.z / 2 - 4)), room.to_global(Vector3(0, 2, 0)), 1)
	check(not main.get_world_3d().direct_space_state.intersect_ray(ray).is_empty(), "unloaded campus walls still physically block entry outside the doorway")
	check(await settle(Vector3(1500, 0, -1350), Vector3.ZERO), "camera focus asynchronously restores Paris detail")
	check(is_instance_valid(geometry.chunks["region-district-zero"].root) and is_instance_valid(geometry.chunks["region-paris"].root), "looking overseas keeps the researcher's local city loaded")
	var root: Node3D = geometry.chunks["region-paris"].root
	var before: String = geometry_digest("region-paris")
	var weak: WeakRef = weakref(root)
	var mesh_weak: WeakRef = weakref(root.get_child(0).get("mesh") if root.get_child(0) is MeshInstance3D else root.get_child(0).get("multimesh"))
	check(await settle(Vector3.ZERO, Vector3.ZERO), "returning camera focus unloads distant detail again")
	check(weak.get_ref() == null and mesh_weak.get_ref() == null, "unloading frees both scene nodes and their mesh resources")
	check(not ResourceLoader.has_cached(geometry.chunks["region-paris"].path), "geometry scene resources do not remain in the engine's resource cache")
	room.roof.visible = false
	room.roof.visible = true
	check(await settle(Vector3(1500, 0, -1350), Vector3.ZERO), "revisiting a freed city reloads its cached scene")
	check(geometry_digest("region-paris") == before, "reloaded geometry and facade transforms match the original chunk")
	var roof_id: int = room.roof.get_instance_id()
	SceneCoordinator.mode = SceneCoordinator.Mode.OVERHEAD
	SceneCoordinator.select(room.owner_entity_id)
	room._visibility_timer = 0.0
	room._process(1.0)
	await get_tree().process_frame
	var scoped := 0
	var hidden := true
	for view: Node3D in geometry.renderers("region-paris"):
		if view.get_meta("interior_scope_id", 0) == roof_id:
			scoped += 1
			hidden = hidden and not view.is_visible_in_tree()
	check(scoped > 0 and hidden, "reloaded roofs and facades still follow the original interior cutaway")
	SceneCoordinator.mode = SceneCoordinator.Mode.IMMERSIVE
	SceneCoordinator.select("")
	room.roof.visible = true
	check(await settle(Vector3.ZERO, Vector3.ZERO, true), "regional overview keeps only nearby detailed cities")
	check(geometry.statistics().loaded_regions.size() <= 6 and not is_instance_valid(geometry.chunks["region-paris"].root), "wide overview uses distant skyline proxies")
	check(await settle(Vector3.ZERO, Vector3.ZERO, true, "region-paris"), "a selected city pins detail even during a wide overview")
	var action: Dictionary = WorldService.company_action("regional.start", "region-paris", {"scenario_id": "REGION-GRID-01", "defense_enabled": true})
	check(action.status == "accepted", "distant city still accepts authoritative scoped rehearsals")
	WorldService.advance_minutes(3)
	check(WorldService.adapter.regions.state.runs["REG-0001"].support_status == "DELIVERED", "distant support deadlines execute on the shared simulation clock")
	var country: Dictionary = geometry.Geography.country("country-coastal")
	main.player.global_position = geometry.Geography.vector(country.hub)
	var departed: Dictionary = main.get_node("TravelController").board("country-us", "plane")
	check(departed.status == "accepted", "international boarding retains its authority and physical departure point")
	check(await settle(Vector3.ZERO, main.player.global_position), "active journey prewarms its destination city")
	var trip: Dictionary = WorldService.adapter.companies.state.travel
	var destination_id: String = geometry.nearest_region(geometry.Geography.vector(geometry.Geography.country("country-us").landing))
	check(is_instance_valid(geometry.chunks[destination_id].root), "destination detail is ready before authoritative arrival")
	WorldService.advance_minutes(int(trip.arrival_time) - WorldService.adapter.sim_time)
	main.get_node("TravelController")._process(0.0)
	check(main.player.is_physics_processing() and await settle(main.player.global_position, main.player.global_position), "arrival restores walking with destination geometry and original collisions")
	var active: String = Fixture.signature(WorldService.adapter.snapshot())
	geometry.set_enabled(false)
	check(await settle(Vector3.ZERO, Vector3.ZERO), "disabling geometry streaming restores every city")
	check(geometry.statistics().loaded_regions.size() == 12, "all detailed scenes return when streaming is disabled")
	check(Fixture.signature(WorldService.adapter.snapshot()) == active, "detail restoration preserves the active regional rehearsal")
	main.save()
	main.reset_world()
	main.load_saved()
	WorldService.set_paused(true)
	check(Fixture.signature(WorldService.adapter.snapshot()) == active, "save/load preserves authority independently of geometry cache state")
	check(is_instance_valid(geometry.chunks["region-paris"].root), "world restore does not invalidate resident city geometry")
	var broken_id := "region-hangzhou"
	var file := FileAccess.open(geometry.chunks[broken_id].path, FileAccess.WRITE)
	file.store_string("invalid-cache")
	file.close()
	geometry._unload(broken_id)
	geometry.enabled = true
	geometry.stream_at(Vector3(2600, 0, -230), Vector3.ZERO, false)
	check(geometry.statistics().failed_regions.has(broken_id) and geometry._proxies[broken_id].visible, "corrupted cache fails closed and retains its skyline")
	check(Fixture.signature(WorldService.adapter.snapshot()) == active, "cache corruption cannot change simulation or event evidence")
	check(geometry.statistics().pending_loads <= 2, "asynchronous requests stay within the configured bound")
	var directory: String = geometry.cache_directory
	main.queue_free()
	await get_tree().process_frame
	check(not DirAccess.dir_exists_absolute(directory), "scene disposal removes only its generated cache directory")
	print("CITY_STREAMING_TESTS ", checks, " checks, ", failures, " failures")
	get_tree().quit(0 if failures == 0 else 1)
