extends Node

var _confirmed: Dictionary = {}
var _request_id := ""

func _ready() -> void:
	call_deferred("_run")

func _fail(message: String) -> void:
	push_error(message)
	get_tree().quit(1)

func _run() -> void:
	if not WorldService.adapter is RemoteWorldAdapter: WorldService.use_backend()
	var deadline: int = Time.get_ticks_msec() + 15000
	while not WorldService.adapter.connected and Time.get_ticks_msec() < deadline:
		await get_tree().create_timer(0.05).timeout
	if not WorldService.adapter.connected:
		_fail("Backend connection failed: " + WorldService.connection_status)
		return
	if WorldService.adapter.world.get("world_id") != "district-zero" or WorldService.authority_mode != "remote":
		_fail("Backend returned an incompatible world.")
		return
	WorldService.action_completed.connect(func(result: Dictionary) -> void:
		if result.get("action_id", "") == _request_id: _confirmed = result
	)
	var queued: Dictionary = WorldService.adapter.request("snapshot", {})
	if queued.status != "pending":
		_fail("Backend could not queue a snapshot request.")
		return
	_request_id = queued.request_id
	deadline = Time.get_ticks_msec() + 10000
	while _confirmed.is_empty() and Time.get_ticks_msec() < deadline:
		await get_tree().create_timer(0.05).timeout
	if _confirmed.get("status") != "accepted":
		_fail("Backend did not confirm the read-only WebSocket probe.")
		return
	print("BACKEND_CONNECTION: authenticated live WebSocket and authoritative snapshot confirmed")
	get_tree().quit(0)
