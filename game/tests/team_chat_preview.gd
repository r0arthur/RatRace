extends Node

const Seed = preload("res://scripts/data/world_seed.gd")

func _ready() -> void:
	WorldService.set_paused(true)
	call_deferred("_preview")

func _preview() -> void:
	await get_tree().process_frame
	var output: String = ProjectSettings.globalize_path("res://") + "../artifacts/team_chat/"
	var fixture: Dictionary = Seed.read_json(output + "two_clients.json")
	var remote := RemoteWorldAdapter.new()
	remote.load_world(Seed.read_json("res://data/world_seed.json"))
	WorldService.adapter.dispose()
	WorldService.adapter = remote
	WorldService.authority_mode = "remote"
	remote.received.connect(WorldService._remote_received)
	remote.chat_feed.changed.connect(func() -> void: WorldService.chat_changed.emit())
	remote._handle(fixture.viewer_world)
	remote.chat_feed.handle(fixture.viewer_final)
	remote._disconnect("Recorded private team chat / read-only / no live TCP connection")
	remote.chat_feed.status = "Recorded team chat / disconnected cache / 2 confirmed messages"
	WorldService.paused = true
	var geometry: Node = $Main.get_node("CityGeometryStreaming")
	if DisplayServer.get_name() != "headless":
		while not geometry.prepared or geometry.preparing: await get_tree().process_frame
	$Main.hud.show_collaboration()
	var panel: CollaborationPanel = $Main.hud.collaboration
	panel.refresh()
	await get_tree().process_frame
	await get_tree().process_frame
	panel.content_scroll.scroll_vertical = int(panel.chat.position.y)
	await get_tree().process_frame
	if DisplayServer.get_name() == "headless":
		print("TEAM_CHAT_PREVIEW recorded private messages / no graphical capture in headless mode")
		get_tree().quit()
		return
	await RenderingServer.frame_post_draw
	get_viewport().get_texture().get_image().save_png(output + "team_chat.png")
	print("TEAM_CHAT_PREVIEW actual graphical team panel / recorded authenticated messages / read-only")
