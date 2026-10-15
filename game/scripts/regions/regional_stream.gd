class_name RegionalStream
extends RefCounted

# Read-only interest cache. It never restores or advances the authoritative world adapter.
signal changed
const Model = preload("res://scripts/regions/regional_model.gd")
const MAX_PACKET := 1048576
var socket := WebSocketPeer.new()
var health := ConnectionHealth.new()
var synchronized := false
var status := "Regional stream offline"
var execution := ""
var rows: Dictionary = {}
var runs: Dictionary = {}
var authority_id := ""
var generation := -1
var revision := -1
var sim_time := 0
var sequence := 0
var baseline_count := 0
var delta_count := 0
var received_bytes := 0
var interest: Array[String] = []
var _url := ""
var _headers := PackedStringArray()
var _tls_options: TLSOptions
var _retry := 0.0
var _backoff := 1.0
var _last_packet := 0.0
var _need_subscribe := false
var _serial := 0

func open(world_url: String, token: String = "", certificate_path: String = "", fingerprint: String = "") -> void:
	close()
	var connection: Dictionary = BackendEndpoint.plan(world_url, token, certificate_path, fingerprint)
	if not connection.error.is_empty():
		_disconnect("Invalid regional address / " + connection.error)
		return
	_tls_options = connection.tls
	_url = world_url.replace("/v1/worlds/district-zero/stream", "/v1/regions/stream")
	_headers = PackedStringArray()
	if not token.is_empty(): _headers.append("Authorization: Bearer " + token)
	_connect()

func set_interest(ids: Array[String]) -> void:
	var selected: Array[String] = ids.duplicate()
	selected.sort()
	if selected == interest: return
	if selected.is_empty() or selected.size() > 12: return
	for id: String in selected:
		if Model.region(id).is_empty() or selected.count(id) != 1: return
	interest = selected
	synchronized = false
	_need_subscribe = true
	status = "Regional stream synchronizing"
	changed.emit()

func select_country(id: String) -> void:
	var selected: Array[String] = []
	for item: Dictionary in Model.config().regions:
		if item.country_id == id: selected.append(item.id)
	set_interest(selected)

func _connect() -> void:
	socket = WebSocketPeer.new()
	socket.inbound_buffer_size = MAX_PACKET
	socket.outbound_buffer_size = MAX_PACKET
	socket.max_queued_packets = 16
	socket.handshake_headers = _headers
	health.start(socket.connect_to_url(_url, _tls_options))
	_last_packet = 0.0
	_retry = _backoff
	_need_subscribe = true
	synchronized = false
	status = "Regional stream connecting"
	changed.emit()

func close() -> void:
	_url = ""
	_headers.clear()
	_tls_options = null
	socket.close()
	synchronized = false
	status = "Regional stream offline"
	health.reset()
	changed.emit()

func rejoin() -> void:
	if _url.is_empty(): return
	_disconnect("Regional manual retry")
	_backoff = 1.0
	_retry = 0.0

func _disconnect(reason: String) -> void:
	health.stop(reason)
	socket.close()
	synchronized = false
	status = reason + " / cached view"
	_retry = _backoff
	changed.emit()

func poll(delta: float) -> void:
	if _url.is_empty(): return
	socket.poll()
	health.observe(socket)
	_last_packet += delta
	var state: int = socket.get_ready_state()
	if state == WebSocketPeer.STATE_OPEN:
		while socket.get_available_packet_count() > 0:
			var bytes: PackedByteArray = socket.get_packet()
			received_bytes += bytes.size()
			var packet: Variant = JSON.parse_string(bytes.get_string_from_utf8())
			if bytes.size() > MAX_PACKET or not packet is Dictionary or packet.get("schema_version") != "1.0":
				_disconnect("Invalid regional packet")
				return
			_last_packet = 0.0
			_handle(packet)
			if socket.get_ready_state() != WebSocketPeer.STATE_OPEN: return
		if _last_packet > 15.0:
			_disconnect("Regional stream timed out")
			return
		if _need_subscribe and not interest.is_empty():
			_serial += 1
			var command: Dictionary = {"schema_version": "1.0", "kind": "subscribe", "request_id": "region-sub-%d" % _serial, "region_ids": interest}
			if socket.send_text(JSON.stringify(command)) != OK:
				_disconnect("Regional stream send failed")
				return
			_need_subscribe = false
	elif state == WebSocketPeer.STATE_CLOSED:
		if synchronized: _disconnect("Regional stream disconnected")
		_retry -= delta
		if _retry <= 0.0:
			_backoff = minf(_backoff * 2.0, 16.0)
			_connect()
	elif _last_packet > 10.0: _disconnect("Regional connection failed")

static func _integer(value: Variant) -> bool:
	return (value is int or value is float) and is_finite(float(value)) and float(value) == floorf(float(value)) and value >= 0

func _valid_row(row: Variant) -> bool:
	if not row is Dictionary or not row.get("id") is String or not interest.has(row.id): return false
	var configured: Dictionary = Model.region(row.id)
	for key: String in ["country_id", "name", "mode"]:
		if row.get(key) != configured[key]: return false
	if row.get("status") not in ["NORMAL", "DEGRADED"] or not row.get("run_id") is String or not row.get("event_id") is String: return false
	if row.has("process"):
		if not CapacityModel.valid_projection(row.process) or row.process.region_id != row.id or row.mode == "linked_core" or not row.run_id.is_empty() and row.process.run_id != row.run_id: return false
	if not row.get("values") is Dictionary or not row.values.get("capacities") is Dictionary or not row.get("cohorts") is Array: return false
	if row.values.capacities.size() != Model.SERVICES.size() or row.cohorts.size() != 3: return false
	for service: String in Model.SERVICES:
		if not _integer(row.values.capacities.get(service)) or row.values.capacities[service] > 100: return false
	if row.has("process") and row.process.history.back().care_capacity_pct != row.values.capacities.healthcare: return false
	for cohort: Variant in row.cohorts:
		if not cohort is Dictionary or cohort.get("service") not in ["administration", "business", "healthcare"] or not cohort.get("state") is String: return false
	return true

func _handle(packet: Dictionary) -> void:
	if packet.get("schema_version") != "1.0":
		_disconnect("Regional protocol mismatch")
		return
	if packet.get("kind") in ["heartbeat", "regions_ready"]: return
	if packet.get("kind") == "regions_error":
		_disconnect("Regional subscription rejected")
		return
	var baseline: bool = packet.get("kind") == "regions_baseline"
	if not baseline and packet.get("kind") != "regions_delta":
		_disconnect("Invalid regional update")
		return
	# Packets from a previous country selection may already be in flight.
	if packet.get("region_ids") != interest: return
	for key: String in ["sequence", "base_sequence", "generation", "world_revision", "sim_time"]:
		if not _integer(packet.get(key)):
			_disconnect("Invalid regional cursor")
			return
	if not packet.get("authority_id") is String or packet.authority_id.is_empty() or not packet.get("paused") is bool or not _integer(packet.get("simulation_speed")) or int(packet.simulation_speed) not in [1, 4]:
		_disconnect("Invalid regional authority")
		return
	var same: bool = packet.authority_id == authority_id and int(packet.generation) == generation
	if packet.authority_id == authority_id and int(packet.generation) < generation: return
	if same and int(packet.world_revision) < revision: return
	if not baseline and (not synchronized or not same or int(packet.base_sequence) != sequence or int(packet.sequence) != sequence + 1):
		_disconnect("Regional cursor gap; resynchronizing")
		return
	if baseline and same and synchronized and int(packet.sequence) <= sequence: return
	if int(packet.sequence) < 1 or not packet.get("regions") is Array or not packet.get("runs") is Dictionary or packet.regions.size() > interest.size() or packet.runs.size() > 24:
		_disconnect("Invalid regional projection")
		return
	var next_rows: Dictionary = {} if baseline else rows.duplicate(true)
	var next_runs: Dictionary = {} if baseline else runs.duplicate(true)
	var seen: Dictionary = {}
	for row: Variant in packet.regions:
		if not _valid_row(row) or seen.has(row.id):
			_disconnect("Invalid regional service record")
			return
		seen[row.id] = true
		next_rows[row.id] = row.duplicate(true)
	if baseline and seen.size() != interest.size():
		_disconnect("Incomplete regional baseline")
		return
	if not baseline:
		if not packet.get("removed_run_ids") is Array or packet.removed_run_ids.size() > 24:
			_disconnect("Invalid regional audit removal")
			return
		for id: Variant in packet.removed_run_ids:
			if not id is String:
				_disconnect("Invalid regional audit identity")
				return
			next_runs.erase(id)
	for id: Variant in packet.runs:
		var entry: Variant = packet.runs[id]
		if not id is String or not entry is Dictionary or entry.get("id") != id or not interest.has(entry.get("region_id")) or entry.get("phase") not in ["ACTIVE", "RECOVERING", "RESOLVED"] or not entry.get("support_status") is String or not _integer(entry.get("team_slot")) or not entry.get("source_service") is String:
			_disconnect("Invalid regional audit record")
			return
		next_runs[id] = entry.duplicate(true)
	if next_runs.size() > 24:
		_disconnect("Regional audit exceeds budget")
		return
	rows = next_rows
	runs = next_runs
	execution = packet.get("execution", "") if packet.get("execution", "") is String and packet.get("execution", "").length() <= 160 else ""
	authority_id = packet.authority_id
	generation = int(packet.generation)
	revision = int(packet.world_revision)
	sim_time = int(packet.sim_time)
	sequence = int(packet.sequence)
	synchronized = true
	health.confirm()
	_backoff = 1.0
	if baseline: baseline_count += 1
	else: delta_count += 1
	status = "Regional stream synced / %d cities / %d incremental updates" % [interest.size(), delta_count]
	changed.emit()

func summaries() -> Array:
	var result: Array = []
	for id: String in interest:
		if rows.has(id): result.append(rows[id].duplicate(true))
	return result
