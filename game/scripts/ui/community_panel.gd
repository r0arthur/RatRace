extends PanelContainer

signal closed
signal resident_selected(id: String)
const MINT := Color("66dbc0")
const MUTED := Color("9bb0b6")
var clock: Label
var roster: VBoxContainer
var ticket_list: VBoxContainer
var detail: Label
var rejection: Label
var selected_ticket := ""

func _ready() -> void:
	set_anchors_and_offsets_preset(Control.PRESET_CENTER)
	offset_left = -480
	offset_right = 480
	offset_top = -270
	offset_bottom = 270
	var style := StyleBoxFlat.new()
	style.bg_color = Color("10212a")
	style.border_color = Color("36515c")
	style.set_border_width_all(1)
	style.set_corner_radius_all(8)
	style.content_margin_left = 20
	style.content_margin_right = 20
	style.content_margin_top = 16
	style.content_margin_bottom = 16
	add_theme_stylebox_override("panel", style)
	var column := VBoxContainer.new()
	column.add_theme_constant_override("separation", 12)
	add_child(column)
	var top := HBoxContainer.new()
	column.add_child(top)
	var title: Label = _label("Community / Daily activities", 24)
	title.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	top.add_child(title)
	top.add_child(_button("Done / Esc", func() -> void: closed.emit()))
	clock = _label("", 13, MINT)
	column.add_child(clock)
	column.add_child(_label("Talk to Daniel near AquaCore to report a concern. Staff respond through their work relationships.", 13, MUTED))
	var controls := HBoxContainer.new()
	column.add_child(controls)
	controls.add_child(_button("Clock 1x", func() -> void: WorldService.set_speed(1)))
	controls.add_child(_button("Clock 4x", func() -> void: WorldService.set_speed(4)))
	controls.add_child(_button("Next routine [N]", func() -> void: WorldService.advance_routine()))
	controls.add_child(_button("Pause / resume", func() -> void: WorldService.set_paused(not WorldService.paused)))
	var row := HBoxContainer.new()
	row.size_flags_vertical = Control.SIZE_EXPAND_FILL
	row.add_theme_constant_override("separation", 20)
	column.add_child(row)
	var left := VBoxContainer.new()
	left.custom_minimum_size.x = 410
	left.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	row.add_child(left)
	left.add_child(_label("RESIDENT ACTIVITIES", 12, MINT))
	roster = _scroll(left)
	var right := VBoxContainer.new()
	right.custom_minimum_size.x = 430
	right.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	row.add_child(right)
	right.add_child(_label("SERVICE TICKETS / SYNTHETIC", 12, MINT))
	ticket_list = _scroll(right)
	detail = _label("", 13, MUTED)
	detail.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	right.add_child(detail)
	rejection = _label("", 13, Color("e3ac90"))
	rejection.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	column.add_child(rejection)
	WorldService.society_changed.connect(refresh)
	WorldService.world_loaded.connect(refresh)
	WorldService.clock_changed.connect(refresh_clock)
	WorldService.pause_changed.connect(refresh_clock)
	refresh()
	visible = false

func _label(text: String, font_size: int, color: Color = Color("e4edea")) -> Label:
	var label := Label.new()
	label.text = text
	label.add_theme_font_size_override("font_size", font_size)
	label.add_theme_color_override("font_color", color)
	return label

func _button(text: String, callback: Callable) -> Button:
	var button := Button.new()
	button.text = text
	button.custom_minimum_size.y = 34
	button.add_theme_font_size_override("font_size", 13)
	button.pressed.connect(callback)
	return button

func _scroll(parent: Node) -> VBoxContainer:
	var scroll := ScrollContainer.new()
	scroll.size_flags_vertical = Control.SIZE_EXPAND_FILL
	scroll.custom_minimum_size.y = 175
	scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	parent.add_child(scroll)
	var list := VBoxContainer.new()
	list.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	scroll.add_child(list)
	return list

func _clear(list: Node) -> void:
	for child: Node in list.get_children():
		list.remove_child(child)
		child.queue_free()

func refresh_clock() -> void:
	clock.text = "%s / Clock %dx%s / N advances to the next routine; residents walk to their activity stops." % [WorldService.clock_text(), WorldService.simulation_speed, " / PAUSED" if WorldService.paused else ""]

func refresh() -> void:
	refresh_clock()
	_clear(roster)
	_clear(ticket_list)
	var represented: Dictionary = {}
	for actor: Node in get_tree().get_nodes_in_group("residents"):
		represented[actor.entity_id] = true
	for person: Dictionary in WorldService.list_entities("residents"):
		var text: String = "%s · %s\n%s%s" % [person.name, person.state.to_lower().replace("_", " "), person.role, " / activity record" if not represented.has(person.id) else ""]
		var item: Button = _button(text, func() -> void: resident_selected.emit(person.id))
		item.custom_minimum_size.y = 52
		item.alignment = HORIZONTAL_ALIGNMENT_LEFT
		roster.add_child(item)
	var records: Dictionary = WorldService.adapter.society.tickets
	if records.is_empty():
		ticket_list.add_child(_label("No service tickets yet.\nReport a concern to Daniel.", 15, MUTED))
	for id: String in records:
		var ticket: Dictionary = records[id]
		var item := _button("%s · %s\n%s" % [id, ticket.status.to_lower(), ticket.summary], func() -> void:
			selected_ticket = id
			refresh_detail()
		)
		item.custom_minimum_size.y = 52
		ticket_list.add_child(item)
	if selected_ticket.is_empty() and not records.is_empty():
		selected_ticket = str(records.keys().back())
	refresh_detail()
	rejection.text = ""
	for index: int in range(WorldService.adapter.events.size() - 1, -1, -1):
		var event: Dictionary = WorldService.adapter.events[index]
		if event.event_type == "policy.denied":
			rejection.text = "Latest denied request: %s / %s. No facility process changed." % [WorldService.get_entity(event.actor_id).get("name", "Researcher" if event.actor_id == "human-local" else event.actor_id), event.payload.reason_code.replace("_", " ")]
			break

func refresh_detail() -> void:
	var ticket: Dictionary = WorldService.adapter.society.tickets.get(selected_ticket, {})
	if ticket.is_empty():
		selected_ticket = ""
		detail.text = "Reports remain unverified. Tickets organize staff review; they do not change equipment or facility processes."
		return
	var reviewer: Dictionary = WorldService.get_entity(ticket.reviewer_id)
	detail.text = "%s / %s\nReported by %s\n%s\nSource conversation: %s\nCreated: %s%s\nReport remains unverified; no equipment change." % [ticket.id, ticket.status, WorldService.get_entity(ticket.creator_id).name, "Acknowledged by " + reviewer.name if not reviewer.is_empty() else "Awaiting staff review", ticket.source_event_id, ticket.created_event_id, " / Review: " + ticket.review_event_id if not ticket.review_event_id.is_empty() else ""]
