"""Bounded ephemeral team presence; never calls the simulation or durable store."""
import asyncio
from contextlib import suppress
from dataclasses import dataclass, field
import hashlib
import json
import time
import uuid
from fastapi import WebSocket, WebSocketDisconnect
from pydantic import ValidationError
from .contracts import TeamPose
from .worker import ROOT

RAW = (ROOT / "config/team_multiplayer.json").read_bytes()
RULES = json.loads(RAW)
DIGEST = hashlib.sha256(RAW).hexdigest()


@dataclass
class Peer:
    researcher: object
    slot: int
    position: list
    last_seen: float
    session_id: str = field(default_factory=lambda: uuid.uuid4().hex)
    sequence: int = 0
    yaw: float = 0.0
    view: str = "immersive"
    moving: bool = False
    last_update: float = -1.0
    queue: asyncio.Queue = field(default_factory=lambda: asyncio.Queue(maxsize=RULES["queue_capacity"]))

    def public(self):
        return {"profile": self.researcher.public(), "session_id": self.session_id, "slot": self.slot,
                "position": self.position[:], "yaw": self.yaw, "view": self.view, "moving": self.moving, "sequence": self.sequence}


class Team:
    def __init__(self, authority, researchers, clock=time.monotonic):
        self.authority = authority
        self.researchers = researchers
        self.clock = clock
        self.generation = authority.generation
        self.sequence = 0
        self.peers = {}

    def synchronize(self):
        if self.generation == self.authority.generation:
            return
        self.generation = self.authority.generation
        for peer in self.peers.values():
            peer.position = RULES["spawns"][peer.slot][:]
            peer.session_id = uuid.uuid4().hex
            peer.sequence, peer.yaw, peer.view, peer.moving = 0, 0.0, "immersive", False
            peer.last_seen, peer.last_update = self.clock(), -1.0
        self.publish()

    def packet(self, peer):
        return {"schema_version": "1.0", "kind": "team_state", "authority_id": self.authority.authority_id,
                "generation": self.generation, "sequence": self.sequence, "configuration_digest": DIGEST,
                "team_id": RULES["team_id"], "team_name": RULES["team_name"],
                "self_id": peer.researcher.id, "session_id": peer.session_id,
                "members": [self.peers[id].public() for id in sorted(self.peers)]}

    @staticmethod
    def offer(peer, packet):
        if peer.queue.full():
            while not peer.queue.empty(): peer.queue.get_nowait()
        peer.queue.put_nowait(packet)

    def publish(self):
        self.sequence += 1
        for peer in self.peers.values():
            self.offer(peer, self.packet(peer))

    def join(self, researcher):
        self.synchronize()
        self.expire()
        if not researcher.shared:
            raise ValueError("shared_researcher_required")
        slot = next((i for i, row in enumerate(self.researchers.directory()) if row["researcher_id"] == researcher.id), -1)
        if slot < 0 or slot >= RULES["max_members"]:
            raise ValueError("team_scope_denied")
        prior = self.peers.get(researcher.id)
        peer = Peer(researcher, slot, prior.position[:] if prior else RULES["spawns"][slot][:], self.clock())
        if prior:
            while not prior.queue.empty(): prior.queue.get_nowait()
            self.offer(prior, {"schema_version": "1.0", "kind": "team_replaced"})
        self.peers[researcher.id] = peer
        self.publish()
        return peer

    def leave(self, peer):
        if self.peers.get(peer.researcher.id) is peer:
            del self.peers[peer.researcher.id]
            self.publish()

    def expire(self):
        now = self.clock()
        expired = [peer for peer in self.peers.values() if now - peer.last_seen >= RULES["expiry_seconds"]]
        for peer in expired:
            self.offer(peer, {"schema_version": "1.0", "kind": "team_expired"})
            self.leave(peer)
        return len(expired)

    def update(self, peer, pose):
        self.synchronize()
        self.expire()
        if self.peers.get(peer.researcher.id) is not peer:
            raise ValueError("team_session_replaced")
        if (pose.authority_id != self.authority.authority_id or pose.generation != self.generation
                or pose.session_id != peer.session_id):
            raise ValueError("team_resync_required")
        if pose.sequence <= peer.sequence:
            raise ValueError("stale_pose")
        now = self.clock()
        if peer.last_update >= 0 and now - peer.last_update < RULES["minimum_interval_seconds"]:
            raise ValueError("pose_rate_limited")
        if any(not RULES["position_min"][index] <= value <= RULES["position_max"][index] for index, value in enumerate(pose.position)):
            raise ValueError("pose_out_of_bounds")
        peer.position, peer.yaw, peer.view, peer.moving = pose.position[:], pose.yaw, pose.view, pose.moving
        peer.sequence, peer.last_seen, peer.last_update = pose.sequence, now, now
        self.publish()


def attach_team_stream(app, authenticate):
    @app.websocket("/v1/team/stream")
    async def stream(socket: WebSocket):
        researcher = authenticate(socket.client.host, socket.headers, socket.scope["scheme"])
        if researcher is None or not researcher.shared:
            await socket.close(code=1008)
            return
        await socket.accept()
        team = socket.app.state.team
        peer = team.join(researcher)

        async def send():
            while True:
                try:
                    packet = await asyncio.wait_for(peer.queue.get(), RULES["heartbeat_seconds"])
                except TimeoutError:
                    team.synchronize()
                    team.expire()
                    packet = team.packet(peer)
                if not team.authority.available():
                    await socket.close(code=1011)
                    return
                current = team.peers.get(researcher.id)
                if packet["kind"] in {"team_replaced", "team_expired"} or current is not peer:
                    reason = packet["kind"] if packet["kind"] in {"team_replaced", "team_expired"} else "team_replaced" if current is not None else "team_expired"
                    await socket.send_json({"schema_version": "1.0", "kind": reason})
                    await socket.close(code=1008)
                    return
                await socket.send_json(packet)

        sender = asyncio.create_task(send())
        try:
            while True:
                message = await socket.receive()
                if message["type"] == "websocket.disconnect": break
                raw = message.get("text")
                if not isinstance(raw, str) or len(raw.encode()) > 2048:
                    await socket.close(code=1009)
                    break
                try:
                    team.update(peer, TeamPose.model_validate_json(raw))
                except (ValidationError, ValueError) as error:
                    reason = str(error) if isinstance(error, ValueError) and not isinstance(error, ValidationError) else "invalid_pose"
                    team.offer(peer, {"schema_version": "1.0", "kind": "team_rejected", "reason_code": reason})
        except (WebSocketDisconnect, RuntimeError):
            pass
        finally:
            team.leave(peer)
            sender.cancel()
            with suppress(asyncio.CancelledError, WebSocketDisconnect, RuntimeError):
                await sender
