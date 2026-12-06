extends Node3D
## Mobile-first city camera: one-finger pan, pinch-only two-finger zoom,
## explicit HUD/desktop orbit and tilt, focal anchoring and frame-rate-independent inertia.
##
## The rig origin is the pan target. OrbitPivot and TiltPivot isolate yaw and pitch;
## Camera3D owns only projection and distance.

@export var zoom_speed: float = 0.045
@export var min_zoom: float = 12.0
@export var max_zoom: float = 150.0
@export var world_min_x: float = -300.0
@export var world_max_x: float = 60.0
@export var world_min_z: float = -240.0
@export var world_max_z: float = 240.0
@export_range(20.0, 90.0, 1.0) var camera_pitch_degrees: float = 42.0
@export var pan_inertia_damping: float = 8.0
@export var focus_smoothing: float = 8.0
@export_range(0.1, 1.0, 0.05) var pan_screen_sensitivity: float = 0.85

@onready var orbit_pivot: Node3D = $OrbitPivot
@onready var tilt_pivot: Node3D = $OrbitPivot/TiltPivot
@onready var camera: Camera3D = $OrbitPivot/TiltPivot/Camera3D

var current_zoom: float = 70.0
var is_mouse_panning: bool = false
var last_mouse_position: Vector2 = Vector2.ZERO
var _last_single_touch_position: Vector2 = Vector2.ZERO
var touch_points: Dictionary = {}
var _multi_touch_gesture_active: bool = false
var last_pinch_distance: float = 0.0
var last_pinch_centroid: Vector2 = Vector2.ZERO
var last_pinch_angle: float = 0.0
var _two_finger_mode: StringName = &""
var _two_finger_dirty_ids: Dictionary = {}
var _two_finger_applied_points: Dictionary = {}
var _two_finger_applied_distance: float = 0.0
var pan_velocity: Vector2 = Vector2.ZERO
var focus_target: Vector3 = Vector3.ZERO
var focus_zoom_target: float = -1.0
var is_focus_animating := false
var _orbit_target_degrees: float = -45.0
var _tilt_target_degrees: float = 42.0
var _webgl_pan_diagnostic_count: int = 0
var _webgl_gesture_diagnostic_count: int = 0
var _webgl_zoom_diagnostic_count: int = 0
var _cached_pan_sensitivity: float = 0.85

const CAMERA_ANGLE_SMOOTHING := 12.0
const MIN_TILT_DEGREES := 20.0
const MAX_TILT_DEGREES := 90.0

const PAN_INERTIA_STOP_SPEED := 6.0
const PINCH_DEADZONE := 0.15
const TWO_FINGER_TILT_MIN_PIXELS := 2.5
const TWO_FINGER_TILT_MAX_DIVERGENCE := 5.0
const TWO_FINGER_TILT_STABLE_DISTANCE_RATIO := 0.035
const TWO_FINGER_TILT_STABLE_ANGLE := 0.025
const TWO_FINGER_TILT_SENSITIVITY := 0.12
const TWO_FINGER_ROTATION_DEADZONE := 0.0015
const TWO_FINGER_ANGLE_SENSITIVITY := 0.18
const TWO_FINGER_ANGLE_DEADZONE_PIXELS := 3.0
const TWO_FINGER_RADIAL_MIN_PIXELS := 1.0
const TOP_DOWN_PITCH_THRESHOLD := 89.95
const MAX_CAMERA_STEP := 1.0 / 10.0
const MAX_PAN_INERTIA_SPEED := 700.0

func _ready() -> void:
	rotation = Vector3.ZERO
	orbit_pivot.rotation_degrees.y = -45.0
	_tilt_target_degrees = camera_pitch_degrees
	_orbit_target_degrees = orbit_pivot.rotation_degrees.y
	# Start at a useful city overview rather than the empty coastal field. The
	# starter Gateway, owned plots and the first stretch of Pacific must share
	# the opening frame on a landscape phone viewport.
	global_position = Vector3(-9.0, 0.0, 2.5)
	camera.fov = 62.0
	# Explicitly retain a long world-view range for the 1,100 m offshore mesh.
	# Godot 4.3 defaults to 4,000 m; do not reduce it for the mobile city camera.
	camera.near = 0.1
	camera.far = 4000.0
	_update_camera_transform()
	camera.make_current()
	call_deferred("_log_webgl_camera_diagnostics")
	_ensure_camera_actions()
	_refresh_cached_pan_sensitivity()
	if GraphicsSettingsManager != null and not GraphicsSettingsManager.quality_changed.is_connected(_on_graphics_quality_changed):
		GraphicsSettingsManager.quality_changed.connect(_on_graphics_quality_changed)
	if not get_viewport().size_changed.is_connected(_on_viewport_size_changed):
		get_viewport().size_changed.connect(_on_viewport_size_changed)
	focus_target = global_position
	# No idle per-frame camera work: wake only for touch, inertia or focus.
	set_process(false)


func _log_webgl_camera_diagnostics() -> void:
	if not OS.has_feature("web"):
		return
	var viewport := get_viewport()
	var active_camera := viewport.get_camera_3d()
	var cameras := get_tree().root.find_children("*", "Camera3D", true, false)
	print("[WebGLDiagnostic] viewport_size=%s world_3d_id=%d camera_count=%d" % [str(viewport.get_visible_rect().size), viewport.world_3d.get_instance_id() if viewport.world_3d != null else 0, cameras.size()])
	for candidate in cameras:
		var candidate_camera := candidate as Camera3D
		print("[WebGLDiagnostic] camera=%s current=%s inside_tree=%s position=%s rotation=%s near=%.3f far=%.1f" % [str(candidate_camera.get_path()), str(candidate_camera.current), str(candidate_camera.is_inside_tree()), str(candidate_camera.global_position), str(candidate_camera.global_rotation_degrees), candidate_camera.near, candidate_camera.far])
	print("[WebGLDiagnostic] active_camera=%s rig=%s pitch=%.2f zoom=%.2f" % [str(active_camera.get_path()) if active_camera != null else "NONE", str(global_position), camera_pitch_degrees, current_zoom])

func _process(delta: float) -> void:
	if delta <= 0.0:
		return
	var step_delta := camera_step_delta(delta)
	# Flush pointer changes once per frame. Godot can report the two touch IDs
	# in separate events; waiting forever for both IDs to move drops valid
	# anchored gestures where one finger deliberately stays fixed.
	if not _two_finger_dirty_ids.is_empty():
		if BuildManager.is_moving:
			_two_finger_dirty_ids.clear()
		else:
			_apply_two_finger_gesture()
	if BuildManager.is_moving:
		pan_velocity = Vector2.ZERO
		is_focus_animating = false
		_refresh_processing()
		return
	if _is_road_mode():
		pan_velocity = Vector2.ZERO
	if is_focus_animating:
		global_position = interpolate_focus(global_position, focus_target, step_delta, focus_smoothing)
		if focus_zoom_target > 0.0:
			current_zoom = lerpf(current_zoom, focus_zoom_target, 1.0 - exp(-focus_smoothing * step_delta))
			_update_camera_transform()
		var position_done := global_position.distance_to(focus_target) <= 0.05
		var zoom_done := focus_zoom_target <= 0.0 or absf(current_zoom - focus_zoom_target) <= 0.05
		if position_done:
			global_position = focus_target
		if zoom_done:
			if focus_zoom_target > 0.0:
				current_zoom = focus_zoom_target
				_update_camera_transform()
			focus_zoom_target = -1.0
		if position_done and zoom_done:
			is_focus_animating = false
		_refresh_processing()
		return
	if not touch_points.is_empty() or is_mouse_panning:
		return
	var angle_weight := 1.0 - exp(-CAMERA_ANGLE_SMOOTHING * step_delta)
	var current_yaw := orbit_pivot.rotation_degrees.y
	var yaw_error := wrapf(_orbit_target_degrees - current_yaw, -180.0, 180.0)
	if absf(yaw_error) > 0.02:
		orbit_pivot.rotation_degrees.y = current_yaw + yaw_error * angle_weight
	var pitch_error := _tilt_target_degrees - camera_pitch_degrees
	if absf(pitch_error) > 0.02:
		camera_pitch_degrees = lerpf(camera_pitch_degrees, _tilt_target_degrees, angle_weight)
		_update_camera_transform()
	if pan_velocity.length() > PAN_INERTIA_STOP_SPEED:
		_pan(pan_velocity * step_delta)
		pan_velocity = decay_pan_velocity(pan_velocity, step_delta, pan_inertia_damping)
	else:
		pan_velocity = Vector2.ZERO
	_refresh_processing()

func _refresh_processing() -> void:
	var angle_pending := false
	if is_instance_valid(orbit_pivot):
		angle_pending = (
			absf(wrapf(_orbit_target_degrees - orbit_pivot.rotation_degrees.y, -180.0, 180.0)) > 0.02
			or absf(_tilt_target_degrees - camera_pitch_degrees) > 0.02
		)
	set_process(
		is_focus_animating
		or pan_velocity.length() > PAN_INERTIA_STOP_SPEED
		or angle_pending
		or not _two_finger_dirty_ids.is_empty()
	)

func focus_on(target_position: Vector3, target_zoom: float = -1.0) -> void:
	# Keep the rig at ground height; its origin is the exact horizontal orbit target.
	focus_target = Vector3(target_position.x, global_position.y, target_position.z)
	focus_zoom_target = clampf(target_zoom, min_zoom, max_zoom) if target_zoom > 0.0 else -1.0
	pan_velocity = Vector2.ZERO
	var position_needs_focus := global_position.distance_to(focus_target) > 0.05
	var zoom_needs_focus := focus_zoom_target > 0.0 and absf(current_zoom - focus_zoom_target) > 0.05
	is_focus_animating = position_needs_focus or zoom_needs_focus
	_refresh_processing()

static func camera_step_delta(delta: float) -> float:
	# Preserve the full elapsed time at 20 FPS and above. The old 1/30 s cap
	# silently discarded camera travel on slower phones, making inertia lag.
	# A 100 ms ceiling preserves low-end frame travel while preventing resume teleports.
	return minf(maxf(delta, 0.0), MAX_CAMERA_STEP)

static func clamp_pan_velocity(velocity: Vector2) -> Vector2:
	# Touch drivers can report very large screen_velocity spikes on Android.
	# Bound the inertial tail, not the live finger delta, to prevent jumps.
	if velocity.length_squared() <= MAX_PAN_INERTIA_SPEED * MAX_PAN_INERTIA_SPEED:
		return velocity
	return velocity.normalized() * MAX_PAN_INERTIA_SPEED


static func scale_pan_delta(world_delta: Vector3, sensitivity: float) -> Vector3:
	var factor := clampf(sensitivity, 0.1, 1.0)
	return Vector3(world_delta.x * factor, 0.0, world_delta.z * factor)


func _refresh_cached_pan_sensitivity() -> void:
	_cached_pan_sensitivity = clampf(pan_screen_sensitivity, 0.1, 1.0)
	if GraphicsSettingsManager != null:
		var preset := GraphicsSettingsManager.get_quality_preset(GraphicsSettingsManager.quality)
		if not preset.is_empty():
			_cached_pan_sensitivity = clampf(float(preset.get("camera_pan_sensitivity", pan_screen_sensitivity)), 0.1, 1.0)


func _on_graphics_quality_changed(_quality: String, settings: Dictionary) -> void:
	# Quality changes are rare; refresh once here instead of duplicating the
	# preset dictionary for every pointer-move event during camera panning.
	_cached_pan_sensitivity = clampf(float(settings.get("camera_pan_sensitivity", pan_screen_sensitivity)), 0.1, 1.0)


func _effective_pan_sensitivity() -> float:
	return _cached_pan_sensitivity

static func interpolate_focus(current: Vector3, target: Vector3, delta: float, smoothing: float) -> Vector3:
	var weight := 1.0 - exp(-maxf(0.0, smoothing) * maxf(0.0, delta))
	return current.lerp(target, weight)

static func decay_pan_velocity(velocity: Vector2, delta: float, damping: float) -> Vector2:
	return velocity * exp(-maxf(0.0, damping) * maxf(0.0, delta))

static func screen_pan_scale(zoom: float, fov_degrees: float, viewport_height: float, sensitivity: float = 0.82) -> float:
	if viewport_height <= 0.0:
		return 0.0
	return (2.0 * maxf(0.0, zoom) * tan(deg_to_rad(clampf(fov_degrees, 1.0, 179.0)) * 0.5) / viewport_height) * clampf(sensitivity, 0.1, 1.0)

static func pinch_zoom_delta(previous_distance: float, current_distance: float, sensitivity: float, camera_distance: float = 1.0) -> float:
	# Use a distance ratio rather than raw pixels: identical pinch scales must
	# produce identical zoom percentages on different phone resolutions.
	if previous_distance <= 0.001 or current_distance <= 0.001:
		return 0.0
	var exponent := clampf(maxf(0.0, sensitivity) * 10.0, 0.0, 2.0)
	var scale_factor := pow(current_distance / previous_distance, exponent)
	return maxf(0.0, camera_distance) * (scale_factor - 1.0)

static func touch_centroid(first: Vector2, second: Vector2) -> Vector2:
	return (first + second) * 0.5

static func touch_pair_distance(first: Vector2, second: Vector2) -> float:
	return first.distance_to(second)

static func touch_pair_angle(first: Vector2, second: Vector2) -> float:
	return (second - first).angle()

static func two_finger_angle_delta(first_delta: Vector2, second_delta: Vector2, sensitivity: float = 0.18) -> Vector2:
	# Preserve the legacy gesture contract used by gameplay input tests:
	# one finger may remain still as the pivot while the other controls yaw/pitch.
	const FIXED_FINGER_EPSILON := 3.0
	const MOVING_FINGER_DEADZONE := 3.5
	var active_delta := Vector2.ZERO
	if first_delta.length() <= FIXED_FINGER_EPSILON and second_delta.length() >= MOVING_FINGER_DEADZONE:
		active_delta = second_delta
	elif second_delta.length() <= FIXED_FINGER_EPSILON and first_delta.length() >= MOVING_FINGER_DEADZONE:
		active_delta = first_delta
	else:
		return Vector2.ZERO
	var factor := clampf(sensitivity, 0.01, 1.0)
	return Vector2(active_delta.x * factor, -active_delta.y * factor)


static func classify_stationary_pivot_motion(first_position: Vector2, second_position: Vector2, first_delta: Vector2, second_delta: Vector2) -> StringName:
	# Classify only clearly radial or clearly tangential movement. Diagonal/noisy
	# samples stay undecided instead of randomly switching between pinch and orbit.
	const FIXED_FINGER_EPSILON := 3.0
	const MOVING_FINGER_DEADZONE := 3.5
	const RADIAL_DOMINANCE_THRESHOLD := 0.72
	const TANGENTIAL_DOMINANCE_THRESHOLD := 0.45
	var axis := second_position - first_position
	if axis.length_squared() <= 0.0001:
		return &"undecided"
	var active_delta := Vector2.ZERO
	if first_delta.length() <= FIXED_FINGER_EPSILON and second_delta.length() >= MOVING_FINGER_DEADZONE:
		active_delta = second_delta
	elif second_delta.length() <= FIXED_FINGER_EPSILON and first_delta.length() >= MOVING_FINGER_DEADZONE:
		active_delta = first_delta
	else:
		return &"undecided"
	var alignment := absf(active_delta.normalized().dot(axis.normalized()))
	if alignment >= RADIAL_DOMINANCE_THRESHOLD:
		return &"pinch"
	if alignment <= TANGENTIAL_DOMINANCE_THRESHOLD:
		return &"angle"
	return &"undecided"


static func is_radial_two_finger_motion(first_position: Vector2, second_position: Vector2, first_delta: Vector2, second_delta: Vector2) -> bool:
	return classify_stationary_pivot_motion(first_position, second_position, first_delta, second_delta) == &"pinch"


static func wrapped_touch_angle_delta(previous_angle: float, current_angle: float) -> float:
	return wrapf(current_angle - previous_angle, -PI, PI)

static func classify_two_finger_tilt(first_delta: Vector2, second_delta: Vector2, previous_distance: float, current_distance: float, angle_delta: float) -> bool:
	if previous_distance <= 0.001:
		return false
	var distance_ratio := absf(current_distance - previous_distance) / previous_distance
	var vertical_divergence := absf(first_delta.y - second_delta.y)
	var shared_vertical_motion := (first_delta.y + second_delta.y) * 0.5
	return absf(shared_vertical_motion) >= TWO_FINGER_TILT_MIN_PIXELS and vertical_divergence <= TWO_FINGER_TILT_MAX_DIVERGENCE and distance_ratio <= TWO_FINGER_TILT_STABLE_DISTANCE_RATIO and absf(angle_delta) <= TWO_FINGER_TILT_STABLE_ANGLE

static func two_finger_rotation_delta(previous_first: Vector2, previous_second: Vector2, current_first: Vector2, current_second: Vector2) -> float:
	var previous_axis := previous_second - previous_first
	var current_axis := current_second - current_first
	if previous_axis.length_squared() <= 0.0001 or current_axis.length_squared() <= 0.0001:
		return 0.0
	return wrapped_touch_angle_delta(previous_axis.angle(), current_axis.angle())

static func is_valid_camera_value(value: float) -> bool:
	return not is_nan(value) and not is_inf(value)


static func apply_orbit_delta(current_y_degrees: float, angle_delta_radians: float) -> float:
	# Yaw is normalized but never clamped, so repeated twists can complete full turns.
	return wrapf(current_y_degrees + rad_to_deg(angle_delta_radians), -180.0, 180.0)

static func is_top_down_pitch(pitch_degrees: float) -> bool:
	return pitch_degrees >= TOP_DOWN_PITCH_THRESHOLD

func adjust_orbit(delta_degrees: float) -> void:
	_orbit_target_degrees = wrapf(_orbit_target_degrees + delta_degrees, -180.0, 180.0)
	pan_velocity = Vector2.ZERO
	_refresh_processing()

func adjust_tilt(delta_degrees: float) -> void:
	_tilt_target_degrees = clampf(_tilt_target_degrees + delta_degrees, MIN_TILT_DEGREES, MAX_TILT_DEGREES)
	pan_velocity = Vector2.ZERO
	_refresh_processing()

func reset_view() -> void:
	focus_target = Vector3(-9.0, 0.0, 2.5)
	focus_zoom_target = 70.0
	_orbit_target_degrees = -45.0
	_tilt_target_degrees = 42.0
	pan_velocity = Vector2.ZERO
	is_focus_animating = true
	_refresh_processing()

func _ensure_camera_actions() -> void:
	var defaults := {
		"camera_orbit_left": KEY_Q,
		"camera_orbit_right": KEY_E,
		"camera_tilt_up": KEY_PAGEUP,
		"camera_tilt_down": KEY_PAGEDOWN,
		"camera_reset": KEY_HOME
	}
	for action_name in defaults:
		if not InputMap.has_action(action_name):
			InputMap.add_action(action_name)
			var key_event := InputEventKey.new()
			key_event.physical_keycode = int(defaults[action_name])
			InputMap.action_add_event(action_name, key_event)

func _is_road_mode() -> bool:
	var scene = get_tree().current_scene
	var road_system = scene.get_node_or_null("World/RoadSystem") if scene else null
	return road_system != null and road_system.is_road_mode

func _unhandled_input(event: InputEvent) -> void:
	# Road drawing owns the complete world gesture stream while construction is active.
	# Let CityInput/RoadSystem receive every touch unchanged; never pinch/pan through a road stroke.
	if _is_road_mode() and (event is InputEventScreenTouch or event is InputEventScreenDrag):
		if event is InputEventScreenTouch and (not event.pressed or event.canceled):
			_reset_touch_session()
		return
	# Detail overlays own the complete pointer session; never move the city behind them.
	var scene := get_tree().current_scene
	var hud := scene.get_node_or_null("HUD") if is_instance_valid(scene) else null
	if event is InputEventScreenTouch or event is InputEventScreenDrag:
		if is_instance_valid(hud) and hud.has_method("has_active_native_ui_touch") and hud.has_active_native_ui_touch():
			# A HUD-owned finger blocks every world-camera pointer until release.
			touch_points.clear()
			_multi_touch_gesture_active = false
			last_pinch_distance = 0.0
			last_pinch_centroid = Vector2.ZERO
			last_pinch_angle = 0.0
			_two_finger_mode = &""
			_two_finger_dirty_ids.clear()
			_two_finger_applied_points.clear()
			_two_finger_applied_distance = 0.0
			_last_single_touch_position = Vector2.ZERO
			pan_velocity = Vector2.ZERO
			is_mouse_panning = false
			_refresh_processing()
			# Both world handlers must observe a blocked pointer to clear their own state.
			if should_consume_blocked_world_input(event):
				get_viewport().set_input_as_handled()
			return
	if is_instance_valid(hud):
		var production_modal = hud.get("production_overlay")
		var residential_modal = hud.get("residential_overlay")
		if (production_modal is Control and is_instance_valid(production_modal)) or (residential_modal is Control and is_instance_valid(residential_modal)):
			touch_points.clear()
			_multi_touch_gesture_active = false
			last_pinch_distance = 0.0
			last_pinch_centroid = Vector2.ZERO
			_last_single_touch_position = Vector2.ZERO
			is_mouse_panning = false
			pan_velocity = Vector2.ZERO
			is_focus_animating = false
			_refresh_processing()
			if should_consume_blocked_world_input(event):
				get_viewport().set_input_as_handled()
			return

	if event is InputEventKey and event.pressed and not event.echo:
		if Input.is_action_just_pressed("camera_orbit_left"):
			adjust_orbit(-8.0)
		elif Input.is_action_just_pressed("camera_orbit_right"):
			adjust_orbit(8.0)
		elif Input.is_action_just_pressed("camera_tilt_up"):
			adjust_tilt(5.0)
		elif Input.is_action_just_pressed("camera_tilt_down"):
			adjust_tilt(-5.0)
		elif Input.is_action_just_pressed("camera_reset"):
			reset_view()
		else:
			return
		get_viewport().set_input_as_handled()
	elif event is InputEventMouseButton:
		if event.button_index == MOUSE_BUTTON_MIDDLE:
			is_mouse_panning = event.pressed and not _is_road_mode() and not _is_camera_pan_blocked()
			if event.pressed:
				pan_velocity = Vector2.ZERO
				is_focus_animating = false
				last_mouse_position = event.position
			_refresh_processing()
		elif event.button_index == MOUSE_BUTTON_WHEEL_UP and event.pressed:
			_zoom(-6.0)
		elif event.button_index == MOUSE_BUTTON_WHEEL_DOWN and event.pressed:
			_zoom(6.0)
	elif event is InputEventMouseMotion and is_mouse_panning:
		if _city_input_allows_camera_drag(-1, event.position):
			_pan_between_screen_points(last_mouse_position, event.position)
			pan_velocity = clamp_pan_velocity(event.velocity)
		last_mouse_position = event.position
		_refresh_processing()
	elif event is InputEventScreenTouch:
		if event.pressed:
			# Every pointer-count transition takes control immediately and starts
			# with fresh baselines; stale one-/two-finger velocities never leak.
			pan_velocity = Vector2.ZERO
			is_focus_animating = false
			if not touch_points.is_empty():
				_multi_touch_gesture_active = true
			touch_points[event.index] = event.position
			if touch_points.size() == 1:
				_last_single_touch_position = event.position
			else:
				_update_pinch_baseline()
			_refresh_processing()
		else:
			if is_cancelled_touch_release(event):
				_reset_touch_session()
				# Do not consume the event: CityInput must also clear its matching pointer.
				return
			# Preserve the final movement if the OS releases a pointer before the
			# next process tick has had a chance to flush its paired sample.
			if touch_points.size() >= 2 and not _two_finger_dirty_ids.is_empty():
				_apply_two_finger_gesture()
			touch_points.erase(event.index)
			if _multi_touch_gesture_active:
				pan_velocity = Vector2.ZERO
			_multi_touch_gesture_active = touch_points.size() >= 2
			if touch_points.size() == 1:
				var remaining_ids: Array = touch_points.keys()
				_last_single_touch_position = touch_points[remaining_ids[0]]
			last_pinch_distance = 0.0
			last_pinch_centroid = Vector2.ZERO
			last_pinch_angle = 0.0
			_two_finger_mode = &""
			_two_finger_dirty_ids.clear()
			_two_finger_applied_points.clear()
			_two_finger_applied_distance = 0.0
			if touch_points.size() >= 2:
				_update_pinch_baseline()
		_refresh_processing()
	elif event is InputEventScreenDrag:
		if not touch_points.has(event.index):
			return
		var previous_single_position := _last_single_touch_position
		var previous_touch_points: Dictionary = touch_points.duplicate()
		var previous_pointer_position: Vector2 = previous_touch_points[event.index]
		touch_points[event.index] = event.position
		if touch_points.size() == 1:
			# A deliberate drag takes ownership from CityInput's pending tap/hold.
			# This lets the map pan when the gesture starts on a building too.
			if not _is_road_mode() and not BuildManager.is_moving and _city_input_allows_camera_drag(event.index, event.position):
				_pan_between_screen_points(previous_single_position, event.position)
				var frame_delta := maxf(get_process_delta_time(), 1.0 / 120.0)
				var measured_velocity: Vector2 = event.screen_velocity if event.screen_velocity.length_squared() > 0.0 else event.relative / frame_delta
				# Smooth noisy touch-driver velocity before releasing into inertia.
				pan_velocity = clamp_pan_velocity(pan_velocity.lerp(measured_velocity, 0.38))
			_last_single_touch_position = event.position
		elif touch_points.size() >= 2:
			_update_pinch(event.index)
		_refresh_processing()

static func should_consume_blocked_world_input(event: InputEvent) -> bool:
	return not (event is InputEventScreenTouch or event is InputEventScreenDrag)

static func is_cancelled_touch_release(event: InputEvent) -> bool:
	return event is InputEventScreenTouch and not event.pressed and event.canceled

func _reset_touch_session() -> void:
	touch_points.clear()
	_multi_touch_gesture_active = false
	last_pinch_distance = 0.0
	last_pinch_centroid = Vector2.ZERO
	last_pinch_angle = 0.0
	_two_finger_mode = &""
	_two_finger_dirty_ids.clear()
	_two_finger_applied_points.clear()
	_two_finger_applied_distance = 0.0
	_last_single_touch_position = Vector2.ZERO
	pan_velocity = Vector2.ZERO
	is_mouse_panning = false
	is_focus_animating = false
	focus_zoom_target = -1.0
	_refresh_processing()

func _notification(what: int) -> void:
	if what == NOTIFICATION_APPLICATION_FOCUS_OUT:
		_reset_touch_session()

func _on_viewport_size_changed() -> void:
	# Orientation/resize invalidates screen-space gesture baselines.
	_reset_touch_session()

func _is_camera_pan_blocked() -> bool:
	var scene := get_tree().current_scene
	var city_input = scene.get_node_or_null("CityInput") if is_instance_valid(scene) else null
	return city_input != null and city_input.has_method("is_camera_pan_blocked") and bool(city_input.is_camera_pan_blocked())

func _city_input_allows_camera_drag(pointer_id: int, screen_position: Vector2) -> bool:
	var scene := get_tree().current_scene
	var city_input = scene.get_node_or_null("CityInput") if is_instance_valid(scene) else null
	if city_input == null:
		return true
	if city_input.has_method("is_camera_pan_blocked") and bool(city_input.is_camera_pan_blocked()):
		return false
	if city_input.has_method("take_over_camera_drag"):
		return bool(city_input.take_over_camera_drag(pointer_id, screen_position))
	return not _is_building_press_pending(pointer_id)

func _is_building_press_pending(pointer_id: int) -> bool:
	var scene = get_tree().current_scene
	var city_input = scene.get_node_or_null("CityInput") if scene else null
	return city_input != null and city_input.has_method("is_building_press_pending") and city_input.is_building_press_pending(pointer_id)

func _ordered_touch_positions() -> Array:
	var ids: Array = touch_points.keys()
	ids.sort()
	var positions: Array = []
	for pointer_id in ids:
		positions.append(touch_points[pointer_id])
	return positions

func _update_pinch_baseline() -> void:
	var points := _ordered_touch_positions()
	if points.size() < 2:
		return
	last_pinch_distance = touch_pair_distance(points[0], points[1])
	last_pinch_centroid = touch_centroid(points[0], points[1])
	last_pinch_angle = touch_pair_angle(points[0], points[1])
	_two_finger_mode = &"transform"
	_two_finger_dirty_ids.clear()
	_two_finger_applied_points.clear()
	var ids: Array = touch_points.keys()
	ids.sort()
	_two_finger_applied_points[ids[0]] = touch_points[ids[0]]
	_two_finger_applied_points[ids[1]] = touch_points[ids[1]]
	_two_finger_applied_distance = last_pinch_distance

static func should_apply_two_finger_gesture(camera_pan_blocked: bool, touch_count: int) -> bool:
	return not camera_pan_blocked and touch_count >= 2


func _suspend_two_finger_gesture() -> void:
	# Discard accumulated motion while gameplay owns the world. Refreshing the
	# baseline prevents a delayed zoom/orbit jump if the mode changes mid-touch.
	_two_finger_dirty_ids.clear()
	_update_pinch_baseline()


func _update_pinch(changed_pointer_id: int) -> void:
	if not touch_points.has(changed_pointer_id) or touch_points.size() < 2:
		return
	if not should_apply_two_finger_gesture(_is_camera_pan_blocked(), touch_points.size()):
		_suspend_two_finger_gesture()
		return
	_two_finger_dirty_ids[changed_pointer_id] = true
	_refresh_processing()


func _apply_two_finger_gesture() -> void:
	if not should_apply_two_finger_gesture(_is_camera_pan_blocked(), touch_points.size()):
		_suspend_two_finger_gesture()
		return
	var ids: Array = touch_points.keys()
	ids.sort()
	if ids.size() < 2:
		_two_finger_dirty_ids.clear()
		return
	var first_id = ids[0]
	var second_id = ids[1]
	var previous_first: Vector2 = _two_finger_applied_points.get(first_id, touch_points[first_id])
	var previous_second: Vector2 = _two_finger_applied_points.get(second_id, touch_points[second_id])
	var current_first: Vector2 = touch_points[first_id]
	var current_second: Vector2 = touch_points[second_id]
	var previous_distance := maxf(_two_finger_applied_distance, 0.001)
	var distance := touch_pair_distance(current_first, current_second)
	var previous_centroid := touch_centroid(previous_first, previous_second)
	var centroid := touch_centroid(current_first, current_second)
	var first_delta := current_first - previous_first
	var second_delta := current_second - previous_second
	var first_stationary := first_delta.length() <= 3.0
	var second_stationary := second_delta.length() <= 3.0
	var anchored_motion := (
		(first_stationary and second_delta.length() >= 3.5)
		or (second_stationary and first_delta.length() >= 3.5)
	)
	var anchored_motion_kind := classify_stationary_pivot_motion(
		previous_first, previous_second, first_delta, second_delta
	) if anchored_motion else &"undecided"
	var angle_delta := two_finger_rotation_delta(previous_first, previous_second, current_first, current_second)
	var focal_world: Variant = _screen_to_ground(previous_centroid)
	var distance_delta := pinch_zoom_delta(previous_distance, distance, zoom_speed, current_zoom)
	var is_tilt := classify_two_finger_tilt(first_delta, second_delta, previous_distance, distance, angle_delta)

	if anchored_motion:
		# A fixed finger is a deliberate pivot. Radial motion zooms; tangential
		# motion controls yaw/pitch instead of being mistaken for a half-pinch.
		if anchored_motion_kind == &"pinch" and absf(distance_delta) >= PINCH_DEADZONE:
			_zoom(-distance_delta)
		elif anchored_motion_kind == &"angle":
			var control_delta := two_finger_angle_delta(first_delta, second_delta, TWO_FINGER_TILT_SENSITIVITY)
			if absf(control_delta.x) > 0.001:
				var next_yaw := wrapf(orbit_pivot.rotation_degrees.y + control_delta.x, -180.0, 180.0)
				if is_valid_camera_value(next_yaw):
					orbit_pivot.rotation_degrees.y = next_yaw
					_orbit_target_degrees = next_yaw
			if absf(control_delta.y) > 0.001:
				var next_pitch := clampf(camera_pitch_degrees + control_delta.y, MIN_TILT_DEGREES, MAX_TILT_DEGREES)
				if is_valid_camera_value(next_pitch):
					camera_pitch_degrees = next_pitch
					_tilt_target_degrees = next_pitch
					_update_camera_transform()
			_two_finger_mode = &"tilt" if absf(control_delta.y) > absf(control_delta.x) else &"transform"
	elif is_tilt:
		_two_finger_mode = &"tilt"
		var shared_vertical_delta := (first_delta.y + second_delta.y) * 0.5
		var next_pitch := clampf(camera_pitch_degrees - shared_vertical_delta * TWO_FINGER_TILT_SENSITIVITY, MIN_TILT_DEGREES, MAX_TILT_DEGREES)
		if is_valid_camera_value(next_pitch):
			camera_pitch_degrees = next_pitch
			_tilt_target_degrees = next_pitch
			_update_camera_transform()
	else:
		if absf(distance_delta) >= PINCH_DEADZONE:
			# Fingers spreading zooms in: reduce camera distance.
			_zoom(-distance_delta)
		if absf(angle_delta) >= TWO_FINGER_ROTATION_DEADZONE:
			_two_finger_mode = &"transform"
			var next_yaw := wrapf(orbit_pivot.rotation_degrees.y + rad_to_deg(angle_delta), -180.0, 180.0)
			if is_valid_camera_value(next_yaw):
				orbit_pivot.rotation_degrees.y = next_yaw
				_orbit_target_degrees = next_yaw

	if focal_world != null:
		_keep_ground_point_under_screen(focal_world, centroid)
	_two_finger_applied_points[first_id] = current_first
	_two_finger_applied_points[second_id] = current_second
	_two_finger_applied_distance = distance
	_two_finger_dirty_ids.clear()
	last_pinch_distance = distance
	last_pinch_centroid = centroid
	last_pinch_angle = touch_pair_angle(current_first, current_second)
	pan_velocity = Vector2.ZERO
	if OS.has_feature("web") and _webgl_gesture_diagnostic_count < 32:
		var active_camera := get_viewport().get_camera_3d()
		print("[WebGLGestureDiagnostic] sample=%d mode=%s touch_distance=%.2f zoom=%.2f yaw=%.2f pitch=%.2f rig=%s camera_current=%s" % [_webgl_gesture_diagnostic_count, str(_two_finger_mode), distance, current_zoom, orbit_pivot.rotation_degrees.y, camera_pitch_degrees, str(global_position), str(active_camera == camera)])
		_webgl_gesture_diagnostic_count += 1
	_refresh_processing()

func _screen_to_ground(screen_position: Vector2) -> Variant:
	if not is_instance_valid(camera) or not camera.is_inside_tree():
		return null
	var ray_origin := camera.project_ray_origin(screen_position)
	var ray_direction := camera.project_ray_normal(screen_position)
	if not is_finite(ray_origin.x) or not is_finite(ray_origin.y) or not is_finite(ray_origin.z):
		return null
	if not is_finite(ray_direction.x) or not is_finite(ray_direction.y) or not is_finite(ray_direction.z):
		return null
	if absf(ray_direction.y) <= 0.000001:
		return null
	var distance_to_ground := -ray_origin.y / ray_direction.y
	if not is_valid_camera_value(distance_to_ground) or distance_to_ground < 0.0:
		return null
	var hit: Vector3 = ray_origin + ray_direction * distance_to_ground
	if not is_finite(hit.x) or not is_finite(hit.y) or not is_finite(hit.z):
		return null
	return hit

static func ground_anchor_correction(anchor: Vector3, projected: Vector3) -> Vector3:
	return Vector3(anchor.x - projected.x, 0.0, anchor.z - projected.z)

func _keep_ground_point_under_screen(ground_point: Vector3, screen_position: Vector2) -> void:
	if not is_finite(ground_point.x) or not is_finite(ground_point.z):
		return
	var after_transform: Variant = _screen_to_ground(screen_position)
	if after_transform == null:
		return
	var correction := ground_anchor_correction(ground_point, after_transform)
	if not is_finite(correction.x) or not is_finite(correction.z):
		return
	var candidate := global_position + correction
	candidate.x = clampf(candidate.x, world_min_x, world_max_x)
	candidate.z = clampf(candidate.z, world_min_z, world_max_z)
	if is_finite(candidate.x) and is_finite(candidate.y) and is_finite(candidate.z):
		global_position = candidate

func _pan_between_screen_points(previous_position: Vector2, current_position: Vector2) -> void:
	if previous_position.distance_squared_to(current_position) <= 0.0001:
		return
	var previous_ground = _screen_to_ground(previous_position)
	var current_ground = _screen_to_ground(current_position)
	if previous_ground == null or current_ground == null:
		if OS.has_feature("web") and _webgl_pan_diagnostic_count < 16:
			print("[WebGLPanDiagnostic] rejected_ray previous_screen=%s current_screen=%s camera=%s rig=%s" % [str(previous_position), str(current_position), str(camera.global_position), str(global_position)])
			_webgl_pan_diagnostic_count += 1
		return
	is_focus_animating = false
	var world_delta: Vector3 = previous_ground - current_ground
	var scaled_delta := scale_pan_delta(world_delta, _effective_pan_sensitivity())
	global_position += scaled_delta
	global_position.y = 0.0
	global_position.x = clampf(global_position.x, world_min_x, world_max_x)
	global_position.z = clampf(global_position.z, world_min_z, world_max_z)
	if OS.has_feature("web") and _webgl_pan_diagnostic_count < 16:
		var active_camera := get_viewport().get_camera_3d()
		print("[WebGLPanDiagnostic] step=%d screen=%s->%s ground=%s->%s delta=%s scaled=%s rig=%s camera=%s active=%s zoom=%.2f pitch=%.2f" % [_webgl_pan_diagnostic_count, str(previous_position), str(current_position), str(previous_ground), str(current_ground), str(world_delta), str(scaled_delta), str(global_position), str(camera.global_position), str(active_camera.get_path()) if active_camera != null else "NONE", current_zoom, camera_pitch_degrees])
		_webgl_pan_diagnostic_count += 1

func _pan(screen_delta: Vector2) -> void:
	# Inertia is measured in screen pixels/second, but converted through the
	# same ground-ray mapping as direct dragging at the current camera pose.
	if screen_delta.length_squared() <= 0.0001:
		return
	var center := get_viewport().get_visible_rect().size * 0.5
	_pan_between_screen_points(center, center + screen_delta)

func _zoom(amount: float) -> void:
	if not is_valid_camera_value(amount) or not is_valid_camera_value(current_zoom):
		return
	var next_zoom := clampf(current_zoom + amount, min_zoom, max_zoom)
	if not is_valid_camera_value(next_zoom):
		return
	if OS.has_feature("web") and _webgl_zoom_diagnostic_count < 8:
		print("[WebGLZoomDiagnostic] before amount=%.3f zoom=%.3f rig=%s camera_local=%s camera_global=%s camera_basis=%s projection=%d fov=%.2f size=%.2f near=%.3f far=%.1f" % [
			amount, current_zoom, str(global_position), str(camera.position), str(camera.global_position),
			str(camera.global_transform.basis), camera.projection, camera.fov, camera.size, camera.near, camera.far
		])
	current_zoom = next_zoom
	_update_camera_transform()
	if OS.has_feature("web") and _webgl_zoom_diagnostic_count < 8:
		print("[WebGLZoomDiagnostic] after zoom=%.3f rig=%s camera_local=%s camera_global=%s camera_basis=%s projection=%d fov=%.2f size=%.2f near=%.3f far=%.1f current=%s" % [
			current_zoom, str(global_position), str(camera.position), str(camera.global_position),
			str(camera.global_transform.basis), camera.projection, camera.fov, camera.size, camera.near, camera.far,
			str(get_viewport().get_camera_3d() == camera)
		])
		_log_webgl_zoom_visibility_diagnostic()
		_webgl_zoom_diagnostic_count += 1

func _log_webgl_zoom_visibility_diagnostic() -> void:
	var scene := get_tree().current_scene
	if not OS.has_feature("web") or not is_instance_valid(camera) or scene == null:
		return
	var viewport := camera.get_viewport()
	var active_camera := viewport.get_camera_3d() if is_instance_valid(viewport) else null
	var mesh_nodes := scene.find_children("*", "MeshInstance3D", true, false)
	var visible_meshes := 0
	var mesh_centers_in_frustum := 0
	var mesh_bounds_corners_in_frustum := 0
	for node in mesh_nodes:
		var mesh_instance := node as MeshInstance3D
		if not is_instance_valid(mesh_instance) or mesh_instance.mesh == null or not mesh_instance.is_visible_in_tree():
			continue
		visible_meshes += 1
		var bounds: AABB = mesh_instance.get_aabb()
		var mesh_transform: Transform3D = mesh_instance.global_transform
		var center: Vector3 = mesh_transform * bounds.get_center()
		if camera.is_position_in_frustum(center):
			mesh_centers_in_frustum += 1
		for corner_x in [bounds.position.x, bounds.end.x]:
			for corner_y in [bounds.position.y, bounds.end.y]:
				for corner_z in [bounds.position.z, bounds.end.z]:
					var corner := mesh_transform * Vector3(corner_x, corner_y, corner_z)
					if camera.is_position_in_frustum(corner):
						mesh_bounds_corners_in_frustum += 1
	var world_id := camera.get_world_3d().get_instance_id() if camera.get_world_3d() != null else 0
	var viewport_world_id := viewport.world_3d.get_instance_id() if is_instance_valid(viewport) and viewport.world_3d != null else 0
	print("[WebGLZoomVisibility] zoom=%.3f rig=%s camera=%s active=%s projection=%d target=%s target_in_frustum=%s viewport=%s meshes=%d centers_in_frustum=%d bounds_corners_in_frustum=%d world_ids=%d/%d" % [
		current_zoom, str(global_position), str(camera.global_position), str(active_camera == camera),
		camera.projection, str(global_position), str(camera.is_position_in_frustum(global_position)),
		str(viewport.get_visible_rect().size), visible_meshes, mesh_centers_in_frustum,
		mesh_bounds_corners_in_frustum, world_id, viewport_world_id
	])

func _update_camera_transform() -> void:
	if not is_instance_valid(camera):
		return
	camera.position = Vector3(0.0, 0.0, current_zoom)
	tilt_pivot.rotation = Vector3(-deg_to_rad(camera_pitch_degrees), 0.0, 0.0)
	camera.rotation = Vector3.ZERO
	if is_top_down_pitch(camera_pitch_degrees):
		camera.projection = Camera3D.PROJECTION_ORTHOGONAL
		camera.size = maxf(1.0, current_zoom * 2.0 * tan(deg_to_rad(camera.fov) * 0.5))
	else:
		camera.projection = Camera3D.PROJECTION_PERSPECTIVE
