# 07 — UX, HUD, Immersive Mode and Overhead Research Center

## Design principle
A single coherent world should be approachable as a game and inspectable as a scientific experiment. Make the simulated world's causal state transparent; expose what the user can see, which role is active, whether an action is authorized, and whether the result is simulated, validated, or hypothetical.

## Core screens
1. **Launch/home:** Enter RatRace, Load Snapshot, Research Sessions, Settings (offline first).
2. **Immersive HUD:** mini location indicator, nearby interact prompt, facility name, current objective, event toast, simulation time.
3. **Interaction UI:** dialogue, building directory, read-only info, authorized terminal actions; never disguise test vs non-test.
4. **Control center:** overhead 3D map, inspector, entity filters, incident timeline, service dependency overlay, selected resident data.
5. **Research session:** scope, safe environment status, target, event/inference traces, defense configuration, replay/reset buttons.
6. **Reports:** seeded lab findings, validated causal evidence, versions and JSON export (Milestone 5).

## Controls (desktop)
| Action | Default |
|---|---|
| Walk | WASD / arrow keys |
| Camera look | Mouse (immersive) |
| Interact | E |
| Sprint | Shift (optional, low priority) |
| Jump | Space (optional) |
| Switch immersive / overhead | Tab |
| Inspect selected entity | I |
| Open event timeline | L |
| Open scoped research lab | B |
| Open World Builder | G |
| Pause world | P (solo/offline only) |
| Escape menu / release mouse | Esc |
| Overhead pan | WASD / middle mouse drag |
| Overhead zoom | Mouse wheel |
| Overhead select | Left click raycast |

Input actions must be defined in `project.godot`; show bindings in help menu, avoid overloading a key while dialogue is open, and make focused UI keyboard-navigable.

## UX flows
### Enter building
Approach entrance → proximity prompt → E opens building summary → choose Enter/Inspect/Research Terminal if allowed → loading/transit → interior scene. Show authorization on locked spaces. For first slice, entrance can be a menu without an interior.

### Talk to resident
Approach → E → dialogue window identifies resident, job and employer → choose friendly/question/research options → message becomes structured event → NPC response → policy-controlled workflow if applicable → event panel updates. Never expose privileged memory by default.

### Switch cameras
Third-person camera tween → overhead pivot above current district → maintain selected building/agent, current simulation time and event timeline. Return tween to saved avatar position. During tween, disable conflicting controls.

### Inspect causal event
Event feed item → select root event → cause links → affected entity highlight → system status before/after → confirmed/simulated label → research session if applicable.

## Content language
- Status labels: `NORMAL`, `DEGRADED`, `INCIDENT`, `RECOVERING`, `UNKNOWN`.
- Facility badges: `Traditional`, `Hybrid`, `AI-native`.
- Research labels: `Seeded scenario`, `Candidate finding`, `Validated in simulation`, `External verification pending`.
- Present effective auth decisions explicitly: `Allowed`, `Denied`, `Approval required`.

## Accessibility
- Readable text sizes, optional enlarged UI, high-contrast selections, keyboard alternatives, subtitles for spoken interaction, no color-only incident severity, adjustable mouse sensitivity, reduce motion option for camera transitions.

## First-scene screen layout
- Top-left: `RatRace` + simulation clock + mode.
- Top-right: selected building, entity type + status.
- Center: interact reticle in immersive; selection cursor in overhead.
- Bottom-left: controls reminder.
- Bottom-right: compact event feed with last 5 events.
- Tab opens overhead with side panel containing facility filters and event timeline.

## UX acceptance
- Switch modes under 1 second on the target laptop if possible, without resetting events.
- Panel selection matches 3D highlighted facility.
- Viewer can tell whether a building is AI-native/traditional/hybrid.
- Dialogue affects the visible event feed; camera/UI remain responsive.
- Disconnected backend never falsely displays completed research actions.
