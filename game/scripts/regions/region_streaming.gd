class_name RegionStreaming
extends Node

const Model = preload("res://scripts/regions/regional_model.gd")
var enabled := DisplayServer.get_name() != "headless"
var _timer := 0.0
var _actors: Array[Node3D] = []
var _avatars: Array[Node3D] = []
var _rooms: Array[WalkableInterior] = []
var _actor_original: Dictionary = {}
var _avatar_original: Dictionary = {}
var _room_original: Dictionary = {}
var _active := 0
var _updates := 0

func _ready() -> void:
	WorldService.world_loaded.connect(func() -> void: _timer = 0.0)
	WorldService.builder_changed.connect(func() -> void: _timer = 0.0)
	SceneCoordinator.mode_changed.connect(func() -> void: _timer = 0.0)
	call_deferred("refresh")

func _collect() -> void:
	_actors.clear()
	_avatars.clear()
	_rooms.clear()
	var seen: Dictionary = {}
	for group: String in ["regional_personnel", "company_employees", "residents", "robots", "construction_machines", "regional_vehicles"]:
		for node: Node3D in get_tree().get_nodes_in_group(group):
			if seen.has(node.get_instance_id()): continue
			seen[node.get_instance_id()] = true
			_actors.append(node)
			if not _actor_original.has(node.get_instance_id()): _actor_original[node.get_instance_id()] = {"physics": node.is_physics_processing(), "visible": node.visible}
	for node: Node3D in get_tree().get_nodes_in_group("human_avatars"):
		if node.get_parent() is ResearchPlayer and not node.get_parent() is ResidentView: continue
		_avatars.append(node)
		if not _avatar_original.has(node.get_instance_id()): _avatar_original[node.get_instance_id()] = node.is_processing()
	for node: WalkableInterior in get_tree().get_nodes_in_group("walkable_interiors"):
		_rooms.append(node)
		if not _room_original.has(node.get_instance_id()): _room_original[node.get_instance_id()] = node.is_processing()
	for originals: Dictionary in [_actor_original, _avatar_original, _room_original]:
		for id: int in originals.keys():
			if not is_instance_id_valid(id): originals.erase(id)

func set_enabled(value: bool) -> void:
	enabled = value
	refresh()

func _near(at: Vector3, camera: Vector3, player: Vector3) -> bool:
	return at.distance_squared_to(camera) <= 57600 or at.distance_squared_to(player) <= 32400

func stream_at(camera: Vector3, player: Vector3) -> void:
	_collect()
	_active = 0
	for actor: Node3D in _actors:
		var original: Dictionary = _actor_original[actor.get_instance_id()]
		var near: bool = not enabled or _near(actor.global_position, camera, player)
		actor.visible = original.visible and near
		actor.set_physics_process(original.physics and near)
		if near: _active += 1
	for avatar: Node3D in _avatars:
		avatar.set_process(_avatar_original[avatar.get_instance_id()] and (not enabled or _near(avatar.global_position, camera, player)))
	for room: WalkableInterior in _rooms:
		var near: bool = not enabled or _near(room.global_position, camera, player)
		room.set_process(_room_original[room.get_instance_id()] and near)
		if not near:
			room.furnishings.visible = false
			# Exteriors and their merged roof batches stay available for regional views.
			room.roof.visible = true
	_updates += 1

func refresh() -> void:
	var camera: Camera3D = get_viewport().get_camera_3d()
	var player: Node3D = get_tree().get_first_node_in_group("research_player")
	if camera != null and player != null: stream_at(camera.global_position, player.global_position)

func statistics() -> Dictionary:
	return {"enabled": enabled, "nearby_actors": _active, "total_actors": _actors.size(), "suspended_actors": _actors.size() - _active, "updates": _updates}

func _process(delta: float) -> void:
	if not enabled: return
	_timer -= delta
	if _timer <= 0:
		_timer = 0.5
		refresh()
