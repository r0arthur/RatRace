# AGENTS.md — standing instructions for Codex

You are the lead engineer building **RatRace**. The project is a research-first, walkable **Godot 4.7.2** simulated AI society with a synchronized overhead mode. The repository contains a detailed specification. Follow it rather than inventing a different game.

## Read-first order
1. `README.md`
2. `CODEX_START_HERE.md` for active task
3. `docs/01_PRODUCT_REQUIREMENTS.md`
4. `docs/02_GODOT_ARCHITECTURE.md`
5. Relevant system-specific docs for the task
6. `docs/10_TESTING_AND_ACCEPTANCE.md` and `docs/13_SECURITY_BOUNDARIES.md`

## Essential product invariants
- Building types: `traditional`, `ai_native`, and `hybrid`. **Not every company/building runs an AI model.**
- AI resident agents may work at any building type, independently of its technical category.
- Human interaction (speech, requests, documents, commerce, reporting) can change resident beliefs and initiate permission-checked actions. Only verified actions update authoritative world state.
- There is a walkable 3D research mode and an overhead control-center mode. Both show the same entities/state, with camera transitions, not duplicate simulations.
- Vulnerability tests remain within intentionally vulnerable, isolated fictional environments; do not target real organizations, live industrial equipment, public internet assets, or unapproved endpoints.
- A simulated finding is not automatically a genuine zero-day. Preserve provenance and label all evidence.

## First milestone restriction
Build **Milestone 0 and 1** only in the first implementation session. They must launch in Godot with no paid APIs or backend services. Do not attempt an entire country, photorealism, live multiplayer, or production ICS emulation before the playable slice is stable. Continue to later milestones only on explicit instruction.

## Godot coding standards
- Use Godot 4.7.2 stable APIs; prefer **typed GDScript** and clear scene composition.
- Default to the **Compatibility** renderer for integrated Intel graphics. If user verifies faster Vulkan rendering, provide a switch but keep fallback.
- Prefer reusable `.tscn` scenes and small `.gd` scripts. Never encode all city logic in a monolithic scene file.
- `WorldStore`/`WorldService` owns authoritative entities and events; visuals consume state. NPC movement, UI, and camera must not directly change facility physics or security outcomes.
- All experiments, incident simulations, and conversations should be representable as structured events with stable IDs.
- In initial offline mode, use seeded deterministic mock residents and simulated dialog. Create interfaces so model-backed providers can be connected later.
- No provider secrets, tokens, or API credentials inside `.gd`, `.tscn`, `.tres`, or commits. AI providers are called by the future backend only.
- Implement input actions centrally and provide accessible controls, alternate keyboard navigation for key functions, and clear interaction affordances.
- Ensure save/load and world reset are possible (use `user://` for user saves; version-controlled seed files under `res://`).
- Favor readable code over clever abstractions; avoid unnecessary plugins.

## Expected folder layout
```
game/
  project.godot
  scenes/core/ scenes/world/ scenes/facilities/ scenes/npcs/
  scenes/ui/ scenes/player/ scenes/cameras/
  scripts/core/ scripts/world/ scripts/facilities/
  scripts/npcs/ scripts/ui/ scripts/cameras/ scripts/data/
  assets/models/ assets/materials/ assets/audio/
  tests/
server/                  # not created until backend milestone
config/ schemas/ docs/ examples/
```

## Workflow and change control
1. State a short task plan in your own response before editing.
2. Inspect repository files, identify relevant acceptance tests, and implement only the requested milestone.
3. Create or update tests alongside behavior changes. Validate JSON seed data and all modified scenes.
4. Try these commands where the executable is available (adapt binary name after detection):
   - `godot --headless --path game --editor --import --quit`
   - `godot --headless --path game --quit-after 120`
   - Use project-specific test scripts; never claim tests passed without running them.
5. Report changed files, what was implemented, verification output, known limits, and the exact next milestone.
6. Do not overwrite unrelated changes; use Git branches/commits for each milestone when possible.
7. If no Godot executable exists, still write coherent source but explicitly say static verification only; do not claim to have launched the scene.

## Safety and authorization
- Never wire the client to public targets or operational PLCs, SCADA servers, dams, utilities, or provider company internals.
- Synthetic data and deliberately vulnerable demos are allowed inside isolated research environments.
- Do not add internet-wide scanning, automatic exploitation of external targets, credential harvesting, or uncontrolled remote shell access as features.
- For potentially hazardous infrastructure scenarios, use abstract process-state transitions and safe interlocks instead of real actuator commands or sensitive operational parameters.
- Model-agent tool calls must pass deterministic authorization gates; AI-generated narration is not evidence of technical success.
- Default-deny lab network egress and make research sessions disposable and auditable.

## Definition of completion
No task is complete until user-observable acceptance criteria are demonstrated and relevant checks run. Always be truthful about missing graphics, APIs, or engine execution.
