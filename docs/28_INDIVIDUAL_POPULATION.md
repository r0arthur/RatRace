# Milestone 12 — Individual population behavior

Twenty-four existing office characters now have named, persistent individual records: two in each of the twelve cities. The remaining regional characters keep their existing presentation activities. Core residents and company employees retain their established workflows. The selected characters keep their original stable IDs and offices; this milestone adds no extra bodies or buildings.

## Play

Open **K → People** for the selected city's two individuals. Choose a person to inspect their current goal, energy, social need, personality, local service evidence, colleague relationship and latest eight memories. **Focus person** moves the overhead camera to their office. Walk up to the named person and press **E** to open the same panel.

**Ask about work** creates a scoped conversation and a memory labeled as an unverified request. **Suggest personal break** can produce a three-minute break during work, with a thirty-minute cooldown. **Check on colleague** schedules a message to the configured local colleague after two logical minutes. The completed message adds bounded rapport to both people and updates their social needs. Requests outside those permissions cannot operate equipment or restore regional services. Personal request retention is bounded to 128 accepted inputs per world epoch; action retries reuse their original results.

The clock drives individual decisions even when bodies are distant or hidden. Different shift and lunch times produce commuting, work, rest and off-duty goals. Low energy can trigger a short personal break; sociable individuals seek contact at a lower social-need threshold than careful individuals. A pair has at most one autonomously pending check-in. Relationships remain within the configured city pair. Confirmed local administration/business interruptions change work goals to waiting for service; the individual's messages and rest cannot repair that service.

Existing doorway/aisle paths lead working people to their desks. A personal break uses a seated drinking pose at the existing chair; off-duty and commuting goals use the office courtyard. These remain presentation paths. Personal state and deadlines live in the authority. No resident physically walks between offices to deliver the local message, and this slice adds no homes, transport simulation, inventories or economic accounting.

```bash
bash scripts/launch.sh preview-population
bash scripts/launch.sh test-population
bash scripts/launch.sh test-population-scenes
server/.venv/bin/python -m pytest server/tests/test_population.py -q
python3 scripts/validate_population.py
```

The preview opens an actual paused offline world with a completed colleague check-in and a personal break in progress. It remains interactive. The backend uses the same panel and domain rules; disconnected clients keep a read-only confirmed cache. `GET /v1/population?region_id=...` supplies scoped records, and `GET /v1/worlds/district-zero/entities?type=population` supplies the roster. Personal actions use the existing action endpoint with `action_type: population.talk`, a configured person ID and one fixed `topic`: `greeting`, `work`, `break` or `check_in`.

## Authority, replay and migration

The population kernel executes after confirmed regional service samples. Country-worker ticks stage population changes in the same candidate as all other domain updates. One clock, one event order and SQLite commit-before-publication remain in effect. Pure country workers receive no personal records. Personal conversation is deterministic and offline; it does not call a provider or grant model tools.

Snapshots now use version **9**. They retain personal plans, pending messages, bounded relationships, memories and the population history boundary. Restore replays personal events against scoped input actions, service evidence, personal cooldowns, message deadlines, needs and existing causal parents; altered personal records fail atomically. Version 8 snapshots without population data initialize people at the saved clock and revision without adding earlier personal memories. A durable version 8 checkpoint migrates in a new transaction within the same event archive epoch. Subsequent restarts recover the migrated checkpoint exactly. Earlier supported snapshots still load through the adapter's established migrations.

Personal decisions create structured events: conversations, planned breaks, planned/completed check-ins and activity changes. Local service reactions cite existing regional or RatRace service events. Memories distinguish requests, personal decisions, approved colleague messages and measured service changes. Domain relationships and personal history persist; exact regional body positions continue to reconstruct from scene paths when loading, as in earlier milestones.

## Scope and acceptance

Acceptance covers all twenty-four existing bodies and offices, autonomous need decisions, explicit requests, scoped colleagues, memory limits, exact snapshot/replay, legacy migration, durable restart, rejection of altered records, country-worker parity, presentation suspension, nearby interaction and confirmed remote behavior. [Artifacts and executed checks](../artifacts/population/README.md) retain the inputs, snapshots, independent reconstruction and graphical preview.

This is a deterministic, fictional population slice. It adds no model weights, unrestricted autonomous tools, multi-user identities or full individual behavior for every visible citizen. It makes no new FPS or national-scale performance claim. [Milestone 13](29_ABSTRACT_CAPACITY_AND_RECOVERY.md) extends the abstract regional process model with bounded stocks, queues and recovery rates.
