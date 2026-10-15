# Milestone 16 evidence

Executed **1,376 Godot checks**, the complete **275-case backend regression run**, the final **47-case LAN suite** and **sixteen independent validators**, all passing. The final LAN suite adds two entrypoint/credential-delivery cases after the full run, bringing the distinct backend cases exercised to **277**. Its other 45 cases overlap the full regression run. The final focused run also validates certificate/allowlist tightening made during review.

- `godot_checks.json`, scene logs and `godot_run.log`: 28 suites, including 36 new LAN checks; zero check failures or script/parse errors.
- `backend.log`: full 275-case regression run. `backend_lan_final.log`: final 47-case LAN run, including actual launcher command dispatch, selected-credential environment isolation and exact TLS bind/single-worker/no-proxy settings.
- `tls.json`: genuine Python SSL memory-BIO handshake/encrypted exchange, wrong-host rejection and untrusted-certificate rejection. It explicitly records that TCP was not tested.
- `fixture.crt`, `certificate_sha256.txt`: public, randomly generated test trust certificate and its PEM fingerprint. No private key or bearer credential is retained here.
- `two_clients.json`: actual in-process ASGI HTTPS/WSS-policy sessions, matching operator/viewer world commits, role denial, regional baseline, matching team membership, disconnect removal and reconnect coverage. The scope scheme is supplied by the test harness; TLS is checked separately.
- `configured_profile.json`: sanitized user-authorized sample host profile, `192.168.50.10` with `192.168.50.0/24` allowed. Private key and individual bundles are under ignored `server/.state/lan/`. The sample IP has not been verified as assigned to an interface.
- `validators.log`: sixteen executed independent validators, including certificate, permission and team/world evidence joins.
- `import_final.log`, `smoke.log`, `preview_headless.log`: editor import, 120-frame runtime and recorded-preview checks. Managed editor socket errors are distinguished from script errors.
- `lan_team.png`, `preview.log`: genuine native graphical capture/log on the Compatibility renderer, labeled as recorded in-process verification. The preview remains read-only.
- `live_socket_check.log`: actual IPv4 socket creation refused with PermissionError/EPERM. Netlink inspection is also refused, and `/proc/net` exposes only loopback.

**Real two-machine LAN acceptance is still open.** This implementation does not claim a successful live listener, simultaneous networked graphical clients, real LAN reconnect/refusal checks, new performance measurements or Docker execution. See [setup, transport and remaining acceptance](../../docs/32_AUTHENTICATED_LAN_HOSTING.md).
