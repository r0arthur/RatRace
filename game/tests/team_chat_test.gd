extends Node

const Seed = preload("res://scripts/data/world_seed.gd")
var checks := 0
var failures := 0

func check(ok: bool, description: String) -> void:
	checks += 1
	if ok: print("PASS ", description)
	else:
		failures += 1
		push_error("FAIL " + description)

func _ready() -> void:
	call_deferred("_run")

func _run() -> void:
	var output: String = ProjectSettings.globalize_path("res://") + "../artifacts/team_chat/"
	var fixture: Dictionary = Seed.read_json(output + "two_clients.json")
	var remote := RemoteWorldAdapter.new()
	remote.load_world(Seed.read_json("res://data/world_seed.json"))
	remote._handle(fixture.viewer_world)
	var saved: Dictionary = remote.snapshot()
	var chat: TeamChat = remote.chat_feed
	chat.handle(fixture.viewer_initial)
	check(chat.synchronized and chat.messages.is_empty() and chat.can_send() and not remote.can_mutate(), "authenticated viewer can prepare chat while world mutation stays denied")
	var prepared: Dictionary = chat.prepare(fixture.viewer_command.text)
	check(prepared.kind == "chat_send" and not prepared.has("sender") and not prepared.has("role") and prepared.session_id == fixture.viewer_initial.session_id, "outgoing chat claims no sender or role and binds the current session")
	check(chat.messages.is_empty() and not chat.pending.is_empty() and chat.prepare("second").is_empty(), "one pending message is bounded and never appears before confirmation")
	chat.pending = fixture.viewer_command.request_id
	chat.handle(fixture.viewer_first)
	check(chat.messages.size() == 1 and chat.pending.is_empty() and chat.confirmed == fixture.viewer_command.request_id, "actual host receipt confirms the matching viewer request")
	check(chat.messages[0].text == fixture.viewer_command.text and chat.messages[0].sender.role == "viewer", "markup and command-like text stay literal with authenticated attribution")
	chat.handle(fixture.viewer_final)
	check(chat.sequence == 2 and chat.messages.size() == 2 and remote.snapshot() == saved and remote.events.is_empty(), "two authenticated messages cannot alter snapshots or evidence")
	check(not chat.can_send(), "local cooldown remains active after a fast confirmation")
	chat.poll(1.1, true)
	prepared = chat.prepare("A rejected draft stays local")
	var rejected: Dictionary = fixture.viewer_final.duplicate(true)
	rejected.result = {"request_id": prepared.request_id, "status": "rejected", "reason_code": "chat_rate_limited", "message_sequence": 0}
	chat.handle(rejected)
	check(chat.pending.is_empty() and chat.delivery.contains("rejected") and chat.messages.size() == 2, "rejection clears the pending slot without adding unconfirmed text")
	chat.handle(fixture.viewer_first)
	check(chat.sequence == 2 and chat.messages.size() == 2, "older history cannot roll back confirmed messages")
	chat.handle(fixture.viewer_final)
	check(chat.synchronized, "identical history heartbeat is safe")
	var invalid: Dictionary = fixture.viewer_final.duplicate(true)
	invalid.messages[0].text = "rewritten"
	chat.handle(invalid)
	check(not chat.synchronized and chat.messages[0].text == fixture.viewer_command.text, "conflicting same-sequence text preserves the confirmed cache")
	chat.handle(fixture.viewer_final)
	var next: Dictionary = fixture.viewer_final.duplicate(true)
	next.sequence = 3
	var added: Dictionary = next.messages[-1].duplicate(true)
	added.sequence = 3
	added.request_id = "new-request"
	next.messages.append(added)
	next.messages[0].text = "rewrite hidden by advancing sequence"
	chat.handle(next)
	check(not chat.synchronized and chat.sequence == 2, "advancing history cannot rewrite overlapping confirmed messages")
	for corruption: String in ["extra", "digest", "scope", "role", "sender", "sequence", "gap", "text", "length", "control", "receipt", "duplicate", "session"]:
		chat.handle(fixture.viewer_final)
		invalid = fixture.viewer_final.duplicate(true)
		match corruption:
			"extra": invalid.actions = []
			"digest": invalid.configuration_digest = "wrong"
			"scope": invalid.team_id = "public"
			"role": invalid.self.can_mutate = true
			"sender": invalid.messages[0].sender.role = "admin"
			"sequence": invalid.sequence = true
			"gap": invalid.messages[0].sequence = 7
			"text": invalid.messages[0].text = 42
			"length": invalid.messages[0].text = "x".repeat(281)
			"control": invalid.messages[0].text = "\u202espoof"
			"receipt": invalid.result.message_sequence = 2
			"duplicate": invalid.messages[1].request_id = invalid.messages[0].request_id; invalid.messages[1].sender = invalid.messages[0].sender
			"session": invalid.session_id = "invented"
		chat.handle(invalid)
		check(not chat.synchronized and chat.messages.size() == 2 and remote.snapshot() == saved, "invalid " + corruption + " chat packet fails without changing confirmed data")
	chat.handle(fixture.viewer_final)
	for scope: String in ["authority_id", "generation", "self"]:
		invalid = fixture.viewer_final.duplicate(true)
		match scope:
			"authority_id": invalid.authority_id = "foreign"
			"generation": invalid.generation += 1
			"self": invalid.self = fixture.operator_initial.self
		chat.handle(invalid)
		check(chat.synchronized and chat.profile == fixture.viewer_initial.self and chat.sequence == 2, "foreign " + scope + " cannot cross the active chat scope")
	chat.suspend()
	check(not chat.synchronized and chat.messages.size() == 2 and chat.prepare("offline").is_empty() and not chat.send_message("offline"), "disconnected history is readable but outgoing messages are not queued")
	chat.handle(Seed.read_json(output + "reconnected.json"))
	check(chat.synchronized and chat.messages.size() == 2 and chat.session_id != fixture.viewer_final.session_id, "reconnect receives retained history with a fresh session")
	chat.handle({"kind": "chat_replaced"})
	check(chat._blocked and not chat.synchronized and chat.messages.size() == 2, "replacement stops automatic chat takeover and keeps labelled cached history")
	chat.rejoin()
	check(not chat._blocked and chat.pending.is_empty(), "explicit rejoin never replays a pending message")
	chat.set_world(remote.authority_id, remote.generation + 1, remote.researcher_session)
	chat.handle(fixture.viewer_final)
	check(chat.messages.is_empty() and not chat.synchronized, "new generation clears history and fences delayed packets")
	var bounded: Dictionary = Seed.read_json(output + "bounded_history.json")
	chat.set_world(bounded.authority_id, int(bounded.generation), bounded.self)
	chat.handle(bounded)
	check(chat.synchronized and chat.messages.size() == 50 and chat.messages[-1].text.length() == 280, "full maximum-length Unicode history fits the validated bounded client cache")
	check(not TeamChat.valid_text("\u2003") and not TeamChat.valid_text("\u2028") and TeamChat.valid_text("🐀 Ready /reset [b]plain[/b]"), "Unicode blank and line controls are rejected while plain Unicode text remains available")
	chat.configure("ws://8.8.8.8:8765/v1/worlds/district-zero/stream", [])
	check(chat._url.is_empty() and chat.messages.is_empty(), "chat reuses the endpoint boundary and clears cached identity on close")
	remote.close()
	print("TEAM_CHAT_TESTS ", checks, " checks, ", failures, " failures")
	get_tree().quit(0 if failures == 0 else 1)
