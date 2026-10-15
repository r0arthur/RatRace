class_name SectorPanel
extends PanelContainer

const Replay = preload("res://scripts/sectors/sector_replay.gd")
const Model = preload("res://scripts/sectors/sector_model.gd")
var hud: DistrictHUD
var scenario: OptionButton
var defense: CheckBox
var builders: CheckBox
var services: Label
var incidents: Label
var comparison: Label
var result_label: Label
var run_button: Button
var recover_button: Button
var compare_button: Button
var report: Dictionary = {}
var _pending: Dictionary = {}
var _dirty := true
const EXPORT_PATH := "user://sector_comparison.json"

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
	var title: Label = hud.label("CONNECTED SERVICES / OPERATIONS", 21, hud.MINT)
	title.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	header.add_child(title)
	header.add_child(hud.button("Dependency map", show_map))
	header.add_child(hud.button("Close / Esc", hud.close_overlay))
	body.add_child(hud.label("Fictional power, telecom, water, hospital, administration and business availability.", 13, hud.MUTED))
	var controls := HBoxContainer.new()
	body.add_child(controls)
	scenario = OptionButton.new()
	scenario.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	for item: Dictionary in Model.config().scenarios:
		scenario.add_item(item.name)
		scenario.set_item_metadata(scenario.item_count - 1, item.id)
	controls.add_child(scenario)
	defense = CheckBox.new()
	defense.text = "Declared backups enabled"
	defense.button_pressed = true
	controls.add_child(defense)
	builders = CheckBox.new()
	builders.text = "Include authored businesses"
	builders.button_pressed = true
	controls.add_child(builders)
	var actions := HBoxContainer.new()
	body.add_child(actions)
	run_button = hud.button("Start curated exercise", start)
	recover_button = hud.button("Restore source", recover)
	compare_button = hud.button("Compare privately", compare)
	for button: Button in [run_button, recover_button, compare_button]: actions.add_child(button)
	actions.add_child(hud.button("Export comparison", export_report))
	actions.add_child(hud.button("Advance 3 minutes", func() -> void: WorldService.advance_minutes(3)))
	var scroll := ScrollContainer.new()
	scroll.size_flags_vertical = Control.SIZE_EXPAND_FILL
	scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	body.add_child(scroll)
	var content := VBoxContainer.new()
	content.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	content.add_theme_constant_override("separation", 12)
	scroll.add_child(content)
	services = _text(content)
	incidents = _text(content)
	comparison = _text(content)
	result_label = _text(body)
	WorldService.sectors_changed.connect(func() -> void: _dirty = true)
	WorldService.facilities_changed.connect(func() -> void: _dirty = true)
	WorldService.clock_changed.connect(func() -> void: _dirty = true)
	WorldService.authority_changed.connect(func() -> void: _dirty = true)
	WorldService.world_loaded.connect(func() -> void:
		report = {}
		comparison.text = ""
		_pending.clear()
		_dirty = true
	)
	WorldService.action_completed.connect(func(result: Dictionary) -> void:
		if _pending.has(result.get("action_id", "")):
			_pending.erase(result.action_id)
			_result(result)
	)
	refresh()

func _text(parent: Node) -> Label:
	var label: Label = hud.label("", 13)
	label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	parent.add_child(label)
	return label

func _process(_delta: float) -> void:
	if visible and _dirty: refresh()

func open() -> void:
	hud.close_overlay()
	visible = true
	hud.veil.visible = true
	SceneCoordinator.set_overlay(true)
	refresh()
	hud.focus_first(self)

func _result(result: Dictionary) -> void:
	if result.status == "pending": _pending[result.action_id] = true
	result_label.text = result.get("reply", result.reason_code.replace("_", " "))
	refresh()

func start() -> void:
	_result(WorldService.sector_action("sector.start", {"scenario_id": scenario.get_item_metadata(scenario.selected), "defense_enabled": defense.button_pressed, "include_builder": builders.button_pressed}))

func recover() -> void:
	_result(WorldService.sector_action("sector.recover"))

func compare() -> void:
	report = Replay.compare(WorldService.adapter.snapshot(), scenario.get_item_metadata(scenario.selected), builders.button_pressed)
	if report.has("error"):
		result_label.text = report.error.replace("_", " ")
		return
	var lines: Array[String] = ["PRIVATE COMPARISON / recorded inputs and deterministic replay"]
	for case: Dictionary in report.cases:
		lines.append("%s / Replay %s / Organizations affected: %d / Recovery: %d minutes\nMinimum availability: %s\nSimulation benchmark: %.1f ms / %d events" % [case.variant, "MATCHED" if case.replay.matches else "MISMATCH", case.metrics.organizations_affected, case.metrics.recovery_minutes, JSON.stringify(case.metrics.minimum_capacity_pct), case.benchmark.simulation_ms, case.benchmark.new_event_count])
	comparison.text = "\n\n".join(lines)
	result_label.text = "Three private copies completed. The shared world is unchanged."

func export_report() -> void:
	if report.is_empty() or report.has("error"): result_label.text = "Build a private comparison first."
	else:
		var file := FileAccess.open(EXPORT_PATH, FileAccess.WRITE)
		if file == null: result_label.text = "Unable to export the comparison."
		else:
			file.store_string(JSON.stringify(report, "\t"))
			file.close()
			result_label.text = "Comparison saved to " + EXPORT_PATH

func refresh() -> void:
	_dirty = false
	var adapter: LocalWorldAdapter = WorldService.adapter
	var lines: Array[String] = ["SERVICE STATE / only declared dependencies convey effects"]
	for id: String in Replay.ids(adapter):
		var record: Dictionary = adapter.get_entity(id)
		lines.append("%s / %d%% / %s / %s" % [record.name, record.process_state.get("service_capacity_pct", 100), record.status, record.process_state.get("mode", record.process_state.get("availability", "AVAILABLE"))])
	services.text = "\n".join(lines)
	lines = ["INCIDENTS AND COOPERATIVE STAFF RESPONSE"]
	for incident: Dictionary in adapter.sectors.state.incidents.values():
		lines.append("%s / %s / %s\nAffected: %s\nEvidence: %s" % [incident.id, incident.state, incident.severity, ", ".join(incident.affected_entity_ids), ", ".join(incident.evidence_ids)])
	var completed := 0
	for response: Dictionary in adapter.sectors.state.responses.values():
		if not response.completed_event_id.is_empty(): completed += 1
	lines.append("Scoped status reviews completed: %d / Pending on-duty staff: %d" % [completed, adapter.sectors.state.pending.size()])
	incidents.text = "\n\n".join(lines)
	var writable: bool = not adapter is RemoteWorldAdapter or adapter.can_mutate()
	run_button.disabled = not writable or not _pending.is_empty() or not adapter.sectors.state.run.is_empty() or not adapter.facilities.state.scenario.is_empty()
	recover_button.disabled = not writable or not _pending.is_empty() or adapter.sectors.state.run.is_empty()
	compare_button.disabled = not _pending.is_empty() or not adapter.sectors.state.run.is_empty() or not adapter.facilities._baseline_ready()

func show_map() -> void:
	hud.close_overlay()
	hud.get_parent().rig.show_city(Vector3(0, 0, -30))
	SceneCoordinator.select("CIV-001")
