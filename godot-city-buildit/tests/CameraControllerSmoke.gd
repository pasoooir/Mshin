extends SceneTree

const CameraControllerScript = preload("res://scripts/systems/CameraController.gd")

var failures: int = 0

func _initialize() -> void:
	call_deferred("_run")

func _run() -> void:
	var rig: Variant = Node3D.new()
	rig.name = "CameraRig"
	var orbit := Node3D.new()
	orbit.name = "OrbitPivot"
	var tilt := Node3D.new()
	tilt.name = "TiltPivot"
	var camera := Camera3D.new()
	camera.name = "Camera3D"
	tilt.add_child(camera)
	orbit.add_child(tilt)
	rig.add_child(orbit)
	rig.set_script(CameraControllerScript)
	root.add_child(rig)
	await process_frame

	_check(rig.get_node_or_null("OrbitPivot/TiltPivot/Camera3D") == camera, "camera rig hierarchy")
	_check(absf(rig.current_zoom - 110.0) < 0.01, "default camera distance")

	rig._zoom(10000.0)
	_check(absf(rig.current_zoom - rig.max_zoom) < 0.01, "zoom upper bound")
	rig._zoom(-10000.0)
	_check(absf(rig.current_zoom - rig.min_zoom) < 0.01, "zoom lower bound")

	rig.adjust_orbit(45.0)
	_check(absf(rig._orbit_target_degrees) < 0.01, "orbit target update")
	rig.adjust_tilt(100.0)
	_check(absf(rig._tilt_target_degrees - 90.0) < 0.01, "top-down tilt bound")
	rig.adjust_tilt(-1000.0)
	_check(absf(rig._tilt_target_degrees - 20.0) < 0.01, "low-angle tilt bound")

	rig.reset_view()
	_check(absf(rig._orbit_target_degrees + 45.0) < 0.01, "reset yaw target")
	_check(absf(rig._tilt_target_degrees - 42.0) < 0.01, "reset tilt target")
	_check(absf(rig.focus_zoom_target - 110.0) < 0.01, "reset zoom target")

	_check(absf(CameraControllerScript.pinch_zoom_delta(100.0, 200.0, 0.045, 100.0)) > 0.0, "pinch distance scaling")
	_check(CameraControllerScript.is_cancelled_touch_release(_cancelled_release()), "cancelled touch release detection")
	_check(CameraControllerScript.should_consume_blocked_world_input(InputEventMouseButton.new()), "blocked non-touch input consumption")

	rig.queue_free()
	await process_frame
	if failures == 0:
		print("[CameraControllerSmoke] PASS")
	else:
		push_error("[CameraControllerSmoke] FAILURES: %d" % failures)
	quit(1 if failures > 0 else 0)

func _cancelled_release() -> InputEventScreenTouch:
	var event := InputEventScreenTouch.new()
	event.pressed = false
	event.canceled = true
	return event

func _check(condition: bool, label: String) -> void:
	if condition:
		return
	failures += 1
	push_error("[CameraControllerSmoke] %s" % label)
