"""Explicit bounded QA client for one configured RatRace private LAN authority."""
import argparse
import asyncio
from contextlib import AsyncExitStack
import hashlib
import json
import logging
from pathlib import Path
import re
import sys
import uuid

ROOT = Path(__file__).resolve().parents[1]
if str(ROOT) not in sys.path: sys.path.insert(0, str(ROOT))
from scripts.lan_session import client_bundle
from scripts.lan_acceptance_report import CHANNELS, CHECKS, Scope, Profile, seal, compare, read_report, write_report, summary, digest
from scripts.lan_acceptance_transport import NetworkTransport, ProbeFailure, failure_code, websocket_refused, OPERATION_SECONDS, MAX_PACKET_BYTES

MAX_RUN_SECONDS = 90
MAX_FRAMES = 512
REGION = "region-harbor-reach"
RULES = {key: json.loads((ROOT / ("config/" + file)).read_text()) for key, file in {"presence": "team_multiplayer.json", "chat": "team_chat.json"}.items()}
DIGESTS = {key: hashlib.sha256((ROOT / ("config/" + file)).read_bytes()).hexdigest() for key, file in {"presence": "team_multiplayer.json", "chat": "team_chat.json"}.items()}


def create_report(bundle, run_id, node_label, peer_id):
    report = {"schema_version": "1.0", "kind": "lan_acceptance_client", "report_id": uuid.uuid4().hex,
              "run_id": run_id, "node_label": node_label, "transport": "local_files_only", "endpoint": bundle["endpoint"],
              "certificate_sha256": bundle["certificate_sha256"], "researcher": {key: bundle["researcher"][key] for key in ("researcher_id", "role")},
              "peer_id": peer_id, "peer_report_id": "", "source_ip": "", "tls_version": "", "scopes": [], "reconnect_scopes": [],
              "checks": [{"id": id, "status": "not_run", "reason": "not_attempted"} for id in CHECKS], "authenticity": "unsigned_observation"}
    set_check(report, "bundle_valid", True)
    for id in ("trusted_tls", "untrusted_certificate"): set_check(report, id, reason="local_only")
    set_check(report, "unlisted_peer", reason="requires_external_peer")
    set_check(report, "physical_two_machines", reason="manual_verification")
    return seal(report)


def set_check(report, id, ok=None, reason="not_attempted"):
    row = next(row for row in report["checks"] if row["id"] == id)
    row.update(status="not_run" if ok is None else ("passed" if ok else "failed"), reason="" if ok else reason)


def integer(value):
    return type(value) is int and 0 <= value <= 2147483647


def public_profile(value):
    return (isinstance(value, dict) and set(value) == {"mode", "researcher_id", "display_name", "role", "can_mutate"} and
            value["mode"] == "shared" and isinstance(value["display_name"], str) and 0 < len(value["display_name"]) <= 60 and
            not any(ord(c) < 32 for c in value["display_name"]) and type(value["can_mutate"]) is bool and
            value["can_mutate"] == (value["role"] == "operator") and Profile.model_validate({key: value[key] for key in ("researcher_id", "role")}))


def packet_scope(channel, packet, bundle):
    """Validate observations structurally without constructing another simulation authority."""
    if not isinstance(packet, dict) or packet.get("schema_version") != "1.0" or not integer(packet.get("generation")):
        raise ProbeFailure("invalid_packet")
    authority, generation = packet.get("authority_id"), packet["generation"]
    expected = bundle["researcher"]
    cursor, snapshot_digest = 0, ""
    if channel == "world":
        saved = packet.get("snapshot")
        if packet.get("session") != expected: raise ProbeFailure("unexpected_identity")
        if packet.get("kind") not in {"snapshot", "result"} or not isinstance(saved, dict) or saved.get("save_version") != 10 or not integer(saved.get("revision")):
            raise ProbeFailure("invalid_packet")
        cursor, snapshot_digest = saved["revision"], digest(saved)
    elif channel == "regions":
        baseline = packet.get("kind") == "regions_baseline"
        rows = packet.get("regions")
        if (packet.get("kind") not in {"regions_baseline", "regions_delta"} or packet.get("region_ids") != [REGION] or not integer(packet.get("world_revision")) or
                not isinstance(rows, list) or len(rows) > 1 or (baseline and len(rows) != 1) or any(not isinstance(r, dict) or r.get("id") != REGION for r in rows)):
            raise ProbeFailure("invalid_packet")
        cursor = packet["world_revision"]
    elif channel == "presence":
        if packet.get("kind") != "team_state" or packet.get("configuration_digest") != DIGESTS[channel] or packet.get("team_id") != RULES[channel]["team_id"] or packet.get("self_id") != expected["researcher_id"]:
            raise ProbeFailure("invalid_packet")
        members = packet.get("members")
        if not isinstance(members, list) or not 1 <= len(members) <= 8: raise ProbeFailure("invalid_packet")
        ids = []
        for member in members:
            if not isinstance(member, dict) or not public_profile(member.get("profile")): raise ProbeFailure("invalid_packet")
            ids.append(member["profile"]["researcher_id"])
        own = next((m for m in members if m["profile"] == expected), None)
        if len(set(ids)) != len(ids) or own is None or own.get("session_id") != packet.get("session_id"):
            raise ProbeFailure("unexpected_identity")
        cursor = packet.get("sequence")
    else:
        if packet.get("kind") != "chat_state" or packet.get("configuration_digest") != DIGESTS[channel] or packet.get("team_id") != RULES[channel]["team_id"] or packet.get("self") != expected:
            raise ProbeFailure("unexpected_identity")
        messages = packet.get("messages")
        cursor = packet.get("sequence")
        if not integer(cursor) or not isinstance(messages, list) or len(messages) != min(cursor, 50): raise ProbeFailure("invalid_packet")
        for index, message in enumerate(messages):
            if (not isinstance(message, dict) or set(message) != {"sequence", "request_id", "sender", "text"} or
                    type(message["sequence"]) is not int or message["sequence"] != cursor - len(messages) + index + 1 or
                    not public_profile(message["sender"]) or not isinstance(message["text"], str) or not 1 <= len(message["text"]) <= 280):
                raise ProbeFailure("invalid_packet")
    if channel in {"presence", "chat"}:
        if not isinstance(packet.get("session_id"), str) or not re.fullmatch(r"[a-f0-9]{32}", packet["session_id"]): raise ProbeFailure("invalid_packet")
    if not integer(cursor): raise ProbeFailure("invalid_packet")
    return Scope(channel=channel, authority_id=authority, generation=generation, cursor=cursor, snapshot_digest=snapshot_digest).model_dump()


class Participant:
    def __init__(self, bundle, report, transport):
        self.bundle, self.report, self.transport = bundle, report, transport
        self.frames = 0
        self.scope = None

    async def receive(self, connection):
        raw = await asyncio.wait_for(connection.recv(), OPERATION_SECONDS)
        self.frames += 1
        if self.frames > MAX_FRAMES: raise ProbeFailure("frame_limit")
        if not isinstance(raw, str) or len(raw.encode()) > MAX_PACKET_BYTES: raise ProbeFailure("packet_limit")
        try: value = json.loads(raw)
        except (ValueError, RecursionError): raise ProbeFailure("invalid_packet") from None
        if not isinstance(value, dict): raise ProbeFailure("invalid_packet")
        return value

    def validate(self, channel, packet):
        try: scope = packet_scope(channel, packet, self.bundle)
        except (ValueError, KeyError, TypeError): raise ProbeFailure("invalid_packet") from None
        key = (scope["authority_id"], scope["generation"])
        if self.scope is None: self.scope = key
        if key != self.scope: raise ProbeFailure("scope_changed")
        return scope

    async def baseline(self, channel, connection):
        if channel == "regions":
            await connection.send(json.dumps({"schema_version": "1.0", "kind": "subscribe", "request_id": "acceptance-region", "region_ids": [REGION]}))
        for _ in range(16):
            packet = await self.receive(connection)
            if packet.get("kind") in {"heartbeat", "regions_ready"}: continue
            if channel == "regions" and packet.get("kind") != "regions_baseline": raise ProbeFailure("invalid_packet")
            return packet
        raise ProbeFailure("frame_limit")

    async def connect_channels(self, stack, reconnect=False):
        connections, packets, scopes = {}, {}, []
        for channel in CHANNELS:
            check = ("reconnect_" if reconnect else "") + channel
            try:
                connections[channel] = await stack.enter_async_context(self.transport.open(channel))
                packets[channel] = await self.baseline(channel, connections[channel])
                scopes.append(self.validate(channel, packets[channel]))
                set_check(self.report, check, True)
            except Exception as error:
                set_check(self.report, check, False, failure_code(error))
                raise ProbeFailure(failure_code(error)) from None
            self.report["reconnect_scopes" if reconnect else "scopes"] = scopes[:]
        return connections, packets

    async def observe_peers(self, connections, packets, seconds):
        marker = "RatRace LAN check " + self.report["run_id"] + " " + self.report["report_id"]
        request = "accept_" + self.report["report_id"]
        chat = packets["chat"]
        if any(m["profile"]["researcher_id"] == self.report["peer_id"] for m in packets["presence"]["members"]): set_check(self.report, "peer_presence", True)
        await connections["chat"].send(json.dumps({"schema_version": "1.0", "kind": "chat_send", "authority_id": self.scope[0], "generation": self.scope[1],
                                                "session_id": chat["session_id"], "request_id": request, "text": marker}))
        started = asyncio.get_running_loop().time()
        pending = {asyncio.create_task(self.receive(connections[c])): c for c in CHANNELS}
        pose_sequence, last_ping = 0, started
        try:
            while asyncio.get_running_loop().time() - started < seconds:
                done, _ = await asyncio.wait(pending, timeout=min(0.5, seconds), return_when=asyncio.FIRST_COMPLETED)
                for task in done:
                    channel = pending.pop(task)
                    try: packet = task.result()
                    except TimeoutError:
                        pending[asyncio.create_task(self.receive(connections[channel]))] = channel
                        continue
                    if packet.get("kind") == "heartbeat":
                        pending[asyncio.create_task(self.receive(connections[channel]))] = channel
                        continue
                    scope = self.validate(channel, packet)
                    if channel == "presence":
                        packets[channel] = packet
                        if any(m["profile"]["researcher_id"] == self.report["peer_id"] for m in packet["members"]): set_check(self.report, "peer_presence", True)
                    elif channel == "chat":
                        prefix = "RatRace LAN check " + self.report["run_id"] + " "
                        result = packet.get("result", {})
                        if result.get("request_id") == request and result.get("status") == "rejected":
                            set_check(self.report, "own_chat_marker", False, "marker_rejected")
                        for message in packet["messages"]:
                            if message["sender"] == self.bundle["researcher"] and message["request_id"] == request and message["text"] == marker:
                                if result.get("request_id") == request and result.get("status") == "accepted": set_check(self.report, "own_chat_marker", True)
                            if message["sender"]["researcher_id"] == self.report["peer_id"] and message["text"].startswith(prefix):
                                peer_nonce = message["text"][len(prefix):]
                                if re.fullmatch(r"[a-f0-9]{32}", peer_nonce):
                                    if self.report["peer_report_id"] and self.report["peer_report_id"] != peer_nonce: raise ProbeFailure("unexpected_session")
                                    self.report["peer_report_id"] = peer_nonce
                                    set_check(self.report, "peer_chat_marker", True)
                    pending[asyncio.create_task(self.receive(connections[channel]))] = channel
                now = asyncio.get_running_loop().time()
                if now - last_ping >= 2.0:
                    last_ping = now
                    current = packets["presence"]
                    own = next(m for m in current["members"] if m["profile"] == self.bundle["researcher"])
                    pose_sequence += 1
                    from server.contracts import TeamPose
                    pose = TeamPose(schema_version="1.0", kind="pose", authority_id=self.scope[0], generation=self.scope[1], session_id=current["session_id"],
                                    sequence=pose_sequence, position=own["position"], yaw=own["yaw"], view=own["view"], moving=False)
                    await connections["presence"].send(pose.model_dump_json())
                    await connections["chat"].send(json.dumps({"schema_version": "1.0", "kind": "chat_ping", "authority_id": self.scope[0], "generation": self.scope[1],
                                                            "session_id": chat["session_id"], "request_id": "ping", "text": ""}))
        finally:
            for task in pending: task.cancel()
            await asyncio.gather(*pending, return_exceptions=True)
        for id in ("peer_presence", "peer_chat_marker"):
            if next(c for c in self.report["checks"] if c["id"] == id)["status"] == "not_run": set_check(self.report, id, reason="peer_not_observed")
        if next(c for c in self.report["checks"] if c["id"] == "own_chat_marker")["status"] == "not_run":
            set_check(self.report, "own_chat_marker", reason="delivery_unconfirmed")

    async def viewer_refusal(self, connection):
        if self.bundle["researcher"]["role"] != "viewer":
            set_check(self.report, "viewer_mutation_refused", reason="operator_not_probed")
            return
        request = "invalid_probe_" + self.report["report_id"]
        # Intentionally invalid even for an operator: cannot express a valid control.
        await connection.send(json.dumps({"schema_version": "1.0", "kind": "control", "authority_id": self.scope[0], "generation": self.scope[1],
                                          "request_id": request, "payload": {"acceptance_probe": True}}))
        for _ in range(16):
            packet = await self.receive(connection)
            if packet.get("request_id") != request: continue
            result = packet.get("result", {})
            set_check(self.report, "viewer_mutation_refused", result.get("status") == "rejected" and result.get("reason_code") == "researcher_read_only", "refusal_not_observed")
            return
        raise ProbeFailure("frame_limit")

    async def refusals(self):
        for probe in ("missing_credential", "bad_credential", "wrong_host", "wrong_origin"):
            try:
                status = await asyncio.wait_for(self.transport.http_status(probe), OPERATION_SECONDS)
                set_check(self.report, "http_" + probe, status == 403, "refusal_not_observed")
            except Exception as error: set_check(self.report, "http_" + probe, False, failure_code(error))
        for channel, origin in [(c, False) for c in CHANNELS] + [("world", True)]:
            id = "ws_wrong_origin" if origin else "ws_missing_" + channel
            try:
                async with self.transport.open(channel, auth=origin, bad_origin=origin):
                    set_check(self.report, id, False, "refusal_not_observed")
            except Exception as error:
                set_check(self.report, id, True if websocket_refused(error) else False, failure_code(error))
        if self.transport.provenance != "real_network":
            set_check(self.report, "untrusted_certificate", reason="asgi_only" if self.transport.provenance == "in_process_asgi" else "synthetic_only")
            return
        try:
            async with self.transport.open("world", auth=False, trusted=False):
                set_check(self.report, "untrusted_certificate", False, "refusal_not_observed")
        except Exception as error:
            set_check(self.report, "untrusted_certificate", failure_code(error) == "tls_verification", "refusal_not_observed")

    async def execute(self, seconds):
        async with AsyncExitStack() as stack:
            connections, packets = await self.connect_channels(stack)
            if self.transport.provenance == "real_network":
                self.report["source_ip"], self.report["tls_version"] = self.transport.source_ip, self.transport.tls_version
                set_check(self.report, "trusted_tls", bool(self.report["source_ip"]) and self.report["tls_version"] in {"TLSv1.2", "TLSv1.3"}, "tls_verification")
            else: set_check(self.report, "trusted_tls", reason="asgi_only" if self.transport.provenance == "in_process_asgi" else "synthetic_only")
            set_check(self.report, "scope_consistency", True)
            await self.observe_peers(connections, packets, seconds)
            await self.viewer_refusal(connections["world"])
        async with AsyncExitStack() as stack:
            _, fresh = await self.connect_channels(stack, reconnect=True)
            for channel in ("presence", "chat"):
                if fresh[channel]["session_id"] == packets[channel]["session_id"]: set_check(self.report, "reconnect_" + channel, False, "unexpected_session")
            before = next(s for s in self.report["scopes"] if s["channel"] == "world")
            after = next(s for s in self.report["reconnect_scopes"] if s["channel"] == "world")
            if after["cursor"] < before["cursor"]: set_check(self.report, "reconnect_world", False, "scope_changed")
            if after["cursor"] == before["cursor"] and after["snapshot_digest"] != before["snapshot_digest"]: set_check(self.report, "reconnect_world", False, "digest_conflict")
        await self.refusals()


async def run_participant(bundle, report, transport=None, seconds=10, budget=MAX_RUN_SECONDS):
    if type(seconds) not in (int, float) or not 0.05 <= seconds <= 30 or type(budget) not in (int, float) or not 0.05 <= budget <= MAX_RUN_SECONDS:
        raise ValueError("Invalid bounded run duration.")
    report = seal(report)
    if (report["transport"] != "local_files_only" or report["scopes"] or report["reconnect_scopes"] or report["peer_report_id"] or
            any(c["status"] != "not_run" for c in report["checks"] if c["id"] != "bundle_valid")):
        raise ValueError("Each execution requires a fresh preflight report.")
    if (report["endpoint"] != bundle["endpoint"] or report["certificate_sha256"] != bundle["certificate_sha256"] or
            report["researcher"] != {key: bundle["researcher"][key] for key in ("researcher_id", "role")}):
        raise ValueError("Report and bundle scope differ.")
    transport = transport or NetworkTransport(bundle)
    report["transport"] = transport.provenance
    runner = Participant(bundle, report, transport)
    try:
        async with asyncio.timeout(budget): await runner.execute(seconds)
        set_check(report, "run_budget", True)
    except Exception as error:
        code = "deadline" if isinstance(error, TimeoutError) else failure_code(error)
        # Record the interruption without exposing exception text or replaying work.
        set_check(report, "run_budget", False, code)
    report = seal(report)
    if bundle["token"] in json.dumps(report) or bundle["certificate_pem"] in json.dumps(report): raise ValueError("Private material cannot enter a report.")
    return report


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    sub = parser.add_subparsers(dest="command", required=True)
    for name in ("preflight", "run"):
        child = sub.add_parser(name)
        child.add_argument("bundle", type=Path)
        child.add_argument("--run-id", required=True)
        child.add_argument("--node", required=True)
        child.add_argument("--peer-id", required=True)
        child.add_argument("--output", type=Path, required=True)
        if name == "run": child.add_argument("--seconds", type=int, choices=range(5, 31), default=10)
    show = sub.add_parser("show"); show.add_argument("report", type=Path)
    pair = sub.add_parser("compare"); pair.add_argument("left", type=Path); pair.add_argument("right", type=Path); pair.add_argument("--output", required=True, type=Path)
    args = parser.parse_args()
    if args.command == "show":
        print(summary(read_report(args.report)))
        return 0
    if args.output.exists() or args.output.is_symlink(): raise ValueError("Choose a new output file.")
    if args.command == "compare": result = compare(read_report(args.left), read_report(args.right))
    else:
        bundle = client_bundle(args.bundle)
        result = create_report(bundle, args.run_id, args.node, args.peer_id)
        if args.command == "run":
            logging.disable(logging.CRITICAL)
            result = asyncio.run(run_participant(bundle, result, seconds=args.seconds))
        if bundle["token"] in json.dumps(result): raise ValueError("Private material in public fields.")
    write_report(args.output, result)
    print(summary(result))
    return 1 if result["outcome"] == "failed" else 0


if __name__ == "__main__":
    try: raise SystemExit(main())
    except KeyboardInterrupt:
        raise SystemExit("Acceptance run interrupted; no completed report was written.") from None
    except (OSError, ValueError, TypeError, KeyError, RuntimeError):
        raise SystemExit("Acceptance input or output could not be used. Check private bundle permissions, public arguments and a new output file; existing files are preserved.") from None
