# Milestone 23 execution evidence

This directory records **local read-only review**, not a network acceptance run. `operator.json`, `viewer.json`, `pair.json` and `preflight.json` retain the actual Milestone 22 ASGI/local inputs. Every altered `fixture` and every claimed `real_network` case is a fabricated parser/UI test input. No real TCP or physical two-machine result is asserted.

| Evidence | What executed |
|---|---|
| `vectors.json`, `parser_observed.json` | 81 Python-contract parser vectors consumed by the actual Godot decoder; 16 Python paired-comparison oracles matched by Godot, including failed joins and mixed/pending result behavior. |
| `AcceptanceReportTests.log` | 122 kernel checks: closed shapes, bounds, strict syntax, duplicate decoded keys, integer counters, transport/TLS consistency, manual pending checks, checksums and exact paired-source recomputation. Final review includes six trailing-newline cases. |
| `AcceptanceReportSceneTests.log`, `ui_observed.json` | 22 checks through the actual Main/team-panel controls, file dialog selection signal, failed/corrupt/oversized imports, retained prior review, offline authority and disconnected viewer identity/status/queue/chat isolation. |
| `godot_checks.json`, `godot_full.log`, `godot_review_reruns.log`, scene logs | 1,760 checks across 40 suites. Full regression run followed by focused final-review reruns of the changed parser/panel suites. |
| `backend_full.log`, `backend_contract.log` | 548-test full backend run and 98-case final Python contract check. The final contract run includes eight vectors added after full-suite collection (six newline cases, huge-integer rejection and negative-zero compatibility). |
| `acceptance_review.png`, `failed_review.png`, `corrupt_review.png`, `preview_native.json` | Genuine native Compatibility-renderer execution via Godot MCP. Incomplete retained ASGI pair, deliberately failed fixture, then corrupt-checksum refusal preserving that failed view. These images were inspected. |
| `preview_headless.log` | The same real panel preview sequence executed headlessly; no graphical claims from this log. |
| `import.log`, `smoke.log` | Editor import and 120-frame default-game smoke. Managed shell listener errors may appear; no script/parse errors. |
| `validators.log` | All 23 independent repository validators, after restoring unrelated regenerated historical evidence. |

The graphical preview returns to the retained ASGI pair after capturing failure cases. Warnings in unrelated existing scripts are retained in the native debug record. The current world and session remain separate from imported roles and transport claims. Save version 10 and offline defaults are preserved.

The corpus can be regenerated with `server/.venv/bin/python -m scripts.build_acceptance_review_fixtures`. It reuses the frozen ASGI inputs in this directory; on first creation it reads the Milestone 22 recordings. This command creates test files only and executes no network operation. Test commands are in [the milestone guide](../../docs/39_IN_GAME_ACCEPTANCE_REVIEW.md).

Live two-machine TCP/TLS, external unlisted-peer refusal and Docker acceptance remain pending. Unsigned imports cannot close those gates or certify deployment.
