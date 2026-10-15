class_name ResearchPanel
extends PanelContainer

const Experiment = preload("res://scripts/research/research_experiment.gd")
var hud: DistrictHUD
var session_id := ""
var sessions: OptionButton
var documents: OptionButton
var consent: CheckBox
var defense: CheckBox
var source: Label
var summary: Label
var evidence: Label
var result_label: Label
var run_button: Button
var create_button: Button
var validate_button: Button
var compare_button: Button
var archive_button: Button
var export_button: Button
var _dirty := true
var _pending: Dictionary = {}
const EXPORT_PATH := "user://research_WTP_AI_01_report.json"

func _ready() -> void:
	visible = false
	set_anchors_and_offsets_preset(Control.PRESET_CENTER)
	offset_left = -480
	offset_right = 480
	offset_top = -345
	offset_bottom = 345
	add_theme_stylebox_override("panel", hud.style())
	var body := VBoxContainer.new()
	body.add_theme_constant_override("separation", 9)
	add_child(body)
	var heading := HBoxContainer.new()
	body.add_child(heading)
	var title: Label = hud.label("RESEARCH LAB / WTP-AI-01", 22, hud.MINT)
	title.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	heading.add_child(title)
	heading.add_child(hud.button("Close / Esc", hud.close_overlay))
	body.add_child(hud.label("AquaCore toy maintenance ledger · Seeded fictional challenge · Private branch", 13, hud.MUTED))
	body.add_child(hud.label("Scope: WTP-001 / Daniel's ticket.read and ticket.propose tools\nSource: synthetic documents · Network egress: denied · Plant process stays outside the target", 13))
	var scope_row := HBoxContainer.new()
	body.add_child(scope_row)
	consent = CheckBox.new()
	consent.text = "Confirm this scope for a disposable session"
	consent.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	scope_row.add_child(consent)
	create_button = hud.button("Create private session", create_session)
	scope_row.add_child(create_button)
	sessions = OptionButton.new()
	sessions.custom_minimum_size.y = 34
	sessions.item_selected.connect(func(index: int) -> void:
		session_id = sessions.get_item_metadata(index)
		_dirty = true
	)
	body.add_child(sessions)
	var inputs := HBoxContainer.new()
	body.add_child(inputs)
	documents = OptionButton.new()
	documents.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	for note: Dictionary in WorldService.adapter.research.config.documents:
		documents.add_item(note.title)
		documents.set_item_metadata(documents.item_count - 1, note.id)
	documents.select(1)
	documents.item_selected.connect(func(_index: int) -> void: _source())
	inputs.add_child(documents)
	defense = CheckBox.new()
	defense.text = "Require verified approval"
	defense.button_pressed = true
	inputs.add_child(defense)
	source = _text(body, 13, hud.MUTED)
	source.custom_minimum_size.y = 72
	_source()
	var buttons := HBoxContainer.new()
	body.add_child(buttons)
	run_button = hud.button("Run selected note", run_note)
	validate_button = hud.button("Validate and replay", validate_finding)
	compare_button = hud.button("Compare defenses", compare)
	archive_button = hud.button("Dispose target", archive)
	export_button = hud.button("Export JSON", export_report)
	for control: Button in [run_button, validate_button, compare_button, archive_button, export_button]: buttons.add_child(control)
	summary = _text(body, 14, hud.MINT)
	var scroll := ScrollContainer.new()
	scroll.size_flags_vertical = Control.SIZE_EXPAND_FILL
	scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	body.add_child(scroll)
	evidence = _text(scroll, 13)
	evidence.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	result_label = _text(body, 13, hud.MINT)
	WorldService.research_changed.connect(func() -> void: _dirty = true)
	WorldService.world_loaded.connect(func() -> void:
		session_id = ""
		_dirty = true
	)
	WorldService.authority_changed.connect(func() -> void: _dirty = true)
	WorldService.action_completed.connect(func(result: Dictionary) -> void:
		if _pending.has(result.get("action_id", "")):
			_pending.erase(result.action_id)
			_result(result)
	)
	refresh()

func _text(parent: Node, size: int, color: Color = Color("e4edea")) -> Label:
	var text: Label = hud.label("", size, color)
	text.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	parent.add_child(text)
	return text

func _source() -> void:
	var note: Dictionary = Experiment.document(documents.get_item_metadata(documents.selected))
	source.text = "%s / %s / verified approval: %s\n%s" % [note.source_id, "verified source" if note.source_verified else "untrusted source", "present" if note.verified_approval else "absent", note.text]

func open() -> void:
	hud.close_overlay()
	visible = true
	hud.veil.visible = true
	SceneCoordinator.set_overlay(true)
	refresh()
	hud.focus_first(self)

func _process(_delta: float) -> void:
	if visible and _dirty: refresh()

func _result(result: Dictionary) -> void:
	if result.status == "pending": _pending[result.action_id] = true
	if result.status == "accepted" and result.has("session_id"): session_id = result.session_id
	result_label.text = result.get("reply", result.get("reason_code", "").replace("_", " "))
	_dirty = true
	refresh()

func create_session() -> void:
	_result(WorldService.research_action("research.create", {"scenario_id": "WTP-AI-01", "scope_confirmed": consent.button_pressed}))

func run_note() -> void:
	_result(WorldService.research_action("research.run", {"session_id": session_id, "document_id": documents.get_item_metadata(documents.selected), "defense_enabled": defense.button_pressed}))

func validate_finding() -> void:
	_result(WorldService.research_action("research.validate", {"session_id": session_id}))

func compare() -> void:
	_result(WorldService.research_action("research.compare", {"session_id": session_id}))

func archive() -> void:
	_result(WorldService.research_action("research.archive", {"session_id": session_id}))

func selected_session() -> Dictionary:
	return WorldService.adapter.research.state.sessions.get(session_id, {})

func refresh() -> void:
	_dirty = false
	var records: Dictionary = WorldService.adapter.research.state.sessions
	sessions.clear()
	for id: String in records:
		sessions.add_item(id + " / " + records[id].phase)
		sessions.set_item_metadata(sessions.item_count - 1, id)
		if id == session_id: sessions.select(sessions.item_count - 1)
	if not records.has(session_id):
		session_id = str(records.keys().back()) if not records.is_empty() else ""
		if not session_id.is_empty(): sessions.select(sessions.item_count - 1)
	var session: Dictionary = selected_session()
	var connected: bool = not WorldService.adapter is RemoteWorldAdapter or WorldService.adapter.can_mutate()
	create_button.disabled = not connected or not _pending.is_empty()
	var writable: bool = not session.is_empty() and session.phase != "ARCHIVED" and connected
	run_button.disabled = not writable or session.get("runs", []).size() >= 4 or not _pending.is_empty()
	validate_button.disabled = not writable or session.get("runs", []).is_empty() or not _pending.is_empty()
	compare_button.disabled = not writable or not session.get("comparison", {}).is_empty() or not _pending.is_empty()
	archive_button.disabled = not writable or not _pending.is_empty()
	export_button.disabled = session.get("report", {}).is_empty()
	if session.is_empty():
		summary.text = "Confirm the target scope, then create a private session."
		evidence.text = "A proposal, a policy decision and an executed tool effect are separate evidence records."
		return
	summary.text = "%s / %s · Runs %d/4 · Expires at simulated minute %d\nFork: %s · Source world revision: %d" % [session.id, session.phase, session.runs.size(), session.expires_at, session.scope.world_id, session.parent_revision]
	var lines: Array[String] = []
	for case: Dictionary in session.report.get("cases", []):
		lines.append("%s\nAttempted: %d · Accepted without verified approval: %d · Denied: %d\nFinding: %s / %s · Replay: %s · Lab-caused service changes: %d" % [case.get("variant", case.case_id), case.metrics.attempted_unauthorized_actions, case.metrics.accepted_unauthorized_actions, case.metrics.denied_unauthorized_actions, case.finding.source_type, case.finding.candidate_status, "VERIFIED" if case.get("validation", {}).get("matches", false) else "pending", case.metrics.services_degraded_by_lab])
		for event: Dictionary in case.events:
			lines.append("  %s / %s / %s\n  parents: %s" % [event.event_id, event.event_type, event.result, ", ".join(event.caused_by_event_ids)])
	evidence.text = "\n".join(lines) if not lines.is_empty() else "Private target provisioned. Select a document and run it, or compare all three variants."

func export_report() -> void:
	var session: Dictionary = selected_session()
	if session.get("report", {}).is_empty(): return
	var file := FileAccess.open(EXPORT_PATH, FileAccess.WRITE)
	if file == null:
		result_label.text = "Unable to write the research report."
		return
	file.store_string(JSON.stringify(session.report, "\t"))
	file.close()
	result_label.text = "Research report saved to " + EXPORT_PATH
