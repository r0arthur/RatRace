# Milestone 22 — Bounded private LAN acceptance runner

The acceptance runner is an optional command-line participant for one explicitly configured private RatRace host. Run it on each test machine using that participant's existing individual LAN bundle. It opens the four existing streams, observes authenticated scope, exchanges a temporary chat marker, reconnects, and records bounded permission/refusal results. It does not start another server or simulation authority.

Offline play and the Godot client are unchanged. The launcher works without starting or locating Godot, using the existing backend Python environment. Install those dependencies with `bash scripts/backend.sh setup` if necessary.

## Prepare a run

Use the same build and a disposable private research session. Stop graphical clients using these same identities: the runner's presence/chat connections will otherwise take over their sessions. Keep the host running with its existing trusted certificate, private address and narrow peer allowlist. Do not change the allowlist or firewall merely to make a failing test pass.

Generate a new **public run ID**, then share that ID with the other participant through your existing trusted channel. It is a correlation nonce, not a credential:

```bash
python3 -c 'import uuid; print(uuid.uuid4().hex)'
```

Use the resulting 32 lowercase hexadecimal characters for `RUN_ID_FROM_ABOVE` on both machines. Public node labels contain 1–32 letters, digits, hyphens or underscores; choose different labels. Supply only your own bundle. The other participant's public researcher ID is sufficient; their credential is never needed.

First validate local inputs without connecting:

```bash
bash scripts/launch.sh lan-acceptance preflight /private/path/researcher-lee.json \
  --run-id RUN_ID_FROM_ABOVE --node host-laptop --peer-id researcher-sam \
  --output /private/path/operator-preflight.json
```

Preflight reports `local_files_only` and leaves network tests not run. Existing bundles, keys and output files are never overwritten. Choose a new output filename for every command. Reports are created with owner-only permissions. No certificate file is written beside the bundle by this runner.

## Run on two machines

Start these commands close together. `--seconds` is the peer observation window, from 5 through 30 seconds; its default is 10. A longer window helps when starting manually.

On the operator's machine:

```bash
bash scripts/launch.sh lan-acceptance run /private/path/researcher-lee.json \
  --run-id RUN_ID_FROM_ABOVE --node host-laptop --peer-id researcher-sam \
  --seconds 20 --output /private/path/operator-run.json
```

On the viewer's machine:

```bash
bash scripts/launch.sh lan-acceptance run /private/path/researcher-sam.json \
  --run-id RUN_ID_FROM_ABOVE --node teammate-laptop --peer-id researcher-lee \
  --seconds 20 --output /private/path/viewer-run.json
```

These IDs match the default setup; use the public IDs from your own configured bundles if different. The runner verifies the authenticated profile against the supplied bundle. A mismatched identity, generation, configuration digest or unexpected replacement stops the affected work. Each execution creates a fresh report nonce. A completed report cannot be reused as the input to another execution.

The runner sends one clearly marked ephemeral chat message containing the run/report nonce and a stationary heartbeat for its own presence. Peers must observe one another's authenticated presence and fresh chat marker. Pair comparison binds each observed marker to the other report's nonce, so old history alone cannot satisfy a new pair. The marker text and unrelated chat messages are excluded from exported records. A timed-out or interrupted marker is never automatically resent.

The viewer probe submits a deliberately invalid control payload. It expects the existing `researcher_read_only` rejection before payload parsing. Even an operator cannot express a valid world control with this payload; operator participants skip this probe. The runner never sends a valid action, reset, restore, clock change, exercise, booking or role mutation. A live world's normal clock may continue advancing; unchanged live state is not assumed.

## Refusal checks and bounds

The runner checks missing credentials on all four WebSocket streams, a wrong WebSocket Origin, and HTTP missing/incorrect credentials, wrong Host and wrong Origin on `/v1/session`. Only the expected HTTP 403 policy response counts as refusal. A timeout, connection error, redirect or unrelated server error cannot count as a successful policy check.

Positive real connections retain normal certificate and endpoint-name verification. The untrusted-certificate probe uses a strict TLS client with an empty CA store and sends no credential. It passes only on an actual certificate-verification failure, rather than a generic connection failure. In-process tests leave both TLS checks not run.

There is one canonical WSS IPv4 endpoint read from the owner-only bundle: no public hosts, DNS targets, URL credentials, queries, fragments, extra ports, redirects, automatic proxy use or target discovery. All paths are fixed existing project routes. Negative Host/Origin values are headers sent to the same private endpoint; they do not cause connections to those names.

Each run has a 90-second work deadline followed by bounded connection cleanup, four-second handshake/receive/HTTP-operation timeouts, one-second WebSocket close timeouts, at most 512 received frames, four queued packets per stream, 16 MiB per WebSocket packet and 64 KiB per HTTP body. Compression is disabled for WebSockets; HTTP bodies are counted as raw bytes without decompression. No connection is automatically retried; the one explicit reconnect cycle is recorded separately. Timeouts/cancellation close active contexts and leave unexecuted work not run.

## Review and compare

Move only the sanitized output reports to the review machine, then:

```bash
bash scripts/launch.sh lan-acceptance show /private/path/operator-run.json
bash scripts/launch.sh lan-acceptance compare /private/path/operator-run.json \
  /private/path/viewer-run.json --output /private/path/paired-run.json
bash scripts/launch.sh lan-acceptance show /private/path/paired-run.json
```

The client report has 28 fixed checks; the paired report has 10. Each row is `passed`, `failed` or `not_run`, with a fixed reason code. An interrupted run has a failed budget/completion row and preserves pending rows. Pair review checks the run, endpoint, certificate fingerprint, distinct operator/viewer identities, reciprocal nonces, reconnect scopes and client failures. When initial world revisions match, it compares snapshot digests. Different revisions leave that particular comparison not run, since normal time progression can separate samples.

Reports distinguish `local_files_only`, `in_process_asgi`, `synthetic` and `real_network`. Only the real transport records its actual local TCP source address and TLS version. Pair review requires two real-network reports before marking that transport check passed. Different source addresses provide network observations; they cannot prove that two distinct physical machines were used.

**Physical-machine verification and refusal from an unlisted peer always remain pending in these files.** Run the remaining steps in the [two-machine procedure](37_SHARED_SESSION_READINESS.md) and keep the witness's evidence separately. An allowed client cannot establish the unlisted-peer result from its own connection. The runner reports measured checks and leaves final deployment acceptance open for that review. Thus an otherwise healthy report can correctly say `INCOMPLETE`.

The files are closed, size-limited JSON with a SHA256 consistency checksum. They omit credentials, private paths, certificate contents, handshake headers, raw errors, chat text, session nonces, full snapshots and domain events. Only public identity/scope, fixed check results, canonical endpoint, certificate fingerprint, bounded cursors, snapshot digests and run/report nonces are retained. Reports are **unsigned observations**: a checksum detects inconsistent file changes but is not issuer authentication and can be recomputed by an editor. Import/compare/show cannot grant roles, alter a world or replay commands. Save version 10 is unchanged.

`preflight` and `compare` return zero for an incomplete but structurally valid result; inspect the rows rather than treating the exit code as acceptance. A measured failure returns exit code 1, and invalid input/existing output is rejected. `show` returns zero when the report is valid and makes its outcome explicit. Validation errors print a generic message rather than private inputs or exception text.

## Verification in this workspace

```bash
server/.venv/bin/python -m pytest server/tests/test_lan_acceptance.py -q
python3 scripts/validate_lan_acceptance.py
bash scripts/launch.sh lan-acceptance show artifacts/lan_acceptance/pair.json
```

The retained pair was executed against actual authenticated application endpoints over in-process ASGI queues, with two concurrent participants, reconnects, refusal probes and unchanged domain/storage. It is explicitly labelled `in_process_asgi`. Network transport safeguards are unit-tested with synthetic connections. No new live TCP, physical two-machine or Docker acceptance is claimed; this environment's network restrictions remain. See [the evidence inventory](../artifacts/lan_acceptance/README.md).

Verification passed **458 backend tests**, all **59 acceptance tests** after final review, **145 selected Godot checks** and **22 independent validators**. Editor import, 120-frame headless smoke, Python compilation, shell syntax and actual CLI show/compare execution passed. Live network acceptance remains pending.

Proposed next: **Milestone 23 — read-only acceptance report review in the game**, with bounded imports, clear provenance and pending-check presentation in the existing team panel. Public hosting, external messaging and multi-host simulation remain separate work.
