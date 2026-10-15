FROM python:3.13-slim-bookworm

WORKDIR /app
ENV PYTHONDONTWRITEBYTECODE=1 \
    PYTHONUNBUFFERED=1 \
    AI_CIV_DEPLOYMENT=docker \
    GODOT_BIN=/usr/local/bin/godot \
    MODEL_PROVIDER=mock

COPY server/requirements.txt /app/server/requirements.txt
RUN pip install --no-cache-dir -r /app/server/requirements.txt

# Prepared from the installed, tested Linux engine; no unverified release download.
COPY --chmod=755 docker/.runtime/godot /usr/local/bin/godot
COPY docker/.runtime/godot.sha256 /tmp/godot.sha256
RUN sha256sum -c /tmp/godot.sha256 \
    && python -c 'import subprocess; assert subprocess.check_output(["godot", "--version"], text=True).startswith("4.7.2.stable.")'

COPY --chown=1000:1000 server /app/server
COPY --chown=1000:1000 config /app/config
COPY --chown=1000:1000 game /app/game
RUN mkdir -p /app/server/.state && chown 1000:1000 /app/server/.state
USER 1000:1000

# Generate the class/resource cache in this image, never copy the host editor cache.
RUN AI_CIV_SERVER_WORKER=1 \
    XDG_CONFIG_HOME=/tmp/godot-import \
    XDG_DATA_HOME=/tmp/godot-import \
    XDG_CACHE_HOME=/tmp/godot-import \
    godot --headless --path /app/game --editor --import --quit

EXPOSE 8765
CMD ["python", "-m", "server.docker_entrypoint"]
