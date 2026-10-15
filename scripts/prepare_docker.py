"""Prepare ignored Docker inputs from the installed Linux engine; never print tokens."""
import hashlib
import os
from pathlib import Path
import platform
import secrets
import shutil
import subprocess

ROOT = Path(__file__).resolve().parents[1]

def prepare():
    if platform.system() != "Linux" or platform.machine() not in {"x86_64", "amd64"}:
        raise SystemExit("This Docker setup needs the project's Linux x86_64 Godot executable.")
    candidates = [os.getenv("GODOT_BIN"), shutil.which("godot"), shutil.which("godot4"), str(Path.home() / ".local/bin/godot")]
    binary = next((Path(p).resolve() for p in candidates if p and os.access(p, os.X_OK)), None)
    if binary is None:
        raise SystemExit("Godot was not found. Set GODOT_BIN to the installed Linux executable.")
    version = subprocess.check_output([str(binary), "--version"], text=True).strip()
    if not version.startswith("4.7.2.stable."):
        raise SystemExit("Docker requires the project's tested Godot 4.7.2 stable executable.")
    runtime = ROOT / "docker/.runtime"
    runtime.mkdir(parents=True, exist_ok=True, mode=0o700)
    state = ROOT / "server/.state"
    state.mkdir(parents=True, exist_ok=True, mode=0o700)
    destination = runtime / "godot"
    def digest(path):
        with path.open("rb") as file:
            return hashlib.file_digest(file, "sha256").hexdigest()
    source_digest = digest(binary)
    if not destination.exists() or digest(destination) != source_digest:
        shutil.copyfile(binary, destination)
        destination.chmod(0o755)
    (runtime / "godot.sha256").write_text(source_digest + "  /usr/local/bin/godot\n")
    token_file = runtime / "backend.token"
    try:
        descriptor = os.open(token_file, os.O_WRONLY | os.O_CREAT | os.O_EXCL, 0o600)
    except FileExistsError:
        if len(token_file.read_text().strip()) < 32:
            raise SystemExit("Existing Docker session token is invalid; do not replace a running session's credential.")
    else:
        with os.fdopen(descriptor, "w") as file:
            file.write(secrets.token_urlsafe(32) + "\n")
    token_file.chmod(0o600)
    print("Docker inputs prepared with the installed engine and a private local session credential.")

if __name__ == "__main__":
    prepare()
