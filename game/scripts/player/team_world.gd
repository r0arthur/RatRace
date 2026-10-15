class_name TeamWorld
extends Node3D

var peers: Dictionary = {}
var local_label: Label3D
var _local_session := ""
@onready var main: Node3D = get_parent()

func _process(_delta: float) -> void:
	if not WorldService.adapter is RemoteWorldAdapter:
		_clear()
		return
	var remote: RemoteWorldAdapter = WorldService.adapter
	var feed: TeamPresence = remote.team_feed
	if not feed.synchronized or feed.authority_id != remote.authority_id or feed.generation != remote.generation:
		_clear()
		return
	var own: Dictionary = feed.members.get(feed.self_id, {})
	if own.is_empty():
		_clear()
		return
	if _local_session != own.session_id:
		_local_session = own.session_id
		# A fresh presence slot must not overwrite a verified journey or arrival.
		if WorldService.researcher_trip().is_empty():
			main.player.global_position = Vector3(own.position[0], own.position[1], own.position[2])
			main.player.velocity = Vector3.ZERO
			main.player.last_safe_position = main.player.global_position
	if not is_instance_valid(local_label):
		local_label = TeamAvatar.label()
		main.player.add_child(local_label)
	local_label.visible = true
	local_label.text = "%s (you) / %s" % [own.profile.display_name, own.profile.role]
	local_label.modulate = TeamAvatar.COLORS[int(own.slot)]
	for id: String in peers.keys():
		if not feed.members.has(id) or id == feed.self_id:
			peers[id].queue_free()
			peers.erase(id)
	for id: String in feed.members:
		if id == feed.self_id: continue
		var fresh: bool = not peers.has(id)
		if fresh:
			var avatar := TeamAvatar.new()
			add_child(avatar)
			peers[id] = avatar
		peers[id].observe(feed.members[id], fresh)
	feed.pose(main.player.global_position, main.player.avatar.rotation.y, "overhead" if SceneCoordinator.mode == SceneCoordinator.Mode.OVERHEAD else "immersive", Vector2(main.player.velocity.x, main.player.velocity.z).length() > 0.1)

func _clear() -> void:
	for actor: Node3D in peers.values(): actor.queue_free()
	peers.clear()
	_local_session = ""
	if is_instance_valid(local_label): local_label.visible = false
