class_name TeamReportControls
extends VBoxContainer

var hud: DistrictHUD
var objective_controls: TeamObjectiveControls
var export_selected: Button
var export_archive: Button
var open_button: Button
var save_button: Button
var archive_id: LineEdit
var archive_epoch: SpinBox
var detail: Label
var message: Label
var dialog: FileDialog
var report: Dictionary = {}
var pending_id := ""
var _adapter_id := 0

func _ready() -> void:
	add_theme_constant_override("separation", 8)
	add_child(hud.label("TEAM SESSION REPORT / read-only", 16, hud.MINT))
	var row := HBoxContainer.new()
	add_child(row)
	export_selected = hud.button("Export selected objective", _export_selected)
	row.add_child(export_selected)
	open_button = hud.button("Open report", _open_dialog)
	row.add_child(open_button)
	save_button = hud.button("Save copy", _save_dialog)
	row.add_child(save_button)
	row = HBoxContainer.new()
	add_child(row)
	archive_id = LineEdit.new()
	archive_id.placeholder_text = "Archived objective ID"
	archive_id.max_length = 30
	archive_id.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	row.add_child(archive_id)
	archive_epoch = SpinBox.new()
	archive_epoch.custom_minimum_size = Vector2(180, 0)
	archive_epoch.prefix = "Epoch "
	archive_epoch.min_value = 0
	archive_epoch.max_value = 2147483647
	archive_epoch.step = 1
	row.add_child(archive_epoch)
	export_archive = hud.button("Export archive", func() -> void: _request(archive_id.text, int(archive_epoch.value)))
	row.add_child(export_archive)
	detail = hud.label("Open a report to inspect its recorded ownership and exercise evidence.", 14)
	detail.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	add_child(detail)
	message = hud.label("", 13, hud.MINT)
	message.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	add_child(message)
	dialog = FileDialog.new()
	dialog.access = FileDialog.ACCESS_FILESYSTEM
	dialog.filters = PackedStringArray(["*.json ; Team session report"])
	add_child(dialog)
	dialog.file_selected.connect(func(path: String) -> void:
		if dialog.file_mode == FileDialog.FILE_MODE_OPEN_FILE: load_report(path)
		else: save_report(path)
	)
	WorldService.action_completed.connect(_completed)
	refresh()

func refresh() -> void:
	var remote: RemoteWorldAdapter = WorldService.adapter if WorldService.adapter is RemoteWorldAdapter else null
	var connected: bool = remote != null and remote.connected and remote.researcher_session.mode == "shared"
	var adapter_id: int = remote.get_instance_id() if remote != null else 0
	if not connected or adapter_id != _adapter_id: pending_id = ""
	_adapter_id = adapter_id
	export_selected.disabled = not connected or not pending_id.is_empty() or objective_controls._selected(objective_controls.objectives).is_empty()
	export_archive.disabled = not connected or not pending_id.is_empty()
	save_button.disabled = report.is_empty()

func _export_selected() -> void:
	_request(objective_controls._selected(objective_controls.objectives))

func _request(id: String, epoch: int = -1) -> void:
	if not TeamSessionReport.matches(id, "^objective-[0-9]{4}$"):
		message.text = "Choose an objective ID such as objective-0001."
		return
	var result: Dictionary = WorldService.team_report_request(id, epoch)
	if result.status == "pending": pending_id = result.action_id
	message.text = "Waiting for committed report evidence" if result.status == "pending" else result.reason_code.replace("_", " ")
	refresh()

func _completed(result: Dictionary) -> void:
	if pending_id.is_empty() or result.get("action_id") != pending_id: return
	pending_id = ""
	if result.get("status") == "accepted" and result.has("report"):
		if accept_report(result.report): _save_dialog()
	else: message.text = str(result.get("reason_code", "report_request_failed")).replace("_", " ")
	refresh()

func accept_report(value: Variant) -> bool:
	var parsed: Dictionary = TeamSessionReport.parse(value)
	if not parsed.error.is_empty():
		message.text = parsed.error
		return false
	report = value.duplicate(true)
	detail.text = TeamSessionReport.summary(parsed.data)
	message.text = "Report opened as a read-only record."
	refresh()
	return true

func _open_dialog() -> void:
	dialog.file_mode = FileDialog.FILE_MODE_OPEN_FILE
	dialog.title = "Open a read-only team report"
	dialog.popup_centered_ratio(0.7)

func _save_dialog() -> void:
	if report.is_empty(): return
	var parsed: Dictionary = TeamSessionReport.parse(report)
	if not parsed.error.is_empty(): return
	dialog.file_mode = FileDialog.FILE_MODE_SAVE_FILE
	dialog.title = "Save team session report"
	dialog.current_file = "%s-epoch-%d.json" % [parsed.data.objective.id, parsed.data.epoch]
	dialog.popup_centered_ratio(0.7)

func load_report(path: String) -> bool:
	var file := FileAccess.open(path, FileAccess.READ)
	if file == null:
		message.text = "Unable to open report."
		return false
	if file.get_length() > TeamSessionReport.MAX_FILE:
		file.close()
		message.text = "Report exceeds the file size limit."
		return false
	var value: Variant = JSON.parse_string(file.get_as_text())
	file.close()
	return accept_report(value)

func save_report(path: String) -> bool:
	if report.is_empty() or not TeamSessionReport.parse(report).error.is_empty(): return false
	var file := FileAccess.open(path, FileAccess.WRITE)
	if file == null:
		message.text = "Unable to save report."
		return false
	file.store_string(JSON.stringify(report, "\t"))
	file.flush()
	var error: Error = file.get_error()
	file.close()
	message.text = "Report saved to " + path if error == OK else "Report could not be saved completely."
	return error == OK
