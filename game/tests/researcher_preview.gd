extends Node

const Seed = preload("res://scripts/data/world_seed.gd")

func _ready() -> void:
	WorldService.set_paused(true)
	call_deferred("_preview")

func _preview() -> void:
	await get_tree().process_frame
	var fixture: Dictionary = Seed.read_json(ProjectSettings.globalize_path("res://") + "../artifacts/researchers/two_clients.json")
	var remote := RemoteWorldAdapter.new()
	remote.load_world(Seed.read_json("res://data/world_seed.json"))
	WorldService.adapter.dispose()
	WorldService.adapter = remote
	WorldService.authority_mode = "remote"
	remote.received.connect(WorldService._remote_received)
	remote.completed.connect(WorldService._remote_completed)
	remote.connection_changed.connect(func(value: String) -> void:
		WorldService.connection_status = value
		WorldService.authority_changed.emit()
	)
	remote._handle(fixture.viewer)
	remote._disconnect("Recorded two-client verification / read-only / no live TCP connection")
	WorldService.paused = true
	var geometry: Node = $Main.get_node("CityGeometryStreaming")
	if DisplayServer.get_name() != "headless":
		while not geometry.prepared or geometry.preparing: await get_tree().process_frame
	$Main.hud.show_collaboration()
	await get_tree().process_frame
	await get_tree().process_frame
	assert($Main.hud.collaboration.visible and $Main.hud.collaboration.session_label.text.contains("Sam / VIEWER"))
	if DisplayServer.get_name() == "headless":
		print("RESEARCHER_PREVIEW recorded two-client verification / no graphical capture in headless mode")
		get_tree().quit()
		return
	await RenderingServer.frame_post_draw
	get_viewport().get_texture().get_image().save_png(ProjectSettings.globalize_path("res://") + "../artifacts/researchers/researcher_preview.png")
	print("RESEARCHER_PREVIEW actual graphical view of recorded two-client verification / read-only")
