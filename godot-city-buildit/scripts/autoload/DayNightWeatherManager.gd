extends Node

## Lightweight, Compatibility-renderer-safe time-of-day controller.
## Weather effects are created lazily after the production world environment is ready.

@export_range(120.0, 1200.0, 30.0) var cycle_duration_seconds: float = 600.0
@export var cycle_enabled: bool = true
@export_range(0.0, 24.0, 0.25) var game_time_hours: float = 12.0
@export_group("Seasonal weather scheduler")
@export var weather_scheduler_enabled: bool = true
@export var weather_random_seed: int = 0
@export_range(3.0, 24.0, 1.0) var minimum_event_gap_hours: float = 6.0
@export_range(0.1, 2.0, 0.1) var transition_duration_hours: float = 0.5
@export_range(0.0, 1.0, 0.01) var snow_accumulation_per_hour: float = 0.045
@export_range(0.0, 0.1, 0.001) var snow_melt_per_hour: float = 0.004
@export var calendar_start_month: int = 1
@export var calendar_start_day: int = 1
@export_group("Seasonal weather weights")
@export_range(0.0, 100.0, 1.0) var normal_clear_weight := 72.0
@export_range(0.0, 100.0, 1.0) var normal_rain_weight := 23.0
@export_range(0.0, 100.0, 1.0) var normal_snow_weight := 5.0
@export_range(0.0, 100.0, 1.0) var autumn_clear_weight := 65.0
@export_range(0.0, 100.0, 1.0) var autumn_rain_weight := 32.0
@export_range(0.0, 100.0, 1.0) var autumn_snow_weight := 3.0
@export_range(0.0, 100.0, 1.0) var winter_clear_weight := 55.0
@export_range(0.0, 100.0, 1.0) var winter_rain_weight := 15.0
@export_range(0.0, 100.0, 1.0) var winter_snow_weight := 30.0
@export_range(0.0, 100.0, 1.0) var christmas_clear_weight := 40.0
@export_range(0.0, 100.0, 1.0) var christmas_rain_weight := 10.0
@export_range(0.0, 100.0, 1.0) var christmas_snow_weight := 50.0
@export_group("Precipitation timing")
@export_range(1.0, 24.0, 0.5) var rain_min_duration_hours := 5.0
@export_range(1.0, 24.0, 0.5) var rain_max_duration_hours := 12.0
@export_range(1.0, 36.0, 0.5) var snow_min_duration_hours := 6.0
@export_range(1.0, 36.0, 0.5) var snow_max_duration_hours := 14.0
@export_range(1.0, 48.0, 1.0) var rain_clear_cooldown_hours := 18.0
@export_range(1.0, 72.0, 1.0) var snow_event_cooldown_hours := 24.0
@export_range(1, 5, 1) var maximum_consecutive_rain_events := 2
@export_range(1, 5, 1) var maximum_consecutive_snow_events := 2
@export_range(-5.0, 10.0, 0.5) var snow_temperature_threshold_c := 2.5

const INITIAL_WEATHER_CHECK_MIN_HOURS := 2.0
const INITIAL_WEATHER_CHECK_MAX_HOURS := 4.0
const MAX_RESTORED_CLEAR_WAIT_HOURS := 8.0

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
var _weather_acceptance_override_active := false
var _weather_rng := RandomNumberGenerator.new()
var _weather_rng_initialized := false
var _simulation_elapsed_hours := 0.0
var _next_weather_check_hours := 18.0
var _weather_event_end_hours := -1.0
var _weather_transition_end_hours := -1.0
var _weather_transition_target := ""
var _weather_phase := "clear"
var _last_event_type := ""
var _consecutive_rain_events := 0
var _consecutive_snow_events := 0
var _rain_cooldown_until := 0.0
var _snow_cooldown_until := 0.0
var _snow_cover := 0.0
var _acceptance_snow_cover_override := -1.0
var _precipitation_intensity := 0.0
var _calendar_day_index := 0
var _calendar_start_year := 2026
var _last_published_snow_bucket := -1
var _weather_visual_from := "clear"
var _weather_visual_blend := 1.0
var _weather_visual_tween: Tween
signal weather_changed(weather: String)

func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	_initialize_weather_rng()
	_schedule_initial_weather_check()
	# Optional deterministic WebGL capture override used by visual acceptance:
	# ?mshin_time=6 (sunrise), 12 (noon), 18 (sunset), or 0 (midnight).
	# Normal players keep the standard automatic day/night cycle.
	if OS.has_feature("web"):
		var requested_time: Variant = JavaScriptBridge.eval("new URLSearchParams(window.location.search).get('mshin_time')", true)
		if requested_time is String and requested_time.is_valid_float():
			_weather_acceptance_override_active = true
			game_time_hours = fposmod(float(requested_time), 24.0)
			cycle_enabled = false
		# Deterministic weather selection is restricted to explicit browser
		# acceptance URLs. Normal game sessions retain the clear default.
		var requested_weather: Variant = JavaScriptBridge.eval("new URLSearchParams(window.location.search).get('mshin_weather')", true)
		if requested_weather is String and ["clear", "rain", "snow", "fog"].has(requested_weather.to_lower()):
			_weather_acceptance_override_active = true
			current_weather = requested_weather.to_lower()
			_weather_phase = current_weather if current_weather in ["rain", "snow"] else ("cloudy" if current_weather == "fog" else "clear")
			weather_scheduler_enabled = false
		var requested_snow_cover: Variant = JavaScriptBridge.eval("new URLSearchParams(window.location.search).get('mshin_snow_cover')", true)
		if requested_snow_cover is String and requested_snow_cover.is_valid_float():
			_weather_acceptance_override_active = true
			_snow_cover = clampf(float(requested_snow_cover), 0.0, 1.0)
			_acceptance_snow_cover_override = _snow_cover
		var requested_intensity: Variant = JavaScriptBridge.eval("new URLSearchParams(window.location.search).get('mshin_precipitation_intensity')", true)
		if requested_intensity is String and requested_intensity.is_valid_float():
			_weather_acceptance_override_active = true
			_precipitation_intensity = clampf(float(requested_intensity), 0.0, 1.0)
		var snow_accumulation_acceptance: Variant = JavaScriptBridge.eval("new URLSearchParams(window.location.search).get('mshin_snow_accumulation_acceptance')", true)
		if snow_accumulation_acceptance == "1":
			_weather_acceptance_override_active = true
			cycle_enabled = true
			calendar_start_month = 12
			calendar_start_day = 20
			_snow_cover = 0.0
			_weather_phase = "snow"
			current_weather = "snow"
			_precipitation_intensity = 0.70
			snow_accumulation_per_hour = 0.60
			_weather_event_end_hours = _simulation_elapsed_hours + 10.0
			_weather_transition_end_hours = -1.0
			_weather_transition_target = ""
			_next_weather_check_hours = _simulation_elapsed_hours + 1000.0
		var snow_melt_acceptance: Variant = JavaScriptBridge.eval("new URLSearchParams(window.location.search).get('mshin_snow_melt_acceptance')", true)
		if snow_melt_acceptance == "1":
			_weather_acceptance_override_active = true
			cycle_enabled = true
			calendar_start_month = 6
			calendar_start_day = 1
			_snow_cover = 0.65
			_weather_phase = "clear"
			current_weather = "clear"
			_precipitation_intensity = 0.0
			snow_melt_per_hour = 0.03
			_weather_event_end_hours = -1.0
			_weather_transition_end_hours = -1.0
			_weather_transition_target = ""
			_next_weather_check_hours = _simulation_elapsed_hours + 1000.0
	call_deferred("_try_bind_scene")

func _process(delta: float) -> void:
	var simulation_delta_hours := delta * 24.0 / maxf(cycle_duration_seconds, 1.0) if cycle_enabled else 0.0
	if cycle_enabled:
		var previous_hour := game_time_hours
		game_time_hours = fposmod(game_time_hours + simulation_delta_hours, 24.0)
		_simulation_elapsed_hours += simulation_delta_hours
		if game_time_hours < previous_hour:
			_calendar_day_index += 1
		if weather_scheduler_enabled:
			_update_weather_scheduler(simulation_delta_hours)
			_publish_snow_coverage()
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
	_publish_snow_coverage()
	_apply_weather_effects(current_weather)
	_apply_time_of_day()
	# The world presentation can finish its terrain/material setup after the
	# autoload first binds. Re-publish once deferred so persisted snow is never
	# lost to an early material-not-ready call.
	_last_published_snow_bucket = -1
	call_deferred("_publish_snow_coverage")
	return true

func initialize_optional_celestial_visuals() -> void:
	if DisplayServer.get_name() == "headless" or is_instance_valid(_celestial_visuals):
		return

	# The city bootstrap can reach its geometry-ready boundary before this
	# autoload has successfully bound to WorldEnvironment. A one-shot bind
	# here used to silently skip the moon and stars for the entire session.
	# Wait briefly for the live scene contract, retrying the same bind path.
	var tree := get_tree()
	for attempt in range(180):
		if is_system_bound() and is_instance_valid(_scene_root):
			break
		_try_bind_scene()
		if is_system_bound() and is_instance_valid(_scene_root):
			break
		if tree == null or not is_instance_valid(tree):
			return
		await tree.process_frame

	if not is_system_bound() or not is_instance_valid(_scene_root):
		push_warning("[DayNightWeatherManager] Celestial visuals deferred: world environment did not become ready.")
		return

	var celestial_script := load("res://scripts/world/CelestialVisuals.gd") as Script
	if celestial_script == null:
		push_warning("[DayNightWeatherManager] Celestial visuals could not be loaded after city reveal.")
		return
	_celestial_visuals = celestial_script.new() as Node
	if not is_instance_valid(_celestial_visuals):
		push_warning("[DayNightWeatherManager] Celestial visuals instance could not be created.")
		return
	_celestial_visuals.name = "CelestialVisuals"
	_scene_root.add_child(_celestial_visuals)
	_celestial_visuals.call("configure", _scene_root)
	_apply_time_of_day()
	print("[DayNightWeatherManager] Optional celestial visuals initialized; time=%.2f bound=%s camera=%s" % [
		game_time_hours,
		is_system_bound(),
		is_instance_valid(_scene_root.find_child("Camera3D", true, false))
	])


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
	if not ["clear", "cloudy", "rain", "snow", "fog"].has(normalized):
		return false
	if normalized != current_weather:
		_weather_visual_from = current_weather
		_weather_visual_blend = 0.0 if is_inside_tree() else 1.0
		if is_inside_tree():
			if is_instance_valid(_weather_visual_tween) and _weather_visual_tween.is_running():
				_weather_visual_tween.kill()
			_weather_visual_tween = create_tween()
			var transition_seconds := maxf(1.0, cycle_duration_seconds * transition_duration_hours / 24.0)
			_weather_visual_tween.tween_property(self, "_weather_visual_blend", 1.0, transition_seconds)
	current_weather = normalized
	_apply_weather_surface_state(normalized)
	if is_system_bound():
		_apply_weather_effects(normalized)
	weather_changed.emit(normalized)
	return true

func _schedule_initial_weather_check() -> void:
	_next_weather_check_hours = _simulation_elapsed_hours + _weather_rng.randf_range(INITIAL_WEATHER_CHECK_MIN_HOURS, INITIAL_WEATHER_CHECK_MAX_HOURS)


func _initialize_weather_rng() -> void:
	if _weather_rng_initialized:
		return
	if weather_random_seed == 0:
		_weather_rng.randomize()
	else:
		_weather_rng.seed = weather_random_seed
	_weather_rng_initialized = true


func get_calendar_date() -> Dictionary:
	var month_lengths := [31, 28, 31, 30, 31, 30, 31, 31, 30, 31, 30, 31]
	var day_of_year := posmod(_calendar_day_index, 365)
	var start_month := clampi(calendar_start_month, 1, 12)
	var start_day := clampi(calendar_start_day, 1, month_lengths[start_month - 1])
	var start_ordinal := start_day - 1
	for month_index in range(start_month - 1):
		start_ordinal += month_lengths[month_index]
	var month := start_month
	var day := start_day
	var remaining := day_of_year
	while remaining > 0:
		day += 1
		if day > month_lengths[month - 1]:
			day = 1
			month = month % 12 + 1
		remaining -= 1
	return {"year": _calendar_start_year + int((start_ordinal + _calendar_day_index) / 365), "month": month, "day": day}


func is_christmas_period() -> bool:
	var date := get_calendar_date()
	var month := int(date.month)
	var day := int(date.day)
	return (month == 12 and day >= 20) or (month == 1 and day <= 5)


func get_seasonal_temperature_c() -> float:
	var month := int(get_calendar_date().month)
	match month:
		12, 1, 2:
			return -1.0
		3:
			return 2.0
		10:
			return 2.0
		11:
			return 0.5
		4, 5, 9:
			return 14.0
		6, 7, 8:
			return 22.0
		_:
			return 17.0


func get_weather_weights() -> Dictionary:
	var month := int(get_calendar_date().month)
	var temperature := get_seasonal_temperature_c()
	var weights := {"clear": normal_clear_weight, "rain": normal_rain_weight, "snow": normal_snow_weight}
	if month in [9, 10, 11]:
		weights = {"clear": autumn_clear_weight, "rain": autumn_rain_weight, "snow": autumn_snow_weight}
	if month in [12, 1, 2]:
		weights = {"clear": winter_clear_weight, "rain": winter_rain_weight, "snow": winter_snow_weight}
	if is_christmas_period():
		weights = {"clear": christmas_clear_weight, "rain": christmas_rain_weight, "snow": christmas_snow_weight}
	if temperature > snow_temperature_threshold_c:
		weights["snow"] = 0.0
	return weights


func choose_weather_for_current_season(rng: RandomNumberGenerator = null) -> String:
	var source := _weather_rng if rng == null else rng
	var weights := get_weather_weights()
	var total := float(weights["clear"]) + float(weights["rain"]) + float(weights["snow"])
	if total <= 0.0:
		return "clear"
	var roll := source.randf() * total
	if roll < float(weights["clear"]):
		return "clear"
	roll -= float(weights["clear"])
	if roll < float(weights["rain"]):
		return "rain"
	return "snow"


func _update_weather_scheduler(delta_hours: float) -> void:
	if delta_hours <= 0.0:
		return
	if _weather_transition_end_hours >= 0.0 and _simulation_elapsed_hours >= _weather_transition_end_hours:
		_weather_transition_end_hours = -1.0
		var target := _weather_transition_target
		_weather_transition_target = ""
		if target == "clear":
			_weather_phase = "clear"
			set_weather("clear")
		elif target in ["rain", "snow"]:
			_weather_phase = target
			set_weather(target)
			if target == "snow" and is_christmas_period():
				_precipitation_intensity = _weather_rng.randf_range(0.45, 0.72)
			else:
				_precipitation_intensity = _weather_rng.randf_range(0.25, 0.55)
			if _weather_rng.randf() < 0.10:
				_precipitation_intensity = _weather_rng.randf_range(0.78, 1.0)
			if is_instance_valid(_weather_effects) and _weather_effects.has_method("set_intensity"):
				_weather_effects.call("set_intensity", _precipitation_intensity)
			_weather_event_end_hours = _simulation_elapsed_hours + (_weather_rng.randf_range(rain_min_duration_hours, rain_max_duration_hours) if target == "rain" else _weather_rng.randf_range(snow_min_duration_hours, snow_max_duration_hours))
			if target == "rain":
				_rain_cooldown_until = _weather_event_end_hours + rain_clear_cooldown_hours
				_consecutive_rain_events += 1
				_consecutive_snow_events = 0
			else:
				_snow_cooldown_until = _weather_event_end_hours + snow_event_cooldown_hours
				_consecutive_snow_events += 1
				_consecutive_rain_events = 0
			_last_event_type = target
		elif target == "cloudy_end":
			_weather_phase = "cloudy"
			set_weather("cloudy")
			_weather_transition_target = "clear"
			_weather_transition_end_hours = _simulation_elapsed_hours + transition_duration_hours
	if _weather_phase in ["rain", "snow"]:
		if _weather_phase == "snow":
			_snow_cover = clampf(_snow_cover + snow_accumulation_per_hour * _precipitation_intensity * delta_hours, 0.0, 1.0)
		if _simulation_elapsed_hours >= _weather_event_end_hours:
			_weather_phase = "cloudy"
			set_weather("cloudy")
			_weather_event_end_hours = -1.0
			_weather_transition_target = "clear"
			_weather_transition_end_hours = _simulation_elapsed_hours + transition_duration_hours
	if _weather_phase != "snow":
		var temperature := get_seasonal_temperature_c()
		var daylight_factor := 1.0 if not is_night_time() else 0.45
		var melt_rate := snow_melt_per_hour * maxf(0.0, (temperature + 2.0) / 8.0) * daylight_factor
		_snow_cover = maxf(0.0, _snow_cover - melt_rate * delta_hours)
	if _weather_phase in ["clear", "cloudy"] and _simulation_elapsed_hours >= _next_weather_check_hours:
		_schedule_next_weather_event()


func _schedule_next_weather_event() -> void:
	var selected := choose_weather_for_current_season()
	if selected in ["rain", "snow"] and _simulation_elapsed_hours < _rain_cooldown_until:
		selected = "clear"
	if selected == "rain" and _consecutive_rain_events >= maximum_consecutive_rain_events:
		selected = "clear"
	if selected == "snow" and (_simulation_elapsed_hours < _snow_cooldown_until or _consecutive_snow_events >= maximum_consecutive_snow_events or get_seasonal_temperature_c() > snow_temperature_threshold_c):
		selected = "clear"
	_next_weather_check_hours = _simulation_elapsed_hours + _weather_rng.randf_range(minimum_event_gap_hours, maxf(minimum_event_gap_hours + 1.0, minimum_event_gap_hours * 2.0))
	if selected == "clear":
		_consecutive_rain_events = 0
		_consecutive_snow_events = 0
		if _weather_phase == "cloudy":
			_weather_phase = "clear"
			set_weather("clear")
		return
	_weather_phase = "cloudy"
	set_weather("cloudy")
	_weather_transition_target = selected
	_weather_transition_end_hours = _simulation_elapsed_hours + transition_duration_hours


func get_snow_coverage() -> float:
	return _snow_cover


func _publish_snow_coverage() -> void:
	var bucket := int(round(_snow_cover * 100.0))
	if bucket == _last_published_snow_bucket:
		return
	_last_published_snow_bucket = bucket
	if not is_instance_valid(_scene_root):
		return
	var coastal_biome := _scene_root.get_node_or_null("World/WorldPresentation/CoastalBiome")
	if is_instance_valid(coastal_biome) and coastal_biome.has_method("set_snow_coverage"):
		coastal_biome.call("set_snow_coverage", _snow_cover)
	var foliage := _scene_root.find_child("LockedLandFoliage", true, false)
	if is_instance_valid(foliage) and foliage.has_method("set_snow_coverage"):
		foliage.call("set_snow_coverage", _snow_cover)
	for building in BuildManager.buildings.values():
		if is_instance_valid(building) and building.has_method("set_snow_coverage"):
			building.call("set_snow_coverage", _snow_cover)
	var road_system := _scene_root.get_node_or_null("World/RoadSystem")
	if is_instance_valid(road_system) and road_system.has_method("set_snow_coverage"):
		road_system.call("set_snow_coverage", _snow_cover)
	var presentation := _scene_root.get_node_or_null("World/WorldPresentation")
	if is_instance_valid(presentation) and presentation.has_method("set_snow_coverage"):
		presentation.call("set_snow_coverage", _snow_cover)
	if OS.has_feature("web") and _weather_acceptance_state_published:
		JavaScriptBridge.eval("if (window.__mshinWeatherState) window.__mshinWeatherState.snow_cover = " + str(_snow_cover) + ";", true)


func to_save_dict() -> Dictionary:
	return {
		"simulation_elapsed_hours": _simulation_elapsed_hours,
		"game_time_hours": game_time_hours,
		"calendar_day_index": _calendar_day_index,
		"weather_phase": _weather_phase,
		"weather": current_weather,
		"next_weather_check_hours": _next_weather_check_hours,
		"weather_event_end_hours": _weather_event_end_hours,
		"weather_transition_end_hours": _weather_transition_end_hours,
		"weather_transition_target": _weather_transition_target,
		"last_event_type": _last_event_type,
		"consecutive_rain_events": _consecutive_rain_events,
		"consecutive_snow_events": _consecutive_snow_events,
		"rain_cooldown_until": _rain_cooldown_until,
		"snow_cooldown_until": _snow_cooldown_until,
		"snow_cover": _snow_cover,
		"precipitation_intensity": _precipitation_intensity,
		"rng_state": _weather_rng.state
	}


func from_save_dict(data: Dictionary) -> void:
	if data.is_empty():
		return
	if _weather_acceptance_override_active:
		# Browser acceptance query values must win over the persisted city clock
		# and weather snapshot so each screenshot exercises its requested state.
		_apply_weather_surface_state(current_weather)
		_publish_snow_coverage()
		_apply_weather_effects(current_weather)
		return
	_simulation_elapsed_hours = maxf(0.0, float(data.get("simulation_elapsed_hours", 0.0)))
	game_time_hours = fposmod(float(data.get("game_time_hours", game_time_hours)), 24.0)
	_calendar_day_index = maxi(0, int(data.get("calendar_day_index", 0)))
	_weather_phase = str(data.get("weather_phase", "clear"))
	current_weather = str(data.get("weather", "clear"))
	_next_weather_check_hours = float(data.get("next_weather_check_hours", _simulation_elapsed_hours + 24.0))
	_weather_event_end_hours = float(data.get("weather_event_end_hours", -1.0))
	_weather_transition_end_hours = float(data.get("weather_transition_end_hours", -1.0))
	_weather_transition_target = str(data.get("weather_transition_target", ""))
	_last_event_type = str(data.get("last_event_type", ""))
	_consecutive_rain_events = clampi(int(data.get("consecutive_rain_events", 0)), 0, 2)
	_consecutive_snow_events = clampi(int(data.get("consecutive_snow_events", 0)), 0, 2)
	_rain_cooldown_until = float(data.get("rain_cooldown_until", 0.0))
	_snow_cooldown_until = float(data.get("snow_cooldown_until", 0.0))
	_snow_cover = _acceptance_snow_cover_override if _acceptance_snow_cover_override >= 0.0 else clampf(float(data.get("snow_cover", 0.0)), 0.0, 1.0)
	_precipitation_intensity = clampf(float(data.get("precipitation_intensity", 0.0)), 0.0, 1.0)
	_weather_rng.state = int(data.get("rng_state", _weather_rng.state))
	_normalize_restored_weather_schedule()
	_weather_visual_from = current_weather
	_weather_visual_blend = 1.0
	_last_published_snow_bucket = -1
	_apply_weather_surface_state(current_weather)
	_publish_snow_coverage()
	_apply_weather_effects(current_weather)


func _normalize_restored_weather_schedule() -> void:
	# Older saves could preserve a clear-sky timer dozens of simulated hours away.
	# Bound that stale wait so returning players still encounter seasonal weather.
	if _weather_phase not in ["clear", "cloudy"]:
		return
	if current_weather not in ["clear", "cloudy"]:
		return
	if _weather_transition_end_hours >= 0.0 or not _weather_transition_target.is_empty():
		return
	var remaining_hours := _next_weather_check_hours - _simulation_elapsed_hours
	if remaining_hours > MAX_RESTORED_CLEAR_WAIT_HOURS:
		_next_weather_check_hours = _simulation_elapsed_hours + MAX_RESTORED_CLEAR_WAIT_HOURS


func _apply_weather_effects(weather: String) -> void:
	if not is_system_bound():
		return
	if weather == "clear":
		if is_instance_valid(_weather_effects):
			_weather_effects.call("set_weather", weather)
		return
	if not is_instance_valid(_weather_effects):
		var weather_script := load("res://scripts/world/WeatherEffects.gd") as Script
		if weather_script == null:
			push_warning("[DayNightWeatherManager] Weather effects could not be loaded.")
			return
		_weather_effects = weather_script.new() as Node
		_weather_effects.name = "WeatherEffects"
		_scene_root.add_child(_weather_effects)
		_weather_effects.call("configure", _scene_root, _environment)
	_weather_effects.call("set_weather", weather)
	if weather in ["rain", "snow"] and _weather_effects.has_method("set_intensity"):
		var initial_intensity := _precipitation_intensity if _precipitation_intensity > 0.0 else 0.35
		_weather_effects.call("set_intensity", initial_intensity)

func _apply_weather_surface_state(weather: String) -> void:
	if not is_instance_valid(_scene_root):
		return
	var world := _scene_root.get_node_or_null("World")
	if not is_instance_valid(world):
		return
	var road_system := world.get_node_or_null("RoadSystem")
	if is_instance_valid(road_system) and road_system.has_method("set_weather_surface_state"):
		road_system.call("set_weather_surface_state", weather)
	if is_instance_valid(road_system) and road_system.has_method("set_snow_coverage"):
		road_system.call("set_snow_coverage", _snow_cover)
	var presentation := world.get_node_or_null("WorldPresentation")
	if is_instance_valid(presentation) and presentation.has_method("set_weather_surface_state"):
		presentation.call("set_weather_surface_state", weather, _snow_cover)


func _get_weather_sun_multiplier(weather: String) -> float:
	match weather:
		"rain":
			return 0.62
		"snow":
			return 0.88
		"cloudy":
			return 0.90
		"fog":
			return 0.74
		_:
			return 1.0


func _get_weather_ambient_multiplier(weather: String) -> float:
	match weather:
		"rain":
			return 0.78
		"snow":
			return 0.94
		"fog":
			return 0.82
		_:
			return 1.0


func _get_weather_sky_colors(weather: String, base_top: Color, base_horizon: Color) -> Dictionary:
	var top := base_top
	var horizon := base_horizon
	match weather:
		"cloudy":
			top = top.lerp(Color("#8498A8"), 0.18)
			horizon = horizon.lerp(Color("#B1C1CC"), 0.16)
		"rain":
			top = top.lerp(Color("#536579"), 0.48)
			horizon = horizon.lerp(Color("#8A9AA8"), 0.42)
		"snow":
			top = top.lerp(Color("#9FB8CC"), 0.26)
			horizon = horizon.lerp(Color("#C5D6E1"), 0.30)
		"fog":
			top = top.lerp(Color("#7C8C98"), 0.36)
			horizon = horizon.lerp(Color("#B7C2C8"), 0.48)
	return {"top": top, "horizon": horizon}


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

	var weather_sun_multiplier := lerpf(
		_get_weather_sun_multiplier(_weather_visual_from),
		_get_weather_sun_multiplier(current_weather),
		_weather_visual_blend
	)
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
	var from_sky := _get_weather_sky_colors(_weather_visual_from, top_color, horizon_color)
	var target_sky := _get_weather_sky_colors(current_weather, top_color, horizon_color)
	var from_top: Color = from_sky["top"]
	var target_top: Color = target_sky["top"]
	var from_horizon: Color = from_sky["horizon"]
	var target_horizon: Color = target_sky["horizon"]
	top_color = from_top.lerp(target_top, _weather_visual_blend)
	horizon_color = from_horizon.lerp(target_horizon, _weather_visual_blend)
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
	# Do not derive material illumination from the night sky itself. The
	# near-black midnight sky was also used as the ambient source, starving
	# lit foliage and the ocean shader of indirect light and crushing them to
	# black in GL Compatibility/WebGL. Keep the sky for the background while
	# using a controlled, cool ambient fill for the world surfaces.
	_environment.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	_environment.ambient_light_color = NIGHT_AMBIENT_COLOR.lerp(DAY_AMBIENT_COLOR, daylight)
	var ambient_energy := lerpf(0.58, 0.72, daylight)
	var ambient_weather_multiplier := lerpf(
		_get_weather_ambient_multiplier(_weather_visual_from),
		_get_weather_ambient_multiplier(current_weather),
		_weather_visual_blend
	)
	ambient_energy *= ambient_weather_multiplier
	_environment.ambient_light_sky_contribution = 0.0
	_environment.ambient_light_energy = ambient_energy
	_environment.background_mode = Environment.BG_SKY
	_environment.fog_light_color = horizon_color.darkened(0.10)
	if is_instance_valid(_celestial_visuals):
		_celestial_visuals.call("update_time_of_day", game_time_hours, daylight, twilight)
	var weather_fog_boost := float(_weather_effects.get("fog_density_boost")) if is_instance_valid(_weather_effects) else 0.0
	_environment.fog_density = lerpf(0.00028, 0.00020, daylight) + weather_fog_boost
	if OS.has_feature("web") and _weather_acceptance_override_active and _weather_acceptance_state_published:
		var fog_density_value := str(_environment.fog_density)
		var simulation_time_value := str(game_time_hours)
		JavaScriptBridge.eval("if (window.__mshinWeatherState) { window.__mshinWeatherState.fog_density = " + fog_density_value + "; window.__mshinWeatherState.game_time_hours = " + simulation_time_value + "; window.__mshinWeatherState.weather = '" + current_weather + "'; window.__mshinWeatherState.weather_phase = '" + _weather_phase + "'; }", true)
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
		var rain_particle_count := 0
		var snow_particle_count := 0
		if is_instance_valid(_weather_effects):
			var rain_particle_node := _weather_effects.get_node_or_null("RainParticles") as CPUParticles3D
			var snow_particle_node := _weather_effects.get_node_or_null("SnowParticles") as CPUParticles3D
			if is_instance_valid(rain_particle_node):
				rain_particle_count = rain_particle_node.amount
			if is_instance_valid(snow_particle_node):
				snow_particle_count = snow_particle_node.amount
		var precipitation_visuals: Dictionary = _weather_effects.call("get_visual_diagnostics") if is_instance_valid(_weather_effects) and _weather_effects.has_method("get_visual_diagnostics") else {}
		var weather_state := {
			"weather": current_weather,
			"game_time_hours": game_time_hours,
			"snow_cover": _snow_cover,
			"season_date": get_calendar_date(),
			"rain_emitting": rain_emitting,
			"snow_emitting": snow_emitting,
			"fog_density": _environment.fog_density,
			"precipitation_intensity": _precipitation_intensity,
			"weather_phase": _weather_phase,
			"rain_particle_count": rain_particle_count,
			"snow_particle_count": snow_particle_count,
			"precipitation_visuals": precipitation_visuals
		}
		# Publish on every WebGL build, not only after a second URL query check.
		# This keeps the browser acceptance probe independent from URL parsing.
		JavaScriptBridge.eval("window.__mshinWeatherState = " + JSON.stringify(weather_state) + ";", true)
		_weather_acceptance_state_published = true
