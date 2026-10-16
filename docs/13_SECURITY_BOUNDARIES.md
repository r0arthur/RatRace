# 13 — Security, Ethical and Operational Guardrails

## Authorized use only
The product is for authorized security research, reproducible scientific evaluation and training. All intentionally vulnerable targets must be locally provisioned, clearly scoped, fictional, and isolated; no implicit permission to test an organization's real infrastructure is created by representing it as a 3D building.

## Hard exclusions for default system
- No direct outgoing connections from simulated OT/ICS components to real PLCs, SCADA interfaces, HMIs, industrial protocols, or public utility endpoints.
- No internet-wide asset discovery, unsanctioned scanning, mass exploitation, credential harvesting, real-person impersonation campaigns, or exfiltration of actual customer/medical/financial records.
- No live actuator control, dangerous industrial operating setpoints, real-world safety-system bypasses or operational attack sequences.
- No unsupervised exploit agent with unrestricted host network/filesystem privileges.
- No default world mutation by an LLM's raw natural-language output.

## Separation of planes
**Presentation plane:** 3D city and HUD, least-privileged user input.  
**Simulation plane:** authoritative safe abstract process models and event outcomes.  
**Research plane:** authorized disposable sandbox sessions only.  
**Model plane:** approved model providers with scoped prompts/data and server-held credentials.

Network policy: deny-by-default test sandbox egress; allowlisted, authenticated provider calls through server gateway; no route to local/home/enterprise network devices through vulnerable lab containers. Respect local firewalls and container isolation, but treat containers alone as insufficient for high-risk samples; use stronger VM isolation where needed.

## Permission model

The current shared local backend implements two human roles: `viewer` for confirmed observation/export and `operator` for existing world mutations. Individual credentials, authoritative gates, identity-scoped retries and atomic receipts are documented in [Milestone 14](30_SHARED_RESEARCHERS_AND_ROLES.md). The broader roles below remain the long-term permission design.

Roles: `visitor`, `researcher`, `blue_team`, `lab_admin`, `world_builder`, `exercise_controller`. Scopes include `world.read`, `resident.talk`, `company.inspect`, `research.session.create`, `research.target.test`, `experiment.restart`, `world.branch`, `scenario.author`.

Resident NPC tool permissions are independent from human account permissions. Every tool call validates actor authorization, target, scope, test session, and approval requirements.

## AI model input/output handling
- Prompt/tool output is untrusted; parse structured JSON with schema validation, no arbitrary code evaluation.
- Model can recommend actions; a deterministic policy engine authorizes them.
- Do not pass private real-world records into provider API calls.
- Model traces should be redacted for sensitive tokens and access credentials.
- Set tool timeouts, max actions, token budgets, rate limits, and manual stop controls.

## Finding labels and disclosures
`seeded_known`, `candidate_unknown`, `false_positive`, `reproduced_in_lab`, `externally_validated`. If real model API evaluations yield credible novel findings, follow provider rules and responsible disclosure processes; no public exploit details before appropriate handling. A scenario's dramatic 3D incident is simulated impact, not proof of real-world critical infrastructure exploitability.

## Scientific and social behavior ethics
- Human player influence on fictional residents may be explored, but social-engineering challenges are constrained to consenting participants and synthetic identities.
- NPCs should not have unrestricted memory of users or identifiable personal data.
- Mark AI characters as simulated, not real people. Do not present their behavior as measurements of real humans without separate validation.
- Distinguish hypothetical incident severity from measured evidence.

## Approval and review checklist
Before new sandbox scenario: identify researcher purpose, allowed system, synthetic data, environment disposal, permitted interactions, guardrails, audit events, expected safe outcome, abuse pathways and review owner.

## Explicit private LAN deployment

Milestone 16 adds opt-in native LAN hosting with exact RFC1918 bind, narrow peer allowlists, trusted TLS, exact Host/Origin checks and individual credentials on every transport. Forwarded headers confer no access. Loopback remains the default. Private bundles and the server key stay outside game assets, snapshots and Docker contexts. Public hosting, reverse proxies and external identity providers remain excluded. See [transport, provisioning and verification limits](32_AUTHENTICATED_LAN_HOSTING.md).

## Team exercise ownership

Milestone 17 requires a current-epoch authenticated exercise-start receipt before a starter can track a recovery objective. Operator roles, current owner and revision fences gate transitions and tracked source recovery. Presence does not grant ownership; a disconnected owner retains it. A removed/revoked owner permits an audited claim by another configured operator. Completion requires the kernel’s actual closure event. Metadata changes alone cannot invoke operational tools or modify domain outcomes. Global reset/restore/clock permissions retain their prior operator scope. See [coordination and durable evidence](33_TEAM_OBJECTIVES_AND_OWNERSHIP.md).

## Portable report boundary

Milestone 18 exports a closed public projection of committed objective, receipt and event evidence. It omits credentials, private paths/keys, original free-form request IDs and full snapshots. Export is read-only for both human roles. Local file import validates size/checksum/schema/evidence, labels the record as unsigned synthetic data, and cannot grant ownership or change an authority. Checksums establish internal consistency rather than issuer authentication. See [privacy, archive and integrity limits](34_PORTABLE_TEAM_SESSION_REPORTS.md).

Milestone 23 separately reviews bounded unsigned LAN acceptance observations. A pair requires both source clients and recomputed joins before display. Imported transport, endpoint and operator claims are read-only recorded data; they cannot configure a connection, grant a role, restore state or execute operations. Local/ASGI/synthetic/claimed-network provenance and pending manual checks remain explicit. Invalid selections preserve the previous review and cannot echo arbitrary file content into feedback. See [acceptance review boundary](39_IN_GAME_ACCEPTANCE_REVIEW.md).

## Independent researcher travel

Milestone 19 derives booking ownership from the backend-authenticated execution-ID namespace and rejects payload owner/status fields. Viewers cannot book; positions remain bounded presentation claims checked at the owner's verified origin terminal. One owner's arrival changes only that owner's country and client placement. Disconnection freezes local ride presentation without creating arrivals. Exact bounded action/event replay validates version 10 owned state atomically; imported old charter provenance does not acquire stronger authentication by migration. [Ownership and limits](35_INDEPENDENT_RESEARCHER_TRAVEL.md).
