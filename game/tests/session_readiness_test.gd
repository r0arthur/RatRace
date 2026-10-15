extends Node

const Seed = preload("res://scripts/data/world_seed.gd")
var checks := 0
var failures := 0
var output: String = ProjectSettings.globalize_path("res://") + "../artifacts/session_readiness/"

func check(ok: bool, description: String) -> void:
	checks += 1
	if ok: print("PASS ", description)
	else:
		failures += 1
		push_error("FAIL " + description)

func row(data: Dictionary, id: String) -> Dictionary:
	for item: Dictionary in data.channels:
		if item.id == id: return item
	return {}

func open_observation(remote: RemoteWorldAdapter) -> Dictionary:
	var observed: Dictionary = SessionReadiness.observe(remote)
	for item: Dictionary in observed.channels: item.transport_state = WebSocketPeer.STATE_OPEN
	return observed

func _ready() -> void:
	WorldService.set_paused(true)
	call_deferred("_run")

func _run() -> void:
	var local: Dictionary = SessionReadiness.snapshot(WorldService.adapter)
	check(local.state == "offline" and local.channels.size() == 4 and not local.can_operate_remote, "offline status has four bounded channels and grants no remote authority")
	check(not SessionReadiness.retry(WorldService.adapter, "world"), "offline status cannot create a remote connection")
	var fixture: Dictionary = Seed.read_json(output + "channels.json")
	var remote := RemoteWorldAdapter.new()
	remote.load_world(Seed.read_json("res://data/world_seed.json"))
	var pending: Dictionary = SessionReadiness.snapshot(remote)
	check(pending.identity.is_empty() and not pending.can_operate_remote and pending.state == "not_connected", "unconfirmed backend does not advertise its default local operator identity")
	remote._url = "ws://127.0.0.1:8765/v1/worlds/district-zero/stream"
	remote.region_feed._url = "ws://127.0.0.1:8765/v1/regions/stream"
	remote.team_feed._url = "ws://127.0.0.1:8765/v1/team/stream"
	remote.chat_feed._url = "ws://127.0.0.1:8765/v1/team/chat/stream"
	remote._headers = PackedStringArray(["Authorization: Bearer SYNTHETIC_PRIVATE_HEADER_M21"])
	remote._handle(fixture.viewer_world)
	remote.region_feed.set_interest(["region-harbor-reach"])
	remote.region_feed._handle(fixture.regions)
	remote.team_feed.handle(fixture.viewer_presence)
	remote.chat_feed.handle(fixture.chat)
	var saved: Dictionary = remote.snapshot()
	var cached: Dictionary = SessionReadiness.snapshot(remote)
	check(cached.state == "cached" and row(cached, "world").state == "cached" and not cached.can_operate_remote, "recorded validated snapshots on closed sockets are caches, not live readiness")
	check(row(cached, "regions").state == "waiting_world" and row(cached, "chat").state == "waiting_world", "subordinate readiness waits for the current world connection")
	check(cached.identity.researcher_id == "researcher-sam" and cached.identity.role == "viewer", "cached identity comes from the authenticated world profile")
	var observed: Dictionary = open_observation(remote)
	var ready: Dictionary = SessionReadiness.project(observed)
	check(ready.state == "ready" and not ready.can_operate_remote, "synthetic open-transport observation allows viewer communication readiness without world operation")
	check(ready.live_lan_acceptance == "unverified" and ready.verification == "local_observation_only", "even all-ready channels cannot certify two-machine LAN acceptance")
	for id: String in SessionReadiness.CHANNELS:
		check(row(ready, id).state == "ready" and not row(ready, id).can_retry, "current validated " + id + " channel needs no retry")
	for id: String in SessionReadiness.CHANNELS:
		var partial: Dictionary = observed.duplicate(true)
		row(partial, id).validated = false
		var state: Dictionary = SessionReadiness.project(partial)
		check(row(state, id).state == "synchronizing" and state.state != "ready", "open " + id + " socket without a validated baseline is not ready")
		if id != "world": check(row(state, "world").state == "ready", "failure of " + id + " preserves world readiness")
	for id: String in ["regions", "presence", "chat"]:
		var wrong_scope: Dictionary = observed.duplicate(true)
		row(wrong_scope, id).scope_matches = false
		check(row(SessionReadiness.project(wrong_scope), id).state == "synchronizing", "stale " + id + " authority/generation/identity cannot appear ready")
	var connecting: Dictionary = observed.duplicate(true)
	row(connecting, "world").transport_state = WebSocketPeer.STATE_CONNECTING
	check(row(SessionReadiness.project(connecting), "world").state == "connecting", "configured address and pending handshake are visibly distinct")
	var blocked: Dictionary = observed.duplicate(true)
	row(blocked, "chat").blocked = true
	row(blocked, "chat").issue = "replaced"
	var block_status: Dictionary = SessionReadiness.project(blocked)
	check(row(block_status, "chat").state == "blocked" and row(block_status, "chat").can_retry and block_status.state == "partial", "duplicate chat identity shows explicit takeover recovery without disabling other channels")
	var operator: Dictionary = observed.duplicate(true)
	operator.identity.role = "operator"
	check(SessionReadiness.project(operator).can_operate_remote and remote.snapshot() == saved, "operator availability is a read-only projection, not a role or world mutation")
	var non_shared: Dictionary = observed.duplicate(true)
	non_shared.mode = "backend_local"
	non_shared.identity = {"researcher_id": "human-local", "role": "operator"}
	row(non_shared, "presence").eligible = false
	row(non_shared, "chat").eligible = false
	check(row(SessionReadiness.project(non_shared), "chat").state == "not_shared" and not row(SessionReadiness.project(non_shared), "chat").can_retry, "local backend identity cannot rejoin shared channels")
	for issue: String in ["address", "credential", "trust", "protocol", "timeout", "session_policy", "connect_failed", "send", "resync"]:
		check(not ConnectionHealth.hint(issue).is_empty(), "actionable bounded guidance exists for " + issue)
	var health := ConnectionHealth.new()
	health.start(ERR_CANT_CONNECT)
	check(health.phase == "failed" and health.issue == "connect_failed" and health.attempts == 1, "immediate connection failure is retained before any baseline exists")
	health.attempts = 999
	health.start(OK)
	health.observe(WebSocketPeer.new())
	check(health.phase == "failed" and health.attempts == 999, "closed-before-first-packet failure is observed and attempt count stays bounded")
	health.issue = "session_policy"
	health.stop("Team disconnected")
	check(health.issue == "session_policy", "generic disconnect cannot erase a known policy refusal")
	health.confirm()
	check(health.issue.is_empty() and health.phase == "ready", "valid baseline clears the previous connection issue")
	remote.status = "SYNTHETIC_PRIVATE_STATUS_M21"
	remote.chat_feed.status = "SYNTHETIC_PRIVATE_CHAT_STATUS_M21"
	remote.chat_feed.health.stop("SYNTHETIC_PRIVATE_CLOSE_REASON_M21")
	var report: String = SessionReadiness.report(remote)
	check(not "SYNTHETIC_PRIVATE" in report and not "Authorization" in report and not "SYNTHETIC_PRIVATE_CHAT_M21" in report and report.length() < 12000, "public status omits raw errors, headers and chat content with a fixed-size projection")
	check(not SessionReadiness.retry(remote, "invented") and not SessionReadiness.retry(remote, "chat"), "unknown and world-disconnected retry requests are refused")
	var chat_before: Array = remote.chat_feed.messages.duplicate(true)
	var presence_before: Dictionary = remote.team_feed.members.duplicate(true)
	check(SessionReadiness.retry(remote, "regions") and remote.region_feed._retry == 0.0 and remote.region_feed.interest == ["region-harbor-reach"], "region retry retains selection and schedules only a regional reconnect")
	check(remote.connected and remote.chat_feed.messages == chat_before and remote.team_feed.members == presence_before and remote.snapshot() == saved, "region recovery preserves world, chat, presence and domain state")
	remote.chat_feed.rejoin()
	check(remote.connected and remote.team_feed.members == presence_before and remote.chat_feed.messages == chat_before, "chat rejoin leaves other channels and confirmed chat history intact")
	remote.team_feed._blocked = true
	remote.team_feed.set_world(remote.authority_id, remote.generation + 1, remote.researcher_session)
	check(not remote.team_feed._blocked, "a new world generation releases a prior presence takeover block")
	remote._pending["test-lost-command"] = {}
	remote._queue.append({"request_id": "test-lost-command"})
	check(SessionReadiness.retry(remote, "world") and not remote.connected and remote._pending.is_empty() and remote._queue.is_empty(), "world retry cancels unconfirmed commands and schedules a fresh handshake")
	check(remote.chat_feed.messages == chat_before and remote.snapshot() == saved and remote._headers.size() == 1 and remote.region_feed.rows.size() == 1, "world retry preserves confirmed caches and private connection configuration")
	remote.open("wss://SYNTHETIC_PRIVATE_URL_M21@8.8.8.8:8765/v1/worlds/district-zero/stream", "SYNTHETIC_PRIVATE_TOKEN_M21", "/private/SYNTHETIC_PRIVATE_PATH_M21")
	var invalid: Dictionary = SessionReadiness.snapshot(remote)
	check(row(invalid, "world").state == "configuration_error" and not row(invalid, "world").can_retry and invalid.endpoint.is_empty(), "invalid configured endpoint cannot be retried or echoed")
	check(not "SYNTHETIC_PRIVATE" in SessionReadiness.report(remote) and remote.snapshot() == saved, "configuration rejection preserves domain cache and redacts private arguments")
	var lan_url := "wss://192.168.50.10:8765/v1/worlds/district-zero/stream"
	remote.open(lan_url)
	check(row(SessionReadiness.snapshot(remote), "world").issue == "credential", "local LAN credential failure has a specific safe recovery hint")
	remote.open(lan_url, "synthetic_individual_credential_1234567890", "/private/SYNTHETIC_PRIVATE_CERT_M21", "0".repeat(64))
	check(row(SessionReadiness.snapshot(remote), "world").issue == "trust" and not "SYNTHETIC_PRIVATE" in SessionReadiness.report(remote), "local missing-trust failure is diagnosed without exposing the certificate path")
	var file := FileAccess.open(output + "observations.json", FileAccess.WRITE)
	file.store_string(JSON.stringify({"transport_note": "Open states are synthetic model inputs; real captured sockets were ASGI in-process", "offline": local, "cached": cached, "synthetic_ready": ready, "synthetic_blocked": block_status, "invalid_configuration": invalid}, "  "))
	file.close()
	remote.close()
	print("SESSION_READINESS_TESTS ", checks, " checks, ", failures, " failures")
	get_tree().quit(0 if failures == 0 else 1)
