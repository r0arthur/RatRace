#!/usr/bin/env bash
set -euo pipefail

docker_root="$(cd -- "$(dirname -- "${BASH_SOURCE[0]}")/.." && pwd)"
docker_runtime="$docker_root/docker/.runtime"
docker_token_file="$docker_runtime/backend.token"
cd "$docker_root"

prepare() {
    python3 "$docker_root/scripts/prepare_docker.py"
}

load_session() {
    if [[ ! -r "$docker_token_file" ]]; then
        echo "Docker session is not prepared. Run bash scripts/docker.sh prepare." >&2
        exit 1
    fi
    IFS= read -r AI_CIV_BACKEND_TOKEN < "$docker_token_file"
    export AI_CIV_BACKEND_TOKEN
    AI_CIV_DOCKER_UID="$(id -u)"
    AI_CIV_DOCKER_GID="$(id -g)"
    export AI_CIV_DOCKER_UID AI_CIV_DOCKER_GID
}

require_docker() {
    if ! command -v docker >/dev/null 2>&1; then
        echo "Docker is not installed." >&2
        exit 1
    fi
    if ! docker compose version >/dev/null; then
        echo "Cannot initialize Docker Compose. Run this command in a terminal with Docker access." >&2
        exit 1
    fi
    local docker_server_version
    if ! docker_server_version="$(docker info --format '{{.ServerVersion}}')" || [[ -z "$docker_server_version" ]]; then
        echo "Cannot access the Docker daemon. Run this command in a terminal with Docker access." >&2
        exit 1
    fi
}

compose() {
    docker compose --project-directory "$docker_root" -f "$docker_root/compose.yaml" "$@"
}

check_connection() {
    # Verify the host-published port before probing the real Godot WebSocket adapter.
    python3 - <<'PY'
import json
import os
from urllib.request import ProxyHandler, Request, build_opener
request = Request('http://127.0.0.1:8765/health', headers={'Authorization': 'Bearer ' + os.environ['AI_CIV_BACKEND_TOKEN']})
try:
    with build_opener(ProxyHandler({})).open(request, timeout=5) as response:
        if json.load(response).get('status') != 'ready':
            raise ValueError('Backend is not ready')
except Exception:
    raise SystemExit('Docker backend did not pass its authenticated host health check.') from None
print('Docker backend is ready on the published local port.')
PY
    WORLD_ADAPTER=remote bash "$docker_root/scripts/launch.sh" test-backend-connection
}

case "${1:-connect}" in
    prepare) prepare ;;
    config)
        prepare
        load_session
        compose config --quiet
        echo "Docker Compose configuration is valid."
        ;;
    up|connect)
        prepare
        load_session
        require_docker
        compose up --detach --build --wait --wait-timeout 60 backend
        check_connection
        if [[ "${1:-connect}" == connect ]]; then
            WORLD_ADAPTER=remote exec bash "$docker_root/scripts/launch.sh" remote
        fi
        ;;
    check)
        load_session
        require_docker
        check_connection
        ;;
    status|logs|down)
        load_session
        require_docker
        case "$1" in
            status) compose ps ;;
            logs) compose logs --tail 100 backend ;;
            down) compose down ;;
        esac
        ;;
    *) echo "Usage: $0 [prepare|config|up|connect|check|status|logs|down]" >&2; exit 2 ;;
esac
