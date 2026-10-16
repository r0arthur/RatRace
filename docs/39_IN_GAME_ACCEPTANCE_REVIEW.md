# Milestone 23 — In-game acceptance report review

Open **Menu → Team multiplayer / researchers → LAN acceptance record → Open acceptance files**. This works offline and while a shared session is disconnected.

- Choose one Milestone 22 client JSON to review that participant's observations.
- For a paired report, Ctrl-click **the pair and both client JSON files together**. Their selection order does not matter. The pair cannot be opened by itself because it contains no source scopes or transport provenance.
- Read the recorded transport, role/identity, run/report IDs, endpoint, certificate fingerprint, initial/reconnect scopes, world snapshot digests and check results. Paired review also includes both clients' individual checks.
- **Clear review** drops the displayed local record. Existing team session report export/import and public connection-status clipboard controls remain available.

Every record is unsigned. A valid checksum establishes internal consistency; it cannot authenticate the author or establish deployment readiness. `real_network` is displayed as an **unsigned recorded claim**. Local-file, in-process ASGI and synthetic inputs have distinct labels. Physical two-machine and unlisted-peer checks remain **PENDING**, even when all other applicable checks pass. The current session's identity and connection status stay separate from imported observations.

## Atomic validation

`AcceptanceReportJSON` gates Godot's permissive JSON decoder: strict JSON delimiters/strings, no duplicate decoded keys at any depth, integer number syntax only and maximum nesting depth eight. Files are bounded to **32,768 bytes each before parsing**, with at most three selected files. UTF-8 must round trip without replacement. Parsing never interprets report strings as BBCode, commands, URLs or scripts.

`AcceptanceReport` mirrors `scripts/lan_acceptance_report.py` and the existing closed client/pair schemas. It checks every field, ordered result inventory, reason/status relationship, derived outcome, bounded integer counter, private canonical endpoint/source, initial/reconnect scope membership, initial authority/generation join, transport/TLS consistency and required manual pending results. The Python scope model's optional empty non-world digest is normalized before hashing. Canonical compact sorted-key JSON uses integer counters and SHA-256, excluding the checksum field itself.

A paired import additionally resolves both report IDs and recomputes the Python comparison: run/endpoint/certificate and authority/generation joins, distinct roles/identities, reciprocal fresh observations, reconnect results, applicable client results, equal-revision snapshot digests, recorded transport/source distinctions and pending manual checks. An honestly failed join remains a reviewable failure. A summary that disagrees with its sources is rejected, even if its checksum is correct. Conflicting sources reusing the same report ID are refused.

Only after every selected file and join passes does the UI replace its report, source array and detail text. Missing, oversized, malformed, corrupt, incomplete selections and mismatched paired claims preserve the complete previous review. Rejection feedback does not echo paths or rejected content.

## Authority boundary

The new controls read explicitly selected local files and update their own widgets. They never submit an operation, reconnect a channel, change a role, restore a world, replay uncertain requests or store an imported record in world saves. Version 10 saves, the offline authority and current remote caches are preserved. Importing a recorded operator's results into a disconnected viewer does not confer operator permissions.

## Verification and preview

```bash
bash scripts/launch.sh test-acceptance-reports
bash scripts/launch.sh test-acceptance-report-scenes
bash scripts/launch.sh preview-acceptance-reports
server/.venv/bin/python -m pytest server/tests/test_acceptance_review.py -q
server/.venv/bin/python scripts/validate_acceptance_review.py
```

The preview opens the retained M22 ASGI pair in the actual team panel, captures it, demonstrates a deliberately failed fixture and a corrupt checksum that preserves that failed record, then returns to the ASGI pair. This is a local recording review, not a live network connection. Files containing `fixture` and the altered cases in `vectors.json` are explicitly fabricated test inputs, including those claiming `real_network`.

See [retained execution evidence](../artifacts/acceptance_review/README.md) for parser parity, actual UI behavior, graphical captures, regression results and environment limits. Live two-machine TCP/TLS, unlisted-peer refusal from another peer and Docker acceptance remain pending.
