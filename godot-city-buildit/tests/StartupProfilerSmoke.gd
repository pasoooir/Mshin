extends SceneTree

func _initialize() -> void:
	call_deferred("_run")

func _run() -> void:
	if not root.has_node("StartupProfiler"):
		push_error("[StartupProfilerSmoke] StartupProfiler autoload is missing.")
		quit(1)
		return
	var profiler := root.get_node("StartupProfiler")
	profiler.begin_stage("test.stage")
	await process_frame
	var duration: float = profiler.end_stage("test.stage", {"fixture": true})
	var report: Dictionary = profiler.get_report()
	var records: Array = report.get("records", [])
	var found := false
	for record in records:
		if str(record.get("stage", "")) == "test.stage" and bool(record.get("details", {}).get("fixture", false)):
			found = true
	var first_record: Dictionary = records[0] if not records.is_empty() else {}
	var first_details: Dictionary = first_record.get("details", {})
	var runtime_metrics: Dictionary = first_details.get("runtime_metrics", {})
	if duration < 0.0 or not found or float(report.get("total_ms", -1.0)) < 0.0:
		push_error("[StartupProfilerSmoke] Stage duration/report contract failed.")
		quit(1)
		return
	if not runtime_metrics.has("memory_static_bytes_start") or not runtime_metrics.has("resource_count_end") or not runtime_metrics.has("node_count_end"):
		push_error("[StartupProfilerSmoke] Stage memory/resource/node metrics are missing.")
		quit(1)
		return
	profiler.end_stage("engine.autoloads")
	profiler.mark_ready()
	var ready_report: Dictionary = profiler.get_report()
	if not bool(ready_report.get("ready", false)) or not ready_report.get("open_stages", []).is_empty():
		push_error("[StartupProfilerSmoke] READY summary must be emitted only after all stages close.")
		quit(1)
		return
	profiler.mark_playable({"fixture": true})
	var playable_report: Dictionary = profiler.get_report()
	if not bool(playable_report.get("playable_reported", false)) or not bool(playable_report.get("playable", {}).get("details", {}).get("fixture", false)):
		push_error("[StartupProfilerSmoke] PLAYABLE boundary was not recorded.")
		quit(1)
		return
	print("[StartupProfilerSmoke] PASS")
	quit(0)
