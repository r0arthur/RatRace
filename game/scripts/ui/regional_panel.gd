class_name RegionalPanel
extends PanelContainer

const Model = preload("res://scripts/regions/regional_model.gd")
const Replay = preload("res://scripts/regions/regional_replay.gd")
var hud: DistrictHUD
var country: OptionButton
var city: OptionButton
var scenario: OptionButton
var defense: CheckBox
var streaming: CheckBox
var geometry_streaming: CheckBox
var table: Label
var details: Label
var capacity_chart: CapacityChart
var comparison: Label
var scroll: ScrollContainer
var result_label: Label
var connection_label: Label
var start_button: Button
var recover_button: Button
var compare_button: Button
var report: Dictionary = {}
var _pending: Dictionary = {}
var _dirty := true
const EXPORT_PATH := "user://regional_comparison.json"

func _ready() -> void:
	visible = false
	set_anchors_and_offsets_preset(Control.PRESET_CENTER)
	offset_left = -480
	offset_right = 480
	offset_top = -340
	offset_bottom = 340
	add_theme_stylebox_override("panel", hud.style())
	var body := VBoxContainer.new()
	body.add_theme_constant_override("separation", 8)
	add_child(body)
	var header := HBoxContainer.new()
	body.add_child(header)
	var title: Label = hud.label("REGIONAL OPERATIONS / COUNTRIES AND CITIES", 20, hud.MINT)
	title.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	header.add_child(title)
	header.add_child(hud.button("Focus city", focus_city))
	header.add_child(hud.button("People", func() -> void: hud.show_population("", selected_region())))
	header.add_child(hud.button("Close / Esc", hud.close_overlay))
	body.add_child(hud.label("RatRace reports live services. Other cities run fictional aggregate rehearsals.", 13, hud.MUTED))
	var choices := HBoxContainer.new()
	body.add_child(choices)
	country = OptionButton.new()
	for item: Dictionary in Model.config().countries:
		country.add_item(item.name)
		country.set_item_metadata(country.item_count - 1, item.id)
	choices.add_child(country)
	country.item_selected.connect(func(_index: int) -> void: _cities())
	city = OptionButton.new()
	city.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	choices.add_child(city)
	city.item_selected.connect(func(_index: int) -> void: refresh())
	scenario = OptionButton.new()
	for item: Dictionary in Model.config().scenarios:
		scenario.add_item(item.name)
		scenario.set_item_metadata(scenario.item_count - 1, item.id)
	choices.add_child(scenario)
	var actions := HBoxContainer.new()
	body.add_child(actions)
	defense = CheckBox.new()
	defense.text = "Country continuity support"
	defense.button_pressed = true
	actions.add_child(defense)
	start_button = hud.button("Start rehearsal", start)
	recover_button = hud.button("Restore source", recover)
	compare_button = hud.button("Compare privately", compare)
	for button: Button in [start_button, recover_button, compare_button]: actions.add_child(button)
	actions.add_child(hud.button("Advance 3 minutes", func() -> void: WorldService.advance_minutes(3)))
	var options := HBoxContainer.new()
	body.add_child(options)
	streaming = CheckBox.new()
	streaming.text = "Suspend distant presentation updates"
	streaming.button_pressed = hud.get_parent().get_node("RegionStreaming").enabled
	streaming.toggled.connect(func(value: bool) -> void: hud.get_parent().get_node("RegionStreaming").set_enabled(value))
	options.add_child(streaming)
	geometry_streaming = CheckBox.new()
	geometry_streaming.text = "Load nearby city detail"
	geometry_streaming.button_pressed = hud.get_parent().get_node("CityGeometryStreaming").enabled
	geometry_streaming.toggled.connect(func(value: bool) -> void: hud.get_parent().get_node("CityGeometryStreaming").set_enabled(value))
	options.add_child(geometry_streaming)
	hud.get_parent().get_node("CityGeometryStreaming").changed.connect(func() -> void: _dirty = true)
	options.add_child(hud.button("Export comparison", export_report))
	connection_label = _text(body)
	scroll = ScrollContainer.new()
	scroll.size_flags_vertical = Control.SIZE_EXPAND_FILL
	scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	body.add_child(scroll)
	var content := VBoxContainer.new()
	content.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	content.add_theme_constant_override("separation", 12)
	scroll.add_child(content)
	table = _text(content)
	details = _text(content)
	capacity_chart = CapacityChart.new()
	capacity_chart.visible = false
	content.add_child(capacity_chart)
	comparison = _text(content)
	result_label = _text(body)
	WorldService.regions_changed.connect(func() -> void: _dirty = true)
	WorldService.clock_changed.connect(func() -> void: _dirty = true)
	WorldService.facilities_changed.connect(func() -> void: _dirty = true)
	WorldService.authority_changed.connect(func() -> void: _dirty = true)
	WorldService.world_loaded.connect(func() -> void:
		_pending.clear()
		report = {}
		comparison.text = ""
		_dirty = true
	)
	WorldService.action_completed.connect(func(result: Dictionary) -> void:
		if _pending.has(result.get("action_id", "")):
			_pending.erase(result.action_id)
			_result(result)
	)
	_cities()

func _text(parent: Node) -> Label:
	var label: Label = hud.label("", 13)
	label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	parent.add_child(label)
	return label

func _cities() -> void:
	city.clear()
	for item: Dictionary in Model.config().regions:
		if item.country_id != country.get_item_metadata(country.selected): continue
		city.add_item(item.name)
		city.set_item_metadata(city.item_count - 1, item.id)
	refresh()

func selected_region() -> String:
	return city.get_item_metadata(city.selected)

func open(id: String = "") -> void:
	hud.close_overlay()
	if not id.is_empty():
		var region: Dictionary = Model.region(id)
		if not region.is_empty():
			for index: int in range(country.item_count):
				if country.get_item_metadata(index) == region.country_id: country.select(index)
			_cities()
			for index: int in range(city.item_count):
				if city.get_item_metadata(index) == id: city.select(index)
	visible = true
	hud.veil.visible = true
	SceneCoordinator.set_overlay(true)
	refresh()
	hud.focus_first(self)

func _process(_delta: float) -> void:
	if visible and _dirty: refresh()

func _result(result: Dictionary) -> void:
	if result.status == "pending": _pending[result.action_id] = true
	result_label.text = result.get("reply", result.reason_code.replace("_", " "))
	refresh()

func start() -> void:
	_result(WorldService.company_action("regional.start", selected_region(), {"scenario_id": scenario.get_item_metadata(scenario.selected), "defense_enabled": defense.button_pressed}))

func recover() -> void:
	_result(WorldService.company_action("regional.recover", selected_region(), {}))

func compare() -> void:
	report = Replay.compare(WorldService.adapter.snapshot(), selected_region(), scenario.get_item_metadata(scenario.selected))
	if report.has("error"):
		result_label.text = report.error.replace("_", " ")
		return
	var lines: Array[String] = ["PRIVATE REGIONAL COMPARISON / 24-minute recorded-input replay"]
	for case: Dictionary in report.cases:
		lines.append("%s / Replay %s\nConsumer degraded minutes: %s\nMinimum availability: %s\nMeasured simulation: %.1f ms" % [case.variant, "MATCHED" if case.replay.matches else "MISMATCH", JSON.stringify(case.metrics.degraded_minutes), JSON.stringify(case.metrics.minimum_capacity_pct), case.benchmark.simulation_ms])
		if case.metrics.has("capacity") and not case.metrics.capacity.exercised:
			lines.append("Baseline / no capacity-pressure exercise; solver balances are not sampled.")
		elif case.metrics.has("capacity"):
			lines.append("Peak office queues: %s / Unserved care units: %d\nFull buffer/queue recovery: %d min / Balances %s" % [JSON.stringify(case.metrics.capacity.peak_pending), case.metrics.capacity.care_unserved_units, case.metrics.capacity.recovery_minutes, "VERIFIED" if case.metrics.capacity.balances_valid else "INVALID"])
	comparison.text = "\n\n".join(lines)
	result_label.text = "Three private comparisons completed; shared services are unchanged."
	call_deferred("_show_comparison")

func _show_comparison() -> void:
	await get_tree().process_frame
	scroll.ensure_control_visible(comparison)

func export_report() -> void:
	if report.is_empty() or report.has("error"): result_label.text = "Run a private comparison first."
	else:
		var file := FileAccess.open(EXPORT_PATH, FileAccess.WRITE)
		if file == null: result_label.text = "Unable to export the report."
		else:
			file.store_string(JSON.stringify(report, "\t"))
			file.close()
			result_label.text = "Regional comparison saved to " + EXPORT_PATH

func refresh() -> void:
	_dirty = false
	var adapter: LocalWorldAdapter = WorldService.adapter
	var selected_country: String = country.get_item_metadata(country.selected)
	var summaries: Array = adapter.regions.summaries(selected_country)
	var current: Dictionary = adapter.get_entity(selected_region())
	var visible_runs: Dictionary = adapter.regions.state.runs
	connection_label.text = "Offline regional simulation"
	if adapter is RemoteWorldAdapter:
		var feed: RegionalStream = adapter.region_feed
		feed.select_country(selected_country)
		connection_label.text = feed.status
		if feed.synchronized and feed.authority_id == adapter.authority_id and feed.generation == adapter.generation:
			summaries = feed.summaries()
			current = feed.rows[selected_region()]
			visible_runs = feed.runs
			connection_label.text += " / confirmed minute %d" % feed.sim_time
			if not feed.execution.is_empty(): connection_label.text += "\n" + feed.execution
	connection_label.text += " / " + hud.get_parent().get_node("CityGeometryStreaming").status
	geometry_streaming.set_pressed_no_signal(hud.get_parent().get_node("CityGeometryStreaming").enabled)
	var lines: Array[String] = ["COUNTRY SERVICE VIEW"]
	for item: Dictionary in summaries:
		lines.append("%s / %s / %s\nPower %d%% / Telecom %d%% / Water %d%% / Care %d%% / Administration %d%% / Business %d%%" % [item.name, item.status, "Live core" if item.mode == "linked_core" else "Aggregate rehearsal", item.values.capacities.electricity, item.values.capacities.telecom, item.values.capacities.water, item.values.capacities.healthcare, item.values.capacities.administration, item.values.capacities.business])
	table.text = "\n\n".join(lines)
	lines = ["SELECTED CITY / " + current.name]
	for cohort: Dictionary in current.cohorts: lines.append("%s workforce: %s" % [cohort.service.capitalize(), cohort.state.to_lower().replace("_", " ")])
	if current.has("process"):
		var process: Dictionary = current.process
		lines.append("ILLUSTRATIVE CAPACITY MODEL / %d measured minutes\nCare buffer %d/%d units / Unserved care %d units\nOffice queues: administration %d / business %d\nStock and work balances: %s" % [process.elapsed_minutes, process.buffer_units, process.buffer_capacity_units, process.care_unserved_units, process.queues.administration.pending, process.queues.business.pending, "VERIFIED" if process.mass_balance_ok else "INVALID"])
	for run: Dictionary in visible_runs.values():
		if run.region_id != selected_region(): continue
		lines.append("%s / %s / Support %s / Team slot %d\nSource: %s / Evidence: %s" % [run.id, run.phase, run.support_status, run.team_slot, run.source_service, current.event_id])
	details.text = "\n".join(lines)
	capacity_chart.set_projection(current.get("process", {}))
	var writable: bool = not adapter is RemoteWorldAdapter or adapter.can_mutate()
	var active: bool = not current.run_id.is_empty()
	start_button.disabled = not writable or not _pending.is_empty() or active or current.mode == "linked_core"
	recover_button.disabled = not writable or not _pending.is_empty() or not active
	compare_button.disabled = not _pending.is_empty() or current.mode == "linked_core" or adapter.regions.state.runs.values().any(func(run: Dictionary) -> bool: return run.phase != "RESOLVED")

func focus_city() -> void:
	var region: Dictionary = Model.region(selected_region())
	hud.close_overlay()
	hud.get_parent().rig.show_city(Vector3(region.center[0], 0, region.center[2]))
	SceneCoordinator.select(region.id)
