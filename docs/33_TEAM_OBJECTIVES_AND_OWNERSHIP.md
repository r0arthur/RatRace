# Milestone 17 — Team objectives and exercise ownership

Shared sessions now have a bounded objective board for regional recovery exercises. The board identifies the responsible operator, supports explicit handover, and requires confirmed exercise closure before completion. Both cameras show the same backend-confirmed state. Avatar location and online presence confer no permissions.

## Use the board

Start the existing shared backend and connect distinct researcher identities:

```bash
bash scripts/launch.sh backend-shared
bash scripts/launch.sh remote-shared researcher-lee
bash scripts/launch.sh remote-shared researcher-morgan
bash scripts/launch.sh remote-shared researcher-sam
```

Prepare credentials with `shared-setup` first if needed. LAN setup remains documented in [Milestone 16](32_AUTHENTICATED_LAN_HOSTING.md); its real two-machine acceptance is still pending.

1. An operator starts a regional exercise in **K**. Open **Menu → Team multiplayer / researchers**.
2. Select the exercise under **Team objectives** and choose **Track my exercise**. Only its authenticated starter can add it; the backend requires the original committed start receipt from this archive epoch.
3. The objective names its owner and shows its root event, exercise phase and eventual closure event. It starts OPEN. The owner can **Restore source**, **Cancel objective**, or select another configured operator and **Hand over**. Handover applies only after confirmation. The recipient need not be online.
4. Continue the shared simulation clock. Source restoration can leave consumers recovering; it does not establish completion. Once the kernel has resolved the exercise and recorded `regional.exercise_closed`, the current owner can choose **Complete objective**.

Viewers inspect the same objectives and evidence with mutation buttons disabled. Direct HTTP, WebSocket and local UI callbacks also enforce role checks. Disconnect preserves a read-only confirmed cache. Reconnecting or restarting the authority retains ownership. A disconnected owner is still the owner. If the owner's account is removed or changed to a viewer in the configuration and the server restarted, another configured operator can **Claim vacated objective**; its reassignment is audited.

There are at most sixteen objectives per world generation, including completed/cancelled entries, and one objective per regional run. The goal is fixed to observing that run's recovery; clients cannot supply custom success claims, scores, process settings or arbitrary evidence. Untracked exercises retain existing operator controls. For a tracked OPEN objective, source-restoration requests require its current owner. Cancelling releases that extra ownership restriction. All operators retain the existing shared clock, reset and restore controls; ownership does not introduce an administrator role or remove those established permissions.

## Authority and durable evidence

The board is backend collaboration metadata. A command validates the current authority/generation, world revision, board revision, researcher role, owner and evidence under the same authority lock. It then stores the new board, bounded retry result and authenticated receipt in the checkpoint transaction, with a matching append-only coordination history entry. Publication and acknowledgment follow the commit. A failed checkpoint, history or audit write rolls back the whole transaction, retains the previous visible board/world and stops mutations until recovery.

Objective changes alone do not call simulation tools, advance time, create domain events or change facility state. Progress fields are projected from the validated regional run on each world packet. Completion stores that run's actual closure event ID. The original starter is checked against the committed authentication receipt; importing a snapshot containing a namespaced action ID cannot manufacture that proof in a new epoch. Ownership changes create their own receipts with no claim of newly generated domain events.

The existing version **9** domain save is unchanged. Older durable checkpoints without a board load an empty board and acquire the additive coordination field on the next shared write. Restart validates the board against the domain state, checks authenticated start evidence, and reconciles its revision/content with retained history. Missing/altered history stops startup. Exact command retries survive restart in the existing bounded command cache; changed content under a retained ID conflicts. The cache retains up to 256 control/coordination requests, rather than promising indefinite request-ID retention.

Reset/restore clears the current objective list and advances the board revision while preserving archived objective history and receipts. Domain snapshot export/import does not carry or invent live team ownership. Restoring an old run does not recreate its start authentication receipt in the new epoch. Offline play retains its existing standalone authority; the shared objective controls explain that a shared backend is required.

## Interfaces and client behavior

- Authenticated `GET /v1/team/objectives` returns the current authority/generation and bounded board projection.
- Operator `POST /v1/team/objectives` accepts a closed command and `X-Request-Id`, with the existing authority/generation headers. The WebSocket command kind `coordination` accepts the same payload and uses its envelope request ID.
- Operations are `create`, `transfer`, `claim`, `complete` and `cancel`. Every command includes `expected_revision` for the board and `expected_world_revision`. Creation selects `run_id`; other operations select `objective_id`; transfer additionally selects `owner_id`. No client can claim another submitting identity or role.
- Shared snapshot metadata adds `collaboration.coordination`: schema, board revision, sequence and objective rows. Rows contain stable IDs, creator/owner IDs, status, root/completion events, and derived phase/closure fields.

The Godot client validates bounds, closed shapes, identity formats and agreement with the incoming domain snapshot before replacing its cache. Older board revisions cannot roll back ownership even at the same world revision. Conflicting content at one board revision disconnects with the previous confirmed cache intact. Derived progress may change at the same board revision as the world advances. Controls wait for confirmation and do not optimistically edit owners or completion. Older recordings without coordination metadata remain readable.

## Validation and remaining work

```bash
bash scripts/launch.sh test-coordination
bash scripts/launch.sh test-coordination-scenes
server/.venv/bin/python -m pytest server/tests/test_coordination.py -q
python3 scripts/validate_coordination.py
bash scripts/launch.sh preview-coordination
```

Tests exercise actual in-process HTTP/WebSocket routes with two operators and a viewer, matching board/world snapshots, ownership gates, handover, closure, role changes, stale commands, concurrent writes, restart/retry, imported evidence, old checkpoints and transaction/history failures. Godot checks exercise packet rejection, ownership ordering, progress, real controls, pending confirmation, disconnect and offline fallback. The independent validator joins board transitions to authenticated receipts and actual kernel start/closure events. The native preview is a labeled recording, not a live multiplayer connection.

Evidence is retained under [artifacts/coordination](../artifacts/coordination/README.md). Real TCP/LAN clients and Docker execution remain unverified in this managed environment. This milestone adds no new physical calibration, provider integration or performance claim. Proposed Milestone 18 is a team session report with portable, validated objective/evidence export.
