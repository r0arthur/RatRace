"""Bounded local process pool; only the central worker owns domain mutations."""
import asyncio
from contextlib import suppress
import hashlib
import json
import time
import uuid
from .worker import ROOT, Worker


class RegionWorkers:
    def __init__(self):
        raw = (ROOT / "game/data/regional_simulation.json").read_bytes()
        config = json.loads(raw)
        self.digest = hashlib.sha256(raw + b"\n" + (ROOT / "game/data/capacity_simulation.json").read_bytes()).hexdigest()
        self.countries = tuple(row["id"] for row in config["countries"])
        self.regions = {row["id"]: row["country_id"] for row in config["regions"] if row["mode"] != "linked_core"}
        self.workers = {}
        self.restarts = dict.fromkeys(self.countries, 0)
        self.jobs = dict.fromkeys(self.countries, 0)
        self.failed = False
        self.committed_ticks = 0
        self.aborted_ticks = 0
        self.last_tick_ms = 0.0

    async def _start_country(self, country):
        worker = Worker("res://scripts/regions/regional_worker.gd", ("--country=" + country,), 65536, 5)
        self.workers[country] = worker
        ready = await worker.start()
        if ready.get("country_id") != country or ready.get("config_digest") != self.digest:
            raise RuntimeError("Regional worker configuration mismatch.")

    async def start(self):
        results = await asyncio.gather(*(self._start_country(country) for country in self.countries), return_exceptions=True)
        if any(isinstance(result, BaseException) for result in results):
            self.failed = True
            await self.close()
            raise RuntimeError("Regional workers could not start.")

    async def close(self):
        await asyncio.gather(*(worker.close() for worker in self.workers.values()))

    def status(self):
        return {"mode": "country_processes", "transport": "private_stdio", "failed": self.failed,
                "committed_ticks": self.committed_ticks, "aborted_ticks": self.aborted_ticks,
                "last_tick_ms": round(self.last_tick_ms, 2),
                "workers": [{"country_id": country, "region_count": sum(owner == country for owner in self.regions.values()),
                             "ready": country in self.workers and not self.workers[country].failed and
                                      self.workers[country].process is not None and self.workers[country].process.returncode is None,
                             "restarts": self.restarts[country], "completed_jobs": self.jobs[country]}
                            for country in self.countries]}

    async def _sample_country(self, country, frame, jobs):
        packet = {"stage_id": frame["stage_id"], "frame": frame["frame"], "sim_time": frame["sim_time"],
                  "country_id": country, "config_digest": self.digest, "jobs": jobs}
        # Replaying a pure calculation is safe. Mutating central RPCs are never retried.
        for attempt in range(2):
            try:
                response = await self.workers[country].call("sample", **packet)
                expected_fields = {"error", "stage_id", "frame", "sim_time", "country_id", "config_digest", "samples"}
                if (not isinstance(response, dict) or set(response) != expected_fields or response["error"] or
                        any(response[key] != packet[key] for key in ("stage_id", "frame", "sim_time", "country_id", "config_digest")) or
                        not isinstance(response["samples"], dict) or set(response["samples"]) != {job["id"] for job in jobs}):
                    raise RuntimeError("Unverified regional worker response.")
                self.jobs[country] += len(jobs)
                return response["samples"]
            except (RuntimeError, ValueError):
                if attempt:
                    raise RuntimeError("Regional worker recovery failed.") from None
                await self.workers[country].close()
                self.restarts[country] += 1
                await self._start_country(country)

    async def tick(self, central):
        if self.failed:
            raise RuntimeError("Regional worker pool is unavailable.")
        stage_id = str(uuid.uuid4())
        started = time.perf_counter()
        try:
            response = await central.call("stage_tick", stage_id=stage_id)
            while not response["error"] and not response["result"].get("done"):
                frame = response["result"]
                if frame.get("stage_id") != stage_id:
                    raise RuntimeError("Regional stage identity mismatch.")
                partitions = {}
                for job in frame["jobs"]:
                    if self.regions.get(job["region_id"]) != job["country_id"]:
                        raise RuntimeError("Regional job exceeds configured scope.")
                    partitions.setdefault(job["country_id"], []).append(job)
                # Settle every partition before aborting; no orphan request may enter a later tick.
                results = await asyncio.gather(*(self._sample_country(country, frame, jobs)
                                                for country, jobs in partitions.items()), return_exceptions=True)
                if any(isinstance(result, BaseException) for result in results):
                    raise RuntimeError("Regional calculation failed.")
                samples = {}
                for result in results:
                    if samples.keys() & result.keys():
                        raise RuntimeError("Duplicate regional samples.")
                    samples.update(result)
                response = await central.call("stage_samples", stage_id=stage_id, frame=frame["frame"], samples=samples)
            if response["error"]:
                raise RuntimeError("Regional sample verification failed.")
            return response
        except BaseException:
            self.failed = True
            self.aborted_ticks += 1
            # A dead/ambiguous central worker remains failed; never manufacture a replacement authority.
            with suppress(RuntimeError, ValueError):
                await asyncio.shield(central.call("stage_abort", stage_id=stage_id))
            raise
        finally:
            self.last_tick_ms = (time.perf_counter() - started) * 1000
