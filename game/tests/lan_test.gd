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
	var output: String = ProjectSettings.globalize_path("res://") + "../artifacts/lan/"
	var fixture: Dictionary = Seed.read_json(output + "two_clients.json")
	check(fixture.has("network"), "authenticated LAN ASGI two-client evidence exists")
	if not fixture.has("network"):
		get_tree().quit(1)
		return
	var url: String = fixture.network.endpoint
	var fingerprint: String = FileAccess.get_file_as_string(output + "certificate_sha256.txt")
	var token := "synthetic_client_token_123456789012345"
	var plan: Dictionary = BackendEndpoint.plan(url, token, output + "fixture.crt", fingerprint)
	check(plan.error.is_empty() and plan.tls is TLSOptions, "private WSS endpoint accepts the explicitly trusted certificate")
	if not plan.error.is_empty():
		get_tree().quit(1)
		return
	check(not plan.tls.is_unsafe_client() and plan.tls.get_common_name_override().is_empty() and plan.tls.get_trusted_ca_chain() != null, "TLS verifies the certificate and endpoint without bypass or name override")
	for host: String in ["10.1.2.3", "172.16.0.2", "172.31.255.254", "192.168.1.2"]:
		check(BackendEndpoint.kind("wss://" + host + ":8765/v1/worlds/district-zero/stream") == "lan_tls", "private endpoint accepted: " + host)
	for host: String in ["8.8.8.8", "0.0.0.0", "127.0.0.1", "169.254.1.1", "172.32.1.2", "100.64.0.1", "192.0.2.1", "192.168.01.2", "team.local", "user@192.168.50.10"]:
		check(BackendEndpoint.kind("wss://" + host + ":8765/v1/worlds/district-zero/stream").is_empty(), "unsafe or ambiguous host refused: " + host)
	for invalid: String in [url.replace("wss://", "ws://"), url + "?token=hidden", url + "#fragment", url.replace(":8765", ":08765"), url.replace(":8765", ":443"), url.replace("/stream", "/stream/"), url.replace(":8765", "")]:
		check(not BackendEndpoint.plan(invalid, token, output + "fixture.crt", fingerprint).error.is_empty(), "ambiguous endpoint fails closed")
	check(not BackendEndpoint.plan(url, "", output + "fixture.crt", fingerprint).error.is_empty(), "LAN cannot fall back to anonymous local authority")
	check(not BackendEndpoint.plan(url, token, output + "fixture.crt", "0".repeat(64)).error.is_empty(), "changed certificate fingerprint is refused")
	check(not BackendEndpoint.plan(url, token).error.is_empty(), "missing trust material is refused")
	check(BackendEndpoint.plan("ws://127.0.0.1:8765/v1/worlds/district-zero/stream").error.is_empty(), "existing loopback default remains available")
	var team := TeamPresence.new()
	team.configure(url, PackedStringArray())
	check(team._url.is_empty(), "team channel cannot use WSS without verified TLS options")
	team.configure(url, PackedStringArray(), TLSOptions.client_unsafe())
	check(team._url.is_empty(), "team channel rejects unsafe TLS options")
	team.configure(url, PackedStringArray(["Authorization: Bearer " + token]), plan.tls)
	check(team._url.ends_with("/v1/team/stream") and team._tls_options == plan.tls, "team stream retains verified transport on reconnect")
	team.close()
	check(team._url.is_empty() and team._headers.is_empty() and team._tls_options == null, "closing the team clears credentials and transport")
	var remote := RemoteWorldAdapter.new()
	remote.load_world(Seed.read_json("res://data/world_seed.json"))
	remote._handle(fixture.viewer)
	var before: Dictionary = remote.snapshot()
	check(remote.connected and not remote.can_mutate() and remote.researcher_session.researcher_id == "researcher-sam", "LAN viewer receives confirmed shared world with read-only domain permissions")
	remote.team_feed.handle(fixture.viewer_team)
	check(remote.team_feed.synchronized and remote.team_feed.members.size() == 2 and remote.snapshot() == before, "LAN team baseline shows two identities without world mutation")
	check(not remote.open(url, token, output + "fixture.crt", "0".repeat(64)) and not remote.connected and remote.team_feed.members.is_empty(), "invalid reconnect closes the prior session and hides stale teammates")
	check(remote.snapshot() == before and not remote.can_mutate(), "failed connection preserves confirmed cache without granting authority")
	remote.dispose()
	print("LAN: %d checks, %d failures" % [checks, failures])
	get_tree().quit(1 if failures else 0)
