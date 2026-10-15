class_name SessionReadiness
extends RefCounted

const CHANNELS := ["world", "regions", "presence", "chat"]
const LABELS := {"world": "World authority", "regions": "Selected regions", "presence": "Team presence", "chat": "Private chat"}

static func _channel(id: String, feed: Variant, configured: bool, eligible: bool, scope_matches: bool, validated: bool, count: int, cursor: int, blocked: bool = false) -> Dictionary:
	return {"id": id, "configured": configured, "eligible": eligible, "scope_matches": scope_matches,
		"transport_state": feed.socket.get_ready_state(), "validated": validated,
		"cache_count": clampi(count, 0, 2147483647), "cursor": clampi(cursor, 0, 2147483647),
		"phase": feed.health.phase, "issue": feed.health.issue, "attempts": feed.health.attempts, "blocked": blocked}

static func observe(adapter: LocalWorldAdapter) -> Dictionary:
	var observation: Dictionary = {"mode": "offline", "endpoint": "", "transport": "offline", "identity": {}, "authority_id": "", "generation": -1, "channels": []}
	if not adapter is RemoteWorldAdapter: return observation
	var remote: RemoteWorldAdapter = adapter
	var known: bool = not remote.authority_id.is_empty() and ResearcherSession.valid(remote.researcher_session)
	var shared: bool = known and remote.researcher_session.mode == "shared"
	observation.mode = "shared" if shared else ("backend_local" if known else "backend_pending")
	var transport: String = BackendEndpoint.kind(remote._url)
	observation.transport = transport if not transport.is_empty() else "unconfigured"
	# Canonical endpoints cannot contain credentials, queries or fragments.
	observation.endpoint = remote._url if not transport.is_empty() else ""
	if known:
		observation.identity = {"researcher_id": remote.researcher_session.researcher_id, "role": remote.researcher_session.role}
		var pattern := RegEx.new()
		pattern.compile("^[a-f0-9]{8}-[a-f0-9]{4}-[a-f0-9]{4}-[a-f0-9]{4}-[a-f0-9]{12}$")
		observation.authority_id = remote.authority_id if pattern.search(remote.authority_id) != null else "unknown"
		observation.generation = remote.generation
	var regions: RegionalStream = remote.region_feed
	var team: TeamPresence = remote.team_feed
	var chat: TeamChat = remote.chat_feed
	observation.channels = [
		_channel("world", remote, not remote._url.is_empty(), true, known, remote.connected, 1 if known else 0, remote.revision),
		_channel("regions", regions, not regions._url.is_empty(), true, known and regions.authority_id == remote.authority_id and regions.generation == remote.generation, regions.synchronized, regions.rows.size(), regions.revision),
		_channel("presence", team, not team._url.is_empty(), shared, known and team.authority_id == remote.authority_id and team.generation == remote.generation and team.self_id == remote.researcher_session.researcher_id, team.synchronized, team.members.size(), team.sequence, team._blocked),
		_channel("chat", chat, not chat._url.is_empty(), shared, known and chat.authority_id == remote.authority_id and chat.generation == remote.generation and chat.profile == remote.researcher_session, chat.synchronized, chat.messages.size(), chat.sequence, chat._blocked)]
	return observation

static func project(observation: Dictionary) -> Dictionary:
	# Inputs come only from observe(); tests can exercise transport states without a TCP claim.
	var result: Dictionary = {"schema_version": "1.0", "kind": "session_readiness", "mode": observation.mode,
		"endpoint": observation.endpoint, "transport": observation.transport, "identity": observation.identity.duplicate(true),
		"authority_id": observation.authority_id, "generation": observation.generation,
		"state": "offline", "can_operate_remote": false, "channels": [],
		"verification": "local_observation_only", "live_lan_acceptance": "unverified"}
	var world_ready := false
	var all_ready := true
	for id: String in CHANNELS:
		var input: Dictionary = {}
		for item: Dictionary in observation.channels:
			if item.id == id: input = item
		var row: Dictionary = {"id": id, "label": LABELS[id], "state": "offline", "cache_count": 0, "cursor": 0, "attempts": 0, "issue": "", "hint": "Offline play uses one local authority.", "can_retry": false}
		if not input.is_empty():
			row.cache_count = input.cache_count
			row.cursor = input.cursor
			row.attempts = mini(int(input.attempts), 999)
			# Never copy free-form status, close reasons, headers, paths or payloads.
			row.issue = input.issue if not ConnectionHealth.hint(input.issue).is_empty() else ""
			row.hint = ConnectionHealth.hint(row.issue)
			if not input.configured:
				row.state = "configuration_error" if row.issue in ["address", "trust", "credential"] else "unconfigured"
				if row.hint.is_empty(): row.hint = "Connect through the shared launcher or your private LAN bundle."
			elif id != "world" and not world_ready:
				row.state = "waiting_world"
				row.hint = "Waiting for the world connection. Any retained data is a cache."
			elif not input.eligible:
				row.state = "not_shared"
				row.hint = "This backend session has no shared researcher identity. Use an individual shared bundle."
			elif input.blocked:
				row.state = "blocked"
			elif input.transport_state == WebSocketPeer.STATE_OPEN and input.validated and input.scope_matches:
				row.state = "ready"
				row.issue = ""
				row.hint = "Current validated data on an open connection."
			elif input.transport_state == WebSocketPeer.STATE_CONNECTING:
				row.state = "connecting"
				if row.hint.is_empty(): row.hint = "Waiting for the host connection. A configured address does not establish readiness."
			elif input.transport_state == WebSocketPeer.STATE_OPEN:
				row.state = "synchronizing"
				row.hint = "Waiting for a validated baseline in the current world generation."
			else:
				row.state = "cached" if row.cache_count > 0 else "disconnected"
				if row.hint.is_empty(): row.hint = ConnectionHealth.hint("disconnected")
			row.can_retry = input.configured and row.state != "ready" and (id in ["world", "regions"] or (world_ready and input.eligible))
		if id == "world": world_ready = row.state == "ready"
		if row.state not in ["ready", "not_shared"]: all_ready = false
		result.channels.append(row)
	if observation.mode != "offline":
		result.state = ("ready" if all_ready else "partial") if world_ready else ("cached" if not observation.identity.is_empty() else "not_connected")
	result.can_operate_remote = world_ready and observation.identity.get("role", "") == "operator"
	return result

static func snapshot(adapter: LocalWorldAdapter) -> Dictionary:
	return project(observe(adapter))

static func retry(adapter: LocalWorldAdapter, channel: String) -> bool:
	if not adapter is RemoteWorldAdapter or channel not in CHANNELS: return false
	var allowed := false
	for row: Dictionary in snapshot(adapter).channels:
		if row.id == channel: allowed = row.can_retry
	if not allowed: return false
	match channel:
		"world": adapter.retry_world()
		"regions": adapter.region_feed.rejoin()
		"presence": adapter.team_feed.rejoin()
		"chat": adapter.chat_feed.rejoin()
	return true

static func report(adapter: LocalWorldAdapter) -> String:
	return JSON.stringify(snapshot(adapter), "  ")
