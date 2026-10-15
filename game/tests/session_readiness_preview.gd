extends Node

const Seed = preload("res://scripts/data/world_seed.gd")

func _ready() -> void:
	WorldService.set_paused(true)
	call_deferred("_preview")

func _preview() -> void:
	await get_tree().process_frame
	var output: String = ProjectSettings.globalize_path("res://") + "../artifacts/session_readiness/"
	var fixture: Dictionary = Seed.read_json(output + "channels.json")
	var remote := RemoteWorldAdapter.new()
	remote.load_world(Seed.read_json("res://data/world_seed.json"))
	WorldService.adapter.dispose()
	WorldService.adapter = remote
	WorldService.authority_mode = "remote"
	remote.received.connect(WorldService._remote_received)
	remote._handle(fixture.viewer_world)
	remote.region_feed.set_interest(["region-harbor-reach"])
	remote.region_feed._handle(fixture.regions)
	remote.chat_feed.handle(fixture.chat)
	remote._disconnect("Recorded connection diagnostics / read-only / no live TCP connection")
	# A recording must never reconnect when presented as a frozen verification view.
	WorldService.set_process(false)
	WorldService.paused = true
	var geometry: Node = $Main.get_node("CityGeometryStreaming")
	if DisplayServer.get_name() != "headless":
		while not geometry.prepared or geometry.preparing: await get_tree().process_frame
	$Main.hud.show_collaboration()
	$Main.hud.collaboration.refresh()
	await get_tree().process_frame
	await get_tree().process_frame
	if DisplayServer.get_name() == "headless":
		print("SESSION_READINESS_PREVIEW recorded cached diagnostics / no graphical capture in headless mode")
		get_tree().quit()
		return
	await RenderingServer.frame_post_draw
	get_viewport().get_texture().get_image().save_png(output + "session_readiness.png")
	print("SESSION_READINESS_PREVIEW actual graphical status panel / recorded data / no live connection")
