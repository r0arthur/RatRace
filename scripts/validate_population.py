"""Check the configured roster and independently reconstruct personal evidence."""
from collections import Counter
import json
from pathlib import Path
import re
from jsonschema import Draft202012Validator

ROOT = Path(__file__).resolve().parents[1]

def validate_snapshot(snapshot, people):
    assert snapshot["save_version"] == 10
    state = snapshot["world"]["population_state"]
    assert set(state["people"]) == set(people)
    events = snapshot["events"]
    index = {event["event_id"]: event for event in events}
    records = {id: {"rapport": 0, "break_until": -1, "peer_due": -1} for id in people}
    inputs = 0
    for position, event in enumerate(events):
        assert event["event_id"] == f"evt-{position+1:06d}"
        assert all(parent in index and index[parent]["sim_time"] <= event["sim_time"] for parent in event["caused_by_event_ids"])
        if not event["event_type"].startswith("population."): continue
        assert position >= state["origin_revision"] and event["target_id"] in people
        profile = people[event["target_id"]]
        payload = event["payload"]
        record = records[profile["id"]]
        assert payload["region_id"] == profile["region_id"] and payload["synthetic"]
        if event["source_action_id"] is not None:
            inputs += 1
            action = snapshot["actions"][event["source_action_id"]]
            assert action["action_type"] == "population.talk" and action["target_id"] == profile["id"] and action["actor_id"] == "human-local"
        elif event["event_type"] in {"population.break_planned", "population.checkin_planned"}:
            assert payload["initiative"] == "personal_need" and event["actor_id"] == profile["id"]
        if event["event_type"] == "population.break_planned":
            assert payload["until"] == event["sim_time"] + 3
            record["break_until"] = payload["until"]
        elif event["event_type"] == "population.checkin_planned":
            assert payload["peer_id"] == profile["peer_id"] and payload["due"] == event["sim_time"] + 2
            record["peer_due"] = payload["due"]
        elif event["event_type"] == "population.checkin_completed":
            planned = index[payload["request_event_id"]]
            assert planned["event_type"] == "population.checkin_planned" and planned["payload"]["due"] == event["sim_time"]
            assert payload["peer_id"] == profile["peer_id"] and people[profile["peer_id"]]["region_id"] == profile["region_id"]
            record["peer_due"] = -1
            for id in [profile["id"], profile["peer_id"]]: records[id]["rapport"] = min(5, records[id]["rapport"] + 1)
        elif event["event_type"] == "population.activity_changed" and payload["service_event_id"]:
            source = index[payload["service_event_id"]]
            assert source["event_id"] in event["caused_by_event_ids"]
            if source["event_type"] == "regional.services_changed":
                assert source["target_id"] == profile["region_id"]
                capacity = source["payload"]["after"]["capacities"][profile["service"]]
            else:
                assert profile["region_id"] == "region-district-zero"
                assert source["target_id"] == {"administration": "CIV-001", "business": "AIC-001"}[profile["service"]]
                capacity = source["payload"]["after"]["service_capacity_pct"]
            assert payload["capacity_pct"] == capacity
    assert inputs == state["requests"] <= 128
    for id, record in state["people"].items():
        for key in ["rapport", "break_until", "peer_due"]: assert record[key] == records[id][key]
        assert len(record["memories"]) <= 8 and 0 <= record["rapport"] <= 5
        for memory in record["memories"]:
            event = index[memory["event_id"]]
            assert event["target_id"] == id or event["payload"].get("peer_id") == id
            assert event["sim_time"] == memory["sim_time"]
    return sum(event["event_type"].startswith("population.") for event in events)

def validate():
    config = json.loads((ROOT / "config/population_simulation.json").read_text())
    assert config == json.loads((ROOT / "game/data/population_simulation.json").read_text())
    Draft202012Validator(json.loads((ROOT / "schemas/population_simulation.schema.json").read_text())).validate(config)
    people = {person["id"]: person for person in config["people"]}
    assert len(people) == 24 and set(Counter(person["region_id"] for person in people.values()).values()) == {2}
    for person in people.values():
        peer = people[person["peer_id"]]
        assert peer["peer_id"] == person["id"] and peer["region_id"] == person["region_id"] and peer["country_id"] == person["country_id"]
        match = re.fullmatch(r"interior-tower-(-?\d+)-(-?\d+)-staff-0", person["id"])
        assert match and int(match[1]) == person["location"]["x"] and int(match[2]) == person["location"]["z"]
    offline = validate_snapshot(json.loads((ROOT / "artifacts/population/snapshot.json").read_text()), people)
    backend = validate_snapshot(json.loads((ROOT / "artifacts/population/backend_snapshot.json").read_text())["snapshot"], people)
    print(f"PASS individual population: 24 stable identities, 12 scoped colleague pairs, {offline} offline and {backend} backend personal events reconstructed")

if __name__ == "__main__": validate()
