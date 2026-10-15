# Milestone 20 — Bounded team communication

Open **Menu → Team multiplayer / researchers → Private team chat** in a shared session. Both configured viewers and operators can send. Use Enter or **Send**; select and copy confirmed text from the transcript. Viewer permission to communicate does not grant permission to operate the world. Offline simulation continues to work without chat.

## Confirmation and retention

The host retains the latest **50 messages**, each at most **280 Unicode characters**, in memory. One-line Unicode text is supported; control, line-separator and directional spoofing characters are rejected. Markup, URLs, JSON and command-like strings are displayed literally. They never call domain actions, model tools, role management or external messaging services.

The transcript contains host-confirmed messages only. A client permits one outstanding message and shows its confirmation or rejection separately. A disconnected client can read its labelled cache, but cannot queue a send. An interrupted or timed-out send is labelled unconfirmed; reconnect does not automatically resend it. Check the confirmed history before manually sending again. A rejected message retains its draft. Confirmed delivery clears the submitted draft.

History is ephemeral and scoped to the host authority and current world generation. Reset and restore clear it and rotate chat sessions. A host restart starts empty. Reconnect within the same generation receives the retained window with a fresh session; messages older than that window are unavailable. Client identity/generation changes clear the transcript and draft. Switching offline clears private history. Chat is excluded from snapshots, SQLite command receipts, scenario evidence and portable team reports; save version **10** is unchanged. This is not an archival messaging service.

## Transport and ownership

`/v1/team/chat/stream` is a separate WebSocket using the existing loopback/Docker/private-LAN authentication boundary. It does not change the world or presence protocols. LAN requires the same trusted TLS, allowlisted peer, Host/Origin checks and individual credential as other shared streams. There is one configured private team, at most eight configured identities, and no public room selection.

A closed `chat_send` / `chat_ping` command contains `schema_version`, `kind`, `authority_id`, `generation`, `session_id`, `request_id` and `text`. Sender, role and team claims are forbidden. The server derives the public sender profile from authentication and fences authority, generation and session before accepting text. Duplicate identity connections replace the old chat connection; automatic takeover stops until **Rejoin chat**. Presence and chat have separate connections and rejoin controls.

Every `chat_state` is a complete retained history with a configuration digest, current identity/session and latest own delivery receipt. Consecutive message sequence numbers order the window. The client validates closed shapes, bounds, profiles, ordering and receipt joins; stale scopes cannot replace its cache, and overlapping confirmed messages cannot be rewritten. Full baselines make queue coalescing safe for slow readers.

`config/team_chat.json` is mirrored under `game/data` and fixed by its schema. Limits are one new message per identity per wall-clock second, ten inbound commands per connection per second, 2,048 UTF-8 bytes per command, a two-slot outbound queue (coalesced to the newest baseline), and the latest 64 accepted request IDs per identity for bounded idempotency. The message rate persists across reconnects. A duplicate retained request returns its original receipt; changed text with that ID is rejected. Older evicted IDs are no longer deduplicated. Fresh clients generate independent request prefixes.

Server heartbeats run once per wall-clock second; clients ping every five seconds and idle sessions expire after fifteen seconds. These clocks are independent of simulation pause/speed. Outbound JSON uses UTF-8; the maximum retained Unicode message window fits the 128 KiB client packet buffer. Oversized/binary input, command floods and unavailable authority close the channel. Client packet queues and pending sends are also bounded.

## Verification and launch

```bash
bash scripts/launch.sh test-team-chat
bash scripts/launch.sh test-team-chat-scenes
server/.venv/bin/python -m pytest server/tests/test_team_chat.py -q
python3 scripts/validate_team_chat.py
bash scripts/launch.sh preview-team-chat
```

The preview uses recorded authenticated endpoint messages, clearly labelled read-only. It does not start a live backend or enable sending. Use the existing `backend-shared` / `remote-shared` launchers or individual LAN bundles for a real session. Tests exercise two authenticated endpoint clients, literal text, ownership injection, unchanged world/storage, rate/queue/history bounds, maximum Unicode payloads, replacement/expiry, reconnect, restart, actual reset/restore, and LAN permission failures. The client suites exercise cache validation and real panel controls. See [the evidence inventory](../artifacts/team_chat/README.md) for results and launch limitations.

Final verification passed **1,553 Godot checks**, **389 backend tests** and **20 independent validators**. All 43 new chat backend cases and the expanded launcher test also passed after final review. Editor import, 120-frame headless smoke, preview startup, Python compilation and shell syntax passed. Native graphical launch was attempted but could not connect to X11 or Wayland, so graphical acceptance and a new screenshot remain pending. Live TCP, two-machine LAN acceptance and Docker execution remain unverified.

Proposed next: **Milestone 21 — shared session readiness and connection diagnostics**, with clear status for world, region, presence and chat channels, actionable local failures, and a guided two-machine LAN acceptance procedure. Public chat, external messaging services, durable chat archives and multi-host authority remain separate work.
