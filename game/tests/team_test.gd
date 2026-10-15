extends Node

const Seed = preload("res://scripts/data/world_seed.gd")
var checks := 0
var failures := 0

func _ready() -> void:
	call_deferred("_run")

func check(ok: bool, description: String) -> void:
	checks += 1
	if ok: print("PASS ", description)
	else:
		failures += 1
		push_error("FAIL " + description)

func _run() -> void:
	var output: String = ProjectSettings.globalize_path("res://") + "../artifacts/team/"
	var fixture: Dictionary = Seed.read_json(output + "two_clients.json")
	check(fixture.has("operator_moved") and fixture.has("viewer_world"), "actual two-player pose and world packets exist")
	if not fixture.has("operator_moved"):
		get_tree().quit(1)
		return
	var remote := RemoteWorldAdapter.new()
	remote.load_world(Seed.read_json("res://data/world_seed.json"))
	remote._handle(fixture.operator_world)
	var before: Dictionary = remote.snapshot()
	var feed: TeamPresence = remote.team_feed
	feed.handle(fixture.first)
	check(feed.synchronized and feed.members.size() == 1, "first authenticated teammate receives a bounded baseline")
	feed.handle(fixture.operator_join)
	check(feed.members.size() == 2 and feed.members["researcher-lee"].slot != feed.members["researcher-sam"].slot, "two players have distinct server-assigned slots")
	feed.handle(fixture.operator_moved)
	check(_at(feed.members["researcher-sam"]).is_equal_approx(Vector3(4, 0.2, 20)) and feed.members["researcher-sam"].view == "overhead", "actual viewer pose and view mode are confirmed")
	check(remote.snapshot() == before and remote.events.is_empty(), "presence never mutates domain snapshots or event history")
	var sequence: int = feed.sequence
	feed.handle(fixture.operator_join)
	check(feed.sequence == sequence and _at(feed.members["researcher-sam"]).is_equal_approx(Vector3(4, 0.2, 20)), "older full presence frames cannot roll back player positions")
	feed.handle(fixture.operator_moved)
	check(feed.synchronized and feed.sequence == sequence, "identical heartbeat baseline is safe")
	var forged: Dictionary = fixture.operator_moved.duplicate(true)
	forged.members[0].position[0] += 1
	feed.handle(forged)
	check(not feed.synchronized and feed.members.is_empty() and remote.snapshot() == before, "conflicting same-sequence positions hide avatars without domain changes")
	for corruption: String in ["coordinate", "nan", "bool", "duplicate", "role", "self", "session", "digest", "sequence", "yaw"]:
		feed.handle(fixture.operator_moved)
		var invalid: Dictionary = fixture.operator_moved.duplicate(true)
		invalid.sequence = int(invalid.sequence) + 1
		match corruption:
			"coordinate": invalid.members[0].position[0] = 3001
			"nan": invalid.members[0].position[1] = NAN
			"bool": invalid.members[0].position[0] = true
			"duplicate": invalid.members.append(invalid.members[0])
			"role": invalid.members[0].profile.can_mutate = false
			"self": invalid.self_id = "researcher-missing"
			"session": invalid.members[0].session_id = "unbound"
			"digest": invalid.configuration_digest = "invented"
			"sequence": invalid.members[0].sequence = true
			"yaw": invalid.members[0].yaw = INF
		feed.handle(invalid)
		check(not feed.synchronized and feed.members.is_empty() and remote.snapshot() == before, "invalid " + corruption + " pose fails atomically")
	feed.handle(fixture.operator_moved)
	var foreign: Dictionary = fixture.operator_moved.duplicate(true)
	foreign.authority_id = "other-authority"
	foreign.sequence += 1
	feed.handle(foreign)
	check(feed.synchronized and feed.sequence == sequence, "foreign authority presence cannot replace the current team")
	feed.handle(Seed.read_json(output + "left.json"))
	check(feed.members.size() == 1 and not feed.members.has("researcher-sam"), "departed teammate is removed by a full baseline")
	feed.handle({"schema_version": "1.0", "kind": "team_replaced"})
	check(not feed.synchronized and feed._blocked and feed.members.is_empty(), "replaced session stops automatic takeover and removes peers")
	feed.rejoin()
	check(not feed._blocked and feed.members.is_empty(), "explicit rejoin permits a fresh authenticated connection")
	feed.handle(fixture.operator_moved)
	feed.set_world(remote.authority_id, remote.generation + 1, remote.researcher_session)
	check(feed.members.is_empty() and not feed.synchronized, "world generation change invalidates old team poses")
	remote._handle(fixture.operator_world)
	feed.handle(fixture.operator_moved)
	remote._disconnect("Test disconnect")
	check(feed.members.is_empty() and not feed.synchronized and remote.snapshot() == before, "world disconnect removes ghost avatars while retaining confirmed domain cache")
	remote.close()
	print("TEAM_TESTS ", checks, " checks, ", failures, " failures")
	get_tree().quit(0 if failures == 0 else 1)

func _at(peer: Dictionary) -> Vector3:
	return Vector3(peer.position[0], peer.position[1], peer.position[2])
