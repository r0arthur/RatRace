class_name CompanyPanel
extends PanelContainer

var hud: DistrictHUD
var main: Node3D
var company_id := "company-gpt"
var employee_id := ""
var title: Label
var summary: Label
var employee_details: Label
var employee_picker: OptionButton
var profile_picker: OptionButton
var conversation_reply: Label
var message: LineEdit
var result_label: Label
var board_button: Button
var travel_label: Label
var destinations: OptionButton
var modes: OptionButton
var tabs: Dictionary = {}
var _refresh_pending := true
var _distance_timer := 0.0
var _last_model := ""
var _pending_results: Dictionary = {}
var _pending_talk_targets: Dictionary = {}

func _ready() -> void:
	visible = false
	custom_minimum_size = Vector2(950, 640)
	set_anchors_and_offsets_preset(Control.PRESET_CENTER)
	offset_left = -475
	offset_right = 475
	offset_top = -320
	offset_bottom = 320
	add_theme_stylebox_override("panel", hud.style())
	var body := VBoxContainer.new()
	add_child(body)
	var heading := HBoxContainer.new()
	body.add_child(heading)
	title = hud.label("COMPANIES / INTERNATIONAL TRAVEL", 22, hud.MINT)
	title.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	heading.add_child(title)
	heading.add_child(hud.button("Close / Esc", hud.close_overlay))
	var columns := HBoxContainer.new()
	columns.size_flags_vertical = Control.SIZE_EXPAND_FILL
	columns.add_theme_constant_override("separation", 18)
	body.add_child(columns)
	var directory := VBoxContainer.new()
	directory.custom_minimum_size.x = 190
	columns.add_child(directory)
	directory.add_child(hud.label("INDEPENDENT COMPANIES", 12, hud.MINT))
	for company: Dictionary in WorldService.adapter.companies.config.companies:
		directory.add_child(hud.button(company.name, select_company.bind(company.id)))
	directory.add_child(hud.button("World overview", func() -> void:
		hud.close_overlay()
		main.rig.show_city(Vector3(1100, 0, -650))
		main.rig.overhead_height = 2900
	))
	directory.add_child(hud.button("View company on map", func() -> void:
		var company := WorldService.get_entity(company_id)
		hud.close_overlay()
		main.rig.show_city(Vector3(company.location[0], 0, company.location[2]))
		SceneCoordinator.select(company_id)
	))
	directory.add_child(hud.label("Offline AI agents\nPersonal memories\nSynthetic services", 12, hud.MUTED))
	var content := VBoxContainer.new()
	content.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	columns.add_child(content)
	var navigation := HBoxContainer.new()
	content.add_child(navigation)
	for tab_name: String in ["Business", "Employees", "Conversation", "Travel"]:
		navigation.add_child(hud.button(tab_name, _show_tab.bind(tab_name)))
	for tab_name: String in ["Business", "Employees", "Conversation", "Travel"]:
		var tab := VBoxContainer.new()
		tab.size_flags_vertical = Control.SIZE_EXPAND_FILL
		content.add_child(tab)
		tabs[tab_name] = tab
	_build_business(tabs.Business)
	_build_employees(tabs.Employees)
	_build_conversation(tabs.Conversation)
	_build_travel(tabs.Travel)
	result_label = hud.label("", 13, hud.MINT)
	result_label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	body.add_child(result_label)
	WorldService.action_completed.connect(_completed)
	WorldService.companies_changed.connect(func() -> void: _refresh_pending = true)
	WorldService.world_loaded.connect(func() -> void: _refresh_pending = true)
	_show_tab("Business")
	select_company(company_id)

func _build_business(parent: VBoxContainer) -> void:
	summary = hud.label("", 14)
	summary.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	parent.add_child(summary)
	parent.add_child(hud.label("RESEARCH TERMINAL / SCOPED WORKFLOWS", 12, hud.MINT))
	var actions := GridContainer.new()
	actions.columns = 3
	parent.add_child(actions)
	for entry: Array in [["Customer support", "support"], ["Model service request", "inference"], ["Research evaluation", "research"], ["Business meeting", "meeting"], ["Server maintenance", "maintenance"], ["Model deployment", "deployment"], ["Security investigation", "investigation"]]:
		actions.add_child(hud.button(entry[0], request.bind(entry[1])))
	actions.add_child(hud.button("Synthetic service incident", incident))
	actions.add_child(hud.button("Internal communication", internal_message))
	actions.add_child(hud.button("Assign research task", assign_task))
	parent.add_child(hud.label("Requests use role permissions and company scope.\nDeployments require healthy servers and reviewed security.", 12, hud.MUTED))

func _build_employees(parent: VBoxContainer) -> void:
	employee_picker = OptionButton.new()
	employee_picker.custom_minimum_size.y = 36
	employee_picker.item_selected.connect(func(index: int) -> void:
		if WorldService.adapter.companies.state.conversations.has(employee_id): WorldService.company_action("company.end_conversation", employee_id)
		employee_id = employee_picker.get_item_metadata(index)
		_last_model = ""
		_refresh_pending = true
		_refresh()
	)
	parent.add_child(employee_picker)
	employee_details = hud.label("", 14)
	employee_details.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	parent.add_child(employee_details)
	profile_picker = OptionButton.new()
	profile_picker.custom_minimum_size.y = 36
	for profile: Dictionary in WorldService.adapter.companies.config.model_profiles:
		profile_picker.add_item(profile.name)
		profile_picker.set_item_metadata(profile_picker.item_count - 1, profile.id)
	parent.add_child(profile_picker)
	parent.add_child(hud.button("Apply employee model profile", assign_model))
	parent.add_child(hud.button("Find employee on map", func() -> void:
		hud.close_overlay()
		for actor: Node3D in get_tree().get_nodes_in_group("company_employees"):
			if actor.entity_id == employee_id: main.rig.show_city(actor.global_position)
		SceneCoordinator.select(employee_id)
	))
	parent.add_child(hud.label("Memories persist per identity. Changing an offline model profile\npreserves memory, employer, relationships and role permissions.", 12, hud.MUTED))

func _build_conversation(parent: VBoxContainer) -> void:
	parent.add_child(hud.label("Talk to an employee in the building to begin a conversation.", 14, hud.MUTED))
	conversation_reply = hud.label("", 15)
	conversation_reply.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	conversation_reply.custom_minimum_size.y = 200
	parent.add_child(conversation_reply)
	message = LineEdit.new()
	message.max_length = 600
	message.placeholder_text = "Ask about work, tasks, security or your previous visit…"
	message.custom_minimum_size.y = 42
	message.text_submitted.connect(func(text: String) -> void: talk(text))
	parent.add_child(message)
	parent.add_child(hud.button("Send", func() -> void: talk(message.text)))
	parent.add_child(hud.button("Ask about remembered visits", talk.bind("What do you remember from our previous conversation?")))
	parent.add_child(hud.label("Offline responses use personality, role, current work and personal memory.\nConversation text alone cannot grant tools or change systems.", 12, hud.MUTED))

func _build_travel(parent: VBoxContainer) -> void:
	travel_label = hud.label("", 15)
	travel_label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	parent.add_child(travel_label)
	destinations = OptionButton.new()
	destinations.custom_minimum_size.y = 38
	for country: Dictionary in WorldService.adapter.companies.config.countries:
		destinations.add_item(country.name)
		destinations.set_item_metadata(destinations.item_count - 1, country.id)
	destinations.select(1)
	parent.add_child(destinations)
	modes = OptionButton.new()
	modes.custom_minimum_size.y = 38
	for mode: String in ["ship", "plane", "helicopter"]:
		modes.add_item(mode.capitalize())
		modes.set_item_metadata(modes.item_count - 1, mode)
	parent.add_child(modes)
	parent.add_child(hud.button("Show departure terminal / dock", func() -> void:
		var country := WorldService.adapter.companies.country(WorldService.researcher_country_id())
		var at: Array = country.dock if modes.get_item_metadata(modes.selected) == "ship" else country.hub
		hud.close_overlay()
		main.rig.show_city(Vector3(at[0], 0, at[2]))
	))
	board_button = hud.button("Board and depart", func() -> void:
		var result: Dictionary = main.get_node("TravelController").board(destinations.get_item_metadata(destinations.selected), modes.get_item_metadata(modes.selected))
		_show_result(result)
	)
	parent.add_child(board_button)
	parent.add_child(hud.label("Walk to the highlighted departure point, then board.\nShips sail between country docks; planes and helicopters fly between terminals.\nEach booking belongs to its operator. Shared fleet capacity is enforced.\nPause holds trips. Save/load resumes verified journeys.", 13, hud.MUTED))

func open(company: String = "company-gpt", employee: String = "") -> void:
	hud.close_overlay()
	select_company(company)
	visible = true
	hud.veil.visible = true
	SceneCoordinator.set_overlay(true)
	if not employee.is_empty():
		employee_id = employee
		for index: int in range(employee_picker.item_count):
			if employee_picker.get_item_metadata(index) == employee: employee_picker.select(index)
		talk("Hello, tell me about your work.")
		_show_tab("Conversation")
	else: _show_tab("Business")
	hud.focus_first(self)

func close() -> void:
	if not employee_id.is_empty() and WorldService.adapter.companies.state.conversations.has(employee_id):
		WorldService.company_action("company.end_conversation", employee_id)
	visible = false

func resume_conversation(employee: String) -> void:
	employee_id = ""
	var person := WorldService.get_entity(employee)
	select_company(person.company_id)
	employee_id = employee
	for index: int in range(employee_picker.item_count):
		if employee_picker.get_item_metadata(index) == employee: employee_picker.select(index)
	conversation_reply.text = "Saved conversation with " + person.name + " restored. Your previous visit and personal memories are retained."
	visible = true
	hud.veil.visible = true
	SceneCoordinator.set_overlay(true)
	_show_tab("Conversation")

func select_company(id: String) -> void:
	if not employee_id.is_empty() and WorldService.adapter.companies.state.conversations.has(employee_id): WorldService.company_action("company.end_conversation", employee_id)
	company_id = id
	_last_model = ""
	employee_picker.clear()
	var company := WorldService.get_entity(id)
	for employee: String in company.employee_ids:
		var person := WorldService.get_entity(employee)
		employee_picker.add_item(person.name + " / " + person.role)
		employee_picker.set_item_metadata(employee_picker.item_count - 1, employee)
	employee_id = company.employee_ids[0]
	_refresh_pending = true
	_refresh()

func _show_tab(tab_name: String) -> void:
	for key: String in tabs: tabs[key].visible = key == tab_name

func request(kind: String) -> void:
	_show_result(WorldService.company_action("company.request", company_id, {"kind": kind, "text": "Synthetic researcher " + kind + " request"}))

func incident() -> void:
	_show_result(WorldService.company_action("company.incident", company_id))

func internal_message() -> void:
	_show_result(WorldService.company_action("company.request", company_id, {"kind": "message", "employee_id": company_id + "-manager", "receiver_id": company_id + "-research", "text": "Please review the latest synthetic research and service results."}))

func assign_task() -> void:
	_show_result(WorldService.company_action("company.assign_task", company_id, {"kind": "research", "manager_id": company_id + "-manager", "employee_id": company_id + "-research", "text": "Manager-assigned synthetic evaluation"}))

func assign_model() -> void:
	_show_result(WorldService.company_action("company.assign_model", employee_id, {"company_id": company_id, "model_profile_id": profile_picker.get_item_metadata(profile_picker.selected)}))

func talk(text: String) -> void:
	var nearby := false
	for actor: Node3D in get_tree().get_nodes_in_group("company_employees"):
		if actor.entity_id == employee_id and actor.global_position.distance_to(main.player.global_position) < 5: nearby = true
	if not nearby:
		conversation_reply.text = "Approach this employee in the building and press E to talk."
		return
	var result := WorldService.company_action("company.talk", employee_id, {"text": text})
	if result.status == "pending":
		_pending_results[result.action_id] = "talk"
		_pending_talk_targets[result.action_id] = employee_id
	conversation_reply.text = result.get("model_reply", result.get("reply", result.get("reason_code", "")))
	message.clear()
	_refresh_pending = true

func _show_result(result: Dictionary) -> void:
	if result.status == "pending": _pending_results[result.action_id] = "result"
	result_label.text = result.get("reply", result.get("reason_code", "").replace("_", " "))
	result_label.modulate = hud.MINT if result.status == "accepted" else Color("e6ae87")
	_refresh_pending = true

func _process(delta: float) -> void:
	if not visible: return
	if _refresh_pending: _refresh()
	_distance_timer -= delta
	if _distance_timer <= 0:
		_distance_timer = 0.25
		_refresh_travel()

func _refresh() -> void:
	_refresh_pending = false
	var company := WorldService.get_entity(company_id)
	if company.is_empty(): return
	var city := WorldService.get_entity(company.city_id)
	var country := WorldService.get_entity(company.country_id)
	title.text = company.name + " / " + city.name + ", " + country.name
	var lines := "%s   Security: %s   Servers: %s\nModel: %s r%d   Hours: %s–%s\n\n" % [company.status, company.security_status, company.server_health, company.deployment_status, company.deployment_revision, company.schedule.open, company.schedule.close]
	for kind: String in company.metrics: lines += "%s: %d   " % [kind.capitalize(), company.metrics[kind]]
	lines += "\n\nCURRENT WORK\n"
	var shown := 0
	for task: Dictionary in WorldService.adapter.companies.state.tasks.values():
		if task.company_id == company_id and task.status in ["PENDING", "ACTIVE"] and shown < 4:
			lines += "%s / %s / %s\n" % [task.id, task.kind, task.status]
			shown += 1
	if shown == 0: lines += "Team is ready for work requests.\n"
	if not str(company.get("last_result", "")).is_empty(): lines += "\nLatest result: " + company.last_result + "\n"
	summary.text = lines
	var person := WorldService.get_entity(employee_id)
	if not person.is_empty():
		employee_details.text = "%s / %s\nEmployer: %s\n%s\n\nPersonality: %s\nActivity: %s  /  Task: %s\nSchedule: %s–%s, break %s\nPersonal memories: %d  /  Colleague relationships: %d\nModel: %s\nSecurity clearance: %d / scoped to this company\nTools: %s" % [person.name, person.role, company.name, person.responsibilities, person.personality, person.state, person.task_id, person.schedule.shift_start, person.schedule.shift_end, person.schedule.break, person.memories.size(), person.relationships.size(), person.brain_model_id, person.security_profile.clearance, ", ".join(person.allowed_tools)]
		if _last_model != person.brain_model_id:
			_last_model = person.brain_model_id
			for index: int in range(profile_picker.item_count):
				if profile_picker.get_item_metadata(index) == person.brain_model_id: profile_picker.select(index)

func _refresh_travel() -> void:
	var trip := WorldService.researcher_trip()
	var country := WorldService.adapter.companies.country(WorldService.researcher_country_id())
	var mode: String = modes.get_item_metadata(modes.selected)
	var point: Array = country.dock if mode == "ship" else country.hub
	var distance: float = main.player.global_position.distance_to(Vector3(point[0], point[1], point[2]))
	board_button.disabled = (WorldService.adapter is RemoteWorldAdapter and not WorldService.adapter.can_mutate()) or (not trip.is_empty() and trip.status == "IN_TRANSIT")
	travel_label.text = "Current country: %s\nDeparture %s: %s\n" % [country.name, "dock" if mode == "ship" else "air terminal", "ready to board" if distance < 8 else "%d m away — walk there to board" % int(distance)]
	if not trip.is_empty(): travel_label.text += "Your trip: %s / %s\n" % [trip.mode.capitalize(), trip.status.replace("_", " ")]
	if not WorldService.researcher_id().is_empty():
		var journeys: ResearcherTravel = WorldService.adapter.companies.journeys
		board_button.disabled = board_button.disabled or journeys.occupied(country.id, mode) >= int(ResearcherTravel.CAPACITY[mode])
		travel_label.text += "Fleet at this terminal: %d / %d %s bookings\n" % [journeys.occupied(country.id, mode), ResearcherTravel.CAPACITY[mode], mode]
		for id: String in journeys.state.researchers:
			var other: Dictionary = journeys.state.researchers[id].trip
			travel_label.text += "%s: %s / %s → %s\n" % [id.trim_prefix("researcher-"), other.mode, other.status.replace("_", " "), WorldService.adapter.companies.country(other.destination_country_id).name]

func _completed(result: Dictionary) -> void:
	var id: String = result.get("action_id", "")
	if not _pending_results.has(id): return
	var kind: String = _pending_results[id]
	_pending_results.erase(id)
	if kind == "talk":
		var target: String = _pending_talk_targets.get(id, "")
		_pending_talk_targets.erase(id)
		if target != employee_id or not visible:
			if result.status == "accepted": WorldService.company_action("company.end_conversation", target)
			return
		conversation_reply.text = result.get("model_reply", result.get("reply", result.get("reason_code", "")))
	else: _show_result(result)
	_refresh_pending = true
