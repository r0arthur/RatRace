# 00 — Prepare Debian 13 for Godot + Codex

Target machine: Lenovo ThinkPad T14 Gen 5, Core Ultra 7 165U, integrated Intel graphics, 32 GB RAM, ~75 GB available space.

## 1. Verify available tools and hardware
```bash
uname -a
free -h
df -h
command -v godot || command -v godot4 || true
command -v blender || true
command -v codex || true
```

## 2. Download Godot 4.7.2 stable
Use the official Linux download page: https://godotengine.org/download/linux/ . Download the **standard** Linux x86_64 build, not the .NET variant. Extract it and launch the executable; optionally place a symlink to it at `~/.local/bin/godot`. Ensure the command `godot --version` reports the version chosen for this repository.

Godot is self-contained on Linux. Do not assume Debian's `apt` repository contains the same version. If Godot was installed under a different executable name, configure Codex to use that name in validation commands.

## 3. Godot project renderer
In Godot's project manager, create/open the new project under `game/` and select **Compatibility** rendering initially. If Codex creates `game/project.godot` from text, inspect the rendering method and test its startup on Intel graphics. The renderer can be changed after actual profiling.

## 4. Optional supporting tools
```bash
sudo apt update
sudo apt install -y git python3 python3-venv python3-pip blender mesa-utils vulkan-tools
```

No paid AI APIs are required for the first playable milestones. Keep the project and asset cache within available SSD space; store large local models or asset packs on a separate disk if necessary.

## 5. Codex handoff
Copy this entire kit into a normal local folder, launch Codex from that folder, paste `CODEX_START_HERE.md`, and review each milestone before asking it to continue.

## 6. Verify generated game
After Codex creates the `game/` project:
```bash
godot --headless --path game --editor --import --quit
godot --headless --path game --quit-after 120
godot --editor --path game
```

The first two commands validate a headless import and brief run, while the third opens the graphical editor. A headless pass is not proof that visuals or frame rate are correct, so also run the scene interactively.

## 7. Validate supplied contract data
```bash
python3 -m venv .venv
.venv/bin/python -m pip install jsonschema
.venv/bin/python scripts/validate_config.py
```

The `jsonschema` dependency above is for development validation, not runtime.
