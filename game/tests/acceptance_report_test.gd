extends Node

const Seed = preload("res://scripts/data/world_seed.gd")
var checks := 0
var failures := 0

func check(ok: bool, description: String) -> void:
	checks += 1
	if ok: print("PASS ", description)
	else:
		failures += 1
		push_error("FAIL " + description)

func _ready() -> void:
	WorldService.set_paused(true)
	var output: String = ProjectSettings.globalize_path("res://") + "../artifacts/acceptance_review/"
	var corpus: Dictionary = Seed.read_json(output + "vectors.json")
	var observed: Array = []
	for vector: Dictionary in corpus.vectors:
		var parsed := AcceptanceReport.decode(vector.raw.to_utf8_buffer())
		var accepted: bool = parsed.error.is_empty()
		check(accepted == vector.accepted, "cross-runtime parser: " + vector.name)
		observed.append({"name": vector.name, "accepted": accepted})
	var comparisons: Array = []
	for case: Dictionary in corpus.comparisons:
		var left: Dictionary = TeamSessionReport.normalize(case.left)
		var right: Dictionary = TeamSessionReport.normalize(case.right)
		var expected: Dictionary = TeamSessionReport.normalize(case.pair)
		var actual := AcceptanceReport.compare(left, right)
		check(actual == expected, "Python comparison oracle: " + case.name)
		var reviewed := AcceptanceReport.review([right, expected, left])
		check(reviewed.error.is_empty() and reviewed.report == expected and reviewed.sources == [left, right], "atomic unordered pair and sources: " + case.name)
		comparisons.append({"name": case.name, "matches_python": actual == expected, "checksum": actual.get("checksum", "")})
	var left: Dictionary = AcceptanceReport.read_path(output + "operator.json").data
	var right: Dictionary = AcceptanceReport.read_path(output + "viewer.json").data
	var pair: Dictionary = AcceptanceReport.read_path(output + "pair.json").data
	check(not AcceptanceReport.review([pair]).error.is_empty(), "pair alone cannot assert joined evidence")
	check(not AcceptanceReport.review([left, right]).error.is_empty(), "two unpaired clients cannot become a paired report")
	check(not AcceptanceReport.review([left, pair, left]).error.is_empty(), "missing right source is refused")
	check(not AcceptanceReport.review([left, pair, pair]).error.is_empty(), "multiple summaries are refused")
	var tampered: Dictionary = pair.duplicate(true)
	tampered.checks[0].status = "failed"
	tampered.checks[0].reason = "run_mismatch"
	tampered.outcome = AcceptanceReport.outcome(tampered.checks)
	tampered.checksum = AcceptanceReport.checksum(tampered)
	check(AcceptanceReport.valid(tampered) and not AcceptanceReport.review([tampered, left, right]).error.is_empty(), "rechecksummed false paired claims disagree with their actual sources")
	var other: Dictionary = right.duplicate(true)
	other.run_id = "a".repeat(32)
	other.checksum = AcceptanceReport.checksum(other)
	check(not AcceptanceReport.review([pair, left, other]).error.is_empty(), "reused report ID cannot hide a changed run scope")
	var text := AcceptanceReport.summary(pair, [left, right])
	check(text.contains("In-process ASGI / no TCP tested") and text.contains("MANUAL CHECKS PENDING") and text.contains("source and deployment remain unverified"), "ASGI provenance, manual checks and unsigned limits are explicit")
	check(text.contains("Initial scopes:") and text.contains("Reconnect scopes:") and text.contains("Snapshot SHA-256:") and text.contains("CLIENT CHECKS /"), "pair details retain both clients, scope cursors/digests and individual results")
	check(not AcceptanceReport.read_path("user://missing-acceptance-report.json").error.is_empty(), "missing local file fails without exposing a path")
	var file := FileAccess.open(output + "parser_observed.json", FileAccess.WRITE)
	file.store_string(JSON.stringify({"transport": "local_parser_test", "network_executed": false, "vectors": observed, "comparisons": comparisons}, "\t"))
	file.close()
	print("ACCEPTANCE_REPORT: %d checks, %d failures" % [checks, failures])
	get_tree().quit(1 if failures else 0)
