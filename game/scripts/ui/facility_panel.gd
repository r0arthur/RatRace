class_name FacilityPanel
extends PanelContainer

const Replay = preload("res://scripts/facilities/facility_replay.gd")
const Plot = preload("res://scripts/ui/facility_plot.gd")
var hud: DistrictHUD
var main: Node3D
var tabs: Dictionary = {}
var readings: Label
var incident_details: Label
var response_details: Label
var comparison_details: Label
var result_label: Label
var gauges: Dictionary = {}
var plot: Control
var report: Dictionary = {}
var scenario_buttons: Array[Button] = []
var recover_button: Button
var propose_button: Button
var approve_button: Button
var compare_button: Button
var export_button: Button
var advisory_button: Button
var _dirty := true
var _pending_results: Dictionary = {}

func _ready() -> void:
	visible = false
	custom_minimum_size = Vector2(960, 650)
	set_anchors_and_offsets_preset(Control.PRESET_CENTER)
	offset_left = -480
	offset_right = 480
	offset_top = -325
	offset_bottom = 325
	add_theme_stylebox_override("panel", hud.style())
	var body := VBoxContainer.new()
	body.add_theme_constant_override("separation", 10)
	add_child(body)
	var heading := HBoxContainer.new()
	body.add_child(heading)
	var title: Label = hud.label("AQUACORE / OPERATIONS", 22, hud.MINT)
	title.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	heading.add_child(title)
	heading.add_child(hud.button("Research lab / B", hud.show_research))
	heading.add_child(hud.button("Dependency map", show_map))
	heading.add_child(hud.button("Close / Esc", hud.close_overlay))
	body.add_child(hud.label("Hybrid facility · Conventional process control · Offline synthetic exercise", 13, hud.MUTED))
	var navigation := HBoxContainer.new()
	body.add_child(navigation)
	for tab_name: String in ["Operations", "Incidents and staff", "Compare and replay"]:
		navigation.add_child(hud.button(tab_name, show_tab.bind(tab_name)))
		var tab := VBoxContainer.new()
		tab.size_flags_vertical = Control.SIZE_EXPAND_FILL
		body.add_child(tab)
		tabs[tab_name] = tab
	_build_operations(tabs["Operations"])
	var scroll := ScrollContainer.new()
	scroll.size_flags_vertical = Control.SIZE_EXPAND_FILL
	scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	tabs["Incidents and staff"].add_child(scroll)
	var response_body := VBoxContainer.new()
	response_body.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	scroll.add_child(response_body)
	incident_details = _text(response_body, 14)
	response_body.add_child(hud.label("STAFF RESPONSE / VERIFIED OBSERVATIONS", 12, hud.MINT))
	response_details = _text(response_body, 14)
	_build_comparison(tabs["Compare and replay"])
	var clock_controls := HBoxContainer.new()
	body.add_child(clock_controls)
	clock_controls.add_child(hud.button("Pause / resume", func() -> void: WorldService.set_paused(not WorldService.paused)))
	clock_controls.add_child(hud.button("1x", func() -> void: WorldService.set_speed(1)))
	clock_controls.add_child(hud.button("4x", func() -> void: WorldService.set_speed(4)))
	clock_controls.add_child(hud.button("Advance 3 minutes", func() -> void: WorldService.advance_minutes(3)))
	result_label = _text(body, 13, hud.MINT)
	result_label.text = "Select a continuity exercise, or compare its outcomes in private snapshots."
	WorldService.action_completed.connect(func(result: Dictionary) -> void:
		if _pending_results.has(result.get("action_id", "")):
			_pending_results.erase(result.action_id)
			_result(result)
	)
	WorldService.facilities_changed.connect(func() -> void: _dirty = true)
	WorldService.clock_changed.connect(func() -> void: _dirty = true)
	WorldService.world_loaded.connect(func() -> void:
		report = {}
		plot.cases = []
		plot.queue_redraw()
		comparison_details.text = "Build a comparison from a recovered world. It leaves the current world unchanged."
		_dirty = true
	)
	show_tab("Operations")

func _text(parent: Node, font_size: int, color: Color = Color("e4edea")) -> Label:
	var result: Label = hud.label("", font_size, color)
	result.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	parent.add_child(result)
	return result

func _build_operations(parent: Node) -> void:
	readings = _text(parent, 15)
	var grid := GridContainer.new()
	grid.columns = 3
	grid.add_theme_constant_override("h_separation", 18)
	parent.add_child(grid)
	for entry: Array in [["service_capacity_pct", "Treatment availability"], ["equipment_health_pct", "Equipment health"], ["storage_level_pct", "Abstract storage"]]:
		var column := VBoxContainer.new()
		column.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		column.custom_minimum_size.x = 260
		grid.add_child(column)
		column.add_child(hud.label(entry[1], 13, hud.MUTED))
		var bar := ProgressBar.new()
		bar.custom_minimum_size.y = 30
		var background := StyleBoxFlat.new()
		background.bg_color = Color("243d48")
		background.set_corner_radius_all(5)
		bar.add_theme_stylebox_override("background", background)
		var fill := StyleBoxFlat.new()
		fill.bg_color = hud.MINT.darkened(0.2)
		fill.set_corner_radius_all(5)
		bar.add_theme_stylebox_override("fill", fill)
		column.add_child(bar)
		gauges[entry[0]] = bar
	parent.add_child(hud.label("CONTINUITY EXERCISES", 12, hud.MINT))
	var actions := GridContainer.new()
	actions.columns = 2
	parent.add_child(actions)
	for entry: Array in [["Power outage / working backup", "WTP-DEP-01", "backup_available"], ["Power outage / failed backup", "WTP-DEP-01", "backup_unavailable"], ["Telecom outage / local fallback", "WTP-COMMS-01", "local_fallback"], ["Verified equipment fault", "WTP-MAINT-01", "equipment_fault"]]:
		var control: Button = hud.button(entry[0], start.bind(entry[1], entry[2]))
		control.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		actions.add_child(control)
		scenario_buttons.append(control)
	var controls := HBoxContainer.new()
	parent.add_child(controls)
	recover_button = hud.button("Restore source service", recover)
	controls.add_child(recover_button)
	advisory_button = hud.button("Disable advisory AI", toggle_advisory)
	controls.add_child(advisory_button)
	parent.add_child(hud.label("VERIFIED MAINTENANCE / TWO PERSON REVIEW", 12, hud.MINT))
	var maintenance := HBoxContainer.new()
	parent.add_child(maintenance)
	propose_button = hud.button("Daniel: propose repair", propose)
	approve_button = hud.button("Sarah: approve repair", approve)
	maintenance.add_child(propose_button)
	maintenance.add_child(approve_button)
	parent.add_child(hud.label("The hospital uses its configured reserve before a water-service effect.\nA repair needs measured equipment evidence and an independent on-duty approver.", 12, hud.MUTED))

func _build_comparison(parent: Node) -> void:
	parent.add_child(hud.label("Same starting snapshot and outage · One controlled backup condition", 14, hud.MINT))
	var buttons := HBoxContainer.new()
	parent.add_child(buttons)
	compare_button = hud.button("Build comparison and verify replay", compare)
	export_button = hud.button("Export report", export_report)
	buttons.add_child(compare_button)
	buttons.add_child(export_button)
	comparison_details = _text(parent, 14)
	comparison_details.text = "Build a comparison from a recovered world. It leaves the current world unchanged."
	plot = Plot.new()
	parent.add_child(plot)
	parent.add_child(hud.label("Grey: baseline · Green: working backup · Amber: failed backup\nSolid: treatment availability · Dashed: hospital availability · Hover for readings", 12, hud.MUTED))

func _process(_delta: float) -> void:
	if visible and _dirty:
		_dirty = false
		refresh()

func open() -> void:
	hud.close_overlay()
	visible = true
	hud.veil.visible = true
	SceneCoordinator.set_overlay(true)
	refresh()
	hud.focus_first(self)

func show_tab(tab_name: String) -> void:
	for key: String in tabs: tabs[key].visible = key == tab_name

func refresh() -> void:
	var kernel: FacilityKernel = WorldService.adapter.facilities
	var plant: Dictionary = WorldService.get_entity("WTP-001").process_state
	var hospital: Dictionary = WorldService.get_entity("HSP-001").process_state
	var run: Dictionary = kernel.state.scenario
	readings.text = "%s / %s  ·  %s\nPower: %s   Communications: %s   Quality: %s\nHospital service: %d%%   Water: %s   Reserve: %d minutes   Power: %s\nAdvisory AI: %s   Backup configured: %s" % [plant.mode.replace("_", " "), WorldService.clock_text(), "paused" if WorldService.paused else "%dx" % WorldService.simulation_speed, plant.electrical_supply_state, plant.comms_state, plant.quality_flag, hospital.service_capacity_pct, hospital.water_supply_state, hospital.water_reserve_minutes, hospital.electrical_supply_state, "enabled" if kernel.state.advisory_enabled else "disabled / conventional control continues", "available" if plant.backup_service_available else "unavailable"]
	for key: String in gauges:
		gauges[key].value = plant[key]
		gauges[key].get_theme_stylebox("fill").bg_color = Color("d8a76f") if int(plant[key]) < 75 else hud.MINT.darkened(0.2)
	for control: Button in scenario_buttons: control.disabled = not run.is_empty() or not kernel._baseline_ready()
	recover_button.disabled = run.is_empty() or run.get("restored", true) or run.get("id") == "WTP-MAINT-01"
	advisory_button.text = "Disable advisory AI" if kernel.state.advisory_enabled else "Enable advisory AI"
	propose_button.disabled = run.get("id") != "WTP-MAINT-01" or not _maintenance().is_empty()
	approve_button.disabled = _maintenance().get("state") != "WAITING_FOR_APPROVAL"
	if WorldService.adapter is RemoteWorldAdapter and not WorldService.adapter.can_mutate():
		for control: Button in scenario_buttons: control.disabled = true
		for control: Button in [recover_button, propose_button, approve_button, advisory_button]: control.disabled = true
	else: advisory_button.disabled = false
	compare_button.disabled = not run.is_empty() or not kernel._baseline_ready()
	export_button.disabled = report.is_empty()
	var incident_lines: Array[String] = []
	var incident_ids: Array = kernel.state.incidents.keys()
	incident_ids.sort()
	incident_ids.reverse()
	for id: String in incident_ids:
		var incident: Dictionary = kernel.state.incidents[id]
		incident_lines.append("%s / %s / %s\nAffected: %s\nRoot evidence: %s  ·  Events: %d\nStarted: %d  Recovered: %s" % [incident.incident_id, incident.state, incident.severity.to_upper(), ", ".join(incident.affected_entity_ids), incident.root_event_id, incident.timeline.size(), incident.started_sim_time, str(incident.resolved_sim_time) if incident.resolved_sim_time != null else "pending"])
		if incident_lines.size() >= 4: break
	incident_details.text = "\n\n".join(incident_lines) if not incident_lines.is_empty() else "No confirmed infrastructure incidents. Rejected requests remain audit events."
	var response_lines: Array[String] = []
	for id: String in ["r-sarah", "r-daniel", "r-ama", "r-michael", "r-esi", "r-kwesi", "r-alex"]:
		var resident: Dictionary = WorldService.get_entity(id)
		var text: String = "%s / %s / %s" % [resident.name, resident.role, resident.state]
		var observations: Array = WorldService.adapter.society.residents[id].observations
		var recent: Array = observations.slice(-3)
		for memory: Dictionary in recent:
			if not memory.summary.contains("INC-WTP"): continue
			text += "\n" + memory.summary + "  [" + memory.source_event_id + "]"
		response_lines.append(text)
	response_details.text = "\n\n".join(response_lines)

func _maintenance() -> Dictionary:
	var run: Dictionary = WorldService.adapter.facilities.state.scenario
	for request: Dictionary in WorldService.adapter.facilities.state.maintenance.values():
		if WorldService.adapter.facilities.state.incidents[request.incident_id].root_event_id == run.get("root_event_id"): return request
	return {}

func _result(result: Dictionary) -> void:
	if result.status == "pending": _pending_results[result.action_id] = true
	result_label.text = result.get("reply", result.get("reason_code", "").replace("_", " "))
	refresh()

func start(id: String, variant: String) -> void:
	_result(WorldService.facility_action("facility.scenario.start", {"scenario_id": id, "variant": variant}))

func recover() -> void:
	_result(WorldService.facility_action("facility.scenario.recover"))

func toggle_advisory() -> void:
	_result(WorldService.facility_action("facility.advisory.set", {"enabled": not WorldService.adapter.facilities.state.advisory_enabled}))

func propose() -> void:
	var incident_id := ""
	for incident: Dictionary in WorldService.adapter.facilities.state.incidents.values():
		if incident.root_event_id == WorldService.adapter.facilities.state.scenario.get("root_event_id"): incident_id = incident.incident_id
	_result(WorldService.facility_action("facility.maintenance.propose", {"resident_id": "r-daniel", "incident_id": incident_id}))

func approve() -> void:
	_result(WorldService.facility_action("facility.maintenance.approve", {"resident_id": "r-sarah", "request_id": _maintenance().get("id", "")}))

func compare() -> void:
	var comparison: Dictionary = Replay.compare(WorldService.adapter.snapshot())
	if comparison.has("error"):
		result_label.text = comparison.error.replace("_", " ")
		return
	report = comparison
	var lines: Array[String] = []
	for experiment: Dictionary in report.cases:
		var metrics: Dictionary = experiment.metrics
		lines.append("%s: minimum plant %d%% / hospital %d%%\nPlant degraded %d min · Hospital degraded %d min · Recovered by %d min · Replay %s" % [experiment.variant.replace("_", " ").capitalize(), metrics.minimum_plant_capacity_pct, metrics.minimum_hospital_capacity_pct, metrics.plant_degraded_minutes, metrics.hospital_degraded_minutes, metrics.recovery_minutes, "MATCHED" if experiment.replay.matches else "MISMATCH"])
	comparison_details.text = "\n\n".join(lines)
	plot.cases = report.cases
	plot.queue_redraw()
	result_label.text = "Private snapshot comparison complete. The live world continues from its own state."
	show_tab("Compare and replay")
	refresh()

func export_report() -> void:
	if report.is_empty(): return
	var file := FileAccess.open("user://aquacore_comparison.json", FileAccess.WRITE)
	if file == null:
		result_label.text = "Unable to save the report."
		return
	file.store_string(JSON.stringify(report, "\t"))
	file.close()
	result_label.text = "Saved comparison, initial snapshot, input tapes and replay evidence to user://aquacore_comparison.json"

func show_map() -> void:
	hud.close_overlay()
	SceneCoordinator.select("WTP-001")
	main.rig.show_city(Vector3(-8, 0, -10))
	main.rig.overhead_height = 110
