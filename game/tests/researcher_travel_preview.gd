extends Node

const Seed = preload("res://scripts/data/world_seed.gd")

func _ready() -> void:
	WorldService.set_paused(true)
	call_deferred("_preview")

func _preview() -> void:
	await get_tree().process_frame
	var output: String = ProjectSettings.globalize_path("res://") + "../artifacts/researcher_travel/"
	var packets: Dictionary = Seed.read_json(output + "client_packets.json")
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
	remote._handle(packets.lee)
	$Main/TravelController._loaded()
	$Main/TravelController._process(0.0)
	remote._disconnect("Recorded independent bookings / read-only / no live network")
	WorldService.paused = true
	$Main.rig.yaw = 0.15
	var geometry: Node = $Main.get_node("CityGeometryStreaming")
	if DisplayServer.get_name() != "headless":
		while not geometry.prepared or geometry.preparing: await get_tree().process_frame
	$Main.hud.show_companies()
	var panel: CompanyPanel = $Main.hud.businesses
	panel._show_tab("Travel")
	panel.modes.select(1)
	panel._refresh()
	panel.title.text = "INDEPENDENT TRAVEL / Lee / recorded preview"
	panel.result_label.text = "Recorded backend verification / read-only / no live network"
	panel._refresh_travel()
	assert(panel.travel_label.text.contains("lee: plane") and panel.travel_label.text.contains("morgan: ship") and panel.board_button.disabled)
	$Main.hud.show_notice("Recorded shared authority: Lee → United States by plane / Morgan → China by ship")
	if DisplayServer.get_name() == "headless":
		print("RESEARCHER_TRAVEL_PREVIEW concurrent owned bookings / recording, no live network")
		get_tree().quit()
		return
	await get_tree().process_frame
	await get_tree().process_frame
	await RenderingServer.frame_post_draw
	get_viewport().get_texture().get_image().save_png(output + "independent_bookings.png")
	print("RESEARCHER_TRAVEL_PREVIEW graphical owned travel panel / recording, read-only, no live network")
