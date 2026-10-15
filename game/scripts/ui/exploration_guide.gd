class_name ExplorationGuide
extends PanelContainer

var inspected_facility := false
var visited_control_center := false
var steps: Label
var hint: Label

func _ready() -> void:
	var content := VBoxContainer.new()
	content.add_theme_constant_override("separation", 12)
	add_child(content)
	var title := Label.new()
	title.text = "YOUR FIRST VISIT"
	title.add_theme_font_size_override("font_size", 12)
	title.add_theme_color_override("font_color", Color("66dbc0"))
	content.add_child(title)
	steps = Label.new()
	steps.add_theme_font_size_override("font_size", 14)
	steps.add_theme_color_override("font_color", Color("e4edea"))
	content.add_child(steps)
	hint = Label.new()
	hint.custom_minimum_size.x = 230
	hint.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	hint.add_theme_font_size_override("font_size", 13)
	hint.add_theme_color_override("font_color", Color("9bb0b6"))
	content.add_child(hint)
	SceneCoordinator.selection_changed.connect(_on_selection)
	SceneCoordinator.mode_changed.connect(_on_mode_changed)
	SceneCoordinator.overlay_changed.connect(refresh)
	WorldService.event_created.connect(func(_event: Dictionary) -> void: refresh())
	WorldService.world_loaded.connect(reset)
	refresh()

func _on_selection(entity_id: String) -> void:
	if WorldService.get_entity(entity_id).has("facility_type"):
		inspected_facility = true
	refresh()

func _on_mode_changed() -> void:
	if SceneCoordinator.mode == SceneCoordinator.Mode.OVERHEAD:
		visited_control_center = true
	refresh()

func refresh() -> void:
	var talked := false
	for event: Dictionary in WorldService.adapter.events:
		if event.event_type == "conversation.started":
			talked = true
			break
	steps.text = "%s  Inspect a building\n%s  Talk to a resident\n%s  Try the overhead view" % [
		"✓" if inspected_facility else "○",
		"✓" if talked else "○",
		"✓" if visited_control_center else "○"
	]
	if not inspected_facility:
		hint.text = "WASD to walk. Approach an entrance and press E. Q also selects a building."
	elif not talked:
		hint.text = "Find a resident beside the buildings. Move close and press E to talk."
	elif not visited_control_center:
		hint.text = "Press Tab to see the whole district. Click a building to inspect it."
	else:
		hint.text = "First visit complete. L opens your event timeline. R restores the district to its seed."
	visible = SceneCoordinator.mode == SceneCoordinator.Mode.IMMERSIVE and not SceneCoordinator.overlay_open

func reset() -> void:
	inspected_facility = false
	visited_control_center = SceneCoordinator.mode == SceneCoordinator.Mode.OVERHEAD
	refresh()
