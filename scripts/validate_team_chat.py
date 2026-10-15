"""Independent checks over actual endpoint recordings, config and world isolation."""
import hashlib
import json
from pathlib import Path
from jsonschema import Draft202012Validator

ROOT = Path(__file__).resolve().parents[1]


def validate():
    raw = (ROOT / "config/team_chat.json").read_bytes()
    rules = json.loads(raw)
    assert raw == (ROOT / "game/data/team_chat.json").read_bytes()
    Draft202012Validator(json.loads((ROOT / "schemas/team_chat.schema.json").read_text())).validate(rules)
    assert rules["allowed_roles"] == ["operator", "viewer"]
    output = ROOT / "artifacts/team_chat"
    fixture = json.loads((output / "two_clients.json").read_text())
    returned = json.loads((output / "reconnected.json").read_text())
    bounded = json.loads((output / "bounded_history.json").read_text())
    lan = json.loads((output / "lan.json").read_text())
    assert fixture["commit_before"] == fixture["commit_after"] and fixture["world_unchanged"] and fixture["receipt_count"] == 0
    assert fixture["viewer_world"]["session"]["role"] == "viewer" and not fixture["viewer_world"]["session"]["can_mutate"]
    assert fixture["viewer_world"]["snapshot"]["save_version"] == 10
    for key in ("operator_first", "viewer_first", "operator_final", "viewer_final", "forged_rejected"):
        packet = fixture[key]
        assert packet["configuration_digest"] == hashlib.sha256(raw).hexdigest()
        assert packet["team_id"] == rules["team_id"] and packet["kind"] == "chat_state"
        assert packet["authority_id"] == fixture["viewer_world"]["authority_id"] and packet["generation"] == fixture["viewer_world"]["generation"]
        assert len(packet["session_id"]) == 32 and len(packet["messages"]) <= rules["history_capacity"]
        assert [row["sequence"] for row in packet["messages"]] == list(range(1, packet["sequence"] + 1))
        for message in packet["messages"]:
            assert set(message) == {"sequence", "request_id", "sender", "text"}
            assert 0 < len(message["text"]) <= rules["max_message_characters"]
            assert message["sender"]["can_mutate"] == (message["sender"]["role"] == "operator")
        assert not {"snapshot", "events", "actions", "receipts"}.intersection(packet)
    assert fixture["operator_final"]["messages"] == fixture["viewer_final"]["messages"] == returned["messages"]
    first = fixture["viewer_final"]["messages"][0]
    assert first["sender"] == fixture["viewer_world"]["session"]
    assert first["request_id"] == fixture["viewer_command"]["request_id"] and first["text"] == fixture["viewer_command"]["text"]
    assert "[b]Ready[/b] /reset" in first["text"]
    assert fixture["forged_rejected"]["result"]["reason_code"] == "invalid_message" and fixture["forged_rejected"]["sequence"] == 1
    assert returned["session_id"] != fixture["viewer_final"]["session_id"]
    assert len(bounded["messages"]) == rules["history_capacity"] and all(len(message["text"]) == rules["max_message_characters"] for message in bounded["messages"])
    assert len((output / "bounded_history.json").read_bytes()) < 131072
    assert lan["accepted"]["result"]["status"] == "accepted" and lan["accepted"]["self"]["role"] == "viewer"
    assert all(lan[key] for key in ("plaintext_refused", "unlisted_peer_refused", "origin_refused", "missing_identity_refused", "duplicate_auth_refused"))
    assert lan["tcp_tested"] is False
    assert not any(word in json.dumps([fixture, returned, bounded, lan]) for word in ('"token"', '"authorization"', 'PRIVATE KEY'))
    print("PASS team chat: authenticated matching histories, literal text, immutable domain/storage, bounded Unicode history, reconnect sessions and LAN policy; no TCP claim")


if __name__ == "__main__":
    validate()
