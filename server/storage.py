"""One durable authority checkpoint and an append-only, generation-scoped event archive."""
from collections import OrderedDict
import fcntl
import hashlib
import json
from pathlib import Path
import sqlite3


def encode(value):
    return json.dumps(value, sort_keys=True, separators=(",", ":"), allow_nan=False)


class DurableStore:
    def __init__(self, path):
        self.path = Path(path)
        self.connection = None
        self.lease = None
        self.epoch = 0
        self.commit_id = 0
        self.event_count = 0
        self.coordination = None

    def open(self):
        self.path.parent.mkdir(parents=True, exist_ok=True)
        self.lease = self.path.with_suffix(self.path.suffix + ".lock").open("a+")
        try:
            fcntl.flock(self.lease, fcntl.LOCK_EX | fcntl.LOCK_NB)
            self.connection = sqlite3.connect(self.path, timeout=1)
            self.connection.execute("PRAGMA journal_mode=WAL")
            self.connection.execute("PRAGMA synchronous=FULL")
            version = self.connection.execute("PRAGMA user_version").fetchone()[0]
            if version not in (0, 1):
                raise RuntimeError("Unsupported durable storage version.")
            self.connection.executescript("""
                CREATE TABLE IF NOT EXISTS checkpoint (
                    id INTEGER PRIMARY KEY CHECK(id=1), body TEXT NOT NULL, digest TEXT NOT NULL
                );
                CREATE TABLE IF NOT EXISTS commits (
                    id INTEGER PRIMARY KEY, epoch INTEGER NOT NULL, operation TEXT NOT NULL,
                    generation INTEGER NOT NULL, revision INTEGER NOT NULL, tick INTEGER NOT NULL,
                    event_count INTEGER NOT NULL, digest TEXT NOT NULL
                );
                CREATE TABLE IF NOT EXISTS events (
                    epoch INTEGER NOT NULL, position INTEGER NOT NULL, event_id TEXT NOT NULL,
                    body TEXT NOT NULL, digest TEXT NOT NULL,
                    PRIMARY KEY(epoch, position), UNIQUE(epoch, event_id)
                );
                CREATE TABLE IF NOT EXISTS command_audit (
                    commit_id INTEGER PRIMARY KEY, body TEXT NOT NULL, digest TEXT NOT NULL
                );
                CREATE TABLE IF NOT EXISTS coordination_log (
                    commit_id INTEGER PRIMARY KEY, body TEXT NOT NULL, digest TEXT NOT NULL
                );
                PRAGMA user_version=1;
            """)
            if self.connection.execute("PRAGMA quick_check").fetchone()[0] != "ok":
                raise RuntimeError("Durable storage integrity check failed.")
            row = self.connection.execute("SELECT body, digest FROM checkpoint WHERE id=1").fetchone()
            if not row:
                if (self.connection.execute("SELECT COUNT(*) FROM commits").fetchone()[0]
                        or self.connection.execute("SELECT COUNT(*) FROM events").fetchone()[0]):
                    raise RuntimeError("Durable checkpoint is missing.")
                return None
            body, digest = row
            if hashlib.sha256(body.encode()).hexdigest() != digest:
                raise RuntimeError("Durable checkpoint digest mismatch.")
            saved = json.loads(body)
            if set(saved) not in ({"version", "epoch", "commit_id", "generation", "snapshot", "controls"}, {"version", "epoch", "commit_id", "generation", "snapshot", "controls", "coordination"}) or saved["version"] != 1:
                raise RuntimeError("Invalid durable checkpoint.")
            for key in ("epoch", "commit_id", "generation"):
                if type(saved[key]) is not int or saved[key] < 0:
                    raise RuntimeError("Invalid durable checkpoint counters.")
            if not isinstance(saved["snapshot"], dict) or not isinstance(saved["controls"], list) or len(saved["controls"]) > 256:
                raise RuntimeError("Invalid durable checkpoint state.")
            self.epoch, self.commit_id = saved["epoch"], saved["commit_id"]
            tip = self.connection.execute("SELECT id, epoch, digest FROM commits ORDER BY id DESC LIMIT 1").fetchone()
            if tip != (self.commit_id, self.epoch, digest):
                raise RuntimeError("Durable commit/checkpoint mismatch.")
            archived = self.connection.execute("SELECT body, digest FROM events WHERE epoch=? ORDER BY position", (self.epoch,)).fetchall()
            self.event_count = len(archived)
            if self.event_count != len(saved["snapshot"].get("events", [])):
                raise RuntimeError("Durable event archive is incomplete.")
            for (event_body, event_digest), event in zip(archived, saved["snapshot"]["events"]):
                if hashlib.sha256(event_body.encode()).hexdigest() != event_digest or json.loads(event_body) != event:
                    raise RuntimeError("Durable event archive mismatch.")
            controls = OrderedDict()
            for item in saved["controls"]:
                if (not isinstance(item, list) or len(item) != 3 or not isinstance(item[0], str)
                        or not isinstance(item[1], str) or not isinstance(item[2], dict) or item[0] in controls):
                    raise RuntimeError("Invalid durable command cache.")
                controls[item[0]] = (item[1], item[2])
            saved["controls"] = controls
            # Receipts share the checkpoint transaction; an orphan or altered receipt fails closed.
            for commit_id, receipt_body, receipt_digest in self.connection.execute("SELECT commit_id, body, digest FROM command_audit"):
                if (hashlib.sha256(receipt_body.encode()).hexdigest() != receipt_digest
                        or json.loads(receipt_body).get("commit_id") != commit_id
                        or self.connection.execute("SELECT id FROM commits WHERE id=?", (commit_id,)).fetchone() is None):
                    raise RuntimeError("Invalid command provenance.")
            expected_receipts = self.connection.execute("SELECT COUNT(*) FROM commits WHERE operation LIKE 'researcher:%'").fetchone()[0]
            if expected_receipts != self.connection.execute("SELECT COUNT(*) FROM command_audit").fetchone()[0]:
                raise RuntimeError("Command provenance is incomplete.")
            self.coordination = saved.get("coordination")
            previous, latest = 0, None
            for commit_id, log_body, log_digest in self.connection.execute("SELECT commit_id, body, digest FROM coordination_log ORDER BY commit_id"):
                entry = json.loads(log_body)
                if (hashlib.sha256(log_body.encode()).hexdigest() != log_digest
                        or entry.get("revision") != previous + 1
                        or self.connection.execute("SELECT id FROM commits WHERE id=?", (commit_id,)).fetchone() is None):
                    raise RuntimeError("Invalid coordination history.")
                previous, latest = entry["revision"], entry
            if (latest is not None and latest != self.coordination) or (self.coordination and self.coordination.get("revision") != previous):
                raise RuntimeError("Coordination checkpoint/history mismatch.")
            return saved
        except Exception:
            self.close()
            raise RuntimeError("Durable storage could not be opened or validated.") from None

    def commit(self, snapshot, generation, controls, operation, new_epoch=False, audit=None, coordination=None):
        epoch = self.epoch + int(new_epoch)
        start = 0 if new_epoch else self.event_count
        events = snapshot["events"]
        if len(events) < start:
            raise RuntimeError("Event history cannot shrink inside a durable epoch.")
        commit_id = self.commit_id + 1
        coordination = self.coordination if coordination is None else coordination
        board = {"coordination": coordination} if coordination is not None else {}
        body = encode({"version": 1, "epoch": epoch, "commit_id": commit_id, **board,
                       "generation": generation, "snapshot": snapshot,
                       "controls": [[id, value[0], value[1]] for id, value in controls.items()]})
        digest = hashlib.sha256(body.encode()).hexdigest()
        with self.connection:
            self.connection.execute("BEGIN IMMEDIATE")
            self.connection.executemany("INSERT INTO events VALUES(?,?,?,?,?)", [
                (epoch, index, event["event_id"], encode(event), hashlib.sha256(encode(event).encode()).hexdigest())
                for index, event in enumerate(events[start:], start)])
            self.connection.execute("INSERT INTO commits VALUES(?,?,?,?,?,?,?,?)",
                                    (commit_id, epoch, ("researcher:" if audit else "") + operation, generation, snapshot["revision"], snapshot["tick"], len(events), digest))
            self.connection.execute("INSERT OR REPLACE INTO checkpoint VALUES(1,?,?)", (body, digest))
            if coordination is not None and coordination.get("revision", 0) != (self.coordination or {}).get("revision", 0):
                log_body = encode(coordination)
                self.connection.execute("INSERT INTO coordination_log VALUES(?,?,?)", (commit_id, log_body, hashlib.sha256(log_body.encode()).hexdigest()))
            if audit is not None:
                receipt = {**audit, "commit_id": commit_id, "epoch": epoch, "generation": generation,
                           "world_revision": snapshot["revision"], "sim_time": snapshot["sim_time"]}
                receipt_body = encode(receipt)
                self.connection.execute("INSERT INTO command_audit VALUES(?,?,?)",
                                        (commit_id, receipt_body, hashlib.sha256(receipt_body.encode()).hexdigest()))
        self.epoch, self.commit_id, self.event_count = epoch, commit_id, len(events)
        self.coordination = coordination

    def authored_event(self, event, researcher_id):
        """Snapshot imports alone cannot manufacture proof of authenticated authorship."""
        rows = self.connection.execute("SELECT body,digest FROM command_audit WHERE json_extract(body,'$.epoch')=? AND json_extract(body,'$.execution_id')=?",
                                       (self.epoch, event.get("source_action_id", ""))).fetchall()
        for body, digest in rows:
            if hashlib.sha256(body.encode()).hexdigest() != digest:
                raise RuntimeError("Command provenance digest mismatch.")
            receipt = json.loads(body)
            if (receipt["researcher"]["researcher_id"] == researcher_id and receipt["status"] == "accepted"
                    and receipt["operation"] == "regional.start" and event.get("event_id") in receipt["committed_event_ids"]):
                return True
        return False

    def page(self, epoch, after, limit):
        rows = self.connection.execute("SELECT position, body, digest FROM events WHERE epoch=? AND position>=? ORDER BY position LIMIT ?",
                                       (epoch, after, limit)).fetchall()
        events = []
        for position, body, digest in rows:
            if hashlib.sha256(body.encode()).hexdigest() != digest:
                raise RuntimeError("Archived event digest mismatch.")
            events.append(json.loads(body))
        count = self.connection.execute("SELECT COUNT(*) FROM events WHERE epoch=?", (epoch,)).fetchone()[0]
        return {"epoch": epoch, "events": events, "next_cursor": after + len(events),
                "event_count": count, "resync_required": after > count}

    def status(self):
        return {"durable": True, "storage_version": 1, "epoch": self.epoch, "commit_id": self.commit_id,
                "current_events": self.event_count,
                "archived_events": self.connection.execute("SELECT COUNT(*) FROM events").fetchone()[0]}

    def audit_page(self, after=0, limit=100):
        rows = self.connection.execute("SELECT commit_id, body, digest FROM command_audit WHERE commit_id>? ORDER BY commit_id LIMIT ?", (after, limit)).fetchall()
        receipts = []
        for commit_id, body, digest in rows:
            if hashlib.sha256(body.encode()).hexdigest() != digest:
                raise RuntimeError("Command provenance digest mismatch.")
            receipts.append(json.loads(body))
        return {"schema_version": "1.0", "receipts": receipts, "next_cursor": rows[-1][0] if rows else after}

    def recent_audit(self):
        rows = self.connection.execute("SELECT commit_id FROM command_audit ORDER BY commit_id DESC LIMIT 12").fetchall()
        receipts = self.audit_page(min(row[0] for row in rows) - 1, 12)["receipts"] if rows else []
        return [{**receipt, "committed_event_count": len(receipt["committed_event_ids"]),
                 "committed_event_ids": receipt["committed_event_ids"][:32]} for receipt in receipts]

    def close(self):
        if self.connection:
            self.connection.close()
            self.connection = None
        if self.lease:
            self.lease.close()
            self.lease = None
