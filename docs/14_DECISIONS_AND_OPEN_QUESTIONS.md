# 14 — Architectural Decision Log and Deferred Questions

## Accepted for initial implementation
- **ADR-001:** Godot 4.7.2 stable + typed GDScript rather than React/Three.js for primary 3D world. Rationale: user choice and integrated 3D editor; project is native-first, browser export considered later.
- **ADR-002:** Compatibility renderer first. Rationale: Intel iGPU + low-overhead MVP. Permit change after local benchmarking.
- **ADR-003:** Two modes one scene and one world state. Rationale: synchronization and repeatability.
- **ADR-004:** Three facility categories (`traditional`, `ai_native`, `hybrid`) and residents as independent actors. Rationale: preserves the user's correction that not all organizations are AI models.
- **ADR-005:** Offline deterministic mock-first implementation. Rationale: immediate playability and zero provider costs/API requirements.
- **ADR-006:** Authority through `WorldService` adapter; local until server added, backend authority in remote mode. Rationale: avoids split-brain simulations.
- **ADR-007:** AI proposes, policy/executor decides. Rationale: traceable authorized effects and scientific validity.
- **ADR-008:** Abstract critical infrastructure process state first. Rationale: safety, extensibility and scope control.
- **ADR-009:** Small RatRace vertical slice before city or country. Rationale: laptop hardware and integration risk.
- **ADR-010:** Event log with causation links, reset and replay. Rationale: reproduce research findings.

- **ADR-011:** M6 authoring uses a closed additive fixture on reserved district plots, with derived IDs and independent building services/resident brains. Rationale: portable configurations, atomic import and preservation of existing authority/workflows.

## Deferred choices (do not block M0/M1)
- Browser export versus Linux native distribution versus cloud streaming.
- Exact hosted model providers and evaluation terms/pricing.
- Which 3D character asset pipeline (procedural, rigged models, Mixamo-like licensed animation tools).
- Exact server database topology and cost model.
- Real-time multiplayer architecture and organization identity roles.
- Evidence export formats and research publication workflow.
- Scientific validity calibration against licensed public OT datasets.
- World builder UI complexity and scenario marketplace.
- Monetization or public launch strategy.

## Risks and mitigation
- **Scope explosion:** hold milestone exit gates, no premature country map.
- **GPU bottleneck:** low-poly art, instancing, distance-based NPC updates, Compatibility renderer.
- **Model costs:** scripted resident state, inference on meaningful interactions only.
- **LLM nondeterminism:** record inference traces and use event replay.
- **Unverifiable cyber claims:** validate executed state changes and accurate finding labels.
- **Safety/abuse risks:** isolated synthetic labs and explicit authorization, no real infrastructure links.
- **Fictional worlds resembling real brands:** clear simulated representations and no claim of real provider access.
