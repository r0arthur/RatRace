# Milestone 19 — Independent researcher travel

Shared operators can book separate journeys while observing the same world. Lee can fly to the United States while Morgan sails to China; each client rides only its own vehicle, reaches only its own destination and retains its own country. Viewers can inspect the bookings but cannot depart. Offline travel keeps its existing single local charter.

## Controls

Open **Companies / Travel [F] → Travel**. The panel shows your current country and latest trip, the selected mode's occupied fleet slots, and the other recorded bookings. The roster contains the latest booking for each historical traveler; it does not claim that those accounts are currently online. Select a destination and mode, show the departure terminal on the map, walk within eight meters and choose **Board and depart**. Map focus does not move the player.

The shared authority enforces one active journey per operator. Each origin country has two ship slots, two plane slots and one helicopter slot. Different modes and origins have separate limits. A verified arrival releases the slot. The local boarding control is disabled during your journey, when the selected fleet is full, for viewers and while disconnected; direct requests still pass through authority checks.

Durations remain 36 simulation minutes by ship, 18 by plane and 24 by helicopter. Pause holds automatic time progression. Explicit authorized clock advancement retains its existing behavior. There is no piloting, ticket payment, cancellation, passenger grouping or transport economy. Slots represent bounded simultaneous charter bookings, rather than tracked physical fleet inventory.

## Ownership and authority

The existing `travel.depart` action retains the closed payload `destination_country_id`, `mode`, `position` and a matching destination target. The backend namespaces the execution ID with the authenticated principal and a hash of the external request ID. The kernel derives the booking owner from that execution ID; a payload cannot name an owner, move another booking, change arrival status or grant a viewer operator rights. A boarding position is a bounded client claim checked against the owner's verified origin terminal; this milestone does not add authoritative character locomotion or collision validation.

`ResearcherTravel` runs under `CompanyKernel` within the existing `LocalWorldAdapter` authority. New `travel.researcher_departed` and `travel.researcher_arrived` events carry the owner, journey ID and mode. Departure also records origin, destination and fixed departure/arrival clocks. Arrival cites its departure event and is emitted in sorted researcher order. The global offline charter/country is not changed by new shared bookings. Country worker staging, SQLite commit-before-acknowledgment, revision fencing, role checks and identity-scoped retries retain their existing boundaries.

There are at most eight historical traveler records and 64 new shared departures per world. Only the latest trip per researcher is projected in runtime state; the existing event/action ledger retains earlier provenance. Reaching either bound returns an explicit rejection. Reset starts a new bounded world and retains the backend's archived epoch; it does not silently discard evidence inside the current world.

## Presentation, reconnect and saves

WorldService selects the current authenticated researcher's booking and country. TravelController, the company panel, HUD and city-detail prewarming consume that selection. A teammate's booking cannot attach a vehicle, lock controls, pin a foreign destination for your trip or teleport your player. Presence remains separate presentation data and a fresh spawn slot cannot overwrite a confirmed journey or arrival.

A disconnected client freezes its last verified ride and keeps a read-only cache. It cannot advance or invent an arrival locally. Reconnecting during travel selects the confirmed progress. A fresh client that reconnects after arrival is placed at its own destination even if it never rendered the earlier ride. An applied arrival does not repeatedly teleport a player who subsequently walks away. Shared reset/restore clears presentation and follows the replacement generation's verified bookings.

Snapshots are now **version 10**, adding `company_state.researcher_travel` with `schema_version`, `sequence` and `researchers`. Restore replays all new booking actions/events, including capacity, origin transitions, fixed clocks, action ownership and arrival order, and compares the exact reconstructed runtime. Invalid saves fail on a disposable adapter, preserving the live world and durable epoch.

Versions 1–9 remain accepted. Missing older travel runtime becomes an empty owned-booking state; existing singleton charter state, events, action IDs, results and counters remain intact. An older shared charter still belongs to the authenticated-looking source ID already recorded in its departure, occupies one fleet slot, and prevents that owner from boarding again while in transit. Each old owner's last recorded arrival supplies their initial country for a new booking. Another researcher's old global country is not inherited. This migration does not retroactively authenticate imported files or strengthen the older singleton's legacy validation. Durable restart records the migration once without changing archive epoch; the retained genuine v9 fixture and v8 population fixture exercise both migration paths.

## Verification and launch

```bash
bash scripts/launch.sh test-researcher-travel
bash scripts/launch.sh test-researcher-travel-scenes
server/.venv/bin/python -m pytest server/tests/test_researcher_travel.py -q
python3 scripts/validate_researcher_travel.py
bash scripts/launch.sh preview-researcher-travel
```

The milestone passed **1,507 Godot checks**, the full **346-case backend suite**, and **19 independent validators**. New coverage includes 47 kernel checks, 18 real player/UI checks and 18 backend cases. Actual Godot country subprocesses matched complete local snapshots/events at all 24 scheduled ticks, including two independently owned arrivals. The backend routes run through authenticated in-process ASGI and the real Godot authority worker. Import, headless smoke, Python compilation and shell syntax also passed; retained outputs are described in [the evidence inventory](../artifacts/researcher_travel/README.md).

The native graphical preview displays actual recorded concurrent bookings in the real Godot Travel panel and is explicitly labeled recorded/read-only. Live TCP, simultaneous graphical network clients, actual two-machine LAN acceptance and Docker execution remain unverified in this managed environment. Shell socket creation is denied and only loopback is exposed. No transport-performance claim is made. Proposed next: **Milestone 20 — bounded authenticated team communication** under the same authority and permissions.
