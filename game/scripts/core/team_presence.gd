class_name TeamPresence
extends RefCounted

signal changed
const Seed = preload("res://scripts/data/world_seed.gd")
const Fixture = preload("res://scripts/builder/builder_fixture.gd")
static var rules: Dictionary = Seed.read_json("res://data/team_multiplayer.json")
var socket := WebSocketPeer.new()
var health := ConnectionHealth.new()
var synchronized := false
var status := "Team multiplayer offline"
var members: Dictionary = {}
var sequence := 0
var session_id := ""
var self_id := ""
var authority_id := ""
var generation := -1
var _url := ""
var _headers := PackedStringArray()
var _tls_options: TLSOptions
var _blocked := false
var _retry := 0.0
var _last_packet := 0.0
var _elapsed := 0.0
var _pose_sequence := 0
var _pose: Dictionary = {}
var _sent: Dictionary = {}
var _signature := ""

static func valid_position(value: Variant) -> bool:
	if not value is Array or value.size() != 3: return false
	for index: int in range(3):
		if not value[index] is int and not value[index] is float: return false
		if not is_finite(float(value[index])) or value[index] < rules.position_min[index] or value[index] > rules.position_max[index]: return false
	return true

static func valid_state(packet: Variant) -> bool:
	if not Fixture.closed(packet, ["schema_version", "kind", "authority_id", "generation", "sequence", "configuration_digest", "team_id", "team_name", "self_id", "session_id", "members"]): return false
	if packet.schema_version != "1.0" or packet.kind != "team_state" or packet.team_id != rules.team_id or packet.team_name != rules.team_name or packet.configuration_digest != FileAccess.get_file_as_string("res://data/team_multiplayer.json").sha256_text(): return false
	if not packet.authority_id is String or packet.authority_id.is_empty() or not packet.self_id is String or not packet.session_id is String: return false
	for key: String in ["generation", "sequence"]:
		if not LocalWorldAdapter.whole_number(packet[key]) or int(packet[key]) < 0: return false
	if not packet.members is Array or packet.members.is_empty() or packet.members.size() > int(rules.max_members): return false
	var ids: Array = []
	var slots: Array = []
	var sessions: Array = []
	var found := false
	for peer: Variant in packet.members:
		if not Fixture.closed(peer, ["profile", "session_id", "slot", "position", "yaw", "view", "moving", "sequence"]): return false
		if not ResearcherSession.valid(peer.profile) or peer.profile.mode != "shared" or peer.profile.researcher_id in ids or not peer.session_id is String or peer.session_id.length() != 32 or not peer.session_id.is_valid_hex_number(false) or peer.session_id in sessions: return false
		if not LocalWorldAdapter.whole_number(peer.slot) or int(peer.slot) < 0 or int(peer.slot) >= int(rules.max_members) or peer.slot in slots: return false
		if not LocalWorldAdapter.whole_number(peer.sequence) or int(peer.sequence) < 0 or int(peer.sequence) > 2147483647 or not valid_position(peer.position): return false
		if (not peer.yaw is int and not peer.yaw is float) or not is_finite(float(peer.yaw)) or absf(float(peer.yaw)) > PI or peer.view not in ["immersive", "overhead"] or not peer.moving is bool: return false
		ids.append(peer.profile.researcher_id)
		slots.append(peer.slot)
		sessions.append(peer.session_id)
		if peer.profile.researcher_id == packet.self_id:
			found = peer.session_id == packet.session_id
	return found

func configure(world_url: String, headers: PackedStringArray, tls_options: TLSOptions = null) -> void:
	close()
	_blocked = false
	var mode: String = BackendEndpoint.kind(world_url)
	if mode.is_empty() or (mode == "lan_tls" and (tls_options == null or tls_options.is_unsafe_client())): return
	_url = world_url.replace("/v1/worlds/district-zero/stream", "/v1/team/stream")
	_headers = headers.duplicate()
	_tls_options = tls_options

func set_world(id: String, epoch: int, profile: Dictionary) -> void:
	if id != authority_id or epoch != generation or profile.researcher_id != self_id:
		suspend("Team resynchronizing")
		_blocked = false
		authority_id = id
		generation = epoch
		self_id = profile.researcher_id

func suspend(reason: String = "Team disconnected") -> void:
	health.stop(reason, _blocked)
	socket.close()
	synchronized = false
	members.clear()
	sequence = 0
	session_id = ""
	_pose_sequence = 0
	_signature = ""
	_pose.clear()
	_sent.clear()
	status = reason
	_retry = 1.0
	changed.emit()

func close() -> void:
	_url = ""
	_headers.clear()
	_tls_options = null
	suspend("Team multiplayer offline")
	health.reset()

func rejoin() -> void:
	_blocked = false
	suspend("Rejoining team")
	_retry = 0.0

func poll(delta: float, ready: bool) -> void:
	if _url.is_empty() or _blocked: return
	if not ready:
		if synchronized or socket.get_ready_state() != WebSocketPeer.STATE_CLOSED: suspend()
		return
	socket.poll()
	health.observe(socket)
	_elapsed += delta
	_last_packet += delta
	var state: int = socket.get_ready_state()
	if state == WebSocketPeer.STATE_OPEN:
		while socket.get_available_packet_count() > 0:
			var bytes: PackedByteArray = socket.get_packet()
			if bytes.size() > 32768:
				suspend("Invalid team packet")
				return
			var packet: Variant = JSON.parse_string(bytes.get_string_from_utf8())
			if not packet is Dictionary:
				suspend("Invalid team protocol")
				return
			_last_packet = 0.0
			handle(packet)
		if _last_packet > float(rules.expiry_seconds): suspend("Team connection timed out")
		if synchronized and _elapsed >= float(rules.send_interval_seconds) and not _pose.is_empty():
			if _pose != _sent or _elapsed >= float(rules.heartbeat_seconds):
				_pose_sequence += 1
				var command: Dictionary = {"schema_version": "1.0", "kind": "pose", "authority_id": authority_id, "generation": generation, "session_id": session_id, "sequence": _pose_sequence}
				command.merge(_pose)
				if socket.send_text(JSON.stringify(command)) != OK:
					suspend("Team send failed")
					return
				_sent = _pose.duplicate(true)
				_elapsed = 0.0
	elif state == WebSocketPeer.STATE_CLOSED:
		if synchronized: suspend()
		_retry -= delta
		if _retry <= 0:
			socket = WebSocketPeer.new()
			socket.inbound_buffer_size = 32768
			socket.outbound_buffer_size = 4096
			socket.max_queued_packets = 8
			socket.handshake_headers = _headers
			health.start(socket.connect_to_url(_url, _tls_options))
			_last_packet = 0.0
			_retry = 2.0
			status = "Connecting to research team"
	elif _last_packet > 10.0: suspend("Team connection failed")

func handle(packet: Dictionary) -> void:
	if packet.get("kind") in ["team_replaced", "team_expired"]:
		_blocked = packet.kind == "team_replaced"
		suspend("Another client is using this researcher. Choose Rejoin team to take over." if _blocked else "Team session expired / reconnecting")
		return
	if packet.get("kind") == "team_rejected":
		if packet.get("reason_code") == "team_resync_required": _sent.clear()
		return
	if not valid_state(packet):
		suspend("Invalid team state / avatars hidden")
		return
	if packet.authority_id != authority_id or int(packet.generation) != generation or packet.self_id != self_id: return
	if int(packet.sequence) < sequence: return
	var signature: String = Fixture.signature(packet)
	if int(packet.sequence) == sequence and not _signature.is_empty() and signature != _signature:
		suspend("Conflicting team state / avatars hidden")
		return
	var peers: Dictionary = {}
	for peer: Dictionary in packet.members: peers[peer.profile.researcher_id] = peer.duplicate(true)
	if session_id != packet.session_id:
		_pose_sequence = 0
		_sent.clear()
		_pose.clear()
	session_id = packet.session_id
	sequence = int(packet.sequence)
	_signature = signature
	members = peers
	synchronized = true
	health.confirm()
	status = "%s / %d online" % [rules.team_name, members.size()]
	changed.emit()

func pose(position: Vector3, yaw: float, view: String, moving: bool) -> void:
	if not synchronized: return
	var coordinates: Array = [snappedf(position.x, 0.001), snappedf(position.y, 0.001), snappedf(position.z, 0.001)]
	if not valid_position(coordinates): return
	_pose = {"position": coordinates, "yaw": wrapf(yaw, -PI, PI), "view": view, "moving": moving}
