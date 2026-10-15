import asyncio
from collections import OrderedDict
from copy import deepcopy
import hashlib
import json
import os
import uuid
from .contracts import Action
from .gateway import Gateway
from .worker import ROOT, Worker
from .storage import DurableStore
from .region_workers import RegionWorkers
from .researchers import LOCAL
from .coordination import Board, CoordinationCommand, project, transition, validate_board
from .team_reports import build_report

class Authority:
    def __init__(self, gateway=None, storage_path=None, region_workers=None):
        mode = region_workers if region_workers is not None else os.getenv("AI_CIV_REGION_WORKERS", "local")
        if mode not in {"local", "countries"}:
            raise ValueError("AI_CIV_REGION_WORKERS must be local or countries.")
        self.region_workers = RegionWorkers() if mode == "countries" else None
        self.worker = Worker()
        self.gateway = gateway or Gateway()
        self.lock = asyncio.Lock()
        self.authority_id = str(uuid.uuid4())
        self.generation = 0
        self.state = {}
        self.listeners = set()
        self.controls = OrderedDict()
        self.storage = DurableStore(storage_path) if storage_path is not None else None
        self.recovered = False
        self.region_projection = {}
        self.population_projection = []
        self.region_listeners = set()
        self.researcher_directory = []
        self.coordination = Board().model_dump()
        self.company_config = json.loads((ROOT / "game/data/company_civilization.json").read_text())

    async def start(self):
        saved = self.storage.open() if self.storage else None
        await self.worker.start()
        if saved:
            state = saved["snapshot"]
            self._validate_restore(state)
            response = await self._execute("restore", snapshot=state)
            migrated = deepcopy(state)
            if state.get("save_version", 0) < 9 and "population_state" not in state["world"]:
                migrated["world"]["population_state"] = deepcopy(response["snapshot"]["world"]["population_state"])
            if state.get("save_version", 0) < 10:
                migrated["save_version"] = 10
                migrated["world"]["company_state"].setdefault("researcher_travel", {"schema_version": "1.0", "sequence": 0, "researchers": {}})
            if response["snapshot"] != migrated:
                raise RuntimeError("Durable state changed during validation.")
            self.state = response["snapshot"]
            self.region_projection = response["regions"]
            self.population_projection = response["population"]
            self.generation = saved["generation"]
            self.controls = saved["controls"]
            self.coordination = validate_board(saved.get("coordination", Board().model_dump()), self.state)
            for item in self.coordination["objectives"]:
                root = next(event for event in self.state["events"] if event["event_id"] == item["root_event_id"])
                if not self.storage.authored_event(root, item["created_by"]):
                    raise RuntimeError("Coordination has no authenticated exercise evidence.")
            self.recovered = True
            if migrated != state:
                self._commit(response, "migrate_runtime")
        else:
            response = await self._execute("snapshot")
            self._commit(response, "initialize")
        if self.region_workers:
            await self.region_workers.start()

    async def close(self):
        try:
            try:
                if self.region_workers: await self.region_workers.close()
            finally:
                await self.worker.close()
        finally:
            if self.storage:
                self.storage.close()

    def available(self):
        return (not self.worker.failed and (not self.region_workers or not self.region_workers.failed) and self.worker.process is not None
                and self.worker.process.returncode is None)

    def worker_status(self):
        return {"schema_version": "1.0", "authority_id": self.authority_id, "generation": self.generation,
                "world_revision": self.state["revision"], "sim_time": self.state["sim_time"],
                "available": self.available(),
                **(self.region_workers.status() if self.region_workers else {"mode": "local", "workers": []})}

    def regional_execution(self):
        if not self.region_workers: return "Local regional calculations"
        return "Country workers %d/4 ready / %d recoveries" % (
            sum(row["ready"] for row in self.region_workers.status()["workers"]), sum(self.region_workers.restarts.values()))

    def storage_status(self):
        return {"schema_version": "1.0", "authority_id": self.authority_id, "generation": self.generation,
                "world_revision": self.state["revision"], "recovered": self.recovered,
                **(self.storage.status() if self.storage else {"durable": False})}

    def envelope(self):
        return {"schema_version": "1.0", "authority_id": self.authority_id,
                "generation": self.generation, "snapshot": deepcopy(self.state),
                **({"collaboration": {"researchers": deepcopy(self.researcher_directory), "receipts": self.storage.recent_audit(),
                                      "coordination": project(self.coordination, self.state)}}
                   if self.researcher_directory else {})}

    def publish(self, reset=False):
        packet = {"kind": "snapshot", "reset": reset, **self.envelope()}
        for queue in tuple(self.listeners):
            if queue.full():
                while not queue.empty():
                    queue.get_nowait()
                queue.put_nowait({"kind": "resync_required", "schema_version": "1.0"})
            else:
                queue.put_nowait(packet)
        for listener in tuple(self.region_listeners):
            listener.offer(self, reset=reset)

    async def _execute(self, op, **payload):
        if not self.available(): raise RuntimeError("Simulation authority is unavailable.")
        response = await self.region_workers.tick(self.worker) if op == "tick" and self.region_workers else await self.worker.call(op, **payload)
        if response["error"]:
            raise ValueError(response["error"])
        return response

    def _commit(self, response, op, generation=None, controls=None, new_epoch=False, audit=None, coordination=None):
        generation = self.generation if generation is None else generation
        controls = self.controls if controls is None else controls
        board = deepcopy(self.coordination if coordination is None else coordination)
        if new_epoch:
            board = {**board, "revision": board["revision"] + 1, "objectives": []}
        try:
            if self.storage:
                options = {"audit": audit} if audit is not None else {}
                if self.researcher_directory or board["revision"]:
                    options["coordination"] = board
                self.storage.commit(response["snapshot"], generation, controls, op, new_epoch, **options)
        except Exception:
            # The worker may have advanced; never expose or acknowledge an unpersisted state.
            self.worker.failed = True
            raise RuntimeError("Durable authority commit failed.") from None
        self.state = response["snapshot"]
        self.region_projection = response["regions"]
        self.population_projection = response["population"]
        self.generation, self.controls = generation, controls
        self.coordination = board
        if op == "tick" and self.region_workers:
            self.region_workers.committed_ticks += 1

    async def call(self, op, audit=None, **payload):
        response = await self._execute(op, **payload)
        if op not in {"snapshot", "region_summary", "region_compare", "sector_compare"}:
            receipt = {**audit, "status": response["result"]["status"], "reason_code": response["result"]["reason_code"],
                       "committed_event_ids": response["result"].get("committed_event_ids", [])} if audit else None
            self._commit(response, op, audit=receipt)
        return response["result"]

    @staticmethod
    def _validate_restore(saved):
        if not isinstance(saved.get("world"), dict) or saved["world"].get("world_id") != "district-zero":
            raise ValueError("Snapshot world scope does not match.")
        speed = saved.get("simulation_speed", 1)
        if isinstance(speed, bool) or not isinstance(speed, (int, float)) or speed not in (1, 4) or type(saved.get("paused", False)) is not bool:
            raise ValueError("Invalid snapshot controls.")

    async def tick(self):
        async with self.lock:
            if not self.state.get("paused"):
                await self.call("tick")
                self.publish()

    def reject(self, action, reason):
        return {"action_id": action.action_id, "status": "rejected", "reason_code": reason,
                "committed_event_ids": [], "world_revision": self.state["revision"]}

    def person(self, id):
        people = self.state["world"]["residents"]
        for person in people:
            if person["id"] == id:
                return person
        return self.state["world"]["company_state"]["employees"].get(id, {})

    def entity(self, id):
        for person in self.population_projection:
            if person["id"] == id:
                return deepcopy(person)
        world = self.state["world"]
        for category in ("organizations", "facilities", "residents"):
            for record in world[category]:
                if record["id"] == id:
                    return record
        for category in ("companies", "employees"):
            record = world["company_state"][category].get(id)
            if record:
                return record
        for company in world["company_state"]["companies"].values():
            if company["organization_id"] == id:
                return {"id": id, "name": company["name"], "sector": "AI model services"}
        for category in ("countries", "cities"):
            for record in self.company_config[category]:
                if record["id"] == id:
                    return record
        return {}

    def context(self, action, person):
        # Retrieve only this resident's own bounded synthetic observations.
        own = self.state["society"]["residents"].get(person["id"], {}).get("observations", person.get("memories", []))
        return {"synthetic": True, "resident_id": person["id"], "name": person["name"][:150],
                "role": person["role"][:150], "employer_id": person.get("employer_id", person.get("company_id", "")),
                "topic": "job" if action.action_type == "company.talk" else action.payload.get("topic", "greeting"),
                "source_event_id": "" if action.action_type == "company.talk" else action.payload.get("source_event_id", ""),
                "allowed_tools": person.get("allowed_tools", []),
                "memories": [{"source_event_id": m.get("source_event_id", ""),
                              "summary": m.get("summary", "")[:300]} for m in own[-8:]
                             if not m.get("summary", "").startswith("Researcher said:")]}

    async def submit(self, action: Action, researcher=LOCAL):
        if researcher.role != "operator":
            return self.reject(action, "researcher_read_only")
        original_id = action.action_id
        action = action.model_copy(update={"action_id": researcher.request_key(original_id)})
        result = await self._submit(action, researcher, original_id)
        return {**result, "action_id": original_id}

    async def _submit(self, action, researcher, original_id):
        async with self.lock:
            if researcher.shared and not self.storage:
                raise RuntimeError("Shared commands require durable provenance.")
            # The domain adapter owns persistent idempotency, before revision checks.
            if action.action_id in self.state["actions"]:
                if researcher.shared:
                    if action.model_dump(exclude_none=True) != self.state["actions"][action.action_id]:
                        return self.reject(action, "action_id_conflict")
                    return deepcopy(self.state["results"][action.action_id])
                return await self.call("action", action=action.model_dump(exclude_none=True))
            if action.expected_revision != self.state["revision"]:
                return self.reject(action, "stale_revision")
            if researcher.shared and action.action_type == "regional.recover":
                run_id = self.state["world"]["regional_state"]["regions"].get(action.target_id, {}).get("run_id", "")
                held = next((item for item in self.coordination["objectives"] if item["run_id"] == run_id and item["status"] == "OPEN"), None)
                if held and held["owner_id"] != researcher.id:
                    return self.reject(action, "exercise_owner_required")
            reply = None
            if action.action_type in {"conversation.start", "conversation.message", "resident.request", "company.talk"}:
                person = self.person(action.target_id)
                if not person:
                    return self.reject(action, "resident_not_found")
                if action.action_type != "company.talk":
                    topic = action.payload.get("topic", "greeting")
                    if not isinstance(topic, str) or topic not in {"greeting", "job", "report", "restricted"}:
                        return self.reject(action, "unknown_dialogue_option")
                    if action.action_type != "conversation.start":
                        root = action.payload.get("source_event_id", "")
                        if not isinstance(root, str) or self.state["society"]["conversations"].get(root, {}).get("resident_id") != person["id"]:
                            return self.reject(action, "conversation_provenance_required")
                inference = await self.gateway.infer(self.context(action, person), action.action_id)
                if inference["status"] == "rejected":
                    return {**self.reject(action, inference["reason_code"]), "trace_id": action.action_id}
                for proposal in inference["proposed_actions"]:
                    if proposal["tool"] == "reply":
                        if proposal["target_id"] != person["id"]:
                            return self.reject(action, "proposal_scope_denied")
                        continue
                    if (proposal["target_id"] != person["id"] or proposal["tool"] not in person.get("allowed_tools", [])
                            or action.action_type != "resident.request" or action.payload.get("topic") != "report"
                            or proposal["source_event_id"] != action.payload.get("source_event_id", "")
                            or not proposal["source_event_id"]):
                        return self.reject(action, "proposal_scope_denied")
                if action.action_type == "resident.request" and action.payload.get("topic") == "report" and not any(p["tool"] == "ticket.propose" for p in inference["proposed_actions"]):
                    return self.reject(action, "no_authorized_proposal")
                reply = inference["text"]
            audit = {"researcher": researcher.public(), "request_id": original_id, "execution_id": action.action_id,
                     "operation": action.action_type, "target_id": action.target_id} if researcher.shared else None
            result = await self.call("action", action=action.model_dump(exclude_none=True), model_reply=reply, audit=audit)
            if reply is not None and result["status"] == "accepted":
                # Generated narration is kept separate from evidence of execution.
                result["model_reply"] = reply
                result["trace_id"] = action.action_id
            self.publish()
            return result

    async def team_report(self, request, researcher=LOCAL):
        if not researcher.shared or not self.storage:
            raise ValueError("shared_report_required")
        async with self.lock:
            return build_report(self.storage, request)

    async def coordinate(self, command: CoordinationCommand, request_id, researcher=LOCAL):
        if researcher.role != "operator":
            return {"status": "rejected", "reason_code": "researcher_read_only"}
        if not researcher.shared or not self.storage:
            return {"status": "rejected", "reason_code": "shared_coordination_required"}
        if not isinstance(request_id, str) or not 1 <= len(request_id) <= 100:
            raise ValueError("coordination_request_id_required")
        async with self.lock:
            if not self.available(): raise RuntimeError("Authority unavailable.")
            key = researcher.request_key(request_id)
            fingerprint = hashlib.sha256(json.dumps(["coordination", command.model_dump()], sort_keys=True).encode()).hexdigest()
            if key in self.controls:
                prior_hash, prior = self.controls[key]
                if prior_hash != fingerprint: raise ValueError("request_id_conflict")
                return {**deepcopy(prior), "request_id": request_id}
            if command.expected_revision != self.coordination["revision"]:
                return {"status": "rejected", "reason_code": "stale_coordination_revision"}
            if command.expected_world_revision != self.state["revision"]:
                return {"status": "rejected", "reason_code": "stale_revision"}
            try:
                board, objective_id = transition(self.coordination, command, researcher, self.researcher_directory, self.state, self.storage)
            except ValueError as error:
                return {"status": "rejected", "reason_code": str(error)}
            result = {"status": "accepted", "reason_code": "coordination_committed", "request_id": request_id,
                      "objective_id": objective_id, "coordination_revision": board["revision"], "world_revision": self.state["revision"]}
            controls = deepcopy(self.controls)
            controls[key] = fingerprint, deepcopy(result)
            if len(controls) > 256: controls.popitem(last=False)
            audit = {"researcher": researcher.public(), "request_id": request_id, "execution_id": key,
                     "operation": "coordination." + command.operation, "target_id": objective_id, "status": "accepted",
                     "reason_code": "coordination_committed", "committed_event_ids": []}
            response = {"snapshot": deepcopy(self.state), "regions": deepcopy(self.region_projection), "population": deepcopy(self.population_projection)}
            self._commit(response, "coordination", controls=controls, audit=audit, coordination=board)
            self.publish()
            return result

    async def control(self, op, payload, request_id=None, researcher=LOCAL):
        if researcher.role != "operator":
            return {"status": "rejected", "reason_code": "researcher_read_only", "committed_event_ids": [], "world_revision": self.state["revision"]}
        if researcher.shared and (not self.storage or not isinstance(request_id, str) or not 1 <= len(request_id) <= 100):
            raise ValueError("shared_control_request_id_required")
        original_id = request_id
        request_id = researcher.request_key(request_id)
        async with self.lock:
            fingerprint = hashlib.sha256(json.dumps([op, payload], sort_keys=True, allow_nan=False).encode()).hexdigest()
            if request_id in self.controls:
                prior_hash, prior = self.controls[request_id]
                if prior_hash != fingerprint:
                    raise ValueError("request_id_conflict")
                return {**deepcopy(prior), "request_id": original_id}
            if op == "restore":
                self._validate_restore(payload["snapshot"])
            response = await self._execute(op, **payload)
            reset = op in {"reset", "restore"}
            result = {"status": "accepted", "reason_code": op + "_committed", "request_id": request_id,
                      "world_revision": response["snapshot"]["revision"]}
            controls = deepcopy(self.controls)
            if request_id:
                controls[request_id] = fingerprint, deepcopy(result)
                if len(controls) > 256:
                    controls.popitem(last=False)
            audit = {"researcher": researcher.public(), "request_id": original_id, "execution_id": request_id,
                     "operation": op, "target_id": "district-zero", "status": "accepted",
                     "reason_code": result["reason_code"], "committed_event_ids": []} if researcher.shared else None
            self._commit(response, op, self.generation + int(reset), controls, reset, audit=audit)
            self.publish(reset)
            return {**result, "request_id": original_id}
