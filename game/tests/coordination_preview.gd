extends Node

const Seed = preload("res://scripts/data/world_seed.gd")

func _ready() -> void:
	WorldService.set_paused(true)
	call_deferred("_preview")

func _preview() -> void:
	await get_tree().process_frame
	var output: String = ProjectSettings.globalize_path("res://") + "../artifacts/coordination/"
	var fixture: Dictionary = Seed.read_json(output + "two_clients.json")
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
	remote._handle(fixture.completed)
	remote._disconnect("Recorded team coordination / read-only / no live network")
	remote.transport_description = "Recorded shared exercise / Lee handed ownership to Morgan"
	WorldService.paused = true
	$Main.rig.yaw = 0.15
	var geometry: Node = $Main.get_node("CityGeometryStreaming")
	if DisplayServer.get_name() != "headless":
		while not geometry.prepared or geometry.preparing: await get_tree().process_frame
	$Main.hud.show_collaboration()
	await get_tree().process_frame
	await get_tree().process_frame
	assert($Main.hud.collaboration.objectives.detail.text.contains("Owner: Morgan"))
	assert($Main.hud.collaboration.objectives.complete.disabled)
	$Main.hud.show_notice("Recorded objective completed from confirmed exercise closure / live LAN acceptance pending")
	if DisplayServer.get_name() == "headless":
		print("COORDINATION_PREVIEW recorded objective handover and evidence / no live network")
		get_tree().quit()
		return
	await RenderingServer.frame_post_draw
	get_viewport().get_texture().get_image().save_png(output + "team_objectives.png")
	print("COORDINATION_PREVIEW graphical team objective and closure evidence / recording, no live network")
