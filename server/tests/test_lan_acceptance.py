"""Acceptance runner against actual ASGI endpoints; no test may relabel this as TCP."""
import asyncio
from contextlib import asynccontextmanager
from copy import deepcopy
import json
from pathlib import Path
import ssl
import subprocess
import sys
from types import SimpleNamespace
import uuid
import httpx
import pytest
from websockets.exceptions import InvalidStatus
from websockets.http11 import Response
from websockets.datastructures import Headers
from scripts.lan_session import setup, client_bundle
from scripts.lan_acceptance import create_report, run_participant, packet_scope, Participant, MAX_FRAMES
from scripts.lan_acceptance_report import CHECKS, digest, seal, validate, compare, read_report, write_report, summary
from scripts.lan_acceptance_transport import NetworkTransport, NoRedirect, ProbeFailure, failure_code, websocket_refused, MAX_PACKET_BYTES
from server.app import create_app
from server.lan import LanPolicy
from server.tests.test_lan import LanSocket
from server.tests.test_milestone4 import run
from server.worker import ROOT

OUTPUT = ROOT / "artifacts/lan_acceptance"
RUN_ID = "a22c" * 8


def check(report, id):
    return next(row for row in report["checks"] if row["id"] == id)


class ASGIConnection:
    def __init__(self, socket): self.socket = socket
    async def send(self, raw): await self.socket.incoming.put({"type": "websocket.receive", "text": raw})
    async def recv(self):
        packet = await self.socket.outgoing.get()
        if packet["type"] != "websocket.send": raise ProbeFailure("network_unavailable")
        return packet.get("text")


class ASGITransport(NetworkTransport):
    provenance = "in_process_asgi"
    def __init__(self, app, bundle, peer):
        super().__init__(bundle)
        self.app, self.peer = app, peer

    @asynccontextmanager
    async def open(self, channel, *, auth=True, bad_origin=False, trusted=True):
        from scripts.lan_acceptance_transport import PATHS
        if not trusted: raise ProbeFailure("invalid_packet")
        headers = [(b"host", self.target.netloc.encode())]
        if auth: headers.append((b"authorization", ("Bearer " + self.bundle["token"]).encode()))
        if bad_origin: headers.append((b"origin", b"https://wrong.invalid"))
        socket = LanSocket(self.app, PATHS[channel], peer=self.peer, headers=headers)
        event = await socket.start()
        if event["type"] != "websocket.accept":
            await socket.task
            assert event["code"] == 1008
            raise InvalidStatus(Response(403, "Forbidden", Headers(), b""))
        try: yield ASGIConnection(socket)
        finally: await socket.__aexit__()

    async def http_status(self, probe):
        async with httpx.AsyncClient(transport=httpx.ASGITransport(app=self.app, client=(self.peer, 3000)), base_url=self.origin) as client:
            response = await client.get("/v1/session", headers=self.http_headers(probe))
            return response.status_code


@pytest.fixture(scope="module")
def material(tmp_path_factory):
    config = setup(tmp_path_factory.mktemp("acceptance-host") / "host", "192.168.50.10", ["192.168.50.21"])
    return config, LanPolicy(config), [client_bundle(config.parent / ("clients/researcher-" + id + ".json")) for id in ("lee", "sam")]


@pytest.fixture(scope="module")
def recorded_pair(material, tmp_path_factory):
    config, policy, bundles = material
    directory = tmp_path_factory.mktemp("acceptance-world")
    async def scenario():
        with pytest.MonkeyPatch.context() as patch:
            patch.setenv("AI_CIV_DEPLOYMENT", "lan")
            patch.setenv("AI_CIV_LAN_CONFIG", str(config))
            patch.setenv("AI_CIV_RESEARCHERS_FILE", str(policy.researchers_file))
            app = create_app(ticking=False, storage_path=directory / "world.sqlite3")
            async with app.router.lifespan_context(app):
                authority = app.state.authority
                before, tip = deepcopy(authority.state), authority.storage.commit_id
                reports = [create_report(bundle, RUN_ID, "machine-" + str(i), bundles[1-i]["researcher"]["researcher_id"]) for i, bundle in enumerate(bundles)]
                results = await asyncio.gather(*[run_participant(bundle, report, ASGITransport(app, bundle, peer), seconds=0.4)
                    for bundle, report, peer in zip(bundles, reports, ("192.168.50.10", "192.168.50.21"))])
                assert authority.state == before and authority.storage.commit_id == tip and not authority.storage.audit_page()["receipts"]
                assert not app.state.team.peers and not app.state.team_chat.peers and not authority.listeners and not authority.region_listeners
                OUTPUT.mkdir(exist_ok=True)
                for name, value in zip(("operator.json", "viewer.json"), results): (OUTPUT / name).write_text(json.dumps(value, indent=2))
                (OUTPUT / "pair.json").write_text(json.dumps(compare(*results), indent=2))
                (OUTPUT / "domain_isolation.json").write_text(json.dumps({"transport": "in_process_asgi", "world_digest_before": digest(before),
                    "world_digest_after": digest(authority.state), "commit_before": tip, "commit_after": authority.storage.commit_id,
                    "receipt_count": 0, "live_tcp_tested": False}, indent=2))
                assert not any(bundle["token"] in json.dumps(results) or bundle["certificate_pem"] in json.dumps(results) for bundle in bundles)
                return results
    return run(scenario())


def test_actual_two_client_four_channel_runner_and_reconnect(recorded_pair):
    operator, viewer = recorded_pair
    for report in recorded_pair:
        assert report["transport"] == "in_process_asgi" and report["outcome"] == "incomplete"
        assert len(report["scopes"]) == len(report["reconnect_scopes"]) == 4
        for id in ("world", "regions", "presence", "chat", "scope_consistency", "peer_presence", "own_chat_marker", "peer_chat_marker", "run_budget"):
            assert check(report, id)["status"] == "passed", (id, report)
        assert all(check(report, "reconnect_" + c)["status"] == "passed" for c in ("world", "regions", "presence", "chat"))
        assert report["source_ip"] == report["tls_version"] == ""
        assert check(report, "trusted_tls")["status"] == check(report, "untrusted_certificate")["status"] == "not_run"
    assert operator["peer_report_id"] == viewer["report_id"] and viewer["peer_report_id"] == operator["report_id"]
    assert check(viewer, "viewer_mutation_refused")["status"] == "passed"
    assert check(operator, "viewer_mutation_refused")["reason"] == "operator_not_probed"


@pytest.mark.parametrize("id", ["http_missing_credential", "http_bad_credential", "http_wrong_host", "http_wrong_origin",
    "ws_missing_world", "ws_missing_regions", "ws_missing_presence", "ws_missing_chat", "ws_wrong_origin"])
def test_actual_http_and_websocket_refusal_results(recorded_pair, id):
    assert all(check(report, id)["status"] == "passed" for report in recorded_pair)


def test_pair_reports_consistency_without_claiming_physical_or_live_acceptance(recorded_pair):
    paired = compare(*recorded_pair)
    for id in ("same_run_scope", "distinct_roles", "reciprocal_observations", "reconnect_scopes", "same_revision_snapshot"):
        assert check(paired, id)["status"] == "passed"
    assert paired["outcome"] == "incomplete" and check(paired, "real_network_both")["status"] == "not_run"
    assert check(paired, "physical_two_machines")["status"] == check(paired, "unlisted_peer")["status"] == "not_run"


@pytest.mark.parametrize("corruption", ["extra", "credential", "scope", "check_extra", "duplicate_check", "missing_check", "reason", "status",
    "outcome", "physical", "unlisted", "tls_claim", "source_claim", "peer_nonce", "checksum", "cursor_bool", "duplicate_scope"])
def test_corrupt_or_misleading_reports_are_refused(recorded_pair, corruption):
    value = deepcopy(recorded_pair[1])
    if corruption == "extra": value["private_path"] = "SYNTHETIC_PRIVATE_PATH"
    elif corruption == "credential": value["researcher"]["token"] = "SYNTHETIC_PRIVATE_TOKEN"
    elif corruption == "scope": value["scopes"][0]["source_event"] = "untrusted"
    elif corruption == "check_extra": value["checks"][0]["raw_error"] = "SYNTHETIC_PRIVATE_ERROR"
    elif corruption == "duplicate_check": value["checks"][-1] = value["checks"][0]
    elif corruption == "missing_check": value["checks"].pop()
    elif corruption == "reason": value["checks"][0]["reason"] = "raw server error"
    elif corruption == "status": value["checks"][0]["status"] = "verified"
    elif corruption == "outcome": value["outcome"] = "passed"
    elif corruption in {"physical", "unlisted"}: check(value, "physical_two_machines" if corruption == "physical" else "unlisted_peer").update(status="passed", reason="")
    elif corruption == "tls_claim": value["tls_version"] = "TLSv1.3"
    elif corruption == "source_claim": value["source_ip"] = "192.168.50.21"
    elif corruption == "peer_nonce": value["peer_report_id"] = ""
    elif corruption == "checksum": value["checksum"] = "0" * 64
    elif corruption == "cursor_bool": value["scopes"][0]["cursor"] = True
    else: value["scopes"][1] = value["scopes"][0]
    if corruption not in {"checksum", "outcome"}: value["checksum"] = digest({k:v for k,v in value.items() if k != "checksum"})
    with pytest.raises(ValueError): validate(value)


@pytest.mark.parametrize("endpoint", ["wss://8.8.8.8:8765/v1/worlds/district-zero/stream", "ws://192.168.50.10:8765/v1/worlds/district-zero/stream",
    "wss://user@192.168.50.10:8765/v1/worlds/district-zero/stream", "wss://192.168.50.10:8765/v1/worlds/district-zero/stream?token=secret",
    "wss://localhost:8765/v1/worlds/district-zero/stream", "wss://192.168.050.10:8765/v1/worlds/district-zero/stream"])
def test_report_and_transport_reject_ambiguous_or_external_targets(material, endpoint):
    bundle = deepcopy(material[2][0]); bundle["endpoint"] = endpoint
    with pytest.raises(ValueError): create_report(bundle, RUN_ID, "machine", "researcher-sam")
    with pytest.raises(ValueError): NetworkTransport(bundle)


@pytest.mark.parametrize("change", ["run_id", "endpoint", "certificate", "identity", "peer_nonce", "failed_refusal", "generation", "snapshot"])
def test_pair_mismatches_cannot_be_promoted_to_success(recorded_pair, change):
    left, right = deepcopy(recorded_pair)
    if change == "run_id": right["run_id"] = uuid.uuid4().hex
    elif change == "endpoint": right["endpoint"] = right["endpoint"].replace(".10:", ".11:")
    elif change == "certificate": right["certificate_sha256"] = "0" * 64
    elif change == "identity": right["researcher"]["role"] = "operator"
    elif change == "peer_nonce": right["peer_report_id"] = uuid.uuid4().hex
    elif change == "failed_refusal": check(right, "ws_missing_chat").update(status="failed", reason="refusal_not_observed")
    elif change == "generation":
        for scope in right["scopes"] + right["reconnect_scopes"]: scope["generation"] += 1
    elif change == "snapshot": right["scopes"][0]["snapshot_digest"] = "0" * 64
    assert compare(left, seal(right))["outcome"] == "failed"


def test_report_storage_checksum_duplicate_keys_and_no_overwrite(recorded_pair, tmp_path):
    path = tmp_path / "report.json"
    write_report(path, recorded_pair[0])
    assert read_report(path) == recorded_pair[0] and path.stat().st_mode & 0o077 == 0
    before = path.read_bytes()
    with pytest.raises(FileExistsError): write_report(path, recorded_pair[1])
    assert path.read_bytes() == before
    for raw in (b" " * 32769, b'{"kind":"lan_acceptance_client","kind":"lan_acceptance_pair"}', b'[]'):
        path.write_bytes(raw)
        with pytest.raises(ValueError): read_report(path)


def test_cli_preflight_and_show_are_local_and_do_not_disclose_private_inputs(material, tmp_path):
    bundle_path = material[0].parent / "clients/researcher-sam.json"
    output = tmp_path / "preflight.json"
    args = [sys.executable, str(ROOT / "scripts/lan_acceptance.py"), "preflight", str(bundle_path), "--run-id", RUN_ID,
            "--node", "machine-b", "--peer-id", "researcher-lee", "--output", str(output)]
    result = subprocess.run(args, capture_output=True, text=True)
    assert result.returncode == 0 and not result.stderr
    report = read_report(output)
    assert report["transport"] == "local_files_only" and check(report, "world")["status"] == "not_run"
    assert material[2][1]["token"] not in result.stdout and str(bundle_path) not in result.stdout
    shown = subprocess.run([sys.executable, str(ROOT / "scripts/lan_acceptance.py"), "show", str(output)], capture_output=True, text=True)
    assert shown.returncode == 0 and "local_files_only" in shown.stdout
    before = output.read_bytes()
    assert subprocess.run(args, capture_output=True).returncode != 0 and output.read_bytes() == before
    (OUTPUT / "preflight.json").write_text(json.dumps(report, indent=2))


def test_redirects_and_connection_errors_never_count_as_refusal(material):
    redirect = InvalidStatus(Response(302, "Found", Headers({"Location": "https://public.invalid/secret"}), b""))
    connection = NoRedirect(material[2][0]["endpoint"])
    assert isinstance(connection.process_redirect(redirect), ProbeFailure)
    assert failure_code(connection.process_redirect(redirect)) == "redirect_refused"
    for error in (TimeoutError(), OSError("SYNTHETIC_PRIVATE_ERROR"), ssl.SSLCertVerificationError(1, "SYNTHETIC_PRIVATE_CERT"), redirect):
        assert not websocket_refused(error) and "SYNTHETIC_PRIVATE" not in failure_code(error)
    assert websocket_refused(InvalidStatus(Response(403, "Forbidden", Headers(), b"")))


def test_bounded_frames_binary_packets_and_oversized_inputs(material):
    bundle = material[2][0]
    report = create_report(bundle, RUN_ID, "host", "researcher-sam")
    async def scenario():
        runner = Participant(bundle, report, SimpleNamespace())
        class Connection:
            raw = "{}"
            async def recv(self): return self.raw
        connection = Connection()
        for raw in (b"{}", "x" * (MAX_PACKET_BYTES + 1), "{bad json"):
            connection.raw = raw
            with pytest.raises(ProbeFailure): await runner.receive(connection)
        connection.raw = "{}"; runner.frames = MAX_FRAMES
        with pytest.raises(ProbeFailure, match="frame_limit"): await runner.receive(connection)
    run(scenario())


def test_deadline_cancels_waiting_work_and_preserves_unexecuted_checks(material):
    bundle = material[2][0]
    report = create_report(bundle, RUN_ID, "host", "researcher-sam")
    class Hanging:
        provenance = "synthetic"
        closed = False
        @asynccontextmanager
        async def open(self, channel):
            try:
                await asyncio.sleep(10)
                yield None
            finally: self.closed = True
    async def scenario():
        transport = Hanging()
        result = await run_participant(bundle, report, transport, seconds=0.1, budget=0.05)
        assert transport.closed and check(result, "run_budget")["reason"] == "deadline"
        assert check(result, "regions")["status"] == "not_run" and check(result, "physical_two_machines")["status"] == "not_run"
    run(scenario())


@pytest.mark.parametrize("case", ["world_identity", "chat_generation", "presence_digest", "regions_scope", "world_nan", "marker_receipt"])
def test_actual_endpoint_corruption_fails_closed_without_mutation_or_disclosure(material, tmp_path, monkeypatch, case):
    config, policy, bundles = material
    monkeypatch.setenv("AI_CIV_DEPLOYMENT", "lan")
    monkeypatch.setenv("AI_CIV_LAN_CONFIG", str(config))
    monkeypatch.setenv("AI_CIV_RESEARCHERS_FILE", str(policy.researchers_file))
    class Tampered(ASGITransport):
        @asynccontextmanager
        async def open(self, channel, **options):
            async with super().open(channel, **options) as connection:
                class Altered:
                    async def send(self, raw): await connection.send(raw)
                    async def recv(self):
                        raw = await connection.recv()
                        packet = json.loads(raw)
                        if case == "marker_receipt" and channel == "chat" and packet.get("result", {}).get("status") == "accepted":
                            packet["result"].update(status="rejected", reason_code="chat_rate_limited", message_sequence=0)
                        if case == "world_identity" and channel == "world": packet["session"]["researcher_id"] = "researcher-SYNTHETIC_PRIVATE"
                        if case == "world_nan" and channel == "world": packet["snapshot"]["SYNTHETIC_PRIVATE"] = float("nan")
                        if case == "chat_generation" and channel == "chat": packet["generation"] += 1
                        if case == "presence_digest" and channel == "presence": packet["configuration_digest"] = "SYNTHETIC_PRIVATE"
                        if case == "regions_scope" and channel == "regions" and packet["kind"] == "regions_baseline": packet["region_ids"] = ["SYNTHETIC_PRIVATE"]
                        return json.dumps(packet)
                yield Altered()
    async def scenario():
        app = create_app(ticking=False, storage_path=tmp_path / "world.sqlite3")
        async with app.router.lifespan_context(app):
            before = deepcopy(app.state.authority.state); tip = app.state.authority.storage.commit_id
            result = await run_participant(bundles[1], create_report(bundles[1], RUN_ID, "client", "researcher-lee"), Tampered(app, bundles[1], "192.168.50.21"), seconds=0.05)
            assert result["outcome"] == "failed" and "SYNTHETIC_PRIVATE" not in json.dumps(result)
            if case == "marker_receipt": assert check(result, "own_chat_marker")["reason"] == "marker_rejected"
            assert app.state.authority.state == before and app.state.authority.storage.commit_id == tip
            assert not app.state.team.peers and not app.state.team_chat.peers
    run(scenario())


def test_network_transport_pins_one_peer_and_keeps_both_tls_contexts_strict(material, monkeypatch):
    import scripts.lan_acceptance_transport as module
    bundle = material[2][0]
    calls = []
    @asynccontextmanager
    async def connect(uri, **options):
        calls.append((uri, options))
        extra = {"peername": ("192.168.50.10", 8765), "sockname": ("192.168.50.21", 12345), "ssl_object": SimpleNamespace(version=lambda: "TLSv1.3")}
        yield SimpleNamespace(transport=SimpleNamespace(get_extra_info=extra.get))
    monkeypatch.setattr(module, "NoRedirect", connect)
    async def scenario():
        transport = NetworkTransport(bundle)
        async with transport.open("world"): pass
        async with transport.open("world", auth=False, trusted=False): pass
        assert transport.source_ip == "192.168.50.21" and transport.tls_version == "TLSv1.3"
        for uri, options in calls:
            assert uri == bundle["endpoint"] and options["compression"] is None and options["max_queue"] == 4
            assert options["ssl"].check_hostname and options["ssl"].verify_mode == ssl.CERT_REQUIRED
            assert options["open_timeout"] == 4 and options["close_timeout"] == 1
        assert not calls[1][1]["additional_headers"] and calls[1][1]["ssl"].cert_store_stats()["x509_ca"] == 0
        assert calls[0][1]["logger"].level > 50 and not calls[0][1]["logger"].propagate
    run(scenario())


@pytest.mark.parametrize("case", ["success", "redirect", "oversized"])
def test_http_transport_disables_environment_proxy_redirects_and_bounds_raw_body(material, monkeypatch, case):
    import scripts.lan_acceptance_transport as module
    observed = {}
    class Client:
        def __init__(self, **options): observed.update(options)
        async def __aenter__(self): return self
        async def __aexit__(self, *args): pass
        @asynccontextmanager
        async def stream(self, method, url, headers):
            observed.update(method=method, url=url, headers=headers)
            class Response:
                status_code = 302 if case == "redirect" else 403
                async def aiter_raw(self): yield b"x" * (65537 if case == "oversized" else 1)
            yield Response()
    monkeypatch.setattr(module.httpx, "AsyncClient", Client)
    async def scenario():
        transport = NetworkTransport(material[2][0])
        if case == "success": assert await transport.http_status("wrong_host") == 403
        else:
            with pytest.raises(ProbeFailure): await transport.http_status("wrong_host")
        assert observed["trust_env"] is False and observed["follow_redirects"] is False
        assert observed["url"] == "https://192.168.50.10:8765/v1/session" and observed["method"] == "GET"
        assert observed["headers"]["Host"] == "wrong.invalid:8765" and observed["verify"].check_hostname
    run(scenario())


def test_runner_refuses_report_bundle_scope_mismatch_before_network(material, recorded_pair):
    report = create_report(material[2][0], RUN_ID, "host", "researcher-sam")
    async def scenario():
        with pytest.raises(ValueError): await run_participant(material[2][1], report, SimpleNamespace())
        with pytest.raises(ValueError): await run_participant(material[2][0], recorded_pair[0], SimpleNamespace())
    run(scenario())


def test_launcher_acceptance_help_does_not_require_a_graphical_engine(tmp_path):
    import os
    env = dict(os.environ, GODOT_BIN=str(tmp_path / "no-godot"), PATH="/usr/bin:/bin")
    result = subprocess.run(["bash", str(ROOT / "scripts/launch.sh"), "lan-acceptance", "--help"], env=env, capture_output=True, text=True)
    assert result.returncode == 0 and "preflight" in result.stdout and "compare" in result.stdout and "Godot was not found" not in result.stderr
