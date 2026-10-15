class_name PopulationPanel
extends PanelContainer

const Model = preload("res://scripts/population/population_model.gd")
var hud: DistrictHUD
var city: OptionButton
var person: OptionButton
var details: Label
var memories: Label
var outcome: Label
var connection: Label
var talk_button: Button
var break_button: Button
var checkin_button: Button
var _pending: Dictionary = {}
var _dirty := true

func _ready() -> void:
	visible = false
	set_anchors_and_offsets_preset(Control.PRESET_CENTER)
	offset_left = -480
	offset_right = 480
	offset_top = -340
	offset_bottom = 340
	add_theme_stylebox_override("panel", hud.style())
	var body := VBoxContainer.new()
	body.add_theme_constant_override("separation", 10)
	add_child(body)
	var top := HBoxContainer.new()
	body.add_child(top)
	var title: Label = hud.label("PEOPLE / DAILY GOALS AND COLLEAGUES", 21, hud.MINT)
	title.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	top.add_child(title)
	top.add_child(hud.button("Focus person", focus_person))
	top.add_child(hud.button("Close / Esc", hud.close_overlay))
	body.add_child(hud.label("Named synthetic individuals. Requests can influence personal plans within their permissions.", 13, hud.MUTED))
	var choices := HBoxContainer.new()
	body.add_child(choices)
	city = OptionButton.new()
	for row: Dictionary in RegionalModel.config().regions:
		city.add_item(row.name)
		city.set_item_metadata(city.item_count - 1, row.id)
	choices.add_child(city)
	person = OptionButton.new()
	person.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	choices.add_child(person)
	city.item_selected.connect(func(_index: int) -> void: _people())
	person.item_selected.connect(func(_index: int) -> void: refresh())
	var controls := HBoxContainer.new()
	body.add_child(controls)
	talk_button = hud.button("Ask about work", request.bind("work"))
	break_button = hud.button("Suggest personal break", request.bind("break"))
	checkin_button = hud.button("Check on colleague", request.bind("check_in"))
	for button: Button in [talk_button, break_button, checkin_button]: controls.add_child(button)
	controls.add_child(hud.button("Advance 3 minutes", func() -> void: WorldService.advance_minutes(3)))
	connection = _text(body)
	var scroll := ScrollContainer.new()
	scroll.size_flags_vertical = Control.SIZE_EXPAND_FILL
	scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	body.add_child(scroll)
	var content := VBoxContainer.new()
	content.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	content.add_theme_constant_override("separation", 18)
	scroll.add_child(content)
	details = _text(content)
	memories = _text(content)
	outcome = _text(body)
	body.add_child(hud.label("Personal decisions and messages never authorize equipment changes or restore city services.", 13, hud.MUTED))
	WorldService.population_changed.connect(func() -> void: _dirty = true)
	WorldService.clock_changed.connect(func() -> void: _dirty = true)
	WorldService.authority_changed.connect(func() -> void: _dirty = true)
	WorldService.world_loaded.connect(func() -> void:
		_pending.clear()
		outcome.text = ""
		_dirty = true
	)
	WorldService.action_completed.connect(func(result: Dictionary) -> void:
		if _pending.has(result.get("action_id", "")):
			_pending.erase(result.action_id)
			outcome.text = result.get("reply", result.reason_code.replace("_", " "))
			_dirty = true
	)
	_people()

func _text(parent: Node) -> Label:
	var value: Label = hud.label("", 14)
	value.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	parent.add_child(value)
	return value

func _people() -> void:
	person.clear()
	for row: Dictionary in Model.config().people:
		if row.region_id != city.get_item_metadata(city.selected): continue
		person.add_item(row.name)
		person.set_item_metadata(person.item_count - 1, row.id)
	refresh()

func selected_person() -> String:
	return person.get_item_metadata(person.selected)

func open(id: String = "", region_id: String = "") -> void:
	hud.close_overlay()
	var profile: Dictionary = Model.person(id)
	var region: String = profile.region_id if not profile.is_empty() else region_id
	for index: int in range(city.item_count):
		if city.get_item_metadata(index) == region: city.select(index)
	_people()
	for index: int in range(person.item_count):
		if person.get_item_metadata(index) == id: person.select(index)
	visible = true
	hud.veil.visible = true
	SceneCoordinator.set_overlay(true)
	refresh()
	hud.focus_first(self)

func _process(_delta: float) -> void:
	if visible and _dirty: refresh()

func request(topic: String) -> void:
	var result: Dictionary = WorldService.company_action("population.talk", selected_person(), {"topic": topic})
	if result.status == "pending": _pending[result.action_id] = true
	outcome.text = result.get("reply", result.reason_code.replace("_", " "))
	refresh()

func refresh() -> void:
	_dirty = false
	var record: Dictionary = WorldService.get_entity(selected_person())
	if record.is_empty(): return
	var peer: Dictionary = Model.person(record.peer_id)
	details.text = "%s / %s\n%s / %s\n\nGoal: %s\nEnergy %d/100 / Social need %d/100\nLocal %s service: %d%% / Evidence: %s\n\nColleague: %s / Rapport %d/5\n%s" % [record.name, record.role, record.state.replace("_", " "), record.personality.capitalize(), record.goal, record.energy, record.social_need, record.service, record.capacity_pct, record.service_event_id if not record.service_event_id.is_empty() else "seeded baseline", peer.name, record.rapport, "Check-in due at minute %d" % record.peer_due if int(record.peer_due) >= 0 else "No pending colleague message"]
	var lines: Array[String] = ["PERSONAL MEMORY / LATEST EIGHT OBSERVATIONS"]
	for item: Dictionary in record.memories:
		lines.append("Minute %d / %s\n%s / %s" % [item.sim_time, item.verification.replace("_", " "), item.summary, item.event_id])
	if record.memories.is_empty(): lines.append("No observations yet. Ask about work or suggest a local colleague check-in.")
	memories.text = "\n\n".join(lines)
	var remote: bool = WorldService.adapter is RemoteWorldAdapter
	connection.text = ("Confirmed backend snapshot" if WorldService.adapter.connected else "Backend disconnected / read-only") if remote else "Offline individual simulation"
	connection.text += " / Minute %d / 24 named people across 12 cities" % WorldService.adapter.sim_time
	var writable: bool = not remote or WorldService.adapter.can_mutate()
	for button: Button in [talk_button, break_button, checkin_button]: button.disabled = not writable or not _pending.is_empty()

func focus_person() -> void:
	var record: Dictionary = Model.person(selected_person())
	hud.close_overlay()
	SceneCoordinator.select(record.id)
	hud.get_parent().rig.show_city(Vector3(record.location.x, 0, record.location.z))
