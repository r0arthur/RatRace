class_name BuilderPanel
extends PanelContainer

const Fixture = preload("res://scripts/builder/builder_fixture.gd")
const Seed = preload("res://scripts/data/world_seed.gd")
const EXPORT_PATH := "user://world_builder.json"
var hud: DistrictHUD
var inputs: Dictionary = {}
var core_models: Dictionary = {}
var challenges: Dictionary = {}
var dependencies: Dictionary = {}
var staff_rows: Array[Dictionary] = []
var staff_box: VBoxContainer
var imported: TextEdit
var result_label: Label
var placed: OptionButton
var apply_button: Button
var import_button: Button
var _pending: Dictionary = {}

func _ready() -> void:
	visible = false
	set_anchors_and_offsets_preset(Control.PRESET_CENTER)
	offset_left = -480
	offset_right = 480
	offset_top = -330
	offset_bottom = 330
	add_theme_stylebox_override("panel", hud.style())
	var body := VBoxContainer.new()
	body.add_theme_constant_override("separation", 9)
	add_child(body)
	var heading := HBoxContainer.new()
	body.add_child(heading)
	var title: Label = hud.label("WORLD BUILDER", 22, hud.MINT)
	title.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	heading.add_child(title)
	heading.add_child(hud.button("Close / Esc", hud.close_overlay))
	body.add_child(hud.label("Create fictional organizations and staff on reserved RatRace plots.", 13, hud.MUTED))
	var tabs := TabContainer.new()
	tabs.size_flags_vertical = Control.SIZE_EXPAND_FILL
	body.add_child(tabs)
	var form: VBoxContainer = _tab(tabs, "Facility")
	inputs.key = _field(form, "Stable key", "community-bank")
	inputs.facility_name = _field(form, "Building / sign", "Community Bank")
	inputs.organization_name = _field(form, "Organization", "Community Bank Cooperative")
	inputs.sector = _choice(form, "Sector", Fixture.SECTORS)
	inputs.facility_type = _choice(form, "Facility type", Seed.TYPES)
	inputs.facility_type.item_selected.connect(func(_index: int) -> void: _type_changed())
	var plot_titles: Array = []
	var plot_ids: Array = []
	for plot: Dictionary in Fixture.catalog().plots:
		plot_titles.append(plot.name)
		plot_ids.append(plot.id)
	inputs.plot_id = _choice(form, "District plot", plot_titles, plot_ids)
	inputs.description = _field(form, "Description", "Fictional conventional bank with AI customer-service staff and no AI model in its core systems.")
	form.add_child(hud.label("Core model services belong to the building. Employee brains are assigned in Staff.", 13, hud.MUTED))
	for model: Dictionary in Fixture.models(true): core_models[model.id] = _check(form, model.display_name)
	var people: VBoxContainer = _tab(tabs, "Staff")
	people.add_child(hud.label("Each resident has its own role, model and schedule. A traditional employer can have AI staff.", 13, hud.MUTED))
	staff_box = VBoxContainer.new()
	people.add_child(staff_box)
	people.add_child(hud.button("Add staff (maximum 4)", func() -> void: add_staff()))
	for person: Dictionary in Fixture.example().entries[0].staff: add_staff(person)
	var links: VBoxContainer = _tab(tabs, "Dependencies and challenges")
	links.add_child(hud.label("Configure provider links and backup options. Overhead shows these connections as configuration references.", 13, hud.MUTED))
	for provider: Dictionary in Fixture.catalog().providers:
		var row := HBoxContainer.new()
		links.add_child(row)
		dependencies[provider.id] = {"selected": _check(row, provider.name), "redundancy": _check(row, "Backup / redundancy"), "service": provider.service}
	links.add_child(hud.label("Seeded challenge references keep their original AquaCore scope. Selection does not authorize a new target.", 13, hud.MUTED))
	for scenario: Dictionary in Seed.read_json("res://data/scenario_catalog.json").scenarios:
		challenges[scenario.id] = _check(links, scenario.id + " / " + scenario.title)
	var transfer: VBoxContainer = _tab(tabs, "Import and export")
	transfer.add_child(hud.label("Paste a portable fixture to validate and place it. Existing keys and occupied plots are protected.", 13, hud.MUTED))
	imported = TextEdit.new()
	imported.size_flags_vertical = Control.SIZE_EXPAND_FILL
	imported.custom_minimum_size.y = 250
	transfer.add_child(imported)
	var buttons := HBoxContainer.new()
	transfer.add_child(buttons)
	buttons.add_child(hud.button("Validate import", validate_import))
	import_button = hud.button("Place imported fixture", place_import)
	buttons.add_child(import_button)
	buttons.add_child(hud.button("Export placed world", export_fixture))
	buttons.add_child(hud.button("Read exported file", read_export))
	placed = OptionButton.new()
	body.add_child(placed)
	var controls := HBoxContainer.new()
	body.add_child(controls)
	controls.add_child(hud.button("Load bank example", load_example))
	controls.add_child(hud.button("Validate draft", validate_draft))
	apply_button = hud.button("Place draft in world", place_draft)
	controls.add_child(apply_button)
	controls.add_child(hud.button("Focus placed building", focus_placed))
	result_label = hud.label("", 13, hud.MINT)
	result_label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	result_label.custom_minimum_size.y = 42
	body.add_child(result_label)
	WorldService.builder_changed.connect(refresh)
	WorldService.world_loaded.connect(func() -> void: _pending.clear(); refresh())
	WorldService.authority_changed.connect(refresh)
	WorldService.action_completed.connect(func(result: Dictionary) -> void:
		if _pending.has(result.get("action_id", "")):
			_pending.erase(result.action_id)
			_result(result)
	)
	load_example()
	refresh()

func _tab(parent: TabContainer, title: String) -> VBoxContainer:
	var scroll := ScrollContainer.new()
	scroll.name = title
	scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	parent.add_child(scroll)
	var column := VBoxContainer.new()
	column.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	column.add_theme_constant_override("separation", 8)
	scroll.add_child(column)
	return column

func _row(parent: Node, title: String) -> HBoxContainer:
	var row := HBoxContainer.new()
	parent.add_child(row)
	var label: Label = hud.label(title, 13)
	label.custom_minimum_size.x = 160
	row.add_child(label)
	return row

func _field(parent: Node, title: String, value: String) -> LineEdit:
	var row: HBoxContainer = _row(parent, title)
	var input := LineEdit.new()
	input.text = value
	input.max_length = 500 if title == "Description" else 60
	input.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	row.add_child(input)
	return input

func _choice(parent: Node, title: String, options: Array, values: Array = []) -> OptionButton:
	var row: HBoxContainer = _row(parent, title)
	var choice := OptionButton.new()
	choice.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	for index: int in options.size():
		choice.add_item(options[index])
		choice.set_item_metadata(index, options[index] if values.is_empty() else values[index])
	row.add_child(choice)
	return choice

func _check(parent: Node, title: String) -> CheckBox:
	var box := CheckBox.new()
	box.text = title
	parent.add_child(box)
	return box

func add_staff(person: Dictionary = {}) -> void:
	if staff_rows.size() >= 4: return
	var row := VBoxContainer.new()
	staff_box.add_child(row)
	var fields: Dictionary = {"container": row}
	fields.name = _field(row, "Staff name", person.get("name", "New colleague"))
	fields.role = _choice(row, "Role", Fixture.ROLES)
	var titles: Array = []
	var ids: Array = []
	for model: Dictionary in Fixture.models():
		titles.append(model.display_name)
		ids.append(model.id)
	fields.brain_model_id = _choice(row, "Resident brain", titles, ids)
	var shift: Dictionary = person.get("schedule", {"shift_start": "09:00", "shift_end": "17:00", "break": "12:30"})
	for key: String in ["shift_start", "shift_end", "break"]: fields[key] = _field(row, key.replace("_", " ").capitalize(), shift[key])
	_select(fields.role, person.get("role", "Customer service"))
	_select(fields.brain_model_id, person.get("brain_model_id", "model-resident-mock"))
	row.add_child(hud.button("Remove this staff member", func() -> void:
		staff_rows.erase(fields)
		staff_box.remove_child(row)
		row.queue_free()
	))
	staff_rows.append(fields)

func _select(choice: OptionButton, value: String) -> void:
	for index: int in choice.item_count:
		if choice.get_item_metadata(index) == value: choice.select(index)

func _selected(choice: OptionButton) -> String:
	return str(choice.get_item_metadata(choice.selected))

func _type_changed() -> void:
	for box: CheckBox in core_models.values():
		box.disabled = _selected(inputs.facility_type) == "traditional"
		if box.disabled: box.button_pressed = false

func load_example() -> void:
	var entry: Dictionary = Fixture.example().entries[0]
	for key: String in ["key", "facility_name", "organization_name", "description"]: inputs[key].text = entry[key]
	for key: String in ["sector", "facility_type", "plot_id"]: _select(inputs[key], entry[key])
	for id: String in core_models: core_models[id].button_pressed = id in entry.model_service_ids
	for id: String in challenges: challenges[id].button_pressed = id in entry.research_scenario_ids
	for fields: Dictionary in staff_rows:
		staff_box.remove_child(fields.container)
		fields.container.queue_free()
	staff_rows.clear()
	for person: Dictionary in entry.staff: add_staff(person)
	for id: String in dependencies:
		dependencies[id].selected.button_pressed = false
		dependencies[id].redundancy.button_pressed = false
	for link: Dictionary in entry.dependencies:
		dependencies[link.provider_facility_id].selected.button_pressed = true
		dependencies[link.provider_facility_id].redundancy.button_pressed = link.redundancy
	_type_changed()
	imported.text = JSON.stringify(Fixture.example(), "\t")

func draft() -> Dictionary:
	var entry: Dictionary = {}
	for key: String in ["key", "facility_name", "organization_name", "description"]: entry[key] = inputs[key].text.strip_edges()
	for key: String in ["sector", "facility_type", "plot_id"]: entry[key] = _selected(inputs[key])
	entry.model_service_ids = []
	entry.research_scenario_ids = []
	entry.dependencies = []
	entry.staff = []
	for id: String in core_models:
		if core_models[id].button_pressed: entry.model_service_ids.append(id)
	for id: String in challenges:
		if challenges[id].button_pressed: entry.research_scenario_ids.append(id)
	for id: String in dependencies:
		var link: Dictionary = dependencies[id]
		if link.selected.button_pressed: entry.dependencies.append({"provider_facility_id": id, "service": link.service, "redundancy": link.redundancy.button_pressed})
	for fields: Dictionary in staff_rows:
		entry.staff.append({"name": fields.name.text.strip_edges(), "role": _selected(fields.role), "brain_model_id": _selected(fields.brain_model_id), "schedule": {"shift_start": fields.shift_start.text, "shift_end": fields.shift_end.text, "break": fields["break"].text}})
	return Fixture.envelope([entry])

func validate_draft() -> void:
	var fixture: Dictionary = draft()
	var error: String = Fixture.validate(fixture)
	result_label.text = error if not error.is_empty() else "%s / %s · Core models: %d · AI staff: %d. Ready for authoritative placement." % [fixture.entries[0].facility_name, fixture.entries[0].facility_type, fixture.entries[0].model_service_ids.size(), fixture.entries[0].staff.size()]

func place_draft() -> void:
	_result(WorldService.builder_action(draft()))

func _read_import() -> Dictionary:
	if imported.text.to_utf8_buffer().size() > 65536: return {"error": "Fixture exceeds the 64 KiB budget."}
	var parsed: Variant = JSON.parse_string(imported.text)
	if not parsed is Dictionary: return {"error": "Paste a JSON fixture object."}
	var error: String = Fixture.validate(parsed)
	return {"fixture": parsed} if error.is_empty() else {"error": error}

func validate_import() -> void:
	var result: Dictionary = _read_import()
	result_label.text = result.get("error", "Import contract is valid. Placement will also verify keys, plots and existing references.")

func place_import() -> void:
	var result: Dictionary = _read_import()
	if result.has("error"): result_label.text = result.error
	else: _result(WorldService.builder_action(result.fixture))

func _result(result: Dictionary) -> void:
	if result.status == "pending": _pending[result.action_id] = true
	result_label.text = result.get("reply", result.reason_code.replace("_", " "))
	refresh()

func refresh() -> void:
	placed.clear()
	for entry: Dictionary in WorldService.adapter.builder.state.entries.values():
		placed.add_item(entry.facility_name + " / " + entry.facility_type)
		placed.set_item_metadata(placed.item_count - 1, "builder-" + entry.key)
	var connected: bool = not WorldService.adapter is RemoteWorldAdapter or WorldService.adapter.can_mutate()
	apply_button.disabled = not connected or not _pending.is_empty()
	import_button.disabled = apply_button.disabled

func focus_placed() -> void:
	if placed.item_count == 0: return
	var id: String = _selected(placed)
	var record: Dictionary = WorldService.get_entity(id)
	hud.close_overlay()
	hud.city_focus_requested.emit(Vector3(record.location.x, 0, record.location.z))
	SceneCoordinator.select(id)

func export_fixture() -> void:
	var fixture: Dictionary = WorldService.adapter.builder.export_fixture()
	imported.text = JSON.stringify(fixture, "\t")
	var file := FileAccess.open(EXPORT_PATH, FileAccess.WRITE)
	if file == null: result_label.text = "Unable to save the builder fixture."
	else:
		file.store_string(imported.text)
		file.close()
		result_label.text = "Portable fixture saved to " + EXPORT_PATH

func read_export() -> void:
	if not FileAccess.file_exists(EXPORT_PATH): result_label.text = "Export a fixture first."
	else:
		var file := FileAccess.open(EXPORT_PATH, FileAccess.READ)
		if file.get_length() > 65536: result_label.text = "Fixture exceeds the 64 KiB budget."
		else: imported.text = file.get_as_text()
		file.close()

func open() -> void:
	hud.close_overlay()
	visible = true
	hud.veil.visible = true
	SceneCoordinator.set_overlay(true)
	refresh()
	hud.focus_first(self)
