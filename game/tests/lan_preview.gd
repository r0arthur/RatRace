extends Node

const Seed = preload("res://scripts/data/world_seed.gd")

func _ready() -> void:
	WorldService.set_paused(true)
	call_deferred("_preview")

func _preview() -> void:
	await get_tree().process_frame
	var output: String = ProjectSettings.globalize_path("res://") + "../artifacts/lan/"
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
	remote._handle(fixture.viewer)
	remote._disconnect("Recorded LAN setup / read-only / no live network connection")
	remote.transport_description = "Configured LAN TLS / " + fixture.network.endpoint
	remote.team_feed.handle(fixture.viewer_team)
	remote.team_feed.status = "Recorded team / 2 members / TLS tested separately in memory"
	WorldService.paused = true
	$Main.rig.yaw = 0.15
	var geometry: Node = $Main.get_node("CityGeometryStreaming")
	if DisplayServer.get_name() != "headless":
		while not geometry.prepared or geometry.preparing: await get_tree().process_frame
	await get_tree().process_frame
	await get_tree().process_frame
	assert($Main/TeamWorld.peers.size() == 1 and $Main/TeamWorld.local_label.visible)
	$Main.hud.show_collaboration()
	$Main.hud.show_notice("Recorded LAN preview / live two-machine test remains pending")
	if DisplayServer.get_name() == "headless":
		print("LAN_PREVIEW recorded LAN configuration and two-player world / no live network")
		get_tree().quit()
		return
	await get_tree().process_frame
	await get_tree().process_frame
	await RenderingServer.frame_post_draw
	get_viewport().get_texture().get_image().save_png(output + "lan_team.png")
	print("LAN_PREVIEW graphical team panel from recorded LAN ASGI verification / no live network")
