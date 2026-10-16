"""Build explicit parser/comparison fixtures from retained M22 ASGI observations.

All altered reports are test inputs, including those claiming real_network. This
does not execute network checks. Run deliberately after retaining the M22 evidence.
"""
from copy import deepcopy
import json
from pathlib import Path
from scripts.lan_acceptance_report import canonical, compare, digest, outcome, read_report, validate

ROOT = Path(__file__).resolve().parents[1]
OUTPUT = ROOT / "artifacts/acceptance_review"


def reseal(value):
    value = deepcopy(value)
    value.pop("checksum", None)
    value["outcome"] = outcome(value["checks"])
    value["checksum"] = digest(value)
    return value


def result(value, name, status, reason=""):
    row = next(c for c in value["checks"] if c["id"] == name)
    row.update(status=status, reason=reason)


def build():
    OUTPUT.mkdir(exist_ok=True)
    names = ("operator.json", "viewer.json", "preflight.json")
    # Regeneration keeps the original ASGI inputs even if other suites regenerate
    # M22 evidence with new run UUIDs/certificates while this corpus is in use.
    seed_dir = OUTPUT if all((OUTPUT / name).exists() for name in names) else ROOT / "artifacts/lan_acceptance"
    left, right, preflight = [read_report(seed_dir / name) for name in names]
    vectors, pairs = [], []

    def vector(name, value, accepted=True, *, raw=None):
        vectors.append({"name": name, "accepted": accepted, "raw": canonical(value).decode() if raw is None else raw})

    def changed(name, change, accepted=False, source=None):
        value = deepcopy(source or left)
        change(value)
        value = reseal(value)
        vector(name, value, accepted)
        return value

    def pair_case(name, change=lambda a, b: None):
        a, b = deepcopy(left), deepcopy(right)
        change(a, b)
        a, b = validate(reseal(a)), validate(reseal(b))
        pair = compare(a, b)
        pairs.append({"name": name, "left": a, "right": b, "pair": pair})
        return a, b, pair

    vector("actual_asgi_operator", left)
    vector("actual_asgi_viewer_pretty", right, raw=json.dumps(right, indent=2) + "\n")
    vector("actual_local_preflight", preflight)
    vector("actual_pair", compare(left, right))
    synthetic = changed("synthetic_provenance", lambda v: v.update(transport="synthetic"), True)
    failed = changed("honest_failed_client", lambda v: result(v, "chat", "failed", "deadline"), True)
    changed("maximum_counter", lambda v: v["scopes"][0].update(cursor=2147483647), True)
    changed("minimum_private_port", lambda v: v.update(endpoint="wss://10.0.0.1:1024/v1/worlds/district-zero/stream"), True)
    changed("maximum_private_port", lambda v: v.update(endpoint="wss://172.31.255.254:65535/v1/worlds/district-zero/stream"), True)
    missing_default = deepcopy(left)
    del missing_default["scopes"][1]["snapshot_digest"]
    vector("python_scope_default", missing_default)
    vector("escaped_key", left, raw=canonical(left).decode().replace('"run_id":', '"run_\\u0069d":', 1))

    changes = {
        "unknown_root_field": lambda v: v.update(token="fixture-rejected-field"),
        "unknown_profile_field": lambda v: v["researcher"].update(can_mutate=True),
        "unknown_scope_field": lambda v: v["scopes"][0].update(session_id="fixture"),
        "unknown_check_field": lambda v: v["checks"][0].update(details="fixture"),
        "bad_version": lambda v: v.update(schema_version="2.0"),
        "bad_kind": lambda v: v.update(kind="team_session_report"),
        "bad_authenticity": lambda v: v.update(authenticity="signed"),
        "bad_role": lambda v: v["researcher"].update(role="admin"),
        "self_peer": lambda v: v.update(peer_id=v["researcher"]["researcher_id"]),
        "unbounded_node": lambda v: v.update(node_label="x" * 33),
        "bad_identity": lambda v: v["researcher"].update(researcher_id="[url]operator[/url]"),
        "newline_identity": lambda v: v["researcher"].update(researcher_id=v["researcher"]["researcher_id"] + "\n"),
        "newline_node": lambda v: v.update(node_label=v["node_label"] + "\n"),
        "newline_endpoint": lambda v: v.update(endpoint=v["endpoint"] + "\n"),
        "newline_report_id": lambda v: v.update(report_id=v["report_id"] + "\n"),
        "newline_certificate": lambda v: v.update(certificate_sha256=v["certificate_sha256"] + "\n"),
        "newline_authority": lambda v: v["scopes"][0].update(authority_id=v["scopes"][0]["authority_id"] + "\n"),
        "missing_peer_nonce": lambda v: v.update(peer_report_id=""),
        "public_endpoint": lambda v: v.update(endpoint="wss://8.8.8.8:8765/v1/worlds/district-zero/stream"),
        "loopback_endpoint": lambda v: v.update(endpoint="wss://127.0.0.1:8765/v1/worlds/district-zero/stream"),
        "dns_endpoint": lambda v: v.update(endpoint="wss://host.invalid:8765/v1/worlds/district-zero/stream"),
        "endpoint_credentials": lambda v: v.update(endpoint="wss://user:pass@192.168.50.10:8765/v1/worlds/district-zero/stream"),
        "endpoint_query": lambda v: v.update(endpoint=v["endpoint"] + "?token=fixture"),
        "noncanonical_address": lambda v: v.update(endpoint="wss://192.168.050.10:8765/v1/worlds/district-zero/stream"),
        "noncanonical_port": lambda v: v.update(endpoint="wss://192.168.50.10:08765/v1/worlds/district-zero/stream"),
        "privileged_port": lambda v: v.update(endpoint="wss://192.168.50.10:443/v1/worlds/district-zero/stream"),
        "asgi_network_source": lambda v: v.update(source_ip="192.168.50.11"),
        "asgi_tls_claim": lambda v: result(v, "trusted_tls", "passed"),
        "tls_refusal_claim": lambda v: result(v, "untrusted_certificate", "passed"),
        "manual_promotion": lambda v: result(v, "physical_two_machines", "passed"),
        "external_peer_promotion": lambda v: result(v, "unlisted_peer", "passed"),
        "unknown_reason": lambda v: result(v, "chat", "failed", "arbitrary"),
        "pass_with_reason": lambda v: result(v, "chat", "passed", "deadline"),
        "fail_without_reason": lambda v: result(v, "chat", "failed"),
        "missing_check": lambda v: v["checks"].pop(),
        "duplicate_check": lambda v: v["checks"].__setitem__(1, deepcopy(v["checks"][0])),
        "reordered_checks": lambda v: v["checks"].reverse(),
        "duplicate_channel": lambda v: v["scopes"].__setitem__(1, deepcopy(v["scopes"][0])),
        "missing_positive_scope": lambda v: v["scopes"].pop(),
        "missing_reconnect_scope": lambda v: v["reconnect_scopes"].pop(),
        "bad_scope_join": lambda v: v["scopes"][1].update(generation=1),
        "bad_world_digest": lambda v: v["scopes"][0].update(snapshot_digest=""),
        "nonworld_digest": lambda v: v["scopes"][1].update(snapshot_digest="a" * 64),
        "negative_counter": lambda v: v["scopes"][0].update(cursor=-1),
        "counter_overflow": lambda v: v["scopes"][0].update(cursor=2147483648),
        "boolean_counter": lambda v: v["scopes"][0].update(cursor=True),
        "float_counter": lambda v: v["scopes"][0].update(cursor=0.0),
        "null_scopes": lambda v: v.update(scopes=None),
    }
    for name, change in changes.items(): changed(name, change)
    vector("checksum_corruption", dict(left, checksum="0" * 64), False)
    vector("outcome_laundering", dict(left, outcome="passed"), False)
    raw = canonical(left).decode()
    vector("duplicate_root", None, False, raw=raw[:-1] + ',"run_id":"' + left["run_id"] + '"}')
    vector("duplicate_escaped_key", None, False, raw=raw[:-1] + ',"run_\\u0069d":"' + left["run_id"] + '"}')
    vector("duplicate_nested_key", None, False, raw=raw.replace('"role":"operator"', '"role":"operator","role":"operator"'))
    vector("trailing_comma", None, False, raw=raw[:-1] + ",}")
    vector("extra_document", None, False, raw=raw + "{}")
    vector("exponent_counter", None, False, raw=raw.replace('"cursor":0', '"cursor":0e0', 1))
    vector("leading_zero_counter", None, False, raw=raw.replace('"cursor":0', '"cursor":00', 1))
    vector("huge_integer_before_normalization", None, False, raw=raw.replace('"cursor":0', '"cursor":' + "9" * 300, 1))
    vector("negative_zero_integer", None, True, raw=raw.replace('"cursor":0', '"cursor":-0', 1))
    vector("over_depth", None, False, raw="[" * 50 + "0" + "]" * 50)
    vector("oversized", None, False, raw=" " * 32769)
    vector("not_json", None, False, raw="not a report")
    vector("array_root", [], False)
    vector("null_root", None, False)

    pair_case("actual_asgi_pair")
    pair_case("different_run", lambda a, b: b.update(run_id="b" * 32))
    pair_case("different_certificate", lambda a, b: b.update(certificate_sha256="b" * 64))
    pair_case("different_endpoint", lambda a, b: b.update(endpoint="wss://192.168.50.12:8765/v1/worlds/district-zero/stream"))
    pair_case("same_role", lambda a, b: b["researcher"].update(role="operator"))
    pair_case("missing_reciprocity", lambda a, b: b.update(peer_report_id="d" * 32))
    pair_case("different_node", lambda a, b: b.update(node_label=a["node_label"]))
    pair_case("digest_conflict", lambda a, b: b["scopes"][0].update(snapshot_digest="b" * 64))
    pair_case("different_revision", lambda a, b: b["scopes"][0].update(cursor=2147483647))
    pair_case("reconnect_failure", lambda a, b: result(b, "reconnect_chat", "failed", "deadline"))
    pair_case("reconnect_scope_change", lambda a, b: b["reconnect_scopes"][1].update(generation=1))
    pair_case("failed_client", lambda a, b: result(b, "chat", "failed", "deadline"))
    pair_case("pending_client", lambda a, b: result(b, "chat", "not_run", "not_attempted"))
    pair_case("synthetic_pair", lambda a, b: (a.update(transport="synthetic"), b.update(transport="synthetic")))

    def claimed_network(a, b):
        for index, value in enumerate((a, b)):
            value.update(transport="real_network", source_ip="192.168.50." + str(11 + index), tls_version="TLSv1.3")
            result(value, "trusted_tls", "passed")
            result(value, "untrusted_certificate", "passed")
    network_left, network_right, network_pair = pair_case("fixture_claimed_network", claimed_network)
    vector("fixture_claimed_network_client", network_left)
    vector("fixture_claimed_network_pair", network_pair)
    pair_case("fixture_same_network_source", lambda a, b: (claimed_network(a, b), b.update(source_ip=a["source_ip"])))
    changed("claimed_network_missing_tls", lambda v: v.update(tls_version=""), source=network_left)
    changed("claimed_network_public_source", lambda v: v.update(source_ip="8.8.8.8"), source=network_left)
    bad_pair = reseal(dict(compare(left, right), left_report_id="c" * 32))
    vector("pair_shape_valid_wrong_sources", bad_pair)
    promoted_pair = deepcopy(compare(left, right))
    result(promoted_pair, "physical_two_machines", "passed")
    vector("pair_manual_promotion", reseal(promoted_pair), False)

    for name, value in {"operator": left, "viewer": right, "pair": compare(left, right), "preflight": preflight, "synthetic_fixture": synthetic, "failed_fixture": failed,
                        "fixture_claimed_network_operator": network_left, "fixture_claimed_network_viewer": network_right, "fixture_claimed_network_pair": network_pair, "wrong_sources_fixture": bad_pair, "corrupt_fixture": dict(left, checksum="0" * 64)}.items():
        (OUTPUT / (name + ".json")).write_text(json.dumps(value, indent=2) + "\n")
    (OUTPUT / "vectors.json").write_text(json.dumps({"provenance": "Parser/comparison test fixtures derived from retained ASGI observations; altered and real_network inputs are fabricated test cases, not network evidence.", "vectors": vectors, "comparisons": pairs}, indent=2) + "\n")
    print(f"Built {len(vectors)} parser vectors and {len(pairs)} Python comparison oracles; no network executed.")


if __name__ == "__main__":
    build()
