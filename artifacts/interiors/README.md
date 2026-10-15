# Walkable interiors acceptance

The city contains 165 furnished ground-floor rooms and 300 represented people, plus the researcher. Towers, offices, malls, police/security/fire buildings and homes use open physical doorways. Desk work, browsing, counter service and seated breaks share the existing articulated human models.

- Integration: 314 checks, zero failures (`integration.log`). This covers doorway and full-body route clearance, researcher entry/exit, real desk and mall activity, scheduled departure, pause, indoor save/load, roof cutaways and existing society/region behavior.
- Activity audit: all 214 assigned regional people reached an indoor stop (`activity_audit.log`, `activity_audit.json`). The audit advances 48 seconds of game time at 4x while keeping the normal physics step size.
- Headless main scene: exit 0 (`smoke.log`). Import completed with the sandbox socket-listener errors recorded in `import.log`; no script or resource parse errors.
- Configuration and society trace checks passed (`config_validation.log`, `society_validation.log`).
- Graphical review: nine screenshots under `../city/interior_*.png`, with `../city/performance_interiors.json`. Brief active samples at 1280x800 on the Intel adapter measured 46.0–60.1 FPS, including 50.9 FPS for the full region.

Run the graphical review with `bash scripts/launch.sh review-interiors`. Run the crowd audit with `godot --headless --path game --scene res://tests/InteriorActivityAudit.tscn` from the project root.

Upper floors remain decorative. Regional visits and commerce are scripted; equipment operations are unchanged. Core routine/workflow state and indoor poses use the existing snapshot system; regional visit routes restart on load. The next simulation milestone remains Milestone 3 — AquaCore facility and deterministic incident engine.
