import asyncio
from copy import deepcopy
import hashlib
import json
import sqlite3
import pytest
from pydantic import ValidationError
from server.coordination import Board, CoordinationCommand, transition
from server.tests.test_researchers import credentials, shared_api, headers, socket_headers, command
from server.tests.test_milestone4 import WORLD, SocketSession, action, run
from server.worker import ROOT

OUTPUT = ROOT / "artifacts/coordination"


def payload(authority, operation="create", **fields):
    return {"operation": operation, "expected_revision": authority.coordination["revision"],
            "expected_world_revision": authority.state["revision"], **fields}


async def start(client, authority, index=0):
    packet = action(authority.state, "coordination-exercise", "regional.start", "region-harbor-reach",
                    {"scenario_id": "REGION-GRID-01", "defense_enabled": False})
    assert (await client.post(WORLD + "/actions", headers=headers(index), json=packet)).json()["status"] == "accepted"


async def coordinate(client, authority, operation="create", id="coordinate", index=0, **fields):
    return await client.post("/v1/team/objectives", headers={**headers(index), "X-Request-Id": id},
                             json=payload(authority, operation, **fields))


@pytest.mark.parametrize("field,value", [("operation", "operate_equipment"), ("expected_revision", True),
    ("expected_revision", -1), ("expected_world_revision", 1.0), ("owner_id", 1), ("role", "operator"),
    ("evidence", ["forged"]), ("objective_id", "x" * 101)])
def test_command_contract_rejects_untrusted_claims(field, value):
    packet = {"operation": "create", "expected_revision": 0, "expected_world_revision": 0, "run_id": "REG-0001", field: value}
    with pytest.raises(ValidationError): CoordinationCommand.model_validate(packet)


def test_two_operators_viewer_handover_completion_and_no_synthetic_progress(tmp_path, monkeypatch):
    credentials(tmp_path, monkeypatch)
    async def scenario():
        async with shared_api(tmp_path) as (client, authority, app):
            await start(client, authority)
            async with SocketSession(app, headers=socket_headers()) as lee, SocketSession(app, headers=socket_headers(1)) as morgan, SocketSession(app, headers=socket_headers(2)) as sam:
                await lee.receive(); await morgan.receive(); await sam.receive()
                before, tip = deepcopy(authority.state), authority.storage.commit_id
                created_request = payload(authority, run_id="REG-0001")
                await lee.send(command(authority, "coordination", created_request, id="create-objective"))
                created = await lee.receive()
                result = (await lee.receive())["result"]
                await morgan.receive(); created_viewer = await sam.receive()
                assert result["status"] == "accepted" and result["objective_id"] == "objective-0001"
                assert created["collaboration"]["coordination"] == created_viewer["collaboration"]["coordination"]
                assert authority.state == before and authority.storage.commit_id == tip + 1
                assert authority.storage.recent_audit()[-1]["committed_event_ids"] == []
                assert authority.storage.recent_audit()[-1]["operation"] == "coordination.create"
                await sam.send(command(authority, "coordination", payload(authority, "complete", objective_id="objective-0001"), id="viewer-no"))
                assert (await sam.receive())["result"]["reason_code"] == "researcher_read_only"
                assert (await coordinate(client, authority, "complete", objective_id="objective-0001")).json()["reason_code"] == "confirmed_closure_required"
                assert (await coordinate(client, authority, "cancel", index=1, objective_id="objective-0001")).json()["reason_code"] == "objective_owner_required"
                assert (await coordinate(client, authority, "create", id="duplicate", run_id="REG-0001")).json()["reason_code"] == "exercise_already_tracked"
                assert authority.state == before and authority.storage.commit_id == tip + 1
                recover = {**action(authority.state, "wrong-owner-recover", "regional.recover", "region-harbor-reach"), "payload": {}}
                assert (await client.post(WORLD + "/actions", headers=headers(1), json=recover)).json()["reason_code"] == "exercise_owner_required"
                await lee.send(command(authority, "coordination", payload(authority, "transfer", objective_id="objective-0001", owner_id="researcher-morgan"), id="handover"))
                transferred = await lee.receive(); assert (await lee.receive())["result"]["status"] == "accepted"
                await morgan.receive(); await sam.receive()
                assert transferred["collaboration"]["coordination"]["objectives"][0]["owner_id"] == "researcher-morgan"
                assert authority.state == before
                recover = {**action(authority.state, "new-owner-recover", "regional.recover", "region-harbor-reach"), "payload": {}}
                await morgan.send(command(authority, "action", recover, id="restore-source"))
                await morgan.receive(); assert (await morgan.receive())["result"]["status"] == "accepted"
                await lee.receive(); await sam.receive()
                advance = action(authority.state, "close-exercise", "simulation.advance", "district-zero", {"minutes": 24})
                await lee.send(command(authority, "action", advance, id="advance-evidence"))
                ready = await lee.receive(); assert (await lee.receive())["result"]["status"] == "accepted"
                await morgan.receive(); await sam.receive()
                objective = ready["collaboration"]["coordination"]["objectives"][0]
                assert objective["status"] == "OPEN" and objective["phase"] == "RESOLVED" and objective["closure_event_id"]
                resolved_state = deepcopy(authority.state)
                await morgan.send(command(authority, "coordination", payload(authority, "complete", objective_id="objective-0001"), id="complete-objective"))
                completed_operator = await morgan.receive(); assert (await morgan.receive())["result"]["status"] == "accepted"
                completed_starter, completed_viewer = await lee.receive(), await sam.receive()
                assert completed_starter["snapshot"] == completed_viewer["snapshot"] == authority.state == resolved_state
                board = completed_operator["collaboration"]["coordination"]
                assert board == completed_viewer["collaboration"]["coordination"] and board["revision"] == 3
                assert board["objectives"][0]["completed_event_id"] == authority.state["world"]["regional_state"]["runs"]["REG-0001"]["closed_event_id"]
                assert (await client.get("/v1/team/objectives", headers=headers(2))).json()["coordination"] == board
                logs = authority.storage.connection.execute("SELECT commit_id,body FROM coordination_log ORDER BY commit_id").fetchall()
                audit = authority.storage.audit_page()["receipts"]
                OUTPUT.mkdir(exist_ok=True)
                record = {"created": created, "transferred": transferred, "ready": ready, "completed": completed_operator,
                          "viewer": completed_viewer, "logs": [{"commit_id": id, "board": json.loads(body)} for id, body in logs], "receipts": audit,
                          "metadata_preserved_world": before == created["snapshot"], "completion_preserved_world": resolved_state == completed_operator["snapshot"], "tcp_tested": False}
                assert '"token"' not in json.dumps(record)
                (OUTPUT / "two_clients.json").write_text(json.dumps(record, indent=2))
            async with SocketSession(app, headers=socket_headers(1)) as reconnected:
                assert (await reconnected.receive())["collaboration"]["coordination"] == board
    run(scenario())


def test_ownership_survives_restart_and_exact_retry_and_old_saves_stay_usable(tmp_path, monkeypatch):
    credentials(tmp_path, monkeypatch)
    async def scenario():
        async with shared_api(tmp_path) as (client, authority, _):
            await start(client, authority)
            packet = payload(authority, run_id="REG-0001")
            original = (await client.post("/v1/team/objectives", headers={**headers(), "X-Request-Id": "retry-once"}, json=packet)).json()
            saved_world, saved_board = deepcopy(authority.state), deepcopy(authority.coordination)
        async with shared_api(tmp_path) as (client, authority, _):
            assert authority.state == saved_world and authority.coordination == saved_board
            tip = authority.storage.commit_id
            assert (await client.post("/v1/team/objectives", headers={**headers(), "X-Request-Id": "retry-once"}, json=packet)).json() == original
            assert authority.storage.commit_id == tip
            assert (await client.post("/v1/team/objectives", headers={**headers(), "X-Request-Id": "retry-once"}, json={**packet, "run_id": "different"})).status_code == 422
            assert (await coordinate(client, authority, "claim", id="offline-is-not-vacant", index=1, objective_id="objective-0001")).json()["reason_code"] == "objective_owner_still_authorized"
            await authority.control("restore", {"snapshot": saved_world}, "restore-v9", researcher=authority_researcher(0))
            assert authority.state == saved_world and not authority.coordination["objectives"] and authority.coordination["revision"] == saved_board["revision"] + 1
            # Importing an old authenticated-looking source ID does not recreate an authentication receipt in the new epoch.
            assert (await coordinate(client, authority, run_id="REG-0001", id="no-import-auth")).json()["reason_code"] == "exercise_starter_required"
        async with shared_api(tmp_path) as (client, authority, _):
            assert not authority.coordination["objectives"] and authority.state == saved_world
    run(scenario())


def authority_researcher(index):
    from server.researchers import Researcher
    from server.tests.test_researchers import ROWS
    row = ROWS[index]
    return Researcher(row["id"], row["name"], row["role"], True)


def test_starter_roles_fields_and_concurrent_board_revision(tmp_path, monkeypatch):
    credentials(tmp_path, monkeypatch)
    async def scenario():
        async with shared_api(tmp_path) as (client, authority, _):
            await start(client, authority)
            assert (await coordinate(client, authority, index=1, run_id="REG-0001")).json()["reason_code"] == "exercise_starter_required"
            for operation in ("create", "transfer", "claim", "cancel", "complete"):
                assert (await coordinate(client, authority, operation, id=operation, index=2)).status_code == 403
            assert (await coordinate(client, authority, run_id="REG-0001")).json()["status"] == "accepted"
            for operation, fields, reason in [("transfer", {"owner_id": "researcher-sam"}, "operator_recipient_required"),
                ("complete", {"owner_id": "researcher-lee"}, "invalid_coordination_fields"),
                ("cancel", {"objective_id": "missing"}, "objective_not_found")]:
                result = await coordinate(client, authority, operation, id=operation, **{"objective_id": "objective-0001", **fields})
                assert result.json()["reason_code"] == reason
            old = payload(authority, "cancel", objective_id="objective-0001")
            first, second = await asyncio.gather(authority.coordinate(CoordinationCommand.model_validate(old), "cancel-a", authority_researcher(0)),
                authority.coordinate(CoordinationCommand.model_validate(old), "cancel-b", authority_researcher(0)))
            assert {first["reason_code"], second["reason_code"]} == {"coordination_committed", "stale_coordination_revision"}
            assert authority.coordination["objectives"][0]["status"] == "CANCELLED"
            assert (await coordinate(client, authority, "complete", id="closed", objective_id="objective-0001")).json()["reason_code"] == "objective_already_closed"
            # Cancelling the coordination objective releases its optional exercise ownership.
            packet = {**action(authority.state, "released-recovery", "regional.recover", "region-harbor-reach"), "payload": {}}
            assert (await client.post(WORLD + "/actions", headers=headers(1), json=packet)).json()["status"] == "accepted"
    run(scenario())


def test_revoked_owner_can_be_claimed_by_configured_operator(tmp_path, monkeypatch):
    credential_path = credentials(tmp_path, monkeypatch)
    async def scenario():
        async with shared_api(tmp_path) as (client, authority, _):
            await start(client, authority)
            assert (await coordinate(client, authority, run_id="REG-0001")).json()["status"] == "accepted"
        data = json.loads(credential_path.read_text()); data["researchers"][0]["role"] = "viewer"
        credential_path.write_text(json.dumps(data))
        async with shared_api(tmp_path) as (client, authority, _):
            assert (await coordinate(client, authority, "claim", id="reassign-revoked", index=1, objective_id="objective-0001")).json()["status"] == "accepted"
            assert authority.coordination["objectives"][0]["owner_id"] == "researcher-morgan"
    run(scenario())


@pytest.mark.parametrize("table", ["coordination_log", "command_audit"])
def test_failed_metadata_transaction_keeps_world_board_history_and_retry_atomic(tmp_path, monkeypatch, table):
    credentials(tmp_path, monkeypatch)
    async def scenario():
        async with shared_api(tmp_path) as (client, authority, _):
            await start(client, authority)
            before, board, tip = deepcopy(authority.state), deepcopy(authority.coordination), authority.storage.commit_id
            authority.storage.connection.execute(f"CREATE TRIGGER fail_metadata BEFORE INSERT ON {table} BEGIN SELECT RAISE(FAIL,'synthetic failure'); END")
            assert (await coordinate(client, authority, run_id="REG-0001")).status_code == 503
            assert authority.state == before and authority.coordination == board and authority.storage.commit_id == tip
            assert not authority.available() and not authority.storage.connection.execute("SELECT * FROM coordination_log").fetchall()
            authority.storage.connection.execute("DROP TRIGGER fail_metadata")
        async with shared_api(tmp_path) as (client, authority, _):
            assert authority.state == before and authority.coordination == board
            assert (await coordinate(client, authority, run_id="REG-0001")).json()["status"] == "accepted"
    run(scenario())


@pytest.mark.parametrize("corruption", ["missing_log", "changed_log", "changed_checkpoint", "invalid_shape"])
def test_corrupt_objective_history_stops_restart(tmp_path, monkeypatch, corruption):
    credentials(tmp_path, monkeypatch)
    async def scenario():
        async with shared_api(tmp_path) as (client, authority, _):
            await start(client, authority)
            assert (await coordinate(client, authority, run_id="REG-0001")).json()["status"] == "accepted"
        with sqlite3.connect(tmp_path / "shared.sqlite3") as connection:
            if corruption == "missing_log": connection.execute("DELETE FROM coordination_log")
            elif corruption == "changed_log": connection.execute("UPDATE coordination_log SET digest='tampered'")
            else:
                data = json.loads(connection.execute("SELECT body FROM checkpoint").fetchone()[0])
                data["coordination"]["objectives"][0]["owner_id"] = "researcher-morgan"
                if corruption == "invalid_shape": data["coordination"]["objectives"][0]["status"] = "FAKE"
                body = json.dumps(data, sort_keys=True, separators=(",", ":")); digest = hashlib.sha256(body.encode()).hexdigest()
                connection.execute("UPDATE checkpoint SET body=?,digest=?", (body, digest))
                connection.execute("UPDATE commits SET digest=? WHERE id=?", (digest, data["commit_id"]))
        with pytest.raises((RuntimeError, ValueError)):
            async with shared_api(tmp_path): pass
    run(scenario())


def test_board_budget_and_stale_world_are_rejected_without_mutation(tmp_path, monkeypatch):
    from types import SimpleNamespace
    researcher = authority_researcher(0)
    board = {"schema_version": "1.0", "revision": 16, "sequence": 16, "objectives": []}
    for index in range(1, 17):
        board["objectives"].append({"id": "objective-%04d" % index, "run_id": "REG-%04d" % index,
            "region_id": "region-harbor-reach", "root_event_id": "evt-%04d" % index, "created_by": researcher.id,
            "owner_id": researcher.id, "status": "OPEN", "completed_event_id": ""})
    before = deepcopy(board)
    with pytest.raises(ValueError, match="objective_budget_exhausted"):
        transition(board, CoordinationCommand(operation="create", expected_revision=16, expected_world_revision=0, run_id="REG-0017"),
                   researcher, [researcher.public()], {"world": {"regional_state": {"runs": {}}}}, SimpleNamespace())
    assert board == before
    credentials(tmp_path, monkeypatch)
    async def scenario():
        async with shared_api(tmp_path) as (client, authority, _):
            await start(client, authority)
            packet = payload(authority, run_id="REG-0001"); packet["expected_world_revision"] -= 1
            tip = authority.storage.commit_id
            assert (await client.post("/v1/team/objectives", headers={**headers(), "X-Request-Id": "old-world"}, json=packet)).json()["reason_code"] == "stale_revision"
            assert authority.storage.commit_id == tip and not authority.coordination["objectives"]
    run(scenario())


def test_legacy_checkpoint_without_board_is_upgraded_on_first_shared_write(tmp_path, monkeypatch):
    credentials(tmp_path, monkeypatch)
    async def scenario():
        async with shared_api(tmp_path) as (client, authority, _):
            await start(client, authority)
            before = deepcopy(authority.state)
        with sqlite3.connect(tmp_path / "shared.sqlite3") as connection:
            data = json.loads(connection.execute("SELECT body FROM checkpoint").fetchone()[0]); data.pop("coordination")
            body = json.dumps(data, sort_keys=True, separators=(",", ":")); digest = hashlib.sha256(body.encode()).hexdigest()
            connection.execute("UPDATE checkpoint SET body=?,digest=?", (body, digest))
            connection.execute("UPDATE commits SET digest=? WHERE id=?", (digest, data["commit_id"]))
        async with shared_api(tmp_path) as (client, authority, _):
            assert authority.state == before and authority.coordination == Board().model_dump()
            assert (await coordinate(client, authority, run_id="REG-0001")).json()["status"] == "accepted"
            assert authority.state == before and authority.state["save_version"] == 10
    run(scenario())
