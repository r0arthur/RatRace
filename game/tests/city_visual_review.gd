extends Node

# Run CityVisualReview.tscn graphically to capture the actual scene, with HUD,
# and measure wall-clock frame throughput at representative viewpoints.
var _sampling := false
var _frames := 0
var _results: Array[Dictionary] = []

func _ready() -> void:
	call_deferred("_review")

func _process(_delta: float) -> void:
	if _sampling:
		_frames += 1

func _review() -> void:
	if DisplayServer.get_name() == "headless":
		push_error("Visual review requires a graphical display.")
		get_tree().quit(1)
		return
	get_tree().create_timer(85).timeout.connect(func() -> void:
		push_error("City visual review timed out.")
		get_tree().quit(1)
	)
	var main: Node3D = $Main
	get_viewport().set_disable_input(true)
	main.rig.controls_locked = true
	main.player.controls_locked = true
	WorldService.set_paused(true)
	await _capture("spawn")
	main.player.position = Vector3(-42, 0.2, 16)
	main.player.velocity = Vector3.ZERO
	main.rig.pitch = -0.18
	await _capture("street")
	SceneCoordinator.toggle_mode()
	await get_tree().create_timer(0.8).timeout
	await _capture("overhead")
	main.rig.show_region()
	await get_tree().create_timer(0.8).timeout
	await _capture("region")
	main.rig.show_city(Vector3(-284, 0, 0))
	await get_tree().create_timer(0.8).timeout
	await _capture("harbor")
	main.rig.show_city(Vector3(284, 0, 0))
	await get_tree().create_timer(0.8).timeout
	await _capture("meridian")
	main.rig.show_city(Vector3(-568, 0, 0))
	await get_tree().create_timer(0.8).timeout
	await _capture("seabrook")
	main.rig.show_city(Vector3(568, 0, 0))
	await get_tree().create_timer(0.8).timeout
	await _capture("eastport")
	main.rig.show_city(Vector3(0, 0, -568))
	await get_tree().create_timer(0.8).timeout
	await _capture("northgate")
	main.rig.show_city(Vector3(0, 0, -310))
	main.rig.overhead_height = 200.0
	await get_tree().create_timer(0.8).timeout
	await _capture("countryside")
	main.rig.show_city(Vector3(-284, 0, -188))
	await get_tree().create_timer(0.8).timeout
	await _capture("industry")
	main.rig.show_city(Vector3(337, 0, -190))
	await get_tree().create_timer(0.8).timeout
	SceneCoordinator.select("site-military")
	await _capture("military")
	main.rig.show_city(Vector3(58, 0, -202))
	await get_tree().create_timer(0.8).timeout
	SceneCoordinator.select("fire-pinehaven")
	await _capture("fire_service")
	main.rig.show_city(Vector3(-624, 0, -190))
	await get_tree().create_timer(0.8).timeout
	SceneCoordinator.select("ot-oil")
	await _capture("ot_sectors")
	main.rig.show_city(Vector3(-62, 0, 94))
	await get_tree().create_timer(0.8).timeout
	SceneCoordinator.select("police-district-zero")
	await _capture("police")
	SceneCoordinator.select("")
	SceneCoordinator.toggle_mode()
	await get_tree().create_timer(0.8).timeout
	main.player.position = Vector3(130, 8, -4)
	main.player.velocity = Vector3.ZERO
	main.rig.yaw = -PI / 2
	await _capture("bridge")
	main.hud.open_dialogue("r-daniel")
	await _capture("dialogue")
	var output: String = ProjectSettings.globalize_path("res://../artifacts/city")
	var file := FileAccess.open(output.path_join("performance.json"), FileAccess.WRITE)
	if file == null:
		push_error("Cannot save city performance results.")
		get_tree().quit(1)
		return
	file.store_string(JSON.stringify(_results, "\t"))
	file.close()
	print("CITY_REVIEW_COMPLETE ", output)
	get_tree().quit()

func _capture(view_name: String) -> void:
	# Allow shaders and visibility to settle before each measurement.
	await get_tree().create_timer(1.0).timeout
	_frames = 0
	var start: int = Time.get_ticks_usec()
	_sampling = true
	await get_tree().create_timer(2).timeout
	_sampling = false
	var elapsed: float = (Time.get_ticks_usec() - start) / 1000000.0
	await RenderingServer.frame_post_draw
	var output: String = ProjectSettings.globalize_path("res://../artifacts/city")
	if DirAccess.make_dir_recursive_absolute(output) != OK:
		push_error("Cannot create city review output directory.")
		get_tree().quit(1)
		return
	var picture: Image = get_viewport().get_texture().get_image()
	var result: Error = picture.save_png(output.path_join(view_name + ".png"))
	if result != OK:
		push_error("Cannot capture city view: " + view_name)
		get_tree().quit(1)
		return
	var metrics := {
		"view": view_name, "average_fps": snappedf(_frames / elapsed, 0.1),
		"sample_seconds": snappedf(elapsed, 0.01), "resolution": [picture.get_width(), picture.get_height()],
		"draw_calls": int(Performance.get_monitor(Performance.RENDER_TOTAL_DRAW_CALLS_IN_FRAME)),
		"visible_objects": int(Performance.get_monitor(Performance.RENDER_TOTAL_OBJECTS_IN_FRAME)),
		"renderer": ProjectSettings.get_setting("rendering/renderer/rendering_method"),
		"adapter": RenderingServer.get_video_adapter_name()
	}
	metrics["overhead_height"] = $Main.rig.overhead_height
	metrics["camera_position"] = [$Main.rig.camera.global_position.x, $Main.rig.camera.global_position.y, $Main.rig.camera.global_position.z]
	metrics["focus"] = [$Main.rig.overhead_focus.x, $Main.rig.overhead_focus.z]
	_results.append(metrics)
	print("CITY_REVIEW ", JSON.stringify(metrics))
