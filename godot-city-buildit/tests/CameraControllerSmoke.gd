extends Node

const CameraControllerScript = preload("res://scripts/systems/CameraController.gd")
const SymbolFontScript = preload("res://scripts/ui/SymbolFont.gd")

var failures: int = 0

func _ready() -> void:
	call_deferred("_run")

func _run() -> void:
	var symbol_font: Font = SymbolFontScript.get_font()
	_check(symbol_font.get_fallbacks().has(SymbolFontScript.FALLBACK_FONT), "Noto Sans Symbols 2 links the vendored symbol fallback")
	_check(SymbolFontScript.install_global_fallback(), "shared symbol font is installed as the global UI fallback")
	_check(ThemeDB.fallback_font.get_fallbacks().has(symbol_font), "default UI font keeps its original face and adds the symbol fallback")
	for codepoint in SymbolFontScript.REQUIRED_CAMERA_GLYPHS + SymbolFontScript.REQUIRED_UI_GLYPHS:
		var available := SymbolFontScript.FONT.has_char(codepoint) or SymbolFontScript.FALLBACK_FONT.has_char(codepoint)
		_check(available, "shared symbol font chain contains U+%04X" % codepoint)
	_check(SymbolFontScript.has_required_glyphs(), "shared symbol font chain contains every audited UI glyph")
	var all_ui_glyphs := ""
	for codepoint in SymbolFontScript.REQUIRED_CAMERA_GLYPHS + SymbolFontScript.REQUIRED_UI_GLYPHS:
		all_ui_glyphs += String.chr(codepoint)
	_check(symbol_font.get_string_size(all_ui_glyphs, HORIZONTAL_ALIGNMENT_LEFT, -1.0, 19).x > 0.0, "shared symbol font measures the complete audited glyph set")
	var probe_label := Label.new()
	probe_label.text = all_ui_glyphs
	add_child(probe_label)
	var probe_button := Button.new()
	probe_button.text = all_ui_glyphs
	add_child(probe_button)
	var probe_line_edit := LineEdit.new()
	probe_line_edit.text = all_ui_glyphs
	add_child(probe_line_edit)
	await get_tree().process_frame
	_check(probe_label.get_theme_font("font").get_fallbacks().has(symbol_font), "Labels in every form inherit the global symbol fallback")
	_check(probe_button.get_theme_font("font").get_fallbacks().has(symbol_font), "Buttons in every form inherit the global symbol fallback")
	_check(probe_line_edit.get_theme_font("font").get_fallbacks().has(symbol_font), "LineEdit inputs in account and tutorial forms inherit the global symbol fallback")
	var expansion_panel := Control.new()
	expansion_panel.set_script(load("res://scripts/ui/LandExpansionPanel.gd"))
	add_child(expansion_panel)
	await get_tree().process_frame
	expansion_panel.call("_rebuild_panel")
	await get_tree().process_frame
	var expansion_confirm := expansion_panel.find_child("ConfirmLandExpansion", true, false) as Button
	_check(is_instance_valid(expansion_confirm) and expansion_confirm.text.contains("✓") and expansion_confirm.get_theme_font("font").get_fallbacks().has(symbol_font), "Expand City Area confirm control renders its check glyph through the shared fallback")
	var banner := Control.new()
	banner.set_script(load("res://scripts/ui/CityNameBanner.gd"))
	add_child(banner)
	await get_tree().process_frame
	var city_name_label := banner.get_node_or_null("CityNameValue") as Label
	_check(is_instance_valid(city_name_label) and city_name_label.get_theme_font("font").get_fallbacks().has(symbol_font), "the separate Persian/Arabic city-name font retains symbol fallback support")
	probe_label.queue_free()
	probe_button.queue_free()
	probe_line_edit.queue_free()
	expansion_panel.queue_free()
	banner.queue_free()
	var bootstrap_source := FileAccess.get_file_as_string("res://scripts/GameBootstrap.gd")
	_check(bootstrap_source.contains("SymbolFontScript.install_global_fallback()"), "global symbol fallback is installed before scene children enter the tree")
	var camera_controls_source := FileAccess.get_file_as_string("res://scripts/ui/CameraTouchControls.gd")
	_check(camera_controls_source.contains('button.add_theme_font_override("font", SYMBOL_FONT.get_font())'), "camera controls use the shared symbol-only font chain")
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
	var initial_city_frame: Dictionary = rig.call("_get_owned_city_frame")
	_check(rig.global_position.is_equal_approx(initial_city_frame.center), "camera initializes at the center of the actual owned city bounds")
	_check(is_equal_approx(float(rig.get("current_zoom")), float(initial_city_frame.zoom)), "camera initializes at the viewport-fitted city distance")

	await _test_touch_event_transitions(rig, camera)
	await _test_full_touch_direction_matrix(rig, camera)
	_test_camera_lifecycle_resets(rig)
	_test_pending_pinch_reset(rig)

	_check(rig.get_node_or_null("OrbitPivot/TiltPivot/Camera3D") == camera, "camera rig hierarchy")
	_check(absf(float(rig.get("current_zoom")) - 110.0) < 0.01, "default camera distance")

	rig.call("_zoom", 10000.0)
	_check(absf(float(rig.get("current_zoom")) - float(rig.get("max_zoom"))) < 0.01, "zoom upper bound")
	rig.call("_zoom", -10000.0)
	_check(absf(float(rig.get("current_zoom")) - 45.0) < 0.01, "minimum building-inspection zoom distance")
	_check(absf(float(rig.get("max_zoom")) - 190.0) < 0.01, "maximum coastal-overview zoom distance")
	var portrait_fit := CameraControllerScript.fit_zoom_for_bounds(Vector2(96.0, 96.0), Vector2(390.0, 844.0), 62.0, 42.0, -45.0, 1.08)
	var landscape_fit := CameraControllerScript.fit_zoom_for_bounds(Vector2(96.0, 96.0), Vector2(844.0, 390.0), 62.0, 42.0, -45.0)
	_check(portrait_fit > landscape_fit, "city framing adapts to portrait and landscape aspect ratios")
	_check(portrait_fit <= 190.0 and portrait_fit >= 45.0 and landscape_fit <= 190.0 and landscape_fit >= 45.0, "automatic city framing respects supported zoom bounds in both orientations")
	for pan_direction in [Vector2.UP, Vector2.DOWN, Vector2.LEFT, Vector2.RIGHT, Vector2(1.0, 1.0).normalized(), Vector2(-1.0, 1.0).normalized(), Vector2(1.0, -1.0).normalized(), Vector2(-1.0, -1.0).normalized()]:
		var pan_delta: Vector3 = CameraControllerScript.screen_delta_to_ground_pan(pan_direction * 24.0, 110.0, 25.0, 62.0, Vector2(390.0, 844.0), -45.0)
		_check(pan_delta.length() > 0.001 and is_finite(pan_delta.x) and is_finite(pan_delta.z), "screen pan remains finite and responsive at every screen-edge direction")
		_check(is_equal_approx(pan_delta.y, 0.0), "screen pan never changes camera ground height")
	_check(is_equal_approx(float(rig.get("world_min_x")), -420.0) and is_equal_approx(float(rig.get("world_max_x")), 1100.0), "camera horizontal bounds include the complete inland-to-offshore world")
	_check(is_equal_approx(float(rig.get("world_min_z")), -320.0) and is_equal_approx(float(rig.get("world_max_z")), 320.0), "camera vertical bounds include both north and south sea edges")
	_check(is_equal_approx(CameraControllerScript.clamp_focus_axis(1500.0, -420.0, 1100.0), 1100.0), "camera focus can reach the offshore edge")
	_check(is_equal_approx(CameraControllerScript.clamp_focus_axis(-900.0, -420.0, 1100.0), -420.0), "camera focus cannot leave the west world edge")
	_check(is_equal_approx(CameraControllerScript.clamp_focus_axis(5.0, -10.0, 10.0, -20.0, 20.0), 0.0), "oversized viewport footprint is centered safely within the world")

	rig.call("adjust_orbit", 15.0)
	_check(absf(float(rig.get("_orbit_target_degrees")) + 30.0) < 0.01, "yaw target accepts a normal rightward rotation")
	rig.call("adjust_orbit", 10000.0)
	_check(absf(float(rig.get("_orbit_target_degrees")) - 9970.0) < 0.01, "yaw remains free beyond a full revolution")
	rig.call("adjust_orbit", -10000.0)
	_check(absf(float(rig.get("_orbit_target_degrees")) + 30.0) < 0.01, "yaw remains free in the reverse direction")
	rig.call("adjust_orbit", 15.0)
	_check(absf(float(rig.get("_orbit_target_degrees")) + 15.0) < 0.01, "yaw target is eased without an artificial limit")
	rig.call("adjust_tilt", 100.0)
	_check(absf(float(rig.get("_tilt_target_degrees")) - 65.0) < 0.01, "maximum 65-degree downward-facing tilt bound")
	rig.call("adjust_tilt", -1000.0)
	_check(absf(float(rig.get("_tilt_target_degrees")) - 25.0) < 0.01, "minimum safe downward-facing tilt bound")

	rig.call("reset_view")
	_check(bool(rig.get("is_focus_animating")) and is_instance_valid(rig.get("_focus_tween")), "reset view must use a live interruptible Motion Tween")
	_check(absf(float(rig.get("_orbit_target_degrees")) + 45.0) < 0.01, "reset yaw target")
	_check(absf(float(rig.get("_tilt_target_degrees")) - 42.0) < 0.01, "reset tilt target returns to default pitch")
	var reset_frame: Dictionary = rig.call("_get_owned_city_frame")
	_check(absf(float(rig.get("focus_zoom_target")) - float(reset_frame.zoom)) < 0.01, "reset zoom target returns to the fitted city overview")

	# Focus must preserve the original overview across repeated object selections,
	# then restore position, zoom, yaw and pitch as one interruptible transition.
	rig.call("_cancel_focus_transition", true)
	rig.global_position = Vector3(12.0, 0.0, -30.0)
	rig.set("current_zoom", 100.0)
	rig.get_node("OrbitPivot").rotation_degrees.y = -35.0
	rig.set("camera_pitch_degrees", 34.0)
	rig.call("_update_camera_transform")
	var saved_position: Vector3 = rig.global_position
	rig.call("focus_on", Vector3(40.0, 0.0, 20.0), 22.0)
	_check(bool(rig.get("_saved_view_valid")), "object focus captures the overview camera state")
	_check((rig.get("_saved_view_position") as Vector3).is_equal_approx(saved_position), "focus snapshot stores the original world position")
	rig.call("_reset_touch_session")
	_check(bool(rig.get("is_focus_animating")) and is_instance_valid(rig.get("_focus_tween")), "OS touch-session cancellation must not interrupt a camera focus transition")
	await get_tree().create_timer(0.1).timeout
	rig.call("focus_on", Vector3(60.0, 0.0, 30.0), 20.0)
	_check((rig.get("_saved_view_position") as Vector3).is_equal_approx(saved_position), "switching focused objects does not overwrite the original overview")
	await get_tree().create_timer(0.1).timeout
	rig.call("restore_focus")
	_check((rig.get("focus_target") as Vector3).is_equal_approx(saved_position), "restore targets the exact saved camera position")
	_check(absf(float(rig.get("focus_zoom_target")) - 100.0) < 0.01, "restore targets the saved zoom distance")
	_check(bool(rig.get("_restore_after_focus_tween")), "restore transition owns snapshot cleanup")
	# Exercise the complete object-focus lifecycle, not only its requested targets.
	# The tween duration is distance-scaled and capped at 1.2 seconds.
	await get_tree().create_timer(1.35).timeout
	_check(rig.global_position.is_equal_approx(saved_position), "completed restore returns to the exact original camera position")
	_check(absf(float(rig.get("current_zoom")) - 100.0) < 0.01, "completed restore returns to the exact original zoom")
	_check(absf(float(rig.get_node("OrbitPivot").rotation_degrees.y) + 35.0) < 0.05, "completed restore returns to the exact original yaw")
	_check(absf(float(rig.get("camera_pitch_degrees")) - 34.0) < 0.05, "completed restore returns to the exact original pitch")
	_check(not bool(rig.get("_saved_view_valid")) and not bool(rig.get("is_focus_animating")), "completed restore releases the saved view and focus animation state")
	rig.call("focus_on", Vector3(30.0, 0.0, 15.0), 24.0)
	_check(bool(rig.get("is_focus_animating")), "a new object focus starts after restore completes")
	rig.call("adjust_orbit", 2.0)
	_check(not bool(rig.get("is_focus_animating")) and not bool(rig.get("_saved_view_valid")), "manual camera input interrupts object focus and clears its snapshot")

	rig.set("camera_pitch_degrees", 65.0)
	rig.call("_update_camera_transform")
	_check(camera.projection == Camera3D.PROJECTION_PERSPECTIVE, "maximum permitted city-view angle retains perspective projection")
	_check(camera.global_position.y > 0.0, "downward camera tilt keeps the camera physically above the ground plane")
	var downward_forward := -camera.global_transform.basis.z.normalized()
	_check(downward_forward.y < 0.0, "positive pitch points the camera toward the ground without moving its mount below ground")
	rig.set("camera_pitch_degrees", 25.0)
	rig.call("_update_camera_transform")
	_check(camera.projection == Camera3D.PROJECTION_PERSPECTIVE, "minimum safe downward-facing angle retains perspective projection")
	_check(camera.global_position.y > 0.0, "minimum pitch keeps the camera physically above the ground plane")
	var minimum_forward := -camera.global_transform.basis.z.normalized()
	_check(minimum_forward.y < 0.0, "minimum pitch still points toward the ground and cannot cross the horizon")
	_check(absf(camera.global_position.y - float(rig.get("current_zoom")) * sin(deg_to_rad(25.0))) < 0.1, "camera mount height follows the selected safe pitch angle")
	var screen_size := rig.get_viewport().get_visible_rect().size
	var upper_edge_ground: Variant = rig.call("_screen_to_ground", Vector2(screen_size.x * 0.5, 0.0))
	var lower_edge_ground: Variant = rig.call("_screen_to_ground", Vector2(screen_size.x * 0.5, screen_size.y))
	_check(upper_edge_ground is Vector3 and lower_edge_ground is Vector3, "ground mapping remains defined at both viewport edges when the top ray faces the horizon")
	if upper_edge_ground is Vector3 and lower_edge_ground is Vector3:
		_check((upper_edge_ground as Vector3).distance_to(lower_edge_ground as Vector3) > 0.1, "upper and lower viewport edges map to distinct stable ground positions")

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
	var startup_frame: Dictionary = rig.call("_get_owned_city_frame")
	rig.call("play_startup_intro")
	_check(bool(rig.get("_startup_intro_played")), "startup camera intro is marked as played")
	_check(bool(rig.get("is_focus_animating")) and is_instance_valid(rig.get("_focus_tween")), "startup camera intro uses the existing interruptible tween")
	_check(rig.global_position.is_equal_approx(startup_frame.center + Vector3(-15.0, 0.0, 14.0)), "startup intro begins from a wider view around the real city center")
	_check(is_equal_approx(float(rig.get("current_zoom")), minf(float(rig.get("max_zoom")), maxf(145.0, float(startup_frame.zoom) * 1.18))), "startup intro begins wider than the fitted city overview")
	_check(is_equal_approx(float(rig.get("_orbit_target_degrees")), -45.0) and is_equal_approx(float(rig.get("_tilt_target_degrees")), 42.0), "startup intro targets the standard city yaw and pitch")
	_check(rig.focus_target.is_equal_approx(startup_frame.center) and is_equal_approx(float(rig.get("focus_zoom_target")), float(startup_frame.zoom)), "startup intro settles on the fitted city overview")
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
	_check(rig.global_position.is_equal_approx(startup_frame.center), "completed startup intro reaches the actual city center")
	_check(is_equal_approx(float(rig.get("current_zoom")), float(startup_frame.zoom)), "completed startup intro reaches the viewport-fitted city distance")
	_check(absf(float(rig.get_node("OrbitPivot").rotation_degrees.y) + 45.0) < 0.05, "completed startup intro reaches the standard camera yaw")
	_check(absf(float(rig.get("camera_pitch_degrees")) - 42.0) < 0.05, "completed startup intro reaches the standard camera pitch")

	# The deterministic sky acceptance view is applied before GameBootstrap
	# finishes loading; its later startup fly-in must not overwrite that view.
	rig.set("_startup_intro_played", false)
	rig.set("_sky_acceptance_enabled", true)
	var sky_acceptance_position := rig.global_position
	var sky_acceptance_zoom := float(rig.get("current_zoom"))
	var sky_acceptance_yaw := float(rig.get_node("OrbitPivot").rotation_degrees.y)
	rig.call("play_startup_intro")
	_check(bool(rig.get("_startup_intro_played")), "sky acceptance marks the startup intro as consumed")
	_check(not bool(rig.get("is_focus_animating")), "startup fly-in is suppressed during sky acceptance")
	_check(rig.global_position.is_equal_approx(sky_acceptance_position), "startup fly-in does not move the sky acceptance camera")
	_check(is_equal_approx(float(rig.get("current_zoom")), sky_acceptance_zoom), "startup fly-in does not change sky acceptance zoom")
	_check(is_equal_approx(float(rig.get_node("OrbitPivot").rotation_degrees.y), sky_acceptance_yaw), "startup fly-in does not change sky acceptance yaw")

	rig.queue_free()
	await get_tree().process_frame
	if failures == 0:
		print("[CameraControllerSmoke] PASS")
	else:
		push_error("[CameraControllerSmoke] FAILURES: %d" % failures)
	get_tree().quit(1 if failures > 0 else 0)



func _test_pending_pinch_reset(rig: Node3D) -> void:
	# HUD/modal ownership must discard an unfinished paired-touch update.
	# Otherwise its stale distance delta can be applied to the next tilt gesture.
	rig.set("touch_points", {11: Vector2(100.0, 100.0), 12: Vector2(200.0, 100.0)})
	rig.set("_multi_touch_gesture_active", true)
	rig.set("_pinch_update_pending", true)
	rig.set("_pending_pinch_previous_points", {11: Vector2(100.0, 100.0), 12: Vector2(200.0, 100.0)})
	rig.set("_pending_pinch_moved_ids", {11: true})
	rig.set("_pending_pinch_elapsed_seconds", 0.05)
	rig.call("_reset_touch_session")
	_check((rig.get("touch_points") as Dictionary).is_empty(), "touch reset clears active pointers")
	_check(not bool(rig.get("_pinch_update_pending")), "touch reset cancels a pending pinch update")
	_check((rig.get("_pending_pinch_previous_points") as Dictionary).is_empty(), "touch reset clears the stale pinch baseline")
	_check((rig.get("_pending_pinch_moved_ids") as Dictionary).is_empty(), "touch reset clears paired-pointer movement tracking")
	_check(is_equal_approx(float(rig.get("_pending_pinch_elapsed_seconds")), 0.0), "touch reset clears the pending pinch grace timer")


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
	_check((rig.get("pan_velocity") as Vector2).length() > 0.0 and (rig.get("pan_velocity") as Vector2).length() <= 700.0, "one-finger pan keeps only bounded inertia")

	# A stationary first finger and a moving second finger must rotate immediately.
	var second_position := center + Vector2(0.0, 70.0)
	_dispatch_touch_start(rig, 22, second_position)
	_check(bool(rig.get("_multi_touch_gesture_active")), "second touch takes ownership of the multi-touch session")
	var yaw_before := float(rig.get("_orbit_target_degrees"))
	var zoom_before := float(rig.get("current_zoom"))
	var pitch_before := float(rig.get("camera_pitch_degrees"))
	_dispatch_touch_drag(rig, 22, second_position + Vector2(24.0, 0.0))
	rig.call("_flush_pending_pinch_update")
	_check(absf(float(rig.get("_orbit_target_degrees")) - yaw_before) > 0.1, "fixed-first-finger orbit updates the smoothed target during the active drag event")
	_check(float(rig.get("current_zoom")) >= float(rig.get("min_zoom")) and float(rig.get("current_zoom")) <= float(rig.get("max_zoom")), "twist keeps zoom within the configured range")
	_check(is_equal_approx(float(rig.get("camera_pitch_degrees")), pitch_before), "horizontal orbit input does not introduce unintended tilt")

	# The inverse ownership arrangement must work too: the second finger stays fixed.
	var fixed_second_yaw_before := float(rig.get("_orbit_target_degrees"))
	_dispatch_touch_drag(rig, 11, first_position + Vector2(44.0, 0.0))
	rig.call("_flush_pending_pinch_update")
	_check(absf(float(rig.get("_orbit_target_degrees")) - fixed_second_yaw_before) > 0.1, "fixed-second-finger orbit updates the smoothed target during the active drag event")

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
	_check((rig.get("pan_velocity") as Vector2).length() <= 700.0, "last pointer release keeps camera inertia bounded")

	# Two-finger translation, pinch and twist must update independently in one gesture.
	var gesture_first := center + Vector2(-60.0, 0.0)
	var gesture_second := center + Vector2(60.0, 0.0)
	rig.set("current_zoom", 110.0)
	rig.set("camera_pitch_degrees", 25.0)
	rig.set("_tilt_target_degrees", 42.0)
	rig.set("_orbit_target_degrees", -45.0)
	rig.get_node("OrbitPivot").rotation_degrees.y = -45.0
	_dispatch_touch_start(rig, 51, gesture_first)
	_dispatch_touch_start(rig, 52, gesture_second)
	var simultaneous_zoom_before := float(rig.get("current_zoom"))
	var simultaneous_yaw_before := float(rig.get("_orbit_target_degrees"))
	var simultaneous_pitch_before := float(rig.get("_tilt_target_degrees"))
	gesture_first += Vector2(-10.0, 10.0)
	_dispatch_touch_drag(rig, 51, gesture_first)
	gesture_second += Vector2(10.0, 30.0)
	_dispatch_touch_drag(rig, 52, gesture_second)
	rig.call("_flush_pending_pinch_update")
	_check(not is_equal_approx(float(rig.get("current_zoom")), simultaneous_zoom_before), "two-finger pinch zoom remains active during simultaneous twist and vertical translation")
	_check(not is_equal_approx(float(rig.get("_orbit_target_degrees")), simultaneous_yaw_before), "two-finger twist rotates horizontally while pinch and tilt are active")
	_check(float(rig.get("_tilt_target_degrees")) > simultaneous_pitch_before, "same-direction downward movement of both fingers tilts toward the ground")
	_check(float(rig.get("_tilt_target_degrees")) <= 65.0 and float(rig.get("_tilt_target_degrees")) >= 25.0, "two-finger tilt stays inside the 25-to-65-degree safe downward-only interval")
	# End this two-pointer case before opening the next one. Leaving pointers 51/52
	# active would create four simultaneous contacts and invalidate the pair-only test.
	_dispatch_touch_release(rig, 52)
	_dispatch_touch_release(rig, 51)
	_check((rig.get("touch_points") as Dictionary).is_empty(), "completed two-finger gesture releases both pointers before the next case")
	# Parallel vertical movement is a tilt gesture, not a transient pinch,
	# even when Godot reports the two finger drags as separate input events.
	var parallel_first := center + Vector2(-60.0, -20.0)
	var parallel_second := center + Vector2(60.0, -20.0)
	rig.set("current_zoom", 110.0)
	rig.set("camera_pitch_degrees", 42.0)
	rig.set("_tilt_target_degrees", 42.0)
	_dispatch_touch_start(rig, 56, parallel_first)
	_dispatch_touch_start(rig, 57, parallel_second)
	var parallel_zoom_before := float(rig.get("current_zoom"))
	parallel_first.y += 24.0
	parallel_second.y += 24.0
	_dispatch_touch_drag(rig, 56, parallel_first)
	_dispatch_touch_drag(rig, 57, parallel_second)
	rig.call("_flush_pending_pinch_update")
	_check(is_equal_approx(float(rig.get("current_zoom")), parallel_zoom_before), "parallel two-finger vertical translation never changes zoom")
	_check(float(rig.get("_tilt_target_degrees")) > 42.0, "parallel two-finger vertical translation still tilts toward the ground")
	_dispatch_touch_release(rig, 57)
	_dispatch_touch_release(rig, 56)

	# WebGL may deliver the contacts of one browser touchMove in separate
	# rendered frames. The first half-update must remain pending, not zoom.
	var split_first := center + Vector2(-60.0, -20.0)
	var split_second := center + Vector2(60.0, -20.0)
	rig.set("current_zoom", 110.0)
	rig.set("_tilt_target_degrees", 42.0)
	_dispatch_touch_start(rig, 58, split_first)
	_dispatch_touch_start(rig, 59, split_second)
	var split_zoom_before := float(rig.get("current_zoom"))
	split_first.y += 24.0
	_dispatch_touch_drag(rig, 58, split_first)
	await get_tree().process_frame
	_check(is_equal_approx(float(rig.get("current_zoom")), split_zoom_before), "first half of split WebGL two-finger translation cannot trigger pinch zoom")
	split_second.y += 24.0
	_dispatch_touch_drag(rig, 59, split_second)
	rig.call("_flush_pending_pinch_update")
	_check(is_equal_approx(float(rig.get("current_zoom")), split_zoom_before), "split-frame parallel translation preserves zoom after both contacts arrive")
	_check(float(rig.get("_tilt_target_degrees")) > 42.0, "split-frame parallel translation still applies vertical tilt")
	_dispatch_touch_release(rig, 59)
	_dispatch_touch_release(rig, 58)

	# A true radial pinch with only one moving contact still zooms after the
	# bounded pair-settling grace period.
	var radial_first := center + Vector2(-60.0, 40.0)
	var radial_second := center + Vector2(60.0, 40.0)
	rig.set("current_zoom", 110.0)
	_dispatch_touch_start(rig, 60, radial_first)
	_dispatch_touch_start(rig, 61, radial_second)
	radial_second.x += 24.0
	_dispatch_touch_drag(rig, 61, radial_second)
	await get_tree().create_timer(0.24).timeout
	_check(not is_equal_approx(float(rig.get("current_zoom")), 110.0), "single-contact radial pinch remains responsive after pair-settling grace")
	_dispatch_touch_release(rig, 61)
	_dispatch_touch_release(rig, 60)

	# A single finger is never allowed to tilt or orbit the camera.
	var single_pitch_before := float(rig.get("_tilt_target_degrees"))
	var single_yaw_before := float(rig.get("_orbit_target_degrees"))
	_dispatch_touch_start(rig, 53, center)
	_dispatch_touch_drag(rig, 53, center + Vector2(0.0, -180.0))
	_check(is_equal_approx(float(rig.get("_tilt_target_degrees")), single_pitch_before), "single-finger vertical drag cannot tilt toward the sky")
	_check(is_equal_approx(float(rig.get("_orbit_target_degrees")), single_yaw_before), "single-finger drag cannot orbit the camera")
	_dispatch_touch_release(rig, 53)

	# Extreme two-finger movement must clamp at 60 degrees; upward movement
	# can return only to the 42-degree default and can never reveal the sky.
	var limit_first := center + Vector2(-70.0, 0.0)
	var limit_second := center + Vector2(70.0, 0.0)
	rig.set("_tilt_target_degrees", 42.0)
	rig.set("camera_pitch_degrees", 25.0)
	_dispatch_touch_start(rig, 54, limit_first)
	_dispatch_touch_start(rig, 55, limit_second)
	for step in range(24):
		limit_first.y += 18.0
		limit_second.y += 18.0
		_dispatch_touch_drag(rig, 54, limit_first)
		_dispatch_touch_drag(rig, 55, limit_second)
		rig.call("_flush_pending_pinch_update")
	_check(is_equal_approx(float(rig.get("_tilt_target_degrees")), 65.0), "two-finger downward tilt stops at the 65-degree safe maximum")
	for step in range(30):
		limit_first.y -= 18.0
		limit_second.y -= 18.0
		_dispatch_touch_drag(rig, 54, limit_first)
		_dispatch_touch_drag(rig, 55, limit_second)
		rig.call("_flush_pending_pinch_update")
	_check(is_equal_approx(float(rig.get("_tilt_target_degrees")), 25.0), "upward two-finger movement stops at the 25-degree safe minimum and cannot point at sky")
	_dispatch_touch_release(rig, 55)
	_dispatch_touch_release(rig, 54)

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
	rig.set("camera_pitch_degrees", 25.0)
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


func _test_full_touch_direction_matrix(rig: Node3D, camera: Camera3D) -> void:
	# Exercise single-finger pan in eight compass directions, including diagonals.
	var center := rig.get_viewport().get_visible_rect().size * 0.5
	var pan_origin := rig.global_position
	for direction_index in range(8):
		var direction := Vector2.RIGHT.rotated(deg_to_rad(float(direction_index) * 45.0))
		_dispatch_touch_start(rig, 101, center)
		_dispatch_touch_drag(rig, 101, center + direction * 18.0)
		_check(rig.global_position.distance_to(pan_origin) > 0.001, "single-finger pan responds in compass direction %d" % direction_index)
		_check(rig.global_position.y == 0.0, "single-finger pan keeps the rig on the ground plane in direction %d" % direction_index)
		_check(rig.global_position.x >= float(rig.get("world_min_x")) - 0.01 and rig.global_position.x <= float(rig.get("world_max_x")) + 0.01, "single-finger pan respects east-west bounds in direction %d" % direction_index)
		_check(rig.global_position.z >= float(rig.get("world_min_z")) - 0.01 and rig.global_position.z <= float(rig.get("world_max_z")) + 0.01, "single-finger pan respects north-south bounds in direction %d" % direction_index)
		_dispatch_touch_release(rig, 101)
		rig.global_position = pan_origin
		rig.call("_update_camera_transform")

	# Sweep camera zoom, yaw and pitch extrema/intermediate values. Camera mount
	# height must remain finite and above terrain for every combination.
	var zoom_values: Array[float] = [45.0, 110.0, 190.0]
	var yaw_values: Array[float] = [-720.0, -45.0, 360.0]
	for zoom_value in zoom_values:
		rig.set("current_zoom", zoom_value)
		for yaw_value in yaw_values:
			rig.get_node("OrbitPivot").rotation_degrees.y = yaw_value
			for pitch_step in range(25, 66, 5):
				var pitch_value := float(pitch_step)
				rig.set("camera_pitch_degrees", pitch_value)
				rig.call("_update_camera_transform")
				_check(is_finite(camera.global_position.x) and is_finite(camera.global_position.y) and is_finite(camera.global_position.z), "camera position remains finite at zoom %.0f yaw %.0f pitch %.0f" % [zoom_value, yaw_value, pitch_value])
				_check(camera.global_position.y > 0.0, "camera mount remains above ground at zoom %.0f yaw %.0f pitch %.0f" % [zoom_value, yaw_value, pitch_value])
				_check(absf(camera.global_position.y - zoom_value * sin(deg_to_rad(pitch_value))) < 0.1, "camera mount height is tilt-independent at zoom %.0f yaw %.0f pitch %.0f" % [zoom_value, yaw_value, pitch_value])
				var forward := -camera.global_transform.basis.z.normalized()
				if pitch_value > 0.0:
					_check(forward.y < 0.0, "positive pitch points toward ground at %.0f degrees" % pitch_value)
				else:
					_check(forward.y < 0.0, "every allowed pitch remains directed toward the ground at %.0f degrees" % pitch_value)

	# Sweep all initial finger-axis orientations. A small twist and a pinch
	# must remain independent of the shared vertical translation.
	for axis_index in range(24):
		var axis := Vector2.RIGHT.rotated(deg_to_rad(float(axis_index) * 15.0))
		var tangent := Vector2(-axis.y, axis.x)
		var first_position := center - axis * 60.0
		var second_position := center + axis * 60.0
		rig.set("current_zoom", 110.0)
		rig.set("camera_pitch_degrees", 25.0)
		rig.set("_tilt_target_degrees", 42.0)
		rig.set("_orbit_target_degrees", -45.0)
		rig.get_node("OrbitPivot").rotation_degrees.y = -45.0
		_dispatch_touch_start(rig, 201, first_position)
		_dispatch_touch_start(rig, 202, second_position)
		var zoom_before := float(rig.get("current_zoom"))
		var yaw_before := float(rig.get("_orbit_target_degrees"))
		var pitch_before := float(rig.get("_tilt_target_degrees"))
		_dispatch_touch_drag(rig, 201, first_position - axis * 8.0 + tangent * 12.0 + Vector2(0.0, 8.0))
		_dispatch_touch_drag(rig, 202, second_position + axis * 8.0 - tangent * 12.0 + Vector2(0.0, 8.0))
		rig.call("_flush_pending_pinch_update")
		_check(float(rig.get("current_zoom")) != zoom_before, "combined two-finger movement retains pinch response for axis %d" % axis_index)
		_check(float(rig.get("_orbit_target_degrees")) != yaw_before, "combined two-finger movement retains twist response for axis %d" % axis_index)
		_check(float(rig.get("_tilt_target_degrees")) > pitch_before, "combined two-finger movement retains ground-tilt response for axis %d" % axis_index)
		_dispatch_touch_release(rig, 202)
		_dispatch_touch_release(rig, 201)

	# Restore the normal opening view so later lifecycle tests are independent.
	rig.call("_reset_touch_session")
	rig.global_position = Vector3(25.0, 0.0, 0.0)
	rig.set("current_zoom", 110.0)
	rig.set("camera_pitch_degrees", 25.0)
	rig.set("_tilt_target_degrees", 42.0)
	rig.set("_orbit_target_degrees", -45.0)
	rig.get_node("OrbitPivot").rotation_degrees.y = -45.0
	rig.call("_update_camera_transform")
	rig.call("_refresh_processing")
