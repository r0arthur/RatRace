extends Node

const Remote = preload("res://scripts/core/remote_world_adapter.gd")
const Seed = preload("res://scripts/data/world_seed.gd")
var checks := 0
var failures := 0

func _ready() -> void:
	call_deferred("_run")

func _check(ok: bool, description: String) -> void:
	checks += 1
	if not ok:
		failures += 1
		push_error("FAIL " + description)
	else: print("PASS ", description)

func _run() -> void:
	var remote := Remote.new()
	_check(remote.load_world(Seed.read_json("res://data/world_seed.json")).is_empty(), "cache seed loads")
	var seed: Dictionary = remote.snapshot()
	remote.step()
	_check(remote.snapshot() == seed, "remote cache cannot advance simulation")
	_check(remote.submit_action({"action_id": "test"}).reason_code == "backend_disconnected_read_only", "disconnected mutations are denied")
	_check(not remote.open("ws://192.168.1.1:8765/stream"), "non-loopback backend rejected")
	_check(not remote.open("ws://127.0.0.1:8765@public.example/v1/worlds/district-zero/stream"), "userinfo cannot disguise an external backend")
	var path: String = ProjectSettings.globalize_path("res://") + "../artifacts/backend/contract_fixture.json"
	var packet: Dictionary = Seed.read_json(path)
	_check(not packet.is_empty(), "real backend wire fixture exists")
	if packet.is_empty():
		get_tree().quit(1)
		return
	packet["kind"] = "snapshot"
	remote._handle(packet)
	_check(remote.connected, "real backend snapshot is accepted")
	_check(remote.revision == int(packet.snapshot.revision), "revision matches backend")
	_check(remote.sim_time == int(packet.snapshot.sim_time), "clock matches backend")
	_check(remote.events.size() == packet.snapshot.events.size(), "committed events match backend")
	_check(remote.society.tickets.size() == packet.snapshot.society.tickets.size(), "service tickets match backend")
	_check(remote.companies.state.employees.size() == 56, "company identities are preserved")
	_check(remote.get_entity("CIV-001").facility_type == "traditional", "traditional facility remains conventional")
	var active: Dictionary = remote.snapshot()
	remote.step()
	_check(remote.snapshot() == active, "loaded cache also cannot advance")
	var invalid: Dictionary = packet.duplicate(true)
	invalid.snapshot.revision = -1
	remote._handle(invalid)
	_check(remote.snapshot() == active, "invalid snapshot does not change cached world")
	_check(not remote.connected, "invalid state disconnects and becomes read-only")
	remote._handle(packet)
	_check(remote.connected, "reconnect resynchronizes")
	var stale: Dictionary = packet.duplicate(true)
	stale.generation = int(packet.generation) - 1
	stale.snapshot = seed
	remote._handle(stale)
	_check(remote.revision == int(packet.snapshot.revision), "old generation cannot roll back a resynchronized cache")
	remote._handle({"kind": "resync_required", "schema_version": "1.0"})
	_check(not remote.connected and remote.snapshot() == active, "cursor gap freezes cached state and reconnects")
	remote._handle(packet)
	var restarted: Dictionary = packet.duplicate(true)
	restarted.authority_id = "new-authority"
	restarted.generation = 0
	restarted.snapshot = seed
	remote._handle(restarted)
	_check(remote.revision == 0 and remote.events.is_empty(), "new authority can reset a higher revision")
	_check(not remote.restore(active).is_empty(), "direct cache restore is denied")
	remote.close()
	WorldService.use_local()
	WorldService.set_paused(true)
	_check(WorldService.authority_mode == "local", "offline authority can be selected explicitly")
	var before: int = WorldService.adapter.tick
	WorldService.adapter.step()
	_check(WorldService.adapter.tick == before + 1, "offline adapter still simulates")
	print("REMOTE_ADAPTER_TESTS ", checks, " checks, ", failures, " failures")
	get_tree().quit(0 if failures == 0 else 1)
