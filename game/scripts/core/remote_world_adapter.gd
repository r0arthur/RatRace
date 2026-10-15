class_name RemoteWorldAdapter
extends LocalWorldAdapter

signal received(saved: Dictionary, reset: bool, previous_events: int)
signal completed(request_id: String, result: Dictionary)
signal connection_changed(status: String)

const MAX_PACKET := 16777216
const RegionFeed = preload("res://scripts/regions/regional_stream.gd")
var region_feed := RegionFeed.new()
var team_feed := TeamPresence.new()
var chat_feed := TeamChat.new()
var health := ConnectionHealth.new()
var socket := WebSocketPeer.new()
var connected := false
var status := "Backend connecting / read-only"
var authority_id := ""
var generation := -1
var researcher_session: Dictionary = ResearcherSession.LOCAL.duplicate(true)
var collaboration: Dictionary = {}
var _url := ""
var _headers := PackedStringArray()
var _tls_options: TLSOptions
var transport_description := "Loopback"
var _retry := 0.0
var _backoff := 1.0
var _last_packet := 0.0
var _pending: Dictionary = {}
var _queue: Array[Dictionary] = []
var _serial := 0
var _nonce := ""

func open(url: String, token: String = "", certificate_path: String = "", fingerprint: String = "") -> bool:
	close()
	var connection: Dictionary = BackendEndpoint.plan(url, token, certificate_path, fingerprint)
	if not connection.error.is_empty():
		health.stop(connection.error)
		_set_status(connection.error)
		return false
	_url = url
	_tls_options = connection.tls
	transport_description = connection.description
	_nonce = "%x" % Time.get_ticks_usec()
	_headers.clear()
	if not token.is_empty(): _headers.append("Authorization: Bearer " + token)
	team_feed.configure(url, _headers, _tls_options)
	chat_feed.configure(url, _headers, _tls_options)
	_connect()
	region_feed.select_country("country-coastal")
	region_feed.open(url, token, certificate_path, fingerprint)
	return true

func _connect() -> void:
	socket = WebSocketPeer.new()
	socket.inbound_buffer_size = MAX_PACKET
	socket.outbound_buffer_size = MAX_PACKET
	socket.max_queued_packets = 64
	socket.handshake_headers = _headers
	health.start(socket.connect_to_url(_url, _tls_options))
	_last_packet = 0.0
	_retry = _backoff
	_set_status("Backend connecting / read-only")

func _set_status(value: String) -> void:
	if status != value:
		status = value
		connection_changed.emit(status)

func close() -> void:
	team_feed.close()
	chat_feed.close()
	region_feed.close()
	_url = ""
	_headers.clear()
	_tls_options = null
	connected = false
	socket.close()
	_queue.clear()
	_pending.clear()
	health.reset()

func retry_world() -> void:
	if _url.is_empty(): return
	_disconnect("Backend manual retry / read-only")
	_backoff = 1.0
	_retry = 0.0

func poll(delta: float) -> void:
	team_feed.poll(delta, connected and researcher_session.mode == "shared")
	chat_feed.poll(delta, connected and researcher_session.mode == "shared")
	region_feed.poll(delta)
	if _url.is_empty(): return
	socket.poll()
	health.observe(socket)
	_last_packet += delta
	var state: int = socket.get_ready_state()
	if state == WebSocketPeer.STATE_OPEN:
		while socket.get_available_packet_count() > 0:
			var bytes: PackedByteArray = socket.get_packet()
			if bytes.size() > MAX_PACKET:
				_disconnect("Backend packet too large / read-only")
				return
			var packet: Variant = JSON.parse_string(bytes.get_string_from_utf8())
			if not packet is Dictionary or packet.get("schema_version") != "1.0":
				_disconnect("Backend protocol mismatch / read-only")
				return
			_last_packet = 0.0
			_handle(packet)
		if _last_packet > 15.0:
			_disconnect("Backend timed out / read-only")
			return
		_flush()
	elif state == WebSocketPeer.STATE_CLOSED:
		if connected or not _pending.is_empty(): _disconnect("Backend disconnected / read-only")
		_retry -= delta
		if _retry <= 0:
			_backoff = minf(_backoff * 2.0, 16.0)
			_connect()
	elif _last_packet > 10.0:
		_disconnect("Backend connection failed / read-only")

func _disconnect(reason: String) -> void:
	health.stop(reason)
	team_feed.suspend()
	chat_feed.suspend()
	connected = false
	socket.close()
	_set_status(reason)
	for id: String in _pending:
		completed.emit(id, {"status": "rejected", "reason_code": "connection_lost_resync_required", "action_id": id})
	_pending.clear()
	_queue.clear()
	_retry = _backoff

func _handle(packet: Dictionary) -> void:
	if packet.get("kind") == "resync_required":
		_disconnect("Backend resynchronizing / read-only")
		return
	if packet.has("snapshot"):
		var profile: Variant = packet.get("session", ResearcherSession.LOCAL)
		var shared: Variant = packet.get("collaboration", {})
		if not ResearcherSession.valid(profile) or (not shared is Dictionary) or (not shared.is_empty() and not ResearcherSession.valid_collaboration(shared)) or (profile.mode == "shared" and (shared.is_empty() or not shared.researchers.has(profile))) or (researcher_session.mode == "shared" and not packet.has("session")):
			_disconnect("Invalid researcher permissions / read-only")
			return
		var saved: Variant = packet.snapshot
		if not saved is Dictionary or not packet.get("authority_id") is String or not whole_number(packet.get("generation")) or int(packet.generation) < 0:
			_disconnect("Invalid backend snapshot / read-only")
			return
		if not whole_number(saved.get("revision")) or int(saved.revision) < 0 or not saved.get("paused", false) is bool or not whole_number(saved.get("simulation_speed", 1)) or int(saved.get("simulation_speed", 1)) not in [1, 4]:
			_disconnect("Invalid backend controls / read-only")
			return
		if shared.has("coordination") and not TeamObjectives.valid(shared.coordination, saved):
			_disconnect("Invalid team objective evidence / read-only")
			return
		if packet.authority_id == authority_id and int(packet.generation) == generation and collaboration.has("coordination"):
			if not shared.has("coordination"):
				_disconnect("Missing team objective state / read-only")
				return
			if int(shared.coordination.revision) < int(collaboration.coordination.revision):
				_finish(packet)
				return
			if int(shared.coordination.revision) == int(collaboration.coordination.revision) and TeamObjectives.core_signature(shared.coordination) != TeamObjectives.core_signature(collaboration.coordination):
				_disconnect("Conflicting team objective state / read-only")
				return
		for receipt: Dictionary in shared.get("receipts", []):
			if int(receipt.generation) > int(packet.generation) or (int(receipt.generation) == int(packet.generation) and int(receipt.world_revision) > int(saved.revision)):
				_disconnect("Unconfirmed command provenance / read-only")
				return
		var changed: bool = packet.authority_id != authority_id or int(packet.generation) != generation
		var before: int = events.size()
		if packet.authority_id == authority_id and int(packet.generation) < generation:
			if packet.get("kind") == "result":
				var stale_id: String = str(packet.get("request_id", ""))
				_pending.erase(stale_id)
				completed.emit(stale_id, {"status": "rejected", "reason_code": "authority_changed_resync_required"})
			return
		if not changed and int(saved.revision) < revision:
			_finish(packet)
			return
		var error: String = super.restore(saved)
		if not error.is_empty():
			_disconnect("Invalid backend state / read-only")
			return
		authority_id = packet.authority_id
		generation = int(packet.generation)
		connected = true
		health.confirm()
		researcher_session = profile.duplicate(true)
		collaboration = shared.duplicate(true)
		team_feed.set_world(authority_id, generation, researcher_session)
		chat_feed.set_world(authority_id, generation, researcher_session)
		_backoff = 1.0
		_set_status("Backend connected" if profile.mode == "local" else "Backend / %s / %s%s" % [profile.display_name, profile.role, " / read-only" if profile.role == "viewer" else ""])
		received.emit(saved, changed or bool(packet.get("reset", false)), before)
	_finish(packet)

func _finish(packet: Dictionary) -> void:
	if packet.get("kind") == "result":
		var id: String = str(packet.get("request_id", ""))
		var result: Variant = packet.get("result")
		if not result is Dictionary or result.get("status") not in ["accepted", "rejected"] or not result.get("reason_code") is String:
			_disconnect("Invalid backend result / read-only")
			return
		_pending.erase(id)
		completed.emit(id, result)

func request(kind: String, payload: Dictionary, id: String = "") -> Dictionary:
	if connected and kind not in ["snapshot", "team_report"] and not can_mutate():
		return {"status": "rejected", "reason_code": "researcher_read_only", "action_id": id, "reply": "Viewer role: inspect the shared world; an operator must make changes."}
	if _pending.has(id):
		return {"status": "pending", "reason_code": "awaiting_backend", "action_id": id, "request_id": id, "reply": "Waiting for backend confirmation…"}
	if not connected and kind != "snapshot":
		return {"status": "rejected", "reason_code": "backend_disconnected_read_only", "action_id": id}
	if _pending.size() >= 16:
		return {"status": "rejected", "reason_code": "backend_queue_full", "action_id": id}
	if id.is_empty():
		_serial += 1
		id = "cmd-%s-%d" % [_nonce, _serial]
	_pending[id] = {"kind": kind, "payload": payload}
	_queue.append({"schema_version": "1.0", "kind": kind, "request_id": id,
		"authority_id": authority_id, "generation": generation, "payload": payload.duplicate(true)})
	return {"status": "pending", "reason_code": "awaiting_backend", "action_id": id, "request_id": id, "reply": "Waiting for backend confirmation…"}

func _flush() -> void:
	if _queue.is_empty() or _pending.size() != _queue.size(): return
	var command: Dictionary = _queue.pop_front()
	if command.kind not in ["snapshot", "team_report"] and not can_mutate():
		_pending.erase(command.request_id)
		completed.emit(command.request_id, {"status": "rejected", "reason_code": "researcher_read_only", "action_id": command.request_id})
		return
	if command.kind == "action": command.payload.expected_revision = revision
	if command.kind == "coordination": command.payload.expected_world_revision = revision
	var error: Error = socket.send_text(JSON.stringify(command))
	if error != OK: _disconnect("Backend send failed / read-only")

func submit_action(action: Dictionary) -> Dictionary:
	return request("action", action, str(action.get("action_id", "")))

func can_mutate() -> bool:
	return connected and bool(researcher_session.can_mutate)

func step(_action: Variant = null, _parents: Array = [], _defer_regional_samples: bool = false) -> void:
	pass # Cache only. Every authoritative simulation tick belongs to the backend.

func restore(_saved: Dictionary) -> String:
	return "Backend snapshots must be restored through WorldService."
