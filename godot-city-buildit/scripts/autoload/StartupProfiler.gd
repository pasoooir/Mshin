extends Node

## Measures real startup work from the earliest autoload through playable city readiness.
## Records are diagnostic only; they never alter load ordering or reported progress.

var _boot_started_usec: int = 0
var _active_stages: Dictionary = {}
var _records: Array[Dictionary] = []
var _ready_reported := false
var _world_ready_at_usec: int = 0
var _playable_reported := false
var _playable_report: Dictionary = {}
var _world_ready_usec: int = 0

func _capture_runtime_metrics() -> Dictionary:
	return {
		"memory_static_bytes": int(Performance.get_monitor(Performance.MEMORY_STATIC)),
		"object_count": int(Performance.get_monitor(Performance.OBJECT_COUNT)),
		"resource_count": int(Performance.get_monitor(Performance.OBJECT_RESOURCE_COUNT)),
		"node_count": int(Performance.get_monitor(Performance.OBJECT_NODE_COUNT))
	}

func _enter_tree() -> void:
	_boot_started_usec = Time.get_ticks_usec()
	_active_stages["engine.autoloads"] = {
		"started_usec": _boot_started_usec,
		"runtime_metrics": _capture_runtime_metrics()
	}
	print("[StartupProfiler] boot_begin wall=%s" % Time.get_datetime_string_from_system(true))

func begin_stage(stage_name: String) -> void:
	if stage_name.is_empty():
		return
	if _active_stages.has(stage_name):
		push_warning("[StartupProfiler] stage already active: " + stage_name)
		return
	_active_stages[stage_name] = {
		"started_usec": Time.get_ticks_usec(),
		"runtime_metrics": _capture_runtime_metrics()
	}

func is_stage_active(stage_name: String) -> bool:
	return _active_stages.has(stage_name)

func end_stage(stage_name: String, details: Dictionary = {}) -> float:
	if not _active_stages.has(stage_name):
		push_warning("[StartupProfiler] stage end without begin: " + stage_name)
		return 0.0
	var finished_usec := Time.get_ticks_usec()
	var start_data: Variant = _active_stages[stage_name]
	_active_stages.erase(stage_name)
	var started_usec := int(start_data.get("started_usec", _boot_started_usec)) if start_data is Dictionary else int(start_data)
	var start_metrics: Dictionary = start_data.get("runtime_metrics", {}) if start_data is Dictionary else {}
	var end_metrics := _capture_runtime_metrics()
	var duration_ms := float(finished_usec - started_usec) / 1000.0
	var runtime_metrics := {
		"memory_static_bytes_start": int(start_metrics.get("memory_static_bytes", 0)),
		"memory_static_bytes_end": int(end_metrics.get("memory_static_bytes", 0)),
		"memory_static_delta_bytes": int(end_metrics.get("memory_static_bytes", 0)) - int(start_metrics.get("memory_static_bytes", 0)),
		"object_count_start": int(start_metrics.get("object_count", 0)),
		"object_count_end": int(end_metrics.get("object_count", 0)),
		"resource_count_start": int(start_metrics.get("resource_count", 0)),
		"resource_count_end": int(end_metrics.get("resource_count", 0)),
		"node_count_start": int(start_metrics.get("node_count", 0)),
		"node_count_end": int(end_metrics.get("node_count", 0))
	}
	var stage_details := details.duplicate(true)
	stage_details["runtime_metrics"] = runtime_metrics
	var record := {
		"stage": stage_name,
		"duration_ms": snappedf(duration_ms, 0.1),
		"started_since_boot_ms": snappedf(float(started_usec - _boot_started_usec) / 1000.0, 0.1),
		"since_boot_ms": snappedf(float(finished_usec - _boot_started_usec) / 1000.0, 0.1),
		"details": stage_details
	}
	_records.append(record)
	print("[StartupProfiler] stage " + JSON.stringify(record))
	return duration_ms

func mark_ready() -> void:
	if _ready_reported:
		return
	_ready_reported = true
	var now_usec := Time.get_ticks_usec()
	_world_ready_usec = now_usec
	_world_ready_at_usec = now_usec
	var report := {
		"event": "world_ready",
		"total_ms": snappedf(float(now_usec - _boot_started_usec) / 1000.0, 0.1),
		"completed_stages": _records.size(),
		"open_stages": _active_stages.keys(),
		"runtime_metrics": _capture_runtime_metrics(),
		"records": _records.duplicate(true)
	}
	print("[StartupProfiler] READY_SUMMARY " + JSON.stringify({
		"total_ms": report["total_ms"],
		"completed_stages": report["completed_stages"],
		"open_stages": report["open_stages"],
		"runtime_metrics": report["runtime_metrics"]
	}))
	print("[StartupProfiler] READY " + JSON.stringify(report))

func mark_playable(details: Dictionary = {}) -> void:
	if _playable_reported:
		return
	_playable_reported = true
	var now_usec := Time.get_ticks_usec()
	_playable_report = {
		"event": "playable",
		"total_ms": snappedf(float(now_usec - _boot_started_usec) / 1000.0, 0.1),
		"since_world_ready_ms": snappedf(float(now_usec - _world_ready_at_usec) / 1000.0, 0.1),
		"runtime_metrics": _capture_runtime_metrics(),
		"details": details.duplicate(true)
	}
	print("[StartupProfiler] PLAYABLE " + JSON.stringify(_playable_report))

func get_report() -> Dictionary:
	return {
		"ready": _ready_reported,
		"playable_reported": _playable_reported,
		"playable": _playable_report.duplicate(true),
		"total_ms": snappedf(float(Time.get_ticks_usec() - _boot_started_usec) / 1000.0, 0.1),
		"records": _records.duplicate(true),
		"open_stages": _active_stages.keys()
	}
