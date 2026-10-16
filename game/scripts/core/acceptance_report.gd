class_name AcceptanceReport
extends RefCounted

const MAX_BYTES := 32768
const Fixture = preload("res://scripts/builder/builder_fixture.gd")
const CHANNELS: Array = ["world", "regions", "presence", "chat"]
const CHECKS: Array = ["bundle_valid", "run_budget", "trusted_tls", "world", "regions", "presence", "chat", "scope_consistency", "peer_presence", "own_chat_marker", "peer_chat_marker", "viewer_mutation_refused", "reconnect_world", "reconnect_regions", "reconnect_presence", "reconnect_chat", "http_missing_credential", "http_bad_credential", "http_wrong_host", "http_wrong_origin", "ws_missing_world", "ws_missing_regions", "ws_missing_presence", "ws_missing_chat", "ws_wrong_origin", "untrusted_certificate", "unlisted_peer", "physical_two_machines"]
const PAIR_CHECKS: Array = ["same_run_scope", "distinct_roles", "reciprocal_observations", "reconnect_scopes", "client_results", "same_revision_snapshot", "real_network_both", "distinct_network_sources", "unlisted_peer", "physical_two_machines"]
const REASONS: Array = ["", "not_attempted", "local_only", "asgi_only", "synthetic_only", "requires_external_peer", "manual_verification", "operator_not_probed", "peer_not_observed", "deadline", "invalid_packet", "scope_changed", "refusal_not_observed", "unknown_failure", "packet_limit", "frame_limit", "unexpected_identity", "unexpected_session", "digest_conflict", "redirect_refused", "network_unavailable", "tls_verification", "http_status", "auth_refused", "peer_address", "run_mismatch", "role_mismatch", "reciprocal_missing", "revision_mismatch", "same_source", "client_failed", "marker_rejected", "delivery_unconfirmed"]
const CLIENT_FIELDS: Array = ["schema_version", "kind", "report_id", "run_id", "node_label", "transport", "endpoint", "certificate_sha256", "researcher", "peer_id", "peer_report_id", "source_ip", "tls_version", "scopes", "reconnect_scopes", "checks", "outcome", "authenticity", "checksum"]
const PAIR_FIELDS: Array = ["schema_version", "kind", "left_report_id", "right_report_id", "checks", "outcome", "authenticity", "checksum"]

static func matches(value: Variant, expression: String) -> bool:
	if not value is String: return false
	var pattern := RegEx.new()
	pattern.compile(expression)
	var matched := pattern.search(value)
	# PCRE's $ may match before a final newline; require the entire value.
	return matched != null and matched.get_start() == 0 and matched.get_end() == value.length()

static func private_ip(value: Variant) -> bool:
	if not value is String: return false
	var parts: PackedStringArray = value.split(".")
	if parts.size() != 4: return false
	for part: String in parts:
		if not part.is_valid_int() or str(part.to_int()) != part or part.to_int() < 0 or part.to_int() > 255: return false
	return parts[0] == "10" or (parts[0] == "172" and parts[1].to_int() >= 16 and parts[1].to_int() <= 31) or (parts[0] == "192" and parts[1] == "168")

static func endpoint_ok(value: Variant) -> bool:
	if not value is String or value.length() > 200: return false
	if not matches(value, "^wss://[0-9.]+:[0-9]+/v1/worlds/district-zero/stream$"): return false
	var host_port: PackedStringArray = value.trim_prefix("wss://").get_slice("/", 0).split(":")
	var port := host_port[1].to_int()
	return private_ip(host_port[0]) and str(port) == host_port[1] and port >= 1024 and port <= 65535

static func outcome(checks: Array) -> String:
	var pending := false
	for row: Dictionary in checks:
		if row.status == "failed": return "failed"
		if row.status == "not_run": pending = true
	return "incomplete" if pending else "passed"

static func results_ok(value: Variant, inventory: Array) -> bool:
	if not value is Array or value.size() != inventory.size(): return false
	for i: int in range(inventory.size()):
		var row: Variant = value[i]
		if not Fixture.closed(row, ["id", "status", "reason"]): return false
		if row.id != inventory[i] or row.status not in ["passed", "failed", "not_run"] or row.reason not in REASONS: return false
		if (row.status == "passed") != (row.reason == ""): return false
		if row.id in ["unlisted_peer", "physical_two_machines"] and row.status != "not_run": return false
	return true

static func scope_list_ok(value: Variant) -> bool:
	if not value is Array or value.size() > 4: return false
	var seen: Array = []
	for scope: Variant in value:
		if not Fixture.closed(scope, ["channel", "authority_id", "generation", "cursor", "snapshot_digest"]): return false
		if scope.channel not in CHANNELS or scope.channel in seen: return false
		seen.append(scope.channel)
		if not matches(scope.authority_id, "^[a-f0-9]{8}-[a-f0-9]{4}-[a-f0-9]{4}-[a-f0-9]{4}-[a-f0-9]{12}$"): return false
		for key: String in ["generation", "cursor"]:
			if not scope[key] is int or scope[key] < 0 or scope[key] > 2147483647: return false
		if scope.channel == "world":
			if not matches(scope.snapshot_digest, "^[a-f0-9]{64}$"): return false
		elif scope.snapshot_digest != "": return false
	return true

static func result_map(report: Dictionary) -> Dictionary:
	var result: Dictionary = {}
	for row: Dictionary in report.checks: result[row.id] = row
	return result

static func scopes_map(scopes: Array) -> Dictionary:
	var result: Dictionary = {}
	for scope: Dictionary in scopes: result[scope.channel] = scope
	return result

static func scope_keys(report: Dictionary) -> Array:
	var result: Array = []
	for scope: Dictionary in report.scopes + report.reconnect_scopes:
		var key: Array = [scope.authority_id, scope.generation]
		if key not in result: result.append(key)
	return result

static func client_ok(data: Dictionary) -> bool:
	for key: String in ["report_id", "run_id"]:
		if not matches(data[key], "^[a-f0-9]{32}$"): return false
	if not matches(data.node_label, "^[A-Za-z0-9][A-Za-z0-9_-]{0,31}$") or data.transport not in ["local_files_only", "in_process_asgi", "synthetic", "real_network"]: return false
	if not endpoint_ok(data.endpoint) or not matches(data.certificate_sha256, "^[a-f0-9]{64}$"): return false
	if not Fixture.closed(data.researcher, ["researcher_id", "role"]) or not matches(data.researcher.researcher_id, "^researcher-[a-z0-9-]{1,40}$") or data.researcher.role not in ["operator", "viewer"]: return false
	if not matches(data.peer_id, "^researcher-[a-z0-9-]{1,40}$") or data.peer_id == data.researcher.researcher_id or not matches(data.peer_report_id, "^([a-f0-9]{32})?$"): return false
	if data.source_ip != "" and not private_ip(data.source_ip): return false
	if data.tls_version not in ["", "TLSv1.2", "TLSv1.3"] or not scope_list_ok(data.scopes) or not scope_list_ok(data.reconnect_scopes): return false
	var checks := result_map(data)
	if data.transport != "real_network" and (data.source_ip != "" or data.tls_version != "" or checks.trusted_tls.status != "not_run" or checks.untrusted_certificate.status != "not_run"): return false
	if checks.peer_chat_marker.status == "passed" and data.peer_report_id == "": return false
	if checks.trusted_tls.status == "passed" and (data.source_ip == "" or data.tls_version == ""): return false
	for prefix: String in ["", "reconnect_"]:
		var scopes := scopes_map(data.scopes if prefix == "" else data.reconnect_scopes)
		for channel: String in CHANNELS:
			if checks[prefix + channel].status == "passed" and not scopes.has(channel): return false
	if checks.scope_consistency.status == "passed":
		if data.scopes.size() != 4: return false
		var first: Dictionary = data.scopes[0]
		for scope: Dictionary in data.scopes:
			if scope.authority_id != first.authority_id or scope.generation != first.generation: return false
	return true

static func checksum(data: Dictionary) -> String:
	var payload: Dictionary = data.duplicate(true)
	payload.erase("checksum")
	return JSON.stringify(payload, "", true).sha256_text()

static func valid(data: Variant) -> bool:
	if not data is Dictionary: return false
	var client: bool = data.get("kind") == "lan_acceptance_client"
	if not Fixture.closed(data, CLIENT_FIELDS if client else PAIR_FIELDS): return false
	if data.schema_version != "1.0" or data.kind != ("lan_acceptance_client" if client else "lan_acceptance_pair") or data.authenticity != "unsigned_observation": return false
	if not matches(data.checksum, "^[a-f0-9]{64}$") or not results_ok(data.checks, CHECKS if client else PAIR_CHECKS): return false
	if data.outcome != outcome(data.checks): return false
	if client:
		if not client_ok(data): return false
	elif not matches(data.left_report_id, "^[a-f0-9]{32}$") or not matches(data.right_report_id, "^[a-f0-9]{32}$"): return false
	return data.checksum == checksum(data) and JSON.stringify(data, "", true).to_utf8_buffer().size() <= MAX_BYTES

static func decode(bytes: PackedByteArray) -> Dictionary:
	if bytes.size() > MAX_BYTES: return {"error": "Report exceeds the 32 KiB limit."}
	var text := bytes.get_string_from_utf8()
	if text.to_utf8_buffer() != bytes or not AcceptanceReportJSON.new().accepts(text): return {"error": "Invalid report JSON; duplicate keys and non-integer numbers are refused."}
	var data: Variant = TeamSessionReport.normalize(JSON.parse_string(text))
	# Python's Scope model supplies this sole optional default before hashing.
	if data is Dictionary and data.get("kind") == "lan_acceptance_client":
		for key: String in ["scopes", "reconnect_scopes"]:
			if data.get(key) is Array:
				for scope: Variant in data[key]:
					if scope is Dictionary and not scope.has("snapshot_digest"): scope.snapshot_digest = ""
	if not valid(data): return {"error": "Report checksum, shape or observations are inconsistent."}
	return {"error": "", "data": data}

static func read_path(path: String) -> Dictionary:
	var file := FileAccess.open(path, FileAccess.READ)
	if file == null: return {"error": "Unable to open report."}
	if file.get_length() > MAX_BYTES:
		file.close()
		return {"error": "Report exceeds the 32 KiB limit."}
	var bytes := file.get_buffer(MAX_BYTES + 1)
	file.close()
	return decode(bytes)

static func _check(id: String, status: String, reason: String = "") -> Dictionary:
	return {"id": id, "status": status, "reason": reason}

static func _binary(id: String, ok: bool, reason: String) -> Dictionary:
	return _check(id, "passed" if ok else "failed", "" if ok else reason)

# Mirror the public Python comparison; a failed join is a recorded failure, whereas
# a summary that disagrees with its sources is an invalid import.
static func compare(left: Dictionary, right: Dictionary) -> Dictionary:
	if not valid(left) or not valid(right) or left.kind != "lan_acceptance_client" or right.kind != "lan_acceptance_client": return {}
	var scopes := scope_keys(left)
	for key: Array in scope_keys(right):
		if key not in scopes: scopes.append(key)
	var same: bool = left.run_id == right.run_id and left.endpoint == right.endpoint and left.certificate_sha256 == right.certificate_sha256 and left.scopes.size() == 4 and right.scopes.size() == 4 and scopes.size() == 1
	var checks: Array = [_binary("same_run_scope", same, "run_mismatch")]
	checks.append(_binary("distinct_roles", left.researcher.researcher_id != right.researcher.researcher_id and left.researcher.role != right.researcher.role, "role_mismatch"))
	checks.append(_binary("reciprocal_observations", left.report_id != right.report_id and left.peer_id == right.researcher.researcher_id and right.peer_id == left.researcher.researcher_id and left.peer_report_id == right.report_id and right.peer_report_id == left.report_id and left.node_label != right.node_label, "reciprocal_missing"))
	var reconnected := same
	var client_failed := false
	var client_pending := false
	for report: Dictionary in [left, right]:
		if report.reconnect_scopes.size() != 4: reconnected = false
		for row: Dictionary in report.checks:
			if row.id.begins_with("reconnect_") and row.status != "passed": reconnected = false
			if row.id in ["unlisted_peer", "physical_two_machines"] or row.reason == "operator_not_probed": continue
			if row.status == "failed": client_failed = true
			if row.status == "not_run": client_pending = true
	checks.append(_binary("reconnect_scopes", reconnected, "scope_changed"))
	checks.append(_check("client_results", "failed" if client_failed else ("not_run" if client_pending else "passed"), "client_failed" if client_failed else ("not_attempted" if client_pending else "")))
	var lw: Dictionary = scopes_map(left.scopes).get("world", {})
	var rw: Dictionary = scopes_map(right.scopes).get("world", {})
	if same and not lw.is_empty() and not rw.is_empty() and lw.cursor == rw.cursor:
		checks.append(_binary("same_revision_snapshot", lw.snapshot_digest == rw.snapshot_digest, "digest_conflict"))
	else: checks.append(_check("same_revision_snapshot", "not_run", "revision_mismatch"))
	var live: bool = left.transport == "real_network" and right.transport == "real_network"
	checks.append(_check("real_network_both", "passed" if live else "not_run", "" if live else ("asgi_only" if "in_process_asgi" in [left.transport, right.transport] else "local_only")))
	checks.append(_binary("distinct_network_sources", left.source_ip != "" and right.source_ip != "" and left.source_ip != right.source_ip, "same_source") if live else _check("distinct_network_sources", "not_run", "local_only"))
	checks.append(_check("unlisted_peer", "not_run", "requires_external_peer"))
	checks.append(_check("physical_two_machines", "not_run", "manual_verification"))
	var result: Dictionary = {"schema_version": "1.0", "kind": "lan_acceptance_pair", "left_report_id": left.report_id, "right_report_id": right.report_id, "checks": checks, "outcome": outcome(checks), "authenticity": "unsigned_observation"}
	result.checksum = checksum(result)
	return result

static func review(values: Array) -> Dictionary:
	if values.size() == 1 and valid(values[0]) and values[0].kind == "lan_acceptance_client": return {"error": "", "report": values[0].duplicate(true), "sources": []}
	if values.size() != 3: return {"error": "Select one client report, or a paired report and its two client files together."}
	var pair: Dictionary = {}
	var clients: Array = []
	for data: Variant in values:
		if not valid(data): return {"error": "Invalid report observations."}
		if data.kind == "lan_acceptance_pair":
			if not pair.is_empty(): return {"error": "Choose exactly one pair and two client reports."}
			pair = data
		else: clients.append(data)
	if pair.is_empty() or clients.size() != 2: return {"error": "Choose exactly one pair and two client reports."}
	if clients[0].report_id != pair.left_report_id: clients.reverse()
	if clients[0].report_id != pair.left_report_id or clients[1].report_id != pair.right_report_id: return {"error": "Client report IDs do not match the paired report."}
	if clients[0].report_id == clients[1].report_id and clients[0] != clients[1]: return {"error": "Conflicting sources reuse a report ID."}
	if compare(clients[0], clients[1]) != pair: return {"error": "Paired checks disagree with the supplied client observations."}
	return {"error": "", "report": pair.duplicate(true), "sources": clients.duplicate(true)}

static func transport_label(value: String) -> String:
	return {"local_files_only": "Local files only / no network tested", "in_process_asgi": "In-process ASGI / no TCP tested", "synthetic": "Synthetic inputs / no network evidence", "real_network": "Real network / unsigned recorded claim"}[value]

static func summary(report: Dictionary, sources: Array) -> String:
	var lines: Array[String] = ["UNSIGNED ACCEPTANCE RECORD / " + report.outcome.to_upper(), "Checksum and consistency checked; source and deployment remain unverified."]
	var clients: Array = [report] if report.kind == "lan_acceptance_client" else sources
	if report.kind == "lan_acceptance_pair": lines.append("Paired results recomputed from both supplied client reports.")
	for client: Dictionary in clients:
		lines.append("\n%s / recorded %s / %s" % [client.node_label, client.researcher.role, client.researcher.researcher_id])
		lines.append("Recorded transport: " + transport_label(client.transport))
		lines.append("Report: %s / run: %s" % [client.report_id, client.run_id])
		lines.append("Recorded endpoint: " + client.endpoint)
		lines.append("Certificate SHA-256: " + client.certificate_sha256)
		if client.transport == "real_network": lines.append("Recorded source: %s / TLS: %s" % [client.source_ip if client.source_ip != "" else "not observed", client.tls_version if client.tls_version != "" else "not observed"])
		for key: String in ["scopes", "reconnect_scopes"]:
			lines.append("Initial scopes:" if key == "scopes" else "Reconnect scopes:")
			if client[key].is_empty(): lines.append("  Not observed")
			for scope: Dictionary in client[key]:
				lines.append("  %s / %s / generation %d / cursor %d" % [scope.channel, scope.authority_id, scope.generation, scope.cursor])
				if scope.channel == "world": lines.append("  Snapshot SHA-256: " + scope.snapshot_digest)
	lines.append("\nRECORDED CHECKS")
	for row: Dictionary in report.checks:
		lines.append("%s: %s%s" % [row.id, "PENDING" if row.status == "not_run" else row.status.to_upper(), " / " + row.reason if row.reason != "" else ""])
	if report.kind == "lan_acceptance_pair":
		for client: Dictionary in clients:
			lines.append("\nCLIENT CHECKS / " + client.node_label)
			for row: Dictionary in client.checks:
				lines.append("%s: %s%s" % [row.id, "PENDING" if row.status == "not_run" else row.status.to_upper(), " / " + row.reason if row.reason != "" else ""])
	lines.append("\nMANUAL CHECKS PENDING: physical two machines and unlisted peer.")
	lines.append("Read-only local review. Opening a record does not certify a deployment or change the current session.")
	return "\n".join(lines)
