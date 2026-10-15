"""Local researcher credentials and fixed roles. Credentials never enter world state."""
from dataclasses import dataclass
import hashlib
import hmac
import json
import os
from pathlib import Path
import re


@dataclass(frozen=True)
class Researcher:
    id: str = "human-local"
    name: str = "Local researcher"
    role: str = "operator"
    shared: bool = False

    def public(self):
        return {"mode": "shared" if self.shared else "local", "researcher_id": self.id,
                "display_name": self.name, "role": self.role, "can_mutate": self.role == "operator"}

    def request_key(self, request_id):
        if not self.shared or not request_id:
            return request_id
        return self.id + ":" + hashlib.sha256(request_id.encode()).hexdigest()[:40]


LOCAL = Researcher()


class Researchers:
    def __init__(self, path=None):
        self.entries = []
        if path is None:
            return
        try:
            source = Path(path)
            if source.stat().st_mode & 0o077:
                raise ValueError("Credential file must be private to its owner.")
            raw = source.read_bytes()
            if len(raw) > 16384:
                raise ValueError("Researcher configuration is too large.")
            data = json.loads(raw)
            if set(data) != {"schema_version", "researchers"} or data["schema_version"] != "1.0":
                raise ValueError("Invalid researcher configuration.")
            rows = data["researchers"]
            if not isinstance(rows, list) or not 1 <= len(rows) <= 8:
                raise ValueError("Expected one to eight local researchers.")
            ids, tokens = set(), set()
            for row in rows:
                if not isinstance(row, dict) or set(row) != {"id", "name", "role", "token"}:
                    raise ValueError("Invalid researcher record.")
                if (not isinstance(row["id"], str) or not re.fullmatch(r"researcher-[a-z0-9-]{1,40}", row["id"])
                        or row["id"] in ids or not isinstance(row["name"], str) or not 1 <= len(row["name"]) <= 60
                        or any(ord(c) < 32 for c in row["name"]) or row["role"] not in {"viewer", "operator"}
                        or not isinstance(row["token"], str) or not re.fullmatch(r"[A-Za-z0-9_-]{32,128}", row["token"])
                        or row["token"] in tokens):
                    raise ValueError("Invalid researcher scope or credential.")
                ids.add(row["id"])
                tokens.add(row["token"])
                self.entries.append((Researcher(row["id"], row["name"], row["role"], True), row["token"]))
            if not any(person.role == "operator" for person, _ in self.entries):
                raise ValueError("At least one operator is required.")
        except (OSError, ValueError, TypeError, KeyError):
            raise ValueError("Researcher credentials could not be loaded; use a private, valid configuration.") from None

    @property
    def shared(self):
        return bool(self.entries)

    def authenticate(self, headers):
        if not self.shared:
            return LOCAL
        candidate = headers.get("authorization", "").encode()
        matched = None
        for person, token in self.entries:
            if hmac.compare_digest(candidate, ("Bearer " + token).encode()):
                matched = person
        return matched

    def directory(self):
        return [person.public() for person, _ in self.entries] if self.shared else [LOCAL.public()]


def configured_researchers():
    path = os.getenv("AI_CIV_RESEARCHERS_FILE")
    return Researchers(path if path else None)
