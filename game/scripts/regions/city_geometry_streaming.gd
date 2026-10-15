class_name CityGeometryStreaming
extends Node3D

# Scene chunks contain static rendering only. World identities, collisions and clocks stay live.
signal changed
const Model = preload("res://scripts/regions/regional_model.gd")
const Seed = preload("res://scripts/data/world_seed.gd")
const Geography = preload("res://scripts/companies/international_layout.gd")
var enabled := DisplayServer.get_name() != "headless"
var prepared := false
var preparing := false
var status := "City geometry resident"
var cache_directory := ""
var chunks: Dictionary = {}
var _batcher: Node3D
var _proxies: Dictionary = {}
var _proxy_data: Dictionary = {}
var _prepare_ids: Array[String] = []
var _wanted: Array[String] = []
var _pending: Dictionary = {}
var _failed: Dictionary = {}
var _timer := 0.0
var _loads := 0
var _unloads := 0
var _released_sources := 0
var _last_load_ms := 0.0
var _max_load_ms := 0.0
var _prepare_started := 0
var _prepare_ms := 0.0
var _cache_failed := false
var _config: Dictionary = Seed.read_json("res://data/city_streaming.json")
var _threaded := DisplayServer.get_name() != "headless"

func _ready() -> void:
	add_to_group("city_geometry_streaming")
	WorldService.world_loaded.connect(func() -> void: _timer = 0.0)
	SceneCoordinator.mode_changed.connect(func() -> void: _timer = 0.0)
	SceneCoordinator.selection_changed.connect(func(_id: String) -> void: _timer = 0.0)

func nearest_region(at: Vector3) -> String:
	var result := ""
	var best := INF
	for region: Dictionary in Model.config().regions:
		var squared: float = Vector2(at.x - region.center[0], at.z - region.center[2]).length_squared()
		if squared < best:
			result = region.id
			best = squared
	return result

func bind_batcher(batcher: Node3D) -> void:
	_batcher = batcher
	if enabled: _begin_prepare()

func set_enabled(value: bool) -> void:
	if value and _cache_failed:
		enabled = false
		changed.emit()
		return
	enabled = value
	if enabled and not prepared and not preparing and _batcher != null: _begin_prepare()
	_timer = 0.0
	refresh()

func _root_for(id: String) -> Node3D:
	if not chunks.has(id):
		var root := Node3D.new()
		root.name = id.replace("-", "_")
		root.set_meta("city_region_id", id)
		root.set_meta("cache_version", int(_config.cache_version))
		add_child(root)
		chunks[id] = {"root": root, "path": cache_directory.path_join(id + ".scn"), "digest": "", "nodes": 0, "bytes": 0, "render_ids": []}
	return chunks[id].root

func _begin_prepare() -> void:
	preparing = true
	_prepare_started = Time.get_ticks_usec()
	status = "Preparing city geometry chunks"
	if cache_directory.is_empty(): cache_directory = "user://city_geometry_cache/%d-%d" % [OS.get_process_id(), get_instance_id()]
	if DirAccess.make_dir_recursive_absolute(cache_directory) != OK:
		_cache_failed = true
		preparing = false
		enabled = false
		status = "City cache unavailable / geometry stays resident"
		changed.emit()
		return
	for region: Dictionary in Model.config().regions:
		_root_for(region.id)
		_proxy_data[region.id] = []
		_prepare_ids.append(region.id)
	for source: MeshInstance3D in _batcher.get("_sources"):
		if source.mesh is BoxMesh:
			var size: Vector3 = source.mesh.size
			if size.y >= 4 and size.x >= 5 and size.z >= 5 and maxf(size.x, size.z) <= 160:
				var tint: Color = (source.material_override as ShaderMaterial).get_shader_parameter("base_color")
				_proxy_data[nearest_region(source.global_position)].append({"pose": source.global_transform.scaled_local(size), "color": tint})
	for view: Node3D in _batcher.get_children():
		var id: String = view.get_meta("city_region_id", "global")
		if not chunks.has(id): continue
		var root: Node3D = _root_for(id)
		view.reparent(root, true)
		view.owner = root
	_collect_facades(get_parent())
	for id: String in chunks:
		chunks[id].nodes = (chunks[id].root as Node3D).get_child_count()
		_build_proxy(id)
	changed.emit()

func _collect_facades(node: Node, scope_id: int = 0) -> void:
	if node == self or node == _batcher or node is CharacterBody3D or node.is_in_group("dynamic_visuals") or node.is_in_group("regional_vehicles") or node.is_in_group("robots") or node.is_in_group("construction_machines") or node.is_in_group("practice_balls") or node.is_in_group("forests"):
		return
	if node.is_in_group("interior_batch_scope"): scope_id = node.get_instance_id()
	if node is MultiMeshInstance3D and node.get_script() == null:
		var view := node as MultiMeshInstance3D
		var id: String = nearest_region(view.global_position)
		var root: Node3D = _root_for(id)
		view.set_meta("city_region_id", id)
		if scope_id != 0: view.set_meta("interior_scope_id", scope_id)
		view.reparent(root, true)
		view.owner = root
		_batcher.attach_scope(view)
		return
	for child: Node in node.get_children(): _collect_facades(child, scope_id)

func _build_proxy(id: String) -> void:
	var data: Array = _proxy_data[id]
	var mesh := BoxMesh.new()
	mesh.size = Vector3.ONE
	var instances := MultiMesh.new()
	instances.transform_format = MultiMesh.TRANSFORM_3D
	instances.use_colors = true
	instances.mesh = mesh
	instances.instance_count = data.size()
	for index: int in range(data.size()):
		instances.set_instance_transform(index, data[index].pose)
		instances.set_instance_color(index, data[index].color)
	var proxy := MultiMeshInstance3D.new()
	proxy.multimesh = instances
	var material := StandardMaterial3D.new()
	material.vertex_color_use_as_albedo = true
	material.roughness = 1.0
	proxy.material_override = material
	proxy.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	proxy.visible = false
	proxy.set_meta("city_region_id", id)
	proxy.add_to_group("city_skyline_proxies")
	add_child(proxy)
	_proxies[id] = proxy
	_proxy_data.erase(id)

func _cache_next() -> void:
	var id: String = _prepare_ids.pop_front()
	var root: Node3D = chunks[id].root
	var scene := PackedScene.new()
	var error: Error = scene.pack(root)
	if error == OK: error = ResourceSaver.save(scene, chunks[id].path, ResourceSaver.FLAG_COMPRESS)
	if error != OK:
		_cache_failed = true
		preparing = false
		enabled = false
		status = "City cache unavailable / geometry stays resident"
		for region_id: String in chunks: _attach_renderers(region_id)
		changed.emit()
		return
	chunks[id].digest = FileAccess.get_sha256(chunks[id].path)
	chunks[id].bytes = FileAccess.open(chunks[id].path, FileAccess.READ).get_length()
	if _prepare_ids.is_empty():
		for source: MeshInstance3D in _batcher.get("_sources"):
			if is_instance_valid(source):
				source.mesh = null
				_released_sources += 1
		_batcher.get("_sources").clear()
		prepared = true
		preparing = false
		for region_id: String in chunks: _attach_renderers(region_id)
		_prepare_ms = (Time.get_ticks_usec() - _prepare_started) / 1000.0
		_timer = 0.0
		refresh()

func interest_at(focus: Vector3, player: Vector3, overview: bool, selected_id: String = "") -> Array[String]:
	var result: Array[String] = [nearest_region(player)]
	if not overview and not result.has(nearest_region(focus)): result.append(nearest_region(focus))
	if not selected_id.is_empty() and chunks.has(selected_id) and not result.has(selected_id): result.append(selected_id)
	var trip: Dictionary = WorldService.researcher_trip()
	if not trip.is_empty() and trip.status == "IN_TRANSIT":
		for country_id: String in [trip.origin_country_id, trip.destination_country_id]:
			var country: Dictionary = Geography.country(country_id)
			var id: String = nearest_region(Geography.vector(country.dock if trip.mode == "ship" else country.landing))
			if not result.has(id): result.append(id)
	var candidates: Array = []
	for region: Dictionary in Model.config().regions:
		if result.has(region.id): continue
		var center := Vector2(region.center[0], region.center[2])
		var camera_distance: float = center.distance_to(Vector2(focus.x, focus.z))
		var player_distance: float = center.distance_to(Vector2(player.x, player.z))
		var loaded: bool = chunks.has(region.id) and is_instance_valid(chunks[region.id].root)
		var camera_radius: float = _config.camera_unload_distance if loaded else _config.camera_load_distance
		var player_radius: float = _config.player_unload_distance if loaded else _config.player_load_distance
		if (not overview and camera_distance <= camera_radius) or player_distance <= player_radius:
			candidates.append({"id": region.id, "distance": minf(camera_distance if not overview else INF, player_distance)})
	candidates.sort_custom(func(a: Dictionary, b: Dictionary) -> bool: return a.distance < b.distance if a.distance != b.distance else a.id < b.id)
	for candidate: Dictionary in candidates:
		if result.size() >= int(_config.max_detail_regions): break
		result.append(candidate.id)
	return result

func stream_at(focus: Vector3, player: Vector3, overview: bool, selected_id: String = "") -> void:
	if not prepared: return
	_wanted = interest_at(focus, player, overview, selected_id) if enabled else _all_ids()
	for id: String in chunks:
		if not _wanted.has(id) and is_instance_valid(chunks[id].root): _unload(id)
	for id: String in _wanted:
		if _pending.size() >= int(_config.max_pending_loads): break
		if not is_instance_valid(chunks[id].root) and not _pending.has(id) and not _failed.has(id): _request(id)
	_update_status()

func _all_ids() -> Array[String]:
	var result: Array[String] = []
	for region: Dictionary in Model.config().regions: result.append(region.id)
	return result

func _request(id: String) -> void:
	var path: String = chunks[id].path
	if not FileAccess.file_exists(path) or FileAccess.get_sha256(path) != chunks[id].digest:
		_failed[id] = "City cache checksum mismatch"
		return
	var error: Error = ResourceLoader.load_threaded_request(path, "PackedScene", false, ResourceLoader.CACHE_MODE_IGNORE) if _threaded else OK
	if error != OK:
		_failed[id] = "City cache load failed"
		return
	_pending[id] = Time.get_ticks_usec()

func _finish_loads() -> void:
	for id: String in _pending.keys():
		var path: String = chunks[id].path
		# Dummy headless rendering has no thread-safe mesh allocator. Stage its loads on frames.
		var state: ResourceLoader.ThreadLoadStatus = ResourceLoader.load_threaded_get_status(path) if _threaded else ResourceLoader.THREAD_LOAD_LOADED
		if state == ResourceLoader.THREAD_LOAD_IN_PROGRESS: continue
		var scene: PackedScene = (ResourceLoader.load_threaded_get(path) if _threaded else ResourceLoader.load(path, "PackedScene", ResourceLoader.CACHE_MODE_IGNORE)) as PackedScene if state == ResourceLoader.THREAD_LOAD_LOADED else null
		var started: int = _pending[id]
		_pending.erase(id)
		if scene == null:
			_failed[id] = "City cache load failed"
			continue
		if not _wanted.has(id): continue
		var root := scene.instantiate() as Node3D
		if root == null or root.get_meta("city_region_id", "") != id or root.get_meta("cache_version", 0) != int(_config.cache_version) or root.get_script() != null or root.get_child_count() != int(chunks[id].nodes):
			if root != null: root.free()
			_failed[id] = "Invalid city cache scene"
			continue
		add_child(root)
		chunks[id].root = root
		_attach_renderers(id)
		_proxies[id].visible = false
		_loads += 1
		_last_load_ms = (Time.get_ticks_usec() - started) / 1000.0
		_max_load_ms = maxf(_max_load_ms, _last_load_ms)
	_update_status()

func _unload(id: String) -> void:
	var root: Node3D = chunks[id].root
	for view_id: int in chunks[id].render_ids:
		if is_instance_id_valid(view_id): (instance_from_id(view_id) as Node3D).free()
	chunks[id].render_ids.clear()
	chunks[id].root = null
	root.free()
	_proxies[id].visible = true
	_unloads += 1

func _attach_renderers(id: String) -> void:
	var root: Node3D = chunks[id].root
	chunks[id].render_ids.clear()
	for view: Node3D in root.get_children():
		chunks[id].render_ids.append(view.get_instance_id())
		_batcher.detach_scope(view)
		var scope_id: int = view.get_meta("interior_scope_id", 0)
		if scope_id != 0 and is_instance_id_valid(scope_id):
			# Reconnect the original hierarchy, including facade instance visibility.
			view.reparent(instance_from_id(scope_id) as Node3D, true)
			view.owner = null
			view.visible = true

func renderers(id: String) -> Array[Node3D]:
	var result: Array[Node3D] = []
	for view_id: int in chunks[id].render_ids:
		if is_instance_id_valid(view_id): result.append(instance_from_id(view_id) as Node3D)
	return result

func refresh() -> void:
	if not prepared or not is_inside_tree(): return
	var main: Node3D = get_parent()
	if main.get("rig") == null or main.get("player") == null: return
	var rig: ModeCamera = main.rig
	var player: ResearchPlayer = main.player
	var overhead: bool = SceneCoordinator.mode == SceneCoordinator.Mode.OVERHEAD
	var focus: Vector3 = rig.overhead_focus if overhead else rig.camera.global_position
	var selected: String = SceneCoordinator.selected_entity_id
	if not chunks.has(selected):
		var entity: Dictionary = main.entity_information(selected) if not selected.is_empty() else {}
		if entity.get("location") is Dictionary:
			var location: Dictionary = entity.location
			selected = nearest_region(Vector3(location.get("x", 0), 0, location.get("z", 0)))
		else: selected = ""
	stream_at(focus, player.global_position, overhead and rig.overhead_height >= float(_config.overview_height), selected)

func _update_status() -> void:
	var next: String = "City detail %d/12 / %d loading" % [statistics().loaded_regions.size(), _pending.size()]
	if not enabled: next += " / streaming off"
	if not _failed.is_empty(): next += " / cache error; skyline retained"
	if next != status:
		status = next
		changed.emit()

func statistics() -> Dictionary:
	var loaded: Array[String] = []
	var resident_nodes := 0
	var total_nodes := 0
	var cache_bytes := 0
	for id: String in chunks:
		total_nodes += int(chunks[id].nodes)
		cache_bytes += int(chunks[id].bytes)
		if is_instance_valid(chunks[id].root):
			loaded.append(id)
			resident_nodes += int(chunks[id].nodes)
	return {"enabled": enabled, "prepared": prepared, "preparing": preparing, "loaded_regions": loaded, "wanted_regions": _wanted.duplicate(), "pending_loads": _pending.size(), "failed_regions": _failed.keys(), "resident_detail_nodes": resident_nodes, "total_detail_nodes": total_nodes, "cache_bytes": cache_bytes, "released_source_meshes": _released_sources, "loads": _loads, "unloads": _unloads, "last_load_ms": _last_load_ms, "max_load_ms": _max_load_ms, "prepare_ms": _prepare_ms}

func _process(delta: float) -> void:
	if preparing:
		_cache_next()
		return
	if not prepared: return
	if not _pending.is_empty(): _finish_loads()
	_timer -= delta
	if _timer <= 0:
		_timer = float(_config.refresh_seconds)
		refresh()

func _exit_tree() -> void:
	for id: String in _pending:
		if _threaded: ResourceLoader.load_threaded_get(chunks[id].path)
	for id: String in chunks:
		if is_instance_valid(chunks[id].root):
			for view: Node3D in renderers(id):
				if is_instance_valid(_batcher): _batcher.detach_scope(view)
				view.queue_free()
		if FileAccess.file_exists(chunks[id].path): DirAccess.remove_absolute(chunks[id].path)
	if not cache_directory.is_empty(): DirAccess.remove_absolute(cache_directory)
