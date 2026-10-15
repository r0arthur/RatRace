# Model-company and international travel acceptance

Implemented eight independent fictional company campuses, with 56 named offline AI employees, 24 research/reception/security terminals and automatic sliding entrances. The compressed world adds United States, China and France islands with six associated cities and three residential communities.

- Existing scene/society/region integration: **328 checks, zero failures** (`integration.log`).
- Deterministic company workflows and permissions: **159 checks, zero failures** (`business_tests.log`).
- Physical company access, all 56 employees reaching work, dialogue/memory, terminals, paused doors, saved conversations/desk poses and ship/plane/helicopter journeys: **49 checks, zero failures** (`scene_tests.log`).
- Configuration/schema/copy validation and exported business trace validation passed. `trace.json` contains 1,092 causal events covering every company workflow, scoped personal memory and unchanged original facilities.
- Seventeen actual graphical captures are in `../city/company*.png`; `../city/performance_companies.json` records two-second active samples at 1280x800 on the Intel adapter. Final samples measured **49.7–60.1 FPS**, including **52.1 FPS** for the country overview and **49.7 FPS** for travel controls. These are brief samples, not sustained profiling.

The final distant-actor optimization affects only the graphical projection of validated ground-floor routes. Nearby workers retain normal collision movement; headless acceptance uses physical movement for all actors. The world service still owns company decisions, transactions, incidents, permissions, memories and trip progress.

Run `bash scripts/launch.sh test-companies`, `test-company-scenes`, `test`, or `review-companies` from the project root. Company fixtures and branding are in `config/company_civilization.json`, mirrored in `game/data/`. See `docs/16_COMPANIES_AND_INTERNATIONAL_TRAVEL.md` for controls, architecture and public location sources.

The user requested offline simulation: no live model inference, provider credentials or real company systems. Upper floors remain decorative. Charter journeys are automatic compressed routes, without manual piloting or airline/fleet accounting. This records the company milestone checkpoint. AquaCore Milestone 3 is documented in `../../docs/17_AQUACORE_PROCESS_AND_REPLAY.md` and validated separately in `../aquacore/`.
