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
	if duration < 0.0 or not found or float(report.get("total_ms", -1.0)) < 0.0:
		push_error("[StartupProfilerSmoke] Stage duration/report contract failed.")
		quit(1)
		return
	profiler.end_stage("engine.autoloads")
	profiler.mark_ready()
	var ready_report: Dictionary = profiler.get_report()
	if not bool(ready_report.get("ready", false)) or not ready_report.get("open_stages", []).is_empty():
		push_error("[StartupProfilerSmoke] READY summary must be emitted only after all stages close.")
		quit(1)
		return
	print("[StartupProfilerSmoke] PASS")
	quit(0)
