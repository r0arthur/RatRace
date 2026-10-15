"""Independent replay of recorded owned bookings, using no game/backend imports."""
import json
import re
from pathlib import Path

ROOT = Path(__file__).resolve().parents[1]
CAPACITY = {"ship": 2, "plane": 2, "helicopter": 1}
DURATION = {"ship": 36, "plane": 18, "helicopter": 24}


def validate():
    output = ROOT / "artifacts/researcher_travel"
    packets = json.loads((output / "client_packets.json").read_text())
    assert packets["lee"]["snapshot"] == packets["morgan"]["snapshot"] == packets["viewer"]["snapshot"]
    assert packets["viewer"]["session"]["role"] == "viewer" and not packets["viewer"]["session"]["can_mutate"]
    config = json.loads((ROOT / "config/company_civilization.json").read_text())
    countries = {row["id"]: row for row in config["countries"]}
    for key, packet in packets.items():
        snapshot = packet["snapshot"]
        assert snapshot["save_version"] == 10 and snapshot["revision"] == len(snapshot["events"])
        company = snapshot["world"]["company_state"]
        assert company["travel"] == {} and company["country_id"] == "country-coastal"
        people, counter = {}, 0
        for index, event in enumerate(snapshot["events"]):
            assert event["event_id"] == f"evt-{index + 1:06d}"
            if not event["event_type"].startswith("travel.researcher_"): continue
            data = event["payload"]
            owner = data["researcher_id"]
            assert data["synthetic"] is True and event["actor_id"] == "human-local"
            if event["event_type"] == "travel.researcher_departed":
                assert re.fullmatch(re.escape(owner) + r":[a-f0-9]{40}", event["source_action_id"])
                command = snapshot["actions"][event["source_action_id"]]
                assert command["expected_revision"] == index and command["action_type"] == "travel.depart"
                payload = command["payload"]
                assert set(payload) == {"mode", "destination_country_id", "position"}
                origin = people.get(owner, {"country_id": "country-coastal"})["country_id"]
                if owner in people: assert people[owner]["trip"]["status"] == "ARRIVED"
                assert data["origin_country_id"] == origin and data["destination_country_id"] != origin
                assert data["destination_country_id"] == payload["destination_country_id"] == command["target_id"] == event["target_id"]
                assert data["mode"] == payload["mode"] and data["departure_time"] == event["sim_time"]
                assert data["arrival_time"] == data["departure_time"] + DURATION[data["mode"]]
                point = countries[origin]["dock" if data["mode"] == "ship" else "hub"]
                assert sum((a-b)**2 for a, b in zip(point, payload["position"], strict=True)) <= 64
                occupied = sum(row["trip"]["status"] == "IN_TRANSIT" and row["trip"]["origin_country_id"] == origin and row["trip"]["mode"] == data["mode"] for row in people.values())
                assert occupied < CAPACITY[data["mode"]]
                counter += 1
                assert data["trip_id"] == f"JOURNEY-{counter:04d}" and not event["caused_by_event_ids"]
                trip = {k: v for k, v in data.items() if k not in {"trip_id", "synthetic"}}
                trip.update(id=data["trip_id"], status="IN_TRANSIT", source_event_id=event["event_id"], arrival_event_id="")
                people[owner] = {"country_id": origin, "trip": trip}
            else:
                trip = people[owner]["trip"]
                assert trip["status"] == "IN_TRANSIT" and trip["arrival_time"] == event["sim_time"]
                assert event["source_action_id"] is None and event["caused_by_event_ids"] == [trip["source_event_id"]]
                assert data == {"researcher_id": owner, "trip_id": trip["id"], "mode": trip["mode"], "synthetic": True}
                assert event["target_id"] == trip["destination_country_id"]
                trip.update(status="ARRIVED", arrival_event_id=event["event_id"])
                people[owner]["country_id"] = trip["destination_country_id"]
        assert len(people) <= 8 and counter <= 64
        assert company["researcher_travel"] == {"schema_version": "1.0", "sequence": counter, "researchers": people}, key
    final = packets["completed"]["snapshot"]["world"]["company_state"]["researcher_travel"]["researchers"]
    assert final["researcher-lee"]["country_id"] == "country-us" and final["researcher-morgan"]["country_id"] == "country-china"
    legacy = json.loads((output / "legacy_v9_shared.json").read_text())["operator"]["snapshot"]
    assert legacy["save_version"] == 9 and "researcher_travel" not in legacy["world"]["company_state"]
    assert '"token"' not in json.dumps(packets)
    print("PASS independent researcher travel: owned action/event replay, concurrent capacity, distinct arrivals, v10 state and retained v9 shared input")


if __name__ == "__main__": validate()
