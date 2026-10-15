class_name TeamObjectiveControls
extends VBoxContainer

var hud: DistrictHUD
var title: Label
var exercises: OptionButton
var objectives: OptionButton
var recipient: OptionButton
var detail: Label
var message: Label
var track: Button
var recover: Button
var complete: Button
var cancel: Button
var handover: Button
var claim: Button
var pending: Dictionary = {}
var _adapter_id := 0

func _ready() -> void:
	add_theme_constant_override("separation", 8)
	title = hud.label("TEAM OBJECTIVES / regional recovery", 16, hud.MINT)
	add_child(title)
	var row := HBoxContainer.new()
	add_child(row)
	exercises = _picker(row)
	track = hud.button("Track my exercise", func() -> void: _send("create", {"run_id": _selected(exercises)}))
	row.add_child(track)
	objectives = _picker(self)
	objectives.item_selected.connect(func(_index: int) -> void: refresh())
	detail = hud.label("", 14)
	detail.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	add_child(detail)
	row = HBoxContainer.new()
	add_child(row)
	recover = hud.button("Restore source", _recover)
	row.add_child(recover)
	complete = hud.button("Complete objective", func() -> void: _send("complete", {"objective_id": _selected(objectives)}))
	row.add_child(complete)
	cancel = hud.button("Cancel objective", func() -> void: _send("cancel", {"objective_id": _selected(objectives)}))
	row.add_child(cancel)
	row = HBoxContainer.new()
	add_child(row)
	recipient = _picker(row)
	handover = hud.button("Hand over", func() -> void: _send("transfer", {"objective_id": _selected(objectives), "owner_id": _selected(recipient)}))
	row.add_child(handover)
	claim = hud.button("Claim vacated objective", func() -> void: _send("claim", {"objective_id": _selected(objectives)}))
	row.add_child(claim)
	message = hud.label("", 13, hud.MINT)
	message.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	add_child(message)
	WorldService.action_completed.connect(func(result: Dictionary) -> void:
		if pending.has(result.get("action_id", "")):
			pending.erase(result.action_id)
			message.text = result.reason_code.replace("_", " ")
			refresh()
	)
	refresh()

func _picker(parent: Node) -> OptionButton:
	var picker := OptionButton.new()
	picker.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	picker.fit_to_longest_item = false
	parent.add_child(picker)
	return picker

func _selected(picker: OptionButton) -> String:
	return str(picker.get_item_metadata(picker.selected)) if picker.selected >= 0 else ""

func _fill(picker: OptionButton, rows: Array) -> void:
	var selected: String = _selected(picker)
	picker.clear()
	for row: Dictionary in rows:
		picker.add_item(row.label)
		picker.set_item_metadata(picker.item_count - 1, row.id)
		if selected == row.id: picker.select(picker.item_count - 1)
	picker.disabled = rows.is_empty()

func _item() -> Dictionary:
	if not WorldService.adapter is RemoteWorldAdapter: return {}
	for item: Dictionary in WorldService.adapter.collaboration.get("coordination", {}).get("objectives", []):
		if item.id == _selected(objectives): return item
	return {}

func refresh() -> void:
	var remote: RemoteWorldAdapter = WorldService.adapter if WorldService.adapter is RemoteWorldAdapter else null
	var adapter_id: int = remote.get_instance_id() if remote != null else 0
	if adapter_id != _adapter_id or (remote != null and not remote.connected): pending.clear()
	_adapter_id = adapter_id
	var data: Dictionary = remote.collaboration if remote != null else {}
	var board: Dictionary = data.get("coordination", {})
	var enabled: bool = remote != null and remote.can_mutate() and not board.is_empty() and pending.is_empty()
	var own: String = remote.researcher_session.researcher_id if remote != null else ""
	var tracked: Array = []
	var choices: Array = []
	for item: Dictionary in board.get("objectives", []):
		tracked.append(item.run_id)
		choices.append({"id": item.id, "label": "%s / %s / %s" % [item.id, item.region_id.trim_prefix("region-").capitalize(), item.status]})
	_fill(objectives, choices)
	choices = []
	if remote != null:
		for run: Dictionary in remote.world.regional_state.runs.values():
			if run.id in tracked: continue
			for event: Dictionary in remote.events:
				if event.event_id == run.root_event_id and event.get("source_action_id", "").begins_with(own + ":"):
					choices.append({"id": run.id, "label": "%s / %s" % [run.id, run.region_id.trim_prefix("region-").capitalize()]})
	_fill(exercises, choices)
	track.disabled = not enabled or exercises.item_count == 0 or tracked.size() >= 16
	var item: Dictionary = _item()
	var operators: Array = []
	choices = []
	var owner_name: String = item.get("owner_id", "")
	for person: Dictionary in data.get("researchers", []):
		if person.researcher_id == item.get("owner_id"): owner_name = person.display_name
		if person.role == "operator":
			operators.append(person.researcher_id)
			if person.researcher_id != item.get("owner_id"): choices.append({"id": person.researcher_id, "label": person.display_name})
	_fill(recipient, choices)
	var owned: bool = enabled and not item.is_empty() and item.owner_id == own and item.status == "OPEN"
	recover.disabled = not owned or item.get("phase") != "ACTIVE"
	complete.disabled = not owned or item.get("phase") != "RESOLVED"
	cancel.disabled = not owned
	handover.disabled = not owned or recipient.item_count == 0
	claim.disabled = not enabled or item.is_empty() or item.status != "OPEN" or item.owner_id in operators
	if board.is_empty(): detail.text = "Connect to a shared backend to coordinate team objectives. Offline play remains available."
	elif item.is_empty(): detail.text = "Start a regional exercise in K, then track its recovery here. The starter owns the objective until it is handed over."
	else:
		detail.text = "Owner: %s / Exercise: %s / %s\nEvidence: %s%s" % [owner_name, item.run_id, item.phase, item.root_event_id, " / closure " + item.closure_event_id if not item.closure_event_id.is_empty() else " / waiting for confirmed closure"]
		if remote != null and not remote.connected: detail.text += "\nDisconnected / confirmed cache is read-only."

func _send(operation: String, fields: Dictionary) -> void:
	var result: Dictionary = WorldService.coordination_action(operation, fields)
	if result.status == "pending": pending[result.action_id] = true
	message.text = "Waiting for backend confirmation" if result.status == "pending" else result.reason_code.replace("_", " ")
	refresh()

func _recover() -> void:
	var item: Dictionary = _item()
	if item.is_empty(): return
	var result: Dictionary = WorldService.company_action("regional.recover", item.region_id)
	if result.status == "pending": pending[result.action_id] = true
	message.text = "Waiting for confirmed source restoration" if result.status == "pending" else result.reason_code.replace("_", " ")
	refresh()
