"""Add desktop environment settings to the existing Godot MCP configuration.

Run this from a desktop terminal. It preserves other servers and backs up the
original configuration before replacing it. --preview makes no changes.
"""

import argparse
import json
import os
from pathlib import Path
import re
import shutil
import tempfile
import tomllib

DESKTOP_KEYS = ("DISPLAY", "WAYLAND_DISPLAY", "XAUTHORITY", "XDG_RUNTIME_DIR")


def update(source: str, desktop: dict[str, str]) -> str:
    original = tomllib.loads(source)
    server = original.get("mcp_servers", {}).get("godot")
    if not isinstance(server, dict):
        raise ValueError("No existing Godot MCP server was found.")

    # Edit only the desktop settings in the existing environment table.
    header = re.search(r"(?m)^\[mcp_servers\.godot\.env\][ \t]*$", source)
    if header is None:
        source = source.rstrip() + "\n\n[mcp_servers.godot.env]\n"
        header = re.search(r"(?m)^\[mcp_servers\.godot\.env\][ \t]*$", source)
    next_header = re.search(r"(?m)^\[", source[header.end():])
    end = header.end() + next_header.start() if next_header else len(source)
    block = source[header.end():end].rstrip() + "\n"
    for key, value in desktop.items():
        setting = f"{key} = {json.dumps(value)}"
        pattern = rf"(?m)^[ \t]*{key}[ \t]*=.*$"
        if re.search(pattern, block):
            block = re.sub(pattern, lambda _match: setting, block)
        else:
            block += setting + "\n"
    candidate = source[:header.end()] + block + "\n" + source[end:]
    parsed = tomllib.loads(candidate)
    expected = tomllib.loads(source)
    expected["mcp_servers"]["godot"].setdefault("env", {}).update(desktop)
    if parsed != expected:
        raise ValueError("Refusing to change any unrelated configuration.")
    return candidate


def main() -> None:
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("--config", type=Path, default=Path.home() / ".codex/config.toml")
    parser.add_argument("--preview", action="store_true")
    args = parser.parse_args()
    desktop = {key: os.environ[key] for key in DESKTOP_KEYS if os.environ.get(key)}
    if not desktop.get("DISPLAY") and not desktop.get("WAYLAND_DISPLAY"):
        raise SystemExit("No desktop display is set. Run this from your desktop terminal.")
    source = args.config.read_text()
    candidate = update(source, desktop)
    if args.preview:
        print("Proposed additions to [mcp_servers.godot.env]:")
        for key, value in desktop.items():
            print(f"{key} = {json.dumps(value)}")
        print("Preview only; configuration was not changed.")
        return
    if tomllib.loads(candidate) == tomllib.loads(source):
        print("Godot MCP already has these desktop settings.")
        return
    backup = args.config.with_name(args.config.name + ".before-godot-desktop")
    if not backup.exists():
        shutil.copy2(args.config, backup)
    temporary = None
    try:
        with tempfile.NamedTemporaryFile(mode="w", dir=args.config.parent, delete=False) as output:
            temporary = Path(output.name)
            os.fchmod(output.fileno(), args.config.stat().st_mode & 0o777)
            output.write(candidate)
        os.replace(temporary, args.config)
    finally:
        if temporary is not None and temporary.exists():
            temporary.unlink()
    print("Updated Godot MCP desktop settings. Restart Codex to reload them.")
    print(f"Backup: {backup}")


if __name__ == "__main__":
    main()
