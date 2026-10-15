extends Node

const Seed = preload("res://scripts/data/world_seed.gd")

func _ready() -> void:
	WorldService.set_paused(true)
	call_deferred("_preview")

func _preview() -> void:
	await get_tree().process_frame
	var output: String = ProjectSettings.globalize_path("res://") + "../artifacts/team/"
	var fixture: Dictionary = Seed.read_json(output + "two_clients.json")
	var remote := RemoteWorldAdapter.new()
	remote.load_world(Seed.read_json("res://data/world_seed.json"))
	WorldService.adapter.dispose()
	WorldService.adapter = remote
	WorldService.authority_mode = "remote"
	remote.received.connect(WorldService._remote_received)
	remote.completed.connect(WorldService._remote_completed)
	remote.team_feed.changed.connect(func() -> void: WorldService.team_changed.emit())
	remote.connection_changed.connect(func(value: String) -> void:
		WorldService.connection_status = value
		WorldService.authority_changed.emit()
	)
	remote._handle(fixture.viewer_world)
	remote._disconnect("Recorded two-player co-op verification / read-only / no live TCP connection")
	remote.team_feed.handle(fixture.viewer_join)
	remote.team_feed.status = "Recorded RatRace Research Team / 2 members / read-only"
	WorldService.paused = true
	$Main.rig.yaw = 0.15
	var geometry: Node = $Main.get_node("CityGeometryStreaming")
	if DisplayServer.get_name() != "headless":
		while not geometry.prepared or geometry.preparing: await get_tree().process_frame
	await get_tree().process_frame
	await get_tree().process_frame
	assert($Main/TeamWorld.peers.size() == 1 and $Main/TeamWorld.local_label.visible)
	$Main.hud.show_notice("Recorded co-op preview / Sam and Lee / shared world is read-only")
	if DisplayServer.get_name() == "headless":
		$Main.hud.show_collaboration()
		print("TEAM_PREVIEW recorded two-player co-op / no graphical capture in headless mode")
		get_tree().quit()
		return
	await RenderingServer.frame_post_draw
	get_viewport().get_texture().get_image().save_png(output + "team_avatars.png")
	$Main.hud.show_collaboration()
	await get_tree().process_frame
	await get_tree().process_frame
	await RenderingServer.frame_post_draw
	get_viewport().get_texture().get_image().save_png(output + "team_panel.png")
	print("TEAM_PREVIEW actual graphical avatars and panel from recorded two-player verification / read-only")
