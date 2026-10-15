"""Portable builder fixtures commit through the same deterministic world authority."""
import json
from fastapi import APIRouter, Request
from .contracts import Action, BuilderApply
from .worker import ROOT

router = APIRouter(prefix="/v1/builder")

@router.get("/catalog")
async def catalog():
    return json.loads((ROOT / "game/data/world_builder.json").read_text())

@router.get("/fixture")
async def export(request: Request):
    state = request.app.state.authority.state["world"]["builder_state"]
    return {"schema_version": "1.0", "world_id": "district-zero", "synthetic": True,
            "entries": [state["entries"][key] for key in sorted(state["entries"])]}

@router.post("/fixture")
async def apply(model: BuilderApply, request: Request):
    return await request.app.state.authority.submit(Action(action_id=model.request_id,
        world_id="district-zero", actor_id="human-local", target_id="district-zero",
        action_type="builder.apply", expected_revision=model.expected_revision,
        payload={"fixture": model.fixture}), researcher=request.state.researcher)
