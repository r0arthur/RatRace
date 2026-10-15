# Milestone 21 — Shared session readiness and connection diagnostics

Open **Menu → Team multiplayer / researchers → Session connections**. The panel shows world authority, selected regions, team presence and private chat together. A configured address, an open socket and a current validated baseline are distinct states. A channel is ready only with an open transport, validated data and matching authority/generation/identity scope. Region updates may legitimately lag the world revision while remaining in the same generation.

Disconnected world data is labelled cached and remote controls are read-only. The identity is unconfirmed until an authenticated world snapshot arrives; the adapter's default local operator profile is not presented as a successful login. Offline mode clearly retains its existing local controls. A healthy world can remain usable while another channel reconnects. A replaced team/chat identity has an explicit blocked state rather than silently taking back the session.

## Recovery controls

- **Retry regions** retains the selected city interest and confirmed regional cache, then requests a fresh regional baseline. It leaves world, presence and chat alone.
- **Rejoin presence / Rejoin chat** use the existing independent rejoin operations. They require a ready shared world. Chat rejoin retains its labelled cache and never replays a pending message. A new world generation releases an old presence takeover block.
- **Retry world** reconnects using the existing validated endpoint, credential and TLS settings. It preserves confirmed world/region/chat caches, suspends dependent presence/chat, and rejects/discards unconfirmed world requests. It does not automatically repeat commands whose delivery is uncertain. Region transport remains independent.
- Invalid local address, credential or trust configuration cannot be fixed by repeated retries. Use the correct shared launcher or individual LAN bundle instead. A channel that is already ready does not offer a redundant retry.

Connection observations retain only one fixed issue code and an attempt count capped at 999. Successful validation clears the prior issue. Immediate connection errors and close-before-first-packet failures are recorded. A known policy close is distinguished from an unknown connection failure. Godot does not expose enough information here to distinguish every TLS, routing, credential and host-policy handshake failure, so generic failures say that their exact cause is unknown. Guidance does not invent a cause or echo raw peer errors.

## Public status and local preflight

**Copy status** copies a closed JSON projection. **Show public status details** displays the same selectable plain text. It contains four channel rows, public researcher ID/role, authority UUID/generation, canonical endpoint, bounded cursors/counts, fixed issue codes and retry availability. It excludes credentials, handshake headers, raw status/close strings, private file paths, certificate contents, chat text, snapshots and domain events. The visible panel refreshes at most twice per second, independently of the simulation clock. No status operation invokes a domain action or changes roles, saves, reports or evidence. Save version 10 is unchanged.

`verification` is always `local_observation_only`; `live_lan_acceptance` is always `unverified`. Even four ready channels describe only that client's current observations. They cannot establish that two physical machines were tested or that every refusal case passed. Status copies are unsigned observations.

Before launching a LAN client:

```bash
bash scripts/launch.sh lan-client-check /private/path/researcher-sam.json
# Equivalent local-file check, without needing the Godot launcher:
python3 scripts/lan_session.py client-check /private/path/researcher-sam.json
```

Preflight validates the existing owner-only bundle, canonical private endpoint, individual profile/credential format, certificate PEM and fingerprint. It writes no files, opens no connection and prints no credential or private path. It reports `local_files_only` and leaves live acceptance unverified. Compare its public certificate fingerprint with the host through the trusted channel. It does not test whether an address is assigned, whether a host is listening, whether a credential is accepted, or whether the certificate will pass a real TLS handshake. `lan-check` also explicitly labels its local host-file scope.

## Guided two-machine LAN acceptance

Use a disposable research session and the same project build on both physical machines. Preserve any existing durable session before changing host profiles. Keep one authority running at a time. The sample IPs in earlier documentation are examples; choose the host's actual private interface and authorized teammate addresses.

1. On the host, run `lan-setup --host "<actual-private-host>" --allow "<actual-private-teammate>"` through `scripts/launch.sh`, using a new private directory if the configuration differs from an existing setup. Run `lan-check`, compare the public certificate fingerprint, then start `backend-lan` with the matching host file. See [host setup](32_AUTHENTICATED_LAN_HOSTING.md) for exact commands and private-material handling.
2. Deliver only Lee's operator bundle to one participant and Sam's viewer bundle to the other using a trusted channel. Set each bundle to mode 0600. Run `lan-client-check` on each machine and retain its public output. A passing preflight alone does not pass any network step.
3. Launch `remote-lan` with each person's own bundle. Open Session connections. Wait for all four channels to show READY on both machines. Select the same country/cities in K. Have the operator pause the shared clock; after updates settle, compare public endpoint, authority UUID, generation and world revision. Record both machines' observations and the actual test time. Distinct identities must share the same authority and generation.
4. Move each researcher and switch their camera independently. Confirm that the other player sees the correct named avatar, while their own camera stays under local control. Send a harmless viewer chat message and observe matching confirmed text/attribution on the other client. Confirm the viewer's operational controls remain read-only and the operator can perform an agreed harmless operation on this disposable world. UI gating alone does not establish an on-network forged-command denial.
5. Quit one client. Confirm that its avatar disappears on the remaining client within the existing presence expiry bound. Relaunch the same bundle: it must receive the current world and retained chat window with a fresh session. Test Retry regions separately; world/chat should remain usable. Disconnect the host: clients must show cached/read-only state and disable dependent retries until world recovery. Restart the host and reconnect; its new authority starts with empty ephemeral chat history and the durable world remains coherent.
6. On copies of disposable client material, test a syntactically valid but incorrect individual credential and an incorrect trust certificate/fingerprint. Do not print credentials or put them in command arguments. Neither client should become READY. For the peer boundary, use a separate disposable host configuration whose allowlist excludes the second machine while its client bundle is otherwise valid. The second machine must be refused. Stop that test host and restore the intended profile afterward.
7. Record each step as passed, failed or **not run** with the actual machine identities, time, build and sanitized evidence. Keep private bundles/keys out of records. On-network wrong Host/Origin and forged viewer mutation checks require an authorized protocol harness; retain them as pending until that test is actually run. Existing ASGI policy tests and TLS memory-BIO tests are separate evidence and cannot substitute for the live cases.

This milestone supplies the view, preflight and procedure. It does not execute these physical-machine steps, certify their outcomes, change a firewall, select a new network address or provision a public host.

## Verification and preview

```bash
bash scripts/launch.sh test-session-readiness
bash scripts/launch.sh test-session-readiness-scenes
server/.venv/bin/python -m pytest server/tests/test_session_readiness.py -q
python3 scripts/validate_session_readiness.py
bash scripts/launch.sh preview-session-readiness
```

Tests use actual authenticated four-channel endpoint recordings and explicitly synthetic open-socket observations to test the state model. They do not claim real TCP. The preview displays recorded cached data with no automatic connection. See [retained evidence](../artifacts/session_readiness/README.md) for final results and display/network limitations.

Final verification passed **1,616 Godot checks**, **399 backend tests** and **21 independent validators**. Editor import, 120-frame headless smoke, recorded preview startup, Python compilation and shell syntax passed. Native graphical launch was attempted but X11/Wayland were unavailable. No new screenshot is claimed; live two-machine LAN and Docker acceptance remain pending.

Proposed next: **Milestone 22 — bounded private LAN acceptance runner**, an explicitly configured private-endpoint harness that collects sanitized observations and refusal results without turning in-process recordings into live acceptance claims. Public hosting, external messaging and multi-host world authority remain separate work.
