#!/usr/bin/env bash
set -euo pipefail
backend_root="$(cd -- "$(dirname -- "${BASH_SOURCE[0]}")/.." && pwd)"
backend_python="$backend_root/server/.venv/bin/python"
cd "$backend_root"
case "${1:-run}" in
    setup)
        python3 -m venv "$backend_root/server/.venv"
        exec "$backend_python" -m pip install -r server/requirements-dev.txt
        ;;
    run)
        if [[ ! -x "$backend_python" ]]; then
            echo "Run bash scripts/backend.sh setup first." >&2
            exit 1
        fi
        exec "$backend_python" -m uvicorn server.app:app --host 127.0.0.1 --port 8765 --workers 1 --no-proxy-headers --ws-max-size 16777216
        ;;
    test) exec "$backend_python" -m pytest server/tests -q ;;
    *) echo "Usage: $0 [setup|run|test]" >&2; exit 2 ;;
esac
