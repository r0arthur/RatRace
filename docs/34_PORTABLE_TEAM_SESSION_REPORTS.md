# Milestone 18 — Portable team session reports

Shared sessions can now export one recovery objective as a compact JSON report containing its creator/owner, ownership transitions, authenticated command-receipt excerpts and actual exercise start/closure evidence. Viewers and operators have the same read-only export permission. A report can be opened offline without restoring a world, changing permissions or acquiring its recorded owner's identity.

## Controls

Open **Menu → Team multiplayer / researchers** and scroll to **Team session report**. Select an existing objective above, then choose **Export selected objective**. The client requests committed evidence, checks the returned report, displays it, and opens a save dialog with an objective/epoch filename. **Save copy** saves the currently opened report again. Exports require a connected shared backend; offline play and disconnected caches do not manufacture live exports.

For an older session, enter its objective ID and archive epoch, then choose **Export archive**. An epoch selects the archive created by reset/restore. Objective/run/event IDs are interpreted within that epoch; reusing a regional run ID in a new world cannot mix its events into an old report. An unknown objective or epoch is refused. Retained reports remain exportable after reset and restore.

Choose **Open report** to select a JSON file. This works while disconnected and in the ordinary offline world. The viewer checks the file before replacing the previously open report. Invalid, oversized or inconsistent input leaves the previous report and world intact. A valid report shows its recorded owner, objective state, scenario, event references and chronological handovers. Opening or saving a report makes no operational request and does not load a domain snapshot.

## Evidence and privacy

Each report covers one objective and its retained board history. It includes accepted operator receipts for the exercise start and objective create/transfer/claim/cancel/complete commands, plus start and optional closure event excerpts. A completion entry must refer to that exercise's actual closure event and follow its commit/time. OPEN and CANCELLED objectives retain those states even if closure has subsequently been observed. Account-revocation claims remain recorded command transitions; the report does not independently prove historical account configuration.

The exporter reads committed SQLite records under the authority lock and checks their stored digests, receipt links, epoch/generation and transition ordering. It does not call the simulation worker, change the board, append an audit receipt, advance time or publish a new world snapshot. HTTP and the existing protected world WebSocket use the same export path; a report response does not expand a viewer's mutation permissions.

The public projection omits bearer credentials, server paths/keys, display names, external request IDs, free-form command text, provider data and full world snapshots. Researcher IDs, hashed execution IDs, operation names, counters and selected event references retain the evidence joins. These are synthetic exercise records, not measurements of real infrastructure or discoveries of external vulnerabilities. Start/closure excerpts are not a complete causal trace, replay bundle or physical-model validation.

## Integrity and trust

The published contracts are `schemas/team_report_file.schema.json` and `schemas/team_report_payload.schema.json`. The portable wrapper contains schema version, a canonical `payload_json` string and its SHA256 checksum. The client verifies the exact string, validates the closed payload schema and checks the ownership/event/receipt joins. Validated numeric counters are normalized for canonical encoding across Python and Godot. Unknown fields, ambiguous/noncanonical payload encoding, missing closure, dropped handovers, mismatched epochs/roles and conflicting ownership are refused.

The UI explicitly labels files **UNSIGNED SYNTHETIC REPORT / consistency checks passed**. SHA256 detects accidental changes; anyone who controls a file can coherently edit and rehash it. A report therefore does not authenticate its issuer or prove historical events by itself. The exporting backend records authentication through its retained receipts; an imported standalone file carries an unsigned excerpt of that record. Import never grants ownership, permissions, credentials or live backend status.

Bounds are fixed: a file is at most 512 KiB, its UTF-8 payload at most 256 KiB, and an export examines at most 128 retained board records containing the selected objective, including records where other objectives changed. Each receipt projects at most 32 event references. Exceeding a bound fails explicitly rather than silently truncating ownership history. Archive storage retains the existing append-only lifecycle; this milestone introduces no new persistence table or save version.

## API and verification

- Authenticated shared `GET /v1/team/reports/{objective_id}?epoch=0` exports a selected archive. Omitting `epoch` selects the current archive.
- World WebSocket command kind `team_report` has a closed payload: `objective_id` and optional nullable `epoch`. Existing authority/generation fencing and network authentication still apply. Viewer/operator sessions may request it; ordinary mutation commands retain their prior gates.
- The WebSocket result is `team_report_ready` with the report wrapper. There is no report-import mutation endpoint. File import belongs entirely to the local read-only viewer.

```bash
bash scripts/launch.sh test-team-reports
bash scripts/launch.sh test-team-report-scenes
server/.venv/bin/python -m pytest server/tests/test_team_reports.py -q
python3 scripts/validate_team_reports.py
python3 scripts/validate_team_reports.py /path/to/your/report.json
bash scripts/launch.sh preview-team-reports
```

Backend tests cover actual viewer HTTP/WebSocket export, identical operator output, unchanged world/board/database writes, corruption, missing archive evidence/receipts, history limits, reused IDs across epochs, cancellation and absence of an import mutation route. Godot checks exercise cross-runtime checksums, canonical payloads, semantic rejection, actual viewer controls, pending confirmation, file save/open, failed imports, disconnection and offline authority isolation. The independent validator joins the exported receipts/events to the actual recorded backend world and command history, and supports checking a standalone file with no backend dependencies.

The native preview shows an actual exported report in the real Godot UI and is labeled as a recording. Evidence is retained in [artifacts/team_reports](../artifacts/team_reports/README.md). Actual TCP/LAN graphical clients and Docker execution remain unverified; there is no new networking, provider connection or performance claim. Milestone 19 now supplies [independent researcher travel bookings](35_INDEPENDENT_RESEARCHER_TRAVEL.md) under the shared authority.
