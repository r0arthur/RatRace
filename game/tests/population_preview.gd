extends Node

# An actual offline world: inspect memories and personal decisions, then continue playing.
func _ready() -> void:
	WorldService.set_paused(true)
	call_deferred("_preview")

func _preview() -> void:
	await get_tree().process_frame
	var profile: Dictionary = PopulationModel.config().people[0]
	WorldService.company_action("population.talk", profile.id, {"topic": "work"})
	WorldService.company_action("population.talk", profile.id, {"topic": "check_in"})
	WorldService.advance_minutes(2)
	WorldService.company_action("population.talk", profile.id, {"topic": "break"})
	$Main.hud.show_population(profile.id)
	var panel: PopulationPanel = $Main.hud.population
	panel.outcome.text = "Offline demo / paused: colleague check-in completed; a personal break is active."
	await get_tree().process_frame
	await get_tree().process_frame
	if DisplayServer.get_name() == "headless":
		print("POPULATION_PREVIEW offline; no graphical capture in headless mode")
		get_tree().quit()
		return
	var geometry: Node = $Main.get_node("CityGeometryStreaming")
	while not geometry.prepared or geometry.preparing: await get_tree().process_frame
	await RenderingServer.frame_post_draw
	var output: String = ProjectSettings.globalize_path("res://") + "../artifacts/population/"
	get_viewport().get_texture().get_image().save_png(output + "individual_preview.png")
	print("POPULATION_PREVIEW actual offline personal decisions / paused")
