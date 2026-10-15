"""Private, ephemeral display text. No domain actions, storage writes or model tools."""
import asyncio
from collections import OrderedDict, deque
from contextlib import suppress
from dataclasses import dataclass, field
import hashlib
import json
import time
import unicodedata
import uuid
from typing import Annotated, Literal
from fastapi import WebSocket, WebSocketDisconnect
from pydantic import Field, StrictInt, ValidationError, field_validator
from .contracts import Contract
from .worker import ROOT

RAW = (ROOT / "config/team_chat.json").read_bytes()
RULES = json.loads(RAW)
DIGEST = hashlib.sha256(RAW).hexdigest()
REASONS = {"invalid_message", "chat_resync_required", "chat_session_replaced", "chat_rate_limited",
           "chat_request_conflict", "chat_sequence_exhausted"}


class ChatCommand(Contract):
    schema_version: Literal["1.0"]
    kind: Literal["chat_send", "chat_ping"]
    authority_id: Annotated[str, Field(min_length=1, max_length=100)]
    generation: Annotated[StrictInt, Field(ge=0)]
    session_id: Annotated[str, Field(pattern=r"^[a-f0-9]{32}$")]
    request_id: Annotated[str, Field(pattern=r"^[A-Za-z0-9_-]{1,80}$")]
    text: Annotated[str, Field(max_length=RULES["max_message_characters"])]

    @field_validator("text")
    @classmethod
    def display_text(cls, value):
        # One line, with no terminal/control or directional identity-spoofing codes.
        if any(unicodedata.category(char) in {"Cc", "Cs", "Zl", "Zp"} or
               0x202A <= ord(char) <= 0x202E or 0x2066 <= ord(char) <= 0x2069 for char in value):
            raise ValueError("Unsupported display characters.")
        return value


@dataclass
class ChatPeer:
    researcher: object
    last_seen: float
    session_id: str = field(default_factory=lambda: uuid.uuid4().hex)
    result: dict = field(default_factory=lambda: {"request_id": "", "status": "idle", "reason_code": "", "message_sequence": 0})
    commands: deque = field(default_factory=deque)
    queue: asyncio.Queue = field(default_factory=lambda: asyncio.Queue(maxsize=RULES["queue_capacity"]))


class TeamChat:
    def __init__(self, authority, researchers, clock=time.monotonic):
        self.authority, self.researchers, self.clock = authority, researchers, clock
        self.generation = authority.generation
        self.sequence = 0
        self.messages = deque(maxlen=RULES["history_capacity"])
        self.peers = {}
        # Configured identities bound these maps, including disconnected senders.
        self.last_send = {}
        self.requests = {}

    @staticmethod
    def offer(peer, packet):
        # Every packet is a complete history and includes the latest own receipt.
        while not peer.queue.empty():
            peer.queue.get_nowait()
        peer.queue.put_nowait(packet)

    def packet(self, peer):
        return {"schema_version": "1.0", "kind": "chat_state", "configuration_digest": DIGEST,
                "authority_id": self.authority.authority_id, "generation": self.generation,
                "team_id": RULES["team_id"], "self": peer.researcher.public(), "session_id": peer.session_id,
                "sequence": self.sequence, "messages": list(self.messages), "result": dict(peer.result)}

    def publish(self):
        for peer in self.peers.values():
            self.offer(peer, self.packet(peer))

    def synchronize(self):
        if self.generation == self.authority.generation:
            return
        self.generation = self.authority.generation
        self.messages.clear()
        self.requests.clear()
        self.sequence = 0
        for peer in self.peers.values():
            peer.session_id = uuid.uuid4().hex
            peer.result = {"request_id": "", "status": "idle", "reason_code": "", "message_sequence": 0}
        self.publish()

    def join(self, researcher):
        self.synchronize()
        self.expire()
        directory = self.researchers.directory()
        if (not researcher.shared or researcher.role not in RULES["allowed_roles"] or
                researcher.public() not in directory or len(directory) > RULES["max_members"]):
            raise ValueError("chat_scope_denied")
        prior = self.peers.get(researcher.id)
        if prior:
            self.offer(prior, {"kind": "chat_replaced"})
        peer = ChatPeer(researcher, self.clock())
        self.peers[researcher.id] = peer
        self.offer(peer, self.packet(peer))
        return peer

    def leave(self, peer):
        if self.peers.get(peer.researcher.id) is peer:
            self.peers.pop(peer.researcher.id)

    def expire(self):
        for peer in list(self.peers.values()):
            if self.clock() - peer.last_seen >= RULES["expiry_seconds"]:
                self.offer(peer, {"kind": "chat_expired"})
                self.leave(peer)

    def budget(self, peer):
        now = self.clock()
        while peer.commands and now - peer.commands[0] >= 1.0:
            peer.commands.popleft()
        if len(peer.commands) >= RULES["commands_per_second"]:
            return False
        peer.commands.append(now)
        return True

    def reject(self, peer, reason, request_id=""):
        # Keep a queued expiry/replacement terminal intact for a departing socket.
        if self.peers.get(peer.researcher.id) is not peer:
            return
        peer.result = {"request_id": request_id, "status": "rejected", "reason_code": reason, "message_sequence": 0}
        self.offer(peer, self.packet(peer))

    def command(self, peer, command):
        self.synchronize()
        self.expire()
        if self.peers.get(peer.researcher.id) is not peer:
            raise ValueError("chat_session_replaced")
        if (command.authority_id != self.authority.authority_id or command.generation != self.generation or
                command.session_id != peer.session_id):
            raise ValueError("chat_resync_required")
        if command.kind == "chat_ping":
            if command.text or command.request_id != "ping":
                raise ValueError("invalid_message")
            peer.last_seen = self.clock()
            self.offer(peer, self.packet(peer))
            return
        if not command.text.strip():
            raise ValueError("invalid_message")
        peer.last_seen = self.clock()
        identity = peer.researcher.id
        requests = self.requests.setdefault(identity, OrderedDict())
        prior = requests.get(command.request_id)
        if prior:
            if prior[0] != command.text:
                raise ValueError("chat_request_conflict")
            number = prior[1]
        else:
            if self.clock() - self.last_send.get(identity, -float("inf")) < RULES["minimum_interval_seconds"]:
                raise ValueError("chat_rate_limited")
            if self.sequence >= 2147483647:
                raise ValueError("chat_sequence_exhausted")
            self.sequence += 1
            number = self.sequence
            self.messages.append({"sequence": number, "request_id": command.request_id,
                                  "sender": peer.researcher.public(), "text": command.text})
            requests[command.request_id] = (command.text, number)
            if len(requests) > RULES["request_capacity"]:
                requests.popitem(last=False)
            self.last_send[identity] = self.clock()
        peer.result = {"request_id": command.request_id, "status": "accepted", "reason_code": "", "message_sequence": number}
        self.publish()


def attach_chat_stream(app, authenticate):
    @app.websocket("/v1/team/chat/stream")
    async def chat_stream(websocket: WebSocket):
        researcher = authenticate(websocket.client.host, websocket.headers, websocket.scope["scheme"])
        if researcher is None or not researcher.shared:
            await websocket.close(code=1008)
            return
        chat = websocket.app.state.team_chat
        try:
            peer = chat.join(researcher)
        except ValueError:
            await websocket.close(code=1008)
            return
        await websocket.accept()

        async def send():
            while True:
                try:
                    packet = await asyncio.wait_for(peer.queue.get(), RULES["heartbeat_seconds"])
                except asyncio.TimeoutError:
                    chat.synchronize()
                    chat.expire()
                    packet = chat.packet(peer)
                if not chat.authority.available():
                    await websocket.close(code=1011)
                    return
                if packet.get("kind") in {"chat_replaced", "chat_expired"} or chat.peers.get(researcher.id) is not peer:
                    await websocket.send_json(packet if packet.get("kind") in {"chat_replaced", "chat_expired"} else {"kind": "chat_replaced"})
                    await websocket.close(code=1008)
                    return
                await websocket.send_text(json.dumps(packet, ensure_ascii=False, separators=(",", ":")))

        sender = asyncio.create_task(send())
        try:
            while True:
                incoming = await websocket.receive()
                if incoming["type"] == "websocket.disconnect":
                    break
                raw = incoming.get("text")
                if raw is None or len(raw.encode("utf-8")) > RULES["max_command_bytes"]:
                    await websocket.close(code=1009)
                    break
                if not chat.budget(peer):
                    await websocket.close(code=1008)
                    break
                if not chat.authority.available():
                    await websocket.close(code=1011)
                    break
                command = None
                try:
                    command = ChatCommand.model_validate_json(raw)
                    chat.command(peer, command)
                except (ValidationError, ValueError) as error:
                    chat.synchronize()
                    reason = str(error) if str(error) in REASONS else "invalid_message"
                    chat.reject(peer, reason, command.request_id if command else "")
        except (WebSocketDisconnect, RuntimeError):
            pass
        finally:
            chat.leave(peer)
            sender.cancel()
            with suppress(asyncio.CancelledError, WebSocketDisconnect, RuntimeError):
                await sender
