class_name SessionReadinessControls
extends VBoxContainer

var hud: DistrictHUD
var summary: Label
var channels: Label
var detail: RichTextLabel
var buttons: Dictionary = {}
var feedback: Label
var _elapsed := 0.0
var _signature := ""

func _ready() -> void:
	add_theme_constant_override("separation", 8)
	add_child(hud.label("SESSION CONNECTIONS", 18, hud.MINT))
	summary = _label()
	channels = _label()
	var actions := HBoxContainer.new()
	add_child(actions)
	var labels: Dictionary = {"world": "Retry world", "regions": "Retry regions", "presence": "Rejoin presence", "chat": "Rejoin chat"}
	for id: String in SessionReadiness.CHANNELS:
		var button: Button = hud.button(labels[id], func() -> void: _retry(id))
		button.tooltip_text = "Reconnect only this channel. World retry also suspends presence/chat and discards unconfirmed world commands."
		buttons[id] = button
		actions.add_child(button)
	actions.add_child(hud.button("Copy status", _copy))
	feedback = _label()
	feedback.text = "Status is this client's observation. Two-machine LAN acceptance remains unverified."
	var show_details := CheckButton.new()
	show_details.text = "Show public status details"
	show_details.toggled.connect(func(enabled: bool) -> void: detail.visible = enabled)
	add_child(show_details)
	detail = RichTextLabel.new()
	detail.visible = false
	detail.bbcode_enabled = false
	detail.selection_enabled = true
	detail.focus_mode = Control.FOCUS_ALL
	detail.custom_minimum_size.y = 100
	detail.tooltip_text = "Public connection status. No credentials, private paths, chat text or world payloads."
	add_child(detail)
	refresh()

func _label() -> Label:
	var label: Label = hud.label("", 13)
	label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	add_child(label)
	return label

func _process(delta: float) -> void:
	if not is_visible_in_tree(): return
	_elapsed += delta
	if _elapsed >= 0.5:
		_elapsed = 0.0
		refresh()

func refresh() -> void:
	var data: Dictionary = SessionReadiness.snapshot(WorldService.adapter)
	var text: String = JSON.stringify(data)
	if text == _signature: return
	_signature = text
	var identity: String = "Identity not confirmed" if data.identity.is_empty() else "%s / %s%s" % [data.identity.researcher_id, data.identity.role, " / cached" if data.state == "cached" else ""]
	var permissions: String = "World controls require host confirmation." if data.can_operate_remote else "Remote world controls are read-only."
	if data.mode == "offline": permissions = "Offline world controls remain available."
	summary.text = "%s / %s\n%s\n%s" % [data.state.to_upper(), data.transport, identity, permissions]
	var lines: PackedStringArray = []
	for row: Dictionary in data.channels:
		lines.append("%s / %s / %d cached records\n%s" % [row.label, row.state.to_upper(), row.cache_count, row.hint])
		buttons[row.id].disabled = not row.can_retry
	channels.text = "\n\n".join(lines)
	detail.text = JSON.stringify(data, "  ")

func _retry(id: String) -> void:
	feedback.text = "Retry requested; unconfirmed commands are not replayed." if SessionReadiness.retry(WorldService.adapter, id) else "This channel cannot be retried in its current state."
	refresh()

func _copy() -> void:
	if DisplayServer.get_name() == "headless":
		feedback.text = "Clipboard unavailable here. Select the status text to copy it on a desktop."
		return
	DisplayServer.clipboard_set(SessionReadiness.report(WorldService.adapter))
	feedback.text = "Public status copied. This does not certify live LAN acceptance."
