class_name CollaborationPanel
extends PanelContainer

var hud: DistrictHUD
var session_label: Label
var roster: Label
var history: Label
var notice: Label
var team: Label
var teammate: OptionButton
var locate: Button
var rejoin: Button
var objectives: TeamObjectiveControls
var reports: TeamReportControls
var chat: TeamChatControls
var readiness: SessionReadinessControls
var acceptance: AcceptanceReportControls
var content_scroll: ScrollContainer
var _dirty := true

func _ready() -> void:
	visible = false
	set_anchors_and_offsets_preset(Control.PRESET_CENTER)
	offset_left = -440
	offset_right = 440
	offset_top = -310
	offset_bottom = 310
	add_theme_stylebox_override("panel", hud.style())
	var body := VBoxContainer.new()
	body.add_theme_constant_override("separation", 12)
	add_child(body)
	var header := HBoxContainer.new()
	body.add_child(header)
	var title: Label = hud.label("TEAM MULTIPLAYER / RESEARCHERS", 22, hud.MINT)
	title.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	header.add_child(title)
	header.add_child(hud.button("Close / Esc", hud.close_overlay))
	session_label = _label(body)
	notice = _label(body)
	var scroll := ScrollContainer.new()
	content_scroll = scroll
	scroll.size_flags_vertical = Control.SIZE_EXPAND_FILL
	scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	body.add_child(scroll)
	var content := VBoxContainer.new()
	content.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	content.add_theme_constant_override("separation", 18)
	scroll.add_child(content)
	readiness = SessionReadinessControls.new()
	readiness.hud = hud
	content.add_child(readiness)
	acceptance = AcceptanceReportControls.new()
	acceptance.hud = hud
	content.add_child(acceptance)
	team = _label(content)
	var team_actions := HBoxContainer.new()
	content.add_child(team_actions)
	teammate = OptionButton.new()
	teammate.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	team_actions.add_child(teammate)
	locate = hud.button("Locate teammate", _locate)
	team_actions.add_child(locate)
	rejoin = hud.button("Rejoin team", _rejoin)
	team_actions.add_child(rejoin)
	chat = TeamChatControls.new()
	chat.hud = hud
	content.add_child(chat)
	objectives = TeamObjectiveControls.new()
	objectives.hud = hud
	content.add_child(objectives)
	reports = TeamReportControls.new()
	reports.hud = hud
	reports.objective_controls = objectives
	content.add_child(reports)
	roster = _label(content)
	history = _label(content)
	WorldService.authority_changed.connect(func() -> void: _dirty = true)
	WorldService.clock_changed.connect(func() -> void: _dirty = true)
	WorldService.event_created.connect(func(_event: Dictionary) -> void: _dirty = true)
	WorldService.world_loaded.connect(func() -> void: _dirty = true)
	WorldService.team_changed.connect(func() -> void: _dirty = true)
	WorldService.chat_changed.connect(func() -> void: _dirty = true)

func _label(parent: Node) -> Label:
	var label: Label = hud.label("", 14)
	label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	parent.add_child(label)
	return label

func open() -> void:
	hud.close_overlay()
	visible = true
	hud.veil.visible = true
	SceneCoordinator.set_overlay(true)
	refresh()
	hud.focus_first(self)

func _process(_delta: float) -> void:
	if visible and _dirty: refresh()

func refresh() -> void:
	_dirty = false
	var profile: Dictionary = ResearcherSession.LOCAL
	var data: Dictionary = {}
	if WorldService.adapter is RemoteWorldAdapter:
		profile = WorldService.adapter.researcher_session
		data = WorldService.adapter.collaboration
	session_label.text = "%s / %s\n%s" % [profile.display_name, profile.role.to_upper(), "Viewer: inspect confirmed state. Only operators can change the shared world." if profile.role == "viewer" else "Operator: changes require backend confirmation and use one shared clock."]
	notice.text = WorldService.adapter.status if WorldService.adapter is RemoteWorldAdapter else "Offline world / shared researcher sessions are available through the local backend."
	if WorldService.adapter is RemoteWorldAdapter:
		notice.text += "\n" + WorldService.adapter.transport_description
	var selected: Variant = teammate.get_item_metadata(teammate.selected) if teammate.item_count > 0 else ""
	teammate.clear()
	var online: Array[String] = ["TEAM MULTIPLAYER / offline"]
	var feed: TeamPresence = WorldService.adapter.team_feed if WorldService.adapter is RemoteWorldAdapter else null
	if feed != null:
		online = [feed.status]
		if feed.synchronized:
			for id: String in feed.members:
				var peer: Dictionary = feed.members[id]
				online.append("%s / %s / %s%s" % [peer.profile.display_name, peer.profile.role, peer.view, " / you" if id == feed.self_id else ""])
				if id != feed.self_id:
					teammate.add_item(peer.profile.display_name)
					teammate.set_item_metadata(teammate.item_count - 1, id)
					if id == selected: teammate.select(teammate.item_count - 1)
	team.text = "\n".join(online)
	locate.disabled = teammate.item_count == 0
	rejoin.disabled = feed == null or not WorldService.adapter.connected or WorldService.adapter.researcher_session.mode != "shared"
	var lines: Array[String] = ["CONFIGURED RESEARCHERS / roles, not online presence"]
	for person: Dictionary in data.get("researchers", [profile]):
		lines.append("%s / %s / %s" % [person.display_name, person.role, person.researcher_id])
	roster.text = "\n".join(lines)
	lines = ["CONFIRMED COMMAND HISTORY / latest twelve receipts"]
	var receipts: Array = data.get("receipts", []).duplicate()
	receipts.reverse()
	for receipt: Dictionary in receipts:
		lines.append("%s / %s / %s\n%s / %d confirmed events / generation %d / commit %d" % [receipt.researcher.display_name, receipt.operation, receipt.status.to_upper(), receipt.target_id, receipt.committed_event_count, receipt.generation, receipt.commit_id])
	if receipts.is_empty(): lines.append("No shared commands have been confirmed in this cache.")
	history.text = "\n\n".join(lines)
	objectives.refresh()
	reports.refresh()
	chat.refresh()
	readiness.refresh()

func _locate() -> void:
	if teammate.selected < 0 or not WorldService.adapter is RemoteWorldAdapter: return
	var peer: Dictionary = WorldService.adapter.team_feed.members.get(teammate.get_item_metadata(teammate.selected), {})
	if peer.is_empty(): return
	hud.close_overlay()
	hud.city_focus_requested.emit(Vector3(peer.position[0], peer.position[1], peer.position[2]))

func _rejoin() -> void:
	if WorldService.adapter is RemoteWorldAdapter: WorldService.adapter.team_feed.rejoin()
