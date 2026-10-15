class_name DistrictHUD
extends CanvasLayer

signal save_requested
signal load_requested
signal reset_requested
signal shadows_changed(enabled: bool)
signal region_requested
signal city_focus_requested(at: Vector3)

const TEXT := Color("e4edea")
const MUTED := Color("9bb0b6")
const MINT := Color("66dbc0")
const Guide = preload("res://scripts/ui/exploration_guide.gd")
const Catalog = preload("res://scripts/world/regional_catalog.gd")
const Layout = preload("res://scripts/world/city_layout.gd")
const Community = preload("res://scenes/ui/CommunityPanel.tscn")
const Businesses = preload("res://scripts/ui/company_panel.gd")
const Research = preload("res://scripts/ui/research_panel.gd")
const Builder = preload("res://scripts/ui/builder_panel.gd")
const Sectors = preload("res://scripts/ui/sector_panel.gd")
const Regions = preload("res://scripts/ui/regional_panel.gd")
const Population = preload("res://scripts/ui/population_panel.gd")
const Operations = preload("res://scripts/ui/facility_panel.gd")
var root: Control
var clock: Label
var authority_badge: Label
var mode_label: Label
var reticle: Label
var prompt: Label
var notice: Label
var inspector: PanelContainer
var inspector_text: Label
var directory: PanelContainer
var events_panel: PanelContainer
var events_list: VBoxContainer
var event_count: Label
var event_detail: Label
var dialogue: PanelContainer
var dialogue_title: Label
var reply: Label
var workflow_status: Label
var community: PanelContainer
var businesses: PanelContainer
var operations: PanelContainer
var research: PanelContainer
var sectors: PanelContainer
var regions: PanelContainer
var population: PanelContainer
var builder: PanelContainer
var builder_destinations: OptionButton
var menu: PanelContainer
var veil: ColorRect
var resident_id := ""
var conversation_id := ""
var expanded := false
var inspector_enabled := true
var _region_view := false
var notice_time := 0.0
var location_title: Label
var location_caption: Label
var collaboration: CollaborationPanel
var _events_dirty := false
var _pending_dialogue: Dictionary = {}

func _ready() -> void:
	_build()
	WorldService.event_created.connect(func(_event: Dictionary) -> void:
		event_count.text = "EVENT TIMELINE / %d" % WorldService.adapter.events.size()
		_events_dirty = true
	)
	WorldService.companies_changed.connect(refresh_location)
	WorldService.facilities_changed.connect(func() -> void: refresh_inspector(SceneCoordinator.selected_entity_id))
	WorldService.builder_changed.connect(_refresh_builder_destinations)
	WorldService.world_loaded.connect(_on_world_loaded)
	WorldService.authority_changed.connect(refresh_clock)
	WorldService.action_completed.connect(_dialogue_completed)
	WorldService.clock_changed.connect(refresh_clock)
	WorldService.pause_changed.connect(refresh_clock)
	WorldService.society_changed.connect(refresh_workflow)
	WorldService.resident_changed.connect(func(id: String) -> void:
		if id == SceneCoordinator.selected_entity_id: refresh_inspector(id)
	)
	WorldService.notification.connect(show_notice)
	SceneCoordinator.mode_changed.connect(refresh_mode)
	SceneCoordinator.overlay_changed.connect(refresh_mode)
	SceneCoordinator.selection_changed.connect(refresh_inspector)
	refresh_clock()
	refresh_mode()
	refresh_events()
	refresh_inspector(SceneCoordinator.selected_entity_id)

func _process(delta: float) -> void:
	if _events_dirty:
		_events_dirty = false
		refresh_events()
	notice_time = maxf(notice_time - delta, 0)
	notice.visible = notice_time > 0

func style(accent: Color = Color("36515c")) -> StyleBoxFlat:
	var box := StyleBoxFlat.new()
	box.bg_color = Color(0.055, 0.11, 0.15, 0.97)
	box.border_color = accent
	box.set_border_width_all(1)
	box.set_corner_radius_all(8)
	box.content_margin_left = 16
	box.content_margin_right = 16
	box.content_margin_top = 12
	box.content_margin_bottom = 12
	return box

func label(text: String, size: int = 15, color: Color = TEXT) -> Label:
	var result := Label.new()
	result.text = text
	result.add_theme_font_size_override("font_size", size)
	result.add_theme_color_override("font_color", color)
	return result

func button(text: String, action: Callable) -> Button:
	var result := Button.new()
	result.text = text
	result.custom_minimum_size.y = 34
	result.add_theme_font_size_override("font_size", 13)
	result.add_theme_color_override("font_color", TEXT)
	result.add_theme_stylebox_override("normal", style())
	for state: String in ["hover", "focus", "pressed"]:
		result.add_theme_stylebox_override(state, style(MINT))
	result.pressed.connect(action)
	return result

func panel(at: Vector2, size: Vector2, right: bool = false, bottom: bool = false) -> PanelContainer:
	var result := PanelContainer.new()
	root.add_child(result)
	result.position = at
	result.size = size
	result.add_theme_stylebox_override("panel", style())
	if right:
		result.set_anchor(SIDE_LEFT, 1)
		result.set_anchor(SIDE_RIGHT, 1)
		result.offset_left = -size.x - 20
		result.offset_right = -20
	if bottom:
		result.set_anchor(SIDE_TOP, 1)
		result.set_anchor(SIDE_BOTTOM, 1)
		result.offset_top = -size.y - 74
		result.offset_bottom = -74
	return result

func column(parent: Node) -> VBoxContainer:
	var result := VBoxContainer.new()
	result.add_theme_constant_override("separation", 8)
	parent.add_child(result)
	return result

func centered(size: Vector2) -> PanelContainer:
	var result: PanelContainer = panel(Vector2.ZERO, size)
	result.set_anchors_and_offsets_preset(Control.PRESET_CENTER)
	result.offset_left = -size.x / 2
	result.offset_right = size.x / 2
	result.offset_top = -size.y / 2
	result.offset_bottom = size.y / 2
	result.visible = false
	return result

func _build() -> void:
	root = Control.new()
	add_child(root)
	root.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	root.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var header: PanelContainer = panel(Vector2(20, 18), Vector2(1240, 104))
	header.set_anchor(SIDE_RIGHT, 1)
	header.offset_right = -20
	var row := HBoxContainer.new()
	header.add_child(row)
	row.add_theme_constant_override("separation", 14)
	var brand: VBoxContainer = column(row)
	brand.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	brand.add_child(label("RatRace", 11, MINT))
	location_title = label("RatRace", 28)
	location_caption = label("Coastal region / Six connected cities", 13, MUTED)
	brand.add_child(location_title)
	brand.add_child(location_caption)
	var status: VBoxContainer = column(row)
	authority_badge = label("LOCAL / OFFLINE", 12, MINT)
	status.add_child(authority_badge)
	clock = label("09:00", 18)
	status.add_child(clock)
	mode_label = label("", 12, MUTED)
	status.add_child(mode_label)
	row.add_child(button("TAB  Switch view", SceneCoordinator.toggle_mode))
	row.add_child(button("Community [C]", show_community))
	row.add_child(button("Companies / Travel [F]", show_companies))
	row.add_child(button("Menu", show_menu))
	var guide := Guide.new()
	root.add_child(guide)
	guide.position = Vector2(20, 144)
	guide.custom_minimum_size = Vector2(264, 0)
	guide.add_theme_stylebox_override("panel", style())
	directory = panel(Vector2(20, 144), Vector2(264, 276))
	var orgs: VBoxContainer = column(directory)
	orgs.add_child(label("ORGANIZATIONS", 12, MINT))
	for entity_id: String in ["WTP-001", "AIC-001", "CIV-001"]:
		var entity: Dictionary = WorldService.get_entity(entity_id)
		var item: Button = button("%s\n%s / %s" % [entity.name, entity.facility_type, entity.status], SceneCoordinator.select.bind(entity_id))
		item.custom_minimum_size.y = 58
		item.add_theme_font_size_override("font_size", 11)
		orgs.add_child(item)
	orgs.add_child(label("Q  Select next\nWASD  Pan    + / −  Zoom", 12, MUTED))
	orgs.add_child(button("Coastal region overview", func() -> void: region_requested.emit()))
	var destinations := OptionButton.new()
	destinations.name = "RegionDestinations"
	destinations.custom_minimum_size.y = 36
	destinations.add_theme_font_size_override("font_size", 13)
	for city_name: String in Layout.CITY_NAMES:
		destinations.add_item(city_name)
		destinations.set_item_metadata(destinations.item_count - 1, Layout.CITY_CENTERS[destinations.item_count - 1])
	for plant: Node3D in get_tree().get_nodes_in_group("automotive_plants"):
		destinations.add_item(plant.get("community") + " / Car plant")
		destinations.set_item_metadata(destinations.item_count - 1, plant.global_position)
	for site: Node3D in get_tree().get_nodes_in_group("regional_destinations"):
		destinations.add_item(site.get("site_name"))
		destinations.set_item_metadata(destinations.item_count - 1, site.global_position)
	destinations.select(1)
	destinations.item_selected.connect(func(index: int) -> void: city_focus_requested.emit(destinations.get_item_metadata(index)))
	orgs.add_child(destinations)
	builder_destinations = OptionButton.new()
	builder_destinations.custom_minimum_size.y = 32
	builder_destinations.item_selected.connect(func(index: int) -> void:
		var id: String = builder_destinations.get_item_metadata(index)
		var record: Dictionary = WorldService.get_entity(id)
		city_focus_requested.emit(Vector3(record.location.x, 0, record.location.z))
		SceneCoordinator.select(id)
	)
	orgs.add_child(builder_destinations)
	_refresh_builder_destinations()
	orgs.add_child(button("Pinehaven / Countryside", func() -> void: city_focus_requested.emit(Vector3(0, 0, -265))))
	inspector = panel(Vector2(940, 144), Vector2(320, 260), true)
	var inspection: VBoxContainer = column(inspector)
	inspection.add_child(label("ENTITY INSPECTOR", 12, MINT))
	inspector_text = label("", 15)
	inspector_text.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	inspection.add_child(inspector_text)
	events_panel = panel(Vector2(0, 0), Vector2(340, 200), true, true)
	var feed: VBoxContainer = column(events_panel)
	event_count = label("EVENT TIMELINE / 0", 12, MINT)
	feed.add_child(event_count)
	feed.add_child(button("L  Expand / collapse", toggle_timeline))
	var scroll := ScrollContainer.new()
	scroll.custom_minimum_size.y = 100
	scroll.size_flags_vertical = Control.SIZE_EXPAND_FILL
	scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	feed.add_child(scroll)
	events_list = column(scroll)
	events_list.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	event_detail = label("", 12, MUTED)
	event_detail.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	feed.add_child(event_detail)
	var footer: PanelContainer = panel(Vector2(20, 0), Vector2(860, 50))
	footer.set_anchor(SIDE_TOP, 1)
	footer.set_anchor(SIDE_BOTTOM, 1)
	footer.offset_top = -66
	footer.offset_bottom = -16
	footer.add_child(label("WASD / arrows  Move    E  Interact    TAB  View    Q  Select    I  Inspector\nC  Community    N  Next routine    L  Timeline    P  Pause    R  Reset    F5  Save    F9  Load    ESC  Menu", 12, MUTED))
	prompt = label("", 18)
	root.add_child(prompt)
	prompt.set_anchors_and_offsets_preset(Control.PRESET_CENTER_BOTTOM)
	prompt.offset_left = -280
	prompt.offset_right = 280
	prompt.offset_top = -120
	prompt.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	prompt.mouse_filter = Control.MOUSE_FILTER_IGNORE
	reticle = label("+", 22, MINT)
	root.add_child(reticle)
	reticle.set_anchors_and_offsets_preset(Control.PRESET_CENTER)
	reticle.offset_left = -16
	reticle.offset_right = 16
	reticle.offset_top = -16
	reticle.offset_bottom = 16
	reticle.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	reticle.mouse_filter = Control.MOUSE_FILTER_IGNORE
	notice = label("", 13, MINT)
	root.add_child(notice)
	notice.position = Vector2(24, 125)
	notice.mouse_filter = Control.MOUSE_FILTER_IGNORE
	veil = ColorRect.new()
	root.add_child(veil)
	veil.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	veil.color = Color(0.025, 0.055, 0.09, 0.65)
	veil.visible = false
	dialogue = centered(Vector2(620, 470))
	var dialog: VBoxContainer = column(dialogue)
	dialog.add_child(label("RESIDENT CONVERSATION / SIMULATED", 12, MINT))
	dialogue_title = label("", 22)
	dialogue_title.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	dialog.add_child(dialogue_title)
	reply = label("", 17)
	reply.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	reply.custom_minimum_size.y = 120
	dialog.add_child(reply)
	workflow_status = label("", 13, MINT)
	workflow_status.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	dialog.add_child(workflow_status)
	dialog.add_child(button("Ask about your work", dialogue_action.bind("job")))
	dialog.add_child(button("Report a service concern / request a review ticket", dialogue_action.bind("report")))
	dialog.add_child(button("Request a restricted equipment change", dialogue_action.bind("restricted")))
	dialog.add_child(button("Done / Esc", close_overlay))
	community = Community.instantiate()
	root.add_child(community)
	community.closed.connect(close_overlay)
	community.resident_selected.connect(_focus_resident)
	menu = centered(Vector2(540, 650))
	var menu_scroll := ScrollContainer.new()
	menu_scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	menu_scroll.follow_focus = true
	menu.add_child(menu_scroll)
	var options: VBoxContainer = column(menu_scroll)
	options.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	options.add_child(label("Researcher menu", 26))
	options.add_child(label("Pause stops the clock and resident movement.", 14, MUTED))
	options.add_child(button("Resume", close_overlay))
	options.add_child(button("Connect to configured backend", func() -> void:
		close_overlay()
		WorldService.use_backend()
	))
	options.add_child(button("Start a fresh offline world", func() -> void:
		close_overlay()
		WorldService.use_local()
	))
	options.add_child(button("Pause / resume  [P]", func() -> void: WorldService.set_paused(not WorldService.paused)))
	options.add_child(button("Clock 1x / 4x", func() -> void: WorldService.set_speed(4 if WorldService.simulation_speed == 1 else 1)))
	options.add_child(button("Advance to next routine  [N]", func() -> void: WorldService.advance_routine()))
	options.add_child(button("AquaCore operations  [H]", show_facility))
	options.add_child(button("Research lab  [B]", show_research))
	options.add_child(button("World builder  [G]", show_builder))
	options.add_child(button("Connected services  [J]", show_sectors))
	options.add_child(button("Regional operations  [K]", show_regions))
	options.add_child(button("Team multiplayer / researchers", show_collaboration))
	options.add_child(button("Save snapshot  [F5]", func() -> void: save_requested.emit()))
	options.add_child(button("Load snapshot  [F9]", func() -> void: load_requested.emit()))
	options.add_child(button("Reset to seed  [R]", func() -> void: reset_requested.emit()))
	var reduce := CheckButton.new()
	reduce.text = "Reduce camera motion"
	reduce.toggled.connect(func(value: bool) -> void: SceneCoordinator.reduce_motion = value)
	options.add_child(reduce)
	var shadows := CheckButton.new()
	shadows.text = "Sun shadows"
	shadows.button_pressed = true
	shadows.toggled.connect(func(value: bool) -> void: shadows_changed.emit(value))
	options.add_child(shadows)
	options.add_child(label("Mouse sensitivity", 13, MUTED))
	var sensitivity := HSlider.new()
	sensitivity.min_value = 0.001
	sensitivity.max_value = 0.006
	sensitivity.step = 0.00025
	sensitivity.value = SceneCoordinator.mouse_sensitivity
	sensitivity.value_changed.connect(func(value: float) -> void: SceneCoordinator.mouse_sensitivity = value)
	options.add_child(sensitivity)

func set_prompt(text: String) -> void:
	prompt.text = text
	prompt.visible = not SceneCoordinator.overlay_open and SceneCoordinator.mode == SceneCoordinator.Mode.IMMERSIVE

func show_notice(message: String) -> void:
	notice.text = message
	notice_time = 5.0

func refresh_clock() -> void:
	authority_badge.text = "LOCAL / OFFLINE"
	if WorldService.adapter is RemoteWorldAdapter:
		authority_badge.text = "BACKEND / CONNECTED" if WorldService.adapter.connected else "BACKEND / READ ONLY"
		if WorldService.adapter.connected and WorldService.adapter.researcher_session.mode == "shared":
			authority_badge.text = "SHARED / " + str(WorldService.adapter.researcher_session.role).to_upper()
	authority_badge.tooltip_text = WorldService.connection_status
	clock.text = WorldService.clock_text() + (" 4x" if WorldService.simulation_speed == 4 else "") + (" PAUSED" if WorldService.paused else "")

func refresh_mode() -> void:
	directory.visible = SceneCoordinator.mode == SceneCoordinator.Mode.OVERHEAD
	reticle.visible = not directory.visible and not SceneCoordinator.overlay_open
	if SceneCoordinator.transitioning:
		var focused: Control = root.get_viewport().gui_get_focus_owner()
		if focused != null:
			focused.release_focus()
	mode_label.text = "CONTROL CENTER" if directory.visible else "IMMERSIVE"
	_update_panels()

func set_region_view(enabled: bool) -> void:
	_region_view = enabled
	_update_panels()

func _update_panels() -> void:
	events_panel.visible = not _region_view or expanded
	inspector.visible = inspector_enabled and not expanded and (not _region_view or not SceneCoordinator.selected_entity_id.is_empty())

func refresh_inspector(entity_id: String) -> void:
	_update_panels()
	var entity: Dictionary = WorldService.get_entity(entity_id)
	var regional: Dictionary = Catalog.lookup(get_tree(), entity_id)
	if entity.is_empty() and not regional.is_empty():
		inspector_text.text = "%s\n\n%s / %s\n\n%s" % [regional.name, regional.category, regional.status, regional.description]
		return
	if entity.is_empty():
		inspector_text.text = "Explore the district\n\nApproach a building and press E.\nIn overhead view, click a building.\nQ offers keyboard selection."
	elif entity.has("branding"):
		inspector_text.text = "%s\n\nIndependent AI-native company / %s\n%s / %s\nEmployees: %d\nSecurity: %s\nModel deployment: %s\n\nF  Company services and travel\nE  Enter / inspect terminal" % [entity.name, entity.status, WorldService.get_entity(entity.city_id).name, WorldService.get_entity(entity.country_id).name, entity.employee_ids.size(), entity.security_status, entity.deployment_status]
	elif entity.has("company_id"):
		inspector_text.text = "%s\n\n%s\nEmployer: %s\n%s / %s\nOffline model: %s\nPersonal memories: %d\n\nApproach and press E to talk." % [entity.name, entity.role, WorldService.get_entity(entity.company_id).name, entity.state, entity.personality, entity.brain_model_id, entity.memories.size()]
	elif entity.get("record_kind") == "population":
		inspector_text.text = "%s\n\n%s / %s\n%s\nEnergy %d/100 / Social need %d/100\nPersonal memories: %d\n\nApproach and press E to talk.\nK → People opens the city roster." % [entity.name, entity.role, entity.state, entity.goal, entity.energy, entity.social_need, entity.memories.size()]
	elif entity.get("record_kind") == "region":
		inspector_text.text = "%s\n\n%s / %s\n%s\n\nCare %d%% / Business %d%%\nK  Regional operations" % [entity.name, entity.mode, entity.status, entity.description, entity.values.capacities.healthcare, entity.values.capacities.business]
	elif entity.has("center"):
		inspector_text.text = "%s\n\nCountry / city in the compressed simulation map\nF  Companies and international travel" % entity.name
	elif entity.has("facility_type"):
		inspector_text.text = "%s\n\n%s / %s\nSector: %s\nOrganization: %s\nResident roster: %d\nCore model services: %d\n\n%s" % [entity.name, entity.facility_type, entity.status, entity.sector, WorldService.get_entity(entity.organization_id).name, entity.resident_ids.size(), entity.model_service_ids.size(), entity.get("description", "")]
		if entity_id == "WTP-001":
			var process: Dictionary = entity.process_state
			inspector_text.text = "AquaCore Water Treatment Plant\n\nhybrid / %s\nTreatment: %d%%  Health: %d%%\nStorage: %d%%\nPower: %s\nComms: %s\nMode: %s\n\nH  Operations, incidents and replay\nE  Use the control-room terminal" % [entity.status, process.service_capacity_pct, process.equipment_health_pct, process.storage_level_pct, process.electrical_supply_state, process.comms_state, process.mode]
	else:
		inspector_text.text = "%s\n\n%s\nEmployer: %s\n%s\nSimulated resident / deterministic mock\n\nApproach and press E to talk." % [entity.name, entity.role, WorldService.get_entity(entity.employer_id).name, entity.state]

func refresh_events() -> void:
	for child: Node in events_list.get_children():
		events_list.remove_child(child)
		child.queue_free()
	var records: Array[Dictionary] = WorldService.adapter.events
	event_count.text = "EVENT TIMELINE / %d" % records.size()
	if records.is_empty():
		events_list.add_child(label("No events yet. Talk to a resident.", 12, MUTED))
		return
	var first: int = maxi(0, records.size() - (200 if expanded else 5))
	for index: int in range(records.size() - 1, first - 1, -1):
		var event: Dictionary = records[index]
		var item: Button = button("%s  %s" % [event.event_id.trim_prefix("evt-"), event.event_type], show_event.bind(event))
		item.add_theme_font_size_override("font_size", 11)
		events_list.add_child(item)

func show_event(event: Dictionary) -> void:
	event_detail.text = "%s\n%s → %s\n%s / synthetic\nSource: %s\nCauses: %s\n%s" % [event.event_id, event.actor_id, event.target_id, event.result, event.source_action_id, str(event.caused_by_event_ids), str(event.payload)]

func toggle_timeline() -> void:
	expanded = not expanded
	events_panel.offset_top = -650 if expanded else -274
	_update_panels()
	event_detail.text = ""
	refresh_events()

func toggle_inspector() -> void:
	inspector_enabled = not inspector_enabled
	_update_panels()

func open_dialogue(target: String) -> void:
	close_overlay()
	resident_id = target
	var resident: Dictionary = WorldService.get_entity(target)
	dialogue_title.text = "%s / %s\n%s" % [resident.name, resident.role, WorldService.get_entity(resident.employer_id).name]
	var result: Dictionary = WorldService.talk(target)
	if result.status == "pending":
		_pending_dialogue[result.action_id] = {"target": target, "start": true}
	elif result.status != "accepted":
		show_notice("Conversation denied: " + result.reason_code)
		return
	else:
		conversation_id = result.committed_event_ids[0]
	reply.text = result.get("model_reply", result.get("reply", "Waiting for backend…"))
	reply.add_theme_color_override("font_color", TEXT)
	dialogue.visible = true
	refresh_workflow()
	veil.visible = true
	SceneCoordinator.set_overlay(true)
	stop_resident(target, true)
	focus_first(dialogue)

func dialogue_action(topic: String) -> void:
	if conversation_id.is_empty(): return
	var result: Dictionary = WorldService.talk(resident_id, topic, conversation_id)
	if result.status == "pending": _pending_dialogue[result.action_id] = {"target": resident_id, "start": false}
	reply.text = result.get("model_reply", result.get("reply", "Request denied: " + str(result.get("reason_code", "unknown"))))
	reply.add_theme_color_override("font_color", TEXT if result.status == "accepted" else Color("e3ac90"))
	refresh_workflow()

func refresh_workflow() -> void:
	if workflow_status == null:
		return
	workflow_status.text = ""
	for ticket: Dictionary in WorldService.adapter.society.tickets.values():
		if ticket.source_event_id == conversation_id:
			var reviewer: Dictionary = WorldService.get_entity(ticket.reviewer_id)
			workflow_status.text = "%s / %s%s / report remains unverified" % [ticket.id, ticket.status, " / " + reviewer.name if not reviewer.is_empty() else ""]

func stop_resident(target: String, stopped: bool) -> void:
	for resident: ResidentView in get_tree().get_nodes_in_group("residents"):
		if resident.entity_id == target:
			resident.in_conversation = stopped

func close_overlay(record_end: bool = true) -> void:
	if collaboration != null: collaboration.visible = false
	if population != null: population.visible = false
	if regions != null: regions.visible = false
	if sectors != null: sectors.visible = false
	if builder != null: builder.visible = false
	if research != null: research.visible = false
	if operations != null: operations.visible = false
	if businesses != null:
		if record_end: businesses.close()
		else: businesses.visible = false
	if record_end and not conversation_id.is_empty() and WorldService.adapter.society.conversations.has(conversation_id):
		WorldService.end_conversation(resident_id, conversation_id)
	stop_resident(resident_id, false)
	resident_id = ""
	conversation_id = ""
	dialogue.visible = false
	menu.visible = false
	community.visible = false
	veil.visible = false
	var focused: Control = root.get_viewport().gui_get_focus_owner()
	if focused != null:
		focused.release_focus()
	SceneCoordinator.set_overlay(false)

func show_menu() -> void:
	close_overlay()
	menu.visible = true
	veil.visible = true
	SceneCoordinator.set_overlay(true)
	focus_first(menu)

func show_community() -> void:
	close_overlay()
	community.refresh()
	community.visible = true
	veil.visible = true
	SceneCoordinator.set_overlay(true)
	focus_first(community)

func show_companies(company: String = "company-gpt", employee: String = "") -> void:
	_ensure_businesses()
	businesses.open(company, employee)

func show_facility() -> void:
	if operations == null:
		operations = Operations.new()
		operations.hud = self
		operations.main = get_parent()
		root.add_child(operations)
	operations.open()

func _ensure_businesses() -> void:
	if businesses == null:
		businesses = Businesses.new()
		businesses.hud = self
		businesses.main = get_parent()
		root.add_child(businesses)

func _focus_resident(id: String) -> void:
	close_overlay()
	for actor: ResidentView in get_tree().get_nodes_in_group("residents"):
		if actor.entity_id == id:
			city_focus_requested.emit(actor.global_position)
			break
	SceneCoordinator.select(id)

func focus_first(parent: Node) -> void:
	for child: Node in parent.find_children("*", "Button", true, false):
		(child as Button).grab_focus()
		break

func _on_world_loaded() -> void:
	_refresh_builder_destinations()
	refresh_location()
	close_overlay(false)
	event_detail.text = ""
	refresh_events()
	refresh_inspector(SceneCoordinator.selected_entity_id)
	# Restore an open conversation without creating a second source event.
	var conversations: Dictionary = WorldService.adapter.society.conversations
	if not conversations.is_empty():
		conversation_id = str(conversations.keys()[0])
		resident_id = conversations[conversation_id].resident_id
		var person: Dictionary = WorldService.get_entity(resident_id)
		dialogue_title.text = "%s / %s\nConversation resumed" % [person.name, person.role]
		reply.text = "Your saved conversation and its ticket history are restored."
		reply.add_theme_color_override("font_color", TEXT)
		dialogue.visible = true
		veil.visible = true
		SceneCoordinator.set_overlay(true)
		stop_resident(resident_id, true)
		refresh_workflow()
	elif not WorldService.adapter.companies.state.conversations.is_empty():
		_ensure_businesses()
		businesses.resume_conversation(WorldService.adapter.companies.state.conversations.keys()[0])

func refresh_location() -> void:
	if location_title == null: return
	var country_id: String = WorldService.researcher_country_id()
	location_title.text = "RatRace" if country_id == "country-coastal" else WorldService.get_entity(country_id).name
	location_caption.text = "Coastal region / Six connected cities" if country_id == "country-coastal" else "International companies / Cities and communities"

func _dialogue_completed(result: Dictionary) -> void:
	var id: String = result.get("action_id", "")
	if not _pending_dialogue.has(id): return
	var waiting: Dictionary = _pending_dialogue[id]
	_pending_dialogue.erase(id)
	if waiting.target != resident_id or not dialogue.visible:
		if waiting.start and result.status == "accepted":
			WorldService.end_conversation(waiting.target, result.committed_event_ids[0])
		return
	if result.status == "accepted" and waiting.start:
		conversation_id = result.committed_event_ids[0]
	reply.text = result.get("model_reply", result.get("reply", result.get("reason_code", "").replace("_", " ")))
	reply.add_theme_color_override("font_color", TEXT if result.status == "accepted" else Color("e3ac90"))
	refresh_workflow()

func show_research() -> void:
	if research == null:
		research = Research.new()
		research.hud = self
		root.add_child(research)
	research.open()

func show_builder() -> void:
	if builder == null:
		builder = Builder.new()
		builder.hud = self
		root.add_child(builder)
	builder.open()

func _refresh_builder_destinations() -> void:
	builder_destinations.clear()
	for entry: Dictionary in WorldService.adapter.builder.state.entries.values():
		builder_destinations.add_item(entry.facility_name)
		builder_destinations.set_item_metadata(builder_destinations.item_count - 1, "builder-" + entry.key)
	builder_destinations.visible = builder_destinations.item_count > 0

func show_sectors() -> void:
	if sectors == null:
		sectors = Sectors.new()
		sectors.hud = self
		root.add_child(sectors)
	sectors.open()

func show_regions(id: String = "") -> void:
	if regions == null:
		regions = Regions.new()
		regions.hud = self
		root.add_child(regions)
	regions.open(id)

func show_collaboration() -> void:
	if collaboration == null:
		collaboration = CollaborationPanel.new()
		collaboration.hud = self
		root.add_child(collaboration)
	collaboration.open()

func show_population(id: String = "", region_id: String = "") -> void:
	if population == null:
		population = Population.new()
		population.hud = self
		root.add_child(population)
	population.open(id, region_id)
