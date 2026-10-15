from contextlib import asynccontextmanager
from copy import deepcopy
import hashlib
import json
import pytest
from server.team_reports import ReportRequest, validate_report, canonical
from server.contracts import Action
from server.coordination import CoordinationCommand
from server.tests.test_coordination import start, coordinate, payload, authority_researcher
from server.tests.test_researchers import credentials, shared_api, headers, socket_headers, command
from server.tests.test_milestone4 import WORLD, SocketSession, action, run
from server.worker import ROOT

OUTPUT = ROOT / "artifacts/team_reports"


async def seed(client, authority):
    await start(client, authority)
    result = (await coordinate(client, authority, run_id="REG-0001", id="report-track")).json()
    assert result["status"] == "accepted"


async def finish(client, authority):
    assert (await coordinate(client, authority, "transfer", id="report-handover", objective_id="objective-0001", owner_id="researcher-morgan")).json()["status"] == "accepted"
    packet = {**action(authority.state, "report-recover", "regional.recover", "region-harbor-reach"), "payload": {}}
    assert (await client.post(WORLD + "/actions", headers=headers(1), json=packet)).json()["status"] == "accepted"
    packet = action(authority.state, "report-advance", "simulation.advance", "district-zero", {"minutes": 24})
    assert (await client.post(WORLD + "/actions", headers=headers(), json=packet)).json()["status"] == "accepted"
    assert (await coordinate(client, authority, "complete", id="report-complete", index=1, objective_id="objective-0001")).json()["status"] == "accepted"


@pytest.fixture(scope="module")
def reports(tmp_path_factory):
    directory = tmp_path_factory.mktemp("reports")
    async def scenario():
        async with shared_api(directory) as (client, authority, app):
            await seed(client, authority)
            opened = (await client.get("/v1/team/reports/objective-0001", headers=headers(2))).json()
            validate_report(opened)
            await finish(client, authority)
            before, board = deepcopy(authority.state), deepcopy(authority.coordination)
            tip, changes = authority.storage.commit_id, authority.storage.connection.total_changes
            async with SocketSession(app, headers=socket_headers(2)) as viewer, SocketSession(app, headers=socket_headers()) as operator:
                world = await viewer.receive(); await operator.receive()
                request = command(authority, "team_report", {"objective_id": "objective-0001"}, id="viewer-report")
                await viewer.send(request)
                packet = await viewer.receive()
                completed = packet["result"]["report"]
                assert packet["result"]["status"] == "accepted" and validate_report(completed)["objective"]["status"] == "COMPLETED"
                assert packet["snapshot"] == world["snapshot"] == before
                assert (await client.get("/v1/team/reports/objective-0001", headers=headers())).json() == completed
                await viewer.send(command(authority, "team_report", {"objective_id": "objective-0001", "epoch": 9999}, id="missing-report"))
                rejection = await viewer.receive()
                assert rejection["result"]["reason_code"] == "report_epoch_not_found" and "report" not in rejection["result"]
                assert authority.storage.commit_id == tip and authority.storage.connection.total_changes == changes
                assert authority.coordination == board and authority.state == before
                assert all(queue.empty() for queue in authority.listeners)
            receipt_count = len(authority.storage.audit_page()["receipts"])
            assert receipt_count == 6  # start/create/transfer/recover/advance/complete, with no export receipt
            await authority.control("reset", {}, "report-reset", researcher=authority_researcher(0))
            archived = (await client.get("/v1/team/reports/objective-0001?epoch=0", headers=headers(2))).json()
            assert archived == completed
            missing = await client.get("/v1/team/reports/objective-0001", headers=headers(2))
            assert missing.status_code == 422 and missing.json()["detail"] == "report_objective_not_found"
            OUTPUT.mkdir(exist_ok=True)
            for name, value in (("open.json", opened), ("completed.json", completed), ("archived.json", archived)):
                (OUTPUT / name).write_text(json.dumps(value, indent=2))
            (OUTPUT / "client_packets.json").write_text(json.dumps({"world": world, "result": packet, "tcp_tested": False}, indent=2))
            return {"open": opened, "completed": completed, "archived": archived}
    with pytest.MonkeyPatch.context() as patch:
        credentials(directory, patch)
        return run(scenario())


def test_actual_viewer_export_is_portable_bounded_redacted_and_read_only(reports):
    data = validate_report(reports["completed"])
    assert [entry["receipt"]["operation"] for entry in data["history"]] == ["coordination.create", "coordination.transfer", "coordination.complete"]
    assert data["objective"]["owner_id"] == "researcher-morgan" and data["root_event"]["event_id"] != data["closure_event"]["event_id"]
    serialized = json.dumps(reports)
    for forbidden in ("token", "request_id", "display_name", "PRIVATE KEY", "server/.state", "snapshot", "provider"):
        assert forbidden not in serialized
    assert reports["archived"] == reports["completed"]
    assert validate_report(reports["open"])["objective"]["status"] == "OPEN"


@pytest.mark.parametrize("corruption", ["digest", "extra", "secret", "owner", "history", "closure", "root", "epoch", "generation", "role", "commit", "time", "status", "execution", "world", "provenance", "budget", "number", "canonical", "scenario", "missing_field"])
def test_import_consistency_rejects_corruption_even_with_recomputed_checksum(reports, corruption):
    wrapper = deepcopy(reports["completed"])
    data = json.loads(wrapper["payload_json"])
    if corruption == "digest": wrapper["sha256"] = "0" * 64
    elif corruption == "extra": data["restore_world"] = True
    elif corruption == "secret": data["start_receipt"]["token"] = "synthetic-forbidden-value"
    elif corruption == "owner": data["objective"]["owner_id"] = "researcher-lee"
    elif corruption == "history": data["history"].pop(1)
    elif corruption == "closure": data["closure_event"] = None
    elif corruption == "root": data["root_event"]["event_id"] = "evt-999999"
    elif corruption == "epoch": data["history"][1]["receipt"]["epoch"] += 1
    elif corruption == "generation": data["start_receipt"]["generation"] += 1
    elif corruption == "role": data["history"][1]["receipt"]["role"] = "viewer"
    elif corruption == "commit": data["through_commit"] = 0
    elif corruption == "time": data["history"][2]["receipt"]["sim_time"] = 0
    elif corruption == "status": data["history"][0]["objective"]["status"] = "COMPLETED"
    elif corruption == "execution": data["history"][0]["receipt"]["execution_id"] = "researcher-other:" + "a" * 40
    elif corruption == "world": data["world_id"] = "other-world"
    elif corruption == "provenance": data["verification"] = "signed_authenticated"
    elif corruption == "budget": data["history"] *= 44
    elif corruption == "number": data["epoch"] = True
    elif corruption == "canonical": data["epoch"] = 0.0
    elif corruption == "scenario": data["scenario_id"] = "REGION-COMMS-01"
    elif corruption == "missing_field": data["history"][0]["objective"].pop("completed_event_id")
    if corruption != "digest":
        wrapper["payload_json"] = canonical(data)
        wrapper["sha256"] = hashlib.sha256(wrapper["payload_json"].encode()).hexdigest()
    with pytest.raises(ValueError, match="invalid_team_report"): validate_report(wrapper)


def test_import_checksum_is_not_a_signature_and_never_claims_authenticity(reports):
    data = validate_report(reports["completed"])
    assert data["verification"] == "consistency_only_unsigned" and data["provenance"] == "synthetic_backend_recording"
    wrapper = deepcopy(reports["completed"])
    # Coherent edits can be rehashed by anyone; the format explicitly makes no signature claim.
    data["scenario_id"] = "REGION-COMMS-01"
    data["root_event"]["scenario_id"] = data["scenario_id"]
    wrapper["payload_json"] = canonical(data); wrapper["sha256"] = hashlib.sha256(wrapper["payload_json"].encode()).hexdigest()
    assert validate_report(wrapper)["verification"] == "consistency_only_unsigned"


def test_epochs_do_not_mix_reused_event_and_run_ids(tmp_path, monkeypatch):
    credentials(tmp_path, monkeypatch)
    async def scenario():
        async with shared_api(tmp_path) as (client, authority, _):
            await seed(client, authority)
            first = (await client.get("/v1/team/reports/objective-0001", headers=headers(2))).json()
            await authority.control("reset", {}, "epoch-reset", researcher=authority_researcher(0))
            await start(client, authority)
            assert (await coordinate(client, authority, id="new-epoch-objective", run_id="REG-0001")).json()["objective_id"] == "objective-0002"
            second = (await client.get("/v1/team/reports/objective-0002", headers=headers(2))).json()
            a, b = validate_report(first), validate_report(second)
            assert a["root_event"]["event_id"] == b["root_event"]["event_id"] and a["epoch"] == 0 and b["epoch"] == 1
            assert a["generation"] != b["generation"] and first["sha256"] != second["sha256"]
            assert (await client.get("/v1/team/reports/objective-0001?epoch=0", headers=headers(2))).json() == first
            assert (await client.get("/v1/team/reports/objective-0002?epoch=0", headers=headers(2))).status_code == 422
            assert (await client.get("/v1/team/reports/objective-0002?epoch=99", headers=headers(2))).status_code == 422
            assert (await client.get("/v1/team/reports/objective-0002?epoch=-1", headers=headers(2))).status_code == 422
    run(scenario())


@pytest.mark.parametrize("corruption", ["event", "history", "missing_history", "missing_start", "missing_transition"])
def test_runtime_archive_corruption_refuses_export(tmp_path, monkeypatch, corruption):
    credentials(tmp_path, monkeypatch)
    async def scenario():
        async with shared_api(tmp_path) as (client, authority, _):
            await seed(client, authority)
            connection = authority.storage.connection
            if corruption == "event": connection.execute("UPDATE events SET digest='tampered' WHERE event_id='evt-000001'")
            elif corruption == "history": connection.execute("UPDATE coordination_log SET digest='tampered'")
            elif corruption == "missing_history": connection.execute("DELETE FROM coordination_log")
            elif corruption == "missing_start": connection.execute("DELETE FROM command_audit WHERE commit_id=2")
            else: connection.execute("DELETE FROM command_audit WHERE commit_id=3")
            assert (await client.get("/v1/team/reports/objective-0001", headers=headers(2))).status_code == 503
    run(scenario())


def test_history_budget_refuses_truncation_and_cancelled_report_stays_cancelled(tmp_path, monkeypatch):
    credentials(tmp_path, monkeypatch)
    async def scenario():
        async with shared_api(tmp_path) as (client, authority, _):
            await seed(client, authority)
            for index in range(128):
                owner = index % 2
                model = CoordinationCommand.model_validate(payload(authority, "transfer", objective_id="objective-0001", owner_id=authority_researcher(1 - owner).id))
                assert (await authority.coordinate(model, "budget-%d" % index, authority_researcher(owner)))["status"] == "accepted"
            before, tip = deepcopy(authority.state), authority.storage.commit_id
            excessive = await client.get("/v1/team/reports/objective-0001", headers=headers(2))
            assert excessive.status_code == 422 and excessive.json()["detail"] == "report_history_budget_exceeded"
            assert authority.state == before and authority.storage.commit_id == tip
        # A separate small history records cancellation without inventing closure/completion.
    run(scenario())


def test_cancelled_export_and_viewer_has_no_report_import_mutation_route(tmp_path, monkeypatch):
    credentials(tmp_path, monkeypatch)
    async def scenario():
        async with shared_api(tmp_path) as (client, authority, _):
            await seed(client, authority)
            assert (await coordinate(client, authority, "cancel", id="cancel-report", objective_id="objective-0001")).json()["status"] == "accepted"
            report = (await client.get("/v1/team/reports/objective-0001", headers=headers(2))).json()
            assert validate_report(report)["objective"]["status"] == "CANCELLED"
            assert (await client.post("/v1/team/reports/objective-0001", headers=headers(2), json=report)).status_code == 403
            assert (await client.post("/v1/team/reports/objective-0001", headers=headers(), json=report)).status_code == 405
    run(scenario())
