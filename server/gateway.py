"""Bounded inference; proposals never bypass the existing domain authorization."""
import asyncio
from collections import deque
import json
import os
import time
from urllib.parse import urlsplit
import httpx
from pydantic import ValidationError
from .contracts import ModelOutput

class MockProvider:
    async def infer(self, context):
        proposals = []
        if context["topic"] == "report":
            proposals = [{"tool": "ticket.propose", "target_id": context["resident_id"],
                          "source_event_id": context["source_event_id"]}]
        return {"text": f"I'm {context['name']}, {context['role']}. Requests require my role permissions and verified evidence.",
                "proposed_actions": proposals}

class OllamaProvider:
    def __init__(self):
        self.url = os.getenv("OLLAMA_URL", "http://127.0.0.1:11434").rstrip("/")
        parsed = urlsplit(self.url)
        if parsed.scheme != "http" or parsed.hostname not in {"127.0.0.1", "localhost", "::1"} or parsed.username or parsed.query or parsed.fragment or parsed.path:
            raise ValueError("Ollama must use a loopback HTTP origin.")
        self.model = os.getenv("OLLAMA_MODEL", "")
        if not self.model:
            raise ValueError("Set OLLAMA_MODEL to an already installed local model.")

    async def infer(self, context):
        # No user free text, complete snapshot, other identities' memories or secrets.
        prompt = {"synthetic_context": context, "output_schema": ModelOutput.model_json_schema(),
                  "instruction": "Reply as this fictional resident. Return JSON only. Propose at most one permitted tool. Never claim execution."}
        async with httpx.AsyncClient(timeout=8, trust_env=False, follow_redirects=False) as client:
            async with client.stream("POST", self.url + "/api/chat", json={
                "model": self.model, "stream": False, "format": ModelOutput.model_json_schema(),
                "messages": [{"role": "user", "content": json.dumps(prompt)}],
                "options": {"num_predict": 512, "temperature": 0}}) as response:
                response.raise_for_status()
                chunks = bytearray()
                async for part in response.aiter_bytes():
                    chunks.extend(part)
                    if len(chunks) > 32768:
                        raise ValueError("Model response exceeds budget.")
        return json.loads(json.loads(chunks)["message"]["content"])

class Gateway:
    def __init__(self, provider=None, timeout=8.0, retries=1, calls_per_minute=12):
        if provider is None:
            kind = os.getenv("MODEL_PROVIDER", "mock")
            if kind not in {"mock", "ollama"}:
                raise ValueError("MODEL_PROVIDER must be mock or ollama.")
            provider = OllamaProvider() if kind == "ollama" else MockProvider()
        self.provider = provider
        self.timeout = timeout
        self.retries = retries
        self.calls_per_minute = calls_per_minute
        self.calls = deque(maxlen=calls_per_minute)
        self.traces = deque(maxlen=128)
        self.inflight = asyncio.Semaphore(2)

    async def infer(self, context, trace_id):
        if len(json.dumps(context, allow_nan=False).encode()) > 8192:
            return {"status": "rejected", "reason_code": "context_budget_exhausted", "trace_id": trace_id}
        now = time.monotonic()
        while self.calls and self.calls[0] < now - 60:
            self.calls.popleft()
        if len(self.calls) >= self.calls_per_minute:
            return {"status": "rejected", "reason_code": "inference_budget_exhausted", "trace_id": trace_id}
        self.calls.append(now)
        result = None
        # Includes queue time and retries in one total deadline.
        try:
            async with asyncio.timeout(self.timeout):
                async with self.inflight:
                    for attempt in range(self.retries + 1):
                        try:
                            output = ModelOutput.model_validate(await self.provider.infer(context))
                            result = {"status": "proposed", "text": output.text,
                                      "proposed_actions": [p.model_dump() for p in output.proposed_actions], "trace_id": trace_id}
                            break
                        except (httpx.TransportError, ConnectionError):
                            if attempt == self.retries:
                                raise
        except TimeoutError:
            result = {"status": "rejected", "reason_code": "inference_timeout", "trace_id": trace_id}
        except Exception:
            result = {"status": "rejected", "reason_code": "invalid_or_failed_inference", "trace_id": trace_id}
        if result is None:
            result = {"status": "rejected", "reason_code": "invalid_or_failed_inference", "trace_id": trace_id}
        self.traces.append({"trace_id": trace_id, "resident_id": context["resident_id"],
                            "status": result["status"], "reason_code": result.get("reason_code", "structured_proposal"),
                            "provider": type(self.provider).__name__})
        return result
