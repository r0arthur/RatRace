"""One literal private endpoint, verified TLS, no proxies, redirects or target discovery."""
from contextlib import asynccontextmanager
import inspect
import logging
import socket
import ssl
import secrets
from urllib.parse import urlsplit
import httpx
from websockets.asyncio.client import connect
from websockets.exceptions import InvalidStatus, ConnectionClosed
from .lan_acceptance_report import endpoint, REASONS

PATHS = {"world": "/v1/worlds/district-zero/stream", "regions": "/v1/regions/stream", "presence": "/v1/team/stream", "chat": "/v1/team/chat/stream"}
OPERATION_SECONDS = 4
MAX_PACKET_BYTES = 16 * 1024 * 1024
MAX_HTTP_BYTES = 65536


class ProbeFailure(Exception):
    def __init__(self, code):
        self.code = code
        super().__init__(code)


def failure_code(error):
    if isinstance(error, ProbeFailure): return error.code if error.code in REASONS else "unknown_failure"
    if isinstance(error, ssl.SSLCertVerificationError): return "tls_verification"
    if isinstance(error, InvalidStatus) and error.response.status_code == 403: return "auth_refused"
    if isinstance(error, (OSError, TimeoutError, ConnectionClosed)): return "network_unavailable"
    return "unknown_failure"


class NoRedirect(connect):
    def process_redirect(self, exc):
        if isinstance(exc, InvalidStatus) and 300 <= exc.response.status_code < 400:
            return ProbeFailure("redirect_refused")
        return exc


class NetworkTransport:
    provenance = "real_network"

    def __init__(self, bundle):
        endpoint(bundle["endpoint"])
        self.bundle = bundle
        self.target = urlsplit(bundle["endpoint"])
        self.origin = "https://" + self.target.netloc
        self.source_ip = ""
        self.tls_version = ""
        self.context = ssl.create_default_context(cadata=bundle["certificate_pem"])
        self.context.minimum_version = ssl.TLSVersion.TLSv1_2
        self.quiet = logging.Logger("ratrace.acceptance.private", level=logging.CRITICAL + 1)
        self.quiet.propagate = False
        self.quiet.addHandler(logging.NullHandler())

    @asynccontextmanager
    async def open(self, channel, *, auth=True, bad_origin=False, trusted=True):
        if channel not in PATHS: raise ProbeFailure("invalid_packet")
        context = self.context if trusted else ssl.SSLContext(ssl.PROTOCOL_TLS_CLIENT)
        context.minimum_version = ssl.TLSVersion.TLSv1_2
        options = {"ssl": context, "additional_headers": {"Authorization": "Bearer " + self.bundle["token"]} if auth else {},
                   "origin": "https://wrong.invalid" if bad_origin else None, "compression": None,
                   "open_timeout": OPERATION_SECONDS, "close_timeout": 1, "ping_interval": None,
                   "max_size": MAX_PACKET_BYTES, "max_queue": 4, "family": socket.AF_INET, "logger": self.quiet}
        # websockets 13 has no automatic proxy support; later supported releases expose this option.
        if "proxy" in inspect.signature(connect).parameters: options["proxy"] = None
        uri = "wss://" + self.target.netloc + PATHS[channel]
        async with NoRedirect(uri, **options) as connection:
            peer = connection.transport.get_extra_info("peername")
            local = connection.transport.get_extra_info("sockname")
            tls = connection.transport.get_extra_info("ssl_object")
            from server.lan import private_address
            if not peer or peer[0] != self.target.hostname or peer[1] != self.target.port or not local or tls is None:
                raise ProbeFailure("peer_address")
            private_address(local[0])
            if self.source_ip and self.source_ip != local[0]: raise ProbeFailure("peer_address")
            self.source_ip = local[0]
            self.tls_version = tls.version()
            yield connection

    async def http_status(self, probe):
        headers = self.http_headers(probe)
        async with httpx.AsyncClient(verify=self.context, trust_env=False, follow_redirects=False,
                                     timeout=OPERATION_SECONDS, limits=httpx.Limits(max_connections=1)) as client:
            async with client.stream("GET", self.origin + "/v1/session", headers=headers) as response:
                if 300 <= response.status_code < 400: raise ProbeFailure("redirect_refused")
                size = 0
                async for chunk in response.aiter_raw():
                    size += len(chunk)
                    if size > MAX_HTTP_BYTES: raise ProbeFailure("packet_limit")
                return response.status_code

    def http_headers(self, probe):
        headers = {"Authorization": "Bearer " + self.bundle["token"]}
        if probe == "missing_credential": headers.clear()
        elif probe == "bad_credential": headers["Authorization"] = "Bearer " + secrets.token_urlsafe(48)
        elif probe == "wrong_host": headers["Host"] = "wrong.invalid:" + str(self.target.port)
        elif probe == "wrong_origin": headers["Origin"] = "https://wrong.invalid"
        else: raise ProbeFailure("invalid_packet")
        return headers


def websocket_refused(error):
    # A failed connection or certificate verification isn't proof of policy refusal.
    return isinstance(error, InvalidStatus) and error.response.status_code == 403
