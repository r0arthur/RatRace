"""Loopback-only, single-worker FastAPI authority. Run through scripts/backend.sh."""
import asyncio
from contextlib import asynccontextmanager, suppress
import hmac
import ipaddress
import fcntl
import json
import os
from pathlib import Path
from urllib.parse import urlsplit
from fastapi import FastAPI, HTTPException, Request, WebSocket, WebSocketDisconnect
from fastapi.responses import JSONResponse
from pydantic import ValidationError
from .authority import Authority
from .contracts import Action, Control, Conversation, SocketCommand
from .worker import MAX_BYTES, ROOT
from .research_api import router as research_router
from .builder_api import router as builder_router
from .sector_api import router as sector_router
from .regional_api import router as regional_router
from .regional_stream import attach_region_stream
from .researchers import configured_researchers
from .team import Team, attach_team_stream
from .team_chat import TeamChat, attach_chat_stream
from .coordination import CoordinationCommand, project
from .team_reports import ReportRequest, REPORT_REASONS

LOOPBACK = {"127.0.0.1", "::1", "localhost", "testclient"}

def validate_deployment():
    mode = os.getenv("AI_CIV_DEPLOYMENT", "local")
    if mode not in {"local", "docker", "lan"}:
        raise ValueError("AI_CIV_DEPLOYMENT must be local, docker or lan.")
    if mode == "docker" and len(os.getenv("AI_CIV_BACKEND_TOKEN", "")) < 32:
        raise ValueError("Docker deployment requires a session credential of at least 32 characters.")

def authorized(host, headers, check_token=True):
    token = os.getenv("AI_CIV_BACKEND_TOKEN", "")
    mode = os.getenv("AI_CIV_DEPLOYMENT", "local")
    if mode not in {"local", "docker"} or (mode == "docker" and len(token) < 32):
        return False
    if host not in LOOPBACK:
        if mode != "docker":
            return False
        try:
            peer = ipaddress.ip_address(host)
        except ValueError:
            return False
        if not peer.is_private or peer.is_unspecified or peer.is_multicast:
            return False
    origin = headers.get("origin")
    if origin and urlsplit(origin).hostname not in {"127.0.0.1", "localhost", "::1"}:
        return False
    host_header = headers.get("host")
    if host_header and urlsplit("//" + host_header).hostname not in LOOPBACK | {"testserver"}:
        return False
    return not check_token or not token or hmac.compare_digest(headers.get("authorization", "").encode(), ("Bearer " + token).encode())

def create_app(authority=None, ticking=True, lease_path=None, storage_path=None):
    @asynccontextmanager
    async def lifespan(app):
        validate_deployment()
        app.state.lan = None
        if os.getenv("AI_CIV_DEPLOYMENT") == "lan":
            from .lan import LanPolicy
            app.state.lan = LanPolicy(os.environ["AI_CIV_LAN_CONFIG"])
            if os.getenv("AI_CIV_RESEARCHERS_FILE") != str(app.state.lan.researchers_file):
                raise ValueError("LAN researcher credentials must match the host configuration.")
        app.state.researchers = configured_researchers()
        lease = None
        if lease_path:
            lease_path.parent.mkdir(parents=True, exist_ok=True)
            lease = lease_path.open("a+")
            try:
                fcntl.flock(lease, fcntl.LOCK_EX | fcntl.LOCK_NB)
            except BlockingIOError:
                lease.close()
                raise RuntimeError("A backend authority is already running for this project.") from None
        app.state.authority = authority or Authority(storage_path=storage_path)
        store = app.state.authority
        if app.state.researchers.shared and not store.storage:
            raise ValueError("Shared researcher sessions require durable storage.")
        store.researcher_directory = app.state.researchers.directory() if app.state.researchers.shared else []
        async def clock():
            while True:
                await asyncio.sleep(1)
                await store.tick()
        task = None
        try:
            await store.start()
            app.state.team = Team(store, app.state.researchers)
            app.state.team_chat = TeamChat(store, app.state.researchers)
            task = asyncio.create_task(clock()) if ticking else None
            yield
        finally:
            if task:
                task.cancel()
                with suppress(asyncio.CancelledError, RuntimeError):
                    await task
            await store.close()
            if lease:
                lease.close()

    app = FastAPI(title="RatRace local backend", version="1.0", lifespan=lifespan)
    app.include_router(research_router)
    app.include_router(builder_router)
    app.include_router(sector_router)
    app.include_router(regional_router)
    def authenticate(host, headers, scheme="http"):
        directory = app.state.researchers
        lan = app.state.lan
        allowed = lan.allows(host, headers, scheme) if lan else authorized(host, headers, check_token=not directory.shared)
        if not allowed:
            return None
        return directory.authenticate(headers)

    attach_region_stream(app, authenticate)
    attach_team_stream(app, authenticate)
    attach_chat_stream(app, authenticate)

    @app.middleware("http")
    async def boundary(request: Request, call_next):
        researcher = authenticate(request.client.host, request.headers, request.scope["scheme"])
        if researcher is None:
            return JSONResponse({"detail": "lan_session_required" if request.app.state.lan else "local_session_required"}, status_code=403)
        request.state.researcher = researcher
        read_post = request.url.path == "/v1/worlds/district-zero/snapshots" or request.url.path in {
            "/v1/sectors/comparison", *["/v1/regions/" + row["id"] + "/comparison" for row in request.app.state.authority.region_projection["regions"]]}
        if request.method not in {"GET", "HEAD", "OPTIONS"} and not read_post and researcher.role != "operator":
            return JSONResponse({"detail": "researcher_read_only"}, status_code=403)
        if request.method == "POST" and not request.url.path.endswith("/snapshots"):
            authority = request.app.state.authority
            if (request.headers.get("x-authority-id") != authority.authority_id or
                    request.headers.get("x-world-generation") != str(authority.generation)):
                return JSONResponse({"detail": "authority_resync_required"}, status_code=409)
        # Enforce limits even for chunked input.
        if request.method in {"POST", "PUT"}:
            size = 0
            chunks = []
            async for chunk in request.stream():
                size += len(chunk)
                if size > MAX_BYTES:
                    return JSONResponse({"detail": "packet_too_large"}, status_code=413)
                chunks.append(chunk)
            request._body = b"".join(chunks)
        try:
            return await call_next(request)
        except RuntimeError:
            return JSONResponse({"detail": "authority_unavailable"}, status_code=503)
        except ValueError:
            return JSONResponse({"detail": "invalid_operation"}, status_code=422)

    def store(request):
        return request.app.state.authority

    def world(id):
        if id != "district-zero":
            raise HTTPException(404, "world_not_found")

    @app.get("/v1/session")
    async def researcher_session(request: Request):
        return {"schema_version": "1.0", "session": request.state.researcher.public()}

    @app.get("/v1/network/status")
    async def network_status(request: Request):
        policy = request.app.state.lan
        return policy.public() if policy else {"schema_version": "1.0", "deployment": os.getenv("AI_CIV_DEPLOYMENT", "local"), "transport": "loopback"}

    @app.get("/v1/team/objectives")
    async def objectives(request: Request):
        authority = request.app.state.authority
        if not request.app.state.researchers.shared:
            raise HTTPException(409, "shared_coordination_required")
        return {"authority_id": authority.authority_id, "generation": authority.generation,
                "coordination": project(authority.coordination, authority.state)}

    @app.post("/v1/team/objectives")
    async def coordinate(model: CoordinationCommand, request: Request):
        return await request.app.state.authority.coordinate(model, request.headers.get("x-request-id"), request.state.researcher)

    @app.get("/v1/team/reports/{objective_id}")
    async def team_report(objective_id: str, request: Request, epoch: int | None = None):
        try:
            return await request.app.state.authority.team_report(ReportRequest(objective_id=objective_id, epoch=epoch), request.state.researcher)
        except ValueError as error:
            raise HTTPException(422, str(error) if str(error) in REPORT_REASONS else "invalid_team_report_request") from None

    @app.get("/v1/researchers")
    async def researchers(request: Request):
        return {"schema_version": "1.0", "researchers": request.app.state.researchers.directory()}

    @app.get("/v1/researchers/audit")
    async def command_audit(request: Request, after: int = 0, limit: int = 100):
        if after < 0 or not 1 <= limit <= 200:
            raise HTTPException(422, "invalid_audit_cursor")
        if not store(request).storage:
            raise HTTPException(409, "durable_storage_disabled")
        return store(request).storage.audit_page(after, limit)

    @app.get("/health")
    async def health(request: Request):
        worker = store(request).worker
        if not store(request).available():
            raise HTTPException(503, "authority_unavailable")
        return {"status": "ready", "schema_version": "1.0", "model_provider": type(store(request).gateway.provider).__name__}

    @app.get("/v1/storage/status")
    async def storage_status(request: Request):
        return store(request).storage_status()

    @app.get("/v1/workers/status")
    async def workers_status(request: Request):
        return store(request).worker_status()

    @app.get("/v1/storage/events")
    async def archived_events(request: Request, epoch: int | None = None, after: int = 0, limit: int = 200):
        authority = store(request)
        if not authority.storage:
            raise HTTPException(409, "durable_storage_disabled")
        selected = authority.storage.epoch if epoch is None else epoch
        if selected < 0 or selected > authority.storage.epoch or after < 0 or not 1 <= limit <= 1000:
            raise HTTPException(422, "invalid_archive_cursor")
        return {"schema_version": "1.0", **authority.storage.page(selected, after, limit)}

    @app.get("/v1/worlds")
    async def worlds():
        return {"schema_version": "1.0", "worlds": [{"id": "district-zero", "name": "RatRace"}]}

    @app.get("/v1/worlds/{id}/snapshot")
    async def snapshot(id: str, request: Request):
        world(id)
        return {**store(request).envelope(), "session": request.state.researcher.public()}

    @app.get("/v1/worlds/{id}/entities")
    async def entities(id: str, request: Request, type: str = "residents"):
        world(id)
        if type == "population":
            return {"schema_version": "1.0", "entities": store(request).population_projection}
        if type == "regions":
            authority = store(request)
            async with authority.lock:
                projection = await authority.call("region_summary")
            return {"schema_version": "1.0", "entities": projection["regions"]}
        state = store(request).state["world"]
        if type not in {"organizations", "facilities", "residents", "employees", "companies"}:
            raise HTTPException(422, "invalid_entity_type")
        return {"schema_version": "1.0", "entities": list(state["company_state"][type].values()) if type in {"employees", "companies"} else state[type]}

    @app.get("/v1/population")
    async def population(request: Request, region_id: str = ""):
        authority = store(request)
        if region_id and region_id not in {row["id"] for row in authority.region_projection["regions"]}:
            raise HTTPException(422, "unknown_population_region")
        return {"schema_version": "1.0", "sim_time": authority.state["sim_time"], "world_revision": authority.state["revision"],
                "people": [row for row in authority.population_projection if not region_id or row["region_id"] == region_id]}

    @app.get("/v1/worlds/{id}/entities/{entity_id}")
    async def entity(id: str, entity_id: str, request: Request):
        world(id)
        if entity_id.startswith("region-"):
            authority = store(request)
            async with authority.lock:
                projection = await authority.call("region_summary")
            for row in projection["regions"]:
                if row["id"] == entity_id: return row
            raise HTTPException(404, "entity_not_found")
        record = store(request).entity(entity_id)
        if record:
            return record
        raise HTTPException(404, "entity_not_found")

    @app.get("/v1/worlds/{id}/events")
    async def events(id: str, request: Request, after: int = 0, limit: int = 200):
        world(id)
        state = store(request).state
        if after < 0 or limit < 1 or limit > 1000:
            raise HTTPException(422, "invalid_cursor")
        page = state["events"][after:after + limit]
        return {"schema_version": "1.0", "events": page, "next_cursor": after + len(page),
                "world_revision": state["revision"], "resync_required": after > state["revision"]}

    @app.post("/v1/worlds/{id}/actions")
    async def action(id: str, action: Action, request: Request):
        world(id)
        return await store(request).submit(action, researcher=request.state.researcher)

    @app.post("/v1/worlds/{id}/control")
    async def control(id: str, control: Control, request: Request):
        world(id)
        return await store(request).control("control", control.model_dump(exclude_none=True), request.headers.get("x-request-id"), researcher=request.state.researcher)

    @app.post("/v1/worlds/{id}/reset")
    async def reset(id: str, request: Request):
        world(id)
        return await store(request).control("reset", {}, request.headers.get("x-request-id"), researcher=request.state.researcher)

    @app.post("/v1/worlds/{id}/snapshots")
    async def export_snapshot(id: str, request: Request):
        world(id)
        # Export is user-controlled; no backend filesystem path is supplied by a client.
        return store(request).envelope()

    @app.post("/v1/worlds/{id}/restore")
    async def restore(id: str, request: Request):
        world(id)
        payload = await request.json()
        if not isinstance(payload, dict) or set(payload) != {"snapshot"} or not isinstance(payload["snapshot"], dict):
            raise HTTPException(422, "invalid_snapshot")
        return await store(request).control("restore", payload, request.headers.get("x-request-id"), researcher=request.state.researcher)

    @app.post("/v1/conversations/{resident_id}/messages")
    async def conversation(resident_id: str, message: Conversation, request: Request):
        kind = "resident.request" if message.topic in {"report", "restricted"} else ("conversation.message" if message.source_event_id else "conversation.start")
        return await store(request).submit(Action(action_id=message.request_id, world_id="district-zero",
            actor_id="human-local", target_id=resident_id, action_type=kind, expected_revision=message.expected_revision,
            payload={"topic": message.topic, "source_event_id": message.source_event_id}), researcher=request.state.researcher)

    @app.get("/v1/models")
    async def models(request: Request):
        registry = json.loads((ROOT / "config/model_registry.json").read_text())
        registry["active_gateway"] = type(store(request).gateway.provider).__name__
        return registry

    @app.get("/v1/models/traces")
    async def traces(request: Request):
        return {"schema_version": "1.0", "traces": list(store(request).gateway.traces)}

    @app.websocket("/v1/worlds/{id}/stream")
    async def stream(socket: WebSocket, id: str):
        researcher = authenticate(socket.client.host, socket.headers, socket.scope["scheme"])
        if id != "district-zero" or researcher is None:
            await socket.close(code=1008)
            return
        await socket.accept()
        authority = socket.app.state.authority
        queue = asyncio.Queue(maxsize=4)
        authority.listeners.add(queue)
        queue.put_nowait({"kind": "snapshot", "reset": True, **authority.envelope()})
        async def send():
            while True:
                try:
                    packet = await asyncio.wait_for(queue.get(), 5)
                except TimeoutError:
                    packet = {"kind": "heartbeat", "schema_version": "1.0", "authority_id": authority.authority_id,
                              "generation": authority.generation, "world_revision": authority.state["revision"]}
                if authority.worker.failed or authority.worker.process.returncode is not None:
                    await socket.close(code=1011)
                    return
                await socket.send_json({**packet, "session": researcher.public()})
        sender = asyncio.create_task(send())
        try:
            while True:
                raw = await socket.receive_text()
                if len(raw.encode()) > MAX_BYTES:
                    await socket.close(code=1009)
                    break
                request_id = ""
                try:
                    command = SocketCommand.model_validate_json(raw)
                    request_id = command.request_id
                    if command.authority_id != authority.authority_id or command.generation != authority.generation:
                        raise ValueError("authority_changed")
                    if researcher.role != "operator" and command.kind not in {"snapshot", "team_report"}:
                        await queue.put({"kind": "result", "schema_version": "1.0", "request_id": request_id,
                                         "result": {"status": "rejected", "reason_code": "researcher_read_only"}})
                        continue
                    if command.kind == "action":
                        result = await authority.submit(Action.model_validate(command.payload), researcher=researcher)
                    elif command.kind == "coordination":
                        result = await authority.coordinate(CoordinationCommand.model_validate(command.payload), request_id, researcher)
                    elif command.kind == "team_report":
                        selection = ReportRequest.model_validate(command.payload)
                        try:
                            report = await authority.team_report(selection, researcher)
                            result = {"status": "accepted", "reason_code": "team_report_ready", "report": report}
                        except ValueError as error:
                            result = {"status": "rejected", "reason_code": str(error) if str(error) in REPORT_REASONS else "invalid_team_report_request"}
                    elif command.kind == "control":
                        result = await authority.control("control", Control.model_validate(command.payload).model_dump(exclude_none=True), request_id, researcher=researcher)
                    elif command.kind in {"restore", "reset"}:
                        if command.kind == "restore" and (set(command.payload) != {"snapshot"} or not isinstance(command.payload["snapshot"], dict)):
                            raise ValueError("invalid_snapshot")
                        result = await authority.control(command.kind, command.payload if command.kind == "restore" else {}, request_id, researcher=researcher)
                    else:
                        result = {"status": "accepted", "reason_code": "snapshot_synced"}
                    await queue.put({"kind": "result", "request_id": request_id, "result": result, **authority.envelope()})
                except (ValidationError, ValueError):
                    await queue.put({"kind": "result", "schema_version": "1.0", "request_id": request_id,
                                     "result": {"status": "rejected", "reason_code": "invalid_or_stale_command"}})
                except RuntimeError:
                    await socket.close(code=1011)
                    break
        except (WebSocketDisconnect, RuntimeError):
            pass
        finally:
            authority.listeners.discard(queue)
            sender.cancel()
            with suppress(asyncio.CancelledError, WebSocketDisconnect, RuntimeError):
                await sender
    return app

app = create_app(lease_path=ROOT / "server/.state/authority.lock", storage_path=ROOT / "server/.state/world.sqlite3")
