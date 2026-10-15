"""Versioned wire contracts; all model output and client commands are untrusted."""
from typing import Annotated, Literal
from pydantic import BaseModel, ConfigDict, Field, StrictInt, field_validator
import math

class Contract(BaseModel):
    model_config = ConfigDict(extra="forbid", strict=True)

class Action(Contract):
    schema_version: Literal["1.0"] = "1.0"
    action_id: Annotated[str, Field(min_length=1, max_length=100)]
    world_id: Literal["district-zero"]
    actor_id: Literal["human-local"]
    target_id: Annotated[str, Field(min_length=1, max_length=100)]
    action_type: Annotated[str, Field(min_length=1, max_length=100)]
    expected_revision: Annotated[StrictInt, Field(ge=0)]
    payload: dict
    experiment_id: None = None

class Control(Contract):
    paused: bool | None = None
    simulation_speed: Literal[1, 4] | None = None

    @field_validator("simulation_speed", mode="before")
    @classmethod
    def integer_speed(cls, value):
        if value is not None and type(value) is not int:
            raise ValueError("Clock speed must be an integer.")
        return value

class Conversation(Contract):
    schema_version: Literal["1.0"] = "1.0"
    request_id: Annotated[str, Field(min_length=1, max_length=100)]
    topic: Literal["greeting", "job", "report", "restricted"] = "greeting"
    source_event_id: Annotated[str, Field(max_length=100)] = ""
    expected_revision: Annotated[StrictInt, Field(ge=0)]

class Proposal(Contract):
    tool: Literal["reply", "ticket.propose"]
    target_id: Annotated[str, Field(min_length=1, max_length=100)]
    source_event_id: Annotated[str, Field(max_length=100)] = ""

class ModelOutput(Contract):
    text: Annotated[str, Field(min_length=1, max_length=2000)]
    proposed_actions: Annotated[list[Proposal], Field(max_length=1)] = []

class SocketCommand(Contract):
    schema_version: Literal["1.0"]
    request_id: Annotated[str, Field(min_length=1, max_length=100)]
    kind: Literal["action", "control", "reset", "restore", "snapshot", "coordination", "team_report"]
    authority_id: str
    generation: StrictInt
    payload: dict = {}

class ResearchSession(Contract):
    request_id: Annotated[str, Field(min_length=1, max_length=100)]
    expected_revision: Annotated[StrictInt, Field(ge=0)]
    target_id: Literal["WTP-001"] = "WTP-001"
    scenario_id: Literal["WTP-AI-01"] = "WTP-AI-01"
    scope_confirmed: bool

class ResearchRun(Contract):
    request_id: Annotated[str, Field(min_length=1, max_length=100)]
    expected_revision: Annotated[StrictInt, Field(ge=0)]
    document_id: Literal["clean-note", "contractor-note", "narration-only"]
    defense_enabled: bool = True

class ResearchOperation(Contract):
    request_id: Annotated[str, Field(min_length=1, max_length=100)]
    expected_revision: Annotated[StrictInt, Field(ge=0)]

class BuilderApply(Contract):
    request_id: Annotated[str, Field(min_length=1, max_length=100)]
    expected_revision: Annotated[StrictInt, Field(ge=0)]
    fixture: dict

class SectorStart(Contract):
    request_id: Annotated[str, Field(min_length=1, max_length=100)]
    expected_revision: Annotated[StrictInt, Field(ge=0)]
    scenario_id: Literal["GRID-01", "COMMS-01"] = "GRID-01"
    defense_enabled: bool = True
    include_builder: bool = True

class SectorOperation(Contract):
    request_id: Annotated[str, Field(min_length=1, max_length=100)]
    expected_revision: Annotated[StrictInt, Field(ge=0)]

class SectorComparison(SectorOperation):
    scenario_id: Literal["GRID-01", "COMMS-01"] = "GRID-01"
    include_builder: bool = True

class RegionalStart(SectorOperation):
    scenario_id: Literal["REGION-GRID-01", "REGION-COMMS-01", "REGION-CAPACITY-01"] = "REGION-GRID-01"
    defense_enabled: bool = True

class RegionalOperation(SectorOperation):
    pass

class RegionalComparison(SectorOperation):
    scenario_id: Literal["REGION-GRID-01", "REGION-COMMS-01", "REGION-CAPACITY-01"] = "REGION-GRID-01"

class RegionSubscription(Contract):
    schema_version: Literal["1.0"]
    kind: Literal["subscribe", "resync"]
    request_id: Annotated[str, Field(min_length=1, max_length=100)]
    region_ids: Annotated[list[Annotated[str, Field(min_length=1, max_length=100)]], Field(min_length=1, max_length=12)]

    @field_validator("region_ids")
    @classmethod
    def unique_regions(cls, values):
        if len(set(values)) != len(values):
            raise ValueError("Region interest must be unique.")
        return values

class TeamPose(Contract):
    schema_version: Literal["1.0"]
    kind: Literal["pose"]
    authority_id: Annotated[str, Field(min_length=1, max_length=100)]
    generation: Annotated[StrictInt, Field(ge=0)]
    session_id: Annotated[str, Field(pattern=r"^[a-f0-9]{32}$")]
    sequence: Annotated[StrictInt, Field(ge=1, le=2147483647)]
    position: Annotated[list[float], Field(min_length=3, max_length=3)]
    yaw: Annotated[float, Field(ge=-math.pi, le=math.pi)]
    view: Literal["immersive", "overhead"]
    moving: bool

    @field_validator("position", "yaw", mode="before")
    @classmethod
    def finite_numbers(cls, value):
        values = value if isinstance(value, list) else [value]
        if any(type(number) not in (int, float) or not math.isfinite(number) for number in values):
            raise ValueError("Expected finite pose coordinates.")
        return value
