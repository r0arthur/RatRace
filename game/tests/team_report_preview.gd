extends Node

const Seed = preload("res://scripts/data/world_seed.gd")

func _ready() -> void:
	WorldService.set_paused(true)
	call_deferred("_preview")

func _preview() -> void:
	await get_tree().process_frame
	var output: String = ProjectSettings.globalize_path("res://") + "../artifacts/team_reports/"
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
	remote._handle(packets.world)
	remote._disconnect("Recorded team report / read-only / no live network")
	remote.transport_description = "Recorded viewer export / imported evidence grants no ownership"
	WorldService.paused = true
	$Main.rig.yaw = 0.15
	var geometry: Node = $Main.get_node("CityGeometryStreaming")
	if DisplayServer.get_name() != "headless":
		while not geometry.prepared or geometry.preparing: await get_tree().process_frame
	$Main.hud.show_collaboration()
	var panel: TeamReportControls = $Main.hud.collaboration.reports
	assert(panel.load_report(output + "completed.json"))
	assert(not remote.can_mutate() and panel.detail.text.contains("UNSIGNED SYNTHETIC"))
	await get_tree().process_frame
	await get_tree().process_frame
	$Main.hud.collaboration.content_scroll.ensure_control_visible(panel)
	$Main.hud.show_notice("Recorded portable team report / consistency checked / unsigned synthetic evidence")
	if DisplayServer.get_name() == "headless":
		print("TEAM_REPORT_PREVIEW recorded viewer export and offline report / no live network")
		get_tree().quit()
		return
	await get_tree().process_frame
	await RenderingServer.frame_post_draw
	get_viewport().get_texture().get_image().save_png(output + "team_session_report.png")
	print("TEAM_REPORT_PREVIEW graphical report viewer / unsigned recording, no live network")
