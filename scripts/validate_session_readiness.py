"""Independently check public diagnostic projections and captured channel isolation."""
import ipaddress
import json
from pathlib import Path
from urllib.parse import urlsplit
from jsonschema import Draft202012Validator

ROOT = Path(__file__).resolve().parents[1]


def validate():
    output = ROOT / "artifacts/session_readiness"
    fixture = json.loads((output / "channels.json").read_text())
    observations = json.loads((output / "observations.json").read_text())
    preflight = json.loads((output / "client_preflight.json").read_text())
    schema = Draft202012Validator(json.loads((ROOT / "schemas/session_readiness.schema.json").read_text()))
    assert fixture["tcp_tested"] is False and fixture["domain_unchanged"]
    assert fixture["commit_before"] == fixture["commit_after"]
    snapshot = fixture["viewer_world"]["snapshot"]
    assert snapshot == fixture["operator_world"]["snapshot"] == fixture["world_after_chat_disconnect"]["snapshot"]
    assert snapshot["save_version"] == 10
    scope = (fixture["viewer_world"]["authority_id"], fixture["viewer_world"]["generation"])
    for key in ["regions", "viewer_presence", "chat", "regions_after_chat_disconnect", "presence_after_chat_disconnect"]:
        assert (fixture[key]["authority_id"], fixture[key]["generation"]) == scope
    assert fixture["chat"]["messages"][0]["sender"] == fixture["viewer_world"]["session"]
    assert len(fixture["presence_after_chat_disconnect"]["members"]) == 2
    assert fixture["regions_after_chat_disconnect"]["regions"] == fixture["regions"]["regions"]
    for key in ["offline", "cached", "synthetic_ready", "synthetic_blocked", "invalid_configuration"]:
        report = observations[key]
        schema.validate(report)
        assert [row["id"] for row in report["channels"]] == ["world", "regions", "presence", "chat"]
        assert report["live_lan_acceptance"] == "unverified" and report["verification"] == "local_observation_only"
        encoded = json.dumps(report)
        assert len(encoded.encode()) < 12000
        assert not any(text in encoded for text in ["SYNTHETIC_PRIVATE", "Authorization", "PRIVATE KEY", '"token"', '"session_id"', '"messages"', '"snapshot"'])
        if report["endpoint"]:
            url = urlsplit(report["endpoint"])
            assert url.username is None and url.password is None and not url.query and not url.fragment
            assert url.path == "/v1/worlds/district-zero/stream" and url.port
            assert (url.scheme == "ws" and url.hostname in {"127.0.0.1", "localhost"}) or (
                url.scheme == "wss" and any(ipaddress.ip_address(url.hostname) in ipaddress.ip_network(net) for net in ["10.0.0.0/8", "172.16.0.0/12", "192.168.0.0/16"]))
    assert observations["offline"]["state"] == "offline"
    assert observations["cached"]["state"] == "cached" and not observations["cached"]["can_operate_remote"]
    assert observations["synthetic_ready"]["state"] == "ready" and not observations["synthetic_ready"]["can_operate_remote"]
    assert observations["synthetic_blocked"]["state"] == "partial"
    assert observations["invalid_configuration"]["endpoint"] == ""
    assert observations["invalid_configuration"]["channels"][0]["state"] == "configuration_error"
    assert preflight["scope"] == "local_files_only" and preflight["configuration_valid"] and preflight["live_lan_acceptance"] == "unverified"
    assert set(preflight) == {"schema_version", "kind", "scope", "endpoint", "researcher", "certificate_sha256", "configuration_valid", "live_lan_acceptance"}
    assert preflight["researcher"]["role"] == "viewer" and not preflight["researcher"]["can_mutate"]
    assert len(preflight["certificate_sha256"]) == 64 and int(preflight["certificate_sha256"], 16) >= 0
    print("PASS session readiness: four bounded public channels, cached/live distinction, scope joins, isolated reconnect, local preflight and unverified LAN acceptance")


if __name__ == "__main__":
    validate()
