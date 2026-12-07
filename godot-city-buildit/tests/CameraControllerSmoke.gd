extends Node

const CameraControllerScript = preload("res://scripts/systems/CameraController.gd")

var failures: int = 0

func _ready() -> void:
	call_deferred("_run")

func _run() -> void:
	var rig := Node3D.new()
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
	add_child(rig)
	await get_tree().process_frame

	_check(rig.get_node_or_null("OrbitPivot/TiltPivot/Camera3D") == camera, "camera rig hierarchy")
	_check(absf(float(rig.get("current_zoom")) - 110.0) < 0.01, "default camera distance")

	rig.call("_zoom", 10000.0)
	_check(absf(float(rig.get("current_zoom")) - float(rig.get("max_zoom"))) < 0.01, "zoom upper bound")
	rig.call("_zoom", -10000.0)
	_check(absf(float(rig.get("current_zoom")) - float(rig.get("min_zoom"))) < 0.01, "zoom lower bound")

	rig.call("adjust_orbit", 45.0)
	_check(absf(float(rig.get("_orbit_target_degrees"))) < 0.01, "orbit target update")
	rig.call("adjust_orbit", 10000.0)
	_check(absf(float(rig.get("_orbit_target_degrees")) - 40.0) < 0.01, "orbit upper limit is 85 degrees from default")
	rig.call("adjust_orbit", -10000.0)
	_check(absf(float(rig.get("_orbit_target_degrees")) + 130.0) < 0.01, "orbit lower limit is 85 degrees from default")
	rig.call("adjust_orbit", 85.0)
	_check(absf(float(rig.get_node("OrbitPivot").rotation_degrees.y) + 45.0) < 0.01, "orbit input applies in the same event")
	rig.call("adjust_tilt", 100.0)
	_check(absf(float(rig.get("_tilt_target_degrees")) - 90.0) < 0.01, "top-down tilt bound")
	rig.call("adjust_tilt", -1000.0)
	_check(absf(float(rig.get("_tilt_target_degrees")) - 20.0) < 0.01, "low-angle tilt bound")

	rig.call("reset_view")
	_check(bool(rig.get("is_focus_animating")) and is_instance_valid(rig.get("_focus_tween")), "reset view must use a live interruptible Motion Tween")
	_check(absf(float(rig.get("_orbit_target_degrees")) + 45.0) < 0.01, "reset yaw target")
	_check(absf(float(rig.get("_tilt_target_degrees")) - 42.0) < 0.01, "reset tilt target")
	_check(absf(float(rig.get("focus_zoom_target")) - 110.0) < 0.01, "reset zoom target")

	# Focus must preserve the original overview across repeated object selections,
	# then restore position, zoom, yaw and pitch as one interruptible transition.
	rig.call("_cancel_focus_transition", true)
	rig.global_position = Vector3(12.0, 0.0, -8.0)
	rig.set("current_zoom", 54.0)
	rig.get_node("OrbitPivot").rotation_degrees.y = 20.0
	rig.set("camera_pitch_degrees", 50.0)
	rig.call("_update_camera_transform")
	var saved_position: Vector3 = rig.global_position
	rig.call("focus_on", Vector3(40.0, 0.0, 20.0), 22.0)
	_check(bool(rig.get("_saved_view_valid")), "object focus captures the overview camera state")
	_check((rig.get("_saved_view_position") as Vector3).is_equal_approx(saved_position), "focus snapshot stores the original world position")
	rig.call("_reset_touch_session")
	_check(bool(rig.get("is_focus_animating")) and is_instance_valid(rig.get("_focus_tween")), "OS touch-session cancellation must not interrupt a camera focus transition")
	await get_tree().create_timer(0.1).timeout
	rig.call("focus_on", Vector3(55.0, 0.0, 30.0), 20.0)
	_check((rig.get("_saved_view_position") as Vector3).is_equal_approx(saved_position), "switching focused objects does not overwrite the original overview")
	await get_tree().create_timer(0.1).timeout
	rig.call("restore_focus")
	_check((rig.get("focus_target") as Vector3).is_equal_approx(saved_position), "restore targets the exact saved camera position")
	_check(absf(float(rig.get("focus_zoom_target")) - 54.0) < 0.01, "restore targets the saved zoom distance")
	_check(bool(rig.get("_restore_after_focus_tween")), "restore transition owns snapshot cleanup")
	rig.call("_cancel_focus_transition", true)
	_check(not bool(rig.get("_saved_view_valid")), "manual camera takeover discards stale focus snapshot")

	rig.set("camera_pitch_degrees", 90.0)
	rig.call("_update_camera_transform")
	_check(camera.projection == Camera3D.PROJECTION_ORTHOGONAL, "top-down uses orthographic projection")
	rig.set("camera_pitch_degrees", 20.0)
	rig.call("_update_camera_transform")
	_check(camera.projection == Camera3D.PROJECTION_PERSPECTIVE, "street-level view uses perspective projection")

	_check(absf(CameraControllerScript.pinch_zoom_delta(100.0, 200.0, 0.045, 100.0)) > 0.0, "pinch distance scaling")
	_check(CameraControllerScript.is_cancelled_touch_release(_cancelled_release()), "cancelled touch release detection")
	_check(CameraControllerScript.should_consume_blocked_world_input(InputEventMouseButton.new()), "blocked non-touch input consumption")

	var active_pointers: Dictionary = rig.get("touch_points")
	active_pointers[42] = Vector2(12.0, 24.0)
	rig.set("touch_points", active_pointers)
	rig.call("_on_viewport_size_changed")
	_check((rig.get("touch_points") as Dictionary).is_empty(), "viewport resize clears stale touch ownership")

	rig.queue_free()
	await get_tree().process_frame
	if failures == 0:
		print("[CameraControllerSmoke] PASS")
	else:
		push_error("[CameraControllerSmoke] FAILURES: %d" % failures)
	get_tree().quit(1 if failures > 0 else 0)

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
