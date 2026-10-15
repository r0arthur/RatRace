extends "res://tests/city_visual_review.gd"

# A separate short sample includes moving traffic, working people and the
# authoritative clock, rather than the fixed paused capture viewpoints.
func _review() -> void:
	if DisplayServer.get_name() == "headless":
		get_tree().quit(1)
		return
	get_tree().create_timer(20).timeout.connect(func() -> void: get_tree().quit(1))
	var main: Node3D = $Main
	get_viewport().set_disable_input(true)
	main.rig.controls_locked = true
	main.player.controls_locked = true
	main.rig.show_region()
	await get_tree().create_timer(0.8).timeout
	WorldService.set_paused(false)
	await _capture("region_active")
	var path: String = ProjectSettings.globalize_path("res://../artifacts/city/performance_active.json")
	var file := FileAccess.open(path, FileAccess.WRITE)
	if file == null:
		get_tree().quit(1)
		return
	_results[0]["simulation_paused"] = WorldService.paused
	_results[0]["simulation_tick"] = WorldService.adapter.tick
	file.store_string(JSON.stringify(_results, "\t"))
	file.close()
	print("ACTIVE_REVIEW_COMPLETE ", path)
	get_tree().quit()
