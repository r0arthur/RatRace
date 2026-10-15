class_name TeamChat
extends RefCounted

signal changed
const Seed = preload("res://scripts/data/world_seed.gd")
const Fixture = preload("res://scripts/builder/builder_fixture.gd")
static var rules: Dictionary = Seed.read_json("res://data/team_chat.json")
const REASONS := ["invalid_message", "chat_resync_required", "chat_session_replaced", "chat_rate_limited", "chat_request_conflict", "chat_sequence_exhausted"]
var socket := WebSocketPeer.new()
var health := ConnectionHealth.new()
var synchronized := false
var status := "Team chat offline"
var delivery := ""
var messages: Array = []
var sequence := 0
var session_id := ""
var authority_id := ""
var generation := -1
var profile: Dictionary = {}
var pending := ""
var confirmed := ""
var _url := ""
var _headers := PackedStringArray()
var _tls_options: TLSOptions
var _blocked := false
var _retry := 0.0
var _last_packet := 0.0
var _ping := 0.0
var _waiting := 0.0
var _cooldown := 0.0
var _signature := ""
var _nonce := Crypto.new().generate_random_bytes(8).hex_encode()
var _serial := 0

static func valid_text(value: Variant) -> bool:
	if not value is String or value.is_empty() or value.length() > int(rules.max_message_characters) or value.strip_edges().is_empty(): return false
	var visible_character := false
	for index: int in range(value.length()):
		var code: int = value.unicode_at(index)
		if code < 32 or (code >= 127 and code <= 159) or (code >= 55296 and code <= 57343) or (code >= 8232 and code <= 8238) or (code >= 8294 and code <= 8297): return false
		if code not in [32, 160, 5760, 8239, 8287, 12288] and not (code >= 8192 and code <= 8202): visible_character = true
	return visible_character

static func valid_id(value: Variant) -> bool:
	if not value is String or value.is_empty() or value.length() > 80: return false
	for character: String in value:
		if not character in "abcdefghijklmnopqrstuvwxyzABCDEFGHIJKLMNOPQRSTUVWXYZ0123456789_-": return false
	return true

static func whole(value: Variant, minimum: int = 0) -> bool:
	return LocalWorldAdapter.whole_number(value) and value >= minimum and value <= 2147483647

static func valid_state(packet: Variant) -> bool:
	if not Fixture.closed(packet, ["schema_version", "kind", "configuration_digest", "authority_id", "generation", "team_id", "self", "session_id", "sequence", "messages", "result"]): return false
	if packet.schema_version != "1.0" or packet.kind != "chat_state" or packet.team_id != rules.team_id or packet.configuration_digest != FileAccess.get_file_as_string("res://data/team_chat.json").sha256_text(): return false
	if not packet.authority_id is String or packet.authority_id.is_empty() or packet.authority_id.length() > 100 or not whole(packet.generation) or not whole(packet.sequence): return false
	if not ResearcherSession.valid(packet.self) or packet.self.mode != "shared" or packet.self.role not in rules.allowed_roles: return false
	if not packet.session_id is String or packet.session_id.length() != 32 or not packet.session_id.is_valid_hex_number(false) or packet.session_id != packet.session_id.to_lower(): return false
	if not packet.messages is Array or packet.messages.size() != mini(int(packet.sequence), int(rules.history_capacity)): return false
	var expected: int = int(packet.sequence) - packet.messages.size() + 1
	var requests: Array[String] = []
	for message: Variant in packet.messages:
		if not Fixture.closed(message, ["sequence", "request_id", "sender", "text"]): return false
		if not whole(message.sequence, 1) or int(message.sequence) != expected or not valid_id(message.request_id) or not valid_text(message.text): return false
		if not ResearcherSession.valid(message.sender) or message.sender.mode != "shared" or message.sender.role not in rules.allowed_roles: return false
		var key: String = message.sender.researcher_id + ":" + message.request_id
		if key in requests: return false
		requests.append(key)
		expected += 1
	var result: Variant = packet.result
	if not Fixture.closed(result, ["request_id", "status", "reason_code", "message_sequence"]): return false
	if not result.request_id is String or (not result.request_id.is_empty() and not valid_id(result.request_id)) or not whole(result.message_sequence): return false
	if result.status == "idle": return result.request_id.is_empty() and result.reason_code == "" and result.message_sequence == 0
	if result.status == "rejected": return result.reason_code in REASONS and result.message_sequence == 0
	if result.status != "accepted" or not valid_id(result.request_id) or result.reason_code != "" or result.message_sequence <= 0 or result.message_sequence > packet.sequence: return false
	for message: Dictionary in packet.messages:
		if message.sequence == result.message_sequence and (message.request_id != result.request_id or message.sender != packet.self): return false
	return true

func configure(world_url: String, headers: PackedStringArray, tls_options: TLSOptions = null) -> void:
	close()
	_blocked = false
	var mode: String = BackendEndpoint.kind(world_url)
	if mode.is_empty() or (mode == "lan_tls" and (tls_options == null or tls_options.is_unsafe_client())): return
	_url = world_url.replace("/v1/worlds/district-zero/stream", "/v1/team/chat/stream")
	_headers = headers.duplicate()
	_tls_options = tls_options

func set_world(id: String, epoch: int, identity: Dictionary) -> void:
	if id != authority_id or epoch != generation or identity != profile:
		suspend("Team chat resynchronizing", true)
		_blocked = false
		authority_id = id
		generation = epoch
		profile = identity.duplicate(true)

func suspend(reason: String = "Team chat disconnected / cached history", clear_history: bool = false) -> void:
	health.stop(reason, _blocked)
	socket.close()
	synchronized = false
	session_id = ""
	if not pending.is_empty(): delivery = "Delivery not confirmed. Check history before sending again."
	pending = ""
	_waiting = 0.0
	if clear_history:
		messages.clear()
		sequence = 0
		_signature = ""
		confirmed = ""
		delivery = ""
	status = reason
	_retry = 1.0
	changed.emit()

func close() -> void:
	_url = ""
	_headers.clear()
	_tls_options = null
	suspend("Team chat offline", true)
	authority_id = ""
	generation = -1
	profile = {}
	health.reset()

func rejoin() -> void:
	_blocked = false
	suspend("Rejoining team chat")
	_retry = 0.0

func can_send() -> bool:
	return synchronized and pending.is_empty() and _cooldown <= 0.0

func prepare(text: String) -> Dictionary:
	if not can_send() or not valid_text(text): return {}
	_serial += 1
	pending = "chat_%s_%d" % [_nonce, _serial]
	_waiting = 0.0
	_cooldown = float(rules.minimum_interval_seconds)
	delivery = "Sending / awaiting host confirmation"
	changed.emit()
	return {"schema_version": "1.0", "kind": "chat_send", "authority_id": authority_id, "generation": generation, "session_id": session_id, "request_id": pending, "text": text}

func send_message(text: String) -> bool:
	if socket.get_ready_state() != WebSocketPeer.STATE_OPEN: return false
	var command: Dictionary = prepare(text)
	if command.is_empty(): return false
	if socket.send_text(JSON.stringify(command)) != OK:
		suspend("Team chat send failed")
		return false
	return true

func handle(packet: Dictionary) -> void:
	if packet.get("kind") in ["chat_replaced", "chat_expired"]:
		_blocked = packet.kind == "chat_replaced"
		suspend("Another client is using this chat identity. Rejoin chat to take over." if _blocked else "Team chat expired / reconnecting")
		return
	if not valid_state(packet):
		suspend("Invalid team chat packet / cached history")
		return
	if packet.authority_id != authority_id or int(packet.generation) != generation or packet.self != profile or int(packet.sequence) < sequence: return
	var signature: String = Fixture.signature(packet.messages)
	if int(packet.sequence) == sequence and not _signature.is_empty() and signature != _signature:
		suspend("Conflicting chat history / cached history")
		return
	for previous: Dictionary in messages:
		for current: Dictionary in packet.messages:
			if previous.sequence == current.sequence and previous != current:
				suspend("Conflicting chat history / cached history")
				return
	if not session_id.is_empty() and packet.session_id != session_id:
		suspend("Team chat session changed / reconnecting")
		return
	session_id = packet.session_id
	sequence = int(packet.sequence)
	_signature = signature
	messages = packet.messages.duplicate(true)
	synchronized = true
	health.confirm()
	status = "Private team chat / viewers and operators can send"
	if not pending.is_empty() and packet.result.request_id == pending and packet.result.status != "idle":
		if packet.result.status == "accepted":
			confirmed = pending
			delivery = "Confirmed by host / message %d" % packet.result.message_sequence
		else: delivery = "Message rejected / " + packet.result.reason_code
		pending = ""
		_waiting = 0.0
	changed.emit()

func poll(delta: float, ready: bool) -> void:
	var previous_cooldown: float = _cooldown
	_cooldown = maxf(0.0, _cooldown - delta)
	if previous_cooldown > 0.0 and _cooldown <= 0.0: changed.emit()
	if _url.is_empty() or _blocked: return
	if not ready:
		if synchronized or socket.get_ready_state() != WebSocketPeer.STATE_CLOSED: suspend()
		return
	socket.poll()
	health.observe(socket)
	_last_packet += delta
	_ping += delta
	if not pending.is_empty():
		_waiting += delta
		if _waiting > 10.0:
			pending = ""
			delivery = "Delivery not confirmed. Check history before sending again."
			changed.emit()
	var state: int = socket.get_ready_state()
	if state == WebSocketPeer.STATE_OPEN:
		while socket.get_available_packet_count() > 0:
			var bytes: PackedByteArray = socket.get_packet()
			if bytes.size() > 131072:
				suspend("Team chat packet too large")
				return
			var packet: Variant = JSON.parse_string(bytes.get_string_from_utf8())
			if not packet is Dictionary:
				suspend("Invalid team chat protocol")
				return
			_last_packet = 0.0
			handle(packet)
			if not synchronized: return
		if _last_packet > float(rules.expiry_seconds):
			suspend("Team chat timed out / cached history")
			return
		if synchronized and _ping >= float(rules.ping_seconds):
			_ping = 0.0
			var command: Dictionary = {"schema_version": "1.0", "kind": "chat_ping", "authority_id": authority_id, "generation": generation, "session_id": session_id, "request_id": "ping", "text": ""}
			if socket.send_text(JSON.stringify(command)) != OK: suspend("Team chat heartbeat failed")
	elif state == WebSocketPeer.STATE_CLOSED:
		if synchronized: suspend()
		_retry -= delta
		if _retry <= 0.0:
			socket = WebSocketPeer.new()
			socket.inbound_buffer_size = 131072
			socket.outbound_buffer_size = 4096
			socket.max_queued_packets = 2
			socket.handshake_headers = _headers
			health.start(socket.connect_to_url(_url, _tls_options))
			_last_packet = 0.0
			_ping = 0.0
			_retry = 2.0
			status = "Connecting to private team chat"
	elif _last_packet > 10.0: suspend("Team chat connection failed")
