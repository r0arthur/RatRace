extends Node

func _ready() -> void:
	WorldService.set_paused(true)
	call_deferred("_preview")

func _preview() -> void:
	await get_tree().process_frame
	var output: String = ProjectSettings.globalize_path("res://") + "../artifacts/acceptance_review/"
	var geometry: Node = $Main.get_node("CityGeometryStreaming")
	if DisplayServer.get_name() != "headless":
		while not geometry.prepared or geometry.preparing: await get_tree().process_frame
	$Main.hud.show_collaboration()
	var panel: AcceptanceReportControls = $Main.hud.collaboration.acceptance
	assert(panel.load_reports(PackedStringArray([output + "pair.json", output + "operator.json", output + "viewer.json"])))
	await get_tree().process_frame
	await get_tree().process_frame
	$Main.hud.collaboration.content_scroll.ensure_control_visible(panel)
	$Main.hud.show_notice("Read-only M22 ASGI recording / no live TCP / physical LAN checks pending")
	await _capture(output + "acceptance_review.png")
	assert(panel.load_reports(PackedStringArray([output + "failed_fixture.json"])))
	await _capture(output + "failed_review.png")
	var previous: Dictionary = panel.report.duplicate(true)
	assert(not panel.load_reports(PackedStringArray([output + "corrupt_fixture.json"])))
	assert(panel.report == previous)
	await _capture(output + "corrupt_review.png")
	assert(panel.load_reports(PackedStringArray([output + "pair.json", output + "operator.json", output + "viewer.json"])))
	if DisplayServer.get_name() == "headless":
		print("ACCEPTANCE_REPORT_PREVIEW actual team panel / ASGI pair, failed and corrupt imports / no live network")
		get_tree().quit()
		return
	print("ACCEPTANCE_REPORT_PREVIEW graphical ASGI pair, failed and corrupt imports / no live network")

func _capture(path: String) -> void:
	await get_tree().process_frame
	await get_tree().process_frame
	if DisplayServer.get_name() == "headless": return
	await RenderingServer.frame_post_draw
	get_viewport().get_texture().get_image().save_png(path)
