extends Node

func _ready() -> void:
	WorldService.set_paused(true)
	call_deferred("_preview")

func _preview() -> void:
	await get_tree().process_frame
	WorldService.company_action("regional.start", "region-harbor-reach", {"scenario_id": CapacityModel.SCENARIO, "defense_enabled": false})
	WorldService.advance_minutes(8)
	var geometry: Node = $Main.get_node("CityGeometryStreaming")
	if DisplayServer.get_name() != "headless":
		while not geometry.prepared or geometry.preparing: await get_tree().process_frame
	$Main.hud.show_regions("region-harbor-reach")
	var panel: RegionalPanel = $Main.hud.regions
	for index: int in range(panel.scenario.item_count):
		if panel.scenario.get_item_metadata(index) == CapacityModel.SCENARIO: panel.scenario.select(index)
	panel.defense.button_pressed = false
	panel.result_label.text = "Offline demo / paused at source recovery. Hover over history; advance time to refill the buffer and clear queues."
	await get_tree().process_frame
	await get_tree().process_frame
	panel.scroll.ensure_control_visible(panel.capacity_chart)
	await get_tree().process_frame
	assert(panel.is_visible_in_tree() and panel.capacity_chart.is_visible_in_tree() and panel.capacity_chart.samples.size() == 9)
	if DisplayServer.get_name() == "headless":
		print("CAPACITY_PREVIEW offline; no graphical capture in headless mode")
		get_tree().quit()
		return
	await RenderingServer.frame_post_draw
	get_viewport().get_texture().get_image().save_png(ProjectSettings.globalize_path("res://") + "../artifacts/capacity/capacity_preview.png")
	print("CAPACITY_PREVIEW actual offline balance and recovery / paused")
