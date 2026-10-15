# RatRace name correction

Verified **659 Godot checks** across ten relevant suites, the headless branding preview, the full **346-case backend suite**, and **nineteen independent validators**, all passing. Editor import, 120-frame smoke, save-path verification, compilation and the actual native graphical preview also passed.

The project and core city now use **RatRace** in the Godot application title, HUD, seed display name, city/map labels, team display name, backend title/world listing, desktop launcher, source documentation and handoff instructions. The launcher is now `RatRace.desktop`.

World IDs, API paths, snapshot filenames, the Compose project identifier and installed user-data directory keep their existing internal values. A custom Godot user-data path preserves the installed save directory after the application title changes. Existing saved evidence and historical graphical captures are retained rather than relabeled.

- `ratrace.png`, `preview.log`: actual graphical offline game with RatRace visible in the HUD. `game/tests/BrandingPreview.tscn` leaves that world open, initially paused.
- `storage.log`: actual engine check of the new application/seed display name, unchanged world ID and preserved user-data directory.
- `backend.log`: complete backend regression output after the rename, including older saves and regenerated authenticated team fixtures.
- `godot_checks.json` and suite logs: relevant integration, world scene, builder, regional, streaming, team, LAN, travel and branding checks.
- `validators.log`: nineteen independent validators after backend fixture regeneration.
- `import.log`, `smoke.log`: editor import and 120-frame headless launch. Managed editor socket-listen failures are separate from script/parse errors.
- `changed_files.json`: edited source/configuration/documentation paths. The former desktop filename was renamed; historical artifacts retain their recorded names.

This change corrects naming and does not implement another gameplay milestone. The next proposed feature remains Milestone 20, bounded team communication.

## Second naming audit

The follow-up audit found the core scene still used the camel-case old name in the editor tree. It is now `game/scenes/world/RatRace.tscn`, instantiated as `Main/RatRace`; Main, integration references and the architecture tree were updated together. The fresh integration run passed 331 checks, editor import and the branding preview passed, and the graphical preview was relaunched with an assertion for the RatRace scene node. `recheck_audit.json` records the source-label audit; `recheck_integration.log`, `recheck_import.log` and `recheck_preview.log` retain new verification. Legacy compatibility identifiers and historical evidence remain unchanged.
