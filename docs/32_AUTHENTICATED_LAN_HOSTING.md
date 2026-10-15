# Milestone 16 — Authenticated LAN team hosting

The existing shared world can now run on one explicitly selected private IPv4 host. Individual operator/viewer credentials, independent team avatars, one simulation clock, durable command receipts and version 9 snapshots remain in use. Offline play and loopback hosting remain the defaults. This native-host slice does not change Docker port publication.

## Prepare the host

Install the existing backend dependencies with `bash scripts/backend.sh setup` if needed. Godot, Python and OpenSSL must be available on the host. Choose the host's actual RFC1918 interface address and the actual teammate addresses; the example below is synthetic and is not this machine's configuration.

```bash
# Example only: substitute the actual host and authorized teammate addresses.
bash scripts/launch.sh lan-setup --host 192.168.50.10 --allow 192.168.50.21 --allow 192.168.50.22
bash scripts/launch.sh lan-check
bash scripts/launch.sh backend-lan
```

`--port` defaults to 8765; `--directory` selects a new private setup directory. An allow entry is an individual address or a canonical private `/24` through `/32` network. At most sixteen distinct entries are accepted. The host's own address is also allowed. Broad private ranges, public/reserved addresses, wildcard binds, DNS names and IPv6 are excluded from this slice. Permit only the selected TCP port and peer addresses in your existing host firewall if it blocks inbound connections.

Setup creates an owner-only directory and host configuration, a private server key, a self-signed team trust certificate with the host IP SAN, a researcher file, and separate client bundles under `server/.state/lan/clients/`. Existing material is preserved; rerunning identical setup does not rotate credentials or certificates. A different configuration requires a new private directory. An interrupted setup is reported for inspection rather than silently overwriting secrets. The certificate lasts one year; renewal requires preparing and redistributing new trusted material. These private files are excluded from the source/Docker context.

The host entrypoint validates the configuration and certificate before starting one Uvicorn worker, bound only to the selected address with TLS. Forwarded headers are not trusted. Durable state and the authority lease retain their existing `server/.state/` paths, so stop another local authority before starting the LAN host. Do not start separate authorities for the same team.

## Connect a teammate

Deliver **only that person's bundle** using an existing trusted private channel, such as an authenticated SSH transfer or a USB drive. For example, Lee receives `researcher-lee.json` and Sam receives `researcher-sam.json`. Keep the server key and full researcher directory on the host. Each bundle contains one bearer credential and the public trust certificate. It grants that identity's access and must be treated as private. Compare the certificate's PEM SHA256 from `lan-check` through the trusted channel when provisioning a teammate.

On a machine with the same project and Godot:

```bash
chmod 600 /private/path/researcher-sam.json
bash scripts/launch.sh remote-lan /private/path/researcher-sam.json
```

The launcher validates the bundle, stores its public trust certificate beside it, and passes the selected credential through the child environment. Credentials are absent from command arguments, logs, scenes, world snapshots and team packets. Environment variables are still readable by the same local OS account; use separate trusted OS accounts where appropriate. No login server or external identity provider is introduced.

All four current Godot WebSockets use the same trusted certificate: world state, selected regions, team presence and private chat (added in Milestone 20). The client rejects remote plaintext URLs, public hosts, URL credentials, queries, fragments, malformed ports, missing trust and a changed PEM fingerprint. `TLSOptions.client(certificate)` retains certificate and endpoint-name checks; there is no unsafe client or name override. Menu → Team multiplayer / researchers shows the configured transport and endpoint alongside confirmed connection/role status. A configured endpoint alone is not proof of an established connection. Failed connections preserve a read-only confirmed cache and remove stale team avatars.

## Server boundary

LAN mode requires the actual ASGI scheme to be HTTPS/WSS, the actual peer to be in the configured narrow allowlist, an exact `Host` of `IP:port`, and an individual credential. Native clients may omit Origin; a supplied Origin must be exactly `https://IP:port`. Duplicate Host, Origin or Authorization headers are rejected. Forwarded peer/scheme headers cannot satisfy these gates. The same authentication callback protects HTTP and every WebSocket before accepting a session. Existing mutation role, revision, authority/generation and request-ownership checks then apply.

Authenticated `GET /v1/network/status` returns the deployment, transport, endpoint, certificate PEM SHA256 and allowed peer networks. It contains no key, credential or private material path. In-process callers cannot establish a live TLS claim merely by reading this endpoint.

## Verification and remaining acceptance

`LanTests` verifies URI/trust validation, safe Godot TLS options, failed reconnect isolation and recorded two-client role/presence handling. Backend tests cover host/bundle permissions and corruption, narrow address policies, exact binds, no proxy trust, command dispatch, credential isolation, all three ASGI channels, matching snapshots, viewer denial, reconnect and disconnect cleanup. Python SSL memory BIOs perform a genuine certificate-checked TLS handshake and encrypted exchange, and reject the wrong host and untrusted certificate. ASGI and TLS are tested separately; neither is a two-machine LAN demonstration.

```bash
bash scripts/launch.sh test-lan
server/.venv/bin/python -m pytest server/tests/test_lan.py -q
python3 scripts/validate_lan.py
bash scripts/launch.sh preview-lan
```

The preview is explicitly a recording of executed in-process sessions. The development shell refuses creation of an IPv4 socket (`PermissionError: EPERM`). The user authorized choosing a profile; `server/.state/lan/host.json` is provisioned for sample host `192.168.50.10`, allowing `192.168.50.0/24`. The managed environment exposes only loopback, so this sample address has not been verified as assigned to a real interface. **Two physical clients over LAN, real reconnects and on-network refusals remain an acceptance step**, along with live Docker execution from earlier milestones. On an unrestricted host, start the configured authority, connect two different bundles, compare the same exercise/tick, move each avatar, disconnect/rejoin a teammate, verify viewer mutation refusal, and attempt connections from an unlisted peer and an incorrect host/origin. Keep that evidence separate from the retained in-process records in `artifacts/lan/`.

Milestone 16's code is implemented; live LAN acceptance remains open. Milestones 17–20 add shared objectives, reports, owned travel and private chat. Milestone 21 adds [four-channel readiness, local client preflight and a guided two-machine procedure](37_SHARED_SESSION_READINESS.md). These additions do not close live network acceptance.

The TLS API was checked against the installed engine's generated class documentation and the official [TLSOptions](https://docs.godotengine.org/en/stable/classes/class_tlsoptions.html) and [WebSocketPeer](https://docs.godotengine.org/en/stable/classes/class_websocketpeer.html) references.
