# Milestone 9 — Durable state and regional subscriptions

The normal backend now resumes its last committed world after a restart. A read-only WebSocket channel supplies selected cities as one baseline followed by incremental service/audit changes. Offline play keeps its existing local saves and deterministic authority.

## Run and review

```bash
bash scripts/launch.sh backend
# In another terminal:
bash scripts/launch.sh remote
```

Open **K**, select Harbor Reach, start a regional rehearsal and advance three minutes. The panel displays the selected country's regional stream status and confirmed logical minute. Its country table, selected-city workforce and support audit use the same confirmed projection. Selecting another country replaces the stream's city interest with a fresh baseline.

Pause, stop the backend and start it again. Reconnect restores the same region support, authored buildings, private research evidence, original process state, company/community state, clock and pause/speed controls. The backend gets a new authority ID, so commands addressed to its previous instance cannot apply. The game remains read-only while its full-world connection is unavailable.

The Docker backend uses the same implementation and the existing `server/.state` bind mount. `bash scripts/launch.sh docker` remains the connection command. Actual Docker-daemon and live TCP verification still require an environment that permits those operations; acceptance here uses real Godot workers and actual in-process HTTP/WebSocket handlers.

## Commit and restart behavior

`server/.state/world.sqlite3` holds a current checkpoint, commit metadata and a structured event archive. SQLite WAL mode and `synchronous=FULL` are configured. One transaction writes newly committed events, the complete checkpoint, generation and the bounded control-command retry cache before state is published or a mutation receives acceptance. A separate exclusive storage lease prevents two authorities opening the same database for writing.

The checkpoint retains the existing version **8** domain snapshot, including action-ID results and research sessions/reports. The database has its own storage version **1**. HTTP/socket contracts remain schema **1.0**. No additional database service or package is required.

On startup, the backend checks the database, checkpoint checksum, commit tip and current archived events, then submits the checkpoint to the existing Godot restore validator. Invalid or unsupported storage stops startup; it never silently substitutes a seed. A process restart keeps the saved generation and creates a fresh authority ID.

If persistence fails after the worker has executed a command, the backend retains its previously committed presentation state, marks the worker unavailable and returns an unavailable response. Restart recovers the last database transaction. An operation committed just before a lost response remains in the saved action-ID results and can be retried explicitly after resynchronizing. The client continues to avoid automatic replay of ambiguous commands.

Reset and explicit restore each create a new archive epoch and increment the world generation. Previous epochs remain queryable, even when stable event IDs are reused by a fresh seed. The checkpoint points to the current epoch. Recent socket control IDs/fingerprints/results are retained, so retrying a reset after restart cannot reset a second time.

The archive retains synthetic domain events and the checkpoint retains domain state. Provider credentials and gateway inference traces are not written to this store. Checksums detect consistency problems; they are not authenticated signatures. Only the latest full checkpoint is retained, alongside append-only event rows and commit metadata. Historical checkpoint browsing, automatic retention/compaction and production backup orchestration remain later work. Stop the backend before copying its state directory, or use SQLite's backup API for a live backup.

## Storage API

These read-only endpoints use the existing session boundary:

| Endpoint | Response |
|---|---|
| `GET /v1/storage/status` | Durable/recovered flags, authority, generation, current epoch/commit/revision and event counts |
| `GET /v1/storage/events?epoch=0&after=0&limit=200` | Archived event page, next cursor, epoch event count and cursor-resync flag |

Omitting `epoch` selects the current epoch. Cursors are zero-based positions inside that epoch; page limits are 1–1000. No client-supplied filesystem path is accepted. Programmatic test apps may explicitly use an ephemeral authority and report `durable: false`; the normal local/Docker entry points enable persistent storage.

## Regional interest protocol

Connect to `ws://127.0.0.1:8765/v1/regions/stream` with the same session authorization as the world stream. The channel is read-only. After `regions_ready`, send:

```json
{
  "schema_version": "1.0",
  "kind": "subscribe",
  "request_id": "coastal-view",
  "region_ids": ["region-harbor-reach", "region-district-zero"]
}
```

Interest must contain 1–12 unique configured city IDs. `kind: "resync"` requests another baseline for the supplied interest. Invalid, unknown, duplicate, oversized and binary input fail without executing a world action.

`regions_baseline` replaces all selected rows and selected exercise audit. `regions_delta` carries only changed rows/runs and removed run IDs. Both include authority/generation, sequence/base-sequence, confirmed world revision, logical time and pause/speed. An unrelated country's rehearsal can advance the global revision with empty selected rows/audit. No full-world snapshot or complete event history appears on this channel.

Each subscriber has a four-packet queue. On overflow, pending deltas are replaced by a complete latest baseline. Generation changes and interest changes also replace queued updates with a baseline. Heartbeats preserve liveness when the world is paused. Disconnect removes the subscription; worker failure closes the stream.

Godot's `RegionalStream` validates scoped records and consecutive delta cursors, applies packets atomically and reconnects for a baseline after a gap or malformed update. It cannot advance simulation or restore the world adapter. A new-country baseline replaces prior country rows and audit. A disconnected feed retains its cached view; the K panel reports its status and falls back to the confirmed full-world cache until regional synchronization resumes.

The walkable game's existing full-world WebSocket remains necessary for all its original facilities, people, company/research/builder state and interactions. It is not replaced by this regional stream. Standalone regional monitors can use only the new channel; the game's K panel uses a second connection for its selected-country view. This milestone does not claim a reduction in the game's total network traffic, remove historical events from memory, unload city geometry or distribute simulation workers.

## Verification

```bash
bash scripts/launch.sh test-backend
bash scripts/launch.sh test-region-stream
bash scripts/launch.sh test-region-stream-scenes
server/.venv/bin/python scripts/validate_durability.py
server/.venv/bin/python -m scripts.benchmark_durability
bash scripts/launch.sh preview-region-stream
```

Backend acceptance exercises exact restart recovery with an active delivered support team, authored bank and validated private research report; persisted action/control idempotency; abrupt process exit; real SQLite transaction rollback; reset/restore archive epochs; corrupted storage without reseeding; exclusive storage leases; selected-city deltas, audit filtering, resubscription, reset, slow consumers and session/transport boundaries.

Godot checks reconstruct actual backend packets, reject forged/gapped projections atomically, preserve the full world, verify no second clock, and drive the real K panel through country selection and confirmed service/support changes. The independent validator checks the retained SQLite archive/checkpoint and rebuilds a six-city view from recorded baseline/deltas to compare with the authoritative snapshot.

The graphical preview displays actual recorded backend acceptance packets through the real regional cache and K panel, labels the trace as recorded, and disables backend mutations. It captures the current panel to `artifacts/durability/regional_stream_preview.png`. This review is not a live TCP connection.

See [acceptance outputs and measured payload/timing evidence](../artifacts/durability/README.md). [Milestone 10](26_CITY_GEOMETRY_LOADING_AND_UNLOADING.md) now loads/unloads static city rendering and profiles memory/interactions. Distributed workers, more detailed citizens/processes and shared researcher accounts remain separate future work.

Implementation references: [Python SQLite transaction/backup API](https://docs.python.org/3/library/sqlite3.html), [FastAPI WebSocket handling](https://fastapi.tiangolo.com/advanced/websockets/).
