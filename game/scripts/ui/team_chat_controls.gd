class_name TeamChatControls
extends VBoxContainer

var hud: DistrictHUD
var transcript: RichTextLabel
var status: Label
var entry: LineEdit
var send: Button
var rejoin: Button
var counter: Label
var _scope := ""
var _submitted := ""

func _ready() -> void:
	add_theme_constant_override("separation", 8)
	add_child(hud.label("PRIVATE TEAM CHAT", 18, hud.MINT))
	var retention: Label = hud.label("Viewers and operators can send. Latest 50 messages in host memory; cleared on reset, restore or host restart. Chat is display text and is excluded from saves, evidence and reports.", 13)
	retention.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	add_child(retention)
	status = hud.label("Team chat offline", 14)
	status.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	add_child(status)
	transcript = RichTextLabel.new()
	transcript.bbcode_enabled = false
	transcript.custom_minimum_size.y = 160
	transcript.selection_enabled = true
	transcript.scroll_following = true
	transcript.focus_mode = Control.FOCUS_ALL
	transcript.tooltip_text = "Confirmed team messages. Plain text; links and commands are not executed."
	add_child(transcript)
	var row := HBoxContainer.new()
	add_child(row)
	entry = LineEdit.new()
	entry.placeholder_text = "Message your team / Enter to send"
	entry.max_length = int(TeamChat.rules.max_message_characters)
	entry.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	entry.tooltip_text = "Team message, maximum 280 characters. One message per second."
	entry.text_submitted.connect(func(_text: String) -> void: _send())
	entry.text_changed.connect(func(_text: String) -> void: _refresh_send())
	row.add_child(entry)
	send = hud.button("Send", _send)
	row.add_child(send)
	rejoin = hud.button("Rejoin chat", _rejoin)
	row.add_child(rejoin)
	counter = hud.label("0 / 280", 13)
	add_child(counter)
	refresh()

func feed() -> TeamChat:
	return WorldService.adapter.chat_feed if WorldService.adapter is RemoteWorldAdapter else null

func refresh() -> void:
	var chat: TeamChat = feed()
	var scope: String = "" if chat == null else "%s/%d/%s" % [chat.authority_id, chat.generation, chat.profile.get("researcher_id", "")]
	if scope != _scope:
		_scope = scope
		entry.text = ""
		_submitted = ""
	if chat == null:
		status.text = "Team chat offline / connect to an authenticated shared session"
		transcript.text = "No confirmed team messages."
	else:
		status.text = chat.status + ("\n" + chat.delivery if not chat.delivery.is_empty() else "")
		var lines: PackedStringArray = []
		for message: Dictionary in chat.messages:
			lines.append("#%d  %s / %s\n%s" % [message.sequence, message.sender.display_name, message.sender.role, message.text])
		var text: String = "\n\n".join(lines) if not lines.is_empty() else "No confirmed team messages."
		if transcript.text != text: transcript.text = text
		if not _submitted.is_empty() and chat.confirmed == _submitted:
			entry.text = ""
			_submitted = ""
	rejoin.disabled = chat == null or not WorldService.adapter.connected or WorldService.adapter.researcher_session.mode != "shared"
	_refresh_send()

func _refresh_send() -> void:
	if send == null: return
	var chat: TeamChat = feed()
	var ready: bool = chat != null and WorldService.adapter.connected and chat.synchronized and chat.socket.get_ready_state() == WebSocketPeer.STATE_OPEN
	entry.editable = ready and chat.pending.is_empty()
	send.disabled = not ready or not chat.can_send() or not TeamChat.valid_text(entry.text)
	counter.text = "%d / %d characters / one message per second" % [entry.text.length(), TeamChat.rules.max_message_characters]

func _send() -> void:
	var chat: TeamChat = feed()
	if chat == null or send.disabled: return
	if chat.send_message(entry.text): _submitted = chat.pending
	refresh()

func _rejoin() -> void:
	var chat: TeamChat = feed()
	if chat != null: chat.rejoin()
