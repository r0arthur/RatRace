"""Run the existing deterministic kernels once, in a server-owned headless worker."""
import asyncio
import json
import os
from pathlib import Path
import shutil
import struct
import tempfile

ROOT = Path(__file__).resolve().parents[1]
MAX_BYTES = 16 * 1024 * 1024

def godot_binary() -> str:
    configured = os.getenv("GODOT_BIN")
    candidates = [configured] if configured else [shutil.which("godot"), shutil.which("godot4"), str(Path.home() / ".local/bin/godot")]
    for path in candidates:
        if path and os.access(path, os.X_OK):
            return path
    raise RuntimeError("Godot is required by the backend. Set GODOT_BIN to its executable.")

class Worker:
    def __init__(self, script="res://scripts/core/backend_worker.gd", arguments=(), max_bytes=MAX_BYTES, timeout=15):
        self.process = None
        self.lock = asyncio.Lock()
        self.storage = tempfile.TemporaryDirectory(prefix="civilization-worker-")
        self.stderr_task = None
        self.failed = False
        self.script, self.arguments = script, arguments
        self.max_bytes, self.timeout = max_bytes, timeout

    async def start(self):
        # Provider credentials are deliberately absent from the worker environment.
        env = {"PATH": os.defpath, "HOME": str(Path.home()), "AI_CIV_SERVER_WORKER": "1",
               "XDG_CONFIG_HOME": self.storage.name, "XDG_DATA_HOME": self.storage.name, "XDG_CACHE_HOME": self.storage.name}
        self.process = await asyncio.create_subprocess_exec(
            godot_binary(), "--headless", "--path", str(ROOT / "game"),
            "--script", self.script, "--", *self.arguments,
            stdin=asyncio.subprocess.PIPE, stdout=asyncio.subprocess.PIPE,
            stderr=asyncio.subprocess.PIPE, env=env, limit=self.max_bytes + 1024)
        self.stderr_task = asyncio.create_task(self._drain_stderr())
        ready = await asyncio.wait_for(self._read(), 20)
        if not ready.get("ready"):
            raise RuntimeError("Simulation worker could not load its seed.")
        return ready

    async def _drain_stderr(self):
        while await self.process.stderr.readline():
            pass  # Never echo host paths, environment or provider output to clients.

    async def _read(self):
        while line := await self.process.stdout.readline():
            if line.startswith(b"RPC:"):
                return json.loads(line[4:])
        raise RuntimeError("Simulation worker disconnected.")

    async def call(self, op: str, **payload):
        async with self.lock:
            if self.failed or self.process is None or self.process.returncode is not None:
                raise RuntimeError("Simulation authority is unavailable.")
            data = json.dumps({"op": op, **payload}, allow_nan=False, separators=(",", ":")).encode()
            if len(data) > self.max_bytes:
                raise ValueError("Packet too large.")
            try:
                self.process.stdin.write(struct.pack(">I", len(data)) + data)
                await self.process.stdin.drain()
                return await asyncio.wait_for(self._read(), self.timeout)
            except asyncio.CancelledError:
                self.failed = True
                raise
            except (TimeoutError, RuntimeError, ConnectionError, ValueError):
                # An ambiguous commit must never be replayed into a replacement world.
                self.failed = True
                raise RuntimeError("Simulation authority is unavailable.") from None

    async def close(self):
        if self.process is not None and self.process.returncode is None:
            self.process.stdin.close()
            try:
                await asyncio.wait_for(self.process.wait(), 2)
            except TimeoutError:
                self.process.kill()
                await self.process.wait()
        if self.stderr_task:
            await self.stderr_task
        self.storage.cleanup()
