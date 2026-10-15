class_name BackendEndpoint
extends RefCounted

const WORLD_PATH := "/v1/worlds/district-zero/stream"

static func private_ipv4(host: String) -> bool:
	var parts: PackedStringArray = host.split(".")
	if parts.size() != 4: return false
	for part: String in parts:
		if not part.is_valid_int() or str(int(part)) != part or int(part) < 0 or int(part) > 255: return false
	return int(parts[0]) == 10 or (int(parts[0]) == 172 and int(parts[1]) >= 16 and int(parts[1]) <= 31) or (int(parts[0]) == 192 and int(parts[1]) == 168)

static func kind(url: String) -> String:
	var secure: bool = url.begins_with("wss://")
	if not secure and not url.begins_with("ws://"): return ""
	var prefix: String = "wss://" if secure else "ws://"
	var origin: String = url.trim_prefix(prefix).get_slice("/", 0)
	var parts: PackedStringArray = origin.split(":")
	if parts.size() != 2 or not parts[1].is_valid_int() or str(int(parts[1])) != parts[1] or int(parts[1]) < (1024 if secure else 1) or int(parts[1]) > 65535 or url != prefix + origin + WORLD_PATH: return ""
	if secure: return "lan_tls" if private_ipv4(parts[0]) else ""
	return "loopback" if parts[0] in ["127.0.0.1", "localhost"] else ""

static func plan(url: String, token: String = "", certificate_path: String = "", fingerprint: String = "") -> Dictionary:
	var mode: String = kind(url)
	if mode.is_empty(): return {"error": "Invalid backend address / read-only"}
	if mode == "loopback": return {"error": "", "tls": null, "description": "Loopback / " + url}
	var credential := RegEx.new()
	credential.compile("^[A-Za-z0-9_-]{32,128}$")
	if credential.search(token) == null: return {"error": "LAN requires an individual credential / read-only"}
	if certificate_path.is_empty() or not FileAccess.file_exists(certificate_path) or fingerprint.length() != 64 or not fingerprint.is_valid_hex_number(false) or FileAccess.get_sha256(certificate_path) != fingerprint:
		return {"error": "LAN certificate fingerprint mismatch / read-only"}
	var certificate := X509Certificate.new()
	if certificate.load(certificate_path) != OK: return {"error": "LAN certificate could not be loaded / read-only"}
	return {"error": "", "tls": TLSOptions.client(certificate), "description": "LAN TLS / " + url}
