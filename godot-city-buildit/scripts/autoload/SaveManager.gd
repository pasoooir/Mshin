extends Node

signal save_completed(path: String)
signal save_failed(reason: String)
signal load_completed(success: bool)

const RoadSystemScript = preload("res://scripts/systems/RoadSystem.gd")

const SAVE_PATH: String = "user://pasoo_city_buildit_save.json"
const SAVE_VERSION: int = 5
const AUTOSAVE_INTERVAL: float = 30.0

var autosave_elapsed: float = 0.0
var is_loading: bool = false
var persistence_ready: bool = false
var _save_debounce_timer: Timer
var _save_pending := false

const DEFAULT_NOTIFICATION_PREFERENCES := {
	"building_alerts": true,
	"city_updates": true
}
var _notification_preferences: Dictionary = DEFAULT_NOTIFICATION_PREFERENCES.duplicate(true)

func _ready() -> void:
	_save_debounce_timer = Timer.new()
	_save_debounce_timer.name = "PlayerJsonSaveDebounce"
	_save_debounce_timer.one_shot = true
	_save_debounce_timer.wait_time = 0.75
	_save_debounce_timer.timeout.connect(_flush_scheduled_save)
	add_child(_save_debounce_timer)
	call_deferred("_connect_persistence_signals")


func _connect_persistence_signals() -> void:
	if StorageManager.has_signal("storage_changed") and not StorageManager.storage_changed.is_connected(schedule_save):
		StorageManager.storage_changed.connect(schedule_save)
	if EconomyManager.has_signal("simoleons_changed"):
		EconomyManager.simoleons_changed.connect(_on_economy_balance_changed)
		EconomyManager.sim_cash_changed.connect(_on_economy_balance_changed)
		EconomyManager.keys_changed.connect(_on_economy_balance_changed)
		EconomyManager.transaction_completed.connect(_on_economy_transaction_completed)
		EconomyManager.ledger_changed.connect(schedule_save)
	if AchievementManager.has_signal("state_changed"):
		AchievementManager.state_changed.connect(schedule_save)
	if RegionManager.has_signal("region_state_changed"):
		RegionManager.region_state_changed.connect(schedule_save)
		RegionManager.region_changed.connect(_on_region_changed_for_save)
	if BuildManager.has_signal("building_placed"):
		BuildManager.building_placed.connect(_on_building_placed_for_save)
		BuildManager.building_removed.connect(_on_building_removed_for_save)
		BuildManager.construction_started.connect(_on_building_id_changed_for_save)
		BuildManager.construction_finished.connect(_on_building_id_changed_for_save)
	var active_scene := get_tree().current_scene if get_tree() != null else null
	var road_system := active_scene.get_node_or_null("World/RoadSystem") if is_instance_valid(active_scene) else null
	if is_instance_valid(road_system):
		for road_signal in ["road_placed", "road_removed", "road_upgraded", "road_network_reset"]:
			if road_system.has_signal(road_signal) and not road_system.is_connected(road_signal, _on_road_state_changed):
				road_system.connect(road_signal, _on_road_state_changed)
	if TradeManager.has_signal("trade_state_changed") and not TradeManager.trade_state_changed.is_connected(schedule_save):
		TradeManager.trade_state_changed.connect(schedule_save)
	if PaymentManager.has_signal("order_updated"):
		PaymentManager.order_updated.connect(_on_payment_order_updated)
	if LandExpansionManager.has_signal("land_changed") and not LandExpansionManager.land_changed.is_connected(schedule_save):
		LandExpansionManager.land_changed.connect(schedule_save)
	if PlayerMarketManager.has_signal("market_transaction_completed"):
		PlayerMarketManager.market_transaction_completed.connect(_on_player_market_transaction_completed)


func _on_road_state_changed(_first: Variant = null, _second: Variant = null) -> void:
	schedule_save()


func schedule_save() -> void:
	if is_loading:
		return
	_save_pending = true
	if persistence_ready and is_instance_valid(_save_debounce_timer):
		_save_debounce_timer.start(0.75)


func _flush_scheduled_save() -> void:
	if not _save_pending or is_loading or not persistence_ready:
		return
	_save_pending = false
	if not save_game():
		_save_pending = true
		if is_instance_valid(_save_debounce_timer):
			_save_debounce_timer.start(5.0)


func _on_economy_balance_changed(_amount: int) -> void:
	schedule_save()


func _on_economy_transaction_completed(_transaction_type: String, _amount: int) -> void:
	schedule_save()


func _on_payment_order_updated(_order: Dictionary) -> void:
	schedule_save()


func _on_player_market_transaction_completed(_result: Dictionary) -> void:
	schedule_save()


func _on_region_changed_for_save(_region_id: String) -> void:
	schedule_save()


func _on_building_placed_for_save(_building_data: Dictionary) -> void:
	schedule_save()


func _on_building_removed_for_save(_building_id: String) -> void:
	schedule_save()


func _on_building_id_changed_for_save(_building_id: String) -> void:
	schedule_save()


func get_active_save_path() -> String:
	if has_node("/root/PlayerAccountManager") and PlayerAccountManager.is_authenticated():
		return PlayerAccountManager.get_local_save_path()
	return SAVE_PATH

func get_notification_preferences() -> Dictionary:
	return _notification_preferences.duplicate(true)


func set_notification_preference(key: String, enabled: bool) -> bool:
	if not DEFAULT_NOTIFICATION_PREFERENCES.has(key):
		return false
	var previous_value := bool(_notification_preferences.get(key, true))
	_notification_preferences[key] = enabled
	_apply_notification_preferences_to_scene()
	if not is_loading and not save_game():
		_notification_preferences[key] = previous_value
		_apply_notification_preferences_to_scene()
		return false
	return true


func load_preferences_from_active_save() -> bool:
	var active_save_path := get_active_save_path()
	if not FileAccess.file_exists(active_save_path):
		_load_legacy_notification_preferences()
		_apply_notification_preferences_to_scene()
		return false
	var parsed: Variant = JSON.parse_string(FileAccess.get_file_as_string(active_save_path))
	if not parsed is Dictionary:
		push_warning("Player settings JSON is invalid; keeping current preferences.")
		return false
	var preferences: Dictionary = parsed.get("preferences", {})
	var saved_notifications: Variant = preferences.get("notifications", {})
	_notification_preferences = DEFAULT_NOTIFICATION_PREFERENCES.duplicate(true)
	if saved_notifications is Dictionary:
		for key in DEFAULT_NOTIFICATION_PREFERENCES.keys():
			if saved_notifications.has(key):
				_notification_preferences[key] = bool(saved_notifications[key])
	AudioManager.from_save_dict(preferences.get("audio", {}))
	HapticsManager.from_save_dict(preferences.get("haptics", {}))
	GraphicsSettingsManager.from_save_dict(preferences.get("graphics", {}))
	_apply_notification_preferences_to_scene()
	return true


func _load_legacy_notification_preferences() -> void:
	_notification_preferences = DEFAULT_NOTIFICATION_PREFERENCES.duplicate(true)
	# Never copy a guest device's notification choices into a newly signed-in account.
	if has_node("/root/PlayerAccountManager") and PlayerAccountManager.is_authenticated():
		return
	var config := ConfigFile.new()
	if config.load("user://notification_preferences.cfg") != OK:
		return
	for key in DEFAULT_NOTIFICATION_PREFERENCES.keys():
		_notification_preferences[key] = bool(config.get_value("notifications", key, DEFAULT_NOTIFICATION_PREFERENCES[key]))


func _apply_notification_preferences_to_scene() -> void:
	var scene = get_tree().current_scene
	if scene == null:
		return
	var hud = scene.get_node_or_null("HUD")
	var alert_layer = hud.get_node_or_null("BuildingNotificationLayer") if hud != null else null
	var citizen_feedback = scene.get_node_or_null("CitizenFeedback")
	if is_instance_valid(alert_layer) and alert_layer.has_method("set_building_alerts_enabled"):
		alert_layer.set_building_alerts_enabled(bool(_notification_preferences.get("building_alerts", true)))
	if is_instance_valid(citizen_feedback) and citizen_feedback.has_method("set_city_updates_enabled"):
		citizen_feedback.set_city_updates_enabled(bool(_notification_preferences.get("city_updates", true)))


func _process(delta: float) -> void:
	if is_loading:
		return
	if _save_pending and persistence_ready and is_instance_valid(_save_debounce_timer) and _save_debounce_timer.is_stopped():
		_save_debounce_timer.start(0.75)
	if not persistence_ready:
		return
	autosave_elapsed += delta
	if autosave_elapsed >= AUTOSAVE_INTERVAL:
		autosave_elapsed = 0.0
		save_game()

func capture_region_snapshot() -> Dictionary:
	var scene = get_tree().current_scene
	if scene == null or scene.get_node_or_null("World/RoadSystem") == null:
		return {}
	var road_system = scene.get_node("World/RoadSystem")
	var road_data: Array = []
	for cell in road_system.roads.keys():
		road_data.append([int(cell.x), int(cell.y), road_system.get_road_level(cell)])
	var gateway_position: Vector2i = RoadSystemScript.GATEWAY_ROAD_CELL
	var gateway_saved := false
	for saved_road in road_data:
		if Vector2i(int(saved_road[0]), int(saved_road[1])) == gateway_position:
			gateway_saved = true
			break
	if not gateway_saved:
		road_data.append([gateway_position.x, gateway_position.y, 1])
	var building_data: Array = []
	for building in BuildManager.buildings.values():
		# The registry is also used by isolated gameplay smoke fixtures. Only
		# real Building instances belong in a persistent city snapshot.
		if not is_instance_valid(building) or not (building is Building):
			continue
		if building.status == "constructing":
			building.update_construction_access_state()
		if building.upgrade_in_progress:
			building.update_upgrade_access_state()
		building_data.append({
			"type": building.building_type,
			"grid": [int(building.grid_pos.x), int(building.grid_pos.y)],
			"world_origin": [building.world_footprint_origin.x, building.world_footprint_origin.y],
			"rotation_quarters": posmod(roundi(building.rotation.y / (PI * 0.5)), 4),
			"stage": int(building.upgrade_stage),
			"status": str(building.status),
			"population": int(building.current_population),
			"is_epic_building": bool(building.is_epic_building),
			"epic_tier": int(building.epic_tier),
			"production": {
				"construction_finish_unix": building.construction_finish_unix,
				"construction_paused_remaining_seconds": building.construction_paused_remaining_seconds,
				"construction_reserved_bom": building.construction_reserved_bom.duplicate(true),
				"construction_reserved_cost_batches": building.construction_reserved_cost_batches.duplicate(true),
				"construction_reserved_simoleons": building.construction_reserved_simoleons,
				"current_product": building.current_product,
				"is_producing": building.is_producing,
				"has_ready_product": building.has_ready_product,
				"production_finish_unix": building.production_finish_unix,
				"upgrade_in_progress": building.upgrade_in_progress,
				"upgrade_finish_unix": building.upgrade_finish_unix,
				"upgrade_paused_remaining_seconds": building.upgrade_paused_remaining_seconds,
				"upgrade_reserved_bom": building.upgrade_reserved_bom.duplicate(true),
				"upgrade_reserved_cost_batches": building.upgrade_reserved_cost_batches.duplicate(true),
				"upgrade_reserved_simoleons": building.upgrade_reserved_simoleons,
				"store_star_level": building.production_component.store_star_level if is_instance_valid(building.production_component) else 0,
				"slots": building.production_component.to_save_array() if is_instance_valid(building.production_component) else []
			}
		})
	return {
		"storage": StorageManager.to_save_dict(),
		"roads": road_data,
		"buildings": building_data,
		"epic_projects": EpicProjectManager.to_save_dict(),
		"land_expansion": LandExpansionManager.to_save_dict(),
		"happiness": GameManager.happiness,
		"city_name": GameManager.city_name
	}

func _capture_tutorial_state() -> Dictionary:
	var scene = get_tree().current_scene
	if scene == null:
		return {}
	var tutorial = scene.get_node_or_null("TutorialGuide")
	if tutorial != null and tutorial.has_method("to_save_dict"):
		return tutorial.to_save_dict()
	return {}

func save_game(sync_profile: bool = true) -> bool:
	var region_snapshot := capture_region_snapshot()
	if region_snapshot.is_empty():
		save_failed.emit("The active city scene is not ready for a JSON snapshot.")
		return false
	RegionManager.store_active_region_snapshot(region_snapshot)
	var road_data: Array = region_snapshot.get("roads", [])
	var building_data: Array = region_snapshot.get("buildings", [])
	var payload: Dictionary = {
		"version": SAVE_VERSION,
		"weather_state": DayNightWeatherManager.to_save_dict(),
		"saved_at": Time.get_datetime_string_from_system(true),
		"starter_grant_claimed": true,
		"game": {
			"level": GameManager.level,
			"experience": GameManager.experience,
			"population": GameManager.population,
			"happiness": GameManager.happiness,
			"city_name": GameManager.city_name
		},
		"economy": {
			"simoleons": EconomyManager.simoleons,
			"golden_keys": EconomyManager.golden_keys,
			"sim_cash": EconomyManager.sim_cash
		},
		"economy_ledger": EconomyManager.to_save_dict(),
		"payments": PaymentManager.to_save_dict(),
		"storage": StorageManager.to_save_dict(),
		"trade": TradeManager.to_save_dict(),
		"achievements": AchievementManager.to_save_dict(),
		"regions": RegionManager.to_save_dict(),
		"roads": road_data,
		"buildings": building_data,
		"tutorial": _capture_tutorial_state(),
		"preferences": {
			"notifications": get_notification_preferences(),
			"audio": AudioManager.to_save_dict(),
			"haptics": HapticsManager.to_save_dict(),
			"graphics": GraphicsSettingsManager.to_save_dict()
		}
	}
	var active_save_path := get_active_save_path()
	var absolute_save_directory := ProjectSettings.globalize_path(active_save_path.get_base_dir())
	if DirAccess.make_dir_recursive_absolute(absolute_save_directory) != OK and not DirAccess.dir_exists_absolute(absolute_save_directory):
		var directory_error := "Could not create player save directory: " + active_save_path.get_base_dir()
		push_error(directory_error)
		save_failed.emit(directory_error)
		return false
	var file := FileAccess.open(active_save_path, FileAccess.WRITE)
	if file == null:
		var file_error := "Could not write city save file: %s" % FileAccess.get_open_error()
		push_error(file_error)
		save_failed.emit(file_error)
		return false
	file.store_string(JSON.stringify(payload))
	var write_error := file.get_error()
	file.close()
	if write_error != OK:
		var write_message := "Could not finish writing city save JSON: %s" % error_string(write_error)
		push_error(write_message)
		save_failed.emit(write_message)
		return false
	_save_pending = false
	autosave_elapsed = 0.0
	if is_instance_valid(_save_debounce_timer):
		_save_debounce_timer.stop()
	if sync_profile and has_node("/root/PlayerAccountManager") and PlayerAccountManager.is_authenticated():
		PlayerAccountManager.queue_profile_save(payload)
	save_completed.emit(active_save_path)
	return true

func _apply_saved_region_storage(region_snapshot: Dictionary, legacy_storage: Dictionary) -> void:
	if region_snapshot.has("storage") and region_snapshot.get("storage") is Dictionary:
		StorageManager.from_save_dict(region_snapshot.get("storage", {}))
	else:
		StorageManager.from_save_dict(legacy_storage)



func reset_to_new_player_city() -> bool:
	var scene = get_tree().current_scene
	if scene == null or scene.get_node_or_null("World/RoadSystem") == null:
		return false
	var road_system = scene.get_node("World/RoadSystem")
	is_loading = true
	_save_pending = false
	if is_instance_valid(_save_debounce_timer):
		_save_debounce_timer.stop()

	# Reset every persisted city subsystem before exposing this identity.
	GameManager.level = 1
	GameManager.experience = 0
	GameManager.population = 0
	GameManager.happiness = 100.0
	GameManager.city_name = ""
	LevelProgression._apply_level(1)
	RegionManager.from_save_dict({})
	EconomyManager.simoleons = 25000
	EconomyManager.golden_keys = 10
	EconomyManager.sim_cash = 25
	EconomyManager.transaction_ledger.clear()
	EconomyManager.transaction_sequence = 0
	EconomyManager.tax_income_per_minute = 0
	EconomyManager.last_tax_time = Time.get_unix_time_from_system()
	PaymentManager.from_save_dict({})
	StorageManager.from_save_dict({})
	TradeManager.from_save_dict({})
	AchievementManager.from_save_dict({})
	LandExpansionManager.from_save_dict({})
	PlayerMarketManager.public_listings.clear()
	PlayerMarketManager.my_listings.clear()

	# Clear the actual scene graph, including queued buildings and road meshes.
	var restored := _restore_region_world([], [], {}, true, {})
	if not restored:
		is_loading = false
		return false
	road_system.clear_roads()
	road_system.seed_starter_access(true)
	BuildManager.factory_count = 0
	EpicProjectManager.from_save_dict({})
	DayNightWeatherManager.from_save_dict({
		"simulation_elapsed_hours": 0.0,
		"game_time_hours": 12.0,
		"calendar_day_index": 0,
		"weather_phase": "clear",
		"weather": "clear",
		"next_weather_check_hours": 3.0,
		"weather_event_end_hours": -1.0,
		"weather_transition_end_hours": -1.0,
		"weather_transition_target": "",
		"last_event_type": "",
		"consecutive_rain_events": 0,
		"consecutive_snow_events": 0,
		"rain_cooldown_until": 0.0,
		"snow_cooldown_until": 0.0,
		"snow_cover": 0.0,
		"precipitation_intensity": 0.0
	})
	var tutorial = scene.get_node_or_null("TutorialGuide")
	if tutorial != null and tutorial.has_method("from_save_dict"):
		tutorial.from_save_dict({
			"current_step": 0,
			"completed": false,
			"tutorial_enabled": true,
			"milestones": {}
		})
	_notification_preferences = DEFAULT_NOTIFICATION_PREFERENCES.duplicate(true)
	_apply_notification_preferences_to_scene()
	StorageManager.storage_changed.emit()
	StorageManager.capacity_changed.emit(StorageManager.max_capacity)
	ServiceManager.recalculate_from_buildings()
	HappinessManager.reset_transient_city_state()
	HappinessManager.recalculate_city()
	if has_node("/root/FireHazardManager"):
		FireHazardManager.reset_for_city_load()
	GameManager.level_changed.emit(GameManager.level)
	GameManager.xp_changed.emit(GameManager.experience, GameManager.get_xp_needed())
	GameManager.population_changed.emit(GameManager.population)
	GameManager.happiness_changed.emit(GameManager.happiness)
	EconomyManager.simoleons_changed.emit(EconomyManager.simoleons)
	EconomyManager.sim_cash_changed.emit(EconomyManager.sim_cash)
	EconomyManager.keys_changed.emit(EconomyManager.golden_keys)
	RegionManager.store_active_region_snapshot(capture_region_snapshot())
	is_loading = false
	print("[SaveManager] Reset live city to a clean starter city for the active player.")
	return true
func load_game() -> bool:
	var active_save_path := get_active_save_path()
	if not FileAccess.file_exists(active_save_path):
		# A missing save is a new city, not permission to keep the previous
		# account's in-memory buildings, roads, inventory or progression.
		var reset_ok := reset_to_new_player_city()
		if not reset_ok:
			push_error("Could not initialize a clean starter city for the active player.")
			load_completed.emit(false)
			return false
		_load_legacy_notification_preferences()
		_apply_notification_preferences_to_scene()
		load_completed.emit(false)
		return false

	var file := FileAccess.open(active_save_path, FileAccess.READ)
	if file == null:
		push_error("Could not read city save file: %s" % FileAccess.get_open_error())
		load_completed.emit(false)
		return false
	StartupProfiler.begin_stage("save.json_parse")
	var parsed: Variant = JSON.parse_string(file.get_as_text())
	StartupProfiler.end_stage("save.json_parse", {"bytes": file.get_length()})
	file.close()
	if typeof(parsed) != TYPE_DICTIONARY or int(parsed.get("version", 0)) < 1 or int(parsed.get("version", 0)) > SAVE_VERSION:
		push_warning("City save is invalid or uses an unsupported version.")
		load_completed.emit(false)
		return false

	var scene = get_tree().current_scene
	if scene == null or scene.get_node_or_null("World/RoadSystem") == null:
		load_completed.emit(false)
		return false

	is_loading = true
	var game_data: Dictionary = parsed.get("game", {})
	var saved_weather_state: Dictionary = parsed.get("weather_state", {})
	GameManager.city_name = str(game_data.get("city_name", "")).strip_edges()
	var economy_data: Dictionary = parsed.get("economy", {})
	var storage_data: Dictionary = parsed.get("storage", {})

	GameManager.level = maxi(1, int(game_data.get("level", 1)))
	LevelProgression._apply_level(GameManager.level)
	RegionManager.from_save_dict(parsed.get("regions", {}))
	var region_snapshot: Dictionary = RegionManager.get_active_snapshot()
	# Version 5 stores inventory per region. Older saves migrate their single
	# global inventory into the currently active region without losing items.
	var region_roads: Array = region_snapshot.get("roads", parsed.get("roads", []))
	var region_buildings: Array = region_snapshot.get("buildings", parsed.get("buildings", []))
	var region_epic_projects: Dictionary = region_snapshot.get("epic_projects", parsed.get("epic_projects", {}))
	EconomyManager.simoleons = 100000000
	EconomyManager.golden_keys = int(economy_data.get("golden_keys", 5))
	EconomyManager.sim_cash = int(economy_data.get("sim_cash", 0))
	PaymentManager.from_save_dict(parsed.get("payments", {}))
	EconomyManager.from_save_dict(parsed.get("economy_ledger", {}))

	# Prefer the active region's warehouse when present. The top-level storage
	# field is retained only as a migration source for legacy saves; applying it
	# unconditionally here would overwrite a valid regional inventory.
	_apply_saved_region_storage(region_snapshot, storage_data)
	TradeManager.from_save_dict(parsed.get("trade", {}))

	StartupProfiler.begin_stage("save.restore_region_world")
	var restore_ok := _restore_region_world(region_roads, region_buildings, region_epic_projects, false, region_snapshot.get("land_expansion", {}))
	StartupProfiler.end_stage("save.restore_region_world", {"roads": region_roads.size(), "buildings": region_buildings.size(), "success": restore_ok})
	if not restore_ok:
		is_loading = false
		load_completed.emit(false)
		return false
	StartupProfiler.begin_stage("blackworld.save_weather_apply")
	DayNightWeatherManager.from_save_dict(saved_weather_state)
	StartupProfiler.end_stage("blackworld.save_weather_apply", {
		"game_time_hours": DayNightWeatherManager.game_time_hours,
		"weather": DayNightWeatherManager.current_weather,
		"snow_cover": DayNightWeatherManager.get_snow_coverage(),
		"precipitation_intensity": DayNightWeatherManager.get("_precipitation_intensity")
	})

	EconomyManager.simoleons = int(economy_data.get("simoleons", 5000))
	# One-time welcome grant for cities created before the starter-economy update.
	if not bool(parsed.get("starter_grant_claimed", false)):
		EconomyManager.simoleons += 20000
		EconomyManager.golden_keys += 5
		EconomyManager.sim_cash += 25
	StorageManager.storage_changed.emit()
	StorageManager.capacity_changed.emit(StorageManager.max_capacity)
	StartupProfiler.begin_stage("blackworld.save_services_recalculate")
	ServiceManager.recalculate_from_buildings()
	StartupProfiler.end_stage("blackworld.save_services_recalculate", {
		"buildings": BuildManager.buildings.size(),
		"population": GameManager.population,
		"level": GameManager.level
	})
	# Reapply the saved city totals after services recalculate household coverage.
	# Per-home residents are restored above, so future happiness refreshes preserve
	# the same population instead of reinitializing households from scratch.
	GameManager.level = maxi(1, int(game_data.get("level", 1)))
	GameManager.experience = int(game_data.get("experience", 0))
	var restored_population := 0
	for restored_building in BuildManager.buildings.values():
		if not is_instance_valid(restored_building) or restored_building.status != "completed":
			continue
		if str(restored_building.definition.get("category", "")) == "residential":
			restored_population += int(restored_building.current_population)
		else:
			restored_population += int(restored_building.definition.get("population", 0))
	GameManager.population = maxi(0, restored_population)
	GameManager.happiness = float(region_snapshot.get("happiness", game_data.get("happiness", 100.0)))
	RegionManager.store_active_region_snapshot(capture_region_snapshot())
	HappinessManager.reset_transient_city_state()
	AchievementManager.from_save_dict(parsed.get("achievements", {}))
	var tutorial = scene.get_node_or_null("TutorialGuide")
	StartupProfiler.begin_stage("blackworld.save_tutorial_state")
	if tutorial != null and tutorial.has_method("from_save_dict") and parsed.get("tutorial", {}) is Dictionary:
		tutorial.from_save_dict(parsed.get("tutorial", {}))
	StartupProfiler.end_stage("blackworld.save_tutorial_state", {
		"tutorial_valid": is_instance_valid(tutorial),
		"tutorial_completed": bool(tutorial.get("completed")) if is_instance_valid(tutorial) else false,
		"tutorial_enabled": bool(tutorial.get("tutorial_enabled")) if is_instance_valid(tutorial) else false
	})
	var preferences: Dictionary = parsed.get("preferences", {})
	var saved_notifications: Variant = preferences.get("notifications", {})
	if saved_notifications is Dictionary and not saved_notifications.is_empty():
		_notification_preferences = DEFAULT_NOTIFICATION_PREFERENCES.duplicate(true)
		for key in DEFAULT_NOTIFICATION_PREFERENCES.keys():
			if saved_notifications.has(key):
				_notification_preferences[key] = bool(saved_notifications[key])
	else:
		_load_legacy_notification_preferences()
	_apply_notification_preferences_to_scene()
	AudioManager.from_save_dict(preferences.get("audio", {}))
	HapticsManager.from_save_dict(preferences.get("haptics", {}))
	StartupProfiler.begin_stage("blackworld.save_graphics_settings")
	GraphicsSettingsManager.from_save_dict(preferences.get("graphics", {}))
	StartupProfiler.end_stage("blackworld.save_graphics_settings", {
		"quality": GraphicsSettingsManager.quality,
		"scaling_3d_scale": get_tree().root.scaling_3d_scale,
		"scaling_3d_mode": get_tree().root.scaling_3d_mode,
		"msaa_3d": get_tree().root.msaa_3d
	})
	GameManager.level_changed.emit(GameManager.level)
	# Loading a save changes XP without calling add_experience(); notify the HUD
	# explicitly so its numeric label, progress bar and level ring cannot stay stale.
	GameManager.xp_changed.emit(GameManager.experience, GameManager.get_xp_needed())
	GameManager.population_changed.emit(GameManager.population)
	GameManager.happiness_changed.emit(GameManager.happiness)
	EconomyManager.simoleons_changed.emit(EconomyManager.simoleons)
	EconomyManager.sim_cash_changed.emit(EconomyManager.sim_cash)
	EconomyManager.keys_changed.emit(EconomyManager.golden_keys)
	is_loading = false
	# Recalculate from restored buildings and current service/traffic coverage;
	# the serialized happiness value is only a fallback, never the live authority.
	HappinessManager.recalculate_city()
	if has_node("/root/FireHazardManager"):
		FireHazardManager.reset_for_city_load()
	StartupProfiler.begin_stage("blackworld.save_final_city_signals")
	StartupProfiler.end_stage("blackworld.save_final_city_signals", {
		"level": GameManager.level,
		"population": GameManager.population,
		"happiness": GameManager.happiness,
		"buildings": BuildManager.buildings.size(),
		"roads": (get_tree().current_scene.get_node_or_null("World/RoadSystem").roads.size() if is_instance_valid(get_tree().current_scene) and is_instance_valid(get_tree().current_scene.get_node_or_null("World/RoadSystem")) else 0)
	})
	load_completed.emit(true)
	return true


func _restore_region_world(road_data: Array, building_data: Array, epic_data: Dictionary, _allow_empty_region: bool, land_expansion_data: Dictionary = {}) -> bool:
	var scene = get_tree().current_scene
	if scene == null:
		return false
	var road_system = scene.get_node_or_null("World/RoadSystem")
	if road_system == null:
		return false
	StartupProfiler.begin_stage("save.restore_land_expansion")
	LandExpansionManager.from_save_dict(land_expansion_data)
	if land_expansion_data.is_empty():
		LandExpansionManager.migrate_legacy_land(road_data, building_data)
	BuildManager.cancel_placement()
	if BuildManager.is_moving:
		BuildManager.cancel_move()
	for building in BuildManager.buildings.values():
		if is_instance_valid(building):
			building.queue_free()
	BuildManager.buildings.clear()
	# Region snapshots are also restored during live region switches and tests.
	# Clear the secondary occupancy index before rebuilding; otherwise stale
	# references to queued old buildings block every restored footprint.
	BuildManager.building_cells.clear()
	StartupProfiler.end_stage("save.restore_land_expansion")
	StartupProfiler.begin_stage("save.restore_roads")
	BuildManager.factory_count = 0
	var skip_road_restore := OS.has_feature("web") and bool(JavaScriptBridge.eval("new URLSearchParams(window.location.search).get('mshin_audit_skip_road_restore') === '1'"))
	# Restore the saved starter-corridor boundary before any road tile can be
	# removed or rebuilt. Connectivity is reconstructed once from the Gateway.
	road_system.configure_starter_access_from_saved_roads([] if skip_road_restore else road_data)
	road_system.clear_roads()
	var roads_restored := true
	if skip_road_restore:
		road_system.seed_starter_access(true)
		print("[SaveManagerAudit] Skipped saved road restoration for isolated WebGL diagnosis.")
	else:
		roads_restored = _restore_roads_from_snapshot(road_data, road_system)
	StartupProfiler.end_stage("save.restore_roads", {
		"roads": road_data.size(),
		"restored": road_system.roads.size(),
		"success": roads_restored,
		"diagnostic_skipped": skip_road_restore
	})
	if not roads_restored:
		return false
	StartupProfiler.begin_stage("save.restore_buildings")
	var skip_building_restore := OS.has_feature("web") and bool(JavaScriptBridge.eval("new URLSearchParams(window.location.search).get('mshin_audit_skip_building_restore') === '1'"))
	var skip_building_index := -1
	if OS.has_feature("web"):
		var skip_index_variant: Variant = JavaScriptBridge.eval("new URLSearchParams(window.location.search).get('mshin_audit_skip_building_index') || '-1'")
		skip_building_index = int(skip_index_variant)
	var restored_building_index := 0
	if skip_building_restore:
		print("[SaveManagerAudit] Skipped saved building restoration for isolated WebGL diagnosis.")
	for saved_building_index in range(building_data.size()):
		if skip_building_restore:
			continue
		if saved_building_index == skip_building_index:
			print("[SaveManagerAudit] Skipped saved building index %d for isolated WebGL diagnosis." % saved_building_index)
			continue
		var saved_building: Variant = building_data[saved_building_index]
		if not (saved_building is Dictionary):
			continue
		var grid: Array = saved_building.get("grid", [])
		var type_id := str(saved_building.get("type", ""))
		if grid.size() != 2 or not BuildManager.building_types.has(type_id):
			continue
		var saved_origin: Variant = saved_building.get("world_origin", null)
		var building_stage_name := "save.restore_building.%d.%s" % [restored_building_index, type_id]
		StartupProfiler.begin_stage(building_stage_name)
		var restored := false
		if saved_origin is Array and saved_origin.size() == 2:
			restored = BuildManager.place_building_at_world_origin(
				Vector2(float(saved_origin[0]), float(saved_origin[1])),
				type_id,
				int(saved_building.get("stage", 1)),
				str(saved_building.get("status", "constructing")),
				int(saved_building.get("rotation_quarters", 0)),
				true
			)
		else:
			restored = BuildManager.place_building(
				Vector2i(int(grid[0]), int(grid[1])),
				type_id,
				int(saved_building.get("stage", 1)),
				str(saved_building.get("status", "constructing")),
				int(saved_building.get("rotation_quarters", 0)),
				true
			)
		if not restored:
			StartupProfiler.end_stage(building_stage_name, {"type": type_id, "success": false})
			push_error("Could not restore region building: " + type_id)
			return false
		var restored_building = BuildManager.building_at_cell(Vector2i(int(grid[0]), int(grid[1])))
		if restored_building != null:
			restored_building.restore_production_state(saved_building.get("production", {}))
		if restored_building != null and bool(saved_building.get("is_epic_building", false)):
			restored_building.set_epic_tier(int(saved_building.get("epic_tier", 1)))
		if restored_building != null and str(restored_building.definition.get("category", "")) == "residential":
			if str(saved_building.get("status", "constructing")) == "completed":
				restored_building.current_population = clampi(int(saved_building.get("population", restored_building.current_population)), 0, HappinessManager._capacity_for_home(restored_building))
			else:
				restored_building.current_population = maxi(0, int(restored_building.current_population))
			if restored_building.status == "completed":
				restored_building.set_meta("immigration_population_initialized", true)
		StartupProfiler.end_stage(building_stage_name, {"type": type_id, "success": true, "status": saved_building.get("status", "constructing")})
		restored_building_index += 1
	StartupProfiler.end_stage("save.restore_buildings", {"buildings": building_data.size(), "restored": BuildManager.buildings.size(), "diagnostic_skipped": skip_building_restore, "diagnostic_skipped_index": skip_building_index})
	EpicProjectManager.from_save_dict(epic_data)
	return true

## Restore a road snapshot in O(N) expected time. The old repeated-pass loop
## invalidated the gateway-connectivity cache after each tile, then recomputed
## the full connected component for the next tile.
func _restore_roads_from_snapshot(road_data: Array, road_system: Node) -> bool:
	var gateway_position: Vector2i = RoadSystemScript.GATEWAY_ROAD_CELL
	var pending_levels: Dictionary = {}
	var gateway_was_saved := false
	var non_gateway_entry_count := 0
	for road_variant in road_data:
		if road_variant is Array and road_variant.size() >= 2:
			var road_position := Vector2i(int(road_variant[0]), int(road_variant[1]))
			if road_position == gateway_position:
				gateway_was_saved = true
				continue
			non_gateway_entry_count += 1
			var saved_level := int(road_variant[2]) if road_variant.size() >= 3 else 1
			# Preserve the old reverse-scan behavior if malformed input repeats a cell.
			pending_levels[road_position] = saved_level
		else:
			non_gateway_entry_count += 1

	if not gateway_was_saved and non_gateway_entry_count > 0:
		push_error("Saved region road network is missing its permanent highway gateway tile.")
		return false
	if not bool(road_system.call("restore_road", gateway_position)):
		push_error("Saved region highway gateway could not be restored.")
		return false

	var frontier: Array[Vector2i] = [gateway_position]
	var cursor := 0
	var cardinal_directions: Array[Vector2i] = [
		Vector2i.UP,
		Vector2i.DOWN,
		Vector2i.LEFT,
		Vector2i.RIGHT
	]
	while cursor < frontier.size():
		var connected_cell := frontier[cursor]
		cursor += 1
		for direction in cardinal_directions:
			var neighbour := connected_cell + direction
			if not pending_levels.has(neighbour):
				continue
			var saved_level := int(pending_levels[neighbour])
			if not bool(road_system.call("restore_road", neighbour, saved_level)):
				continue
			pending_levels.erase(neighbour)
			frontier.append(neighbour)

	if not pending_levels.is_empty():
		push_error("Saved region road network contains disconnected or invalid tiles (%d remaining)." % pending_levels.size())
		return false
	# All restore_road() calls invalidated the cache. Build it once after the
	# complete connected graph exists, not once for every restored road tile.
	if road_system.has_method("get_gateway_connected_roads"):
		road_system.call("get_gateway_connected_roads")
	return true

func load_region_snapshot(snapshot: Dictionary) -> bool:
	var scene = get_tree().current_scene
	if scene == null or scene.get_node_or_null("World/RoadSystem") == null:
		return false
	is_loading = true
	var previous_simoleons := EconomyManager.simoleons
	EconomyManager.simoleons = 100000000
	var success := _restore_region_world(
		snapshot.get("roads", []),
		snapshot.get("buildings", []),
		snapshot.get("epic_projects", {}),
		true,
		snapshot.get("land_expansion", {})
	)
	EconomyManager.simoleons = previous_simoleons
	if not success:
		is_loading = false
		return false
	# Every region owns an independent warehouse. A never-visited region starts
	# with an empty default-capacity warehouse; older snapshots migrate empty.
	var regional_storage: Dictionary = snapshot.get("storage", {
		"capacity": StorageManager.DEFAULT_CAPACITY,
		"items": {}
	})
	StorageManager.from_save_dict(regional_storage)
	StorageManager.storage_changed.emit()
	StorageManager.capacity_changed.emit(StorageManager.max_capacity)
	ServiceManager.recalculate_from_buildings()
	var restored_population := 0
	for building in BuildManager.buildings.values():
		if not is_instance_valid(building) or building.status != "completed":
			continue
		if str(building.definition.get("category", "")) == "residential":
			restored_population += int(building.current_population)
		else:
			restored_population += int(building.definition.get("population", 0))
	GameManager.population = maxi(0, restored_population)
	GameManager.happiness = float(snapshot.get("happiness", 100.0))
	HappinessManager.reset_transient_city_state()
	GameManager.population_changed.emit(GameManager.population)
	GameManager.happiness_changed.emit(GameManager.happiness)
	is_loading = false
	# Re-score this region now; do not show stale cached happiness from another region.
	HappinessManager.recalculate_city()
	return true


func _notification(what: int) -> void:
	if what == NOTIFICATION_WM_CLOSE_REQUEST:
		save_game()
