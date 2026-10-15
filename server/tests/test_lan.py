"""LAN policy/ASGI integration plus genuine TLS over memory BIOs (no TCP claim)."""
import asyncio
from copy import deepcopy
import hashlib
import json
import os
from pathlib import Path
import ssl
import subprocess
import pytest
import httpx
from starlette.datastructures import Headers
from scripts.lan_session import setup, client_bundle
from server.lan import LanPolicy, private_address, private_network
from server.app import create_app
from server.tests.test_milestone4 import WORLD, SocketSession, action, run
from server.tests.test_durability_streaming import subscription
from server.tests.test_researchers import command
from server.worker import ROOT

HOST = "192.168.50.10"
PEER = "192.168.50.21"
ENDPOINT = "https://" + HOST + ":8765"
OUTPUT = ROOT / "artifacts/lan"


@pytest.fixture(scope="module")
def material(tmp_path_factory):
    directory = tmp_path_factory.mktemp("lan") / "host"
    config = setup(directory, HOST, [PEER])
    return config, LanPolicy(config)


@pytest.mark.parametrize("value", ["0.0.0.0", "127.0.0.1", "169.254.1.1", "8.8.8.8", "100.64.0.1", "192.0.2.1", "224.0.0.1", "::1", "localhost", "192.168.050.10"])
def test_private_address_rejects_implicit_or_external_hosts(value):
    with pytest.raises(ValueError): private_address(value)


@pytest.mark.parametrize("value", ["0.0.0.0/0", "10.0.0.0/8", "192.168.0.0/16", "192.168.50.1/24", "8.8.8.0/24", "127.0.0.1/32"])
def test_allowlist_requires_explicit_narrow_private_network(value):
    with pytest.raises(ValueError): private_network(value)


def test_setup_preserves_material_and_individual_bundles(material, capsys):
    config, policy = material
    original = {path: path.read_bytes() for path in config.parent.rglob("*") if path.is_file()}
    assert setup(config.parent, HOST, [PEER]) == config
    assert all(path.read_bytes() == data for path, data in original.items())
    with pytest.raises(ValueError, match="differs"): setup(config.parent, HOST, ["192.168.50.22"])
    all_tokens = json.loads(policy.researchers_file.read_text())["researchers"]
    for path in (config.parent / "clients").glob("*.json"):
        data = client_bundle(path)
        assert path.stat().st_mode & 0o077 == 0
        assert data["endpoint"] == policy.url and data["certificate_sha256"] == policy.fingerprint
        assert "PRIVATE KEY" not in path.read_text() and len([r for r in all_tokens if r["token"] in path.read_text()]) == 1
    captured = capsys.readouterr()
    assert not any(row["token"] in captured.out + captured.err for row in all_tokens)


@pytest.mark.parametrize("corruption", ["public_host", "port", "extra", "peers", "permissions", "certificate", "key", "researchers"])
def test_host_configuration_fails_closed(material, tmp_path, corruption):
    config, _ = material
    data = json.loads(config.read_text())
    if corruption == "public_host": data["listen_address"] = "8.8.8.8"
    if corruption == "port": data["port"] = True
    if corruption == "extra": data["trust_forwarded"] = True
    if corruption == "peers": data["allowed_peers"] = ["0.0.0.0/0"]
    if corruption == "certificate": data["listen_address"] = "192.168.50.11"
    if corruption in {"key", "researchers"}: data["private_key" if corruption == "key" else "researchers_file"] = str(tmp_path / "missing")
    path = tmp_path / "host.json"
    path.write_text(json.dumps(data)); path.chmod(0o644 if corruption == "permissions" else 0o600)
    with pytest.raises((ValueError, OSError)): LanPolicy(path)


@pytest.mark.parametrize("peer,host,origin,scheme,allowed", [
    (PEER, HOST + ":8765", None, "wss", True),
    (HOST, HOST + ":8765", ENDPOINT, "https", True),
    ("192.168.50.22", HOST + ":8765", None, "wss", False),
    ("8.8.8.8", HOST + ":8765", None, "wss", False),
    (PEER, "public.example:8765", None, "wss", False),
    (PEER, HOST, None, "https", False),
    (PEER, HOST + ":8765", "https://public.example", "wss", False),
    (PEER, HOST + ":8765", ENDPOINT + "/path", "wss", False),
    (PEER, HOST + ":8765", "null", "wss", False),
    (PEER, HOST + ":8765", None, "ws", False),
    (PEER, HOST + ":8765", None, "http", False),
])
def test_transport_peer_host_and_origin_policy(material, peer, host, origin, scheme, allowed):
    _, policy = material
    headers = {"host": host, "x-forwarded-for": PEER, "x-forwarded-proto": "https"}
    if origin is not None: headers["origin"] = origin
    assert policy.allows(peer, Headers(headers), scheme) is allowed


def test_duplicate_security_headers_refused(material):
    _, policy = material
    for name in (b"host", b"origin", b"authorization"):
        headers = [(b"host", policy.host.encode())]
        if name != b"host": headers.append((name, b"same"))
        headers.append((name, b"same"))
        assert not policy.allows(PEER, Headers(raw=headers), "wss")


@pytest.mark.parametrize("corruption", ["fingerprint", "endpoint", "token", "profile", "permissions"])
def test_client_bundle_refuses_corruption(material, tmp_path, corruption):
    config, _ = material
    data = json.loads((config.parent / "clients/researcher-sam.json").read_text())
    if corruption == "fingerprint": data["certificate_sha256"] = "0" * 64
    if corruption == "endpoint": data["endpoint"] = data["endpoint"].replace("wss://", "ws://")
    if corruption == "token": data["token"] = "short"
    if corruption == "profile": data["researcher"]["can_mutate"] = True
    path = tmp_path / "client.json"
    path.write_text(json.dumps(data)); path.chmod(0o644 if corruption == "permissions" else 0o600)
    with pytest.raises(ValueError): client_bundle(path)


def tls_exchange(policy, hostname=HOST, trusted=True):
    server_context = ssl.SSLContext(ssl.PROTOCOL_TLS_SERVER)
    server_context.load_cert_chain(policy.certificate, policy.private_key)
    client_context = ssl.create_default_context(cafile=str(policy.certificate) if trusted else None)
    client_in, client_out, server_in, server_out = [ssl.MemoryBIO() for _ in range(4)]
    client = client_context.wrap_bio(client_in, client_out, server_hostname=hostname)
    server = server_context.wrap_bio(server_in, server_out, server_side=True)
    done = [False, False]
    for _ in range(30):
        for index, stream in enumerate((client, server)):
            try: stream.do_handshake(); done[index] = True
            except ssl.SSLWantReadError: pass
        server_in.write(client_out.read()); client_in.write(server_out.read())
        if all(done): break
    assert all(done)
    payload = b"synthetic credential over TLS"
    client.write(payload)
    ciphertext = client_out.read()
    assert payload not in ciphertext
    server_in.write(ciphertext)
    assert server.read() == payload
    return {"transport": "ssl.MemoryBIO", "tls_version": client.version(), "cipher": client.cipher()[0], "encrypted_payload": True}


def test_real_tls_encryption_and_certificate_verification(material):
    _, policy = material
    record = tls_exchange(policy)
    for arguments in ({"hostname": "192.168.50.11"}, {"trusted": False}):
        with pytest.raises(ssl.SSLCertVerificationError): tls_exchange(policy, **arguments)
    OUTPUT.mkdir(exist_ok=True)
    (OUTPUT / "tls.json").write_text(json.dumps({**record, "wrong_host_refused": True, "untrusted_certificate_refused": True, "tcp_tested": False}, indent=2))
    (OUTPUT / "fixture.crt").write_bytes(policy.certificate.read_bytes())
    (OUTPUT / "certificate_sha256.txt").write_text(policy.fingerprint)


class LanSocket(SocketSession):
    def __init__(self, app, path=WORLD + "/stream", peer=PEER, scheme="wss", headers=None):
        super().__init__(app, host=peer, headers=headers)
        self.path, self.scheme = path, scheme

    async def start(self):
        scope = {"type": "websocket", "asgi": {"version": "3.0"}, "scheme": self.scheme,
                 "path": self.path, "raw_path": self.path.encode(), "query_string": b"", "headers": self.headers,
                 "client": (self.host, 3000), "server": (HOST, 8765), "subprotocols": [], "root_path": ""}
        self.task = asyncio.create_task(self.app(scope, self.incoming.get, self.outgoing.put))
        await self.incoming.put({"type": "websocket.connect"})
        return await asyncio.wait_for(self.outgoing.get(), 5)

    async def __aenter__(self):
        assert (await self.start())["type"] == "websocket.accept"
        return self


def test_two_lan_identities_all_streams_and_refused_boundaries(material, tmp_path, monkeypatch):
    config, policy = material
    monkeypatch.setenv("AI_CIV_DEPLOYMENT", "lan")
    monkeypatch.setenv("AI_CIV_LAN_CONFIG", str(config))
    monkeypatch.setenv("AI_CIV_RESEARCHERS_FILE", str(policy.researchers_file))
    bundles = [client_bundle(config.parent / ("clients/researcher-" + name + ".json")) for name in ("lee", "sam")]
    def ws_headers(index=0):
        return [(b"host", policy.host.encode()), (b"authorization", ("Bearer " + bundles[index]["token"]).encode())]
    async def scenario():
        app = create_app(ticking=False, storage_path=tmp_path / "world.sqlite3")
        async with app.router.lifespan_context(app):
            authority = app.state.authority
            async with httpx.AsyncClient(transport=httpx.ASGITransport(app=app, client=(PEER, 3000)), base_url=ENDPOINT) as client:
                auth = {"Authorization": "Bearer " + bundles[1]["token"]}
                status = await client.get("/v1/network/status", headers=auth)
                assert status.status_code == 200 and status.json() == policy.public()
                assert (await client.get("/health")).status_code == 403
                for change in ({"Host": "wrong.example"}, {"Origin": "https://wrong.example"}, {"Authorization": "Bearer wrong"}):
                    assert (await client.get("/health", headers={**auth, **change})).status_code == 403
                assert (await client.get("http://" + policy.host + "/health", headers={**auth, "X-Forwarded-Proto": "https"})).status_code == 403
                assert (await client.post(WORLD + "/reset", headers=auth, json={})).status_code == 403
            # Every channel checks actual scheme and peer; forwarded headers cannot confer either.
            for path in (WORLD + "/stream", "/v1/regions/stream", "/v1/team/stream"):
                for changes in ({"scheme": "ws"}, {"peer": "192.168.50.22"}, {"headers": [(b"host", b"wrong.example")]}, {"headers": [(b"host", policy.host.encode())]}):
                    params = {"headers": ws_headers() + [(b"x-forwarded-for", PEER.encode()), (b"x-forwarded-proto", b"https")], **changes}
                    rejected = LanSocket(app, path, **params)
                    assert (await rejected.start()) == {"type": "websocket.close", "code": 1008, "reason": ""}
                    await rejected.task
            async with LanSocket(app, headers=ws_headers()) as operator, LanSocket(app, headers=ws_headers(1)) as viewer:
                initial_operator, initial_viewer = await operator.receive(), await viewer.receive()
                assert initial_operator["snapshot"] == initial_viewer["snapshot"]
                async with LanSocket(app, "/v1/regions/stream", headers=ws_headers(1)) as regions:
                    assert (await regions.receive())["kind"] == "regions_ready"
                    await regions.send(subscription(["region-harbor-reach"]))
                    regional = await regions.receive()
                    assert regional["kind"] == "regions_baseline"
                async with LanSocket(app, "/v1/team/stream", headers=ws_headers()) as team_operator:
                    await team_operator.receive()
                    async with LanSocket(app, "/v1/team/stream", headers=ws_headers(1)) as team_viewer:
                        left, right = await team_operator.receive(), await team_viewer.receive()
                        assert left["members"] == right["members"] and len(left["members"]) == 2
                        before = deepcopy(authority.state)
                        await viewer.send(command(authority, "reset", id="viewer-lan-denied"))
                        denial = await viewer.receive()
                        assert denial["result"]["reason_code"] == "researcher_read_only" and authority.state == before
                        await operator.send(command(authority, "action", action(authority.state, "lan-talk"), id="lan-command"))
                        operator_commit = await operator.receive()
                        assert (await operator.receive())["result"]["status"] == "accepted"
                        viewer_commit = await viewer.receive()
                        assert operator_commit["snapshot"] == viewer_commit["snapshot"] and operator_commit["snapshot"]["revision"] > before["revision"]
                    departed = await team_operator.receive()
                    assert len(departed["members"]) == 1
                async with LanSocket(app, headers=ws_headers(1)) as reconnected:
                    assert (await reconnected.receive())["snapshot"] == authority.state
                record = {"transport": "ASGI in-process; TLS tested separately", "network": policy.public(),
                          "operator": operator_commit, "viewer": viewer_commit, "operator_team": left, "viewer_team": right,
                          "viewer_denied": denial, "departed": departed, "regional_kind": regional["kind"], "tcp_tested": False}
                encoded = json.dumps(record, indent=2)
                assert not any(bundle["token"] in encoded for bundle in bundles)
                (OUTPUT / "two_clients.json").write_text(encoded)
    run(scenario())


def test_launcher_dispatches_advertised_shared_team_and_lan_commands(tmp_path):
    fake = tmp_path / "fake"
    fake.mkdir()
    executable = fake / "godot"
    executable.write_text("#!/bin/sh\nprintf '%s\\n' \"$@\"\n")
    executable.chmod(0o700)
    python = fake / "python3"
    python.write_text(executable.read_text()); python.chmod(0o700)
    environment = dict(os.environ, GODOT_BIN=str(executable), PATH=str(fake) + ":" + os.environ["PATH"])
    routes = {"shared-setup": "setup", "backend-shared": "backend", "remote-shared": "researcher-sam",
              "test-team": "TeamTests.tscn", "test-team-scenes": "TeamSceneTests.tscn", "preview-team": "TeamPreview.tscn",
              "test-team-chat": "TeamChatTests.tscn", "test-team-chat-scenes": "TeamChatSceneTests.tscn", "preview-team-chat": "TeamChatPreview.tscn",
              "test-session-readiness": "SessionReadinessTests.tscn", "test-session-readiness-scenes": "SessionReadinessSceneTests.tscn",
              "preview-session-readiness": "SessionReadinessPreview.tscn", "lan-client-check": "client-check",
              "test-researchers": "ResearcherTests.tscn", "test-researcher-scenes": "ResearcherSceneTests.tscn", "preview-researchers": "ResearcherPreview.tscn",
              "lan-setup": "setup", "lan-check": "check", "backend-lan": "host", "remote-lan": "client", "test-lan": "LanTests.tscn", "preview-lan": "LanPreview.tscn"}
    for name, expected in routes.items():
        arguments = ["bash", str(ROOT / "scripts/launch.sh"), name]
        if name in {"remote-lan", "lan-client-check"}: arguments.append("individual.json")
        result = subprocess.run(arguments, env=environment, capture_output=True, text=True)
        assert result.returncode == 0 and expected in result.stdout, (name, result.stderr)
    assert "!config/team_multiplayer.json" in (ROOT / ".dockerignore").read_text()


def test_client_launch_uses_only_selected_private_environment(material, monkeypatch, capsys):
    from scripts import lan_session
    config, _ = material
    path = config.parent / "clients/researcher-sam.json"
    bundle = client_bundle(path)
    monkeypatch.setattr("sys.argv", ["lan_session.py", "client", str(path)])
    class Launched(Exception): pass
    def capture(executable, argv, environment):
        assert executable == "/bin/bash" and argv[-1] == "remote"
        assert bundle["token"] not in " ".join(argv)
        assert environment["AI_CIV_BACKEND_TOKEN"] == bundle["token"]
        assert environment["AI_CIV_BACKEND_CA_SHA256"] == bundle["certificate_sha256"]
        assert "AI_CIV_RESEARCHERS_FILE" not in environment
        assert hashlib.sha256(Path(environment["AI_CIV_BACKEND_CA_CERT"]).read_bytes()).hexdigest() == bundle["certificate_sha256"]
        raise Launched
    monkeypatch.setattr(os, "execve", capture)
    with pytest.raises(Launched): lan_session.main()
    assert bundle["token"] not in capsys.readouterr().out


def test_native_host_uses_single_authority_exact_bind_tls_and_no_proxy_trust(material, monkeypatch):
    from server import lan_entrypoint
    config, policy = material
    monkeypatch.setenv("AI_CIV_LAN_CONFIG", str(config))
    monkeypatch.setenv("AI_CIV_DEPLOYMENT", "local")
    def capture(application, **options):
        assert application == "server.app:app" and options["host"] == HOST and options["port"] == 8765
        assert options["workers"] == 1 and not options["proxy_headers"]
        assert options["ssl_certfile"] == str(policy.certificate) and options["ssl_keyfile"] == str(policy.private_key)
        assert os.environ["AI_CIV_DEPLOYMENT"] == "lan" and os.environ["AI_CIV_RESEARCHERS_FILE"] == str(policy.researchers_file)
    # Ensure monkeypatch restores both variables modified by the entrypoint.
    monkeypatch.setenv("AI_CIV_RESEARCHERS_FILE", "unused")
    monkeypatch.setattr(lan_entrypoint.uvicorn, "run", capture)
    lan_entrypoint.main()
