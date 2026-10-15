"""Independently verify team projections and isolation from authoritative world data."""
import hashlib
import json
from pathlib import Path
from jsonschema import Draft202012Validator

ROOT = Path(__file__).resolve().parents[1]


def validate():
    raw = (ROOT / "config/team_multiplayer.json").read_bytes()
    rules = json.loads(raw)
    assert raw == (ROOT / "game/data/team_multiplayer.json").read_bytes()
    Draft202012Validator(json.loads((ROOT / "schemas/team_multiplayer.schema.json").read_text())).validate(rules)
    output = ROOT / "artifacts/team"
    fixture = json.loads((output / "two_clients.json").read_text())
    isolation = json.loads((output / "domain_isolation.json").read_text())
    assert fixture["operator_world"]["snapshot"] == fixture["viewer_world"]["snapshot"] == isolation["after"]["snapshot"]
    assert isolation["commit_before"] == isolation["commit_after"] and isolation["receipt_count"] == 0
    assert isolation["after"]["snapshot"]["tick"] == 0 and isolation["after"]["snapshot"]["save_version"] == 10
    for key in ["first", "operator_join", "viewer_join", "operator_moved", "viewer_moved"]:
        packet = fixture[key]
        assert packet["configuration_digest"] == hashlib.sha256(raw).hexdigest()
        assert packet["team_id"] == rules["team_id"] and packet["team_name"] == rules["team_name"]
        assert 1 <= len(packet["members"]) <= rules["max_members"] and len(json.dumps(packet).encode()) < 32768
        ids, slots, sessions = set(), set(), set()
        for peer in packet["members"]:
            assert peer["profile"]["researcher_id"] not in ids and peer["slot"] not in slots and peer["session_id"] not in sessions
            ids.add(peer["profile"]["researcher_id"]); slots.add(peer["slot"]); sessions.add(peer["session_id"])
            assert peer["profile"]["can_mutate"] == (peer["profile"]["role"] == "operator")
            assert all(rules["position_min"][i] <= value <= rules["position_max"][i] for i, value in enumerate(peer["position"]))
        assert packet["self_id"] in ids
        own = next(peer for peer in packet["members"] if peer["profile"]["researcher_id"] == packet["self_id"])
        assert own["session_id"] == packet["session_id"]
        assert "snapshot" not in packet and "events" not in packet
    assert fixture["operator_join"]["members"] == fixture["viewer_join"]["members"]
    assert fixture["operator_moved"]["members"] == fixture["viewer_moved"]["members"]
    assert [fixture[key]["sequence"] for key in ["first", "operator_join", "operator_moved"]] == [1, 2, 3]
    sam = next(peer for peer in fixture["operator_moved"]["members"] if peer["profile"]["role"] == "viewer")
    assert sam["position"] == [4, 0.2, 20] and sam["sequence"] == 1 and sam["view"] == "overhead"
    left = json.loads((output / "left.json").read_text())
    assert left["sequence"] > fixture["operator_moved"]["sequence"] and len(left["members"]) == 1
    assert left["members"][0]["profile"]["researcher_id"] == "researcher-lee"
    travel = json.loads((output / "travel_fixture.json").read_text())
    assert travel["operator"]["snapshot"] == travel["viewer"]["snapshot"]
    snapshot = travel["operator"]["snapshot"]
    departure = next(event for event in snapshot["events"] if event["event_id"] == snapshot["world"]["company_state"]["researcher_travel"]["researchers"]["researcher-lee"]["trip"]["source_event_id"])
    assert departure["source_action_id"].startswith(travel["operator"]["session"]["researcher_id"] + ":")
    assert not departure["source_action_id"].startswith(travel["viewer"]["session"]["researcher_id"] + ":")
    assert '"token"' not in json.dumps([fixture, isolation, travel])
    print("PASS team multiplayer: distinct authenticated players and slots, ordered bounded poses, matching two-client membership, viewer movement without world commits, disconnect removal and owner-scoped travel")


if __name__ == "__main__": validate()
