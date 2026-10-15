# Docker backend connection

The backend can run in Docker while the Godot game runs on the host. The container owns the same authoritative world and exposes its HTTP/WebSocket service through `127.0.0.1:8765`. The game keeps its normal local address and shared camera/state behavior.

## Start and connect

From the project folder, run:

```bash
bash scripts/launch.sh docker
```

This prepares the installed Linux Godot executable and a private session credential, builds the image, starts the backend, waits for its health check, verifies the host-published HTTP port and the actual Godot WebSocket adapter, then opens the game in backend mode. The WebSocket probe requests a snapshot; it does not change the world.

Docker Engine, the Compose plugin, Docker daemon access, Python 3 and the project's installed Linux x86_64 Godot executable are required. The image build needs access to the Python base image and package index. No host Python virtual environment, GPU passthrough, paid provider or model download is required for this Docker workflow. A native backend already using port 8765 must be stopped before starting its Docker replacement; save the world first if you want to keep it.

To manage the backend separately:

```bash
bash scripts/docker.sh up       # start and verify, without opening the game
bash scripts/docker.sh check    # verify host HTTP and live Godot WebSocket
bash scripts/docker.sh status
bash scripts/docker.sh logs
bash scripts/docker.sh down
```

Run `bash scripts/docker.sh connect` later to open the client with the existing session credential. `bash scripts/docker.sh config` prepares inputs and validates the Compose model without starting containers.

## Container and session

The image uses the actual installed, tested Godot executable, verifies its SHA-256 digest and version, and imports the project inside the image. It does not assume an unverified download URL or copy the host editor cache. The prepared executable is ignored by Git under `docker/.runtime/` and is included only in the Docker build context. The generated `backend.token` stays out of that context and the image.

The wrapper stores the local session token with mode 0600, passes it to the backend's runtime environment and to the host Godot process, and does not print it. Repeated preparation preserves it. Compose inspection exposes runtime environment values to Docker administrators; this is a local session credential, not a provider key. Do not use a real provider secret as this value.

Docker bridge requests arrive from a private network address rather than loopback. `AI_CIV_DEPLOYMENT=docker` enables those peers only with a mandatory credential of at least 32 characters. Public, unspecified and multicast peer addresses are rejected. Host/Origin checks still require local addresses. Native deployment keeps its existing loopback restriction. Forwarded proxy headers are disabled in the container listener.

Compose publishes only the localhost host port, uses an internal bridge network and mock inference, runs as the invoking user's numeric UID/GID, drops capabilities and uses a read-only filesystem with temporary storage. It mounts only `server/.state` for the shared authority lease and Milestone 9 durable SQLite checkpoint/event archive. It does not mount the Docker socket, home directory or provider credentials into the service. Restarting the container retains the committed world through this bind mount; deleting that directory removes persisted state. See [durable recovery](25_DURABLE_STATE_AND_REGIONAL_SUBSCRIPTIONS.md).

The lease prevents a second native/container backend for this project from owning another live world concurrently. World persistence still uses the client's existing save/load. Stopping or rebuilding the backend starts from the seed unless you restore a saved snapshot. The runtime state directory holds the lease, not an automatic world database.

## Validation and current limit

Docker Compose configuration validation passed. All **54 backend tests** passed, including authenticated bridge HTTP/WS, rejected unauthenticated/public peers, required container credentials, private credential preparation and the resolved Compose port/network configuration. Godot imported the live connection probe without project parse errors.

The managed environment rejects access to `/var/run/docker.sock` with `connect: operation not permitted`. The connection command was attempted and stopped at that boundary. Consequently the image has not been built or run here, and a live container/game connection is not claimed. The launch command above is ready for a terminal with Docker access. [Retained evidence](../artifacts/docker/README.md) distinguishes configuration/in-process checks from the blocked runtime attempt.

Docker references: [Compose services](https://docs.docker.com/reference/compose-file/services/), [internal networks](https://docs.docker.com/reference/compose-file/networks/), [published ports](https://docs.docker.com/engine/network/port-publishing/).
