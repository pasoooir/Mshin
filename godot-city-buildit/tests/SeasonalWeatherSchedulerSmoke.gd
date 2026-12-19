extends SceneTree

const WeatherManagerScript = preload("res://scripts/autoload/DayNightWeatherManager.gd")
const WorldPresentationScript = preload("res://scripts/world/WorldPresentation.gd")
const RoadSystemScript = preload("res://scripts/systems/RoadSystem.gd")

var _failed := false


func _initialize() -> void:
	var manager = WeatherManagerScript.new()
	manager.weather_random_seed = 73191
	manager._initialize_weather_rng()

	manager.calendar_start_month = 12
	manager.calendar_start_day = 20
	manager._calendar_day_index = 0
	_assert(manager.is_christmas_period(), "December 20 must start the Christmas weather window")
	manager._calendar_day_index = 12
	_assert(int(manager.get_calendar_date().month) == 1 and int(manager.get_calendar_date().day) == 1, "Christmas calendar must roll into January correctly")
	manager._calendar_day_index = 0
	_assert(int(manager.get_weather_weights()["snow"]) == 50, "Christmas snowfall weight must be 50 percent")
	_assert(int(manager.get_weather_weights()["rain"]) == 10, "Christmas rain weight must be 10 percent")

	manager.calendar_start_month = 1
	manager.calendar_start_day = 1
	manager._calendar_day_index = 30
	_assert(int(manager.get_weather_weights()["snow"]) == 30, "Winter snowfall weight must be 30 percent")

	manager.calendar_start_month = 9
	manager.calendar_start_day = 1
	manager._calendar_day_index = 0
	var autumn_weights: Dictionary = manager.get_weather_weights()
	_assert(int(autumn_weights["clear"]) == 65 and int(autumn_weights["rain"]) == 32, "Autumn weights must be 65/32")
	_assert(float(autumn_weights["snow"]) == 0.0, "Snow must be disabled above the temperature threshold")
	manager.calendar_start_month = 11
	manager.calendar_start_day = 1
	var late_autumn_weights: Dictionary = manager.get_weather_weights()
	_assert(int(late_autumn_weights["snow"]) == 3, "Late autumn must retain its 3 percent snow weight when cold enough")

	manager.calendar_start_month = 6
	manager.calendar_start_day = 1
	manager._calendar_day_index = 0
	var normal_weights: Dictionary = manager.get_weather_weights()
	_assert(int(normal_weights["clear"]) == 72 and int(normal_weights["rain"]) == 23, "Normal-season weights must be 72/23")
	_assert(float(normal_weights["snow"]) == 0.0, "Warm-season snow must be disabled")
	manager.calendar_start_month = 3
	manager.calendar_start_day = 1
	_assert(int(manager.get_weather_weights()["snow"]) == 5, "Cold early spring must permit the normal 5 percent snow weight")

	var first_rng := RandomNumberGenerator.new()
	var second_rng := RandomNumberGenerator.new()
	first_rng.seed = 123456
	second_rng.seed = 123456
	for index in range(64):
		_assert(manager.choose_weather_for_current_season(first_rng) == manager.choose_weather_for_current_season(second_rng), "Injected seeds must produce deterministic weather choices")

	manager.calendar_start_month = 12
	manager.calendar_start_day = 20
	manager._calendar_day_index = 0
	var snow_duration_verified := false
	for seed in range(1, 200):
		manager._weather_rng.seed = seed
		manager._simulation_elapsed_hours = 100.0
		manager._rain_cooldown_until = 0.0
		manager._snow_cooldown_until = 0.0
		manager._consecutive_snow_events = 0
		manager._consecutive_rain_events = 0
		manager._weather_phase = "clear"
		manager._weather_transition_target = ""
		manager._schedule_next_weather_event()
		if manager._weather_transition_target == "snow":
			manager._simulation_elapsed_hours = manager._weather_transition_end_hours
			manager._update_weather_scheduler(0.01)
			var duration := manager._weather_event_end_hours - manager._simulation_elapsed_hours
			_assert(duration >= 6.0 and duration <= 14.0, "Snow event duration must be randomized within 6–14 game hours")
			snow_duration_verified = true
			break
	_assert(snow_duration_verified, "A seeded Christmas snow event must be reachable")

	manager.calendar_start_month = 6
	manager._calendar_day_index = 0
	var rain_duration_verified := false
	for seed in range(1, 200):
		manager._weather_rng.seed = seed
		manager._simulation_elapsed_hours = 300.0
		manager._rain_cooldown_until = 0.0
		manager._snow_cooldown_until = 0.0
		manager._consecutive_snow_events = 0
		manager._consecutive_rain_events = 0
		manager._weather_phase = "clear"
		manager._weather_transition_target = ""
		manager._schedule_next_weather_event()
		if manager._weather_transition_target == "rain":
			manager._simulation_elapsed_hours = manager._weather_transition_end_hours
			manager._update_weather_scheduler(0.01)
			var duration := manager._weather_event_end_hours - manager._simulation_elapsed_hours
			_assert(duration >= 5.0 and duration <= 12.0, "Rain event duration must be randomized within 5–12 game hours")
			rain_duration_verified = true
			break
	_assert(rain_duration_verified, "A seeded warm-season rain event must be reachable")

	# A rain event must fade through cloudy weather before returning to clear.
	manager.calendar_start_month = 6
	manager._calendar_day_index = 0
	manager._weather_phase = "rain"
	manager._simulation_elapsed_hours = 100.0
	manager._weather_event_end_hours = 100.0
	manager._weather_transition_end_hours = -1.0
	manager._update_weather_scheduler(0.01)
	_assert(manager._weather_phase == "cloudy" and manager.current_weather == "cloudy", "Rain must transition through cloudy weather")
	manager._simulation_elapsed_hours = manager._weather_transition_end_hours
	manager._update_weather_scheduler(0.01)
	_assert(manager._weather_phase == "clear" and manager.current_weather == "clear", "Cloudy weather must fade back to clear")

	# Rain cooldown and consecutive-event limits must prevent immediate repeats.
	manager._simulation_elapsed_hours = 150.0
	manager._rain_cooldown_until = 1000.0
	var rain_cooldown_respected := true
	for seed in range(1, 80):
		manager._weather_rng.seed = seed
		manager._weather_phase = "clear"
		manager._weather_transition_target = ""
		manager._schedule_next_weather_event()
		if manager._weather_transition_target == "rain":
			rain_cooldown_respected = false
	_assert(rain_cooldown_respected, "Rain cooldown must block all precipitation until the clear interval expires")
	manager._rain_cooldown_until = 0.0
	manager._consecutive_rain_events = 2
	var rain_streak_limit_respected := true
	for seed in range(1, 80):
		manager._weather_rng.seed = seed
		manager._weather_phase = "clear"
		manager._weather_transition_target = ""
		manager._schedule_next_weather_event()
		if manager._weather_transition_target == "rain":
			rain_streak_limit_respected = false
	_assert(rain_streak_limit_respected, "No more than two consecutive rain events may be scheduled")

	manager._weather_phase = "snow"
	manager._simulation_elapsed_hours = 500.0
	manager._weather_event_end_hours = 900.0
	manager._precipitation_intensity = 1.0
	manager._snow_cover = 0.0
	manager._update_weather_scheduler(1.0)
	_assert(manager._snow_cover > 0.0, "Snow coverage must increase during snowfall")
	var saved_state: Dictionary = manager.to_save_dict()
	var restored = WeatherManagerScript.new()
	restored.from_save_dict(saved_state)
	_assert(is_equal_approx(restored._snow_cover, manager._snow_cover), "Snow coverage must survive save/load")
	_assert(int(restored._weather_rng.state) == int(manager._weather_rng.state), "Random generator state must survive save/load")

	restored.calendar_start_month = 6
	restored._calendar_day_index = 0
	restored._weather_phase = "clear"
	var snow_before_melt := restored._snow_cover
	restored._update_weather_scheduler(1.0)
	_assert(restored._snow_cover < snow_before_melt, "Snow must melt gradually in warm clear weather")

	var roads = RoadSystemScript.new()
	roads.call("set_snow_coverage", 0.65)
	var sidewalk_material: StandardMaterial3D = roads.call("get_shared_sidewalk_material")
	_assert(sidewalk_material.albedo_color != Color.WHITE, "Sidewalk material must receive persistent snow coverage")
	roads.free()

	var presentation: Node = WorldPresentationScript.new()
	var terrain_material := StandardMaterial3D.new()
	var water_material: ShaderMaterial = presentation.call("_create_water_material")
	presentation.set("_terrain_material", terrain_material)
	presentation.set("_water_material", water_material)
	presentation.call("set_snow_coverage", 0.65)
	_assert(terrain_material.albedo_color.r > Color("#4A7C59").r, "Terrain must visually reflect accumulated snow")
	_assert(water_material.get_shader_parameter("weather_tint") == Vector3.ONE, "Snow coverage must not tint ocean water")
	presentation.free()
	manager.free()
	restored.free()
	if _failed:
		quit(1)
	else:
		print("[SeasonalWeatherSchedulerSmoke] PASS")
		quit(0)


func _assert(condition: bool, message: String) -> void:
	if not condition:
		push_error("[SeasonalWeatherSchedulerSmoke] " + message)
		_failed = true
