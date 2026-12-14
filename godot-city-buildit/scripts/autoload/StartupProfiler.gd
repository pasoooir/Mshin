extends Node

## Measures real startup work from the earliest autoload through playable city readiness.
## Records are diagnostic only; they never alter load ordering or reported progress.

var _boot_started_usec: int = 0
var _active_stages: Dictionary = {}
var _records: Array[Dictionary] = []
var _ready_reported := false

func _enter_tree() -> void:
	_boot_started_usec = Time.get_ticks_usec()
	_active_stages["engine.autoloads"] = _boot_started_usec
	print("[StartupProfiler] boot_begin wall=%s" % Time.get_datetime_string_from_system(true))

func begin_stage(stage_name: String) -> void:
	if stage_name.is_empty():
		return
	if _active_stages.has(stage_name):
		push_warning("[StartupProfiler] stage already active: " + stage_name)
		return
	_active_stages[stage_name] = Time.get_ticks_usec()

func is_stage_active(stage_name: String) -> bool:
	return _active_stages.has(stage_name)

func end_stage(stage_name: String, details: Dictionary = {}) -> float:
	if not _active_stages.has(stage_name):
		push_warning("[StartupProfiler] stage end without begin: " + stage_name)
		return 0.0
	var finished_usec := Time.get_ticks_usec()
	var started_usec := int(_active_stages[stage_name])
	_active_stages.erase(stage_name)
	var duration_ms := float(finished_usec - started_usec) / 1000.0
	var record := {
		"stage": stage_name,
		"duration_ms": snappedf(duration_ms, 0.1),
		"since_boot_ms": snappedf(float(finished_usec - _boot_started_usec) / 1000.0, 0.1),
		"details": details.duplicate(true)
	}
	_records.append(record)
	print("[StartupProfiler] stage " + JSON.stringify(record))
	return duration_ms

func mark_ready() -> void:
	if _ready_reported:
		return
	_ready_reported = true
	var now_usec := Time.get_ticks_usec()
	var report := {
		"event": "game_ready",
		"total_ms": snappedf(float(now_usec - _boot_started_usec) / 1000.0, 0.1),
		"completed_stages": _records.size(),
		"open_stages": _active_stages.keys(),
		"records": _records.duplicate(true)
	}
	print("[StartupProfiler] READY_SUMMARY " + JSON.stringify({
		"total_ms": report["total_ms"],
		"completed_stages": report["completed_stages"],
		"open_stages": report["open_stages"]
	}))
	print("[StartupProfiler] READY " + JSON.stringify(report))

func get_report() -> Dictionary:
	return {
		"ready": _ready_reported,
		"total_ms": snappedf(float(Time.get_ticks_usec() - _boot_started_usec) / 1000.0, 0.1),
		"records": _records.duplicate(true),
		"open_stages": _active_stages.keys()
	}
