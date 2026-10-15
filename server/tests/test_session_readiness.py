"""Real endpoint recordings and local-only LAN bundle preflight; no TCP claim."""
from copy import deepcopy
import json
from pathlib import Path
import subprocess
import sys
import pytest
from scripts.lan_session import setup, client_bundle, client_preflight
from server.tests.test_milestone4 import SocketSession, run
from server.tests.test_researchers import credentials, socket_headers, shared_api, command, ROWS
from server.tests.test_durability_streaming import RegionSocket, subscription
from server.tests.test_team import TeamSocket, pose
from server.tests.test_team_chat import ChatSocket, command as chat_command
from server.worker import ROOT

OUTPUT = ROOT / "artifacts/session_readiness"


def test_four_authenticated_channels_survive_independent_chat_disconnect(tmp_path, monkeypatch):
    credentials(tmp_path, monkeypatch)
    async def scenario():
        async with shared_api(tmp_path) as (_, authority, app):
            before, tip = deepcopy(authority.state), authority.storage.commit_id
            async with SocketSession(app, headers=socket_headers()) as operator, SocketSession(app, headers=socket_headers(2)) as viewer:
                op_world, view_world = await operator.receive(), await viewer.receive()
                async with RegionSocket(app, headers=socket_headers(2)) as regions, TeamSocket(app, headers=socket_headers()) as op_presence:
                    await regions.receive(); await op_presence.receive()
                    await regions.send(subscription(["region-harbor-reach"]))
                    baseline = await regions.receive()
                    async with TeamSocket(app, headers=socket_headers(2)) as presence:
                        op_team, view_team = await op_presence.receive(), await presence.receive()
                        async with ChatSocket(app, headers=socket_headers(2)) as chat:
                            await chat.receive()
                            hub = app.state.team_chat
                            await chat.send(chat_command(hub, hub.peers["researcher-sam"], "m21-message", "SYNTHETIC_PRIVATE_CHAT_M21").model_dump())
                            view_chat = await chat.receive()
                        assert "researcher-sam" not in app.state.team_chat.peers and "researcher-sam" in app.state.team.peers
                        await viewer.send(command(authority, "snapshot", id="m21-read-only-check"))
                        world_after = await viewer.receive()
                        assert world_after["result"]["status"] == "accepted" and world_after["snapshot"] == before
                        await regions.send(subscription(["region-harbor-reach"], "resync"))
                        regional_after = await regions.receive()
                        await presence.send(pose(app.state.team, app.state.team.peers["researcher-sam"]).model_dump())
                        await op_presence.receive()
                        team_after = await presence.receive()
                        assert len(team_after["members"]) == 2 and regional_after["regions"] == baseline["regions"]
                        assert authority.state == before and authority.storage.commit_id == tip
                        record = {"transport": "ASGI in-process; no live TCP assertion", "tcp_tested": False,
                                  "operator_world": op_world, "viewer_world": view_world, "regions": baseline,
                                  "operator_presence": op_team, "viewer_presence": view_team, "chat": view_chat,
                                  "world_after_chat_disconnect": world_after, "regions_after_chat_disconnect": regional_after,
                                  "presence_after_chat_disconnect": team_after, "domain_unchanged": True,
                                  "commit_before": tip, "commit_after": authority.storage.commit_id}
                        assert not any(row["token"] in json.dumps(record) for row in ROWS)
                        OUTPUT.mkdir(exist_ok=True)
                        (OUTPUT / "channels.json").write_text(json.dumps(record, indent=2))
    run(scenario())


@pytest.fixture(scope="module")
def bundle_path(tmp_path_factory):
    config = setup(tmp_path_factory.mktemp("readiness-lan") / "host", "192.168.50.10", ["192.168.50.21"])
    return config.parent / "clients/researcher-sam.json"


def test_preflight_reports_only_validated_public_configuration_without_writes(bundle_path):
    before = {p: p.read_bytes() for p in bundle_path.parent.rglob("*") if p.is_file()}
    report = client_preflight(bundle_path)
    data = client_bundle(bundle_path)
    assert report["configuration_valid"] and report["scope"] == "local_files_only"
    assert report["live_lan_acceptance"] == "unverified" and report["researcher"]["role"] == "viewer"
    assert data["token"] not in json.dumps(report) and str(bundle_path) not in json.dumps(report)
    assert set(report) == {"schema_version", "kind", "scope", "endpoint", "researcher", "certificate_sha256", "configuration_valid", "live_lan_acceptance"}
    assert before == {p: p.read_bytes() for p in bundle_path.parent.rglob("*") if p.is_file()}
    OUTPUT.mkdir(exist_ok=True)
    (OUTPUT / "client_preflight.json").write_text(json.dumps(report, indent=2))


def test_preflight_cli_validates_but_never_claims_a_network_connection(bundle_path):
    result = subprocess.run([sys.executable, str(ROOT / "scripts/lan_session.py"), "client-check", str(bundle_path)], capture_output=True, text=True)
    assert result.returncode == 0 and not result.stderr
    report = json.loads(result.stdout)
    assert report == client_preflight(bundle_path) and report["live_lan_acceptance"] == "unverified"


@pytest.mark.parametrize("corruption", ["permissions", "url_credentials", "certificate", "credential", "profile", "extra", "missing"])
def test_preflight_cli_fails_closed_without_printing_sensitive_values(bundle_path, tmp_path, corruption):
    data = json.loads(bundle_path.read_text())
    marker = "SYNTHETIC_PRIVATE_M21_DO_NOT_ECHO"
    if corruption == "url_credentials": data["endpoint"] = data["endpoint"].replace("wss://", "wss://" + marker + "@")
    elif corruption == "certificate": data["certificate_pem"] = marker
    elif corruption == "credential": data["token"] = marker[:12]
    elif corruption == "profile": data["researcher"]["role"] = marker
    elif corruption == "extra": data["private_key"] = marker
    path = tmp_path / (marker + ".json")
    path.write_text(json.dumps(data)); path.chmod(0o644 if corruption == "permissions" else 0o600)
    if corruption == "missing": path.unlink()
    result = subprocess.run([sys.executable, str(ROOT / "scripts/lan_session.py"), "client-check", str(path)], capture_output=True, text=True)
    assert result.returncode != 0
    assert marker not in result.stdout + result.stderr and data["token"] not in result.stdout + result.stderr
    assert "Traceback" not in result.stderr
