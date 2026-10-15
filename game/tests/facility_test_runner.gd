extends Node

const Tests = preload("res://tests/facility_test.gd")
var checks := 0
var failures := 0

func _ready() -> void:
	call_deferred("_run")

func _check(condition: bool, description: String) -> void:
	checks += 1
	if condition: print("PASS ", description)
	else:
		failures += 1
		push_error("FAIL " + description)

func _run() -> void:
	Tests.new().run(_check)
	print("FACILITY_TESTS ", checks, " checks, ", failures, " failures")
	get_tree().quit(0 if failures == 0 else 1)
