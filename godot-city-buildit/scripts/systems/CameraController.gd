extends Node3D
## Mobile-first city camera: one-finger pan, pinch-only two-finger zoom,
## explicit HUD/desktop orbit and tilt, focal anchoring and frame-rate-independent inertia.
##
## The rig origin is the pan target. OrbitPivot and TiltPivot isolate yaw and pitch;
## Camera3D owns only projection and distance.

@export var zoom_speed: float = 0.045
# Distances are relative to the documented 110-unit opening view (80%-140%).
@export var min_zoom: float = 88.0
@export var max_zoom: float = 154.0
# Full playable rectangle includes the offshore sea, not only the coastal landmass.
@export var world_min_x: float = -420.0
@export var world_max_x: float = 1100.0
@export var world_min_z: float = -320.0
@export var world_max_z: float = 320.0
@export_range(8.0, 55.0, 1.0) var camera_pitch_degrees: float = 30.0
@export var pan_inertia_damping: float = 8.0
@export var focus_smoothing: float = 8.0
@export_range(0.1, 0.55, 0.05) var pan_screen_sensitivity: float = 0.5

@onready var orbit_pivot: Node3D = $OrbitPivot
@onready var tilt_pivot: Node3D = $OrbitPivot/TiltPivot
@onready var camera: Camera3D = $OrbitPivot/TiltPivot/Camera3D

var current_zoom: float = 110.0
var is_mouse_panning: bool = false
var last_mouse_position: Vector2 = Vector2.ZERO
var _last_single_touch_position: Vector2 = Vector2.ZERO
var touch_points: Dictionary = {}
var _multi_touch_gesture_active: bool = false
var _two_finger_gesture_mode: String = ""
var _two_finger_moving_id: int = -1
var _two_finger_initial_axis: Vector2 = Vector2.ZERO
var last_pinch_distance: float = 0.0
var last_pinch_centroid: Vector2 = Vector2.ZERO
var pan_velocity: Vector2 = Vector2.ZERO
var focus_target: Vector3 = Vector3.ZERO
var focus_zoom_target: float = -1.0
var is_focus_animating := false
var _focus_tween: Tween = null
var _saved_view_valid: bool = false
var _saved_view_position: Vector3 = Vector3.ZERO
var _saved_view_zoom: float = 110.0
var _saved_view_yaw: float = -45.0
var _saved_view_pitch: float = 30.0
var _restore_after_focus_tween: bool = false
var _startup_intro_played: bool = false
var _orbit_target_degrees: float = -45.0
var _tilt_target_degrees: float = 30.0

const CAMERA_ANGLE_SMOOTHING := 12.0
const MIN_TILT_DEGREES := 8.0
const MAX_TILT_DEGREES := 55.0
const MAX_TOUCH_ANGLE_STEP_DEGREES := 3.0
const ORBIT_BASE_DEGREES := -45.0
const ORBIT_MIN_DEGREES := -60.0
const ORBIT_MAX_DEGREES := -30.0

const PAN_INERTIA_STOP_SPEED := 6.0
const PINCH_DEADZONE := 0.35
const TOP_DOWN_PITCH_THRESHOLD := 89.95
const MAX_CAMERA_STEP := 1.0 / 10.0
const MAX_PAN_INERTIA_SPEED := 700.0

func _ready() -> void:
	rotation = Vector3.ZERO
	orbit_pivot.rotation_degrees.y = -45.0
	_tilt_target_degrees = camera_pitch_degrees
	_orbit_target_degrees = orbit_pivot.rotation_degrees.y
	# Frame the starter city behind the complete sandy shore and open Pacific.
	# Keep the camera on the landward side and shift the target toward the coast,
	# so city plots and the Pacific remain visible in the same wide overview.
	global_position = Vector3(25.0, 0.0, 0.0)
	camera.fov = 62.0
	# Explicitly retain a long world-view range for the 1,100 m offshore mesh.
	# Godot 4.3 defaults to 4,000 m; do not reduce it for the mobile city camera.
	camera.near = 0.1
	camera.far = 4000.0
	_update_camera_transform()
	_ensure_camera_actions()
	if not get_viewport().size_changed.is_connected(_on_viewport_size_changed):
		get_viewport().size_changed.connect(_on_viewport_size_changed)
	focus_target = global_position
	# No idle per-frame camera work: wake only for touch, inertia or focus.
	set_process(false)

func _process(delta: float) -> void:
	if delta <= 0.0:
		return
	var step_delta := camera_step_delta(delta)
	if BuildManager.is_moving:
		pan_velocity = Vector2.ZERO
		_refresh_processing()
		return
	if _is_road_mode():
		pan_velocity = Vector2.ZERO
	if is_focus_animating:
		# Automatic focus/restore transitions are owned by one interruptible Tween.
		# Do not run the legacy frame interpolation in parallel with that Tween.
		if is_instance_valid(_focus_tween) and _focus_tween.is_running():
			_refresh_processing()
			return
		is_focus_animating = false
	# Smooth bounded angle changes even while the finger is still down; do not
	# defer camera response until touch release.
	var angle_weight := 1.0 - exp(-CAMERA_ANGLE_SMOOTHING * step_delta)
	var current_yaw := orbit_pivot.rotation_degrees.y
	var yaw_error := _orbit_target_degrees - current_yaw
	if absf(yaw_error) > 0.02:
		orbit_pivot.rotation_degrees.y = current_yaw + yaw_error * angle_weight
	var pitch_error := _tilt_target_degrees - camera_pitch_degrees
	if absf(pitch_error) > 0.02:
		camera_pitch_degrees = lerpf(camera_pitch_degrees, _tilt_target_degrees, angle_weight)
		_update_camera_transform()
	if not touch_points.is_empty() or is_mouse_panning:
		_refresh_processing()
		return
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
	)

func play_startup_intro() -> void:
	# Play once per scene launch, after save restoration and world presentation.
	# Manual camera input interrupts the intro through the existing focus cancellation path.
	if _startup_intro_played or not is_inside_tree():
		return
	if not is_instance_valid(orbit_pivot) or not is_instance_valid(tilt_pivot) or not is_instance_valid(camera):
		return
	_startup_intro_played = true
	_cancel_focus_transition(true)
	pan_velocity = Vector2.ZERO
	touch_points.clear()
	is_mouse_panning = false
	global_position = Vector3(10.0, 0.0, 14.0)
	current_zoom = 145.0
	orbit_pivot.rotation_degrees.y = -52.0
	camera_pitch_degrees = 35.0
	_orbit_target_degrees = -52.0
	_tilt_target_degrees = 35.0
	_update_camera_transform()
	focus_target = Vector3(25.0, 0.0, 0.0)
	focus_zoom_target = 110.0
	_start_focus_tween(focus_target, 110.0, -45.0, 30.0, 2.4)


func focus_on(target_position: Vector3, target_zoom: float = -1.0) -> void:
	if not _saved_view_valid:
		_saved_view_position = global_position
		_saved_view_zoom = current_zoom
		_saved_view_yaw = orbit_pivot.rotation_degrees.y
		_saved_view_pitch = camera_pitch_degrees
		_saved_view_valid = true
	_restore_after_focus_tween = false
	focus_target = _clamp_world_target(Vector3(target_position.x, global_position.y, target_position.z))
	target_position = focus_target
	focus_zoom_target = clampf(target_zoom, min_zoom, max_zoom) if target_zoom > 0.0 else current_zoom
	pan_velocity = Vector2.ZERO
	_start_focus_tween(focus_target, focus_zoom_target, orbit_pivot.rotation_degrees.y, camera_pitch_degrees)

func restore_focus() -> void:
	if not _saved_view_valid or _restore_after_focus_tween:
		return
	_restore_after_focus_tween = true
	focus_target = _saved_view_position
	focus_zoom_target = _saved_view_zoom
	pan_velocity = Vector2.ZERO
	_start_focus_tween(_saved_view_position, _saved_view_zoom, _saved_view_yaw, _saved_view_pitch)

func _start_focus_tween(target_position: Vector3, target_zoom: float, target_yaw: float, target_pitch: float, duration_override: float = -1.0) -> void:
	if is_instance_valid(_focus_tween) and _focus_tween.is_running():
		_focus_tween.kill()
	_focus_tween = null
	target_position = _clamp_world_target(target_position)
	var safe_pitch := clampf(target_pitch, MIN_TILT_DEGREES, MAX_TILT_DEGREES)
	var safe_zoom := clampf(target_zoom, min_zoom, max_zoom)
	_orbit_target_degrees = clampf(target_yaw, ORBIT_MIN_DEGREES, ORBIT_MAX_DEGREES)
	_tilt_target_degrees = safe_pitch
	# Pure math probes instantiate this controller without a scene hierarchy.
	# Apply their targets directly instead of creating a Tween with missing pivots.
	if not is_inside_tree() or not is_instance_valid(orbit_pivot) or not is_instance_valid(tilt_pivot) or not is_instance_valid(camera):
		global_position = target_position
		current_zoom = safe_zoom
		camera_pitch_degrees = safe_pitch
		is_focus_animating = false
		if _restore_after_focus_tween:
			_saved_view_valid = false
		_restore_after_focus_tween = false
		_refresh_processing()
		return
	var current_yaw := orbit_pivot.rotation_degrees.y
	var resolved_yaw := current_yaw + wrapf(_orbit_target_degrees - current_yaw, -180.0, 180.0)
	var position_delta := global_position.distance_to(target_position)
	var zoom_delta := absf(current_zoom - safe_zoom)
	var angle_delta := maxf(absf(resolved_yaw - current_yaw) * 0.02, absf(safe_pitch - camera_pitch_degrees) * 0.02)
	var duration := clampf(0.42 + maxf(maxf(position_delta * 0.012, zoom_delta * 0.008), angle_delta), 0.42, 1.2)
	if duration_override > 0.0:
		duration = clampf(duration_override, 0.5, 3.0)
	_orbit_target_degrees = clampf(target_yaw, ORBIT_MIN_DEGREES, ORBIT_MAX_DEGREES)
	_tilt_target_degrees = safe_pitch
	if position_delta <= 0.05 and zoom_delta <= 0.05 and absf(resolved_yaw - current_yaw) <= 0.05 and absf(safe_pitch - camera_pitch_degrees) <= 0.05:
		global_position = target_position
		current_zoom = safe_zoom
		orbit_pivot.rotation_degrees.y = resolved_yaw
		camera_pitch_degrees = safe_pitch
		_update_camera_transform()
		is_focus_animating = false
		focus_zoom_target = -1.0
		if _restore_after_focus_tween:
			_saved_view_valid = false
		_restore_after_focus_tween = false
		_refresh_processing()
		return
	is_focus_animating = true
	_focus_tween = create_tween()
	_focus_tween.set_parallel(true)
	_focus_tween.tween_property(self, "global_position", target_position, duration).set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_IN_OUT)
	_focus_tween.tween_method(Callable(self, "_apply_tweened_zoom"), current_zoom, safe_zoom, duration).set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_IN_OUT)
	_focus_tween.tween_property(orbit_pivot, "rotation_degrees:y", resolved_yaw, duration).set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_IN_OUT)
	_focus_tween.tween_method(Callable(self, "_apply_tweened_pitch"), camera_pitch_degrees, safe_pitch, duration).set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_IN_OUT)
	_focus_tween.finished.connect(_on_focus_tween_finished)
	_refresh_processing()

func _apply_tweened_zoom(value: float) -> void:
	current_zoom = clampf(value, min_zoom, max_zoom)
	_update_camera_transform()

func _apply_tweened_pitch(value: float) -> void:
	camera_pitch_degrees = clampf(value, MIN_TILT_DEGREES, MAX_TILT_DEGREES)
	_update_camera_transform()

func _on_focus_tween_finished() -> void:
	if not is_inside_tree():
		return
	global_position = _clamp_world_target(focus_target)
	if focus_zoom_target > 0.0:
		current_zoom = clampf(focus_zoom_target, min_zoom, max_zoom)
	camera_pitch_degrees = _tilt_target_degrees
	orbit_pivot.rotation_degrees.y = _orbit_target_degrees
	_update_camera_transform()
	is_focus_animating = false
	focus_zoom_target = -1.0
	_focus_tween = null
	if _restore_after_focus_tween:
		_saved_view_valid = false
	_restore_after_focus_tween = false
	_refresh_processing()

func _cancel_focus_transition(clear_snapshot: bool) -> void:
	if is_instance_valid(_focus_tween) and _focus_tween.is_running():
		_focus_tween.kill()
	_focus_tween = null
	is_focus_animating = false
	focus_zoom_target = -1.0
	_restore_after_focus_tween = false
	if clear_snapshot:
		_saved_view_valid = false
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


func _effective_pan_sensitivity() -> float:
	if GraphicsSettingsManager != null:
		var preset := GraphicsSettingsManager.get_quality_preset(GraphicsSettingsManager.quality)
		if not preset.is_empty():
			return clampf(float(preset.get("camera_pan_sensitivity", pan_screen_sensitivity)), 0.1, 0.55)
	return clampf(pan_screen_sensitivity, 0.1, 0.55)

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


static func two_finger_angle_delta(first_delta: Vector2, second_delta: Vector2, sensitivity: float = 0.05) -> Vector2:
	# A stationary finger is the pivot; the other finger controls yaw and pitch.
	# If both fingers move, leave the gesture to pinch zoom and focal anchoring.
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

static func is_radial_two_finger_motion(first_position: Vector2, second_position: Vector2, first_delta: Vector2, second_delta: Vector2) -> bool:
	# Radial movement toward/away from the other finger is a pinch, even
	# though touch events arrive one pointer at a time and the other delta is
	# temporarily zero. Tangential movement remains the angle gesture.
	const FIXED_FINGER_EPSILON := 3.0
	const MOVING_FINGER_DEADZONE := 3.5
	var axis := second_position - first_position
	if axis.length_squared() <= 0.0001:
		return false
	var active_delta := Vector2.ZERO
	if first_delta.length() <= FIXED_FINGER_EPSILON and second_delta.length() >= MOVING_FINGER_DEADZONE:
		active_delta = second_delta
	elif second_delta.length() <= FIXED_FINGER_EPSILON and first_delta.length() >= MOVING_FINGER_DEADZONE:
		active_delta = first_delta
	else:
		return false
	return absf(active_delta.normalized().dot(axis.normalized())) >= 0.72


static func apply_orbit_delta(current_y_degrees: float, angle_delta_radians: float) -> float:
	# Keep the yaw within a narrow 30-degree arc around the default city view.
	return clampf(
		current_y_degrees + rad_to_deg(angle_delta_radians),
		ORBIT_MIN_DEGREES,
		ORBIT_MAX_DEGREES
	)

static func is_top_down_pitch(pitch_degrees: float) -> bool:
	return pitch_degrees >= TOP_DOWN_PITCH_THRESHOLD

func adjust_orbit(delta_degrees: float) -> void:
	_cancel_focus_transition(true)
	# Touch changes only the bounded target. The render loop eases toward it,
	# avoiding abrupt rotation and preventing the player from spinning around the city.
	_orbit_target_degrees = clampf(
		_orbit_target_degrees + delta_degrees,
		ORBIT_MIN_DEGREES,
		ORBIT_MAX_DEGREES
	)
	pan_velocity = Vector2.ZERO
	_refresh_processing()

func adjust_tilt(delta_degrees: float) -> void:
	_cancel_focus_transition(true)
	_tilt_target_degrees = clampf(_tilt_target_degrees + delta_degrees, MIN_TILT_DEGREES, MAX_TILT_DEGREES)
	# Pitch is eased in _process; never apply a raw finger delta to the camera.
	pan_velocity = Vector2.ZERO
	_refresh_processing()

func reset_view() -> void:
	_cancel_focus_transition(true)
	focus_target = Vector3(25.0, 0.0, 0.0)
	focus_zoom_target = 110.0
	pan_velocity = Vector2.ZERO
	_start_focus_tween(focus_target, 110.0, -45.0, 30.0)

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
			_two_finger_gesture_mode = ""
			_two_finger_moving_id = -1
			_two_finger_initial_axis = Vector2.ZERO
			last_pinch_distance = 0.0
			last_pinch_centroid = Vector2.ZERO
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
			_two_finger_gesture_mode = ""
			_two_finger_moving_id = -1
			_two_finger_initial_axis = Vector2.ZERO
			last_pinch_distance = 0.0
			last_pinch_centroid = Vector2.ZERO
			_last_single_touch_position = Vector2.ZERO
			is_mouse_panning = false
			pan_velocity = Vector2.ZERO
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
				_cancel_focus_transition(true)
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
			# Every pointer-count transition starts with fresh baselines. A tap
			# must not discard the saved overview: it may select a second object.
			pan_velocity = Vector2.ZERO
			if not touch_points.is_empty():
				_multi_touch_gesture_active = true
				_cancel_focus_transition(true)
			touch_points[event.index] = event.position
			if touch_points.size() == 1:
				_last_single_touch_position = event.position
			else:
				_two_finger_gesture_mode = ""
				_two_finger_moving_id = -1
				_update_pinch_baseline()
			_refresh_processing()
		else:
			if is_cancelled_touch_release(event):
				_reset_touch_session()
				# Do not consume the event: CityInput must also clear its matching pointer.
				return
			touch_points.erase(event.index)
			# Preserve the explicit multi-touch release safety contract: pinch
			# motion must never leave a residual pan velocity after release.
			if _multi_touch_gesture_active:
				pan_velocity = Vector2.ZERO
			# Touch is direct manipulation, not an inertial fling. Also stop
			# immediately after a one-finger release or pointer cancellation.
			pan_velocity = Vector2.ZERO
			_multi_touch_gesture_active = touch_points.size() >= 2
			if touch_points.size() == 1:
				var remaining_ids: Array = touch_points.keys()
				_last_single_touch_position = touch_points[remaining_ids[0]]
			last_pinch_distance = 0.0
			last_pinch_centroid = Vector2.ZERO
			_two_finger_gesture_mode = ""
			_two_finger_moving_id = -1
			_two_finger_initial_axis = Vector2.ZERO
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
				# Apply the exact finger delta immediately. Ignore driver-reported
				# fling velocity: it caused camera motion after the finger was lifted.
				_pan_between_screen_points(previous_single_position, event.position)
				pan_velocity = Vector2.ZERO
			_last_single_touch_position = event.position
		elif touch_points.size() >= 2:
			_update_pinch(previous_touch_points)
		_refresh_processing()

static func should_consume_blocked_world_input(event: InputEvent) -> bool:
	return not (event is InputEventScreenTouch or event is InputEventScreenDrag)

static func is_cancelled_touch_release(event: InputEvent) -> bool:
	return event is InputEventScreenTouch and not event.pressed and event.canceled

func _reset_touch_session() -> void:
	# Reset pointer state without interrupting an object-focus restore tween.
	touch_points.clear()
	_multi_touch_gesture_active = false
	_two_finger_gesture_mode = ""
	_two_finger_moving_id = -1
	_two_finger_initial_axis = Vector2.ZERO
	last_pinch_distance = 0.0
	last_pinch_centroid = Vector2.ZERO
	_last_single_touch_position = Vector2.ZERO
	pan_velocity = Vector2.ZERO
	is_mouse_panning = false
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
	last_pinch_distance = points[0].distance_to(points[1])
	last_pinch_centroid = touch_centroid(points[0], points[1])
	_two_finger_initial_axis = points[1] - points[0]
	_two_finger_gesture_mode = ""
	_two_finger_moving_id = -1

func _update_pinch(previous_touch_points: Dictionary) -> void:
	var points := _ordered_touch_positions()
	var previous_ids: Array = previous_touch_points.keys()
	previous_ids.sort()
	if points.size() < 2 or previous_ids.size() < 2:
		return
	var distance: float = (points[0] as Vector2).distance_to(points[1] as Vector2)
	var centroid := touch_centroid(points[0], points[1])
	if last_pinch_distance > 0.0:
		var previous_first: Vector2 = previous_touch_points[previous_ids[0]]
		var previous_second: Vector2 = previous_touch_points[previous_ids[1]]
		var first_delta: Vector2 = points[0] - previous_first
		var second_delta: Vector2 = points[1] - previous_second
		# Classify once against the original two-finger axis, then lock the
		# mode until either finger is released. Never reclassify mid-gesture.
		const FIXED_FINGER_EPSILON := 3.0
		const MOVING_FINGER_DEADZONE := 3.5
		if _two_finger_gesture_mode.is_empty():
			var initial_active_delta := Vector2.ZERO
			if first_delta.length() <= FIXED_FINGER_EPSILON and second_delta.length() >= MOVING_FINGER_DEADZONE:
				initial_active_delta = second_delta
			elif second_delta.length() <= FIXED_FINGER_EPSILON and first_delta.length() >= MOVING_FINGER_DEADZONE:
				initial_active_delta = first_delta
			if initial_active_delta != Vector2.ZERO:
				var radial_alignment := absf(initial_active_delta.normalized().dot(_two_finger_initial_axis.normalized()))
				_two_finger_gesture_mode = "pinch" if radial_alignment >= 0.72 else "pivot"
			elif first_delta.length() >= MOVING_FINGER_DEADZONE and second_delta.length() >= MOVING_FINGER_DEADZONE:
				_two_finger_gesture_mode = "pinch"
		if _two_finger_gesture_mode == "pivot":
			# Keep the gesture class locked, but allow the user to alternate which
			# finger moves while the other acts as the pivot. This avoids stale
			# pointer ownership and never turns a long vertical drag into a pinch.
			var pivot_delta := Vector2.ZERO
			if first_delta.length() <= FIXED_FINGER_EPSILON and second_delta.length() >= MOVING_FINGER_DEADZONE:
				pivot_delta = second_delta
			elif second_delta.length() <= FIXED_FINGER_EPSILON and first_delta.length() >= MOVING_FINGER_DEADZONE:
				pivot_delta = first_delta
			if pivot_delta != Vector2.ZERO:
				adjust_orbit(clampf(pivot_delta.x * 0.05, -MAX_TOUCH_ANGLE_STEP_DEGREES, MAX_TOUCH_ANGLE_STEP_DEGREES))
				adjust_tilt(clampf(-pivot_delta.y * 0.05, -MAX_TOUCH_ANGLE_STEP_DEGREES, MAX_TOUCH_ANGLE_STEP_DEGREES))
		elif _two_finger_gesture_mode == "pinch":
			var focal_world: Variant = _screen_to_ground(last_pinch_centroid)
			var distance_delta := pinch_zoom_delta(last_pinch_distance, distance, zoom_speed, current_zoom)
			if absf(distance_delta) >= PINCH_DEADZONE:
				_zoom(distance_delta)
			if focal_world != null:
				_keep_ground_point_under_screen(focal_world, centroid)
		pan_velocity = Vector2.ZERO
	last_pinch_distance = distance
	last_pinch_centroid = centroid

func _screen_to_ground(screen_position: Vector2) -> Variant:
	if not is_instance_valid(camera):
		return null
	var ray_origin := camera.project_ray_origin(screen_position)
	var ray_direction := camera.project_ray_normal(screen_position)
	if absf(ray_direction.y) <= 0.000001:
		return null
	var distance_to_ground := -ray_origin.y / ray_direction.y
	if distance_to_ground < 0.0:
		return null
	return ray_origin + ray_direction * distance_to_ground

static func ground_anchor_correction(anchor: Vector3, projected: Vector3) -> Vector3:
	return Vector3(anchor.x - projected.x, 0.0, anchor.z - projected.z)


static func clamp_focus_axis(value: float, world_min: float, world_max: float, footprint_min_offset: float = 0.0, footprint_max_offset: float = 0.0) -> float:
	var allowed_min := world_min - footprint_min_offset
	var allowed_max := world_max - footprint_max_offset
	if allowed_min > allowed_max:
		# If the visible footprint is wider than the world, center it instead
		# of allowing the focus point to oscillate between impossible limits.
		return (world_min + world_max - footprint_min_offset - footprint_max_offset) * 0.5
	return clampf(value, allowed_min, allowed_max)


func _clamp_world_target(target: Vector3) -> Vector3:
	return Vector3(
		clamp_focus_axis(target.x, world_min_x, world_max_x),
		target.y,
		clamp_focus_axis(target.z, world_min_z, world_max_z)
	)


func _clamp_camera_to_world_bounds() -> void:
	if not is_instance_valid(camera):
		global_position = _clamp_world_target(global_position)
		return
	var viewport_rect := get_viewport().get_visible_rect()
	var corners := [
		viewport_rect.position,
		Vector2(viewport_rect.end.x, viewport_rect.position.y),
		viewport_rect.end,
		Vector2(viewport_rect.position.x, viewport_rect.end.y)
	]
	var offsets: Array[Vector2] = []
	for corner in corners:
		var ground_point: Variant = _screen_to_ground(corner)
		if ground_point != null:
			var point: Vector3 = ground_point
			offsets.append(Vector2(point.x - global_position.x, point.z - global_position.z))
	if offsets.size() < 2:
		global_position = _clamp_world_target(global_position)
		return
	var min_x := offsets[0].x
	var max_x := offsets[0].x
	var min_z := offsets[0].y
	var max_z := offsets[0].y
	for offset in offsets:
		min_x = minf(min_x, offset.x)
		max_x = maxf(max_x, offset.x)
		min_z = minf(min_z, offset.y)
		max_z = maxf(max_z, offset.y)
	global_position.x = clamp_focus_axis(global_position.x, world_min_x, world_max_x, min_x, max_x)
	global_position.z = clamp_focus_axis(global_position.z, world_min_z, world_max_z, min_z, max_z)


func _keep_ground_point_under_screen(ground_point: Vector3, screen_position: Vector2) -> void:
	var after_transform = _screen_to_ground(screen_position)
	if after_transform == null:
		return
	global_position += ground_anchor_correction(ground_point, after_transform)
	_clamp_camera_to_world_bounds()

func _pan_between_screen_points(previous_position: Vector2, current_position: Vector2) -> void:
	# Ignore sub-half-pixel sensor jitter without adding a frame of latency.
	if previous_position.distance_squared_to(current_position) <= 0.25:
		return
	_cancel_focus_transition(true)
	var previous_ground = _screen_to_ground(previous_position)
	var current_ground = _screen_to_ground(current_position)
	if previous_ground == null or current_ground == null:
		return
	is_focus_animating = false
	var world_delta: Vector3 = previous_ground - current_ground
	global_position += scale_pan_delta(world_delta, _effective_pan_sensitivity())
	global_position.y = 0.0
	_clamp_camera_to_world_bounds()

func _pan(screen_delta: Vector2) -> void:
	# Inertia is measured in screen pixels/second, but converted through the
	# same ground-ray mapping as direct dragging at the current camera pose.
	if screen_delta.length_squared() <= 0.0001:
		return
	var center := get_viewport().get_visible_rect().size * 0.5
	_pan_between_screen_points(center, center + screen_delta)

func _zoom(amount: float) -> void:
	_cancel_focus_transition(true)
	current_zoom = clampf(current_zoom + amount, min_zoom, max_zoom)
	_update_camera_transform()

func _update_camera_transform() -> void:
	# Keep the camera physically above the ground plane for every allowed view
	# angle. The old rig rotated the camera's position around the target with
	# TiltPivot, which moved it below Y=0 for either side of the horizon.
	camera_pitch_degrees = clampf(camera_pitch_degrees, MIN_TILT_DEGREES, MAX_TILT_DEGREES)
	if not is_instance_valid(camera):
		return
	if is_instance_valid(tilt_pivot):
		# TiltPivot no longer controls the camera's position. It remains in the
		# hierarchy for compatibility, but must never rotate the camera mount.
		tilt_pivot.rotation = Vector3.ZERO
	var mount_pitch := deg_to_rad(30.0)
	var camera_height := maxf(8.0, current_zoom * sin(mount_pitch))
	var horizontal_distance := current_zoom * cos(mount_pitch)
	var local_mount_offset := Vector3(0.0, camera_height, horizontal_distance)
	if is_instance_valid(orbit_pivot):
		camera.global_position = orbit_pivot.global_position + orbit_pivot.global_basis * local_mount_offset
		camera.global_rotation = Vector3(
			-deg_to_rad(camera_pitch_degrees),
			orbit_pivot.global_rotation.y,
			0.0
		)
	else:
		camera.position = local_mount_offset
		camera.rotation = Vector3(-deg_to_rad(camera_pitch_degrees), 0.0, 0.0)
	if is_top_down_pitch(camera_pitch_degrees):
		camera.projection = Camera3D.PROJECTION_ORTHOGONAL
		camera.size = maxf(1.0, current_zoom * 2.0 * tan(deg_to_rad(camera.fov) * 0.5))
	else:
		camera.projection = Camera3D.PROJECTION_PERSPECTIVE
