"""Authenticated readiness check; no credential or response body is printed."""
import json
import os
from urllib.request import ProxyHandler, Request, build_opener

def main():
    token = os.environ.get("AI_CIV_BACKEND_TOKEN", "")
    if not token:
        return 1
    request = Request("http://127.0.0.1:8765/health", headers={"Authorization": "Bearer " + token})
    try:
        with build_opener(ProxyHandler({})).open(request, timeout=3) as response:
            return 0 if json.load(response).get("status") == "ready" else 1
    except Exception:
        return 1

if __name__ == "__main__":
    raise SystemExit(main())
