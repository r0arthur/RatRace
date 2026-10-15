extends Node

signal mode_changed
signal selection_changed(entity_id: String)
signal overlay_changed

enum Mode { IMMERSIVE, OVERHEAD }
var mode: Mode = Mode.IMMERSIVE
var selected_entity_id := ""
var overlay_open := false
var transitioning := false
var reduce_motion := false
var mouse_sensitivity := 0.003

func toggle_mode() -> void:
	if overlay_open or transitioning:
		return
	mode = Mode.OVERHEAD if mode == Mode.IMMERSIVE else Mode.IMMERSIVE
	mode_changed.emit()
	update_mouse()

func select(entity_id: String) -> void:
	selected_entity_id = entity_id
	selection_changed.emit(entity_id)

func set_overlay(value: bool) -> void:
	overlay_open = value
	overlay_changed.emit()
	update_mouse()

func update_mouse() -> void:
	if DisplayServer.get_name() == "headless":
		return
	Input.mouse_mode = Input.MOUSE_MODE_VISIBLE if overlay_open or mode == Mode.OVERHEAD else Input.MOUSE_MODE_CAPTURED

func movement_allowed() -> bool:
	return mode == Mode.IMMERSIVE and not overlay_open and not transitioning and (Input.mouse_mode == Input.MOUSE_MODE_CAPTURED or DisplayServer.get_name() == "headless")
