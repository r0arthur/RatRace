extends Node

signal presentation_restored(presentation: Dictionary)
var _pending_restore := ""
var _pending_presentation: Dictionary = {}

func _ready() -> void:
	WorldService.action_completed.connect(func(result: Dictionary) -> void:
		if result.get("action_id", "") != _pending_restore: return
		_pending_restore = ""
		if result.status == "accepted":
			presentation_restored.emit(_pending_presentation)
			WorldService.notification.emit("Snapshot restored by the backend.")
		_pending_presentation = {}
	)

const SAVE_PATH := "user://district_zero.json"
const Seed = preload("res://scripts/data/world_seed.gd")

func save_world(presentation: Dictionary) -> bool:
	var saved: Dictionary = WorldService.snapshot()
	if WorldService.adapter is RemoteWorldAdapter and not WorldService.adapter.connected:
		WorldService.notification.emit("Connect to the backend before saving its world.")
		return false
	saved["paused"] = WorldService.paused
	saved["presentation"] = presentation
	var file := FileAccess.open(SAVE_PATH + ".tmp", FileAccess.WRITE)
	if file == null:
		WorldService.notification.emit("Save failed: cannot write user storage.")
		return false
	file.store_string(JSON.stringify(saved, "\t"))
	file.close()
	var error: Error = DirAccess.rename_absolute(ProjectSettings.globalize_path(SAVE_PATH + ".tmp"), ProjectSettings.globalize_path(SAVE_PATH))
	if error != OK:
		WorldService.notification.emit("Save failed: %s." % error_string(error))
		return false
	WorldService.notification.emit("Snapshot saved to local user storage.")
	return true

func load_world() -> Dictionary:
	if not _pending_restore.is_empty():
		WorldService.notification.emit("Waiting for the current backend restore.")
		return {"ok": false, "pending": true}
	var saved: Dictionary = Seed.read_json(SAVE_PATH)
	if saved.is_empty():
		WorldService.notification.emit("No readable local snapshot yet. Save one with F5.")
		return {"ok": false}
	var presentation: Dictionary = saved.get("presentation", {}) if saved.get("presentation", {}) is Dictionary else {}
	if WorldService.adapter is RemoteWorldAdapter:
		var result: Dictionary = WorldService.adapter.request("restore", {"snapshot": saved})
		if result.status == "pending":
			_pending_restore = result.request_id
			_pending_presentation = presentation
		WorldService.notification.emit(result.get("reply", result.reason_code))
		return {"ok": false, "pending": result.status == "pending"}
	if not WorldService.restore(saved):
		return {"ok": false}
	WorldService.notification.emit("Snapshot restored.")
	return {"ok": true, "presentation": presentation}
