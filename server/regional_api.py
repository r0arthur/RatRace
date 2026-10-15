"""Compact country-scoped regional projections and authority-owned rehearsals."""
import json
from fastapi import APIRouter, HTTPException, Request
from .contracts import Action, RegionalStart, RegionalOperation, RegionalComparison
from .worker import ROOT

router = APIRouter(prefix="/v1/regions")

def configuration():
    return json.loads((ROOT / "game/data/regional_simulation.json").read_text())

@router.get("/catalog")
async def catalog():
    return configuration()

@router.get("")
async def summaries(request: Request, country_id: str = "", detail: str = "summary"):
    if country_id and country_id not in {c["id"] for c in configuration()["countries"]}:
        raise HTTPException(422, "unknown_country")
    if detail not in {"summary", "full"}:
        raise HTTPException(422, "invalid_region_detail")
    authority = request.app.state.authority
    async with authority.lock:
        report = await authority.call("region_summary", country_id=country_id)
        if detail == "summary":
            report["regions"] = [{key: row[key] for key in ("id", "name", "country_id", "mode", "status", "values", "run_id", "event_id")} for row in report["regions"]]
            report.pop("runs")
        else:
            selected = {row["id"] for row in report["regions"]}
            report["runs"] = {id: run for id, run in report["runs"].items() if run["region_id"] in selected}
        return report

@router.get("/{region_id}")
async def region(region_id: str, request: Request):
    authority = request.app.state.authority
    async with authority.lock:
        report = await authority.call("region_summary")
        for row in report["regions"]:
            if row["id"] == region_id: return row
        raise HTTPException(404, "unknown_region")

@router.post("/{region_id}/exercises")
async def start(region_id: str, model: RegionalStart, request: Request):
    return await request.app.state.authority.submit(Action(action_id=model.request_id,
        expected_revision=model.expected_revision, actor_id="human-local", world_id="district-zero",
        target_id=region_id, action_type="regional.start", payload={"scenario_id": model.scenario_id, "defense_enabled": model.defense_enabled}), researcher=request.state.researcher)

@router.post("/{region_id}/recover")
async def recover(region_id: str, model: RegionalOperation, request: Request):
    return await request.app.state.authority.submit(Action(action_id=model.request_id,
        expected_revision=model.expected_revision, actor_id="human-local", world_id="district-zero",
        target_id=region_id, action_type="regional.recover", payload={}), researcher=request.state.researcher)

@router.post("/{region_id}/comparison")
async def compare(region_id: str, model: RegionalComparison, request: Request):
    authority = request.app.state.authority
    async with authority.lock:
        if model.expected_revision != authority.state["revision"]: raise HTTPException(409, "stale_revision")
        report = await authority.call("region_compare", region_id=region_id, scenario_id=model.scenario_id)
        if "error" in report: raise HTTPException(409, report["error"])
        return report
