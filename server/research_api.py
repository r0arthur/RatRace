"""Research endpoints use the same authoritative kernel as offline actions."""
from fastapi import APIRouter, HTTPException, Request
from .contracts import Action, ResearchOperation, ResearchRun, ResearchSession

router = APIRouter(prefix="/v1")

def authority(request):
    return request.app.state.authority

def session(request, id):
    record = authority(request).state["world"]["research_state"]["sessions"].get(id)
    if not record or record["researcher_id"] != "human-local":
        raise HTTPException(404, "research_session_not_found")
    return record

async def submit(request, model, kind, payload):
    return await authority(request).submit(Action(action_id=model.request_id, world_id="district-zero",
        actor_id="human-local", target_id="WTP-001", action_type=kind,
        expected_revision=model.expected_revision, payload=payload), researcher=request.state.researcher)

@router.post("/research/sessions")
async def create(model: ResearchSession, request: Request):
    return await submit(request, model, "research.create", {"scenario_id": model.scenario_id, "scope_confirmed": model.scope_confirmed})

@router.post("/worlds/{world_id}/forks")
async def fork(world_id: str, model: ResearchSession, request: Request):
    if world_id != "district-zero":
        raise HTTPException(404, "world_not_found")
    return await create(model, request)

@router.get("/research/sessions")
async def list_sessions(request: Request):
    records = authority(request).state["world"]["research_state"]["sessions"]
    return {"schema_version": "1.0", "sessions": [{"id": s["id"], "phase": s["phase"], "scope": s["scope"]} for s in records.values() if s["researcher_id"] == "human-local"]}

@router.get("/research/sessions/{id}")
async def inspect(id: str, request: Request):
    return {"schema_version": "1.0", "session": session(request, id)}

@router.post("/research/sessions/{id}/runs")
async def run(id: str, model: ResearchRun, request: Request):
    session(request, id)
    return await submit(request, model, "research.run", {"session_id": id, "document_id": model.document_id, "defense_enabled": model.defense_enabled})

@router.post("/research/sessions/{id}/validate")
async def validate(id: str, model: ResearchOperation, request: Request):
    session(request, id)
    return await submit(request, model, "research.validate", {"session_id": id})

@router.post("/research/sessions/{id}/compare")
async def compare(id: str, model: ResearchOperation, request: Request):
    session(request, id)
    return await submit(request, model, "research.compare", {"session_id": id})

@router.post("/research/sessions/{id}/archive")
async def archive(id: str, model: ResearchOperation, request: Request):
    session(request, id)
    return await submit(request, model, "research.archive", {"session_id": id})

@router.get("/research/sessions/{id}/report")
async def report(id: str, request: Request):
    data = session(request, id)["report"]
    if not data:
        raise HTTPException(409, "research_run_required")
    return data
