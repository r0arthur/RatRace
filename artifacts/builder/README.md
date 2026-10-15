# Milestone 6 acceptance evidence

The completed run passed **847 Godot checks** and **84 backend tests**. Editor import, the 120-frame headless smoke run and all six independent fixture/export validators passed.

| Suite | Passed |
|---|---:|
| World/society/interior | 328 |
| Company workflows | 159 |
| Company scenes/travel | 49 |
| AquaCore process/replay | 60 |
| AquaCore scenes | 20 |
| Remote adapter | 23 |
| Backend scenes | 24 |
| Research kernel | 64 |
| Research scenes | 21 |
| Builder kernel | 69 |
| Builder scenes | 30 |
| Python backend, including 17 new builder tests | 84 |

`checks.json` records Godot and validator exit codes. `test*.log`, `validate*.log`, `smoke.log`, `import.log` and `backend-tests.log` retain the actual outputs. Integration and smoke used `--max-fps 60`; each suite had an outer 180-second deadline. The editor import log contains managed debugger-socket errors and no project script or parse errors.

`fixture.json` contains four authored facilities spanning traditional, hybrid and AI-native types. `snapshot.json` contains their actual materialized organization/facility/resident records, fixed configuration-only process state, role tools, provider references, society state and approved creation events. `backend_fixture.json` and `backend_snapshot.json` come from the actual HTTP authoring workflow. `validate_builder.log` checks these independently against JSON schemas and domain rules, including separate employee brains and core AI services.

The scene suite instantiates the complete world, checks all four reserved footprints and bank workstation capsule routes, opens the G form, creates the conventional bank, talks to its AI staff, verifies scoped ticket acknowledgement, selects the bank overhead and checks its sign/inspector. It also checks viewport fit, portable export, no duplicate bodies, reset/load reconstruction, delayed backend placement and disconnected export. The delayed scene confirmation uses an explicit in-process adapter relay; separate backend tests exercise actual ASGI HTTP/WS endpoints and a real worker.

Graphical review was attempted but X11/Wayland display initialization was unavailable; see `visual-attempt.log`. No screenshot or new FPS result is claimed. Docker daemon access and live TCP retain the documented managed-environment restriction. Native graphical review and a live Docker session remain external validation steps.

Implementation: [World Builder controls, contracts and limits](../../docs/22_WORLD_BUILDER.md). Next: **Milestone 7 — Additional sectors and cooperative research**.
