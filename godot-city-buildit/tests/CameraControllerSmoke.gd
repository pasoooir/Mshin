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

	await _test_touch_event_transitions(rig, camera)
	_test_camera_lifecycle_resets(rig)

	_check(rig.get_node_or_null("OrbitPivot/TiltPivot/Camera3D") == camera, "camera rig hierarchy")
	_check(absf(float(rig.get("current_zoom")) - 110.0) < 0.01, "default camera distance")

	rig.call("_zoom", 10000.0)
	_check(absf(float(rig.get("current_zoom")) - float(rig.get("max_zoom"))) < 0.01, "zoom upper bound")
	rig.call("_zoom", -10000.0)
	_check(absf(float(rig.get("current_zoom")) - float(rig.get("min_zoom"))) < 0.01, "zoom lower bound")
	var minimum_zoom := float(rig.get("min_zoom"))
	_check(absf(camera.position.length() - minimum_zoom) < 0.01, "minimum zoom is applied to the actual Camera3D local transform")
	_check(absf(camera.global_position.distance_to(rig.global_position) - minimum_zoom) < 0.01, "minimum zoom is the actual world-space camera-to-rig distance")
	rig.call("focus_on", Vector3(30.0, 0.0, 15.0), 0.5)
	_check(absf(float(rig.get("focus_zoom_target")) - minimum_zoom) < 0.01, "object focus cannot request a sub-minimum camera distance")
	rig.call("_cancel_focus_transition", true)
	rig.call("_update_camera_transform")

	rig.call("adjust_orbit", 45.0)
	_check(absf(float(rig.get("_orbit_target_degrees"))) < 0.01, "orbit target update")
	rig.call("adjust_orbit", 10000.0)
	_check(absf(float(rig.get("_orbit_target_degrees")) - 170.0) < 0.01, "orbit upper limit is the absolute +170 degree boundary")
	rig.call("adjust_orbit", -10000.0)
	_check(absf(float(rig.get("_orbit_target_degrees")) + 170.0) < 0.01, "orbit lower limit is the absolute -170 degree boundary")
	rig.call("adjust_orbit", 85.0)
	_check(absf(float(rig.get("_orbit_target_degrees")) + 85.0) < 0.01, "orbit input updates its target after the -170 degree boundary")
	_check(absf(float(rig.get_node("OrbitPivot").rotation_degrees.y) + 45.0) < 0.01, "orbit pivot does not snap on the input event")
	rig.call("_process", 1.0 / 30.0)
	_check(float(rig.get_node("OrbitPivot").rotation_degrees.y) < -45.0 and float(rig.get_node("OrbitPivot").rotation_degrees.y) > -85.0, "orbit pivot smoothly approaches the updated target")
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
	# Exercise the complete object-focus lifecycle, not only its requested targets.
	# The tween duration is distance-scaled and capped at 1.2 seconds.
	await get_tree().create_timer(1.35).timeout
	_check(rig.global_position.is_equal_approx(saved_position), "completed restore returns to the exact original camera position")
	_check(absf(float(rig.get("current_zoom")) - 54.0) < 0.01, "completed restore returns to the exact original zoom")
	_check(absf(float(rig.get_node("OrbitPivot").rotation_degrees.y) - 20.0) < 0.05, "completed restore returns to the exact original yaw")
	_check(absf(float(rig.get("camera_pitch_degrees")) - 50.0) < 0.05, "completed restore returns to the exact original pitch")
	_check(not bool(rig.get("_saved_view_valid")) and not bool(rig.get("is_focus_animating")), "completed restore releases the saved view and focus animation state")
	rig.call("focus_on", Vector3(30.0, 0.0, 15.0), 24.0)
	_check(bool(rig.get("is_focus_animating")), "a new object focus starts after restore completes")
	rig.call("adjust_orbit", 2.0)
	_check(not bool(rig.get("is_focus_animating")) and not bool(rig.get("_saved_view_valid")), "manual camera input interrupts object focus and clears its snapshot")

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

	# The startup fly-in must begin from a wider coastal overview, settle on the
	# documented city framing, and remain immediately interruptible by the player.
	rig.call("play_startup_intro")
	_check(bool(rig.get("_startup_intro_played")), "startup camera intro is marked as played")
	_check(bool(rig.get("is_focus_animating")) and is_instance_valid(rig.get("_focus_tween")), "startup camera intro uses the existing interruptible tween")
	_check(rig.global_position.is_equal_approx(Vector3(10.0, 0.0, 14.0)), "startup intro begins from its elevated wide-view ground target")
	_check(is_equal_approx(float(rig.get("current_zoom")), 145.0), "startup intro begins at the wide overview distance")
	_check(is_equal_approx(float(rig.get("_orbit_target_degrees")), -45.0) and is_equal_approx(float(rig.get("_tilt_target_degrees")), 42.0), "startup intro targets the standard city yaw and pitch")
	_check(rig.focus_target.is_equal_approx(Vector3(25.0, 0.0, 0.0)) and is_equal_approx(float(rig.get("focus_zoom_target")), 110.0), "startup intro settles on the standard city overview")
	rig.call("adjust_orbit", 1.0)
	_check(not bool(rig.get("is_focus_animating")), "manual orbit input interrupts the startup intro immediately")
	rig.call("play_startup_intro")
	_check(not bool(rig.get("is_focus_animating")), "startup intro cannot replay twice in one scene session")

	# Stage 5: also prove the full 2.4-second intro reaches its final city framing.
	# The earlier assertions cover interruption and one-shot behavior; this guards
	# against a tween that starts correctly but never settles on the intended view.
	rig.set("_startup_intro_played", false)
	rig.call("play_startup_intro")
	await get_tree().create_timer(2.65).timeout
	_check(not bool(rig.get("is_focus_animating")), "completed startup intro releases its active tween state")
	_check(rig.global_position.is_equal_approx(Vector3(25.0, 0.0, 0.0)), "completed startup intro reaches the standard city camera position")
	_check(is_equal_approx(float(rig.get("current_zoom")), 110.0), "completed startup intro reaches the standard camera distance")
	_check(absf(float(rig.get_node("OrbitPivot").rotation_degrees.y) + 45.0) < 0.05, "completed startup intro reaches the standard camera yaw")
	_check(absf(float(rig.get("camera_pitch_degrees")) - 42.0) < 0.05, "completed startup intro reaches the standard camera pitch")

	rig.queue_free()
	await get_tree().process_frame
	if failures == 0:
		print("[CameraControllerSmoke] PASS")
	else:
		push_error("[CameraControllerSmoke] FAILURES: %d" % failures)
	get_tree().quit(1 if failures > 0 else 0)


func _test_touch_event_transitions(rig: Node3D, camera: Camera3D) -> void:
	camera.make_current()
	await get_tree().process_frame
	var center := rig.get_viewport().get_visible_rect().size * 0.5

	# One finger must pan on the live drag event and never seed touch inertia.
	var initial_position := rig.global_position
	var first_position := center + Vector2(0.0, -70.0)
	_dispatch_touch_start(rig, 11, first_position)
	_check((rig.get("touch_points") as Dictionary).size() == 1, "first touch acquires one-pointer ownership")
	_dispatch_touch_drag(rig, 11, first_position + Vector2(24.0, 0.0))
	_check(rig.global_position.distance_to(initial_position) > 0.01, "one-finger drag moves the camera before release")
	_check((rig.get("pan_velocity") as Vector2) == Vector2.ZERO, "live touch pan never accumulates release inertia")

	# A stationary first finger updates the orbit target; the visible pivot then
	# follows it smoothly while the finger is still down.
	var second_position := center + Vector2(0.0, 70.0)
	_dispatch_touch_start(rig, 22, second_position)
	_check(bool(rig.get("_multi_touch_gesture_active")), "second touch takes ownership of the multi-touch session")
	var yaw_before := float(rig.get_node("OrbitPivot").rotation_degrees.y)
	var zoom_before := float(rig.get("current_zoom"))
	var pitch_before := float(rig.get("camera_pitch_degrees"))
	_dispatch_touch_drag(rig, 22, second_position + Vector2(24.0, 0.0))
	_check(is_equal_approx(float(rig.get_node("OrbitPivot").rotation_degrees.y), yaw_before), "orbit does not snap on the touch event")
	rig.call("_process", 1.0 / 30.0)
	var yaw_target := float(rig.get("_orbit_target_degrees"))
	var yaw_after_smoothing := float(rig.get_node("OrbitPivot").rotation_degrees.y)
	_check(absf(yaw_target - yaw_before) > 0.1, "fixed-first-finger orbit updates the target during the active gesture frame")
	_check(absf(yaw_after_smoothing - yaw_before) > 0.01 and absf(yaw_target - yaw_after_smoothing) < absf(yaw_target - yaw_before), "orbit interpolates while the touch remains active")
	_check(is_equal_approx(float(rig.get("current_zoom")), zoom_before), "tangential one-finger movement is not misclassified as pinch zoom")
	_check(is_equal_approx(float(rig.get("_tilt_target_degrees")), pitch_before), "horizontal orbit input does not introduce unintended tilt")

	# The inverse ownership arrangement must work too: the second finger stays fixed.
	var fixed_second_target_before := float(rig.get("_orbit_target_degrees"))
	_dispatch_touch_drag(rig, 11, first_position + Vector2(44.0, 0.0))
	rig.call("_process", 1.0 / 60.0)
	_check(absf(float(rig.get("_orbit_target_degrees")) - fixed_second_target_before) > 0.1, "fixed-second-finger orbit updates the target during the active gesture frame")

	# Releasing one pointer must establish a fresh baseline for the remaining finger.
	_dispatch_touch_release(rig, 22)
	var remaining_points: Dictionary = rig.get("touch_points")
	_check(remaining_points.size() == 1 and not bool(rig.get("_multi_touch_gesture_active")), "two-to-one pointer transition restores single-touch ownership")
	_check((rig.get("_last_single_touch_position") as Vector2).is_equal_approx(first_position + Vector2(44.0, 0.0)), "remaining finger receives a fresh pan baseline")
	var before_resume_pan := rig.global_position
	_dispatch_touch_drag(rig, 11, first_position + Vector2(56.0, 0.0))
	_check(rig.global_position.distance_to(before_resume_pan) > 0.001, "remaining finger can resume pan without a transition jump")
	_dispatch_touch_release(rig, 11)
	_check((rig.get("touch_points") as Dictionary).is_empty(), "last pointer release clears the touch session")
	_check((rig.get("pan_velocity") as Vector2) == Vector2.ZERO, "last pointer release leaves no residual camera motion")

	# Two fingers translating together pan the map without changing zoom or yaw.
	var parallel_first := center + Vector2(-55.0, -25.0)
	var parallel_second := center + Vector2(55.0, -25.0)
	_dispatch_touch_start(rig, 25, parallel_first)
	_dispatch_touch_start(rig, 26, parallel_second)
	var parallel_position_before := rig.global_position
	var parallel_zoom_before := float(rig.get("current_zoom"))
	var parallel_yaw_before := float(rig.get("_orbit_target_degrees"))
	_dispatch_touch_drag(rig, 25, parallel_first + Vector2(18.0, 14.0))
	_dispatch_touch_drag(rig, 26, parallel_second + Vector2(18.0, 14.0))
	rig.call("_process", 1.0 / 60.0)
	_check(rig.global_position.distance_to(parallel_position_before) > 0.001, "parallel two-finger translation pans the city")
	_check(is_equal_approx(float(rig.get("current_zoom")), parallel_zoom_before), "parallel two-finger translation does not alter zoom")
	_check(is_equal_approx(float(rig.get("_orbit_target_degrees")), parallel_yaw_before), "parallel two-finger translation does not rotate the city")
	_dispatch_touch_release(rig, 26)
	_dispatch_touch_release(rig, 25)

	# A combined two-finger transform must preserve simultaneous pan, pinch
	# zoom and twist orbit rather than selecting only one gesture mode.
	var combined_first := center + Vector2(-60.0, 0.0)
	var combined_second := center + Vector2(60.0, 0.0)
	_dispatch_touch_start(rig, 27, combined_first)
	_dispatch_touch_start(rig, 28, combined_second)
	var combined_previous: Dictionary = (rig.get("touch_points") as Dictionary).duplicate()
	var combined_centroid := center + Vector2(12.0, 9.0)
	var combined_axis := Vector2(134.0, 0.0).rotated(deg_to_rad(8.0))
	var combined_points: Dictionary = rig.get("touch_points")
	combined_points[27] = combined_centroid - combined_axis * 0.5
	combined_points[28] = combined_centroid + combined_axis * 0.5
	rig.set("touch_points", combined_points)
	var combined_position_before := rig.global_position
	var combined_zoom_before := float(rig.get("current_zoom"))
	var combined_yaw_before := float(rig.get("_orbit_target_degrees"))
	rig.call("_update_pinch", combined_previous)
	_check(rig.global_position.distance_to(combined_position_before) > 0.001, "combined two-finger gesture applies midpoint pan")
	_check(not is_equal_approx(float(rig.get("current_zoom")), combined_zoom_before), "combined two-finger gesture applies pinch zoom")
	_check(not is_equal_approx(float(rig.get("_orbit_target_degrees")), combined_yaw_before), "combined two-finger gesture applies twist orbit")
	_dispatch_touch_release(rig, 28)
	_dispatch_touch_release(rig, 27)

	# Radial movement with one stationary pointer must zoom, not orbit.
	var pinch_first := center + Vector2(-60.0, 0.0)
	var pinch_second := center + Vector2(60.0, 0.0)
	_dispatch_touch_start(rig, 31, pinch_first)
	_dispatch_touch_start(rig, 32, pinch_second)
	var pinch_zoom_before := float(rig.get("current_zoom"))
	var pinch_yaw_target_before := float(rig.get("_orbit_target_degrees"))
	_dispatch_touch_drag(rig, 32, center + Vector2(75.0, 0.0))
	rig.call("_process", 1.0 / 60.0)
	_check(float(rig.get("current_zoom")) > pinch_zoom_before, "radial two-finger movement zooms during the active gesture frame")
	_check(is_equal_approx(float(rig.get("_orbit_target_degrees")), pinch_yaw_target_before), "radial pinch does not rotate the camera")
	rig.set("pan_velocity", Vector2(120.0, -80.0))
	_dispatch_touch_release(rig, 32)
	_check((rig.get("pan_velocity") as Vector2) == Vector2.ZERO, "multi-touch release explicitly clears residual pan velocity")
	_dispatch_touch_release(rig, 31)
	_check((rig.get("touch_points") as Dictionary).is_empty(), "pinch completion releases both pointer owners")

	# Pinch zoom must preserve the world point beneath the old centroid, then
	# move that same point under the new centroid when the two fingers translate.
	var anchor_screen := center + Vector2(58.0, -34.0)
	var anchor_before: Variant = rig.call("_screen_to_ground", anchor_screen)
	_check(anchor_before != null, "perspective focal anchor intersects the ground plane")
	if anchor_before != null:
		var anchor_world: Vector3 = anchor_before
		rig.call("_zoom", -16.0)
		rig.call("_keep_ground_point_under_screen", anchor_world, anchor_screen)
		var projected_anchor := camera.unproject_position(anchor_world)
		_check(projected_anchor.distance_to(anchor_screen) <= 1.0, "perspective zoom preserves the exact ground focal point")

		var moved_centroid := anchor_screen + Vector2(26.0, 18.0)
		var translated_anchor: Variant = rig.call("_screen_to_ground", anchor_screen)
		if translated_anchor != null:
			var translated_world: Vector3 = translated_anchor
			rig.call("_zoom", -10.0)
			rig.call("_keep_ground_point_under_screen", translated_world, moved_centroid)
			var translated_projection := camera.unproject_position(translated_world)
			_check(translated_projection.distance_to(moved_centroid) <= 1.0, "pinch centroid translation keeps its world anchor beneath the new midpoint")

	# The same focal-anchor contract must remain valid in orthographic top-down mode.
	rig.set("camera_pitch_degrees", 90.0)
	rig.call("_update_camera_transform")
	var top_down_screen := center + Vector2(-42.0, 31.0)
	var top_down_anchor: Variant = rig.call("_screen_to_ground", top_down_screen)
	_check(top_down_anchor != null, "orthographic top-down focal anchor intersects the ground plane")
	if top_down_anchor != null:
		var top_down_world: Vector3 = top_down_anchor
		rig.call("_zoom", -8.0)
		rig.call("_keep_ground_point_under_screen", top_down_world, top_down_screen)
		_check(camera.unproject_position(top_down_world).distance_to(top_down_screen) <= 1.0, "orthographic zoom preserves the exact ground focal point")
	rig.set("camera_pitch_degrees", 42.0)
	rig.call("_update_camera_transform")

	# With a horizontal finger baseline, vertical motion must tilt rather than zoom.
	var tilt_first := center + Vector2(-70.0, 0.0)
	var tilt_second := center + Vector2(70.0, 0.0)
	_dispatch_touch_start(rig, 51, tilt_first)
	_dispatch_touch_start(rig, 52, tilt_second)
	var pitch_before_tilt := float(rig.get("camera_pitch_degrees"))
	var zoom_before_tilt := float(rig.get("current_zoom"))
	_dispatch_touch_drag(rig, 52, tilt_second + Vector2(0.0, 20.0))
	_check(is_equal_approx(float(rig.get("camera_pitch_degrees")), pitch_before_tilt), "tilt does not snap on the touch event")
	rig.call("_process", 1.0 / 30.0)
	_check(absf(float(rig.get("_tilt_target_degrees")) - pitch_before_tilt) > 0.1, "fixed-first-finger tilt updates the target during the active gesture frame")
	_check(absf(float(rig.get("camera_pitch_degrees")) - pitch_before_tilt) > 0.01, "tilt interpolates while the touch remains active")
	_check(is_equal_approx(float(rig.get("current_zoom")), zoom_before_tilt), "tangential vertical movement is not misclassified as pinch zoom")
	_dispatch_touch_release(rig, 52)
	_dispatch_touch_release(rig, 51)

	# OS cancellation must clear every pointer and every pending motion value.
	_dispatch_touch_start(rig, 41, center)
	rig.set("pan_velocity", Vector2(80.0, 40.0))
	_dispatch_touch_release(rig, 41, true)
	_check((rig.get("touch_points") as Dictionary).is_empty(), "cancelled touch release clears all pointer ownership")
	_check((rig.get("pan_velocity") as Vector2) == Vector2.ZERO, "cancelled touch release clears all residual movement")


	# Restore the fixture so the pre-existing camera tests still start from the
	# documented opening view and remain independent of this event-level suite.
	rig.call("_reset_touch_session")
	rig.global_position = Vector3(25.0, 0.0, 0.0)
	rig.set("current_zoom", 110.0)
	rig.set("camera_pitch_degrees", 42.0)
	rig.set("_tilt_target_degrees", 42.0)
	rig.set("_orbit_target_degrees", -45.0)
	rig.get_node("OrbitPivot").rotation_degrees.y = -45.0
	rig.call("_update_camera_transform")
	rig.call("_refresh_processing")


func _dispatch_touch_start(controller: Node, pointer_id: int, position: Vector2) -> void:
	var event := InputEventScreenTouch.new()
	event.index = pointer_id
	event.position = position
	event.pressed = true
	controller.call("_unhandled_input", event)


func _dispatch_touch_drag(controller: Node, pointer_id: int, position: Vector2) -> void:
	var event := InputEventScreenDrag.new()
	event.index = pointer_id
	event.position = position
	event.relative = Vector2.ZERO
	event.velocity = Vector2(900.0, 900.0)
	controller.call("_unhandled_input", event)


func _dispatch_touch_release(controller: Node, pointer_id: int, cancelled: bool = false) -> void:
	var event := InputEventScreenTouch.new()
	event.index = pointer_id
	event.pressed = false
	event.canceled = cancelled
	controller.call("_unhandled_input", event)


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


func _test_camera_lifecycle_resets(rig: Node) -> void:
	# Losing app focus and changing viewport geometry must clear stale screen-space
	# pointers and inertia, but must not destroy an in-progress focus/restore tween.
	rig.call("_cancel_focus_transition", true)
	rig.call("focus_on", Vector3(44.0, 0.0, 26.0), 36.0)
	var focus_tween: Tween = rig.get("_focus_tween")
	_check(bool(rig.get("is_focus_animating")) and is_instance_valid(focus_tween) and focus_tween.is_valid(), "lifecycle fixture starts a live focus tween")

	# Seed the stale OS pointer state directly. Dispatching a second live touch
	# would correctly count as a user gesture and interrupt object focus.
	rig.set("touch_points", {
		71: Vector2(120.0, 160.0),
		72: Vector2(220.0, 160.0)
	})
	rig.set("pan_velocity", Vector2(240.0, -180.0))
	rig.call("_notification", Node.NOTIFICATION_APPLICATION_FOCUS_OUT)
	_check((rig.get("touch_points") as Dictionary).is_empty(), "application focus loss clears all active touch pointers")
	_check((rig.get("pan_velocity") as Vector2) == Vector2.ZERO, "application focus loss clears residual camera movement")
	_check(bool(rig.get("is_focus_animating")) and is_instance_valid(rig.get("_focus_tween")) and (rig.get("_focus_tween") as Tween).is_valid(), "application focus loss preserves the independent focus transition")

	rig.set("touch_points", {
		73: Vector2(130.0, 170.0),
		74: Vector2(230.0, 170.0)
	})
	rig.set("pan_velocity", Vector2(-210.0, 90.0))
	rig.call("_on_viewport_size_changed")
	_check((rig.get("touch_points") as Dictionary).is_empty(), "viewport resize or orientation change clears stale touch pointers")
	_check((rig.get("pan_velocity") as Vector2) == Vector2.ZERO, "viewport resize clears residual camera movement")
	_check(bool(rig.get("is_focus_animating")) and is_instance_valid(rig.get("_focus_tween")) and (rig.get("_focus_tween") as Tween).is_valid(), "viewport resize preserves the independent focus transition")

	# A new pointer must begin from a fresh baseline after the reset.
	_dispatch_touch_start(rig, 75, Vector2(300.0, 210.0))
	_check((rig.get("touch_points") as Dictionary).has(75), "new touch is accepted after lifecycle reset")
	_check((rig.get("touch_points") as Dictionary).size() == 1, "post-reset touch starts a fresh single-pointer session")
	_dispatch_touch_release(rig, 75)
	rig.call("_cancel_focus_transition", true)
	_check(not bool(rig.get("is_focus_animating")) and not bool(rig.get("_saved_view_valid")), "lifecycle regression fixture cleans up focus state")
