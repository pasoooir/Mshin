extends Node

## Lightweight, Compatibility-renderer-safe time-of-day controller.
## Weather effects are created lazily after the production world environment is ready.

const WeatherEffectsScript = preload("res://scripts/world/WeatherEffects.gd")
const CelestialVisualsScript = preload("res://scripts/world/CelestialVisuals.gd")

@export_range(120.0, 1200.0, 30.0) var cycle_duration_seconds: float = 600.0
@export var cycle_enabled: bool = true
@export_range(0.0, 24.0, 0.25) var game_time_hours: float = 12.0

const DAY_SKY_TOP := Color("#287BB0")
const DAY_SKY_HORIZON := Color("#91C6E5")
const NIGHT_SKY_TOP := Color("#071426")
const NIGHT_SKY_HORIZON := Color("#1C3048")
const TWILIGHT_HORIZON := Color("#F0A477")
const TWILIGHT_SKY_TOP := Color("#B87583")
const DAY_AMBIENT_COLOR := Color("#D9E7F2")
const NIGHT_AMBIENT_COLOR := Color("#71849E")
const DAY_SUN_COLOR := Color("#FFF1D8")
const TWILIGHT_SUN_COLOR := Color("#FFB879")

var _scene_root: Node
var _key_light: DirectionalLight3D
var _fill_light: DirectionalLight3D
var _world_environment: WorldEnvironment
var _environment: Environment
var _sky_material: ProceduralSkyMaterial
var _last_bind_attempt_msec: int = 0
var _last_night_state: bool = false
var _weather_effects: Node
var _celestial_visuals: Node
var current_weather: String = "clear"
var _weather_acceptance_state_published := false
signal weather_changed(weather: String)

func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	# Optional deterministic WebGL capture override used by visual acceptance:
	# ?mshin_time=6 (sunrise), 12 (noon), 18 (sunset), or 0 (midnight).
	# Normal players keep the standard automatic day/night cycle.
	if OS.has_feature("web"):
		var requested_time: Variant = JavaScriptBridge.eval("new URLSearchParams(window.location.search).get('mshin_time')", true)
		if requested_time is String and requested_time.is_valid_float():
			game_time_hours = fposmod(float(requested_time), 24.0)
			cycle_enabled = false
		# Deterministic weather selection is restricted to explicit browser
		# acceptance URLs. Normal game sessions retain the clear default.
		var requested_weather: Variant = JavaScriptBridge.eval("new URLSearchParams(window.location.search).get('mshin_weather')", true)
		if requested_weather is String and ["clear", "rain", "snow", "fog"].has(requested_weather.to_lower()):
			current_weather = requested_weather.to_lower()
	call_deferred("_try_bind_scene")

func _process(delta: float) -> void:
	if cycle_enabled:
		game_time_hours = fposmod(game_time_hours + (delta * 24.0 / maxf(cycle_duration_seconds, 1.0)), 24.0)
	if not is_system_bound():
		var now := Time.get_ticks_msec()
		if now - _last_bind_attempt_msec >= 500:
			_last_bind_attempt_msec = now
			_try_bind_scene()
	if is_system_bound():
		_apply_time_of_day()
		# Slow sky rotation moves the procedural cloud cover without a shader
		# animation loop or extra draw calls. The drift is intentionally subtle.
		_environment.sky_rotation.y = fposmod(_environment.sky_rotation.y + delta * 0.00075, TAU)

func is_system_bound() -> bool:
	return is_instance_valid(_key_light) and is_instance_valid(_environment) and is_instance_valid(_sky_material)

func _try_bind_scene() -> void:
	var scene := get_tree().current_scene
	if is_instance_valid(scene):
		bind_to_scene(scene)

func bind_to_scene(scene_root: Node) -> bool:
	if not is_instance_valid(scene_root):
		return false
	var world := scene_root.get_node_or_null("World")
	if not is_instance_valid(world):
		return false
	var presentation := world.get_node_or_null("WorldPresentation")
	var world_environment := presentation.get_node_or_null("WorldEnvironment") as WorldEnvironment if is_instance_valid(presentation) else null
	var key_light := world.get_node_or_null("DirectionalLight3D") as DirectionalLight3D
	var fill_light := world.get_node_or_null("FillLight") as DirectionalLight3D
	if not is_instance_valid(world_environment) or world_environment.environment == null or not is_instance_valid(key_light):
		return false
	var environment := world_environment.environment
	# Reassert the sky contract at bind time; never bind to a flat-color background.
	if environment.sky == null:
		var fallback_sky := Sky.new()
		var fallback_material := ProceduralSkyMaterial.new()
		fallback_material.sky_top_color = DAY_SKY_TOP
		fallback_material.sky_horizon_color = DAY_SKY_HORIZON
		fallback_material.ground_horizon_color = DAY_SKY_HORIZON.darkened(0.22)
		fallback_material.ground_bottom_color = NIGHT_SKY_TOP
		fallback_material.sky_cover = null
		fallback_sky.sky_material = fallback_material
		environment.sky = fallback_sky
	environment.background_mode = Environment.BG_SKY
	environment.ambient_light_source = Environment.AMBIENT_SOURCE_SKY
	environment.ambient_light_sky_contribution = 1.0
	var sky := environment.sky
	if sky == null or not (sky.sky_material is ProceduralSkyMaterial):
		return false
	_scene_root = scene_root
	_world_environment = world_environment
	_environment = world_environment.environment
	_sky_material = sky.sky_material as ProceduralSkyMaterial
	_key_light = key_light
	_fill_light = fill_light
	_apply_weather_surface_state(current_weather)
	_apply_weather_effects(current_weather)
	if DisplayServer.get_name() != "headless" and not is_instance_valid(_celestial_visuals):
		_celestial_visuals = CelestialVisualsScript.new()
		_celestial_visuals.name = "CelestialVisuals"
		scene_root.add_child(_celestial_visuals)
		_celestial_visuals.call("configure", scene_root)
	_apply_time_of_day()
	return true

func set_time_hours(hours: float) -> void:
	game_time_hours = fposmod(hours, 24.0)
	if is_system_bound():
		_apply_time_of_day()

func set_cycle_enabled(enabled: bool) -> void:
	cycle_enabled = enabled

func is_night_time() -> bool:
	var solar_phase := sin((game_time_hours - 6.0) * PI / 12.0)
	var daylight := smoothstep(-0.16, 0.8, solar_phase)
	return daylight < 0.32

func _update_city_night_lights(daylight: float) -> void:
	var night_state := daylight < 0.32
	if night_state == _last_night_state:
		return
	_last_night_state = night_state
	for window_lights in get_tree().get_nodes_in_group("mshin_night_windows"):
		if is_instance_valid(window_lights):
			window_lights.visible = night_state


func _update_highway_lights(daylight: float) -> void:
	if not is_instance_valid(_scene_root):
		return
	var highway_lighting := _scene_root.get_node_or_null("World/WorldPresentation/CoastalHighway/HighwayLighting")
	if is_instance_valid(highway_lighting) and highway_lighting.has_method("set_daylight"):
		highway_lighting.call("set_daylight", daylight)


func set_weather(weather: String) -> bool:
	var normalized := weather.strip_edges().to_lower()
	if not ["clear", "rain", "snow", "fog"].has(normalized):
		return false
	current_weather = normalized
	_apply_weather_surface_state(normalized)
	if is_system_bound():
		_apply_weather_effects(normalized)
	weather_changed.emit(normalized)
	return true

func _apply_weather_effects(weather: String) -> void:
	if not is_system_bound():
		return
	if weather == "clear":
		if is_instance_valid(_weather_effects):
			_weather_effects.call("set_weather", weather)
		return
	if not is_instance_valid(_weather_effects):
		_weather_effects = WeatherEffectsScript.new()
		_weather_effects.name = "WeatherEffects"
		_scene_root.add_child(_weather_effects)
		_weather_effects.call("configure", _scene_root, _environment)
	_weather_effects.call("set_weather", weather)

func _apply_weather_surface_state(weather: String) -> void:
	if not is_instance_valid(_scene_root):
		return
	var world := _scene_root.get_node_or_null("World")
	if not is_instance_valid(world):
		return
	var road_system := world.get_node_or_null("RoadSystem")
	if is_instance_valid(road_system) and road_system.has_method("set_weather_surface_state"):
		road_system.call("set_weather_surface_state", weather)
	var presentation := world.get_node_or_null("WorldPresentation")
	if is_instance_valid(presentation) and presentation.has_method("set_weather_surface_state"):
		presentation.call("set_weather_surface_state", weather)


func _apply_time_of_day() -> void:
	if not is_system_bound():
		return
	# Sunrise is 06:00, solar noon 12:00, and sunset 18:00.
	var solar_phase := sin((game_time_hours - 6.0) * PI / 12.0)
	# A wider solar transition keeps 07:00 visibly in the warm sunrise period
	# and 18:00 in sunset instead of snapping to full daylight too early.
	var daylight := smoothstep(-0.16, 0.8, solar_phase)
	var twilight := 1.0 - clampf(absf(solar_phase) / 0.8, 0.0, 1.0)
	_update_city_night_lights(daylight)
	_update_highway_lights(daylight)
	var sun_elevation := solar_phase * 68.0
	# One continuous 24-hour azimuth is shared by the directional light and
	# celestial meshes; the sun continues below the horizon behind the world.
	var sun_azimuth := -105.0 + fposmod(game_time_hours - 6.0, 24.0) * 15.0

	var weather_sun_multiplier := 1.0
	match current_weather:
		"rain":
			weather_sun_multiplier = 0.62
		"snow":
			weather_sun_multiplier = 0.88
		"fog":
			weather_sun_multiplier = 0.74
	_key_light.rotation_degrees = Vector3(-sun_elevation, sun_azimuth, 0.0)
	_key_light.light_energy = lerpf(0.015, 1.15, daylight) * weather_sun_multiplier
	_key_light.light_color = TWILIGHT_SUN_COLOR.lerp(DAY_SUN_COLOR, daylight)
	_key_light.light_color = _key_light.light_color.lerp(TWILIGHT_SUN_COLOR, twilight * 0.72)
	_key_light.shadow_enabled = true

	if is_instance_valid(_fill_light):
		_fill_light.light_energy = lerpf(0.10, 0.34, daylight) * weather_sun_multiplier
		_fill_light.shadow_enabled = false

	var top_color := NIGHT_SKY_TOP.lerp(DAY_SKY_TOP, daylight)
	var horizon_color := NIGHT_SKY_HORIZON.lerp(DAY_SKY_HORIZON, daylight)
	horizon_color = horizon_color.lerp(TWILIGHT_HORIZON, twilight * 0.95)
	top_color = top_color.lerp(TWILIGHT_SKY_TOP, twilight * 0.58)
	match current_weather:
		"rain":
			top_color = top_color.lerp(Color("#536579"), 0.48)
			horizon_color = horizon_color.lerp(Color("#8A9AA8"), 0.42)
		"snow":
			top_color = top_color.lerp(Color("#9FB8CC"), 0.26)
			horizon_color = horizon_color.lerp(Color("#C5D6E1"), 0.30)
		"fog":
			top_color = top_color.lerp(Color("#7C8C98"), 0.36)
			horizon_color = horizon_color.lerp(Color("#B7C2C8"), 0.48)
	_sky_material.sky_top_color = top_color
	_sky_material.sky_horizon_color = horizon_color
	# Keep the lower hemisphere darker than the sky horizon so the coastal
	# skyline retains a clear silhouette without a detached gray ground band.
	_sky_material.ground_horizon_color = horizon_color.darkened(0.22)
	_sky_material.ground_bottom_color = NIGHT_SKY_TOP.lerp(Color("#15283A"), daylight)
	_sky_material.sky_energy_multiplier = lerpf(0.76, 0.84, daylight)
	# ProceduralSkyMaterial composites sky_cover into the sky dome. Without
	# time-of-day modulation its bright cloud texels lift the midnight sky
	# toward daylight and erase the dark-blue pixel range in WebGL.
	_sky_material.sky_cover_modulate = Color(0.10, 0.14, 0.22, 1.0).lerp(Color.WHITE, daylight)
	_sky_material.ground_energy_multiplier = lerpf(0.34, 0.42, daylight)
	_sky_material.sky_curve = 0.22
	_sky_material.ground_curve = 0.08
	# Preserve the cloud-density texture generated by WorldPresentation.
	# Its RGB stores cloud density (including black clear-sky texels) with
	# opaque alpha, so Compatibility can composite clouds without a white wash.
	_environment.ambient_light_source = Environment.AMBIENT_SOURCE_SKY
	var ambient_energy := lerpf(0.22, 0.72, daylight)
	match current_weather:
		"rain":
			ambient_energy *= 0.78
		"snow":
			ambient_energy *= 0.94
		"fog":
			ambient_energy *= 0.82
	# Ambient illumination is sampled from the active Sky, not a separately
	# assigned flat color. This keeps scene lighting synchronized with sky color.
	_environment.ambient_light_source = Environment.AMBIENT_SOURCE_SKY
	_environment.ambient_light_sky_contribution = 1.0
	_environment.ambient_light_energy = ambient_energy
	_environment.background_mode = Environment.BG_SKY
	_environment.fog_light_color = horizon_color.darkened(0.10)
	if is_instance_valid(_celestial_visuals):
		_celestial_visuals.call("update_time_of_day", game_time_hours, daylight, twilight)
	var weather_fog_boost := float(_weather_effects.get("fog_density_boost")) if is_instance_valid(_weather_effects) else 0.0
	_environment.fog_density = lerpf(0.00028, 0.00020, daylight) + weather_fog_boost
	# Publish one authoritative runtime snapshot for the browser visual gate.
	# Use the browser's global execution context explicitly: the default
	# JavaScriptBridge.eval context is local to the engine callback and does not
	# reliably expose assignments on the iframe window to Playwright.
	if OS.has_feature("web") and not _weather_acceptance_state_published:
		var rain_emitting := false
		var snow_emitting := false
		if is_instance_valid(_weather_effects):
			var rain_particles := _weather_effects.get_node_or_null("RainParticles") as CPUParticles3D
			var snow_particles := _weather_effects.get_node_or_null("SnowParticles") as CPUParticles3D
			rain_emitting = is_instance_valid(rain_particles) and rain_particles.emitting
			snow_emitting = is_instance_valid(snow_particles) and snow_particles.emitting
		var weather_state := {
			"weather": current_weather,
			"rain_emitting": rain_emitting,
			"snow_emitting": snow_emitting,
			"fog_density": _environment.fog_density
		}
		# Publish on every WebGL build, not only after a second URL query check.
		# This keeps the browser acceptance probe independent from URL parsing.
		JavaScriptBridge.eval("window.__mshinWeatherState = " + JSON.stringify(weather_state) + ";", true)
		_weather_acceptance_state_published = true
