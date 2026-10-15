import asyncio
import importlib.util
import json
import os
from pathlib import Path
import subprocess
import shutil
import httpx
import pytest
from server.app import authorized, create_app, validate_deployment
from server.tests.test_milestone4 import SocketSession
from server.worker import ROOT

TOKEN = "synthetic-container-session-token-for-tests"

@pytest.mark.parametrize("host,mode,token,allowed", [
    ("172.20.0.1", "local", TOKEN, False),
    ("172.20.0.1", "docker", TOKEN, True),
    ("172.20.0.1", "docker", "", False),
    ("172.20.0.1", "docker", "short", False),
    ("8.8.8.8", "docker", TOKEN, False),
    ("0.0.0.0", "docker", TOKEN, False),
    ("224.0.0.1", "docker", TOKEN, False),
    ("unknown", "docker", TOKEN, False),
    ("127.0.0.1", "docker", "", False),
    ("127.0.0.1", "invalid", TOKEN, False)])
def test_container_peer_authorization(monkeypatch, host, mode, token, allowed):
    monkeypatch.setenv("AI_CIV_DEPLOYMENT", mode)
    monkeypatch.setenv("AI_CIV_BACKEND_TOKEN", token)
    assert authorized(host, {"host": "127.0.0.1:8765", "authorization": "Bearer " + token}) == allowed
    assert not authorized(host, {"host": "127.0.0.1:8765", "authorization": "Bearer incorrect"})
    assert not authorized(host, {"host": "untrusted.example", "authorization": "Bearer " + token})
    assert not authorized(host, {"host": "127.0.0.1:8765", "origin": "https://untrusted.example", "authorization": "Bearer " + token})

@pytest.mark.parametrize("mode,token", [("docker", ""), ("docker", "short"), ("unrecognized", TOKEN)])
def test_container_cannot_start_without_valid_scope(monkeypatch, mode, token):
    monkeypatch.setenv("AI_CIV_DEPLOYMENT", mode)
    monkeypatch.setenv("AI_CIV_BACKEND_TOKEN", token)
    with pytest.raises(ValueError): validate_deployment()

def test_container_bridge_http_and_websocket(monkeypatch):
    monkeypatch.setenv("AI_CIV_DEPLOYMENT", "docker")
    monkeypatch.setenv("AI_CIV_BACKEND_TOKEN", TOKEN)
    async def scenario():
        app = create_app(ticking=False)
        async with app.router.lifespan_context(app):
            transport = httpx.ASGITransport(app=app, client=("172.20.0.1", 3000))
            async with httpx.AsyncClient(transport=transport, base_url="http://127.0.0.1:8765") as client:
                assert (await client.get("/health")).status_code == 403
                headers = {"Authorization": "Bearer " + TOKEN}
                assert (await client.get("/health", headers=headers)).json()["status"] == "ready"
                assert (await client.get("/v1/worlds/district-zero/snapshot", headers=headers)).json()["snapshot"]["world"]["world_id"] == "district-zero"
            async with SocketSession(app, host="172.20.0.1", headers=[(b"host", b"127.0.0.1:8765"), (b"authorization", ("Bearer " + TOKEN).encode())]) as ws:
                packet = await ws.receive()
                assert packet["kind"] == "snapshot"
                await ws.send({"schema_version": "1.0", "kind": "snapshot", "request_id": "container-probe",
                               "authority_id": packet["authority_id"], "generation": packet["generation"], "payload": {}})
                assert (await ws.receive())["result"]["status"] == "accepted"
    asyncio.run(asyncio.wait_for(scenario(), 30))

def test_prepare_preserves_session_and_excludes_credentials(tmp_path, monkeypatch, capsys):
    spec = importlib.util.spec_from_file_location("prepare_docker", ROOT / "scripts/prepare_docker.py")
    module = importlib.util.module_from_spec(spec)
    spec.loader.exec_module(module)
    engine = tmp_path / "test-engine"
    engine.write_text("#!/bin/sh\ncase \"$1\" in --version) echo 4.7.2.stable.synthetic-test ;; esac\n")
    engine.chmod(0o755)
    monkeypatch.setattr(module, "ROOT", tmp_path)
    monkeypatch.setenv("GODOT_BIN", str(engine))
    module.prepare()
    token_file = tmp_path / "docker/.runtime/backend.token"
    token = token_file.read_text().strip()
    assert len(token) >= 32 and token_file.stat().st_mode & 0o777 == 0o600
    assert (tmp_path / "docker/.runtime/godot").read_bytes() == engine.read_bytes()
    module.prepare()
    assert token_file.read_text().strip() == token
    assert token not in capsys.readouterr().out
    ignores = (ROOT / ".dockerignore").read_text().splitlines()
    assert "**" in ignores and "!docker/.runtime/backend.token" not in ignores
    assert "server/.state/" in ignores and "server/.venv/" in ignores

@pytest.mark.skipif(shutil.which("docker") is None, reason="Optional Docker CLI is not installed")
def test_compose_manifest_has_authenticated_local_publication(monkeypatch):
    env = {**os.environ, "AI_CIV_BACKEND_TOKEN": TOKEN}
    result = subprocess.run(["docker", "compose", "-f", str(ROOT / "compose.yaml"), "config", "--format", "json"],
                            env=env, capture_output=True, text=True, check=True)
    manifest = json.loads(result.stdout)
    backend = manifest["services"]["backend"]
    assert backend["ports"][0]["host_ip"] == "127.0.0.1" and backend["ports"][0]["target"] == 8765
    assert backend["environment"]["AI_CIV_DEPLOYMENT"] == "docker"
    assert backend["environment"]["AI_CIV_BACKEND_TOKEN"] == TOKEN
    assert backend["read_only"] and backend["cap_drop"] == ["ALL"]
    assert manifest["networks"]["simulation"]["internal"]
    assert backend["healthcheck"]["test"] == ["CMD", "python", "-m", "server.docker_healthcheck"]

def test_wrapper_stops_when_daemon_metadata_is_empty(tmp_path):
    scripts = tmp_path / "scripts"
    scripts.mkdir()
    wrapper = scripts / "docker.sh"
    shutil.copyfile(ROOT / "scripts/docker.sh", wrapper)
    runtime = tmp_path / "docker/.runtime"
    runtime.mkdir(parents=True)
    (runtime / "backend.token").write_text(TOKEN + "\n")
    binaries = tmp_path / "bin"
    binaries.mkdir()
    docker = binaries / "docker"
    # Docker may return zero for a formatted info request despite daemon failure.
    docker.write_text('#!/bin/sh\nif [ "$1" = info ]; then exit 0; fi\nif [ "$1" = compose ] && [ "$2" = version ]; then exit 0; fi\nexit 9\n')
    docker.chmod(0o755)
    result = subprocess.run(["bash", str(wrapper), "check"], env={**os.environ, "PATH": str(binaries) + os.pathsep + os.environ["PATH"]},
                            capture_output=True, text=True)
    assert result.returncode == 1 and "Cannot access the Docker daemon" in result.stderr
    assert TOKEN not in result.stdout + result.stderr
