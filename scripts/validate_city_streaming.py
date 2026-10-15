"""Validate actual geometry residency, reconstruction stability and graphical acceptance."""
import json
from pathlib import Path

ROOT = Path(__file__).resolve().parents[1]

def validate_geometry(stats, selected, enabled):
    assert stats["prepared"] and not stats["preparing"] and stats["enabled"] is enabled
    assert not stats["failed_regions"] and stats["pending_loads"] == 0
    assert set(stats["loaded_regions"]) <= selected and set(stats["loaded_regions"]) == set(stats["wanted_regions"])
    assert stats["released_source_meshes"] > 10000 and stats["cache_bytes"] > 0
    assert 0 < stats["resident_detail_nodes"] <= stats["total_detail_nodes"]
    if enabled:
        assert 1 <= len(stats["loaded_regions"]) <= 6
        assert stats["resident_detail_nodes"] < stats["total_detail_nodes"]
    else:
        assert len(stats["loaded_regions"]) == 12 and stats["resident_detail_nodes"] == stats["total_detail_nodes"]

def validate():
    artifacts = ROOT / "artifacts/city_streaming"
    configuration = json.loads((ROOT / "config/city_streaming.json").read_text())
    assert configuration == json.loads((ROOT / "game/data/city_streaming.json").read_text())
    assert configuration["presentation_only"] and configuration["preserve_collision_and_identity"]
    assert configuration["max_pending_loads"] == 2 and configuration["max_detail_regions"] == 6
    assert configuration["camera_load_distance"] < configuration["camera_unload_distance"]
    assert configuration["player_load_distance"] < configuration["player_unload_distance"]
    selected = {row["id"] for row in json.loads((ROOT / "config/regional_simulation.json").read_text())["regions"]}
    benchmark = json.loads((artifacts / "benchmark.json").read_text())
    assert benchmark["environment"] == "headless" and benchmark["authoritative_state_unchanged"]
    assert benchmark["round_trip_cycles"] == 12
    validate_geometry(benchmark["resident"]["geometry"], selected, False)
    for key in ("nearby", "warmed", "after_twelve_round_trips"):
        validate_geometry(benchmark[key]["geometry"], selected, True)
    assert benchmark["nearby"]["static_memory_bytes"] < benchmark["resident"]["static_memory_bytes"]
    assert benchmark["after_twelve_round_trips"]["static_memory_bytes"] - benchmark["warmed"]["static_memory_bytes"] < 1048576
    assert benchmark["after_twelve_round_trips"]["geometry"]["loads"] > benchmark["warmed"]["geometry"]["loads"]
    resident = json.loads((artifacts / "resident_graphics.json").read_text())
    streamed = json.loads((artifacts / "streamed_graphics.json").read_text())
    assert resident["resolution"] == streamed["resolution"] == [1280, 800]
    assert resident["renderer"] == streamed["renderer"] == "gl_compatibility"
    for before, after in zip(resident["samples"], streamed["samples"]):
        assert before["view"] == after["view"] and after["fps"] >= 30 and after["sample_seconds"] >= 3.5
        validate_geometry(before["geometry"], selected, False)
        validate_geometry(after["geometry"], selected, True)
        assert after["static_memory_bytes"] < before["static_memory_bytes"]
        assert after["render_memory_bytes"] < before["render_memory_bytes"]
        assert (artifacts / ("streamed_" + after["view"] + ".png")).is_file()
    print("PASS city streaming: bounded residency, twelve stable reload round trips, unchanged authority, three actual graphical views")

if __name__ == "__main__":
    validate()
