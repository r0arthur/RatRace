class_name ConnectionHealth
extends RefCounted

# One bounded observation per channel. Never retain raw peer errors or headers.
var phase := "offline"
var issue := ""
var attempts := 0

static func reason_code(reason: String) -> String:
	var text: String = reason.to_lower()
	if "certificate" in text or "fingerprint" in text: return "trust"
	if "credential" in text: return "credential"
	if "address" in text: return "address"
	if "another client" in text: return "replaced"
	if "expir" in text: return "expired"
	if "resynchron" in text or "cursor gap" in text: return "resync"
	if "invalid" in text or "conflict" in text or "incomplete" in text or "exceeds" in text or "too large" in text or "unconfirmed" in text: return "protocol"
	if "timed out" in text or "timeout" in text: return "timeout"
	if "send failed" in text or "heartbeat failed" in text: return "send"
	if "rejoin" in text or "manual retry" in text: return "manual_retry"
	if "offline" in text: return "offline"
	return "disconnected"

static func hint(code: String) -> String:
	match code:
		"address": return "Use the existing shared launcher or a canonical private LAN bundle."
		"credential": return "Use your individual client bundle; do not share another researcher's identity."
		"trust": return "Compare the certificate fingerprint with the host through your trusted channel. Reprovision a changed bundle."
		"replaced": return "Another client took this identity. Rejoin only if you intend to take it back."
		"expired": return "The idle session expired. Wait for reconnection or rejoin this channel."
		"protocol": return "Data validation failed. Use matching project builds and retry this channel."
		"resync": return "Waiting for a current baseline from the host. Cached data is not current."
		"timeout", "send": return "Host response was lost. Check host availability and your private connection, then retry."
		"session_policy": return "The host refused this session. Check the individual bundle and the host's peer, Host and Origin policy."
		"connect_failed", "disconnected": return "Connection was not established or was lost. Check the host, address, trusted certificate and individual bundle; the exact cause is unknown."
		"manual_retry": return "Retry requested. Unconfirmed commands are not replayed."
	return ""

func start(result: int) -> void:
	attempts = mini(attempts + 1, 999)
	phase = "connecting" if result == OK else "failed"
	if result != OK: issue = "connect_failed"

func observe(socket: WebSocketPeer) -> void:
	if phase not in ["connecting", "synchronizing", "ready"]: return
	var state: int = socket.get_ready_state()
	if state == WebSocketPeer.STATE_CLOSED:
		phase = "failed"
		issue = "session_policy" if socket.get_close_code() == 1008 else "connect_failed"
	elif state == WebSocketPeer.STATE_OPEN and phase == "connecting": phase = "synchronizing"

func confirm() -> void:
	phase = "ready"
	issue = ""

func stop(reason: String, blocked: bool = false) -> void:
	if reason_code(reason) == "disconnected" and phase == "failed" and issue in ["session_policy", "connect_failed"]: return
	phase = "blocked" if blocked else "failed"
	issue = reason_code(reason)

func reset() -> void:
	phase = "offline"
	issue = ""
	attempts = 0
