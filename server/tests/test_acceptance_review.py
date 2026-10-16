"""Cross-runtime contract corpus for the local Godot report viewer. No sockets."""
import json
from pathlib import Path
import pytest
from scripts.lan_acceptance_report import compare, read_report

OUTPUT = Path(__file__).resolve().parents[2] / "artifacts/acceptance_review"
CORPUS = json.loads((OUTPUT / "vectors.json").read_text())


@pytest.mark.parametrize("vector", CORPUS["vectors"], ids=lambda v: v["name"])
def test_parser_contract(vector, tmp_path):
    path = tmp_path / "report.json"
    path.write_text(vector["raw"])
    if vector["accepted"]:
        read_report(path)
    else:
        with pytest.raises((ValueError, TypeError, OverflowError)):
            read_report(path)


@pytest.mark.parametrize("case", CORPUS["comparisons"], ids=lambda c: c["name"])
def test_comparison_oracle(case):
    assert compare(case["left"], case["right"]) == case["pair"]


def test_fixtures_explicitly_disclaim_network_execution():
    assert "fabricated" in CORPUS["provenance"] and "not network evidence" in CORPUS["provenance"]
    for name in ("operator", "viewer"):
        assert read_report(OUTPUT / (name + ".json"))["transport"] == "in_process_asgi"
