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
	_check(absf(float(rig.get("current_zoom")) - 70.0) < 0.01, "default camera distance")
	_check(absf(float(rig.call("_effective_pan_sensitivity")) - 0.90) < 0.001, "low-tier camera pan sensitivity is cached and responsive")
	var pan_start: Vector3 = rig.global_position
	rig.call("_queue_camera_pan", Vector3(-2.0, 0.0, 3.0))
	_check(rig.global_position.is_equal_approx(pan_start), "pan does not mutate camera rig during input dispatch")
	await get_tree().process_frame
	_check(rig.global_position.is_equal_approx(pan_start + Vector3(-2.0, 0.0, 3.0)), "deferred pan applies accumulated world delta at frame boundary")
	var stable_camera_position: Vector3 = camera.position
	var default_camera_fov := camera.fov
	rig.call("_zoom", -6.0)
	await get_tree().process_frame
	_check(camera.position.is_equal_approx(stable_camera_position), "perspective zoom preserves camera transform")
	_check(camera.fov < default_camera_fov, "zoom-in narrows perspective FOV")
	rig.call("_zoom", 6.0)
	await get_tree().process_frame
	_check(camera.position.is_equal_approx(stable_camera_position), "zoom-out preserves camera transform")
	_check(absf(camera.fov - default_camera_fov) < 0.01, "default zoom restores baseline FOV")

	rig.call("_zoom", 10000.0)
	await get_tree().process_frame
	_check(absf(float(rig.get("current_zoom")) - float(rig.get("max_zoom"))) < 0.01, "zoom upper bound")
	rig.call("_zoom", -10000.0)
	await get_tree().process_frame
	_check(absf(float(rig.get("current_zoom")) - float(rig.get("min_zoom"))) < 0.01, "zoom lower bound")

	rig.call("adjust_orbit", 45.0)
	_check(absf(float(rig.get("_orbit_target_degrees"))) < 0.01, "orbit target update")
	rig.call("adjust_tilt", 100.0)
	_check(absf(float(rig.get("_tilt_target_degrees")) - 90.0) < 0.01, "top-down tilt bound")
	rig.call("adjust_tilt", -1000.0)
	_check(absf(float(rig.get("_tilt_target_degrees")) - 20.0) < 0.01, "low-angle tilt bound")

	rig.call("reset_view")
	_check(absf(float(rig.get("_orbit_target_degrees")) + 45.0) < 0.01, "reset yaw target")
	_check(absf(float(rig.get("_tilt_target_degrees")) - 42.0) < 0.01, "reset tilt target")
	_check(absf(float(rig.get("focus_zoom_target")) - 70.0) < 0.01, "reset zoom target")

	rig.set("camera_pitch_degrees", 90.0)
	rig.call("_update_camera_transform")
	_check(camera.projection == Camera3D.PROJECTION_ORTHOGONAL, "top-down uses orthographic projection")
	rig.set("camera_pitch_degrees", 20.0)
	rig.call("_update_camera_transform")
	_check(camera.projection == Camera3D.PROJECTION_PERSPECTIVE, "street-level view uses perspective projection")

	_check(absf(CameraControllerScript.pinch_zoom_delta(100.0, 200.0, 0.045, 100.0)) > 0.0, "pinch distance scaling")

	_check(absf(CameraControllerScript.touch_pair_distance(Vector2.ZERO, Vector2(30.0, 40.0)) - 50.0) < 0.001, "two-finger distance geometry")
	_check(absf(CameraControllerScript.touch_centroid(Vector2(10.0, 20.0), Vector2(30.0, 40.0)).x - 20.0) < 0.001, "two-finger centroid geometry")
	_check(absf(CameraControllerScript.wrapped_touch_angle_delta(deg_to_rad(179.0), deg_to_rad(-179.0)) - deg_to_rad(2.0)) < 0.001, "rotation angle wrap across pi")
	_check(absf(CameraControllerScript.two_finger_rotation_delta(Vector2.ZERO, Vector2(20.0, 0.0), Vector2.ZERO, Vector2(0.0, 20.0)) - PI * 0.5) < 0.001, "two-finger signed rotation")
	_check(CameraControllerScript.classify_two_finger_tilt(Vector2(0.0, 12.0), Vector2(0.0, 12.0), 100.0, 100.0, 0.0), "coordinated vertical motion classifies as tilt")
	_check(not CameraControllerScript.classify_two_finger_tilt(Vector2(0.0, 12.0), Vector2(0.0, 12.0), 100.0, 125.0, 0.0), "pinch motion is not classified as tilt")
	_check(CameraControllerScript.is_valid_camera_value(42.0), "finite camera values accepted")
	_check(not CameraControllerScript.is_valid_camera_value(INF), "infinite camera values rejected")
	_check(CameraControllerScript.two_finger_angle_delta(Vector2.ZERO, Vector2(20.0, 0.0), 0.12).x > 2.0, "stationary-pivot horizontal gesture produces yaw input")
	_check(CameraControllerScript.two_finger_angle_delta(Vector2.ZERO, Vector2(0.0, -20.0), 0.12).y > 2.0, "stationary-pivot vertical gesture produces tilt input")
	_check(CameraControllerScript.classify_stationary_pivot_motion(Vector2(100.0, 100.0), Vector2(200.0, 100.0), Vector2.ZERO, Vector2(20.0, 0.0)) == &"pinch", "clear anchored radial motion is classified as pinch")
	_check(CameraControllerScript.classify_stationary_pivot_motion(Vector2(100.0, 100.0), Vector2(200.0, 100.0), Vector2.ZERO, Vector2(0.0, 20.0)) == &"angle", "clear anchored tangential motion is classified as orbit/tilt")
	_check(CameraControllerScript.classify_stationary_pivot_motion(Vector2(100.0, 100.0), Vector2(200.0, 100.0), Vector2.ZERO, Vector2(14.0, 14.0)) == &"undecided", "diagonal anchored noise is ignored instead of switching gesture modes")
	_check(CameraControllerScript.classify_stationary_pivot_motion(Vector2(100.0, 100.0), Vector2(200.0, 100.0), Vector2.ZERO, Vector2(2.0, 0.0)) == &"undecided", "sub-deadzone anchored movement is ignored")
	_check(CameraControllerScript.classify_stationary_pivot_motion(Vector2(100.0, 100.0), Vector2(200.0, 100.0), Vector2(0.0, 20.0), Vector2.ZERO) == &"angle", "stationary-pivot classification is independent of which pointer moves")
	_check(CameraControllerScript.is_radial_two_finger_motion(Vector2(100.0, 100.0), Vector2(200.0, 100.0), Vector2.ZERO, Vector2(20.0, 0.0)), "radial compatibility helper preserves pinch behavior")
	_check(not CameraControllerScript.is_radial_two_finger_motion(Vector2(100.0, 100.0), Vector2(200.0, 100.0), Vector2.ZERO, Vector2(0.0, 20.0)), "tangential motion is never reported as radial pinch")
	_check(CameraControllerScript.is_cancelled_touch_release(_cancelled_release()), "cancelled touch release detection")
	_check(CameraControllerScript.should_consume_blocked_world_input(InputEventMouseButton.new()), "blocked non-touch input consumption")

	# Exercise the real two-finger path with one stationary pivot. A vertical
	# tangential drag must tilt instead of waiting forever for the fixed pointer.
	rig.call("_reset_touch_session")
	rig.set("camera_pitch_degrees", 42.0)
	rig.set("_tilt_target_degrees", 42.0)
	rig.set("current_zoom", 100.0)
	rig.call("_update_camera_transform")
	var anchored_points := {1: Vector2(100.0, 100.0), 2: Vector2(200.0, 100.0)}
	rig.set("touch_points", anchored_points)
	rig.call("_update_pinch_baseline")
	anchored_points[2] = Vector2(200.0, 70.0)
	rig.set("touch_points", anchored_points)
	rig.call("_update_pinch", 2)
	await get_tree().process_frame
	await get_tree().process_frame
	_check(float(rig.get("camera_pitch_degrees")) > 42.0, "stationary-pivot vertical drag updates camera tilt")

	# A radial drag from the same fixed pivot must zoom in, not rotate or tilt.
	rig.call("_reset_touch_session")
	rig.set("camera_pitch_degrees", 42.0)
	rig.set("_tilt_target_degrees", 42.0)
	rig.set("current_zoom", 100.0)
	rig.call("_update_camera_transform")
	anchored_points = {1: Vector2(100.0, 100.0), 2: Vector2(200.0, 100.0)}
	rig.set("touch_points", anchored_points)
	rig.call("_update_pinch_baseline")
	anchored_points[2] = Vector2(230.0, 100.0)
	rig.set("touch_points", anchored_points)
	rig.call("_update_pinch", 2)
	await get_tree().process_frame
	await get_tree().process_frame
	_check(float(rig.get("current_zoom")) < 100.0, "stationary-pivot radial drag zooms in")

	# With the finger pair vertical, a horizontal tangent around the fixed pivot
	# must rotate yaw without changing the zoom distance.
	rig.call("_reset_touch_session")
	rig.set("camera_pitch_degrees", 42.0)
	rig.set("_tilt_target_degrees", 42.0)
	rig.set("current_zoom", 100.0)
	rig.get_node("OrbitPivot").rotation_degrees.y = 0.0
	rig.set("_orbit_target_degrees", 0.0)
	rig.call("_update_camera_transform")
	anchored_points = {1: Vector2(100.0, 100.0), 2: Vector2(100.0, 200.0)}
	rig.set("touch_points", anchored_points)
	rig.call("_update_pinch_baseline")
	anchored_points[2] = Vector2(130.0, 200.0)
	rig.set("touch_points", anchored_points)
	rig.call("_update_pinch", 2)
	await get_tree().process_frame
	await get_tree().process_frame
	_check(absf(float(rig.get_node("OrbitPivot").rotation_degrees.y)) > 1.0, "stationary-pivot tangential drag updates yaw")
	_check(absf(float(rig.get("current_zoom")) - 100.0) < 0.01, "stationary-pivot tangential drag does not zoom")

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
