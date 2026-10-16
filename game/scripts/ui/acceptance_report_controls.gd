class_name AcceptanceReportControls
extends VBoxContainer

var hud: DistrictHUD
var open_button: Button
var clear_button: Button
var status: Label
var detail: RichTextLabel
var message: Label
var dialog: FileDialog
var report: Dictionary = {}
var sources: Array = []

func _ready() -> void:
	add_theme_constant_override("separation", 8)
	add_child(hud.label("LAN ACCEPTANCE RECORD / read-only", 16, hud.MINT))
	var hint: Label = hud.label("Open one client JSON, or select a pair and both client files together (Ctrl-click).", 14)
	hint.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	add_child(hint)
	var row := HBoxContainer.new()
	add_child(row)
	open_button = hud.button("Open acceptance files", _open_dialog)
	row.add_child(open_button)
	clear_button = hud.button("Clear review", clear_review)
	row.add_child(clear_button)
	status = hud.label("No acceptance record opened.", 15, hud.MINT)
	status.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	add_child(status)
	detail = RichTextLabel.new()
	detail.bbcode_enabled = false
	detail.selection_enabled = true
	detail.custom_minimum_size = Vector2(0, 280)
	detail.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	detail.add_theme_font_size_override("normal_font_size", 14)
	detail.focus_mode = Control.FOCUS_ALL
	add_child(detail)
	message = hud.label("", 13, hud.MINT)
	message.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	add_child(message)
	dialog = FileDialog.new()
	dialog.access = FileDialog.ACCESS_FILESYSTEM
	dialog.file_mode = FileDialog.FILE_MODE_OPEN_FILES
	dialog.filters = PackedStringArray(["*.json ; LAN acceptance reports"])
	dialog.title = "Open one client, or pair + both clients"
	add_child(dialog)
	dialog.files_selected.connect(load_reports)
	clear_review()

func _open_dialog() -> void:
	dialog.popup_centered_ratio(0.7)

func load_reports(paths: PackedStringArray) -> bool:
	if paths.size() not in [1, 3]:
		message.text = "Select one client report, or a pair and both client files. Previous review retained."
		return false
	var values: Array = []
	for path: String in paths:
		var parsed := AcceptanceReport.read_path(path)
		if not parsed.error.is_empty():
			message.text = parsed.error + " Previous review retained."
			return false
		values.append(parsed.data)
	var reviewed := AcceptanceReport.review(values)
	if not reviewed.error.is_empty():
		message.text = reviewed.error + " Previous review retained."
		return false
	report = reviewed.report
	sources = reviewed.sources
	status.text = "%s / unsigned %s record / manual checks pending" % [report.outcome.to_upper(), "paired" if report.kind == "lan_acceptance_pair" else "client"]
	detail.text = AcceptanceReport.summary(report, sources)
	detail.scroll_to_line(0)
	clear_button.disabled = false
	message.text = "Opened locally. Current connection status and permissions are unchanged."
	return true

func clear_review() -> void:
	report = {}
	sources = []
	status.text = "No acceptance record opened."
	detail.text = "Unsigned observations can be reviewed offline. Manual physical-machine and unlisted-peer checks remain pending."
	message.text = ""
	clear_button.disabled = true
