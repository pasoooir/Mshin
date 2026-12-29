extends SceneTree

var _failed := false


func _initialize() -> void:
	call_deferred("_run")


func _run() -> void:
	var manager: Variant = get_root().get_node_or_null("DayNightWeatherManager")
	_assert(manager != null, "DayNightWeatherManager autoload must be available to the smoke test")
	if manager == null:
		quit(1)
		return

	manager.set("weather_random_seed", 73191)
	manager.call("_initialize_weather_rng")
	manager.set("_simulation_elapsed_hours", 50.0)
	manager.call("_schedule_initial_weather_check")
	var initial_wait := float(manager.get("_next_weather_check_hours")) - float(manager.get("_simulation_elapsed_hours"))
	_assert(initial_wait >= 2.0 and initial_wait <= 4.0, "A new city must check seasonal weather within 2–4 game hours")
	manager.set("minimum_event_gap_hours", 6.0)
	manager.set("_rain_cooldown_until", 1000.0)
	manager.set("_weather_phase", "clear")
	manager.call("_schedule_next_weather_event")
	var recurring_wait := float(manager.get("_next_weather_check_hours")) - float(manager.get("_simulation_elapsed_hours"))
	_assert(recurring_wait >= 6.0 and recurring_wait <= 12.0, "Recurring weather checks must be spaced 6–12 game hours apart")
	var delayed_save: Dictionary = manager.call("to_save_dict")
	delayed_save["simulation_elapsed_hours"] = 250.0
	delayed_save["weather_phase"] = "clear"
	delayed_save["weather"] = "clear"
	delayed_save["next_weather_check_hours"] = 500.0
	delayed_save["weather_transition_end_hours"] = -1.0
	delayed_save["weather_transition_target"] = ""
	manager.call("from_save_dict", delayed_save)
	var restored_wait := float(manager.get("_next_weather_check_hours")) - float(manager.get("_simulation_elapsed_hours"))
	_assert(restored_wait <= 8.0, "A restored clear-weather save must not retain an excessive wait")

	manager.set("calendar_start_month", 12)
	manager.set("calendar_start_day", 20)
	manager.set("_calendar_day_index", 0)
	_assert(bool(manager.call("is_christmas_period")), "December 20 must start the Christmas weather window")
	var christmas_weights: Dictionary = manager.call("get_weather_weights")
	_assert(int(christmas_weights["snow"]) == 50, "Christmas snowfall weight must be 50 percent")
	_assert(int(christmas_weights["rain"]) == 10, "Christmas rain weight must be 10 percent")
	manager.set("_calendar_day_index", 12)
	var january_date: Dictionary = manager.call("get_calendar_date")
	_assert(int(january_date["month"]) == 1 and int(january_date["day"]) == 1, "Christmas calendar must roll into January correctly")

	manager.set("calendar_start_month", 1)
	manager.set("calendar_start_day", 1)
	manager.set("_calendar_day_index", 30)
	var winter_weights: Dictionary = manager.call("get_weather_weights")
	_assert(int(winter_weights["snow"]) == 30, "Winter snowfall weight must be 30 percent")

	manager.set("calendar_start_month", 9)
	manager.set("calendar_start_day", 1)
	manager.set("_calendar_day_index", 0)
	var autumn_weights: Dictionary = manager.call("get_weather_weights")
	_assert(int(autumn_weights["clear"]) == 65 and int(autumn_weights["rain"]) == 32, "Autumn weights must be 65/32")
	_assert(float(autumn_weights["snow"]) == 0.0, "Warm autumn must disable snow")
	manager.set("calendar_start_month", 11)
	manager.set("calendar_start_day", 1)
	var late_autumn_weights: Dictionary = manager.call("get_weather_weights")
	_assert(int(late_autumn_weights["snow"]) == 3, "Cold late autumn must retain its 3 percent snow weight")

	manager.set("calendar_start_month", 6)
	manager.set("calendar_start_day", 1)
	var normal_weights: Dictionary = manager.call("get_weather_weights")
	_assert(int(normal_weights["clear"]) == 72 and int(normal_weights["rain"]) == 23, "Normal-season weights must be 72/23")
	_assert(float(normal_weights["snow"]) == 0.0, "Warm-season snow must be disabled")
	manager.set("calendar_start_month", 3)
	manager.set("calendar_start_day", 1)
	var early_spring_weights: Dictionary = manager.call("get_weather_weights")
	_assert(int(early_spring_weights["snow"]) == 5, "Cold early spring must permit the normal 5 percent snow weight")

	var first_rng := RandomNumberGenerator.new()
	var second_rng := RandomNumberGenerator.new()
	first_rng.seed = 123456
	second_rng.seed = 123456
	for index in range(64):
		var first_choice: String = str(manager.call("choose_weather_for_current_season", first_rng))
		var second_choice: String = str(manager.call("choose_weather_for_current_season", second_rng))
		_assert(first_choice == second_choice, "Injected seeds must produce deterministic weather choices")

	var weather_rng: RandomNumberGenerator = manager.get("_weather_rng") as RandomNumberGenerator
	manager.set("calendar_start_month", 12)
	manager.set("calendar_start_day", 20)
	manager.set("_calendar_day_index", 0)
	var snow_duration_verified := false
	for seed in range(1, 200):
		weather_rng.seed = seed
		manager.set("_simulation_elapsed_hours", 100.0)
		manager.set("_rain_cooldown_until", 0.0)
		manager.set("_snow_cooldown_until", 0.0)
		manager.set("_consecutive_snow_events", 0)
		manager.set("_consecutive_rain_events", 0)
		manager.set("_weather_phase", "clear")
		manager.set("_weather_transition_target", "")
		manager.call("_schedule_next_weather_event")
		if manager.get("_weather_transition_target") == "snow":
			manager.set("_simulation_elapsed_hours", manager.get("_weather_transition_end_hours"))
			manager.call("_update_weather_scheduler", 0.01)
			var duration: float = float(manager.get("_weather_event_end_hours")) - float(manager.get("_simulation_elapsed_hours"))
			_assert(duration >= 6.0 and duration <= 14.0, "Snow event duration must be randomized within 6–14 game hours")
			snow_duration_verified = true
			break
	_assert(snow_duration_verified, "A seeded Christmas snow event must be reachable")

	manager.set("calendar_start_month", 6)
	manager.set("calendar_start_day", 1)
	var rain_duration_verified := false
	for seed in range(1, 200):
		weather_rng.seed = seed
		manager.set("_simulation_elapsed_hours", 300.0)
		manager.set("_rain_cooldown_until", 0.0)
		manager.set("_snow_cooldown_until", 0.0)
		manager.set("_consecutive_snow_events", 0)
		manager.set("_consecutive_rain_events", 0)
		manager.set("_weather_phase", "clear")
		manager.set("_weather_transition_target", "")
		manager.call("_schedule_next_weather_event")
		if manager.get("_weather_transition_target") == "rain":
			manager.set("_simulation_elapsed_hours", manager.get("_weather_transition_end_hours"))
			manager.call("_update_weather_scheduler", 0.01)
			var duration: float = float(manager.get("_weather_event_end_hours")) - float(manager.get("_simulation_elapsed_hours"))
			_assert(duration >= 5.0 and duration <= 12.0, "Rain event duration must be randomized within 5–12 game hours")
			rain_duration_verified = true
			break
	_assert(rain_duration_verified, "A seeded warm-season rain event must be reachable")

	manager.set("calendar_start_month", 6)
	manager.set("calendar_start_day", 1)
	manager.set("_weather_phase", "rain")
	manager.set("_simulation_elapsed_hours", 100.0)
	manager.set("_weather_event_end_hours", 100.0)
	manager.set("_weather_transition_end_hours", -1.0)
	manager.call("_update_weather_scheduler", 0.01)
	_assert(manager.get("_weather_phase") == "cloudy" and manager.get("current_weather") == "cloudy", "Rain must transition through cloudy weather")
	manager.set("_simulation_elapsed_hours", manager.get("_weather_transition_end_hours"))
	manager.call("_update_weather_scheduler", 0.01)
	_assert(manager.get("_weather_phase") == "clear" and manager.get("current_weather") == "clear", "Cloudy weather must fade back to clear")

	manager.set("_simulation_elapsed_hours", 150.0)
	manager.set("_rain_cooldown_until", 1000.0)
	var rain_cooldown_respected := true
	for seed in range(1, 80):
		weather_rng.seed = seed
		manager.set("_weather_phase", "clear")
		manager.set("_weather_transition_target", "")
		manager.set("_consecutive_rain_events", 0)
		manager.set("_consecutive_snow_events", 0)
		manager.call("_schedule_next_weather_event")
		if manager.get("_weather_transition_target") in ["rain", "snow"]:
			rain_cooldown_respected = false
	_assert(rain_cooldown_respected, "Rain cooldown must block precipitation until the clear interval expires")

	manager.set("_rain_cooldown_until", 0.0)
	var rain_streak_limit_respected := true
	for seed in range(1, 80):
		weather_rng.seed = seed
		manager.set("_weather_phase", "clear")
		manager.set("_weather_transition_target", "")
		manager.set("_consecutive_rain_events", 2)
		manager.set("_consecutive_snow_events", 0)
		manager.call("_schedule_next_weather_event")
		if manager.get("_weather_transition_target") == "rain":
			rain_streak_limit_respected = false
	_assert(rain_streak_limit_respected, "No more than two consecutive rain events may be scheduled")

	manager.set("calendar_start_month", 12)
	manager.set("calendar_start_day", 20)
	manager.set("_calendar_day_index", 0)
	manager.set("_snow_cooldown_until", 0.0)
	var snow_streak_limit_respected := true
	for seed in range(1, 80):
		weather_rng.seed = seed
		manager.set("_weather_phase", "clear")
		manager.set("_weather_transition_target", "")
		manager.set("_consecutive_snow_events", 2)
		manager.set("_consecutive_rain_events", 0)
		manager.call("_schedule_next_weather_event")
		if manager.get("_weather_transition_target") == "snow":
			snow_streak_limit_respected = false
	_assert(snow_streak_limit_respected, "No more than two consecutive snow events may be scheduled")

	manager.set("_snow_cooldown_until", 1000.0)
	var snow_cooldown_respected := true
	for seed in range(1, 80):
		weather_rng.seed = seed
		manager.set("_weather_phase", "clear")
		manager.set("_weather_transition_target", "")
		manager.set("_consecutive_snow_events", 0)
		manager.set("_consecutive_rain_events", 0)
		manager.call("_schedule_next_weather_event")
		if manager.get("_weather_transition_target") == "snow":
			snow_cooldown_respected = false
	_assert(snow_cooldown_respected, "Snow cooldown must prevent a new snow event before 24 game hours")

	manager.set("_weather_phase", "snow")
	manager.set("_simulation_elapsed_hours", 500.0)
	manager.set("_weather_event_end_hours", 900.0)
	manager.set("_precipitation_intensity", 1.0)
	manager.set("_snow_cover", 0.0)
	manager.set("_next_weather_check_hours", 10000.0)
	manager.call("_update_weather_scheduler", 1.0)
	var accumulated_snow: float = float(manager.get("_snow_cover"))
	_assert(accumulated_snow > 0.0, "Snow coverage must increase during snowfall")
	var saved_state: Dictionary = manager.call("to_save_dict")
	manager.set("_snow_cover", 0.0)
	manager.call("from_save_dict", saved_state)
	_assert(is_equal_approx(float(manager.get("_snow_cover")), accumulated_snow), "Snow coverage must survive save/load")
	_assert(int(weather_rng.state) == int(saved_state["rng_state"]), "Random generator state must survive save/load")

	manager.set("calendar_start_month", 6)
	manager.set("calendar_start_day", 1)
	manager.set("_weather_phase", "clear")
	manager.set("_next_weather_check_hours", 10000.0)
	var snow_before_melt: float = float(manager.get("_snow_cover"))
	manager.call("_update_weather_scheduler", 1.0)
	_assert(float(manager.get("_snow_cover")) < snow_before_melt, "Snow must melt gradually in warm clear weather")

	var world_presentation_source := FileAccess.get_file_as_string("res://scripts/world/WorldPresentation.gd")
	var road_system_source := FileAccess.get_file_as_string("res://scripts/systems/RoadSystem.gd")
	var building_source := FileAccess.get_file_as_string("res://scripts/buildings/Building.gd")
	var coastal_source := FileAccess.get_file_as_string("res://scripts/world/CoastalBiome.gd")
	var foliage_source := FileAccess.get_file_as_string("res://scripts/world/LockedLandFoliage.gd")
	var snow_shader_source := FileAccess.get_file_as_string("res://shaders/snow_surface_overlay.gdshader")
	_assert(world_presentation_source.contains("func set_snow_coverage") and world_presentation_source.contains("_terrain_material"), "Terrain must receive persistent snow coverage")
	_assert(not world_presentation_source.split("func set_snow_coverage", true)[1].split("\n\nfunc ", true)[0].contains("_water_material"), "Ocean water must remain excluded from ground snow")
	_assert(road_system_source.contains("func set_snow_coverage") and road_system_source.contains("sidewalk.albedo_color") and road_system_source.contains("curb.albedo_color"), "Road shoulders, sidewalks and curbs must receive snow coverage")
	_assert(building_source.contains("mshin_surface_type") and building_source.contains("material_overlay"), "Building roof snow must use material-aware overlays")
	_assert(foliage_source.contains("set_snow_coverage") and coastal_source.contains("mshin_snow_surface") and coastal_source.contains("set_snow_coverage"), "Vegetation and mountain snow coverage must be wired")
	var mountain_builder := coastal_source.split("func _create_mountain_backdrop", true)[1].split("func _create_tunnel_crown_backfill", true)[0]
	_assert(mountain_builder.contains("set_snow_coverage(_snow_coverage)"), "Existing winter snow must be applied after mountain meshes are generated")
	_assert(snow_shader_source.contains("MODEL_NORMAL_MATRIX") and snow_shader_source.contains("snowline_height") and snow_shader_source.contains("snow_surface_mask"), "Snow must be restricted by surface orientation and mountain elevation")

	if _failed:
		quit(1)
	else:
		print("[SeasonalWeatherSchedulerSmoke] PASS")
		quit(0)


func _assert(condition: bool, message: String) -> void:
	if not condition:
		push_error("[SeasonalWeatherSchedulerSmoke] " + message)
		_failed = true
