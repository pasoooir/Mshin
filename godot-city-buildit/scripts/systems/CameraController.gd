extends Node3D
## SimCity-style mobile city camera.
## CameraRig is the ground FocusPoint; OrbitPivot owns world-Y yaw;
## TiltPivot is neutral; Camera3D owns pitch and distance.

@export var zoom_speed: float = 0.055
@export_range(30.0, 80.0, 1.0) var min_zoom: float = 45.0
@export_range(120.0, 240.0, 1.0) var max_zoom: float = 190.0
# Full playable rectangle includes the offshore sea, not only the coastal landmass.
@export var world_min_x: float = -420.0
@export var world_max_x: float = 1100.0
@export var world_min_z: float = -320.0
@export var world_max_z: float = 320.0
@export_range(25.0, 65.0, 1.0) var camera_pitch_degrees: float = 42.0
@export var pan_inertia_damping: float = 9.0
@export var focus_smoothing: float = 8.0
@export_range(0.1, 1.0, 0.05) var pan_screen_sensitivity: float = 0.75

@onready var orbit_pivot: Node3D = $OrbitPivot
@onready var tilt_pivot: Node3D = $OrbitPivot/TiltPivot
@onready var camera: Camera3D = $OrbitPivot/TiltPivot/Camera3D

var current_zoom: float = 110.0
var _highway_acceptance_enabled: bool = false
var _sky_acceptance_enabled: bool = false
var is_mouse_panning: bool = false
var last_mouse_position: Vector2 = Vector2.ZERO
var _last_single_touch_position: Vector2 = Vector2.ZERO
var touch_points: Dictionary = {}
var _multi_touch_gesture_active: bool = false
var _pinch_update_pending: bool = false
var _pending_pinch_previous_points: Dictionary = {}
var _pending_pinch_moved_ids: Dictionary = {}
var _pending_pinch_elapsed_seconds: float = 0.0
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
var _saved_view_pitch: float = 42.0
var _restore_after_focus_tween: bool = false
var _startup_intro_played: bool = false
var _pending_tunnel_acceptance: bool = false
var _pending_tunnel_acceptance_direction: float = 0.0
var _foliage_acceptance_enabled: bool = false
var _orbit_target_degrees: float = -45.0
var _tilt_target_degrees: float = 42.0
const CAMERA_ANGLE_SMOOTHING := 10.0
const MIN_TILT_DEGREES := 25.0
const MAX_TILT_DEGREES := 65.0
const TOUCH_YAW_SENSITIVITY := 0.85
const TOUCH_TILT_SENSITIVITY := 0.12
const PAN_INERTIA_STOP_SPEED := 8.0
const PINCH_DEADZONE := 0.25
const PINCH_PAIR_GRACE_SECONDS := 0.20
const FOCAL_ANCHOR_MAX_CENTROID_SHIFT := 2.0
const TOP_DOWN_PITCH_THRESHOLD := 89.95
const MAX_CAMERA_STEP := 1.0 / 10.0
const MAX_PAN_INERTIA_SPEED := 700.0

func _ready() -> void:
	rotation = Vector3.ZERO
	orbit_pivot.rotation_degrees.y = -45.0
	_tilt_target_degrees = camera_pitch_degrees
	_orbit_target_degrees = orbit_pivot.rotation_degrees.y
	camera.fov = 62.0
	# Keep the complete coastal/offshore world inside the depth buffer.
	camera.near = 0.1
	camera.far = 4000.0
	var city_frame := _get_owned_city_frame()
	global_position = city_frame.center
	current_zoom = city_frame.zoom
	_update_camera_transform()
	_ensure_camera_actions()
	if not get_viewport().size_changed.is_connected(_on_viewport_size_changed):
		get_viewport().size_changed.connect(_on_viewport_size_changed)
	focus_target = global_position
	var acceptance_query := ""
	if OS.has_feature("web"):
		acceptance_query = str(JavaScriptBridge.eval("window.location.search"))
	print("[HighwayAcceptanceCamera][Ready] web=", OS.has_feature("web"), " query=", acceptance_query)
	if acceptance_query.contains("highway_acceptance=1"):
		# Apply this deterministic camera only after GameBootstrap has restored
		# the city; the normal startup fly-in otherwise overwrites the early pose.
		_highway_acceptance_enabled = true
	if acceptance_query.contains("foliage_acceptance=1"):
		_foliage_acceptance_enabled = true
	if acceptance_query.contains("tunnel_north_acceptance=1"):
		_pending_tunnel_acceptance = true
		_pending_tunnel_acceptance_direction = -1.0
	elif acceptance_query.contains("tunnel_south_acceptance=1"):
		_pending_tunnel_acceptance = true
		_pending_tunnel_acceptance_direction = 1.0
	if acceptance_query.contains("mshin_sky_acceptance=1"):
		_sky_acceptance_enabled = true
		call_deferred("_focus_sky_acceptance")
	# No idle per-frame camera work: wake only for touch, inertia or focus.
	set_process(false)



func _focus_sky_acceptance() -> void:
	# CI-only horizon framing: look toward the time-of-day celestial body with
	# enough vertical field of view to include the horizon and upper sky.
	# Production camera limits and player controls are not changed.
	if not is_instance_valid(camera):
		return
	var hours := 12.0
	if OS.has_feature("web"):
		var requested: Variant = JavaScriptBridge.eval("new URLSearchParams(window.location.search).get('mshin_time')")
		if requested is String and requested.is_valid_float():
			hours = fposmod(float(requested), 24.0)
	var solar_phase := sin((hours - 6.0) * PI / 12.0)
	var sun_elevation := solar_phase * 68.0
	var moon_elevation := sin((hours - 18.0) * PI / 12.0) * 30.0
	var is_moon_view := hours < 6.0 or hours > 18.0
	var target_elevation := deg_to_rad(moon_elevation if is_moon_view else sun_elevation)
	var sun_azimuth := -105.0 + fposmod(hours - 6.0, 24.0) * 15.0
	var target_azimuth := sun_azimuth + (180.0 if is_moon_view else 0.0)
	var camera_elevation := target_elevation * 0.5
	var azimuth_radians := deg_to_rad(target_azimuth)
	var view_direction := Vector3(
		sin(azimuth_radians) * cos(camera_elevation),
		sin(camera_elevation),
		-cos(azimuth_radians) * cos(camera_elevation)
	).normalized()
	camera.global_position = Vector3(80.0, 36.0, 0.0)
	# Use look_at with the same world-space direction used by CelestialVisuals.
	# This avoids Euler-sign/order ambiguity that left the celestial bodies
	# outside the actual camera frustum in the previous acceptance captures.
	camera.look_at(camera.global_position + view_direction * 1000.0, Vector3.UP)
	camera.fov = 110.0
	print("[SkyVisualAcceptanceCamera] hours=%.2f azimuth=%.2f elevation=%.2f fov=110.00 body=%s" % [hours, target_azimuth, rad_to_deg(target_elevation), "moon" if is_moon_view else "sun"])

func focus_locked_land_foliage_acceptance(target_position: Vector3, target_zoom: float = 110.0) -> void:
	# CI-only deterministic framing for real foliage at normal, medium and close
	# gameplay distances. No production camera pose or control changes are made.
	if not _foliage_acceptance_enabled:
		return
	var requested_zoom := target_zoom
	if OS.has_feature("web"):
		var zoom_query := str(JavaScriptBridge.eval("new URLSearchParams(window.location.search).get('foliage_zoom') || ''"))
		if zoom_query.is_valid_float():
			requested_zoom = zoom_query.to_float()
	_cancel_focus_transition(true)
	global_position = _clamp_world_target(Vector3(target_position.x, global_position.y, target_position.z))
	focus_target = global_position
	current_zoom = clampf(requested_zoom, min_zoom, max_zoom)
	focus_zoom_target = -1.0
	camera_pitch_degrees = 42.0
	_tilt_target_degrees = 42.0
	orbit_pivot.rotation_degrees.y = -45.0
	_orbit_target_degrees = -45.0
	is_focus_animating = false
	pan_velocity = Vector2.ZERO
	camera.fov = 62.0
	_update_camera_transform()
	print("[LockedLandFoliageAcceptanceCamera] target=", target_position, " zoom=", current_zoom)


func _focus_highway_acceptance() -> void:
	# CI-only motorway framing. Keep CameraRig, OrbitPivot, TiltPivot and
	# Camera3D transforms coherent; a direct Camera3D global pose can be
	# overwritten by the next camera-rig update and point away from the road.
	_cancel_focus_transition(true)
	var highway_root := get_tree().root.find_child("CoastalHighway", true, false) as Node3D
	var target := Vector3(-85.0, 0.0, 0.0)
	if is_instance_valid(highway_root):
		target = highway_root.to_global(Vector3(-85.0, 0.0, 0.0))
	var desired_camera_position := Vector3(-16.0, 70.0, 66.0)
	var desired_pitch := 36.0
	var desired_yaw := 46.0
	var horizontal_distance := 105.0 * cos(deg_to_rad(desired_pitch))
	var camera_mount_offset := Vector3(
		sin(deg_to_rad(desired_yaw)) * horizontal_distance,
		105.0 * sin(deg_to_rad(desired_pitch)),
		cos(deg_to_rad(desired_yaw)) * horizontal_distance
	)
	global_position = desired_camera_position - camera_mount_offset
	focus_target = target
	current_zoom = 105.0
	camera_pitch_degrees = desired_pitch
	orbit_pivot.rotation_degrees.y = desired_yaw
	_orbit_target_degrees = desired_yaw
	_tilt_target_degrees = desired_pitch
	focus_zoom_target = -1.0
	pan_velocity = Vector2.ZERO
	is_focus_animating = false
	camera.fov = 62.0
	camera.near = 0.1
	camera.far = 4000.0
	camera.cull_mask = 0xFFFFF
	_update_camera_transform()

	# Explicitly bind the same live WorldEnvironment used by the city.
	var world_environment := get_tree().root.find_child("WorldEnvironment", true, false) as WorldEnvironment
	if is_instance_valid(world_environment) and world_environment.environment != null:
		camera.environment = world_environment.environment
	else:
		camera.environment = null
		push_warning("[HighwayAcceptanceCamera] WorldEnvironment unavailable during camera setup")

	camera.make_current()
	_refresh_processing()
	print("[HighwayAcceptanceCamera] rig-settled target=", target,
		" rig=", global_position,
		" camera=", camera.global_position,
		" basis_z=", camera.global_basis.z,
		" target_dot=", (-camera.global_basis.z).normalized().dot((target - camera.global_position).normalized()),
		" fov=", camera.fov,
		" near=", camera.near,
		" far=", camera.far,
		" active=", camera.current)
	call_deferred("_publish_highway_acceptance_camera_state")

func _publish_highway_acceptance_camera_state() -> void:
	if not is_inside_tree() or not is_instance_valid(camera):
		return
	# A browser animation frame is not a RenderingServer completion fence.
	# Wait for two actual Godot draw completions after activating the camera.
	await get_tree().process_frame
	await RenderingServer.frame_post_draw
	await get_tree().process_frame
	await RenderingServer.frame_post_draw

	var west_samples: Array[Dictionary] = []
	var east_samples: Array[Dictionary] = []
	var lane_offsets := [-5.55, -1.85, 1.85, 5.55]
	var road_z_samples := [-80.0, -40.0, 0.0, 40.0, 80.0]
	for z in road_z_samples:
		for lane_offset in lane_offsets:
			var west_world := Vector3(-85.0 - 7.8 + lane_offset, 0.18, z)
			var east_world := Vector3(-85.0 + 7.8 + lane_offset, 0.18, z)
			var west_screen := camera.unproject_position(west_world)
			var east_screen := camera.unproject_position(east_world)
			west_samples.append({
				"x": west_screen.x, "y": west_screen.y,
				"behind": camera.is_position_behind(west_world)
			})
			east_samples.append({
				"x": east_screen.x, "y": east_screen.y,
				"behind": camera.is_position_behind(east_world)
			})

	var viewport_size := get_viewport().get_visible_rect().size
	var active_camera := get_viewport().get_camera_3d()
	var world_environment := get_tree().root.find_child("WorldEnvironment", true, false) as WorldEnvironment
	var environment_state := {}
	if is_instance_valid(world_environment) and world_environment.environment != null:
		var environment := world_environment.environment
		environment_state = {
			"present": true,
			"background_mode": environment.background_mode,
			"ambient_source": environment.ambient_light_source,
			"ambient_energy": environment.ambient_light_energy,
			"tonemap_mode": environment.tonemap_mode,
			"tonemap_exposure": environment.tonemap_exposure
		}
	else:
		environment_state = {"present": false}
	var key_light := get_tree().root.find_child("DirectionalLight3D", true, false) as DirectionalLight3D
	var fill_light := get_tree().root.find_child("FillLight", true, false) as DirectionalLight3D
	var world_root := get_tree().root.get_node_or_null("Main/World") as Node3D
	var presentation_root := get_tree().root.get_node_or_null("Main/World/WorldPresentation") as Node3D
	var highway_root := get_tree().root.find_child("CoastalHighway", true, false) as Node3D
	var visible_mesh_count := 0
	var total_mesh_count := 0
	if is_instance_valid(world_root):
		for node in world_root.find_children("*", "VisualInstance3D", true, false):
			total_mesh_count += 1
			if (node as VisualInstance3D).is_visible_in_tree():
				visible_mesh_count += 1
	var state := {
		"ready": true,
		"render_ready": true,
		"camera_current": camera.current,
		"active_camera_path": str(active_camera.get_path()) if is_instance_valid(active_camera) else "",
		"cull_mask": camera.cull_mask,
		"camera_position": [camera.global_position.x, camera.global_position.y, camera.global_position.z],
		"camera_basis_z": [camera.global_basis.z.x, camera.global_basis.z.y, camera.global_basis.z.z],
		"camera_fov": camera.fov,
		"camera_near": camera.near,
		"camera_far": camera.far,
		"camera_environment_override": is_instance_valid(camera.environment),
		"environment": environment_state,
		"key_light_energy": key_light.light_energy if is_instance_valid(key_light) else -1.0,
		"fill_light_energy": fill_light.light_energy if is_instance_valid(fill_light) else -1.0,
		"world_visible": world_root.visible if is_instance_valid(world_root) else false,
		"world_visible_in_tree": world_root.is_visible_in_tree() if is_instance_valid(world_root) else false,
		"presentation_visible": presentation_root.visible if is_instance_valid(presentation_root) else false,
		"presentation_visible_in_tree": presentation_root.is_visible_in_tree() if is_instance_valid(presentation_root) else false,
		"highway_visible": highway_root.visible if is_instance_valid(highway_root) else false,
		"highway_visible_in_tree": highway_root.is_visible_in_tree() if is_instance_valid(highway_root) else false,
		"world_mesh_count": total_mesh_count,
		"world_visible_mesh_count": visible_mesh_count,
		"viewport": {"width": viewport_size.x, "height": viewport_size.y},
		"west_samples": west_samples,
		"east_samples": east_samples
	}
	if OS.has_feature("web"):
		JavaScriptBridge.eval("window.__mshinHighwayCameraState = " + JSON.stringify(state) + ";", true)
	print("[HighwayAcceptanceCamera][SettledState] ", JSON.stringify(state))


func _apply_tunnel_acceptance_after_startup(direction: float) -> void:
	# Called only after GameBootstrap reports City ready. CI tunnel framing is
	# deterministic: no startup-intro Tween, SceneTree timer, or delayed signal.
	if not is_inside_tree():
		return
	_focus_tunnel_acceptance(direction)
	_log_tunnel_acceptance_settled(direction)

func _log_tunnel_acceptance_settled(direction: float) -> void:
	if not is_inside_tree() or not is_instance_valid(orbit_pivot) or not is_instance_valid(camera):
		return
	var side := "north" if direction < 0.0 else "south"
	print("[TunnelVisualAcceptanceCamera] settled side=%s position=%s yaw=%.1f pitch=%.1f zoom=%.1f" % [side, global_position, orbit_pivot.rotation_degrees.y, camera_pitch_degrees, current_zoom])


func _focus_tunnel_acceptance(direction: float) -> void:
	# CI-only camera pose for a real close-up of the tunnel bore. The regular
	# orbit rig's short 45 m zoom places the portal behind/under the camera on
	# the long highway axis; set an explicit world-space look-at pose instead.
	# This path is only enabled by the tunnel acceptance URL parameters.
	var side := "north" if direction < 0.0 else "south"
	var portal_z := -320.0 if direction < 0.0 else 320.0
	var target := Vector3(-85.0, 0.0, portal_z + direction * 35.0)
	var camera_position := Vector3(-85.0, 55.0, portal_z - direction * 90.0)
	global_position = _clamp_world_target(Vector3(-85.0, global_position.y, portal_z))
	focus_target = global_position
	current_zoom = 110.0
	focus_zoom_target = -1.0
	orbit_pivot.rotation_degrees.y = 0.0 if direction < 0.0 else 180.0
	camera_pitch_degrees = 25.0
	_orbit_target_degrees = orbit_pivot.rotation_degrees.y
	_tilt_target_degrees = 25.0
	is_focus_animating = false
	pan_velocity = Vector2.ZERO
	_update_camera_transform()
	# Frame the actual roadway segment containing the portal and the vehicle
	# crossing window. look_at removes Euler/pivot sign ambiguity and keeps
	# the lane centered horizontally in both north and south captures.
	camera.global_position = camera_position
	camera.look_at(target, Vector3.UP)
	camera.fov = 62.0
	_refresh_processing()
	print("[TunnelVisualAcceptanceCamera] side=%s camera=%s target=%s fov=%.1f" % [side, camera.global_position, target, camera.fov])

func _process(delta: float) -> void:
	if delta <= 0.0:
		return
	_advance_pending_pinch_update(delta)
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
		or _pinch_update_pending
	)

func play_startup_intro() -> void:
	# Play once per scene launch, after save restoration and world presentation.
	# Manual camera input interrupts the intro through the existing focus cancellation path.
	# Deterministic visual-acceptance cameras must not be overwritten by the
	# normal city fly-in that GameBootstrap starts after world presentation.
	if _sky_acceptance_enabled:
		_startup_intro_played = true
		return
	# Highway acceptance must also run after city restoration. Applying it in
	# CameraController._ready() races this startup intro and leaves the camera
	# aimed away from the motorway, producing an entirely black road capture.
	if _highway_acceptance_enabled and is_inside_tree():
		_startup_intro_played = true
		_cancel_focus_transition(true)
		_focus_highway_acceptance()
		return
	# GameBootstrap calls this only after City ready. Apply the tunnel camera
	# directly here instead of chaining it to the intro Tween's finished signal:
	# Chromium/WebGL may pause or replace that Tween while the first heavy frame
	# is presented, which previously left the tunnel acceptance camera unset.
	if _pending_tunnel_acceptance and is_inside_tree():
		var direction := _pending_tunnel_acceptance_direction
		_pending_tunnel_acceptance = false
		_startup_intro_played = true
		_cancel_focus_transition(true)
		_apply_tunnel_acceptance_after_startup(direction)
		return
	if _startup_intro_played or not is_inside_tree():
		return
	if not is_instance_valid(orbit_pivot) or not is_instance_valid(tilt_pivot) or not is_instance_valid(camera):
		return
	_startup_intro_played = true
	_cancel_focus_transition(true)
	pan_velocity = Vector2.ZERO
	touch_points.clear()
	is_mouse_panning = false
	var city_frame := _get_owned_city_frame()
	var city_center: Vector3 = city_frame.center
	var fitted_zoom: float = city_frame.zoom
	global_position = city_center + Vector3(-15.0, 0.0, 14.0)
	current_zoom = clampf(maxf(145.0, fitted_zoom * 1.18), min_zoom, max_zoom)
	orbit_pivot.rotation_degrees.y = -52.0
	camera_pitch_degrees = 42.0
	_orbit_target_degrees = -52.0
	_tilt_target_degrees = 42.0
	_update_camera_transform()
	focus_target = city_center
	focus_zoom_target = fitted_zoom
	_start_focus_tween(focus_target, fitted_zoom, -45.0, 42.0, 2.4)
	# Run tunnel acceptance only after the city intro has finished. Scheduling it
	# from _ready races GameBootstrap, which starts this intro after City ready.
	if _pending_tunnel_acceptance:
		var direction := _pending_tunnel_acceptance_direction
		_pending_tunnel_acceptance = false
		if is_instance_valid(_focus_tween) and _focus_tween.is_running():
			_focus_tween.finished.connect(_apply_tunnel_acceptance_after_startup.bind(direction), CONNECT_ONE_SHOT)
		else:
			call_deferred("_apply_tunnel_acceptance_after_startup", direction)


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
	_orbit_target_degrees = target_yaw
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
	_orbit_target_degrees = target_yaw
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


static func screen_delta_to_ground_pan(screen_delta: Vector2, zoom: float, pitch_degrees: float, fov_degrees: float, viewport_size: Vector2, yaw_degrees: float, sensitivity: float = 1.0) -> Vector3:
	# Stable screen-to-ground differential. Unlike ray/ground intersection,
	# this remains defined at the upper edge where camera rays can face above
	# the horizon (especially in portrait mode at the minimum camera pitch).
	if viewport_size.y <= 0.0 or viewport_size.x <= 0.0:
		return Vector3.ZERO
	var half_fov_tan := tan(deg_to_rad(clampf(fov_degrees, 1.0, 179.0)) * 0.5)
	var units_per_pixel := 2.0 * maxf(0.0, zoom) * half_fov_tan / viewport_size.y
	var safe_pitch_sine := maxf(sin(deg_to_rad(clampf(pitch_degrees, MIN_TILT_DEGREES, MAX_TILT_DEGREES))), 0.1)
	var yaw := deg_to_rad(yaw_degrees)
	var right := Vector3(cos(yaw), 0.0, -sin(yaw))
	var ground_forward := Vector3(-sin(yaw), 0.0, -cos(yaw))
	var scale := clampf(sensitivity, 0.0, 1.0)
	return (
		-right * screen_delta.x * units_per_pixel
		+ ground_forward * screen_delta.y * units_per_pixel / safe_pitch_sine
	) * scale


static func fit_zoom_for_bounds(bounds_size: Vector2, viewport_size: Vector2, fov_degrees: float, pitch_degrees: float, yaw_degrees: float, margin: float = 1.18, minimum_zoom: float = 45.0, maximum_zoom: float = 190.0) -> float:
	if viewport_size.x <= 0.0 or viewport_size.y <= 0.0:
		return clampf(110.0, minimum_zoom, maximum_zoom)
	var aspect := viewport_size.x / viewport_size.y
	var half_vertical_tan := tan(deg_to_rad(clampf(fov_degrees, 1.0, 179.0)) * 0.5)
	var half_horizontal_tan := half_vertical_tan * aspect
	var yaw := deg_to_rad(yaw_degrees)
	var right := Vector2(cos(yaw), -sin(yaw))
	var ground_forward := Vector2(-sin(yaw), -cos(yaw))
	var projected_width := absf(right.x) * absf(bounds_size.x) + absf(right.y) * absf(bounds_size.y)
	var projected_depth := absf(ground_forward.x) * absf(bounds_size.x) + absf(ground_forward.y) * absf(bounds_size.y)
	var safe_margin := clampf(margin, 1.0, 2.0)
	var zoom_for_width := projected_width / maxf(0.001, 2.0 * half_horizontal_tan)
	var zoom_for_depth := projected_depth * sin(deg_to_rad(clampf(pitch_degrees, MIN_TILT_DEGREES, MAX_TILT_DEGREES))) / maxf(0.001, 2.0 * half_vertical_tan)
	return clampf(maxf(zoom_for_width, zoom_for_depth) * safe_margin, minimum_zoom, maximum_zoom)


func _get_owned_city_frame() -> Dictionary:
	var tiles: Array[Vector2i] = LandExpansionManager.get_owned_tiles()
	if tiles.is_empty():
		return {"center": Vector3(25.0, 0.0, 0.0), "zoom": 110.0}
	var tile_world_size := float(LandExpansionManager.TILE_CELLS) * BuildManager.GRID_SIZE
	var min_x := INF
	var max_x := -INF
	var min_z := INF
	var max_z := -INF
	for tile in tiles:
		min_x = minf(min_x, float(tile.x) * tile_world_size)
		max_x = maxf(max_x, float(tile.x + 1) * tile_world_size)
		min_z = minf(min_z, float(tile.y) * tile_world_size)
		max_z = maxf(max_z, float(tile.y + 1) * tile_world_size)
	var viewport_size := get_viewport().get_visible_rect().size
	var fitted_zoom := fit_zoom_for_bounds(
		Vector2(max_x - min_x, max_z - min_z),
		viewport_size,
		camera.fov if is_instance_valid(camera) else 62.0,
		42.0,
		-45.0,
		1.08,
		min_zoom,
		max_zoom
	)
	return {
		"center": Vector3(25.0, 0.0, 0.0),
		"zoom": maxf(110.0, fitted_zoom)
	}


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


static func apply_orbit_delta(current_y_degrees: float, angle_delta_radians: float) -> float:
	return current_y_degrees + rad_to_deg(angle_delta_radians)

static func is_top_down_pitch(pitch_degrees: float) -> bool:
	return pitch_degrees >= TOP_DOWN_PITCH_THRESHOLD

func adjust_orbit(delta_degrees: float) -> void:
	_cancel_focus_transition(true)
	_orbit_target_degrees += delta_degrees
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
	var city_frame := _get_owned_city_frame()
	focus_target = city_frame.center
	focus_zoom_target = city_frame.zoom
	pan_velocity = Vector2.ZERO
	_start_focus_tween(focus_target, focus_zoom_target, -45.0, 42.0)

func _ensure_camera_actions() -> void:
	var defaults := {
		"camera_orbit_left": KEY_Q,
		"camera_orbit_right": KEY_E,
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
	if _highway_acceptance_enabled and event is InputEventKey and event.pressed and not event.echo and event.keycode == KEY_F8:
		_focus_highway_acceptance()
		return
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
			# A HUD-owned pointer cancels the entire world gesture session. Clear
			# pending paired-touch deltas too, or a stale pinch can be flushed
			# after the HUD releases and corrupt the next two-finger tilt gesture.
			_reset_touch_session()
			# Both world handlers must observe a blocked pointer to clear their own state.
			if should_consume_blocked_world_input(event):
				get_viewport().set_input_as_handled()
			return
	if is_instance_valid(hud):
		var production_modal = hud.get("production_overlay")
		var residential_modal = hud.get("residential_overlay")
		if (production_modal is Control and is_instance_valid(production_modal)) or (residential_modal is Control and is_instance_valid(residential_modal)):
			_reset_touch_session()
			if should_consume_blocked_world_input(event):
				get_viewport().set_input_as_handled()
			return

	if event is InputEventKey and event.pressed and not event.echo:
		if Input.is_action_just_pressed("camera_orbit_left"):
			adjust_orbit(-8.0)
		elif Input.is_action_just_pressed("camera_orbit_right"):
			adjust_orbit(8.0)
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
			_flush_pending_pinch_update(true)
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
				_update_pinch_baseline()
			_refresh_processing()
		else:
			_flush_pending_pinch_update(true)
			if is_cancelled_touch_release(event):
				_reset_touch_session()
				# Do not consume the event: CityInput must also clear its matching pointer.
				return
			touch_points.erase(event.index)
			# Multi-touch never leaves pan inertia; one-finger release may coast.
			if _multi_touch_gesture_active:
				pan_velocity = Vector2.ZERO
			_multi_touch_gesture_active = touch_points.size() >= 2
			if touch_points.size() == 1:
				var remaining_ids: Array = touch_points.keys()
				_last_single_touch_position = touch_points[remaining_ids[0]]
			last_pinch_distance = 0.0
			last_pinch_centroid = Vector2.ZERO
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
				pan_velocity = clamp_pan_velocity(event.velocity)
			_last_single_touch_position = event.position
		elif touch_points.size() >= 2:
			# Godot/WebGL can deliver the two contacts from one browser touchMove
			# in different rendered frames. Do not interpret the first contact's
			# half-update as a pinch: wait until both IDs have moved, or briefly
			# fall back for a genuine one-finger radial pinch.
			if not _pinch_update_pending:
				_pending_pinch_previous_points = previous_touch_points.duplicate()
				_pending_pinch_moved_ids.clear()
				_pending_pinch_elapsed_seconds = 0
				_pinch_update_pending = true
			_pending_pinch_moved_ids[event.index] = true
			if _pending_pinch_moved_ids.size() >= 2:
				_flush_pending_pinch_update(true)
		_refresh_processing()

static func should_consume_blocked_world_input(event: InputEvent) -> bool:
	return not (event is InputEventScreenTouch or event is InputEventScreenDrag)

static func is_cancelled_touch_release(event: InputEvent) -> bool:
	return event is InputEventScreenTouch and not event.pressed and event.canceled

func _reset_touch_session() -> void:
	# Reset pointer state without interrupting an object-focus restore tween.
	touch_points.clear()
	_multi_touch_gesture_active = false
	_pinch_update_pending = false
	_pending_pinch_previous_points.clear()
	_pending_pinch_moved_ids.clear()
	_pending_pinch_elapsed_seconds = 0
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


func _advance_pending_pinch_update(delta: float) -> void:
	if not _pinch_update_pending:
		return
	_pending_pinch_elapsed_seconds += maxf(delta, 0.0)
	# A short wall-clock grace period allows paired WebGL contacts to arrive
	# across rendered frames without making the threshold FPS-dependent.
	if _pending_pinch_moved_ids.size() >= 2 or _pending_pinch_elapsed_seconds >= PINCH_PAIR_GRACE_SECONDS:
		_flush_pending_pinch_update(true)


func _flush_pending_pinch_update(force: bool = true) -> void:
	if not _pinch_update_pending:
		return
	if not force and _pending_pinch_moved_ids.size() < 2 and _pending_pinch_elapsed_seconds < PINCH_PAIR_GRACE_SECONDS:
		return
	var previous_points := _pending_pinch_previous_points
	_pending_pinch_previous_points = {}
	_pending_pinch_moved_ids.clear()
	_pending_pinch_elapsed_seconds = 0
	_pinch_update_pending = false
	if touch_points.size() >= 2:
		_update_pinch(previous_points)


func _update_pinch(previous_touch_points: Dictionary) -> void:
	# Independent pair geometry: distance=zoom, axis rotation=yaw,
	# vertical centroid translation=pitch. No gesture mode classifier or lock.
	var points := _ordered_touch_positions()
	var previous_ids: Array = previous_touch_points.keys()
	previous_ids.sort()
	if points.size() != 2 or previous_ids.size() != 2:
		return
	var first: Vector2 = points[0]
	var second: Vector2 = points[1]
	var previous_first: Vector2 = previous_touch_points[previous_ids[0]]
	var previous_second: Vector2 = previous_touch_points[previous_ids[1]]
	var previous_axis := previous_second - previous_first
	var current_axis := second - first
	var previous_distance := previous_axis.length()
	var current_distance := current_axis.length()
	if previous_distance <= 1.0 or current_distance <= 1.0:
		_update_pinch_baseline()
		return
	var previous_centroid := touch_centroid(previous_first, previous_second)
	var current_centroid := touch_centroid(first, second)
	var centroid_delta := current_centroid - previous_centroid
	var focal_world: Variant = null
	if centroid_delta.length() <= FOCAL_ANCHOR_MAX_CENTROID_SHIFT:
		focal_world = _screen_to_ground(previous_centroid)
	var zoom_delta := pinch_zoom_delta(previous_distance, current_distance, zoom_speed, current_zoom)
	if absf(zoom_delta) >= PINCH_DEADZONE:
		_zoom(zoom_delta)
	if focal_world != null:
		_keep_ground_point_under_screen(focal_world, current_centroid)
	var cross_value := previous_axis.x * current_axis.y - previous_axis.y * current_axis.x
	var dot_value := previous_axis.dot(current_axis)
	var angle_delta := atan2(cross_value, dot_value)
	if absf(angle_delta) > 0.0001:
		adjust_orbit(rad_to_deg(angle_delta) * TOUCH_YAW_SENSITIVITY)
	if absf(centroid_delta.y) > 0.25:
		adjust_tilt(centroid_delta.y * TOUCH_TILT_SENSITIVITY)
	pan_velocity = Vector2.ZERO
	last_pinch_distance = current_distance
	last_pinch_centroid = current_centroid


func _screen_to_ground(screen_position: Vector2) -> Variant:
	# Use the same finite ground-plane differential as map panning. A perspective
	# ray near the horizon has no forward ground intersection; returning null
	# there made pinch anchoring and viewport-bound calculations discontinuous.
	if not is_instance_valid(camera):
		return null
	var viewport_size := get_viewport().get_visible_rect().size
	if viewport_size.x <= 0.0 or viewport_size.y <= 0.0:
		return null
	var screen_center := viewport_size * 0.5
	var camera_target_delta := screen_delta_to_ground_pan(
		screen_position - screen_center,
		current_zoom,
		camera_pitch_degrees,
		camera.fov,
		viewport_size,
		orbit_pivot.rotation_degrees.y
	)
	return global_position - camera_target_delta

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
	var screen_delta := current_position - previous_position
	# Ignore sub-half-pixel sensor jitter without adding a frame of latency.
	if screen_delta.length_squared() <= 0.25:
		return
	_cancel_focus_transition(true)
	is_focus_animating = false
	var world_delta := screen_delta_to_ground_pan(
		screen_delta,
		current_zoom,
		camera_pitch_degrees,
		camera.fov,
		get_viewport().get_visible_rect().size,
		orbit_pivot.rotation_degrees.y,
		_effective_pan_sensitivity()
	)
	global_position += world_delta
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
	if OS.has_feature("web"):
		print("[CameraController][ZoomAcceptance] distance=%.2f delta=%.2f" % [current_zoom, amount])

func _update_camera_transform() -> void:
	# FocusPoint -> world yaw -> pitch-derived camera mount -> Camera3D.
	camera_pitch_degrees = clampf(camera_pitch_degrees, MIN_TILT_DEGREES, MAX_TILT_DEGREES)
	if not is_instance_valid(camera):
		return
	if is_instance_valid(tilt_pivot):
		tilt_pivot.rotation = Vector3.ZERO
	var pitch_radians := deg_to_rad(camera_pitch_degrees)
	var camera_height := maxf(4.0, current_zoom * sin(pitch_radians))
	var horizontal_distance := current_zoom * cos(pitch_radians)
	var local_mount_offset := Vector3(0.0, camera_height, horizontal_distance)
	if is_instance_valid(orbit_pivot):
		camera.global_position = orbit_pivot.global_position + orbit_pivot.global_basis * local_mount_offset
		camera.global_rotation = Vector3(-pitch_radians, orbit_pivot.global_rotation.y, 0.0)
	else:
		camera.position = local_mount_offset
		camera.rotation = Vector3(-pitch_radians, 0.0, 0.0)
	camera.projection = Camera3D.PROJECTION_PERSPECTIVE
