# Milestone 13 — Abstract capacity and recovery

The regional panel now offers **Capacity pressure and backlog recovery**, a fixed fictional exercise (`REGION-CAPACITY-01`). It models partial service supply, limited recovery rates, a finite care buffer and two office work queues. The exercise uses illustrative service units; its coefficients have no physical or clinical calibration.

## Play

Open **K**, select an aggregate city such as **Harbor Reach**, and select the capacity scenario. Choose whether country support is enabled and start the exercise. Advance the shared clock to inspect supply, care availability, buffer stock and administration/business queues. The history chart shows measured logical minutes; hover to inspect individual samples. RatRace retains its established live kernels and cannot start a second aggregate exercise.

Source recovery begins the recovery phase. The run resolves only when every service is fully available, the care buffer is full and both office queues are empty. Existing country-owned teams, dispatch delays, reviews, manual recovery permissions and personal service reactions apply. A person's conversation or break cannot repair service supply.

**Compare** runs baseline, support-enabled and support-disabled variants in private snapshot copies. Reports include history, peak queues, unserved care units, full recovery time, event provenance and replay results. The baseline contains no pressure exercise and is labeled accordingly. Comparisons leave the shared world unchanged.

```bash
bash scripts/launch.sh preview-capacity
bash scripts/launch.sh test-capacity
bash scripts/launch.sh test-capacity-scenes
server/.venv/bin/python -m pytest server/tests/test_capacity.py -q
python3 scripts/validate_capacity.py
```

The preview opens a paused offline world at minute eight, when the source has recovered but the buffer and queues still need recovery. It remains interactive. The regular backend exposes the same confirmed panel; a disconnected client retains a read-only cache.

## Fixed model

The exact configuration is stored in `config/capacity_simulation.json`, mirrored in `game/data/` and constrained by its schema. Actions select this scenario and the existing support option; they cannot submit arbitrary model parameters.

| Quantity | Fixed illustrative rule |
|---|---|
| Source capacity | 40% during the eight-minute disruption, then 100% |
| Consumer recovery | At most 20 percentage points per logical minute; reductions apply immediately |
| Care demand | 100 service units per minute |
| Care buffer | Initially full, bounded to 400 units |
| Additional buffer refill | Up to 80 units per minute once water supply reaches 100% |
| Each office's work | 100 units arrive per minute; up to 150 units are processed at full capacity |
| Each office queue | Bounded to 800 units; overflow is explicitly counted as discarded |
| Integration | Integer one-minute steps, with a maximum 24-minute history |

Declared directed dependencies determine consumer capacity. Existing redundancy is available only after a permitted support delivery and while the source is degraded. The water service produces supply for the care buffer; care delivery cannot exceed available stock plus current production. Office capacity controls how much submitted work can complete. Queues and stocks never become negative.

Every projection verifies these conservation identities:

```text
initial buffer + produced = remaining buffer + delivered + spilled
requested care = delivered care + unserved care
submitted work = completed work + pending work + discarded work
```

The configured unsupported case has a minimum care availability of 60%, 80 unserved care units and a peak of 290 pending units in each office. Full recovery takes 15 minutes. With available support delivered at minute three, the care buffer prevents any unmet demand, each office peaks at 90 pending units and recovery completes at minute eight. These results describe this fixed synthetic fixture, not real service performance.

## Authority and persistence

`CapacityModel` is a pure calculation used by the existing regional kernel and country sample workers. The kernel owns run state, samples, deadlines, scoped staff actions and causal events. Root exercise events retain the exact fixed model and its configuration digest. Restore verifies those assumptions, then reconstructs all regional values and measured minima before accepting state. Derived buffer/queue history is calculated from the validated run; it is not a second mutable authority. Resolved histories freeze at the final sample.

Snapshot version **9** remains unchanged. Existing snapshots and the earlier binary power/telecom exercises retain their established rules. The private country-worker handshake now covers both regional and capacity configurations. Worker results are verified and staged in the same central tick as personal behavior; SQLite commit still precedes publication. Pure country workers receive no personal records.

Full regional rows may include a bounded `process` object with totals, two queues and at most 25 history points. It is available through full regional HTTP detail and selected-city WebSocket packets. The client validates its closed shape, balances, ranges, identity and measured care value before replacing a confirmed regional cache. Charts only consume that projection.

## Evidence and remaining scope

[Retained artifacts](../artifacts/capacity/README.md) cover offline replay, backend replay, exact local/country-worker parity, durable mid-recovery restart, worker replacement, altered-snapshot rejection, actual subscription packets and UI checks. The independent Python validator reconstructs the recurrence from recorded inputs and checks every pressured sample rather than trusting report totals.

This slice adds no device protocols, operational setpoints, calibrated hydraulics, clinical model, general-purpose solver, live model inference or multi-host authority. It makes no new FPS claim. Live TCP and Docker execution still need validation outside the managed environment. [Milestone 14](30_SHARED_RESEARCHERS_AND_ROLES.md) adds shared researcher identities and viewer/operator permissions under the existing backend authority.
