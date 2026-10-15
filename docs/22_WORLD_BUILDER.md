# Milestone 6 — World Builder

Press **G** or choose **Esc → World builder**. The form creates an organization, a visible facility and its AI resident roster through the active world authority. It works offline and with the existing backend/Docker setup.

## Place the conventional bank

The builder opens with **Community Bank** selected. Its facility type is `traditional`, its core model services are empty, and its customer-service worker and reviewer each have an independent mock brain.

1. Edit the stable key, organization, sign/name, sector, description and reserved plot in **Facility**. The four plots sit north of RatRace; placement and workstation routes have physical clearance checks.
2. In **Staff**, edit names, roles, individual brain assignments and same-day work/break schedules. Add or remove staff, up to four per building.
3. Configure provider links and redundancy in **Dependencies and challenges**. Seeded challenge references retain their original AquaCore target scope.
4. Choose **Validate draft**, then **Place draft in world**. Validation previews the separate core-model and AI-staff counts. The bank's sign and inspector show `traditional`, zero core AI services and two AI staff.
5. Choose **Focus placed building**, use the overhead builder destination, or cycle selections with **Q**. Walk through the open bank doorway and approach a staff member with **E**. The existing conversation workflow can open a synthetic review ticket; the configured reviewer acknowledges it through the same organization-scoped policy.

`hybrid` and `ai_native` facilities are also supported. They require at least one registered core model service. Switching to `traditional` clears and disables those core-service checkboxes, while resident brains remain independently editable. Assignments use the existing offline mock registry; this milestone installs no model weights or provider credentials.

## Export and import

**Import and export** accepts a portable JSON fixture. **Export placed world** writes the authored configuration to `user://world_builder.json` and displays it in the editor. **Read exported file** loads that file, and **Place imported fixture** validates and applies it. This file contains builder additions to RatRace; normal F5/F9 snapshots also retain clocks, conversations, memories, tickets and other world state.

Fixtures contain schema/world versions, a synthetic-data marker and up to four entries. Each entry has a stable key, organization/facility metadata, plot, type, building model services, employee roster, registered dependencies and seeded challenge references. Entity and system IDs derive from the stable key; runtime state, file references, network endpoints, arbitrary tools and credentials are excluded by the closed contract.

Reimporting the same configuration is a no-op. A changed entry with an existing key or a second owner of an occupied plot is rejected. Batch imports validate every entry before adding any entity. Use another key and free plot for a new facility, or reset/load a fresh world before importing a replacement configuration. Moving, deleting and rewriting live businesses are outside this additive creator slice.

The contract is [builder_fixture.schema.json](../schemas/builder_fixture.schema.json). The Godot authority enforces its closed fields and domain rules; Python independently validates the JSON schema, schedules, provider/service pairs, identities and materialized world records. [builder_bank.json](../config/builder_bank.json) is the repeatable acceptance example. [world_builder.json](../config/world_builder.json) fixes plot coordinates, budgets and the local `world_builder` capabilities.

## Authority and persistence

The builder submits `builder.apply` through `WorldService`; presentation nodes read committed records. Applying a fixture preserves existing residents, memories, conversations, company workflows, facility incidents and research sessions. It adds new staff to the existing society at the current simulation time. Role-derived tools and work relationships control their synthetic ticket workflows.

Creation events record the approved configuration, its digest, entity IDs and source action. Version **6** snapshots preserve configuration, creation provenance, entities and society state. Restore checks materialized records against the approved configuration and validates creation evidence before an atomic commit. Versions 1–5 initialize an empty builder when its state is absent. Reset removes the additions and their scenery; loading a snapshot reconstructs them.

The local researcher is configured with `scenario.author`, `builder.apply` and `builder.export`. The backend retains its existing local session credential and authority/generation checks. Pending placement creates no local entity or body; only the confirmed backend snapshot creates the shared scenery. Disconnect disables placement/import while preserving export of confirmed cached configuration.

| Endpoint | Purpose |
|---|---|
| `GET /v1/builder/catalog` | Reserved plots, providers, budgets and capabilities |
| `GET /v1/builder/fixture` | Portable authored configuration |
| `POST /v1/builder/fixture` | Validate and add a fixture through the world authority |

The POST body contains `request_id`, `expected_revision` and `fixture`. The Godot client uses the established WebSocket `action` command with `action_type: builder.apply`, target `district-zero` and payload `{"fixture": ...}`. The existing Docker image includes the new scripts and mirrored data without another service.

## Scope and checks

Limits are **four facilities**, **four staff per facility** and a **64 KiB fixture**. Placement uses reserved plots and one reusable furnished office building. Provider dependencies are declared and shown as configuration references; they remain inactive in the incident engine. New facilities have a fixed configuration-only availability model. General sector effects are the next milestone. Selecting a challenge reference does not retarget the existing AquaCore research fixture or launch an unimplemented scenario.

```bash
bash scripts/launch.sh test-builder
bash scripts/launch.sh test-builder-scenes
bash scripts/launch.sh test-backend
python3 scripts/validate_builder.py
bash scripts/launch.sh review-builder  # graphical captures when a display is available
```

The current run passed **69 builder kernel checks**, **30 builder scene checks**, and all **84 backend tests**, including **17 new builder tests**. All **847 Godot checks**, six independent fixture/export validators, editor import and a 120-frame headless smoke run passed. Scene checks cover plot and capsule clearance, forms, conventional-bank signs, staff conversations/review, overhead selection, menu/form dimensions, export, reset/save/load and delayed remote confirmation. Backend tests use actual HTTP/WebSocket handlers and the real Godot worker over in-process transports.

[Retained builder evidence](../artifacts/builder/README.md) includes portable fixtures, materialized snapshots and actual logs. The graphical capture attempt could not initialize X11/Wayland, so no screenshot or new FPS measurement is claimed. Docker daemon access and live TCP remain blocked by the managed environment. The next roadmap milestone is **Milestone 7 — Additional sectors and cooperative research**.

The current Milestone 7 runtime uses version 7 snapshots and can activate authored provider links during an explicitly selected curated service exercise. Outside exercises, builder creation retains the configuration-only process state described here. See [connected services](23_CONNECTED_SECTORS.md).
