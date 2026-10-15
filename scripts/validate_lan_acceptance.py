"""Independent review of bounded, sanitized acceptance records; no network operations."""
import hashlib
import ipaddress
import json
from pathlib import Path
from urllib.parse import urlsplit
from jsonschema import Draft202012Validator

ROOT = Path(__file__).resolve().parents[1]


def checksum(report):
    payload = {key: value for key, value in report.items() if key != "checksum"}
    raw = json.dumps(payload, sort_keys=True, separators=(",", ":"), ensure_ascii=False, allow_nan=False).encode()
    return hashlib.sha256(raw).hexdigest()


def validate():
    output = ROOT / "artifacts/lan_acceptance"
    reports = [json.loads((output / name).read_text()) for name in ("operator.json", "viewer.json", "pair.json", "preflight.json")]
    schemas = {kind: Draft202012Validator(json.loads((ROOT / ("schemas/lan_acceptance_" + kind + ".schema.json")).read_text())) for kind in ("client", "pair")}
    for report in reports:
        schemas["client" if report["kind"] == "lan_acceptance_client" else "pair"].validate(report)
        assert report["checksum"] == checksum(report)
        assert report["authenticity"] == "unsigned_observation"
        encoded = json.dumps(report)
        assert len(encoded.encode()) <= 32768
        assert not any(word in encoded for word in ['"token"', '"authorization"', '"certificate_pem"', '"snapshot"', '"messages"', '"session_id"', '"raw_error"', 'PRIVATE KEY'])
        checks = {row["id"]: row for row in report["checks"]}
        assert len(checks) == len(report["checks"])
        expected = "failed" if any(c["status"] == "failed" for c in checks.values()) else ("incomplete" if any(c["status"] == "not_run" for c in checks.values()) else "passed")
        assert report["outcome"] == expected == "incomplete"
        assert checks["physical_two_machines"]["status"] == checks["unlisted_peer"]["status"] == "not_run"
        if report["kind"] == "lan_acceptance_pair": continue
        target = urlsplit(report["endpoint"])
        assert target.scheme == "wss" and target.username is None and target.password is None and not target.query and not target.fragment
        assert target.port and target.path == "/v1/worlds/district-zero/stream"
        assert any(ipaddress.ip_address(target.hostname) in ipaddress.ip_network(net) for net in ("10.0.0.0/8", "172.16.0.0/12", "192.168.0.0/16"))
        assert len(checks) == 28 and report["transport"] in {"in_process_asgi", "local_files_only"}
        assert not report["source_ip"] and not report["tls_version"]
        assert checks["trusted_tls"]["status"] == checks["untrusted_certificate"]["status"] == "not_run"
    operator, viewer, pair, preflight = reports
    assert {operator["researcher"]["role"], viewer["researcher"]["role"]} == {"operator", "viewer"}
    assert operator["peer_report_id"] == viewer["report_id"] and viewer["peer_report_id"] == operator["report_id"]
    assert operator["run_id"] == viewer["run_id"] and operator["certificate_sha256"] == viewer["certificate_sha256"] and operator["endpoint"] == viewer["endpoint"]
    assert pair["left_report_id"] == operator["report_id"] and pair["right_report_id"] == viewer["report_id"]
    common = {(s["authority_id"], s["generation"]) for r in (operator, viewer) for s in r["scopes"] + r["reconnect_scopes"]}
    assert len(common) == 1
    for report in (operator, viewer):
        checks = {row["id"]: row for row in report["checks"]}
        for key in ("run_budget", "world", "regions", "presence", "chat", "scope_consistency", "peer_presence", "own_chat_marker", "peer_chat_marker",
                    "reconnect_world", "reconnect_regions", "reconnect_presence", "reconnect_chat", "http_missing_credential", "http_bad_credential", "http_wrong_host", "http_wrong_origin",
                    "ws_missing_world", "ws_missing_regions", "ws_missing_presence", "ws_missing_chat", "ws_wrong_origin"):
            assert checks[key]["status"] == "passed"
        assert len(report["scopes"]) == len(report["reconnect_scopes"]) == 4
    assert next(c for c in viewer["checks"] if c["id"] == "viewer_mutation_refused")["status"] == "passed"
    assert preflight["transport"] == "local_files_only" and not preflight["scopes"]
    isolation = json.loads((output / "domain_isolation.json").read_text())
    assert isolation["world_digest_before"] == isolation["world_digest_after"] and isolation["commit_before"] == isolation["commit_after"] and isolation["receipt_count"] == 0
    assert isolation["transport"] == "in_process_asgi" and not isolation["live_tcp_tested"]
    assert all(s["snapshot_digest"] == isolation["world_digest_before"] for r in (operator, viewer) for s in r["scopes"] + r["reconnect_scopes"] if s["channel"] == "world")
    print("PASS LAN acceptance: bounded closed reports, reciprocal fresh run markers, four-channel reconnects/refusals, unchanged domain/storage, explicit in-process/local provenance and pending physical-network checks")


if __name__ == "__main__":
    validate()
