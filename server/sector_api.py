"""Curated service exercises and private replay through the established authority."""
import json
from fastapi import APIRouter, HTTPException, Request
from .contracts import Action, SectorStart, SectorOperation, SectorComparison
from .worker import ROOT

router = APIRouter(prefix="/v1/sectors")

@router.get("/catalog")
async def catalog():
    return json.loads((ROOT / "game/data/sector_simulation.json").read_text())

@router.get("/status")
async def status(request: Request):
    return {"schema_version": "1.0", "sector_state": request.app.state.authority.state["world"]["sector_state"]}

async def submit(request, model, kind, payload):
    return await request.app.state.authority.submit(Action(action_id=model.request_id,
        expected_revision=model.expected_revision, actor_id="human-local", world_id="district-zero",
        target_id="district-zero", action_type=kind, payload=payload), researcher=request.state.researcher)

@router.post("/exercises")
async def start(model: SectorStart, request: Request):
    return await submit(request, model, "sector.start", {"scenario_id": model.scenario_id,
        "defense_enabled": model.defense_enabled, "include_builder": model.include_builder})

@router.post("/recover")
async def recover(model: SectorOperation, request: Request):
    return await submit(request, model, "sector.recover", {})

@router.post("/comparison")
async def compare(model: SectorComparison, request: Request):
    authority = request.app.state.authority
    async with authority.lock:
        if model.expected_revision != authority.state["revision"]:
            raise HTTPException(409, "stale_revision")
        report = await authority.call("sector_compare", scenario_id=model.scenario_id, include_builder=model.include_builder)
        if "error" in report:
            raise HTTPException(409, report["error"])
        return report
