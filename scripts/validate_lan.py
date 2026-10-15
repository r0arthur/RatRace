"""Join the executed TLS, policy and two-client LAN records without starting a listener."""
import hashlib
import json
from pathlib import Path
import ssl

ROOT = Path(__file__).resolve().parents[1]


def validate():
    output = ROOT / "artifacts/lan"
    record = json.loads((output / "two_clients.json").read_text())
    tls = json.loads((output / "tls.json").read_text())
    certificate = (output / "fixture.crt").read_bytes()
    fingerprint = hashlib.sha256(certificate).hexdigest()
    ssl.create_default_context(cadata=certificate.decode())
    assert record["network"]["certificate_sha256"] == fingerprint == (output / "certificate_sha256.txt").read_text()
    assert record["network"]["endpoint"] == "wss://192.168.50.10:8765/v1/worlds/district-zero/stream"
    assert record["network"]["allowed_peers"] == ["192.168.50.21/32", "192.168.50.10/32"]
    assert tls["encrypted_payload"] and tls["wrong_host_refused"] and tls["untrusted_certificate_refused"]
    assert tls["transport"] == "ssl.MemoryBIO" and not tls["tcp_tested"] and not record["tcp_tested"]
    operator, viewer = record["operator"], record["viewer"]
    assert operator["snapshot"] == viewer["snapshot"] and operator["authority_id"] == viewer["authority_id"]
    assert operator["session"]["can_mutate"] and not viewer["session"]["can_mutate"]
    assert record["viewer_denied"]["result"]["reason_code"] == "researcher_read_only"
    assert record["operator_team"]["members"] == record["viewer_team"]["members"]
    peers = record["operator_team"]["members"]
    assert len(peers) == 2 and len({p["slot"] for p in peers}) == 2
    assert {p["profile"]["researcher_id"] for p in peers} == {"researcher-lee", "researcher-sam"}
    assert len(record["departed"]["members"]) == 1 and record["regional_kind"] == "regions_baseline"
    assert '"token"' not in json.dumps(record) and "PRIVATE KEY" not in certificate.decode()
    print("PASS LAN evidence: certificate trust, encrypted memory transport, matching authenticated clients, roles, regional/team streams, departure; real TCP remains unverified")


if __name__ == "__main__": validate()
