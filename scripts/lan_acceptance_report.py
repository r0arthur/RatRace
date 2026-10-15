"""Closed, bounded unsigned acceptance observations. No private material or world data."""
import hashlib
import ipaddress
import json
import os
from pathlib import Path
import re
from typing import Annotated, Literal
from urllib.parse import urlsplit
from pydantic import BaseModel, ConfigDict, Field, StrictInt, field_validator, model_validator

MAX_REPORT_BYTES = 32768
CHANNELS = ("world", "regions", "presence", "chat")
CHECKS = ("bundle_valid", "run_budget", "trusted_tls", *CHANNELS, "scope_consistency", "peer_presence", "own_chat_marker",
          "peer_chat_marker", "viewer_mutation_refused", *["reconnect_" + c for c in CHANNELS],
          "http_missing_credential", "http_bad_credential", "http_wrong_host", "http_wrong_origin",
          *["ws_missing_" + c for c in CHANNELS], "ws_wrong_origin", "untrusted_certificate",
          "unlisted_peer", "physical_two_machines")
PAIR_CHECKS = ("same_run_scope", "distinct_roles", "reciprocal_observations", "reconnect_scopes", "client_results",
               "same_revision_snapshot", "real_network_both", "distinct_network_sources",
               "unlisted_peer", "physical_two_machines")
REASONS = ("", "not_attempted", "local_only", "asgi_only", "synthetic_only", "requires_external_peer",
           "manual_verification", "operator_not_probed", "peer_not_observed", "deadline", "invalid_packet",
           "scope_changed", "refusal_not_observed", "unknown_failure", "packet_limit", "frame_limit",
           "unexpected_identity", "unexpected_session", "digest_conflict", "redirect_refused",
           "network_unavailable", "tls_verification", "http_status", "auth_refused", "peer_address",
           "run_mismatch", "role_mismatch", "reciprocal_missing", "revision_mismatch", "same_source", "client_failed", "marker_rejected", "delivery_unconfirmed")
HEX = Annotated[str, Field(pattern=r"^[a-f0-9]{32}$")]
DIGEST = Annotated[str, Field(pattern=r"^[a-f0-9]{64}$")]
IDENTITY = Annotated[str, Field(pattern=r"^researcher-[a-z0-9-]{1,40}$")]
COUNTER = Annotated[StrictInt, Field(ge=0, le=2147483647)]


def canonical(value):
    return json.dumps(value, sort_keys=True, separators=(",", ":"), ensure_ascii=False, allow_nan=False).encode()


def digest(value):
    return hashlib.sha256(canonical(value)).hexdigest()


def endpoint(value):
    parts = urlsplit(value)
    address = ipaddress.IPv4Address(parts.hostname)
    private = any(address in ipaddress.ip_network(net) for net in ("10.0.0.0/8", "172.16.0.0/12", "192.168.0.0/16"))
    if (not private or parts.scheme != "wss" or parts.port is None or not 1024 <= parts.port <= 65535 or
            value != "wss://" + str(address) + ":" + str(parts.port) + "/v1/worlds/district-zero/stream"):
        raise ValueError("Invalid private endpoint.")
    return value


class Closed(BaseModel):
    model_config = ConfigDict(extra="forbid", strict=True)


class Profile(Closed):
    researcher_id: IDENTITY
    role: Literal["operator", "viewer"]


class Check(Closed):
    id: Annotated[str, Field(max_length=40)]
    status: Literal["passed", "failed", "not_run"]
    reason: Annotated[str, Field(max_length=32)]

    @model_validator(mode="after")
    def consistent(self):
        if self.reason not in REASONS or (self.status == "passed") != (self.reason == ""):
            raise ValueError("Invalid check result.")
        return self


class Scope(Closed):
    channel: Literal["world", "regions", "presence", "chat"]
    authority_id: Annotated[str, Field(pattern=r"^[a-f0-9]{8}-[a-f0-9]{4}-[a-f0-9]{4}-[a-f0-9]{4}-[a-f0-9]{12}$")]
    generation: COUNTER
    cursor: COUNTER
    snapshot_digest: Annotated[str, Field(max_length=64)] = ""

    @model_validator(mode="after")
    def digest_scope(self):
        if (self.channel == "world" and not re.fullmatch(r"[a-f0-9]{64}", self.snapshot_digest)) or (self.channel != "world" and self.snapshot_digest):
            raise ValueError("Invalid scope digest.")
        return self


def outcome(checks):
    statuses = {row["status"] if isinstance(row, dict) else row.status for row in checks}
    return "failed" if "failed" in statuses else ("incomplete" if "not_run" in statuses else "passed")


class ClientReport(Closed):
    schema_version: Literal["1.0"]
    kind: Literal["lan_acceptance_client"]
    report_id: HEX
    run_id: HEX
    node_label: Annotated[str, Field(pattern=r"^[A-Za-z0-9][A-Za-z0-9_-]{0,31}$")]
    transport: Literal["local_files_only", "in_process_asgi", "synthetic", "real_network"]
    endpoint: Annotated[str, Field(max_length=200)]
    certificate_sha256: DIGEST
    researcher: Profile
    peer_id: IDENTITY
    peer_report_id: Annotated[str, Field(pattern=r"^([a-f0-9]{32})?$")]
    source_ip: Annotated[str, Field(max_length=15)]
    tls_version: Literal["", "TLSv1.2", "TLSv1.3"]
    scopes: Annotated[list[Scope], Field(max_length=4)]
    reconnect_scopes: Annotated[list[Scope], Field(max_length=4)]
    checks: Annotated[list[Check], Field(min_length=len(CHECKS), max_length=len(CHECKS))]
    outcome: Literal["passed", "failed", "incomplete"]
    authenticity: Literal["unsigned_observation"]
    checksum: DIGEST

    _endpoint = field_validator("endpoint")(endpoint)

    @field_validator("source_ip")
    @classmethod
    def private_source(cls, value):
        if value:
            from server.lan import private_address
            private_address(value)
        return value

    @model_validator(mode="after")
    def consistent(self):
        if [c.id for c in self.checks] != list(CHECKS) or self.outcome != outcome(self.checks):
            raise ValueError("Invalid check inventory.")
        checks = {row.id: row for row in self.checks}
        if self.peer_id == self.researcher.researcher_id or checks["physical_two_machines"].status != "not_run" or checks["unlisted_peer"].status != "not_run":
            raise ValueError("External checks must remain pending.")
        if self.transport != "real_network" and (self.source_ip or self.tls_version or checks["trusted_tls"].status != "not_run" or checks["untrusted_certificate"].status != "not_run"):
            raise ValueError("Non-network recording cannot claim TLS or a network source.")
        if checks["peer_chat_marker"].status == "passed" and not self.peer_report_id:
            raise ValueError("Missing peer run observation.")
        if checks["trusted_tls"].status == "passed" and (not self.source_ip or not self.tls_version):
            raise ValueError("Missing network/TLS observation.")
        for scopes in (self.scopes, self.reconnect_scopes):
            if len({s.channel for s in scopes}) != len(scopes): raise ValueError("Duplicate scope.")
        for prefix, scopes in (("", self.scopes), ("reconnect_", self.reconnect_scopes)):
            ids = {s.channel for s in scopes}
            if any(checks[prefix + c].status == "passed" and c not in ids for c in CHANNELS): raise ValueError("Missing channel observation.")
        if checks["scope_consistency"].status == "passed" and (len(self.scopes) != 4 or len({(s.authority_id, s.generation) for s in self.scopes}) != 1):
            raise ValueError("Inconsistent initial scopes.")
        if self.checksum != digest(self.model_dump(exclude={"checksum"})):
            raise ValueError("Report checksum mismatch.")
        return self


class PairReport(Closed):
    schema_version: Literal["1.0"]
    kind: Literal["lan_acceptance_pair"]
    left_report_id: HEX
    right_report_id: HEX
    checks: Annotated[list[Check], Field(min_length=len(PAIR_CHECKS), max_length=len(PAIR_CHECKS))]
    outcome: Literal["passed", "failed", "incomplete"]
    authenticity: Literal["unsigned_observation"]
    checksum: DIGEST

    @model_validator(mode="after")
    def consistent(self):
        if [c.id for c in self.checks] != list(PAIR_CHECKS) or self.outcome != outcome(self.checks): raise ValueError("Invalid pair checks.")
        if any(c.status != "not_run" for c in self.checks if c.id in {"unlisted_peer", "physical_two_machines"}): raise ValueError("Manual checks cannot be certified.")
        if self.checksum != digest(self.model_dump(exclude={"checksum"})): raise ValueError("Pair checksum mismatch.")
        return self


def seal(report):
    value = {key: val for key, val in report.items() if key != "checksum"}
    value["outcome"] = outcome(value["checks"])
    value["checksum"] = digest(value)
    return validate(value)


def validate(value):
    cls = ClientReport if isinstance(value, dict) and value.get("kind") == "lan_acceptance_client" else PairReport
    report = cls.model_validate(value).model_dump()
    if len(canonical(report)) > MAX_REPORT_BYTES: raise ValueError("Report too large.")
    return report


def read_report(path):
    def unique(pairs):
        value = {}
        for key, val in pairs:
            if key in value: raise ValueError("Duplicate report key.")
            value[key] = val
        return value
    with Path(path).open("rb") as stream:
        raw = stream.read(MAX_REPORT_BYTES + 1)
    if len(raw) > MAX_REPORT_BYTES: raise ValueError("Report too large.")
    return validate(json.loads(raw, object_pairs_hook=unique))


def write_report(path, report):
    data = canonical(validate(report)) + b"\n"
    descriptor = os.open(path, os.O_WRONLY | os.O_CREAT | os.O_EXCL, 0o600)
    with os.fdopen(descriptor, "wb") as stream: stream.write(data)


def compare(left, right):
    left, right = ClientReport.model_validate(left).model_dump(), ClientReport.model_validate(right).model_dump()
    checks = []
    def check(id, ok=None, reason="not_attempted"):
        checks.append({"id": id, "status": "not_run" if ok is None else ("passed" if ok else "failed"), "reason": "" if ok else reason})
    def scope(report): return {(s["authority_id"], s["generation"]) for s in report["scopes"] + report["reconnect_scopes"]}
    same = (left["run_id"] == right["run_id"] and left["endpoint"] == right["endpoint"] and left["certificate_sha256"] == right["certificate_sha256"] and
            len(left["scopes"]) == len(right["scopes"]) == 4 and len(scope(left) | scope(right)) == 1)
    check("same_run_scope", same, "run_mismatch")
    check("distinct_roles", left["researcher"]["researcher_id"] != right["researcher"]["researcher_id"] and {left["researcher"]["role"], right["researcher"]["role"]} == {"operator", "viewer"}, "role_mismatch")
    reciprocal = (left["report_id"] != right["report_id"] and left["peer_id"] == right["researcher"]["researcher_id"] and right["peer_id"] == left["researcher"]["researcher_id"] and
                  left["peer_report_id"] == right["report_id"] and right["peer_report_id"] == left["report_id"] and left["node_label"] != right["node_label"])
    check("reciprocal_observations", reciprocal, "reciprocal_missing")
    check("reconnect_scopes", same and all(len(report["reconnect_scopes"]) == 4 and all(c["status"] == "passed" for c in report["checks"] if c["id"].startswith("reconnect_")) for report in (left, right)), "scope_changed")
    applicable = [c for report in (left, right) for c in report["checks"] if c["id"] not in {"unlisted_peer", "physical_two_machines"} and c["reason"] != "operator_not_probed"]
    failed_client = any(c["status"] == "failed" for c in applicable)
    check("client_results", False if failed_client else (None if any(c["status"] == "not_run" for c in applicable) else True), "client_failed" if failed_client else "not_attempted")
    worlds = [next((s for s in report["scopes"] if s["channel"] == "world"), None) for report in (left, right)]
    if same and all(worlds) and worlds[0]["cursor"] == worlds[1]["cursor"]:
        check("same_revision_snapshot", worlds[0]["snapshot_digest"] == worlds[1]["snapshot_digest"], "digest_conflict")
    else: check("same_revision_snapshot", reason="revision_mismatch")
    live = left["transport"] == right["transport"] == "real_network"
    check("real_network_both", True if live else None, "asgi_only" if "in_process_asgi" in {left["transport"], right["transport"]} else "local_only")
    check("distinct_network_sources", (bool(left["source_ip"]) and bool(right["source_ip"]) and left["source_ip"] != right["source_ip"]) if live else None, "same_source" if live else "local_only")
    check("unlisted_peer", reason="requires_external_peer")
    check("physical_two_machines", reason="manual_verification")
    return seal({"schema_version": "1.0", "kind": "lan_acceptance_pair", "left_report_id": left["report_id"], "right_report_id": right["report_id"],
                 "checks": checks, "authenticity": "unsigned_observation"})


def summary(report):
    report = validate(report)
    lines = ["RatRace LAN acceptance / " + report["outcome"].upper(), "Unsigned observations; physical-machine verification is manual."]
    if report["kind"] == "lan_acceptance_client": lines.append("Transport: " + report["transport"] + " / " + report["researcher"]["researcher_id"])
    lines.extend(row["id"] + ": " + row["status"] + (" / " + row["reason"] if row["reason"] else "") for row in report["checks"])
    return "\n".join(lines)
