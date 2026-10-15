# Milestone 15 — Team multiplayer and researcher avatars

The shared backend now supports one **RatRace Research Team**, with up to eight authenticated researchers online together. Each client controls its own walkable avatar and camera, sees named teammate avatars, and observes the same authoritative exercises. Viewer/operator permissions still apply to world changes. Viewers can walk, change their own camera and locate teammates without gaining operator permissions.

## Start a local team

Prepare the private local credentials once, then keep the backend running:

```bash
bash scripts/launch.sh shared-setup
bash scripts/launch.sh backend-shared
```

Open separate terminals for the players:

```bash
bash scripts/launch.sh remote-shared researcher-lee
bash scripts/launch.sh remote-shared researcher-morgan
# Optional observer, with an independently movable avatar:
bash scripts/launch.sh remote-shared researcher-sam
```

Lee and Morgan are operators; Sam is a viewer. Each identity gets a separate spawn point and a colored nameplate. Use the existing **WASD/arrows**, mouse look and **Tab** camera controls. Moving a player does not advance or unpause the simulated world. One operator controls the shared simulation clock and existing exercise actions through the usual panels.

Open **Menu → Team multiplayer / researchers** for the actual online team, roles and camera modes. Select a teammate and choose **Locate teammate** to focus your overhead camera on their reported position; your avatar stays in place. The configured researcher directory and durable command receipts remain separate from the online roster. **Rejoin team** reconnects your presence explicitly if another client has taken over the same identity. Use distinct researcher credentials for distinct players.

The existing local launch and credential boundaries remain in place. This slice supports multiple local clients on the same workstation. LAN/public hosting, remote identity services, multiple team rooms, chat and matchmaking are not included. The managed environment blocks live socket binding, so the retained multiplayer proof uses actual ASGI application sockets and native rendering of their recorded packets. Simultaneous graphical TCP clients and Docker execution still need validation outside that restriction.

```bash
bash scripts/launch.sh test-team
bash scripts/launch.sh test-team-scenes
server/.venv/bin/python -m pytest server/tests/test_team.py -q
python3 scripts/validate_team.py
bash scripts/launch.sh preview-team
```

The preview shows Sam's local avatar and Lee's recorded teammate avatar, then opens the team panel. It is labeled as a recorded, read-only co-op preview; it does not pretend that another live player is connected.

## Presence and movement protocol

`/v1/team/stream` is a separate authenticated WebSocket for shared researchers. The backend assigns identity, role, slot and a fresh session ID. It sends bounded full membership baselines containing public profiles, positions, yaw, movement and camera mode. Clients cannot supply another identity or role. The server validates finite coordinates against fixed presentation bounds, strictly increasing per-session pose numbers, current authority/generation/session and a bounded update rate.

The fixed limits live in `config/team_multiplayer.json`, mirrored in `game/data/` and checked by its schema. The client sends changed poses at most ten times per second and idle heartbeats once per second. The server permits no more than twenty accepted updates per second per session. Fifteen seconds without an accepted update expires the presence. Each connection has a bounded queue of four full baselines; backpressure replaces queued history with a current baseline. Presence packets contain no domain snapshot, causal event log or credentials.

The most recent connection for an identity replaces its previous presence. Closing the old socket cannot remove the new member, and stale session frames cannot move it. The replaced client stops automatic takeover; its user can explicitly rejoin. Disconnects and expired sessions remove avatars from other clients. A changed world generation resets presence sessions and spawn points, fencing out old movement packets. Backend restart starts an empty roster, with no ghost players loaded from saves.

Presence uses real elapsed time independently of the paused simulation clock. It is ephemeral presentation data: joining, walking and leaving never call simulation tools, write world checkpoints, create domain events or bypass human permissions. Snapshot version **9**, country workers, durable command provenance and offline play remain unchanged. The client validates packet shape, configuration digest, bounds, ownership and ordering before replacing the team cache. Stale or conflicting frames cannot roll positions backward.

## Avatar presentation and travel

Remote teammates reuse the existing articulated researcher model with colored identity/role labels. Their positions interpolate between confirmed reports; a large displacement snaps to the new location. They have no collision layer or operational interaction. Local movement retains the existing Godot collision controller. These are bounded client-reported poses, not server-side physics or verified evidence of physical proximity. Remote avatars cannot push residents, operate equipment or authorize world actions.

Only the local avatar uses local input and controls the local camera. A teammate's view mode does not change your view. Distant team avatars follow the existing model visibility limits; this milestone makes no new FPS claim.

Milestone 15 originally retained one shared journey slot. [Milestone 19](35_INDEPENDENT_RESEARCHER_TRAVEL.md) now adds bounded independent operator bookings, separate countries and owned arrivals/reconnects. For the legacy singleton workflow: Its presentation now checks the authenticated owner through the confirmed departure event's namespaced action ID. Boarding or arrival moves only that researcher's client; other teammates remain where they are and may see the owner's reported journey position. New per-player bookings use verified execution-ID ownership under the same authority. Shared reset/restore reassigns current presence to spawn points unless a confirmed owned journey or arrival supplies its destination; personal multiplayer positions are not durable save data. Offline travel and presentation saves retain their established behavior.

[Retained evidence](../artifacts/team/README.md) includes actual two-client joins/movement/departure packets, unchanged world/commit evidence, owner-scoped charter snapshots, independent validation and genuine native avatar/panel captures. Proposed Milestone 16 is authenticated LAN team hosting under the same single authority.
