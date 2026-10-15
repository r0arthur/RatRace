"""Prepare private local credentials and launch an explicitly selected researcher."""
import json
import os
from pathlib import Path
import secrets
import sys

ROOT = Path(__file__).resolve().parents[1]


def prepare(path):
    path.parent.mkdir(parents=True, exist_ok=True)
    if not path.exists():
        rows = [{"id": "researcher-" + name.lower(), "name": name, "role": role, "token": secrets.token_urlsafe(32)}
                for name, role in [("Lee", "operator"), ("Morgan", "operator"), ("Sam", "viewer")]]
        # O_EXCL preserves an existing session file, including concurrent setup.
        try:
            descriptor = os.open(path, os.O_WRONLY | os.O_CREAT | os.O_EXCL, 0o600)
        except FileExistsError:
            pass
        else:
            with os.fdopen(descriptor, "w") as stream:
                json.dump({"schema_version": "1.0", "researchers": rows}, stream, indent=2)
                stream.write("\n")
    validate(path)
    print("Private local researcher credentials are ready.")


def validate(path):
    sys.path.insert(0, str(ROOT))
    from server.researchers import Researchers
    return Researchers(path)


def main():
    path = Path(os.getenv("AI_CIV_RESEARCHERS_FILE", str(ROOT / "server/.state/researchers.json"))).resolve()
    kind = sys.argv[1] if len(sys.argv) > 1 else "setup"
    if kind == "setup":
        prepare(path)
        return
    directory = validate(path)
    environment = dict(os.environ, AI_CIV_RESEARCHERS_FILE=str(path))
    if kind == "backend":
        os.execve("/bin/bash", ["bash", str(ROOT / "scripts/backend.sh"), "run"], environment)
    if kind == "client" and len(sys.argv) == 3:
        selected = next(((person, token) for person, token in directory.entries if person.id == sys.argv[2]), None)
        if selected is None:
            raise ValueError("Choose one of the configured researcher IDs.")
        environment["AI_CIV_BACKEND_TOKEN"] = selected[1]
        environment.pop("AI_CIV_RESEARCHERS_FILE", None)
        print("Opening " + selected[0].name + " / " + selected[0].role, flush=True)
        os.execve("/bin/bash", ["bash", str(ROOT / "scripts/launch.sh"), "remote"], environment)
    raise ValueError("Usage: shared_session.py [setup|backend|client researcher-ID]")


if __name__ == "__main__":
    try:
        main()
    except ValueError as error:
        raise SystemExit(str(error)) from None
