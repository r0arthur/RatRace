# AquaCore process, dependencies and replay

Milestone 3 adds an active abstract facility engine to the existing offline world. `LocalWorldAdapter` owns `FacilityKernel`; the four facility records hold process state, and `world.facility_state` holds incident history, evidence pointers, recovery deadlines, maintenance requests and pending staff notifications. Company operations and resident routines continue on the same logical clock.

## Play

Press **H** or choose **AquaCore operations** in the menu. The operations panel works in either camera mode. Walk through AquaCore's open doorway and press **E** at the visitor terminal to open it locally. The ground floor combines reception, engineering desks and operations; its wall HMI shows live treatment, health, storage, power and communication readings. Four staff workstations retain their physical entrance and exit routes.

The panel has **Operations**, **Incidents and staff**, and **Compare and replay** tabs. The **Dependency map** button changes the camera and selects AquaCore; it leaves the researcher where they are. The overhead overlay draws the configured directed edges, with green availability, amber backup/reserve/fallback and red unavailable service. The power, telecom and hospital locations have inspectable service-monitor consoles. These are abstract provider/consumer exhibits, rather than full utility and hospital interiors.

Use the pause, 1x/4x and deliberate three-minute advance buttons. Automatic time and process progression freeze when paused. A deliberate advance processes every intermediate logical minute. At 1x one real second advances one fictional minute.

## Exercises and maintenance

**Power outage / working backup** starts `WTP-DEP-01` with available configured backup. EmberGrid's service becomes unavailable; AquaCore enters `CONTINGENCY`, uses `BACKUP` and retains 100% treatment availability. Horizon Hospital keeps its service through its independently configured power backup. The confirmed incident identifies the failed provider; protected consumers are not listed as degraded.

**Power outage / failed backup** uses the same source outage with unavailable AquaCore backup. Its independent interlock enters `SAFE_SHUTDOWN` and removes treatment availability. The hospital's fictional water reserve lasts six logical steps. Only when that reserve is exhausted does hospital service fall to 60%. These values are toy normalized rules, with no operational meaning. Source recovery is scheduled after twelve logical minutes, or can be requested early. Availability and storage recover gradually; the incident closes after the service, equipment and reserve checks all pass. The temporary backup condition returns to its original value.

**Telecom outage / local fallback** removes Cedar's service for eight logical minutes. AquaCore switches communications to `LOCAL_FALLBACK`, while conventional treatment remains available. A telecom disruption does not create an invented water failure.

**Verified equipment fault** lowers fictional equipment health to 55 points. Daniel can propose a repair against its measured incident. Sarah must approve independently, using her supervisor relationship and `ticket.approve` capability. Both must be on duty. The four-minute repair deadline and subsequent bounded recovery are authoritative; pending proposals, visitor claims and narration cannot improve equipment. General source recovery cannot bypass this approval. Existing social review tickets retain their unverified-report status and have no equipment effect by themselves.

Disabling **advisory AI** disconnects both fictional advisory services from their presentation status. The conventional process keeps working, and no physical incident is generated. This preference is saved separately from resident brains and plant processes.

## Causality and staff

```mermaid
flowchart LR
    P[EmberGrid electricity] -->|active electricity edge| W[AquaCore treatment]
    T[Cedar telecom] -->|active telecom edge| W
    W -->|active water edge| H[Horizon Hospital reserve]
    P -->|active electricity edge| H
```

Both the world's active directed edge and the consumer's declared dependency are required. Backup additionally requires declared redundancy and an available backup service. Adjacency, text claims and company service incidents do not convey physical effects. The engine evaluates only these supported edges in a fixed bounded order; it cannot create an unbounded cascade through arbitrary graph cycles.

`facility.scenario_started` identifies the seed and controlled variant. Verified inputs produce `facility.process_changed`, `facility.status_changed` and `dependency.evaluated` records with predecessor IDs. `incident.opened` requires measured service degradation; its evidence identifies each affected service. Incidents progress through `DETECTED`, `TRIAGING`, `CONTAINING`, `RECOVERING` and `RESOLVED`. Severity is moderate for a single organization and major for confirmed cross-organization service impact. A protected backup transition is a contingency, without a downstream outage.

Sarah coordinates continuity, Ama reviews audit evidence, Michael checks synthetic telemetry, and Daniel reviews maintenance needs. Kwesi, Alex and Esi subscribe to their relevant utility/consumer observations. Notifications wait until staff are on duty; each recipient stores the source in their bounded personal observations and briefly responds before resuming their routine. They do not gain raw process-control tools. Corporate incidents remain within their owning model company.

## Comparison, export and persistence

From a fully recovered world, **Build comparison and verify replay** creates three private copies of one snapshot: normal baseline, working backup, and failed backup. Each runs for the same 32-minute horizon. The chart displays plant and hospital availability; hovering shows each case's values at the chosen minute. Metrics report minimum availability, degraded minutes, affected facilities and recovery time. The initial snapshot and recorded structured inputs reproduce the whole event/state trace, including background company work; matching digests are reported for each case. The live world is unchanged.

**Export report** writes `user://aquacore_comparison.json`, including the initial snapshot, input tapes, samples, metrics, process projection, causal events and replay evidence. Native and JSON-restored snapshots use consistent company iteration order and normalized process numbers.

Version **4** world snapshots save incidents, reserve countdowns, recovery deadlines, advisory preference, pending staff observations and maintenance approvals alongside existing company memories, travel and presentation state. Earlier snapshots receive the normal process defaults. Load validation checks ranges, known process flags, transition evidence, active dependency scope, incident evidence and maintenance authority before changing the live adapter. A failed load is atomic. Incident history is bounded to 32 per snapshot; starting another exercise requires a recovered baseline and available history capacity.

## Validation and limits

Run `bash scripts/launch.sh test-aquacore`, `test-aquacore-scenes`, `test-companies`, `test`, and `review-aquacore`; run `python3 scripts/validate_config.py` and `python3 scripts/validate_aquacore.py`. The facility suite exports `artifacts/aquacore/comparison.json`, `active_snapshot.json` and `maintenance_snapshot.json`. Actual graphical captures and brief active FPS samples are under `artifacts/city/aquacore_*.png` and `performance_aquacore.json`.

All process values, employees, service incidents and records are synthetic. This implements availability and reserve rules, not chemistry, real machinery, industrial protocols, PLC control or operational setpoints. The facility shares a compact ground-floor control room; separate laboratory and emergency-room interiors are still future work. The subsequent [backend](19_BACKEND_AND_MODEL_GATEWAY.md) and [research lab](21_ISOLATED_RESEARCH_LAB.md) milestones are now implemented. The next roadmap milestone is **Milestone 7 — Additional sectors and cooperative research**. The user's offline preference remains in effect; live provider configuration would be a separate step.
