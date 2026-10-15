extends Node3D

const Geography = preload("res://scripts/companies/international_layout.gd")
const Vehicle = preload("res://scripts/companies/travel_vehicle.gd")
var vehicle: Node3D
var parked: Array[Node3D] = []
var _trip_id := ""
var _placed_arrival := ""
var _path := PackedVector3Array()
var _riding := false
var _pending_board := ""
@onready var main: Node3D = get_parent()

func _ready() -> void:
	for country: Dictionary in Geography.configuration().countries:
		for mode: String in ["ship", "plane", "helicopter"]:
			var craft := Vehicle.new()
			craft.mode = mode
			var at := Geography.vector(country.dock if mode == "ship" else country.hub)
			if mode == "ship": at += Vector3(9, 0, 0)
			if mode == "helicopter": at += Vector3(0, 0, 9)
			craft.position = at
			craft.set_meta("country_id", country.id)
			add_child(craft)
			parked.append(craft)
	WorldService.world_loaded.connect(_loaded)
	WorldService.action_completed.connect(func(result: Dictionary) -> void:
		if result.get("action_id", "") == _pending_board:
			_pending_board = ""
			_board_result(result)
	)
	call_deferred("_loaded")

func board(destination: String, mode: String) -> Dictionary:
	var at: Vector3 = main.player.global_position
	var result := WorldService.company_action("travel.depart", destination, {"destination_country_id": destination, "mode": mode, "position": [at.x, at.y, at.z]})
	if result.status == "pending": _pending_board = result.action_id
	_board_result(result)
	return result

func _board_result(result: Dictionary) -> void:
	if result.status == "accepted":
		main.hud.close_overlay()
		if SceneCoordinator.mode == SceneCoordinator.Mode.OVERHEAD: SceneCoordinator.toggle_mode()
		_sync_trip()
	main.hud.show_notice(result.get("reply", result.get("reason_code", "")))

func _loaded() -> void:
	_placed_arrival = ""
	_trip_id = ""
	_riding = false
	main.player.set_physics_process(true)
	main.player.controls_locked = false
	if is_instance_valid(vehicle): vehicle.queue_free()
	vehicle = null
	for craft: Node3D in parked: craft.visible = true
	call_deferred("_sync_trip")

func _sync_trip() -> void:
	var trip: Dictionary = WorldService.researcher_trip()
	if trip.is_empty() or trip.status != "IN_TRANSIT" or not _owns_trip(trip): return
	if _trip_id != trip.id:
		_trip_id = trip.id
		_path = Geography.route(trip)
		if is_instance_valid(vehicle): vehicle.queue_free()
		vehicle = Vehicle.new()
		vehicle.mode = trip.mode
		add_child(vehicle)
		for craft: Node3D in parked:
			if craft.get_meta("country_id") == trip.origin_country_id and craft.mode == trip.mode: craft.visible = false
	_riding = true
	main.player.set_physics_process(false)
	main.player.controls_locked = true

func _process(_delta: float) -> void:
	# A lost connection freezes the last verified ride; no predicted arrival.
	if WorldService.adapter is RemoteWorldAdapter and not WorldService.adapter.connected: return
	var trip: Dictionary = WorldService.researcher_trip()
	if trip.is_empty():
		if _riding: _loaded()
		return
	if not _owns_trip(trip):
		if _riding: _loaded()
		return
	if trip.status == "IN_TRANSIT":
		if not _riding or _trip_id != trip.id: _sync_trip()
		var fraction := clampf((WorldService.adapter.sim_time + float(WorldService.get("_elapsed")) - int(trip.departure_time)) / float(int(trip.arrival_time) - int(trip.departure_time)), 0, 1)
		vehicle.global_position = Geography.along(_path, fraction)
		var next := Geography.along(_path, minf(1, fraction + 0.002))
		var direction := next - vehicle.global_position
		if Vector2(direction.x, direction.z).length_squared() > 0.001: vehicle.rotation.y = atan2(direction.x, direction.z)
		main.player.global_position = vehicle.passenger_position()
		main.player.velocity = Vector3.ZERO
	elif _riding or (not WorldService.researcher_id().is_empty() and _placed_arrival != trip.id):
		_placed_arrival = trip.id
		_riding = false
		var country := Geography.country(trip.destination_country_id)
		var at := Geography.vector(country.dock if trip.mode == "ship" else country.landing)
		if trip.mode == "ship": at.z -= 8
		main.player.global_position = at + Vector3.UP * 0.2
		main.player.last_safe_position = main.player.global_position
		main.player.velocity = Vector3.ZERO
		main.player.controls_locked = false
		main.player.set_physics_process(true)
		main.hud.show_notice("Arrived in " + country.name + ". Walk to a company or open Companies [F] to view the map.")
		if is_instance_valid(vehicle): vehicle.queue_free()
		vehicle = null
		for craft: Node3D in parked: craft.visible = true

func _owns_trip(trip: Dictionary) -> bool:
	if not WorldService.adapter is RemoteWorldAdapter or WorldService.adapter.researcher_session.mode != "shared": return true
	var events: Array = WorldService.adapter.events
	var index: int = int(str(trip.source_event_id).trim_prefix("evt-")) - 1
	return index >= 0 and index < events.size() and str(events[index].source_action_id).begins_with(WorldService.adapter.researcher_session.researcher_id + ":")
