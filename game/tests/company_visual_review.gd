extends "res://tests/development_visual_review.gd"

func _review() -> void:
	if DisplayServer.get_name() == "headless":
		get_tree().quit(1)
		return
	get_tree().create_timer(130).timeout.connect(func() -> void: get_tree().quit(1))
	var main: Node3D = $Main
	get_viewport().set_disable_input(true)
	main.player.controls_locked = true
	main.rig.controls_locked = true
	main.rig.set_process(false)
	main.rig.camera.near = 0.15
	main.hud.root.visible = false
	WorldService.set_paused(false)
	for company: Dictionary in WorldService.adapter.companies.config.companies:
		var at := Vector3(company.location[0], 0, company.location[2])
		_look(at + Vector3(58, 36, 56), at + Vector3(0, 18, 0))
		await _capture(company.id + "_exterior")
	await get_tree().create_timer(8).timeout
	var gpt: CompanyBuilding
	for building: CompanyBuilding in get_tree().get_nodes_in_group("company_buildings"):
		if building.entity_id == "company-gpt": gpt = building
	_look(gpt.to_global(Vector3(1.1, 2.6, 15)), gpt.to_global(Vector3(-8, 1.1, 7)))
	await _capture("company_lobby")
	_look(gpt.to_global(Vector3(3, 2.7, -7)), gpt.to_global(Vector3(12, 1.15, -10)))
	await _capture("company_research_room")
	_look(gpt.to_global(Vector3(-4, 2.7, -10)), gpt.to_global(Vector3(-10, 1.2, -14)))
	await _capture("company_server_room")
	main.hud.root.visible = true
	main.hud.show_companies("company-gpt")
	main.hud.businesses.incident()
	await _capture("company_business_incident")
	main.hud.businesses._show_tab("Employees")
	await _capture("company_employee_profiles")
	main.hud.close_overlay()
	main.hud.root.visible = false
	SceneCoordinator.select("company-gpt")
	main.rig.show_city(gpt.global_position)
	await get_tree().create_timer(0.8).timeout
	main.rig.set_process(false)
	_look(gpt.global_position + Vector3(34, 38, 40), gpt.global_position)
	await _capture("company_campus_cutaway")
	main.rig.set_process(true)
	main.rig.show_city(Vector3(1100, 0, -650))
	main.rig.overhead_height = 2900
	SceneCoordinator.select("")
	await _capture("company_world_countries")
	main.hud.root.visible = true
	main.hud.show_companies("company-gpt")
	main.hud.businesses._show_tab("Travel")
	await _capture("company_travel_controls")
	main.hud.close_overlay()
	main.player.global_position = Vector3(94, 0.3, 94)
	main.get_node("TravelController").board("country-us", "helicopter")
	await get_tree().create_timer(6).timeout
	main.rig.set_process(false)
	var aircraft: Node3D = main.get_node("TravelController").vehicle
	_look(aircraft.global_position + Vector3(12, 8, 16), aircraft.global_position + Vector3.UP * 1.5)
	await _capture("company_helicopter_journey")
	var file := FileAccess.open(ProjectSettings.globalize_path("res://../artifacts/city/performance_companies.json"), FileAccess.WRITE)
	file.store_string(JSON.stringify(_results, "\t"))
	file.close()
	print("COMPANY_VISUAL_REVIEW_COMPLETE")
	get_tree().quit()
