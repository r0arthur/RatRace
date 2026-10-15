"""Read-only regional interest streams with atomic baselines and bounded delta queues."""
import asyncio
from contextlib import suppress
from copy import deepcopy
from fastapi import WebSocket, WebSocketDisconnect
from pydantic import ValidationError
from .contracts import RegionSubscription
from .regional_api import configuration


class RegionalSubscription:
    def __init__(self, region_ids):
        self.region_ids = sorted(region_ids)
        self.queue = asyncio.Queue(maxsize=4)
        self.sequence = 0
        self.previous = None

    def view(self, authority):
        projection = authority.region_projection
        return {"authority_id": authority.authority_id, "generation": authority.generation,
                "world_revision": authority.state["revision"], "sim_time": authority.state["sim_time"],
                "paused": authority.state["paused"], "simulation_speed": authority.state["simulation_speed"],
                "execution": authority.regional_execution(),
                "regions": {row["id"]: deepcopy(row) for row in projection["regions"] if row["id"] in self.region_ids},
                "runs": {id: deepcopy(run) for id, run in projection["runs"].items() if run["region_id"] in self.region_ids}}

    def offer(self, authority, reset=False, reason="", request_id=""):
        current = self.view(authority)
        identity_changed = self.previous and any(current[key] != self.previous[key] for key in ("authority_id", "generation"))
        baseline = self.previous is None or reset or identity_changed
        if current == self.previous and not baseline:
            return
        if self.queue.full():
            while not self.queue.empty():
                self.queue.get_nowait()
            baseline, reason = True, "backpressure"
        self.sequence += 1
        metadata = {key: value for key, value in current.items() if key not in {"regions", "runs"}}
        packet = {"schema_version": "1.0", "kind": "regions_baseline" if baseline else "regions_delta",
                  "sequence": self.sequence, "base_sequence": self.sequence - 1,
                  "region_ids": self.region_ids, **metadata}
        if baseline:
            packet.update(regions=list(current["regions"].values()), runs=current["runs"], reason=reason or "subscription", request_id=request_id)
        else:
            packet["regions"] = [row for id, row in current["regions"].items() if row != self.previous["regions"].get(id)]
            packet["runs"] = {id: run for id, run in current["runs"].items() if run != self.previous["runs"].get(id)}
            packet["removed_run_ids"] = sorted(set(self.previous["runs"]) - set(current["runs"]))
        self.previous = current
        self.queue.put_nowait(packet)


def attach_region_stream(app, authorized):
    @app.websocket("/v1/regions/stream")
    async def stream(socket: WebSocket):
        if not authorized(socket.client.host, socket.headers, socket.scope["scheme"]):
            await socket.close(code=1008)
            return
        await socket.accept()
        authority = socket.app.state.authority
        listener = RegionalSubscription([])
        queue = listener.queue
        queue.put_nowait({"kind": "regions_ready", "schema_version": "1.0"})

        async def send():
            while True:
                try:
                    packet = await asyncio.wait_for(queue.get(), 5)
                except TimeoutError:
                    packet = {"kind": "heartbeat", "schema_version": "1.0"}
                if not authority.available():
                    await socket.close(code=1011)
                    return
                await socket.send_json(packet)

        sender = asyncio.create_task(send())
        try:
            while True:
                message = await socket.receive()
                if message["type"] == "websocket.disconnect":
                    break
                raw = message.get("text")
                if not isinstance(raw, str):
                    await socket.close(code=1003)
                    break
                if len(raw.encode()) > 65536:
                    await socket.close(code=1009)
                    break
                try:
                    command = RegionSubscription.model_validate_json(raw)
                    allowed = {row["id"] for row in configuration()["regions"]}
                    if not set(command.region_ids) <= allowed:
                        raise ValueError("unknown_region")
                    async with authority.lock:
                        # A new baseline supersedes any queued packets from the prior interest.
                        while not queue.empty():
                            queue.get_nowait()
                        listener.region_ids = sorted(command.region_ids)
                        listener.offer(authority, reset=True, reason=command.kind, request_id=command.request_id)
                        authority.region_listeners.add(listener)
                except (ValidationError, ValueError):
                    if not queue.full():
                        queue.put_nowait({"schema_version": "1.0", "kind": "regions_error", "reason_code": "invalid_subscription"})
        except (WebSocketDisconnect, RuntimeError):
            pass
        finally:
            authority.region_listeners.discard(listener)
            sender.cancel()
            with suppress(asyncio.CancelledError, WebSocketDisconnect, RuntimeError):
                await sender
