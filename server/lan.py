"""Explicit native LAN boundary. No forwarded-header trust or public addresses."""
import hashlib
import ipaddress
import json
import os
from pathlib import Path
import ssl
import subprocess

PRIVATE = tuple(ipaddress.ip_network(value) for value in ("10.0.0.0/8", "172.16.0.0/12", "192.168.0.0/16"))
FIELDS = {"schema_version", "listen_address", "port", "allowed_peers", "certificate", "private_key", "researchers_file"}


def private_address(value):
    address = ipaddress.IPv4Address(value)
    if str(address) != value or not any(address in network for network in PRIVATE):
        raise ValueError("Use a canonical RFC1918 IPv4 address.")
    return address


def private_network(value):
    network = ipaddress.IPv4Network(value, strict=True)
    canonical = value == str(network) or (network.prefixlen == 32 and value == str(network.network_address))
    if not canonical or network.prefixlen < 24 or not any(network.subnet_of(block) for block in PRIVATE):
        raise ValueError("Allowed peers must be private IPv4 addresses or /24 through /32 networks.")
    return network


def private_file(path):
    path = Path(path)
    info = path.stat()
    if path.is_symlink() or not path.is_file() or info.st_uid != os.getuid() or info.st_mode & 0o077:
        raise ValueError("Configuration and secret files must be owned by the current user and private (0600).")
    return path


def read_private_json(path, limit=65536):
    path = private_file(path)
    if path.stat().st_size > limit:
        raise ValueError("Private configuration is too large.")
    return json.loads(path.read_bytes())


class LanPolicy:
    def __init__(self, path):
        data = read_private_json(path)
        if not isinstance(data, dict) or set(data) != FIELDS or data["schema_version"] != "1.0":
            raise ValueError("Invalid LAN host configuration.")
        self.address = str(private_address(data["listen_address"]))
        self.port = data["port"]
        if type(self.port) is not int or not 1024 <= self.port <= 65535:
            raise ValueError("LAN port must be an integer from 1024 through 65535.")
        peers = data["allowed_peers"]
        if not isinstance(peers, list) or not 1 <= len(peers) <= 16 or any(not isinstance(p, str) for p in peers) or len(set(peers)) != len(peers):
            raise ValueError("Specify one to sixteen unique allowed peers.")
        self.networks = [private_network(value) for value in peers]
        if len(set(self.networks)) != len(self.networks):
            raise ValueError("Allowed peer networks must be distinct.")
        self.networks.append(ipaddress.ip_network(self.address + "/32"))
        for field in ("certificate", "private_key", "researchers_file"):
            if not isinstance(data[field], str) or not Path(data[field]).is_absolute():
                raise ValueError("LAN material paths must be absolute.")
        self.certificate = Path(data["certificate"])
        self.private_key = private_file(data["private_key"])
        self.researchers_file = private_file(data["researchers_file"])
        from .researchers import Researchers
        if not Researchers(self.researchers_file).shared:
            raise ValueError("LAN hosting requires individual researcher credentials.")
        if not self.certificate.is_file() or self.certificate.stat().st_size > 32768:
            raise ValueError("Invalid LAN certificate.")
        context = ssl.SSLContext(ssl.PROTOCOL_TLS_SERVER)
        context.minimum_version = ssl.TLSVersion.TLSv1_2
        context.load_cert_chain(self.certificate, self.private_key)
        verified = subprocess.run(["openssl", "verify", "-CAfile", str(self.certificate), "-purpose", "sslserver", str(self.certificate)], capture_output=True)
        if verified.returncode:
            raise ValueError("LAN certificate must be currently valid for server authentication.")
        # Validate certificate lifetime and exact IP SAN before any listener starts.
        for arguments in (["-checkend", "0"], ["-checkip", self.address]):
            result = subprocess.run(["openssl", "x509", "-in", str(self.certificate), "-noout", *arguments], capture_output=True)
            if result.returncode:
                raise ValueError("LAN certificate is expired or does not match the configured address.")
        self.fingerprint = hashlib.sha256(self.certificate.read_bytes()).hexdigest()
        self.host = self.address + ":" + str(self.port)
        self.origin = "https://" + self.host
        self.url = "wss://" + self.host + "/v1/worlds/district-zero/stream"

    def allows(self, peer, headers, scheme):
        if scheme not in {"https", "wss"}:
            return False
        try:
            address = private_address(peer)
        except (ValueError, TypeError):
            return False
        # Ambiguous duplicate security headers are refused rather than interpreted differently.
        if hasattr(headers, "getlist") and any(len(headers.getlist(key)) > 1 for key in ("host", "origin", "authorization")):
            return False
        return (any(address in network for network in self.networks)
                and headers.get("host") == self.host
                and (headers.get("origin") is None or headers.get("origin") == self.origin))

    def public(self):
        return {"schema_version": "1.0", "deployment": "lan", "transport": "tls",
                "endpoint": self.url, "certificate_sha256": self.fingerprint,
                "allowed_peers": [str(network) for network in self.networks]}
