"""Prepare a private host and individual portable LAN client bundles. Never print credentials."""
import argparse
import hashlib
import json
import os
from pathlib import Path
import ssl
import subprocess
import sys

ROOT = Path(__file__).resolve().parents[1]
sys.path.insert(0, str(ROOT))
from server.lan import LanPolicy, private_address, private_network, read_private_json
from server.researchers import Researchers


def write_private(path, data):
    descriptor = os.open(path, os.O_WRONLY | os.O_CREAT | os.O_EXCL, 0o600)
    with os.fdopen(descriptor, "w") as stream:
        json.dump(data, stream, indent=2)
        stream.write("\n")


def setup(directory, address, peers, port=8765):
    private_address(address)
    if type(port) is not int or not 1024 <= port <= 65535:
        raise ValueError("Choose a port from 1024 through 65535.")
    if not 1 <= len(peers) <= 16 or len(set(peers)) != len(peers):
        raise ValueError("Supply one to sixteen distinct --allow entries.")
    for peer in peers:
        private_network(peer)
    directory = directory.resolve()
    directory.mkdir(parents=True, exist_ok=True, mode=0o700)
    if directory.is_symlink() or directory.stat().st_mode & 0o077:
        raise ValueError("LAN setup directory must be private (0700).")
    config = directory / "host.json"
    if config.exists():
        policy = LanPolicy(config)
        if policy.address != address or policy.port != port or [str(n) for n in policy.networks[:-1]] != [str(private_network(p)) for p in peers]:
            raise ValueError("Existing host configuration differs; use a new private directory.")
        return config
    # Existing material is never silently replaced, including after interrupted setup.
    if any((directory / name).exists() for name in ("server.key", "server.crt", "researchers.json")):
        raise ValueError("Incomplete setup exists; inspect it or choose a new private directory.")
    from scripts.shared_session import prepare
    prepare(directory / "researchers.json")
    key, certificate = directory / "server.key", directory / "server.crt"
    # The certificate is the private team's trust anchor, delivered out of band.
    subprocess.run(["openssl", "req", "-x509", "-newkey", "rsa:3072", "-sha256", "-nodes", "-days", "365",
                    "-keyout", str(key), "-out", str(certificate), "-subj", "/CN=AI Civilization LAN",
                    "-addext", "subjectAltName=IP:" + address, "-addext", "basicConstraints=critical,CA:TRUE",
                    "-addext", "keyUsage=critical,digitalSignature,keyEncipherment,keyCertSign",
                    "-addext", "extendedKeyUsage=serverAuth"], check=True, capture_output=True)
    key.chmod(0o600)
    write_private(config, {"schema_version": "1.0", "listen_address": address, "port": port,
                          "allowed_peers": peers, "certificate": str(certificate), "private_key": str(key),
                          "researchers_file": str(directory / "researchers.json")})
    policy = LanPolicy(config)
    clients = directory / "clients"
    clients.mkdir(mode=0o700)
    for person, token in Researchers(policy.researchers_file).entries:
        write_private(clients / (person.id + ".json"), {
            "schema_version": "1.0", "endpoint": policy.url, "researcher": person.public(), "token": token,
            "certificate_pem": certificate.read_text(), "certificate_sha256": policy.fingerprint})
    return config


def client_bundle(path):
    data = read_private_json(path)
    if not isinstance(data, dict) or set(data) != {"schema_version", "endpoint", "researcher", "token", "certificate_pem", "certificate_sha256"} or data["schema_version"] != "1.0":
        raise ValueError("Invalid individual client bundle.")
    from urllib.parse import urlsplit
    endpoint = urlsplit(data["endpoint"])
    private_address(endpoint.hostname)
    if (endpoint.scheme != "wss" or endpoint.username is not None or endpoint.password is not None
            or endpoint.query or endpoint.fragment or endpoint.path != "/v1/worlds/district-zero/stream"
            or endpoint.port is None or not 1024 <= endpoint.port <= 65535
            or data["endpoint"] != "wss://" + endpoint.hostname + ":" + str(endpoint.port) + endpoint.path):
        raise ValueError("Client requires a canonical private WSS endpoint.")
    profile = data["researcher"]
    if not isinstance(profile, dict) or set(profile) != {"mode", "researcher_id", "display_name", "role", "can_mutate"} or profile["mode"] != "shared" or type(profile["can_mutate"]) is not bool or profile["can_mutate"] != (profile["role"] == "operator"):
        raise ValueError("Invalid client profile.")
    # Reuse the authoritative account contract without writing another credential file.
    import re
    if (not isinstance(profile["researcher_id"], str) or not re.fullmatch(r"researcher-[a-z0-9-]{1,40}", profile["researcher_id"])
            or profile["role"] not in {"operator", "viewer"} or not isinstance(profile["display_name"], str)
            or not 1 <= len(profile["display_name"]) <= 60 or any(ord(c) < 32 for c in profile["display_name"])
            or not isinstance(data["token"], str) or not re.fullmatch(r"[A-Za-z0-9_-]{32,128}", data["token"])):
        raise ValueError("Invalid individual credential.")
    pem = data["certificate_pem"]
    if not isinstance(pem, str) or len(pem) > 32768 or hashlib.sha256(pem.encode()).hexdigest() != data["certificate_sha256"]:
        raise ValueError("Certificate fingerprint does not match the client bundle.")
    ssl.create_default_context(cadata=pem)
    return data


def client_preflight(path):
    """Validate local files only. Return a closed public projection, never credentials."""
    data = client_bundle(path)
    return {"schema_version": "1.0", "kind": "lan_client_preflight", "scope": "local_files_only",
            "endpoint": data["endpoint"], "researcher": data["researcher"],
            "certificate_sha256": data["certificate_sha256"], "configuration_valid": True,
            "live_lan_acceptance": "unverified"}


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    sub = parser.add_subparsers(dest="command", required=True)
    prepare = sub.add_parser("setup")
    prepare.add_argument("--host", required=True)
    prepare.add_argument("--allow", action="append", required=True)
    prepare.add_argument("--port", type=int, default=8765)
    prepare.add_argument("--directory", type=Path, default=ROOT / "server/.state/lan")
    for command in ("host", "check", "client", "client-check"):
        child = sub.add_parser(command)
        child.add_argument("path", type=Path)
    args = parser.parse_args()
    if args.command == "setup":
        config = setup(args.directory, args.host, args.allow, args.port)
        print("LAN host prepared: " + str(config))
        print("Deliver only the selected individual bundle from clients/ using a trusted private channel.")
        return
    if args.command in {"host", "check"}:
        policy = LanPolicy(args.path)
        print("LAN TLS endpoint: " + policy.url + "\nCertificate SHA256 (PEM): " + policy.fingerprint, flush=True)
        if args.command == "check":
            print("Local host files validated. Live two-machine LAN acceptance remains unverified.")
            return
        environment = dict(os.environ, AI_CIV_DEPLOYMENT="lan", AI_CIV_LAN_CONFIG=str(args.path.resolve()),
                           AI_CIV_RESEARCHERS_FILE=str(policy.researchers_file))
        os.chdir(ROOT)
        python = str(ROOT / "server/.venv/bin/python")
        os.execve(python, [python, "-m", "server.lan_entrypoint"], environment)
    if args.command == "client-check":
        print(json.dumps(client_preflight(args.path), indent=2))
        return
    data = client_bundle(args.path)
    # Public certificate is stored beside the private bundle, never in game assets.
    cert = args.path.resolve().parent / ("trusted-" + data["certificate_sha256"] + ".crt")
    if not cert.exists():
        fd = os.open(cert, os.O_WRONLY | os.O_CREAT | os.O_EXCL, 0o600)
        with os.fdopen(fd, "w") as stream: stream.write(data["certificate_pem"])
    if hashlib.sha256(cert.read_bytes()).hexdigest() != data["certificate_sha256"]:
        raise ValueError("Existing trusted certificate has changed.")
    environment = dict(os.environ, AI_CIV_BACKEND_URL=data["endpoint"], AI_CIV_BACKEND_TOKEN=data["token"],
                       AI_CIV_BACKEND_CA_CERT=str(cert), AI_CIV_BACKEND_CA_SHA256=data["certificate_sha256"])
    environment.pop("AI_CIV_RESEARCHERS_FILE", None)
    print("Opening " + data["researcher"]["display_name"] + " / " + data["researcher"]["role"], flush=True)
    os.execve("/bin/bash", ["bash", str(ROOT / "scripts/launch.sh"), "remote"], environment)


if __name__ == "__main__":
    try:
        main()
    except (ValueError, OSError, KeyError, TypeError, subprocess.CalledProcessError):
        raise SystemExit("LAN configuration could not be used. Check private permissions, address, peers and certificate; existing material is preserved.") from None
