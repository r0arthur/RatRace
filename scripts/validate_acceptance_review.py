"""Independently join Python contract fixtures to actual Godot parser/UI records."""
import hashlib
import json
from pathlib import Path
import re
import struct
from jsonschema import Draft202012Validator

ROOT = Path(__file__).resolve().parents[1]
OUTPUT = ROOT / "artifacts/acceptance_review"


def read(name):
    return json.loads((OUTPUT / name).read_text())


def validate():
    corpus, observed, ui = [read(name) for name in ("vectors.json", "parser_observed.json", "ui_observed.json")]
    assert "fabricated" in corpus["provenance"] and "not network evidence" in corpus["provenance"]
    assert observed["transport"] == "local_parser_test" and observed["network_executed"] is False
    assert observed["vectors"] == [{"name": row["name"], "accepted": row["accepted"]} for row in corpus["vectors"]]
    schemas = {kind: Draft202012Validator(json.loads((ROOT / ("schemas/lan_acceptance_" + kind + ".schema.json")).read_text())) for kind in ("client", "pair")}

    def report(value):
        schemas["client" if value["kind"] == "lan_acceptance_client" else "pair"].validate(value)
        payload = {key: val for key, val in value.items() if key != "checksum"}
        raw = json.dumps(payload, sort_keys=True, separators=(",", ":"), ensure_ascii=False, allow_nan=False).encode()
        assert hashlib.sha256(raw).hexdigest() == value["checksum"] and len(raw) <= 32768
        rows = {row["id"]: row for row in value["checks"]}
        expected = "failed" if any(row["status"] == "failed" for row in rows.values()) else ("incomplete" if any(row["status"] == "not_run" for row in rows.values()) else "passed")
        assert value["outcome"] == expected
        assert rows["physical_two_machines"]["status"] == rows["unlisted_peer"]["status"] == "not_run"
        return rows

    assert len(observed["comparisons"]) == len(corpus["comparisons"])
    for case, actual in zip(corpus["comparisons"], observed["comparisons"]):
        a, b, pair = [case[key] for key in ("left", "right", "pair")]
        ac, bc, pc = [report(value) for value in (a, b, pair)]
        assert actual == {"name": case["name"], "matches_python": True, "checksum": pair["checksum"]}
        assert (pair["left_report_id"], pair["right_report_id"]) == (a["report_id"], b["report_id"])
        scopes = {(s["authority_id"], s["generation"]) for client in (a, b) for s in client["scopes"] + client["reconnect_scopes"]}
        same = all(a[key] == b[key] for key in ("run_id", "endpoint", "certificate_sha256")) and len(a["scopes"]) == len(b["scopes"]) == 4 and len(scopes) == 1
        assert (pc["same_run_scope"]["status"] == "passed") == same
        assert (pc["distinct_roles"]["status"] == "passed") == (a["researcher"]["researcher_id"] != b["researcher"]["researcher_id"] and {a["researcher"]["role"], b["researcher"]["role"]} == {"operator", "viewer"})
        reciprocal = a["report_id"] != b["report_id"] and a["node_label"] != b["node_label"] and a["peer_id"] == b["researcher"]["researcher_id"] and b["peer_id"] == a["researcher"]["researcher_id"] and a["peer_report_id"] == b["report_id"] and b["peer_report_id"] == a["report_id"]
        assert (pc["reciprocal_observations"]["status"] == "passed") == reciprocal
        reconnect = same and all(len(client["reconnect_scopes"]) == 4 and all(checks["reconnect_" + channel]["status"] == "passed" for channel in ("world", "regions", "presence", "chat")) for client, checks in ((a, ac), (b, bc)))
        assert (pc["reconnect_scopes"]["status"] == "passed") == reconnect
        worlds = [next((s for s in client["scopes"] if s["channel"] == "world"), None) for client in (a, b)]
        expected_snapshot = ("passed" if worlds[0]["snapshot_digest"] == worlds[1]["snapshot_digest"] else "failed") if same and all(worlds) and worlds[0]["cursor"] == worlds[1]["cursor"] else "not_run"
        assert pc["same_revision_snapshot"]["status"] == expected_snapshot
        live = a["transport"] == b["transport"] == "real_network"
        assert (pc["real_network_both"]["status"] == "passed") == live
        expected_sources = ("passed" if a["source_ip"] and b["source_ip"] and a["source_ip"] != b["source_ip"] else "failed") if live else "not_run"
        assert pc["distinct_network_sources"]["status"] == expected_sources
        applicable = [row for checks in (ac, bc) for key, row in checks.items() if key not in {"unlisted_peer", "physical_two_machines"} and row["reason"] != "operator_not_probed"]
        expected_client = "failed" if any(row["status"] == "failed" for row in applicable) else ("not_run" if any(row["status"] == "not_run" for row in applicable) else "passed")
        assert pc["client_results"]["status"] == expected_client

    assert ui["execution"] == "actual_team_panel_headless" and ui["network_executed"] is False
    assert ui["world_unchanged"] and ui["session_unchanged"] and ui["readiness_unchanged"]
    rows = {row["name"]: row for row in ui["observations"]}
    assert rows["incomplete_asgi"]["status"].startswith("INCOMPLETE")
    assert "In-process ASGI / no TCP tested" in rows["paired_asgi"]["detail"]
    assert "Local files only / no network tested" in rows["local_preflight"]["detail"]
    assert rows["failed_fixture"]["status"].startswith("FAILED") and "chat: FAILED / deadline" in rows["failed_fixture"]["detail"]
    kept, pair = rows["corrupt_preserves_pair"], rows["paired_asgi"]
    assert kept["report_checksum"] == pair["report_checksum"] == read("pair.json")["checksum"] and kept["detail"] == pair["detail"] and kept["source_count"] == pair["source_count"] == 2
    assert "Previous review retained" in kept["message"] and "PRIVATE_FIXTURE" not in kept["message"]
    claimed = rows["fixture_claimed_network"]["detail"]
    assert "Real network / unsigned recorded claim" in claimed and "source and deployment remain unverified" in claimed
    for row in rows.values():
        assert "MANUAL CHECKS PENDING" in row["detail"] and "physical_two_machines: PENDING" in row["detail"] and "unlisted_peer: PENDING" in row["detail"]
    for name in ("operator", "viewer", "pair", "preflight"):
        value = read(name + ".json")
        report(value)
        assert value == json.loads((ROOT / "artifacts/lan_acceptance" / (name + ".json")).read_text())
    summary = read("godot_checks.json")
    assert summary["all_passed"] and summary["checks"] == sum(row["checks"] for row in summary["scenes"])
    for row in summary["scenes"]:
        log = (OUTPUT / (row["scene"] + ".log")).read_text()
        counts = re.findall(r"(\d+) checks, (\d+) failures", log)
        assert counts and tuple(map(int, counts[-1])) == (row["checks"], 0) and row["passed"] and row["exit_code"] == 0
        assert "SCRIPT ERROR" not in log and "FAIL " not in log
    native = read("preview_native.json")
    assert native["network_executed"] is False
    assert any("graphical ASGI pair, failed and corrupt imports" in line for line in native["output"])
    assert not any("SCRIPT ERROR" in line or "Parse Error" in line for line in native["errors"])
    for name in ("acceptance_review.png", "failed_review.png", "corrupt_review.png"):
        image = (OUTPUT / name).read_bytes()
        assert image.startswith(b"\x89PNG\r\n\x1a\n") and struct.unpack(">II", image[16:24]) == (1280, 800)
    print(f"PASS acceptance review: {len(corpus['vectors'])} cross-runtime parser cases, {len(corpus['comparisons'])} paired comparison oracles, actual UI failures/pending/provenance and unchanged authority/session/status")


if __name__ == "__main__":
    validate()
