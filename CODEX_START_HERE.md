# First prompt for OpenAI Codex

**Copy the following message into Codex after placing this whole documentation kit in a local folder and opening Codex there.**

---

You are the lead developer of **RatRace**, a Godot 4.7.2 GDScript 3D security-research simulation. Read `AGENTS.md`, `README.md`, and every relevant file under `docs/` before implementing. The machine is Debian 13 on a Lenovo ThinkPad T14 Gen 5 (Core Ultra 7 165U, Intel integrated GPU, 32 GB RAM, ~75 GB free). Prioritize a compact, performant 3D prototype.

**Implement only Milestone 0 and Milestone 1** from `docs/11_ROADMAP_AND_BACKLOG.md` as an actual runnable Godot project under `game/`. This is not a React/Three.js project. Use typed GDScript, Compatibility renderer, primitive/low-poly prototype meshes, and no external models or paid APIs.

Required first deliverable:
1. A Godot project with a launchable main scene, proper directories, input map, and reusable scenes/scripts.
2. A small walkable 3D industrial city block (road, terrain, 3 labeled/interactable buildings: AquaCore water plant, NovaMind AI company, City Office traditional company).
3. An avatar with WASD movement, mouse-look and sensible collisions; interact with nearby buildings/NPCs using `E`.
4. A smooth camera switch using `Tab`: third-person immersive exploration <-> overhead city research view; camera modes refer to one WorldStore and scene.
5. A minimal overhead info panel listing organizations, type (`traditional`, `hybrid`, `ai_native`), current status, and a selected entity. Select buildings in both views.
6. At least three low-cost, locally simulated AI-resident placeholders walking between waypoints or following simple schedules, each with a name/job/employer.
7. A minimal dialogue panel where talking to an NPC creates a deterministic `conversation.started` or `resident.request` event in a visible event timeline; no LLM needed yet.
8. Load basic world data from version-controlled configuration (or equivalent Godot-friendly copy) and expose a reset-to-seed action.
9. Basic test/smoke validation of scene loading and data consistency, with README launch instructions.

For the first milestone use **only one authoritative local world state**, zero online connections, and clearly separated UI/visuals/simulation logic. Write the code, run the project headlessly if Godot is installed, fix errors, and explain how to open the scene in the Godot editor. If Godot is not installed, detect this, state the limitation and provide exact installation steps without claiming runtime verification.

Follow all acceptance criteria in `docs/10_TESTING_AND_ACCEPTANCE.md`. Do not attempt future model-API integration, real ICS protocols, live attacks, world-scale infrastructure, or multiplayer yet. Finish with a short change log, commands/results, screenshots only if genuinely captured, and the next task from `docs/12_CODEX_MILESTONE_PROMPTS.md`.

---

## After Milestone 1

Do not paste the entire long-term roadmap as an instruction to implement all features at once. Feed Codex the next staged prompt from `docs/12_CODEX_MILESTONE_PROMPTS.md` and review acceptance checks between stages.
