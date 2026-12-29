extends CanvasLayer

const Icons = preload("res://scripts/ui/Icons.gd")
const LevelUpEffectScript = preload("res://scripts/ui/LevelUpEffect.gd")
const LandExpansionPanelScript = preload("res://scripts/ui/LandExpansionPanel.gd")
const CurrencyPanelsScript = preload("res://scripts/ui/CurrencyPanels.gd")
const BuildingNotificationLayerScript = preload("res://scripts/ui/BuildingNotificationLayer.gd")
const CityNameBannerScript = preload("res://scripts/ui/CityNameBanner.gd")
const NativeUITouchRouter = preload("res://scripts/ui/NativeUITouchRouter.gd")
const CityKeyboardLayout = preload("res://scripts/ui/CityKeyboardLayout.gd")

const STORAGE_CAPACITY_UPGRADE_GAIN := 5

const SERVICE_GROUPS := [
	{"id":"power", "label":"Power", "buildings":["power_wind", "power_coal", "power_wind_deluxe", "power_solar", "power_oil", "power_nuclear"]},
	{"id":"water", "label":"Water", "buildings":["water_tower", "water_pump"]},
	{"id":"sewage", "label":"Sewage", "buildings":["sewage_small", "sewage_basic", "sewage_deluxe"]},
	{"id":"waste", "label":"Waste", "buildings":["waste_dump_small", "waste_dump", "waste_incinerator", "waste_recycling"]},
	{"id":"fire", "label":"Fire", "buildings":["fire_station_small", "fire_station", "fire_station_deluxe"]},
	{"id":"police", "label":"Police", "buildings":["police_station", "police_small", "police_basic", "police_precinct"]},
	{"id":"health", "label":"Health", "buildings":["clinic_small", "clinic", "hospital"]},
	{"id":"government", "label":"Government", "buildings":["town_hall", "epic_projects_department"]},
	{"id":"trade", "label":"Trade", "buildings":["trade_depot", "global_trade_hq", "cargo_port"]}
]
const SPECIALIZATION_GROUPS := [
	{"id":"education", "label":"Education", "buildings":["public_library"]},
	{"id":"transportation", "label":"Transportation", "buildings":[]},
	{"id":"entertainment", "label":"Entertainment", "buildings":["arts_center", "performing_arts_hall"]},
	{"id":"gambling", "label":"Gambling", "buildings":[]},
	{"id":"landmarks", "label":"Landmarks", "buildings":["city_museum", "historic_landmark"]},
	{"id":"worship", "label":"Worship", "buildings":[]}
]
const PARK_GROUPS := [
	{"id":"parks", "label":"Parks & Greenery", "icon":"parks", "buildings":["park_small", "public_plaza", "botanical_garden"]},
	{"id":"regional_farms", "label":"Regional Farms & Groves", "icon":"parks", "buildings":["coconut_grove", "snowberry_farm", "cactus_farm", "herb_garden", "olive_grove"]}
]

# The atlas does not currently contain a banknote glyph, so SimCash uses this
# SimCash and all other HUD glyphs use local transparent PNG assets.
class LoginRequiredDotVisual extends Control:
	func _draw() -> void:
		var center := size * 0.5
		var radius := minf(size.x, size.y) * 0.34
		draw_circle(center + Vector2(0.0, 1.5), radius + 2.0, Color(0.0, 0.0, 0.0, 0.75))
		draw_circle(center, radius, Color("#FF4D5E"))
		draw_circle(center + Vector2(-radius * 0.28, -radius * 0.30), radius * 0.24, Color("#FFE6E9"))

class BanknoteGlyph extends Control:
	func _draw() -> void:
		var note := Rect2(Vector2(5.0, 12.0), Vector2(size.x - 10.0, size.y - 24.0))
		draw_rect(note, Color("#4CD964"), true)
		draw_rect(note, Color("#D9FFE1"), false, 1.4)
		draw_circle(size * 0.5, 10.0, Color("#D9FFE1"))
		draw_line(Vector2(12, 18), Vector2(20, 18), Color("#D9FFE1"), 2.4)
		draw_line(Vector2(size.x - 20, size.y - 18), Vector2(size.x - 12, size.y - 18), Color("#D9FFE1"), 2.4)

# Procedural Mayor Level badge: no raster icon, with a glossy purple face and live XP ring.
class LevelBadgeVisual extends Control:
	var progress_fraction: float = 0.0

	func set_progress(value: float) -> void:
		progress_fraction = clampf(value, 0.0, 1.0)
		queue_redraw()

	func _draw() -> void:
		var center := size * 0.5
		var radius := minf(size.x, size.y) * 0.5 - 4.0
		# Soft drop shadow and metallic outer rim.
		draw_circle(center + Vector2(0.0, 2.5), radius + 2.0, Color(0.035, 0.018, 0.075, 0.42))
		draw_circle(center, radius + 2.0, Color("#F5A7FF"))
		draw_circle(center, radius - 1.0, Color("#63218C"))
		# Deep violet face with a subtle offset highlight for a polished 3D finish.
		draw_circle(center + Vector2(0.0, 1.0), radius - 4.0, Color("#8F25C7"))
		draw_circle(center + Vector2(-7.0, -10.0), radius * 0.58, Color(1.0, 0.78, 1.0, 0.13))
		draw_arc(center, radius - 7.0, PI * 1.08, PI * 1.92, 36, Color(1.0, 0.86, 1.0, 0.30), 2.2, true)
		# Dark track and bright magenta XP arc remain visible around the entire badge.
		draw_arc(center, radius + 0.5, -PI * 0.5, PI * 1.5, 72, Color("#42134F"), 5.5, true)
		if progress_fraction > 0.0:
			draw_arc(center, radius + 0.5, -PI * 0.5, -PI * 0.5 + TAU * progress_fraction, 72, Color("#F45AF0"), 5.5, true)
		draw_arc(center, radius - 4.0, PI * 1.08, PI * 1.90, 48, Color(1.0, 0.86, 1.0, 0.18), 1.2, true)

class LockGlyph extends Control:
	func _ready() -> void:
		name = "LockGlyph"
		mouse_filter = Control.MOUSE_FILTER_IGNORE
	func _draw() -> void:
		var lock_color := Color("#FFD98A")
		var body := Rect2(Vector2(size.x * 0.18, size.y * 0.48), Vector2(size.x * 0.64, size.y * 0.42))
		draw_rect(body, lock_color, true)
		draw_arc(Vector2(size.x * 0.5, size.y * 0.49), size.x * 0.22, PI, TAU, 16, lock_color, maxf(1.5, size.x * 0.09))

# A transparent, polygon-hit-tested GUI target projected onto the selected
# building footprint. It accepts only the matching building's production item.
class ProductionBuildingDropTarget extends Control:
	var hit_polygon := PackedVector2Array()
	var highlighted := false

	func _has_point(point: Vector2) -> bool:
		return hit_polygon.size() >= 3 and Geometry2D.is_point_in_polygon(point, hit_polygon)

	func _draw() -> void:
		if not highlighted or hit_polygon.size() < 3:
			return
		draw_colored_polygon(hit_polygon, Color(0.20, 0.78, 1.0, 0.12))
		var outline := hit_polygon.duplicate()
		outline.append(hit_polygon[0])
		draw_polyline(outline, Color(0.45, 0.88, 1.0, 0.95), 3.0, true)

@onready var status_label: Label = $StatusLabel

var _city_name_banner: Control
var submenu: HBoxContainer
var submenu_scroll: ScrollContainer
var bottom_actions: HBoxContainer
var active_service_group := ""
var active_specialization_group := ""
var submenu_level := 0
var active_category := ""
var level_label: Label
var level_badge_visual: LevelBadgeVisual
var population_label: Label
var happiness_label: Label
var xp_progress: ProgressBar
var xp_text: Label
var xp_info_panel: PanelContainer
var xp_info_label: Label
var storage_label: Label
var storage_panel: PanelContainer
var storage_overlay: Control
var production_panel: PanelContainer
var production_overlay: Control
var city_needs_overlay: Control
var residential_overlay: Control
var epic_project_overlay: Control
var achievements_overlay: Control
var regions_overlay: Control
var _epic_panel_building: Building = null
var simoleons_label: Label
var simcash_label: Label
var keys_label: Label
var currency_panels
var _last_simcash_value := -1
var _ui_scale := 1.0
var _weather_button: Button
var _weather_panel: PanelContainer
var _level_up_queue: Array[Dictionary] = []
var _level_up_effect = null
var _level_up_camera: Camera3D
var _level_up_camera_origin: Vector3 = Vector3.ZERO
var _level_up_shake_elapsed := 0.0
var _production_timer_labels: Array[Label] = []
var _production_progress_bars: Array[ProgressBar] = []
var _production_building: Building = null
var _production_world_orbit: Node3D = null
var _production_orbit_buttons: Array[Button] = []
var _residential_world_orbit: Node3D = null
var _residential_orbit_buttons: Array[Button] = []
var _residential_drag_item_id: String = ""
var _residential_dragging: bool = false
var _residential_drag_start_position: Vector2 = Vector2.ZERO
var _residential_drag_pointer: Vector2 = Vector2.ZERO
var _residential_drag_preview: TextureRect = null
var _residential_drag_source_card: Button = null
var _residential_touch_drag_active := false
var _residential_touch_drag_index := -1
var _residential_touch_drag_card: Button = null
var _residential_touch_drag_home: Building = null
var _residential_touch_drag_item_id := ""
var _residential_touch_drag_required_amount := 0
var _residential_drop_highlight: Node2D = null
var _residential_drop_ring: Line2D = null
var _residential_rewards_panel: Control = null
var _residential_service_panel: PanelContainer = null
var _residential_title_panel: PanelContainer = null
var _residential_spotlight: ColorRect = null
var _residential_material_cards: Array[Control] = []
var _residential_carousel_elapsed: float = 0.0
var _residential_building: Building = null
var _residential_navigation_buildings: Array[Building] = []
var _residential_navigation_container: HBoxContainer = null
var _residential_navigation_buttons: Array[Button] = []
var _residential_navigation_label: Label = null
var _residential_navigation_transitioning := false
var _residential_navigation_rebuilding := false
var _residential_expanded_panel: Control = null
var _residential_expanded_parent: Control = null
var _residential_expanded_placeholder: Control = null
var _residential_expanded_index := -1
var _residential_expanded_position := Vector2.ZERO
var _residential_expanded_global_position := Vector2.ZERO
var _residential_expanded_size := Vector2.ZERO
var _residential_expanded_scale := Vector2.ONE
var _residential_expanded_pivot_offset := Vector2.ZERO
var _residential_expanded_z_index := 0
var _residential_expanded_z_as_relative := true
var _residential_expanded_mouse_filter := Control.MOUSE_FILTER_STOP
var _residential_detail_modal: Control = null
var _residential_detail_tween: Tween = null
var _touch_selected_production_item := ""
var _touch_selected_production_building_id := 0
var _procurement_home: Building = null
var _procurement_supplier_building_id := ""
var _procurement_item_id := ""
var _procurement_target_type_id := ""
var _production_touch_drag_active := false
var _production_touch_dragged := false
var _production_touch_drag_index := -1
var _production_touch_drag_origin := Vector2.ZERO
var _production_touch_drag_item_id := ""
var _production_touch_drag_building: Building = null
var _production_touch_drag_source_button: Button = null
var _production_touch_drag_ghost: Control = null
var _native_ui_touch_targets: Dictionary = {}
var _native_ui_touch_origins: Dictionary = {}
var _native_ui_touch_last_positions: Dictionary = {}
var _native_ui_touch_scrolls: Dictionary = {}
var _native_ui_touch_dragged: Dictionary = {}
var _native_ui_touch_excluded: Dictionary = {}
const NATIVE_UI_TOUCH_DRAG_THRESHOLD := 12.0
var _production_tick_accum := 0.0
var _factory_ready_scan_accum := 0.0
var _building_notification_layer: Control
var _residential_focus_mode := false
var catalog_info_panel: PanelContainer
var catalog_base_bar: PanelContainer
var catalog_advisor: Control
var context_header: PanelContainer
var context_header_title: Label
var context_header_subtitle: Label
var context_header_icons: HBoxContainer
var service_warning_panel: PanelContainer
var trade_overlay: Control
var trade_panel: PanelContainer
var settings_overlay: Control
var _city_registration_previous_tree_paused := false
var _city_registration_modal_active := false
var _city_registration_previous_hud_process_mode: int = Node.PROCESS_MODE_INHERIT
var _city_registration_keyboard_poll_accum := 0.0
var _city_registration_last_keyboard_request_ms := 0
var _city_registration_keyboard_requested_at_ms := 0
var _city_registration_ime_height_observed := false
var _city_registration_viewport_was_resized := false
var _city_registration_initial_viewport_size := Vector2.ZERO
var _settings_login_indicator: Control
var _settings_login_blink_timer: Timer
var _settings_account_status: Label
var _settings_account_action: Button
var _settings_profile_avatar: TextureRect
var _settings_avatar_placeholder: TextureRect
var _settings_avatar_request_url := ""
var placement_controls: PanelContainer
var _trade_active_tab := "depot"
var _regional_trade_source_id := ""
var _regional_trade_target_id := ""
var _regional_trade_item_id := ""
var _regional_trade_amount := 1
var service_warning_label: Label
var _service_warning_rows: VBoxContainer
var _service_warning_scroll: ScrollContainer
var _service_warning_dismissed := false
var _service_warning_signature := ""
var _service_warning_pulse_tween: Tween
var _service_warning_pulse_target: Control
var _service_warning_pulse_button: Button
var _catalog_selected_type := ""
var _unlock_advisor_root: Control
var _unlock_advisor_title: Label
var _unlock_advisor_message: Label
var _unlock_advisor_action: Label
var _starter_more_actions_open := false


static func responsive_scale_for_viewport(viewport_size: Vector2) -> float:
	# Compact landscape phones often expose only 360–480 logical vertical pixels.
	# A 0.90 floor makes the bottom catalog and action dock consume too much of
	# that height, leaving the right category rail almost unusable. Scale all
	# controls from the available logical viewport while preserving a readable
	# minimum touch size and the existing desktop upper bound.
	if viewport_size.x <= 0.0 or viewport_size.y <= 0.0:
		return 0.62
	return clampf(minf(viewport_size.x / 1280.0, viewport_size.y / 720.0), 0.62, 1.20)

func _ready() -> void:
	# The saved city is restored asynchronously by GameBootstrap. Do not decide
	# whether this is a first-entry city until SaveManager has finished loading.
	SaveManager.load_completed.connect(_on_city_load_completed)
	# Keep the existing gameplay signal wiring intact.
	PlayerAccountManager.session_changed.connect(_on_settings_account_session_changed)
	PlayerAccountManager.profile_loaded.connect(_on_settings_profile_loaded)
	PlayerAccountManager.profile_save_failed.connect(_on_settings_profile_save_failed)
	SaveManager.save_failed.connect(_on_local_save_failed)
	PlayerAccountManager.authentication_feedback.connect(_on_settings_account_feedback)
	PlayerAccountManager.profile_identity_changed.connect(_refresh_settings_account_section)
	PlayerAccountManager.profile_loaded.connect(_on_city_banner_profile_loaded)
	PlayerAccountManager.city_name_registration_feedback.connect(_on_city_name_registration_feedback)
	PlayerAccountManager.city_name_updated.connect(_on_city_name_updated)
	_settings_login_blink_timer = Timer.new()
	_settings_login_blink_timer.wait_time = 0.55
	_settings_login_blink_timer.one_shot = false
	_settings_login_blink_timer.timeout.connect(_blink_settings_login_indicator)
	add_child(_settings_login_blink_timer)
	_settings_login_blink_timer.start()
	GameManager.level_changed.connect(_on_level_changed)
	GameManager.population_changed.connect(_on_population_changed)
	GameManager.happiness_changed.connect(_on_happiness_changed)
	HappinessManager.immigrants_arrived.connect(_on_immigrants_arrived)
	HappinessManager.immigration_advice.connect(_on_immigration_advice)
	HappinessManager.happiness_recalculated.connect(_on_city_happiness_recalculated)
	GameManager.xp_changed.connect(_on_xp_changed)
	GameManager.level_up_rewarded.connect(_on_level_up_rewarded)
	EconomyManager.simoleons_changed.connect(_on_simoleons_changed)
	EconomyManager.sim_cash_changed.connect(_on_sim_cash_changed)
	EconomyManager.keys_changed.connect(_on_keys_changed)
	StorageManager.storage_changed.connect(_on_storage_changed)
	CityDemandManager.city_needs_changed.connect(_on_city_needs_changed)
	BuildManager.placement_mode_changed.connect(_on_placement_mode)
	BuildManager.building_selection_blocked.connect(_on_building_selection_blocked)
	ServiceManager.power_changed.connect(_on_power_changed)
	ServiceManager.water_changed.connect(_on_water_changed)
	ServiceManager.sewage_changed.connect(_on_sewage_changed)
	ServiceManager.waste_changed.connect(_on_waste_changed)
	ServiceManager.workforce_changed.connect(_on_workforce_changed)
	TrafficManager.traffic_changed.connect(_on_traffic_changed)
	TradeManager.trade_state_changed.connect(_on_trade_state_changed)
	EpicProjectManager.epic_state_changed.connect(_on_epic_project_state_changed)
	AchievementManager.achievement_unlocked.connect(_on_achievement_unlocked)
	AchievementManager.state_changed.connect(_on_achievement_state_changed)
	RegionManager.region_changed.connect(_on_region_changed)
	RegionManager.region_state_changed.connect(_on_region_state_changed)
	PerformanceMonitor.benchmark_progress.connect(_on_performance_benchmark_progress)
	PerformanceMonitor.benchmark_finished.connect(_on_performance_benchmark_finished)

	var viewport_size := get_viewport().get_visible_rect().size
	_ui_scale = responsive_scale_for_viewport(viewport_size)
	_build_top_hud()
	_build_city_name_banner()
	_build_toolbars()
	_build_weather_controls()
	_building_notification_layer = BuildingNotificationLayerScript.new()
	_building_notification_layer.name = "BuildingNotificationLayer"
	_building_notification_layer.configure(self)
	add_child(_building_notification_layer)
	var land_expansion_panel := LandExpansionPanelScript.new()
	land_expansion_panel.name = "LandExpansionPanel"
	land_expansion_panel.advisor_requested.connect(_on_land_expansion_advisor_requested)
	add_child(land_expansion_panel)
	_build_service_warning_banner()
	get_viewport().size_changed.connect(_on_viewport_size_changed)
	_apply_responsive_layout()
	_update_all()
	status_label.text = ""



func _build_weather_controls() -> void:
	var top_right := get_node_or_null("TopRight") as VBoxContainer
	if not is_instance_valid(top_right):
		return
	var weather_button := Button.new()
	weather_button.name = "WeatherButton"
	weather_button.text = "Weather: Clear"
	weather_button.custom_minimum_size = Vector2(118.0, 34.0) * _ui_scale
	weather_button.add_theme_font_size_override("font_size", _popup_font_size(10))
	weather_button.add_theme_stylebox_override("normal", _toolbar_style(Color("#173B50"), Color("#75B7D0")))
	weather_button.add_theme_stylebox_override("hover", _toolbar_style(Color("#24566C"), Color("#A6DDF0")))
	weather_button.add_theme_stylebox_override("pressed", _toolbar_style(Color("#102C3C"), Color("#F0C75A")))
	weather_button.pressed.connect(_on_weather_button_pressed)
	top_right.add_child(weather_button)
	_weather_button = weather_button

	var panel := PanelContainer.new()
	panel.name = "WeatherSelectionPanel"
	panel.visible = false
	panel.z_index = 90
	panel.custom_minimum_size = Vector2(148.0, 202.0) * _ui_scale
	panel.set_anchors_preset(Control.PRESET_TOP_RIGHT)
	panel.offset_left = -158.0 * _ui_scale
	panel.offset_top = 122.0 * _ui_scale
	panel.offset_right = -12.0 * _ui_scale
	panel.offset_bottom = 326.0 * _ui_scale
	panel.add_theme_stylebox_override("panel", _toolbar_style(Color("#102B3B"), Color("#6FA8BF")))
	var content := VBoxContainer.new()
	content.add_theme_constant_override("separation", int(6.0 * _ui_scale))
	panel.add_child(content)
	var title := Label.new()
	title.text = "WEATHER"
	title.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	title.add_theme_font_size_override("font_size", _popup_font_size(11))
	title.add_theme_color_override("font_color", Color("#EAF7FC"))
	content.add_child(title)
	for weather in ["clear", "rain", "snow", "fog"]:
		var option := Button.new()
		option.name = "Weather_" + weather.capitalize()
		option.text = weather.capitalize()
		option.custom_minimum_size = Vector2(120.0, 30.0) * _ui_scale
		option.add_theme_font_size_override("font_size", _popup_font_size(10))
		option.add_theme_stylebox_override("normal", _toolbar_style(Color("#EAF4F8"), Color("#9CC9DA")))
		option.add_theme_stylebox_override("hover", _toolbar_style(Color("#D1EDF5"), Color("#F1C75B")))
		option.pressed.connect(_on_weather_selected.bind(weather))
		content.add_child(option)
	add_child(panel)
	_weather_panel = panel
	if DayNightWeatherManager.has_signal("weather_changed") and not DayNightWeatherManager.weather_changed.is_connected(_on_weather_changed):
		DayNightWeatherManager.weather_changed.connect(_on_weather_changed)
	_on_weather_changed(DayNightWeatherManager.current_weather)


func _on_weather_button_pressed() -> void:
	if is_instance_valid(_weather_panel):
		_weather_panel.visible = not _weather_panel.visible


func _on_weather_selected(weather: String) -> void:
	if DayNightWeatherManager.set_weather(weather):
		_on_weather_changed(weather)


func _on_weather_changed(weather: String) -> void:
	if is_instance_valid(_weather_button):
		_weather_button.text = "Weather: " + weather.capitalize()
	if is_instance_valid(_weather_panel):
		_weather_panel.visible = false


func _on_city_load_completed(_success: bool) -> void:
	# load_completed is emitted after SaveManager has restored the active region
	# and recalculated its authoritative happiness. Defer one frame so the
	# bootstrap can finish its post-load cleanup before inspecting the city.
	call_deferred("_apply_calm_first_entry_presentation")


func _apply_calm_first_entry_presentation() -> void:
	# This is called only after SaveManager.load_completed. A populated saved
	# city must explicitly restore these rows in case a previous entry-state
	# pass hid them before the save finished restoring its buildings.
	var happiness_row := get_node_or_null("TopHUD/TopLeftStats/HappinessStatRow") as Control
	var experience_row := get_node_or_null("TopHUD/TopLeftStats/ExperienceRow") as Control
	if not BuildManager.buildings.is_empty():
		if is_instance_valid(happiness_row):
			happiness_row.show()
		if is_instance_valid(experience_row):
			experience_row.show()
		var populated_left_stack := get_node_or_null("TopHUD/TopLeftStats") as Control
		if is_instance_valid(populated_left_stack):
			populated_left_stack.custom_minimum_size = Vector2(470.0, 170.0) * _ui_scale
		return
	var xp_panel := get_node_or_null("TopHUD/MayorLevelInfoPanel") as Control
	if is_instance_valid(happiness_row):
		happiness_row.hide()
	if is_instance_valid(experience_row):
		experience_row.hide()
	if is_instance_valid(xp_panel):
		xp_panel.hide()
	var left_stack := get_node_or_null("TopHUD/TopLeftStats") as Control
	if is_instance_valid(left_stack):
		left_stack.custom_minimum_size = Vector2(300.0, 94.0) * _ui_scale
	var toolbar_items := get_node_or_null("RightToolbar/CategoryScroll/RightToolbarContent/RightToolbarItems") as VBoxContainer
	if is_instance_valid(toolbar_items):
		for child in toolbar_items.get_children():
			if child is Control:
				child.visible = child.name == "Tool_Residential"
	var land_button := get_node_or_null("RightToolbar/CategoryScroll/RightToolbarContent/Tool_LandExpansion") as Control
	if is_instance_valid(land_button):
		land_button.hide()
	var residential_button := get_node_or_null("RightToolbar/CategoryScroll/RightToolbarContent/RightToolbarItems/Tool_Residential") as Button
	if is_instance_valid(residential_button):
		residential_button.tooltip_text = "Build your first home"
		if not residential_button.pressed.is_connected(_reveal_starter_build_categories):
			residential_button.pressed.connect(_reveal_starter_build_categories)
	var actions := get_node_or_null("BottomActions") as HBoxContainer
	if is_instance_valid(actions):
		for child in actions.get_children():
			if child is Control:
				child.visible = child.name == "SettingsAction"
		var more_button := Button.new()
		more_button.name = "MoreActionsButton"
		more_button.text = "•••"
		more_button.tooltip_text = "More city options"
		more_button.custom_minimum_size = Vector2(70.0, 76.0) * _ui_scale
		more_button.focus_mode = Control.FOCUS_NONE
		more_button.pressed.connect(_toggle_starter_more_actions)
		actions.add_child(more_button)
		more_button.visible = true

func _reveal_starter_build_categories() -> void:
	var toolbar_items := get_node_or_null("RightToolbar/CategoryScroll/RightToolbarContent/RightToolbarItems") as VBoxContainer
	if not is_instance_valid(toolbar_items):
		return
	for child in toolbar_items.get_children():
		if child is Control:
			child.show()
	var land_button := get_node_or_null("RightToolbar/CategoryScroll/RightToolbarContent/Tool_LandExpansion") as Control
	if is_instance_valid(land_button):
		land_button.show()

func _toggle_starter_more_actions() -> void:
	var actions := get_node_or_null("BottomActions") as HBoxContainer
	if not is_instance_valid(actions):
		return
	_starter_more_actions_open = not _starter_more_actions_open
	for child in actions.get_children():
		if child is Control:
			child.visible = _starter_more_actions_open or child.name in ["SettingsAction", "MoreActionsButton"]
	var more_button := get_node_or_null("BottomActions/MoreActionsButton") as Button
	if is_instance_valid(more_button):
		more_button.text = "×" if _starter_more_actions_open else "•••"
		more_button.tooltip_text = "Close city options" if _starter_more_actions_open else "More city options"


func _on_building_selection_blocked(type_id: String, reason: String, next_step: String) -> void:
	var title := str(BuildManager.building_types.get(type_id, {}).get("name", type_id))
	_show_unlock_advisor(title, reason, next_step)


func _on_land_expansion_advisor_requested(item_title: String, reason: String, next_step: String) -> void:
	_show_unlock_advisor(item_title, reason, next_step)

func _on_land_expansion_pressed() -> void:
	open_land_expansion_for_tile()


func open_land_expansion_for_tile(tile: Vector2i = Vector2i(999, 999)) -> void:
	var panel := get_node_or_null("LandExpansionPanel")
	if is_instance_valid(panel) and panel.has_method("open_panel"):
		panel.call("open_panel", tile)

func _on_viewport_size_changed() -> void:
	_apply_responsive_layout()
	var city_modal := get_node_or_null("ChangeCityNameDialog") as Control
	if is_instance_valid(city_modal):
		var form_scroll := city_modal.find_child("CityNameFormScroll", true, false) as ScrollContainer
		if is_instance_valid(form_scroll):
			var viewport_height := get_viewport().get_visible_rect().size.y
			form_scroll.custom_minimum_size.y = minf(300.0, maxf(180.0, viewport_height * 0.56))
	if is_instance_valid(storage_panel):
		_show_storage_panel()
	if is_instance_valid(production_panel) and is_instance_valid(_production_building):
		open_production_panel(_production_building)

func _apply_responsive_layout() -> void:
	var viewport_size := get_viewport().get_visible_rect().size
	if viewport_size.x <= 0.0 or viewport_size.y <= 0.0:
		return
	var scale_factor := responsive_scale_for_viewport(viewport_size)
	if is_instance_valid(_city_name_banner):
		var banner_width := minf(360.0 * scale_factor, viewport_size.x - 28.0 * scale_factor)
		_city_name_banner.offset_left = -banner_width * 0.5
		_city_name_banner.offset_right = banner_width * 0.5
		_city_name_banner.offset_top = 10.0 * scale_factor
		_city_name_banner.offset_bottom = 78.0 * scale_factor
		_city_name_banner.custom_minimum_size = Vector2(banner_width, 68.0 * scale_factor)
	if is_instance_valid(status_label):
		# Status feedback belongs above the bottom action dock, never underneath it.
		var status_width := minf(730.0 * scale_factor, viewport_size.x - 24.0 * scale_factor)
		status_label.anchor_left = 0.5
		status_label.anchor_right = 0.5
		status_label.anchor_top = 1.0
		status_label.anchor_bottom = 1.0
		status_label.offset_left = -status_width * 0.5
		status_label.offset_right = status_width * 0.5
		status_label.offset_top = -188.0 * scale_factor
		status_label.offset_bottom = -122.0 * scale_factor
		status_label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		status_label.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	var submenu_control := get_node_or_null("ToolSubmenuScroll") as Control
	if submenu_control:
		submenu_control.anchor_left = 0.15
		submenu_control.anchor_right = 0.95
		submenu_control.anchor_top = 1.0
		submenu_control.anchor_bottom = 1.0
		submenu_control.offset_left = 0.0
		submenu_control.offset_right = 0.0
		submenu_control.offset_top = -202.0 * scale_factor
		submenu_control.offset_bottom = -8.0 * scale_factor
	# Keep the three currency capsules constrained to their intended top-right
	# footprint. The service-warning panel is a separate overlay and must never
	# change the currency stack's available width.
	var currency_stack := get_node_or_null("TopHUD/TopRightCurrencies") as Control
	if currency_stack:
		currency_stack.anchor_left = 1.0
		currency_stack.anchor_right = 1.0
		currency_stack.anchor_top = 0.0
		currency_stack.anchor_bottom = 0.0
		currency_stack.offset_left = -276.0 * scale_factor
		currency_stack.offset_right = -10.0 * scale_factor
		currency_stack.offset_top = 8.0 * scale_factor
		currency_stack.offset_bottom = 194.0 * scale_factor
	var toolbar := get_node_or_null("RightToolbar") as Control
	if toolbar:
		# Keep the right rail above the horizontally scrolling building catalog
		# whenever it is open; otherwise reserve the bottom action dock.
		var width := 116.0 * scale_factor
		var bottom_offset := -120.0 * scale_factor
		if is_instance_valid(submenu_control) and submenu_control.visible:
			bottom_offset = submenu_control.offset_top - 8.0 * scale_factor
		toolbar.anchor_left = 1.0
		toolbar.anchor_right = 1.0
		toolbar.anchor_top = 0.30
		toolbar.anchor_bottom = 1.0
		toolbar.offset_left = -width - 8.0 * scale_factor
		toolbar.offset_right = -6.0 * scale_factor
		toolbar.offset_top = 0.0
		toolbar.offset_bottom = bottom_offset
	var left_stats := get_node_or_null("TopHUD/TopLeftStats") as Control
	if left_stats:
		# Keep the complete HUD stack aligned to a consistent inset from the left screen edge.
		left_stats.position.x = 14.0 * scale_factor
	if is_instance_valid(service_warning_panel):
		var warning_width := minf(680.0, maxf(240.0, viewport_size.x - 24.0 * scale_factor))
		service_warning_panel.offset_left = -warning_width * 0.5
		service_warning_panel.offset_right = warning_width * 0.5
		service_warning_panel.offset_top = 112.0 * scale_factor
		var warning_rows_height := _service_warning_scroll.custom_minimum_size.y if is_instance_valid(_service_warning_scroll) else 0.0
		service_warning_panel.offset_bottom = service_warning_panel.offset_top + 76.0 * scale_factor + warning_rows_height
	if catalog_base_bar:
		catalog_base_bar.anchor_left = 0.15
		catalog_base_bar.anchor_right = 0.95
		catalog_base_bar.anchor_top = 1.0
		catalog_base_bar.anchor_bottom = 1.0
		catalog_base_bar.offset_left = 0.0
		catalog_base_bar.offset_right = 0.0
		catalog_base_bar.offset_top = -94.0 * scale_factor
		catalog_base_bar.offset_bottom = -8.0 * scale_factor
	if catalog_advisor:
		catalog_advisor.anchor_left = 0.0
		catalog_advisor.anchor_right = 0.15
		catalog_advisor.anchor_top = 1.0
		catalog_advisor.anchor_bottom = 1.0
		catalog_advisor.offset_left = 0.0
		catalog_advisor.offset_right = 0.0
		catalog_advisor.offset_top = -282.0 * scale_factor
		catalog_advisor.offset_bottom = -2.0 * scale_factor
	var catalog_close := get_node_or_null("CatalogCloseButton") as Control
	if catalog_close:
		catalog_close.anchor_left = 0.95
		catalog_close.anchor_right = 1.0
		catalog_close.anchor_top = 1.0
		catalog_close.anchor_bottom = 1.0
		catalog_close.offset_left = 0.0
		catalog_close.offset_right = -8.0 * scale_factor
		catalog_close.offset_top = -94.0 * scale_factor
		catalog_close.offset_bottom = -8.0 * scale_factor
	if context_header:
		var header_width := minf(viewport_size.x * 0.46, 600.0 * scale_factor)
		context_header.anchor_left = 0.5
		context_header.anchor_right = 0.5
		context_header.anchor_top = 0.0
		context_header.anchor_bottom = 0.0
		context_header.offset_left = -header_width * 0.5
		context_header.offset_right = header_width * 0.5
		context_header.offset_top = 76.0 * scale_factor
		context_header.offset_bottom = 230.0 * scale_factor
	var actions := get_node_or_null("BottomActions") as Control
	if actions:
		var half_actions := minf(viewport_size.x * 0.42, 360.0 * scale_factor)
		actions.offset_left = -half_actions
		actions.offset_right = half_actions
		actions.offset_top = -112.0 * scale_factor
		actions.offset_bottom = -12.0 * scale_factor

func _build_top_hud() -> void:
	# Hide scene-authored legacy counters; build the reference's two-corner layout.
	for old_path in ["TopLeft", "TopRight"]:
		var old_node := get_node_or_null(old_path)
		if old_node:
			old_node.hide()
			old_node.mouse_filter = Control.MOUSE_FILTER_IGNORE

	var top_hud := Control.new()
	top_hud.name = "TopHUD"
	top_hud.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	top_hud.mouse_filter = Control.MOUSE_FILTER_PASS
	top_hud.z_index = 20
	add_child(top_hud)

	var left_stack := VBoxContainer.new()
	left_stack.name = "TopLeftStats"
	left_stack.set_anchors_preset(Control.PRESET_TOP_LEFT)
	left_stack.position = Vector2(14, 10)
	left_stack.custom_minimum_size = Vector2(470, 170) * _ui_scale
	left_stack.add_theme_constant_override("separation", 5)
	left_stack.mouse_filter = Control.MOUSE_FILTER_PASS
	top_hud.add_child(left_stack)

	var top_stats := HBoxContainer.new()
	top_stats.name = "PrimaryCityStats"
	top_stats.add_theme_constant_override("separation", 8)
	top_stats.mouse_filter = Control.MOUSE_FILTER_PASS
	left_stack.add_child(top_stats)

	var level_badge := Control.new()
	level_badge.name = "LevelBadge"
	level_badge.custom_minimum_size = Vector2(88, 88) * _ui_scale
	level_badge.mouse_filter = Control.MOUSE_FILTER_STOP
	level_badge.tooltip_text = "Mayor Level. The ring shows progress toward the next level. Earn XP through building, production, achievements and sustained city happiness."
	top_stats.add_child(level_badge)
	level_badge_visual = LevelBadgeVisual.new()
	level_badge_visual.name = "LevelBadgeVisual"
	level_badge_visual.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	level_badge_visual.mouse_filter = Control.MOUSE_FILTER_IGNORE
	level_badge.add_child(level_badge_visual)
	level_label = Label.new()
	level_label.name = "LevelValue"
	level_label.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	level_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	level_label.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	level_label.add_theme_font_size_override("font_size", int(36 * _ui_scale))
	level_label.add_theme_color_override("font_color", Color.WHITE)
	level_label.add_theme_color_override("font_outline_color", Color("#4B145F"))
	level_label.add_theme_constant_override("outline_size", 4)
	level_label.add_theme_color_override("font_shadow_color", Color(0.08, 0.015, 0.12, 0.85))
	level_label.add_theme_constant_override("shadow_offset_x", 1)
	level_label.add_theme_constant_override("shadow_offset_y", 2)
	level_label.mouse_filter = Control.MOUSE_FILTER_IGNORE
	level_badge.add_child(level_label)
	level_badge_visual.set_progress(float(GameManager.experience) / float(maxi(1, GameManager.get_xp_needed())))

	population_label = _add_stat_bar(top_stats, "population", "0", Color("#4BA3FF"), "City population", 142)
	storage_label = _add_stat_bar(top_stats, "storage", "0/30", Color("#5BB8F5"), "Open City Storage inventory", 132, _on_storage_pressed)

	var happiness_row := HBoxContainer.new()
	happiness_row.name = "HappinessStatRow"
	happiness_row.add_theme_constant_override("separation", 8)
	happiness_row.mouse_filter = Control.MOUSE_FILTER_PASS
	left_stack.add_child(happiness_row)
	happiness_label = _add_stat_bar(happiness_row, "happiness", "100%", Color("#A8E62E"), "Citizen happiness", 178)

	var xp_row := HBoxContainer.new()
	xp_row.name = "ExperienceRow"
	xp_row.add_theme_constant_override("separation", 8)
	xp_row.mouse_filter = Control.MOUSE_FILTER_IGNORE
	left_stack.add_child(xp_row)
	xp_text = _make_hud_value("0 / %d XP" % GameManager.get_xp_needed(), int(20 * _ui_scale))
	xp_text.custom_minimum_size = Vector2(105, 24) * _ui_scale
	xp_text.tooltip_text = "XP raises your Mayor Level. Earn it by placing/completing buildings, collecting production, unlocking achievements, and keeping average city happiness at 80 percent or higher for 60 seconds."
	xp_row.add_child(xp_text)
	xp_progress = ProgressBar.new()
	xp_progress.name = "ExperienceProgress"
	xp_progress.custom_minimum_size = Vector2(210, 18) * _ui_scale
	xp_progress.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	xp_progress.min_value = 0
	xp_progress.max_value = GameManager.get_xp_needed()
	xp_progress.value = GameManager.experience
	xp_progress.show_percentage = false
	xp_progress.tooltip_text = "Progress toward the next Mayor Level. The number shows current XP / XP required."
	xp_progress.mouse_filter = Control.MOUSE_FILTER_IGNORE
	xp_row.add_child(xp_progress)
	var xp_info_button := Button.new()
	xp_info_button.name = "MayorLevelInfoButton"
	xp_info_button.text = "?"
	xp_info_button.custom_minimum_size = Vector2(30, 28) * _ui_scale
	xp_info_button.focus_mode = Control.FOCUS_NONE
	xp_info_button.tooltip_text = "Tap to learn how Mayor Level and XP work."
	xp_info_button.pressed.connect(_toggle_xp_info_panel)
	_add_theme_color(xp_info_button, Color("#79C9F2"))
	xp_row.add_child(xp_info_button)

	xp_info_panel = PanelContainer.new()
	xp_info_panel.name = "MayorLevelInfoPanel"
	xp_info_panel.position = Vector2(14, 194) * _ui_scale
	xp_info_panel.custom_minimum_size = Vector2(520, 220) * _ui_scale
	xp_info_panel.size = xp_info_panel.custom_minimum_size
	xp_info_panel.z_index = 45
	xp_info_panel.mouse_filter = Control.MOUSE_FILTER_STOP
	var xp_panel_style := StyleBoxFlat.new()
	xp_panel_style.bg_color = Color(0.055, 0.09, 0.14, 0.96)
	xp_panel_style.border_color = Color("#79C9F2")
	xp_panel_style.set_border_width_all(3)
	xp_panel_style.set_corner_radius_all(20)
	xp_panel_style.content_margin_left = 22
	xp_panel_style.content_margin_right = 22
	xp_panel_style.content_margin_top = 18
	xp_panel_style.content_margin_bottom = 18
	xp_info_panel.add_theme_stylebox_override("panel", xp_panel_style)
	top_hud.add_child(xp_info_panel)
	var xp_panel_content := VBoxContainer.new()
	xp_panel_content.add_theme_constant_override("separation", 5)
	xp_info_panel.add_child(xp_panel_content)
	var xp_panel_header := HBoxContainer.new()
	xp_panel_content.add_child(xp_panel_header)
	var xp_panel_title := Label.new()
	xp_panel_title.text = "MAYOR LEVEL PROGRESS"
	xp_panel_title.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	xp_panel_title.add_theme_color_override("font_color", Color("#FFE28A"))
	xp_panel_title.add_theme_font_size_override("font_size", int(19 * _ui_scale))
	xp_panel_header.add_child(xp_panel_title)
	var xp_panel_close := Button.new()
	xp_panel_close.name = "MayorLevelInfoClose"
	xp_panel_close.text = "×"
	xp_panel_close.custom_minimum_size = Vector2(48, 44) * _ui_scale
	xp_panel_close.add_theme_font_size_override("font_size", int(30 * _ui_scale))
	xp_panel_close.focus_mode = Control.FOCUS_NONE
	xp_panel_close.pressed.connect(func() -> void: xp_info_panel.hide())
	xp_panel_header.add_child(xp_panel_close)
	xp_info_label = Label.new()
	xp_info_label.name = "MayorLevelInfoText"
	xp_info_label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	xp_info_label.add_theme_color_override("font_color", Color.WHITE)
	xp_info_label.add_theme_font_size_override("font_size", int(17 * _ui_scale))
	xp_panel_content.add_child(xp_info_label)
	xp_info_panel.hide()
	_refresh_xp_info_panel()

	var right_stack := VBoxContainer.new()
	right_stack.name = "TopRightCurrencies"
	right_stack.set_anchors_preset(Control.PRESET_TOP_RIGHT)
	right_stack.anchor_left = 1.0
	right_stack.anchor_right = 1.0
	right_stack.offset_left = -276.0 * _ui_scale
	right_stack.offset_right = -10.0 * _ui_scale
	right_stack.offset_top = 8.0 * _ui_scale
	right_stack.offset_bottom = 194.0 * _ui_scale
	right_stack.add_theme_constant_override("separation", 5)
	right_stack.mouse_filter = Control.MOUSE_FILTER_PASS
	top_hud.add_child(right_stack)
	simoleons_label = _add_currency_bar(right_stack, "simoleons", str(EconomyManager.simoleons), Color("#FFD24A"), "Simoleons", true, 184)
	simcash_label = _add_currency_bar(right_stack, "money", str(EconomyManager.sim_cash), Color("#B8E89B"), "SimCash", true, 184)
	keys_label = _add_currency_bar(right_stack, "golden_key", str(EconomyManager.golden_keys), Color("#FFC247"), "Golden Keys", false, 184)

	currency_panels = CurrencyPanelsScript.new()
	currency_panels.name = "CurrencyPanels"
	top_hud.add_child(currency_panels)
	_build_context_header(top_hud)

func _build_context_header(parent: Control) -> void:
	context_header = PanelContainer.new()
	context_header.name = "TopCenterContext"
	context_header.anchor_left = 0.5
	context_header.anchor_right = 0.5
	context_header.offset_left = -280
	context_header.offset_right = 280
	context_header.offset_top = 76
	context_header.offset_bottom = 230
	context_header.z_index = 25
	context_header.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var glass := StyleBoxFlat.new()
	glass.bg_color = Color(0.08, 0.13, 0.19, 0.82)
	glass.border_color = Color(0.78, 0.89, 0.96, 0.24)
	glass.set_border_width_all(1)
	glass.set_corner_radius_all(16)
	glass.shadow_color = Color(0, 0, 0, 0.20)
	glass.shadow_size = 8
	glass.content_margin_left = 16
	glass.content_margin_right = 16
	glass.content_margin_top = 8
	glass.content_margin_bottom = 8
	context_header.add_theme_stylebox_override("panel", glass)
	parent.add_child(context_header)
	var stack := VBoxContainer.new()
	stack.add_theme_constant_override("separation", 5)
	context_header.add_child(stack)
	context_header_title = Label.new()
	context_header_title.name = "ContextTitle"
	context_header_title.text = "CITY BUILDING"
	context_header_title.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	context_header_title.add_theme_color_override("font_color", Color("#17394D"))
	context_header_title.add_theme_font_size_override("font_size", int(25 * _ui_scale))
	stack.add_child(context_header_title)
	context_header_subtitle = Label.new()
	context_header_subtitle.name = "ContextSubtitle"
	context_header_subtitle.text = "Choose a category to explore your city"
	context_header_subtitle.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	context_header_subtitle.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	context_header_subtitle.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	context_header_subtitle.add_theme_color_override("font_color", Color("#DCEAF3"))
	context_header_subtitle.add_theme_font_size_override("font_size", int(17 * _ui_scale))
	stack.add_child(context_header_subtitle)
	context_header_icons = HBoxContainer.new()
	context_header_icons.name = "ContextIconRow"
	context_header_icons.alignment = BoxContainer.ALIGNMENT_CENTER
	context_header_icons.add_theme_constant_override("separation", 10)
	stack.add_child(context_header_icons)
	for icon_id in ["road", "residential", "commercial", "industrial", "services", "parks"]:
		context_header_icons.add_child(Icons.make_icon(icon_id, Vector2(30, 30) * _ui_scale))
	context_header.hide()

func _update_context_header(category: String, detail: String = "") -> void:
	if not is_instance_valid(context_header):
		return
	if detail.is_empty() and category == "services":
		detail = _service_summary_text()
	var labels := {
		"road": "ROADS & CONNECTIONS",
		"residential": "RESIDENTIAL",
		"commercial": "COMMERCIAL",
		"industrial": "INDUSTRIAL",
		"services": "CITY SERVICES",
		"specializations": "CITY SPECIALIZATIONS",
		"parks": "PARKS",
		"bulldoze": "CITY REDEVELOPMENT"
	}
	context_header_title.text = labels.get(category, category.replace("_", " ").to_upper())
	context_header_subtitle.text = detail if not detail.is_empty() else "Select a building to view its details and requirements"
	context_header.show()

func _add_stat_bar(parent: Container, icon_name: String, initial_text: String, tint: Color, hint: String, width: float, action: Callable = Callable()) -> Label:
	var bar: Control
	if action.is_valid():
		var button := Button.new()
		button.focus_mode = Control.FOCUS_NONE
		button.mouse_filter = Control.MOUSE_FILTER_STOP
		button.add_theme_stylebox_override("normal", _capsule_style())
		var hover_style := _capsule_style()
		hover_style.bg_color = Color(0.13, 0.21, 0.30, 0.92)
		hover_style.border_color = Color(0.48, 0.78, 0.96, 0.62)
		button.add_theme_stylebox_override("hover", hover_style)
		var pressed_style := _capsule_style()
		pressed_style.bg_color = Color(0.06, 0.16, 0.25, 0.98)
		pressed_style.border_color = Color("#72CFFF")
		button.add_theme_stylebox_override("pressed", pressed_style)
		button.pressed.connect(action)
		bar = button
	else:
		var panel := PanelContainer.new()
		panel.mouse_filter = Control.MOUSE_FILTER_IGNORE
		panel.add_theme_stylebox_override("panel", _capsule_style())
		bar = panel
	bar.name = icon_name.capitalize() + "StatBar"
	bar.custom_minimum_size = Vector2(width * _ui_scale, 70 * _ui_scale)
	bar.size_flags_horizontal = Control.SIZE_SHRINK_BEGIN
	bar.tooltip_text = hint
	parent.add_child(bar)
	var content := HBoxContainer.new()
	content.add_theme_constant_override("separation", 7)
	content.alignment = BoxContainer.ALIGNMENT_CENTER
	content.mouse_filter = Control.MOUSE_FILTER_IGNORE
	bar.add_child(content)
	var icon := Icons.make_icon(icon_name, Vector2(54, 54) * _ui_scale)
	icon.modulate = tint
	icon.mouse_filter = Control.MOUSE_FILTER_IGNORE
	content.add_child(icon)
	var value := _make_hud_value(initial_text, int(22 * _ui_scale))
	content.add_child(value)
	return value

func _add_currency_bar(parent: Container, icon_name: String, initial_text: String, tint: Color, hint: String, show_plus: bool, width: float = 184.0) -> Label:
	var currency_node_prefix := icon_name.replace("_", " ").capitalize().replace(" ", "")
	var row := HBoxContainer.new()
	row.name = currency_node_prefix + "CurrencyRow"
	row.custom_minimum_size = Vector2(0, 54) * _ui_scale
	row.add_theme_constant_override("separation", 7)
	row.mouse_filter = Control.MOUSE_FILTER_PASS
	parent.add_child(row)
	var bar := PanelContainer.new()
	bar.name = currency_node_prefix + "CurrencyBar"
	bar.custom_minimum_size = Vector2(width, 54) * _ui_scale
	bar.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	bar.mouse_filter = Control.MOUSE_FILTER_IGNORE
	bar.tooltip_text = hint
	bar.add_theme_stylebox_override("panel", _capsule_style())
	row.add_child(bar)
	var content := HBoxContainer.new()
	content.add_theme_constant_override("separation", 7)
	content.alignment = BoxContainer.ALIGNMENT_CENTER
	content.mouse_filter = Control.MOUSE_FILTER_IGNORE
	bar.add_child(content)
	var icon := Icons.make_icon(icon_name, Vector2(48, 48) * _ui_scale)
	icon.modulate = tint
	content.add_child(icon)
	var value := _make_hud_value(initial_text, int(23 * _ui_scale))
	value.name = currency_node_prefix + "CurrencyValue"
	value.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	value.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	content.add_child(value)
	if show_plus:
		row.add_child(_make_currency_plus_button(hint))
	return value

func _make_hud_value(initial_text: String, font_size: int) -> Label:
	var value := Label.new()
	value.text = initial_text
	value.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	value.add_theme_color_override("font_color", Color.WHITE)
	value.add_theme_font_size_override("font_size", font_size)
	value.add_theme_color_override("font_shadow_color", Color(0, 0, 0, 0.8))
	value.add_theme_constant_override("shadow_offset_x", 2)
	value.add_theme_constant_override("shadow_offset_y", 2)
	value.mouse_filter = Control.MOUSE_FILTER_IGNORE
	return value

func _make_currency_plus_button(hint: String) -> Button:
	var button := Button.new()
	button.name = hint.replace(" ", "") + "CurrencyPlus"
	button.custom_minimum_size = Vector2(54, 54) * _ui_scale
	button.focus_mode = Control.FOCUS_NONE
	button.tooltip_text = hint + " shop"
	button.mouse_filter = Control.MOUSE_FILTER_STOP
	var normal := StyleBoxFlat.new()
	normal.bg_color = Color("#DDF4FF")
	normal.border_color = Color("#83C8E8")
	normal.set_border_width_all(2)
	normal.set_corner_radius_all(12)
	normal.shadow_color = Color(0, 0, 0, 0.30)
	normal.shadow_size = 5
	normal.shadow_offset = Vector2(0, 3)
	button.add_theme_stylebox_override("normal", normal)
	var hover := normal.duplicate() as StyleBoxFlat
	hover.bg_color = Color("#F0FBFF")
	button.add_theme_stylebox_override("hover", hover)
	button.add_theme_stylebox_override("pressed", normal)
	var plus_icon := Icons.make_icon("plus", Vector2(43, 43) * _ui_scale)
	plus_icon.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	plus_icon.offset_left = 4
	plus_icon.offset_top = 4
	plus_icon.offset_right = -4
	plus_icon.offset_bottom = -4
	button.add_child(plus_icon)
	button.pressed.connect(_on_currency_plus_pressed.bind(hint))
	return button

func _add_icon_capsule(parent: HBoxContainer, icon_name: String, initial_text: String, tint: Color, hint: String) -> Label:
	return _add_stat_bar(parent, icon_name, initial_text, tint, hint, 150)
func _add_theme_color(button: Button, tint: Color) -> void:
	var normal := StyleBoxFlat.new()
	normal.bg_color = Color(tint.r, tint.g, tint.b, 0.22)
	normal.border_color = Color(tint.r, tint.g, tint.b, 0.72)
	normal.set_border_width_all(1)
	normal.set_corner_radius_all(8)
	var hover := normal.duplicate() as StyleBoxFlat
	hover.bg_color = Color(tint.r, tint.g, tint.b, 0.38)
	button.add_theme_stylebox_override("normal", normal)
	button.add_theme_stylebox_override("hover", hover)
	button.add_theme_stylebox_override("pressed", hover)
	button.add_theme_color_override("font_color", Color.WHITE)

func _capsule_style() -> StyleBoxFlat:
	var style := StyleBoxFlat.new()
	style.bg_color = Color(0.08, 0.12, 0.18, 0.78)
	style.border_color = Color(1.0, 1.0, 1.0, 0.12)
	style.set_border_width_all(1)
	style.set_corner_radius_all(20)
	style.shadow_color = Color(0.0, 0.0, 0.0, 0.24)
	style.shadow_size = 5
	style.shadow_offset = Vector2(0, 2)
	style.content_margin_left = 10
	style.content_margin_right = 10
	style.content_margin_top = 4
	style.content_margin_bottom = 4
	return style

func _build_toolbars() -> void:
	for old_path in ["LeftMenu", "LeftToolbar"]:
		var old_node := get_node_or_null(old_path)
		if old_node:
			old_node.queue_free()
	var viewport_size := get_viewport().get_visible_rect().size
	var toolbar_width := 116.0 * _ui_scale
	var toolbar := PanelContainer.new()
	toolbar.name = "RightToolbar"
	toolbar.anchor_left = 1.0
	toolbar.anchor_right = 1.0
	toolbar.anchor_top = 0.30
	toolbar.anchor_bottom = 0.82
	toolbar.offset_left = -toolbar_width - 8.0 * _ui_scale
	toolbar.offset_right = -6.0 * _ui_scale
	toolbar.add_theme_stylebox_override("panel", StyleBoxEmpty.new())
	toolbar.mouse_filter = Control.MOUSE_FILTER_PASS
	toolbar.z_index = 60
	add_child(toolbar)
	var category_scroll := ScrollContainer.new()
	category_scroll.name = "CategoryScroll"
	category_scroll.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	category_scroll.size_flags_vertical = Control.SIZE_EXPAND_FILL
	category_scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	category_scroll.vertical_scroll_mode = ScrollContainer.SCROLL_MODE_AUTO
	category_scroll.scroll_deadzone = 4
	category_scroll.follow_focus = false
	category_scroll.add_theme_stylebox_override("panel", StyleBoxEmpty.new())
	category_scroll.mouse_filter = Control.MOUSE_FILTER_PASS
	toolbar.add_child(category_scroll)
	var toolbar_content := VBoxContainer.new()
	toolbar_content.name = "RightToolbarContent"
	toolbar_content.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	toolbar_content.add_theme_constant_override("separation", 10 * _ui_scale)
	toolbar_content.mouse_filter = Control.MOUSE_FILTER_PASS
	category_scroll.add_child(toolbar_content)
	var toolbar_items := VBoxContainer.new()
	toolbar_items.name = "RightToolbarItems"
	toolbar_items.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	toolbar_items.add_theme_constant_override("separation", 10 * _ui_scale)
	toolbar_items.mouse_filter = Control.MOUSE_FILTER_PASS
	toolbar_content.add_child(toolbar_items)
	var tools := [
		["residential", "Residential", "residential"],
		["commercial", "Commercial", "commercial"],
		["industrial", "Industrial", "industrial"],
		["parks", "Parks & Greenery", "parks"],
		["services", "Services", "services"],
		["specializations", "Specializations", "landmark"],
		["road", "Roads", "road"],
		["bulldoze", "Bulldoze", "bulldoze"]
	]
	var icon_size := 100.0 * _ui_scale
	for item in tools:
		var button := Button.new()
		button.name = "Tool_" + str(item[0]).capitalize()
		button.custom_minimum_size = Vector2(toolbar_width, 104.0 * _ui_scale)
		button.tooltip_text = str(item[1])
		button.focus_mode = Control.FOCUS_NONE
		button.mouse_filter = Control.MOUSE_FILTER_PASS
		button.add_theme_stylebox_override("normal", StyleBoxEmpty.new())
		button.add_theme_stylebox_override("hover", StyleBoxEmpty.new())
		button.add_theme_stylebox_override("pressed", StyleBoxEmpty.new())
		button.add_theme_stylebox_override("disabled", StyleBoxEmpty.new())
		button.add_theme_stylebox_override("focus", StyleBoxEmpty.new())
		var icon := Icons.make_icon(str(item[2]), Vector2(icon_size, icon_size))
		icon.name = "CategoryPNG"
		icon.mouse_filter = Control.MOUSE_FILTER_IGNORE
		icon.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
		icon.offset_left = 4.0 * _ui_scale
		icon.offset_top = 3.0 * _ui_scale
		icon.offset_right = -4.0 * _ui_scale
		icon.offset_bottom = -3.0 * _ui_scale
		button.add_child(icon)
		toolbar_items.add_child(button)
		button.pressed.connect(_on_category_pressed.bind(str(item[0])))

	toolbar.show()
	var land_button := Button.new()
	land_button.name = "Tool_LandExpansion"
	# Keep land expansion inside the same vertical scroll area as the other
	# category buttons so it can never occupy the bottom action dock's space.
	land_button.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	land_button.custom_minimum_size = Vector2(toolbar_width, 104.0 * _ui_scale)
	land_button.tooltip_text = "Expand city land with Dozer Wheel, Dozer Blade and Dozer Exhaust."
	land_button.focus_mode = Control.FOCUS_NONE
	land_button.mouse_filter = Control.MOUSE_FILTER_PASS
	land_button.add_theme_stylebox_override("normal", StyleBoxEmpty.new())
	land_button.add_theme_stylebox_override("hover", StyleBoxEmpty.new())
	land_button.add_theme_stylebox_override("pressed", StyleBoxEmpty.new())
	var land_icon := Icons.make_icon("bulldoze", Vector2(icon_size, icon_size))
	land_icon.name = "CategoryPNG"
	land_icon.mouse_filter = Control.MOUSE_FILTER_IGNORE
	land_icon.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	land_icon.offset_left = 4.0 * _ui_scale
	land_icon.offset_top = 3.0 * _ui_scale
	land_icon.offset_right = -4.0 * _ui_scale
	land_icon.offset_bottom = -3.0 * _ui_scale
	land_button.add_child(land_icon)
	toolbar_content.add_child(land_button)
	land_button.pressed.connect(_on_land_expansion_pressed)
	bottom_actions = HBoxContainer.new()
	bottom_actions.name = "BottomActions"
	bottom_actions.anchor_left = 0.5
	bottom_actions.anchor_right = 0.5
	bottom_actions.anchor_top = 1.0
	bottom_actions.anchor_bottom = 1.0
	bottom_actions.offset_left = -300.0 * _ui_scale
	bottom_actions.offset_right = 300.0 * _ui_scale
	bottom_actions.offset_top = -104.0 * _ui_scale
	bottom_actions.offset_bottom = -14.0 * _ui_scale
	bottom_actions.alignment = BoxContainer.ALIGNMENT_CENTER
	bottom_actions.add_theme_constant_override("separation", 10)
	bottom_actions.z_index = 62
	add_child(bottom_actions)
	for item in [["city_needs","City Needs"],["trade","Trade"],["regions","Regions"],["achievements","Achievements"],["save","Save"]]:
		var button := _make_icon_button(str(item[0]), str(item[1]), Vector2(86, 76) * _ui_scale)
		button.name = "CityNeedsAction" if str(item[0]) == "city_needs" else str(item[0]).capitalize() + "Action"
		bottom_actions.add_child(button)
		match str(item[0]):
			"city_needs": button.pressed.connect(_on_city_needs_pressed)
			"trade": button.pressed.connect(_on_trade_pressed)
			"achievements": button.pressed.connect(_on_achievements_pressed)
			"regions": button.pressed.connect(_on_regions_pressed)
			"save": button.pressed.connect(_on_save_pressed)
	var settings_button := _make_icon_button("settings", "Settings", Vector2(70, 76) * _ui_scale)
	settings_button.name = "SettingsAction"
	settings_button.pressed.connect(_on_settings_pressed)
	_settings_login_indicator = LoginRequiredDotVisual.new()
	_settings_login_indicator.name = "LoginRequiredIndicator"
	_settings_login_indicator.position = Vector2(settings_button.custom_minimum_size.x - 28 * _ui_scale, 0)
	_settings_login_indicator.size = Vector2(28, 28) * _ui_scale
	_settings_login_indicator.mouse_filter = Control.MOUSE_FILTER_IGNORE
	settings_button.add_child(_settings_login_indicator)
	bottom_actions.add_child(settings_button)
	_update_settings_login_indicator()
	_build_placement_controls()
	catalog_base_bar = PanelContainer.new()
	catalog_base_bar.name = "CatalogBaseBar"
	catalog_base_bar.anchor_left = 0.15
	catalog_base_bar.anchor_right = 0.95
	catalog_base_bar.anchor_top = 1.0
	catalog_base_bar.anchor_bottom = 1.0
	catalog_base_bar.offset_top = -94.0 * _ui_scale
	catalog_base_bar.offset_bottom = -8.0 * _ui_scale
	catalog_base_bar.z_index = 61
	catalog_base_bar.mouse_filter = Control.MOUSE_FILTER_IGNORE
	catalog_base_bar.add_theme_stylebox_override("panel", _catalog_bar_style())
	add_child(catalog_base_bar)
	catalog_base_bar.hide()
	submenu_scroll = ScrollContainer.new()
	submenu_scroll.name = "ToolSubmenuScroll"
	submenu_scroll.anchor_left = 0.15
	submenu_scroll.anchor_right = 0.95
	submenu_scroll.anchor_top = 1.0
	submenu_scroll.anchor_bottom = 1.0
	submenu_scroll.offset_left = 0.0
	submenu_scroll.offset_right = 0.0
	submenu_scroll.offset_top = -202.0 * _ui_scale
	submenu_scroll.offset_bottom = -8.0 * _ui_scale
	submenu_scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_SHOW_NEVER
	submenu_scroll.vertical_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	submenu_scroll.scroll_deadzone = 4
	submenu_scroll.follow_focus = false
	submenu_scroll.mouse_filter = Control.MOUSE_FILTER_PASS
	submenu_scroll.z_index = 63
	submenu_scroll.add_theme_stylebox_override("panel", StyleBoxEmpty.new())
	add_child(submenu_scroll)
	submenu = HBoxContainer.new()
	submenu.name = "ToolSubmenu"
	submenu.mouse_filter = Control.MOUSE_FILTER_PASS
	submenu.size_flags_vertical = Control.SIZE_EXPAND_FILL
	submenu.add_theme_constant_override("separation", 8)
	submenu.alignment = BoxContainer.ALIGNMENT_BEGIN
	submenu_scroll.add_child(submenu)
	_build_catalog_info_panel()
	_add_catalog_advisor()
	var catalog_close := Button.new()
	catalog_close.name = "CatalogCloseButton"
	catalog_close.text = "×"
	catalog_close.anchor_left = 0.95
	catalog_close.anchor_right = 1.0
	catalog_close.anchor_top = 1.0
	catalog_close.anchor_bottom = 1.0
	catalog_close.offset_left = 0.0
	catalog_close.offset_right = -8 * _ui_scale
	catalog_close.offset_top = -94 * _ui_scale
	catalog_close.offset_bottom = -8 * _ui_scale
	catalog_close.custom_minimum_size = Vector2(54, 86) * _ui_scale
	catalog_close.z_index = 66
	catalog_close.text = "×"
	catalog_close.add_theme_font_size_override("font_size", int(28 * _ui_scale))
	catalog_close.add_theme_color_override("font_color", Color("#526B7A"))
	catalog_close.add_theme_stylebox_override("normal", _catalog_close_style(false))
	catalog_close.add_theme_stylebox_override("hover", _catalog_close_style(true))
	catalog_close.add_theme_stylebox_override("pressed", _catalog_close_style(true))
	catalog_close.add_theme_stylebox_override("disabled", StyleBoxEmpty.new())
	catalog_close.add_theme_stylebox_override("focus", StyleBoxEmpty.new())
	catalog_close.pressed.connect(_close_build_menu)
	add_child(catalog_close)
	catalog_close.hide()
	submenu.hide()
	submenu_scroll.hide()

func _make_category_button(icon_name: String, label_text: String, button_size: Vector2) -> Button:
	var button := Button.new()
	button.custom_minimum_size = button_size
	button.tooltip_text = label_text
	button.focus_mode = Control.FOCUS_NONE
	button.add_theme_stylebox_override("normal", _toolbar_style(Color(0.055, 0.075, 0.09, 0.78), Color(1.0, 1.0, 1.0, 0.12)))
	button.add_theme_stylebox_override("hover", _toolbar_style(Color(0.10, 0.16, 0.19, 0.92), Color("#83C8E7")))
	button.add_theme_stylebox_override("pressed", _toolbar_style(Color(0.12, 0.25, 0.22, 0.96), Color("#A8E62E")))
	var content := VBoxContainer.new()
	content.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	content.alignment = BoxContainer.ALIGNMENT_CENTER
	content.add_theme_constant_override("separation", 1)
	content.mouse_filter = Control.MOUSE_FILTER_IGNORE
	button.add_child(content)
	var icon_size := maxf(48.0 * _ui_scale, minf(66.0 * _ui_scale, button_size.y * 0.72))
	var icon := Icons.make_icon(icon_name, Vector2(icon_size, icon_size))
	content.add_child(icon)
	var label := Label.new()
	label.text = label_text
	label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	label.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	label.add_theme_color_override("font_color", Color.WHITE)
	label.add_theme_color_override("font_shadow_color", Color(1, 1, 1, 0.30))
	label.add_theme_constant_override("shadow_offset_x", 1)
	label.add_theme_constant_override("shadow_offset_y", 1)
	label.add_theme_font_size_override("font_size", int(18 * _ui_scale))
	content.add_child(label)
	return button

func _make_icon_button(kind: String, hint: String, requested_size: Vector2 = Vector2.ZERO) -> Button:
	var button := Button.new()
	var button_size := requested_size if requested_size != Vector2.ZERO else Vector2(112, 112) * _ui_scale
	button.custom_minimum_size = button_size
	button.tooltip_text = hint
	button.focus_mode = Control.FOCUS_NONE
	button.add_theme_stylebox_override("normal", _toolbar_style(Color(0.0, 0.0, 0.0, 0.0), Color(0.0, 0.0, 0.0, 0.0)))
	button.add_theme_stylebox_override("hover", _toolbar_style(Color(0.16, 0.32, 0.43, 0.18), Color(0.55, 0.78, 0.9, 0.42)))
	button.add_theme_stylebox_override("pressed", _toolbar_style(Color(0.95, 0.72, 0.28, 0.22), Color(0.98, 0.82, 0.48, 0.68)))
	button.add_theme_stylebox_override("focus", StyleBoxEmpty.new())

	var icon := Icons.make_icon(kind, button_size - Vector2(12, 12))
	icon.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	icon.offset_left = 3
	icon.offset_top = 3
	icon.offset_right = -3
	icon.offset_bottom = -3
	if icon.texture == null:
		# Never substitute a font glyph: web fonts may not contain the symbol.
		icon.texture = Icons.get_tex("ui", "placeholder")
	button.add_child(icon)
	return button

func _toolbar_style(fill: Color, border: Color) -> StyleBoxFlat:
	var style := StyleBoxFlat.new()
	style.bg_color = fill
	style.border_color = border
	style.set_border_width_all(1)
	style.set_corner_radius_all(11)
	style.content_margin_left = 2
	style.content_margin_right = 2
	style.content_margin_top = 2
	style.content_margin_bottom = 2
	return style

func _toggle_category_menu() -> void:
	# Kept for compatibility with older callers; the category rail is persistent.
	var toolbar := get_node_or_null("RightToolbar") as Control
	if toolbar:
		toolbar.show()


func _finish_catalog_exit() -> void:
	if is_instance_valid(submenu_scroll):
		submenu_scroll.hide()
	_apply_responsive_layout()
	_update_service_warning_banner()


func _close_build_menu() -> void:
	_stop_service_warning_pulse()
	_set_tool_modes_off()
	BuildManager.cancel_placement()
	_set_bulldozer_indicator(false)
	if submenu_scroll and submenu_scroll.visible:
		var catalog_exit := submenu_scroll.create_tween()
		catalog_exit.tween_property(submenu_scroll, "modulate:a", 0.0, 0.14)
		catalog_exit.tween_callback(_finish_catalog_exit)
	elif submenu_scroll:
		submenu_scroll.hide()
		_apply_responsive_layout()
	if submenu:
		submenu.hide()
	var catalog_close := get_node_or_null("CatalogCloseButton") as Control
	if catalog_close:
		catalog_close.hide()
	if catalog_base_bar:
		catalog_base_bar.hide()
	if catalog_advisor:
		catalog_advisor.hide()
	if context_header:
		context_header.hide()
	_hide_building_info()
	active_category = ""
	active_service_group = ""
	active_specialization_group = ""
	submenu_level = 0
	_set_active_category_visuals("")
	var toolbar := get_node_or_null("RightToolbar") as Control
	if toolbar:
		toolbar.show()
	if bottom_actions:
		bottom_actions.show()
	_update_service_warning_banner()


func _set_active_category_visuals(category: String) -> void:
	var items := get_node_or_null("RightToolbar/CategoryScroll/RightToolbarContent/RightToolbarItems")
	if items == null:
		return
	for child in items.get_children():
		if child is Button:
			var button := child as Button
			var icon := button.get_node_or_null("CategoryPNG") as TextureRect
			var selected := button.name.to_lower() == ("tool_" + category).to_lower()
			if icon:
				icon.modulate = Color("#FFFFFF") if selected or category.is_empty() else Color("#C9D6DC")

func _on_category_pressed(category: String) -> void:
	_stop_service_warning_pulse()
	if active_category == category and submenu_scroll and submenu_scroll.visible:
		_close_build_menu()
		return
	if is_instance_valid(service_warning_panel):
		service_warning_panel.hide()
	_set_tool_modes_off()
	BuildManager.cancel_placement()
	_set_bulldozer_indicator(false)
	active_category = category
	active_service_group = ""
	active_specialization_group = ""
	submenu_level = 1
	_set_active_category_visuals(category)
	if category == "bulldoze":
		_start_bulldoze_mode()
		return
	_show_submenu(category)

func _show_submenu(category: String) -> void:
	if submenu == null or submenu_scroll == null:
		return
	_clear_catalog_cards()
	_update_context_header(category)
	if category == "road":
		_add_submenu_button("road_build", "Build Road", "road_build", "Free", false, "road")
		_add_submenu_button("road_upgrade", "Upgrade Road", "road_upgrade", "4 lanes Lv 9 · 6 lanes Lv 15 · Avenue Lv 20", false, "road")
		_add_submenu_button("bulldoze_road", "Bulldoze Road", "road_bulldoze", "Remove road", false, "road")
	elif category == "services":
		_show_group_options(SERVICE_GROUPS, "services")
	elif category == "parks":
		_show_group_options(PARK_GROUPS, "parks")
	elif category == "specializations":
		_show_group_options(SPECIALIZATION_GROUPS, "specializations")
	else:
		var definition_category := "park" if category == "parks" else category
		for type_id in BuildManager.building_types:
			var definition: Dictionary = BuildManager.building_types[type_id]
			if str(definition.get("category", "")) != definition_category or bool(definition.get("legacy_only", false)) or (definition_category == "industrial" and bool(definition.get("regional_factory", false))):
				continue
			var title := str(definition.get("name", type_id))
			var detail := "%d coins · Lv %d" % [int(definition.get("cost", 0)), int(definition.get("level", 1))]
			if definition_category == "industrial":
				var lock_reason := BuildManager.get_factory_build_lock_reason(str(type_id))
				if lock_reason != "":
					detail += " · " + lock_reason
			var region_lock_reason := BuildManager.get_region_build_lock_reason(str(type_id))
			if region_lock_reason != "":
				detail += " · " + region_lock_reason
			_add_submenu_button(str(type_id), title, str(type_id), detail, false, category, int(definition.get("level", 1)), false)
	_finish_submenu_row()

func _get_group_unlock_level(group_id: String, parent_category: String, buildings: Array) -> int:
	if parent_category == "services":
		return LevelProgression.get_service_unlock_level(group_id)
	var feature_level := LevelProgression.get_feature_unlock_level(group_id)
	if feature_level > 0:
		return feature_level
	var earliest_building_level := 0
	for type_id_value in buildings:
		var type_id := str(type_id_value)
		if not BuildManager.building_types.has(type_id):
			continue
		var candidate_level := maxi(1, int(BuildManager.building_types[type_id].get("level", 1)))
		if earliest_building_level == 0 or candidate_level < earliest_building_level:
			earliest_building_level = candidate_level
	return earliest_building_level

func _show_group_options(groups: Array, parent_category: String) -> void:
	submenu_level = 1
	for group in groups:
		var group_id := str(group.get("id", ""))
		var group_label := str(group.get("label", group_id))
		var buildings: Array = group.get("buildings", [])
		var required_level := _get_group_unlock_level(group_id, parent_category, buildings)
		var group_unlocked := required_level <= 0 or GameManager.level >= required_level
		var group_detail := "Choose category" if not buildings.is_empty() else "This category is not implemented yet. Tap to view details."
		if not group_unlocked:
			group_detail = "Unlocks at Mayor Level %d" % required_level
		var group_icon := str(group.get("icon", group_id))
		_add_submenu_button("group_" + group_id, group_label, group_icon, group_detail, false, parent_category, required_level if required_level > 0 else 1, false)

func _show_group_buildings(group_id: String, parent_category: String) -> void:
	active_service_group = group_id if parent_category == "services" else ""
	active_specialization_group = group_id if parent_category in ["specializations", "parks"] else ""
	submenu_level = 2
	for child in submenu.get_children():
		submenu.remove_child(child)
		child.queue_free()
	_update_context_header(parent_category, group_id.replace("_", " ").capitalize() + " · Choose a building")
	var groups: Array = SERVICE_GROUPS if parent_category == "services" else (PARK_GROUPS if parent_category == "parks" else SPECIALIZATION_GROUPS)
	var selected_group: Dictionary = {}
	for group in groups:
		if str(group.get("id", "")) == group_id:
			selected_group = group
			break
	if selected_group.is_empty():
		_add_submenu_button("group_unavailable", "Unavailable", group_id, "Not available yet", true, parent_category)
	else:
		var buildings: Array = selected_group.get("buildings", [])
		var required_level := _get_group_unlock_level(group_id, parent_category, buildings)
		if parent_category == "specializations" and required_level > 0 and GameManager.level < required_level:
			var lock_reason := "Unlocks at Mayor Level %d; your current Level is %d." % [required_level, GameManager.level]
			_add_submenu_button("group_level_locked", str(selected_group.get("label", group_id)), group_id, lock_reason, false, parent_category, required_level, false)
			_show_unlock_advisor(str(selected_group.get("label", group_id)), lock_reason, "Earn XP to reach the required Mayor Level.")
		elif buildings.is_empty():
			_add_submenu_button("group_locked", str(selected_group.get("label", group_id)), group_id, "Not implemented yet — tap for details", false, parent_category, 1, false)
			_show_unlock_advisor(str(selected_group.get("label", group_id)), "This feature is listed in the city catalog, but no buildable items are implemented for it yet.", "This is a development limitation, not a missing resource or a Level requirement.")
		else:
			for type_id_value in buildings:
				var type_id := str(type_id_value)
				if not BuildManager.building_types.has(type_id):
					continue
				var definition: Dictionary = BuildManager.building_types[type_id]
				var footprint: Vector2i = definition.get("size", Vector2i.ONE)
				var detail := "%d coins · Lv %d · %dx%d" % [int(definition.get("cost", 0)), int(definition.get("level", 1)), footprint.x, footprint.y]
				var population_lock := BuildManager.get_population_build_lock_reason(type_id)
				if population_lock != "":
					detail += " · " + population_lock
				if int(definition.get("fire", 0)) > 0 or int(definition.get("police", 0)) > 0 or int(definition.get("health", 0)) > 0:
					detail += " · Coverage: %d tiles" % int(definition.get("coverage_tiles", 15))
				if int(definition.get("pollution", 0)) > 0:
					detail += " · " + str(definition.get("pollution_label", "Pollutes"))
				if str(definition.get("service_group", "")) in ["sewage", "waste"]:
					detail += " · City-wide capacity · Gateway road required"
				_add_submenu_button(type_id, str(definition.get("name", type_id)), type_id, detail, false, parent_category, int(definition.get("level", 1)), false)
	_finish_submenu_row(true)

func _add_submenu_button(option_id: String, title: String, icon_name: String, detail: String, _disabled: bool, category: String, required_level: int = 1, _locked: bool = false) -> void:
	var level_locked := GameManager.level < required_level
	var button := Button.new()
	button.name = option_id
	button.custom_minimum_size = Vector2(164, 188) * _ui_scale
	button.focus_mode = Control.FOCUS_NONE
	button.mouse_filter = Control.MOUSE_FILTER_PASS
	button.disabled = false
	button.tooltip_text = ("Unlocks at Level %d" % required_level) if GameManager.level < required_level else detail
	for state in ["normal", "hover", "pressed", "disabled", "focus"]:
		button.add_theme_stylebox_override(state, StyleBoxEmpty.new())
	var content := VBoxContainer.new()
	content.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	content.alignment = BoxContainer.ALIGNMENT_CENTER
	content.add_theme_constant_override("separation", 2)
	content.mouse_filter = Control.MOUSE_FILTER_IGNORE
	button.add_child(content)
	var art := Control.new()
	art.custom_minimum_size = Vector2(142, 126) * _ui_scale
	art.mouse_filter = Control.MOUSE_FILTER_IGNORE
	content.add_child(art)
	var icon := Icons.make_icon(icon_name, Vector2(132, 122) * _ui_scale)
	icon.name = "SubmenuArtwork"
	icon.mouse_filter = Control.MOUSE_FILTER_IGNORE
	icon.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	art.add_child(icon)
	if level_locked:
		var lock := Label.new()
		lock.name = "CatalogLock"
		lock.mouse_filter = Control.MOUSE_FILTER_IGNORE
		lock.text = "LOCKED"
		lock.set_anchors_and_offsets_preset(Control.PRESET_TOP_RIGHT)
		lock.offset_left = -66 * _ui_scale
		lock.offset_right = -3 * _ui_scale
		lock.offset_top = 2 * _ui_scale
		lock.offset_bottom = 25 * _ui_scale
		lock.add_theme_font_size_override("font_size", int(14 * _ui_scale))
		lock.add_theme_color_override("font_color", Color("#A66A16"))
		art.add_child(lock)
	var label := Label.new()
	label.text = title
	label.mouse_filter = Control.MOUSE_FILTER_IGNORE
	label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	label.custom_minimum_size.y = 34 * _ui_scale
	label.add_theme_color_override("font_color", Color("#344B5B") if not level_locked else Color("#84929B"))
	label.add_theme_font_size_override("font_size", int(18 * _ui_scale))
	content.add_child(label)
	var count := Label.new()
	count.name = "BuildingCount"
	count.mouse_filter = Control.MOUSE_FILTER_IGNORE
	count.text = "%d/1" % _count_existing_buildings(option_id)
	count.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	count.add_theme_color_override("font_color", Color("#748795"))
	count.add_theme_font_size_override("font_size", int(15 * _ui_scale))
	content.add_child(count)
	button.mouse_entered.connect(_set_submenu_icon_scale.bind(icon, 1.06))
	button.mouse_exited.connect(_set_submenu_icon_scale.bind(icon, 1.0))
	submenu.add_child(button)
	button.pressed.connect(_on_submenu_option.bind(category, option_id))

func _count_existing_buildings(type_id: String) -> int:
	var count := 0
	var scene := get_tree().current_scene
	if scene == null:
		return count
	for building_value in BuildManager.buildings.values():
		var building := building_value as Building
		if is_instance_valid(building) and building.building_type == type_id:
			count += 1
	return count

func _catalog_card_style(state: String) -> StyleBoxFlat:
	var style := StyleBoxFlat.new()
	style.bg_color = Color("#F4FBFF") if state == "hover" else (Color("#E8F5FC") if state == "pressed" else Color("#FFFFFF"))
	style.border_color = Color("#75BFE7") if state == "pressed" else Color("#D8E5EC")
	style.set_border_width_all(1)
	style.set_corner_radius_all(13)
	style.content_margin_left = 5
	style.content_margin_right = 5
	style.content_margin_top = 5
	style.content_margin_bottom = 5
	return style

func _catalog_bar_style() -> StyleBoxFlat:
	var style := StyleBoxFlat.new()
	style.bg_color = Color(0.97, 0.99, 1.0, 0.97)
	style.border_color = Color("#D8E5EC")
	style.set_border_width_all(1)
	style.set_corner_radius_all(18)
	style.shadow_color = Color(0, 0, 0, 0.18)
	style.shadow_size = 8
	style.shadow_offset = Vector2(0, -2)
	return style

func _clear_catalog_cards() -> void:
	for child in submenu.get_children():
		submenu.remove_child(child)
		child.queue_free()
	_catalog_selected_type = ""
	_hide_building_info()

func _add_catalog_advisor() -> void:
	catalog_advisor = Control.new()
	catalog_advisor.name = "CatalogAdvisor"
	catalog_advisor.anchor_left = 0.0
	catalog_advisor.anchor_right = 0.15
	catalog_advisor.anchor_top = 1.0
	catalog_advisor.anchor_bottom = 1.0
	catalog_advisor.offset_top = -282.0 * _ui_scale
	catalog_advisor.offset_bottom = -2.0 * _ui_scale
	catalog_advisor.z_index = 64
	catalog_advisor.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(catalog_advisor)
	var portrait := TextureRect.new()
	portrait.name = "AdvisorPortrait"
	portrait.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	portrait.texture = Icons.get_advisor_tex()
	portrait.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	portrait.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	portrait.texture_filter = CanvasItem.TEXTURE_FILTER_LINEAR
	portrait.mouse_filter = Control.MOUSE_FILTER_IGNORE
	catalog_advisor.add_child(portrait)
	catalog_advisor.hide()

func _build_catalog_info_panel() -> void:
	catalog_info_panel = PanelContainer.new()
	catalog_info_panel.name = "BuildingInfoPanel"
	catalog_info_panel.anchor_left = 0.0
	catalog_info_panel.anchor_right = 0.0
	catalog_info_panel.anchor_top = 1.0
	catalog_info_panel.anchor_bottom = 1.0
	catalog_info_panel.anchor_left = 0.15
	catalog_info_panel.anchor_right = 0.46
	catalog_info_panel.offset_left = 10 * _ui_scale
	catalog_info_panel.offset_right = -8 * _ui_scale
	catalog_info_panel.offset_top = -500 * _ui_scale
	catalog_info_panel.offset_bottom = -150 * _ui_scale
	catalog_info_panel.z_index = 65
	catalog_info_panel.add_theme_stylebox_override("panel", _catalog_bar_style())
	add_child(catalog_info_panel)
	catalog_info_panel.hide()

func _show_building_info(type_id: String) -> void:
	if not BuildManager.building_types.has(type_id):
		return
	_catalog_selected_type = type_id
	var definition: Dictionary = BuildManager.building_types[type_id]
	for child in catalog_info_panel.get_children():
		catalog_info_panel.remove_child(child)
		child.queue_free()
	var scroll := ScrollContainer.new()
	scroll.name = "BuildingInfoScroll"
	scroll.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	scroll.size_flags_vertical = Control.SIZE_EXPAND_FILL
	scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	catalog_info_panel.add_child(scroll)
	var layout := VBoxContainer.new()
	layout.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	layout.add_theme_constant_override("separation", 4)
	scroll.add_child(layout)
	var heading := HBoxContainer.new()
	layout.add_child(heading)
	var title := Label.new()
	title.text = str(definition.get("name", type_id))
	title.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	title.add_theme_color_override("font_color", Color("#263746"))
	title.add_theme_font_size_override("font_size", int(21 * _ui_scale))
	heading.add_child(title)
	var close := Button.new()
	close.name = "BuildingInfoClose"
	close.text = "×"
	close.custom_minimum_size = Vector2(48, 44) * _ui_scale
	close.add_theme_font_size_override("font_size", int(30 * _ui_scale))
	close.pressed.connect(_hide_building_info)
	heading.add_child(close)
	var footprint: Vector2i = definition.get("size", Vector2i.ONE)
	_add_info_line(layout, "Area", "%d × %d tiles" % [footprint.x, footprint.y])
	var boost := int(definition.get("happiness", definition.get("population", definition.get("coverage_tiles", 0))))
	_add_info_line(layout, "Boost", str(boost) if boost > 0 else "—")
	_add_info_line(layout, "Price", "%s Simoleons" % _format_count(int(definition.get("cost", 0))))
	var required_level := int(definition.get("level", 1))
	var required_population := int(definition.get("population_required", 0))
	var requirements_text := "Level %d" % required_level
	if required_population > 0:
		requirements_text += " · Population %s" % _format_count(required_population)
	var region_lock := BuildManager.get_region_build_lock_reason(type_id)
	if not region_lock.is_empty():
		requirements_text += " · " + region_lock
	_add_info_line(layout, "Requirements", requirements_text)
	var population_lock := BuildManager.get_population_build_lock_reason(type_id)
	var factory_lock := BuildManager.get_factory_build_lock_reason(type_id) if str(definition.get("category", "")) == "industrial" else ""
	_add_info_line(layout, "Construction", _format_duration(int(definition.get("build_time", 0))))
	var construction_bom := BuildManager.get_construction_bom(type_id)
	var bom_lines: Array[String] = []
	for item_id in construction_bom:
		var item_definition := ProductionManager.get_item_definition(str(item_id))
		var item_name := str(item_definition.get("name", item_id))
		bom_lines.append("%s ×%d (stock %d)" % [item_name, int(construction_bom[item_id]), StorageManager.get_count(str(item_id))])
	_add_info_line(layout, "Materials", "No material charge" if bom_lines.is_empty() else ", ".join(bom_lines))
	_add_info_line(layout, "BOM source", BuildManager.get_construction_bom_source(type_id))
	var bom_lock := BuildManager.get_construction_bom_lock_reason(type_id)
	if not bom_lock.is_empty():
		status_label.text = bom_lock
		
	if GameManager.level < required_level:
		status_label.text = "Unlocked at Level %d." % required_level
	elif not region_lock.is_empty():
		status_label.text = region_lock
	var level_unlocked := GameManager.level >= required_level
	var build := Button.new()
	build.name = "CatalogBuildButton"
	build.text = "BUILD" if level_unlocked else "UNLOCKS AT LEVEL %d" % required_level
	build.disabled = not level_unlocked
	build.custom_minimum_size.y = 34 * _ui_scale
	build.add_theme_stylebox_override("normal", _catalog_action_style())
	build.add_theme_color_override("font_color", Color.WHITE)
	build.pressed.connect(_select_building_type.bind(type_id))
	layout.add_child(build)
	catalog_info_panel.show()
	catalog_info_panel.modulate.a = 0.0
	var tween := catalog_info_panel.create_tween()
	tween.tween_property(catalog_info_panel, "modulate:a", 1.0, 0.18)

func _add_info_line(parent: VBoxContainer, key_text: String, value_text: String) -> void:
	var row := HBoxContainer.new()
	parent.add_child(row)
	var key := Label.new()
	key.text = key_text
	key.custom_minimum_size.x = 88 * _ui_scale
	key.add_theme_color_override("font_color", Color("#78909E"))
	row.add_child(key)
	var value := Label.new()
	value.text = value_text
	value.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	value.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	value.add_theme_color_override("font_color", Color("#263746"))
	row.add_child(value)

func _catalog_close_style(_hovered: bool) -> StyleBox:
	# The catalog close control is a plain X; it must not create a white tile.
	return StyleBoxEmpty.new()

func _catalog_action_style() -> StyleBoxFlat:
	var style := StyleBoxFlat.new()
	style.bg_color = Color("#42A96B")
	style.set_corner_radius_all(9)
	return style

func _hide_building_info() -> void:
	if is_instance_valid(catalog_info_panel):
		var tween := catalog_info_panel.create_tween()
		tween.tween_property(catalog_info_panel, "modulate:a", 0.0, 0.12)
		tween.tween_callback(catalog_info_panel.hide)
func _set_submenu_icon_scale(icon: Control, factor: float) -> void:
	if not is_instance_valid(icon):
		return
	icon.pivot_offset = icon.size * 0.5
	icon.scale = Vector2.ONE * factor

func _finish_submenu_row(show_back: bool = false) -> void:
	if show_back:
		var back := Button.new()
		back.name = "Submenu_Back"
		back.text = "‹"
		back.tooltip_text = "Back to categories"
		back.custom_minimum_size = Vector2(54, 188) * _ui_scale
		back.focus_mode = Control.FOCUS_NONE
		back.mouse_filter = Control.MOUSE_FILTER_PASS
		for state in ["normal", "hover", "pressed", "disabled", "focus"]:
			back.add_theme_stylebox_override(state, StyleBoxEmpty.new())
		back.add_theme_color_override("font_color", Color("#526B7A"))
		back.pressed.connect(_on_submenu_option.bind(active_category, "back"))
		submenu.add_child(back)
	submenu.show()
	submenu_scroll.show()
	_apply_responsive_layout()
	if catalog_base_bar:
		catalog_base_bar.show()
	if catalog_advisor:
		catalog_advisor.show()
	var catalog_close := get_node_or_null("CatalogCloseButton") as Control
	if catalog_close:
		catalog_close.show()
	if context_header:
		context_header.show()
	submenu_scroll.modulate.a = 0.0
	var tween := submenu_scroll.create_tween()
	tween.tween_property(submenu_scroll, "modulate:a", 1.0, 0.20)
	if bottom_actions:
		bottom_actions.hide()

func _select_building_type(type_id: String) -> void:
	if not BuildManager.building_types.has(type_id):
		status_label.text = "This building is not available yet."
		return
	var definition: Dictionary = BuildManager.building_types[type_id]
	var required_level := int(definition.get("level", 1))
	if GameManager.level < required_level:
		_show_unlock_advisor(str(definition.get("name", type_id)), "This option unlocks at Mayor Level %d. Your current level is %d." % [required_level, GameManager.level], "Earn XP and reach the required Mayor Level.")
		return
	var region_lock := BuildManager.get_region_build_lock_reason(type_id)
	if not region_lock.is_empty():
		_show_unlock_advisor(str(definition.get("name", type_id)), region_lock, "Open the required region, then return to this catalog item.")
		return
	var population_lock := BuildManager.get_population_build_lock_reason(type_id)
	if population_lock != "":
		_show_unlock_advisor(str(definition.get("name", type_id)), population_lock, "Increase your city's population, then select this building again.")
		return
	var bom_lock := BuildManager.get_construction_bom_lock_reason(type_id)
	if not bom_lock.is_empty():
		_show_unlock_advisor(str(definition.get("name", type_id)), bom_lock, "Produce or collect the missing construction materials in City Storage.")
		return
	var price := int(definition.get("cost", 0))
	if EconomyManager.simoleons < price:
		_show_unlock_advisor(str(definition.get("name", type_id)), "You need §%s, but currently have §%s." % [_format_count(price), _format_count(EconomyManager.simoleons)], "Earn or collect more Simoleons, then select BUILD again.")
		return
	if definition.get("category", "") == "industrial":
		var lock_reason := BuildManager.get_factory_build_lock_reason(type_id)
		if lock_reason != "":
			_show_unlock_advisor(str(definition.get("name", type_id)), lock_reason, "Free a factory slot or reach the required factory capacity milestone.")
			return
	_set_tool_modes_off()
	BuildManager.select_building(type_id)
	if BuildManager.is_placing:
		_highlight_submenu_choice(type_id)
		if submenu_scroll:
			submenu_scroll.show()
		if bottom_actions:
			bottom_actions.hide()
	else:
		status_label.text = "Could not enter placement mode for %s." % str(definition.get("name", type_id))

func _show_unlock_advisor(item_title: String, reason: String, next_step: String = "") -> void:
	# Keep the legacy status line synchronized with the visible advisor so UI
	# automation, accessibility and compact layouts expose the same blocker.
	if is_instance_valid(status_label):
		status_label.text = reason
	if not is_instance_valid(_unlock_advisor_root):
		_unlock_advisor_root = Control.new()
		_unlock_advisor_root.name = "UnlockAdvisorNotification"
		_unlock_advisor_root.set_anchors_and_offsets_preset(Control.PRESET_BOTTOM_LEFT)
		_unlock_advisor_root.offset_left = 14.0
		_unlock_advisor_root.offset_right = 520.0
		_unlock_advisor_root.offset_top = -190.0
		_unlock_advisor_root.offset_bottom = -14.0
		_unlock_advisor_root.z_index = 180
		_unlock_advisor_root.mouse_filter = Control.MOUSE_FILTER_STOP
		add_child(_unlock_advisor_root)
		var portrait_frame := PanelContainer.new()
		portrait_frame.name = "AdvisorPortraitFrame"
		portrait_frame.position = Vector2(0.0, 24.0)
		portrait_frame.size = Vector2(112.0, 142.0)
		var portrait_style := StyleBoxFlat.new()
		portrait_style.bg_color = Color("#173B50")
		portrait_style.border_color = Color("#7AD4E8")
		portrait_style.set_border_width_all(2)
		portrait_style.set_corner_radius_all(16)
		portrait_frame.add_theme_stylebox_override("panel", portrait_style)
		var portrait := TextureRect.new()
		portrait.texture = load("res://assets/icons/ui/advisor.png") as Texture2D
		portrait.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
		portrait.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_COVERED
		portrait.mouse_filter = Control.MOUSE_FILTER_IGNORE
		portrait_frame.add_child(portrait)
		_unlock_advisor_root.add_child(portrait_frame)
		var panel := PanelContainer.new()
		panel.name = "AdvisorMessagePanel"
		panel.position = Vector2(88.0, 0.0)
		panel.size = Vector2(418.0, 166.0)
		var panel_style := StyleBoxFlat.new()
		panel_style.bg_color = Color(0.96, 0.985, 1.0, 0.97)
		panel_style.border_color = Color("#75C8E2")
		panel_style.set_border_width_all(2)
		panel_style.set_corner_radius_all(18)
		panel_style.shadow_color = Color(0.0, 0.0, 0.0, 0.28)
		panel_style.shadow_size = 10
		panel.add_theme_stylebox_override("panel", panel_style)
		var content := VBoxContainer.new()
		content.add_theme_constant_override("separation", 5)
		panel.add_child(content)
		var header := HBoxContainer.new()
		content.add_child(header)
		var eyebrow := Label.new()
		eyebrow.text = "CITY ADVISOR  ·  UNLOCK GUIDANCE"
		eyebrow.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		eyebrow.add_theme_color_override("font_color", Color("#2784A4"))
		eyebrow.add_theme_font_size_override("font_size", 12)
		header.add_child(eyebrow)
		var close := Button.new()
		close.text = "×"
		close.custom_minimum_size = Vector2(30.0, 28.0)
		close.pressed.connect(_hide_unlock_advisor)
		header.add_child(close)
		_unlock_advisor_title = Label.new()
		_unlock_advisor_title.add_theme_color_override("font_color", Color("#183A50"))
		_unlock_advisor_title.add_theme_font_size_override("font_size", 19)
		content.add_child(_unlock_advisor_title)
		_unlock_advisor_message = Label.new()
		_unlock_advisor_message.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		_unlock_advisor_message.custom_minimum_size.y = 42.0
		_unlock_advisor_message.add_theme_color_override("font_color", Color("#344B5B"))
		_unlock_advisor_message.add_theme_font_size_override("font_size", 14)
		content.add_child(_unlock_advisor_message)
		_unlock_advisor_action = Label.new()
		_unlock_advisor_action.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		_unlock_advisor_action.add_theme_color_override("font_color", Color("#287A58"))
		_unlock_advisor_action.add_theme_font_size_override("font_size", 13)
		content.add_child(_unlock_advisor_action)
		_unlock_advisor_root.add_child(panel)
		get_viewport().size_changed.connect(_layout_unlock_advisor)
	_layout_unlock_advisor()
	_unlock_advisor_title.text = item_title
	_unlock_advisor_message.text = reason
	_unlock_advisor_action.text = next_step
	_unlock_advisor_root.show()
	_unlock_advisor_root.modulate.a = 0.0
	var tween := create_tween()
	tween.tween_property(_unlock_advisor_root, "modulate:a", 1.0, 0.18)

func _layout_unlock_advisor() -> void:
	if not is_instance_valid(_unlock_advisor_root):
		return
	var viewport_size := get_viewport().get_visible_rect().size
	var scale_factor := minf(1.0, viewport_size.x / 540.0)
	_unlock_advisor_root.scale = Vector2.ONE * scale_factor
	_unlock_advisor_root.offset_left = 12.0
	_unlock_advisor_root.offset_right = 520.0 * scale_factor
	_unlock_advisor_root.offset_top = -190.0 * scale_factor
	_unlock_advisor_root.offset_bottom = -12.0

func _hide_unlock_advisor() -> void:
	if is_instance_valid(_unlock_advisor_root):
		_unlock_advisor_root.hide()

func _highlight_submenu_choice(type_id: String) -> void:
	# Selection feedback must never paint opaque/dark cards behind the PNG artwork.
	for child in submenu.get_children():
		if child is Button:
			var button := child as Button
			for state in ["normal", "hover", "pressed", "disabled", "focus"]:
				button.add_theme_stylebox_override(state, StyleBoxEmpty.new())
			var title := button.find_child("Label", true, false) as Label
			if title:
				title.add_theme_color_override("font_color", Color("#4B9E38") if button.name == type_id else Color("#344B5B"))

func _on_building_choice_pressed(type_id: String) -> void:
	# Keep the existing test and scene callback contract while routing through
	# the same level, factory-capacity and placement checks as every menu item.
	_select_building_type(type_id)

func _set_tool_modes_off() -> void:
	_set_bulldozer_indicator(false)
	var scene := get_tree().current_scene
	var city_input = scene.get_node_or_null("CityInput") if scene else null
	if city_input:
		city_input.set_bulldoze_mode(false)
		city_input.set_bulldoze_road_mode(false)
	var road_system = scene.get_node_or_null("World/RoadSystem") if scene else null
	if road_system:
		road_system.set_road_mode(false)
		road_system.set_road_upgrade_mode(false)

func _set_bulldozer_indicator(active: bool) -> void:
	var indicator := get_node_or_null("BulldozerModeIndicator")
	if active:
		if indicator == null:
			var badge := PanelContainer.new()
			badge.name = "BulldozerModeIndicator"
			badge.anchor_left = 0.5
			badge.anchor_right = 0.5
			badge.offset_left = -112
			badge.offset_right = 112
			badge.offset_top = 12
			badge.offset_bottom = 52
			badge.z_index = 40
			badge.mouse_filter = Control.MOUSE_FILTER_IGNORE
			badge.add_theme_stylebox_override("panel", _toolbar_style(Color(0.30, 0.12, 0.06, 0.94), Color("#FFC247")))
			var label := Label.new()
			label.text = "BULLDOZER ACTIVE"
			label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
			label.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
			label.add_theme_color_override("font_color", Color("#FFD76A"))
			label.add_theme_font_size_override("font_size", 18)
			badge.add_child(label)
			add_child(badge)
			indicator = badge
		indicator.show()
	elif indicator:
		indicator.hide()

func _start_bulldoze_mode() -> void:
	_set_tool_modes_off()
	BuildManager.cancel_placement()
	var scene := get_tree().current_scene
	var city_input = scene.get_node_or_null("CityInput") if scene else null
	if city_input:
		city_input.set_bulldoze_mode(true)
	active_category = "bulldoze"
	_set_active_category_visuals("bulldoze")
	_set_bulldozer_indicator(true)
	for child in submenu.get_children():
		submenu.remove_child(child)
		child.queue_free()
	_add_submenu_button("bulldoze_active", "Bulldoze Active", "bulldoze", "Tap a building or road", true, "bulldoze")
	_finish_submenu_row()
	status_label.text = "Bulldozer active. Tap a building or road; press Cancel to exit."

func _start_road_upgrade_mode() -> void:
	_set_tool_modes_off()
	BuildManager.cancel_placement()
	var scene := get_tree().current_scene
	var road_system = scene.get_node_or_null("World/RoadSystem") if scene else null
	if road_system:
		road_system.set_road_upgrade_mode(true)
		status_label.text = "Road upgrade mode — tap a road tile. Unlocks: 4 lanes Lv 9, 6 lanes Lv 15, Avenue Lv 20. Width stays 7.4 m. Costs: 300 / 1200 / 1500 per tile."
	else:
		status_label.text = "Road system is unavailable."

func _start_bulldoze_road_mode() -> void:
	_set_tool_modes_off()
	BuildManager.cancel_placement()
	var scene := get_tree().current_scene
	var city_input = scene.get_node_or_null("CityInput") if scene else null
	if city_input:
		city_input.set_bulldoze_road_mode(true)
	active_category = "road"
	_set_active_category_visuals("road")
	_set_bulldozer_indicator(true)
	for child in submenu.get_children():
		submenu.remove_child(child)
		child.queue_free()
	_add_submenu_button("bulldoze_road_active", "Road Bulldozer", "bulldoze", "Tap a road to remove it", true, "road")
	_finish_submenu_row()
	status_label.text = "Road bulldozer active. Tap a road to remove it."

func _on_submenu_option(category: String, option_id: String) -> void:
	if option_id == "back":
		active_service_group = ""
		active_specialization_group = ""
		_show_submenu(active_category)
		return
	if option_id.begins_with("group_"):
		_stop_service_warning_pulse()
		var group_id := option_id.trim_prefix("group_")
		var groups: Array = SERVICE_GROUPS if category == "services" else (PARK_GROUPS if category == "parks" else SPECIALIZATION_GROUPS)
		for group in groups:
			if str(group.get("id", "")) == group_id:
				# Every group opens level two, including groups whose content is
				# intentionally locked for a later gameplay milestone.
				_show_group_buildings(group_id, category)
				return
	if category == "road":
		if option_id == "road_build":
			_set_tool_modes_off()
			BuildManager.cancel_placement()
			var scene := get_tree().current_scene
			var road_system = scene.get_node_or_null("World/RoadSystem") if scene else null
			if road_system:
				road_system.set_road_mode(true)
				status_label.text = "Road mode. Drag from a connected road to preview a route; release to confirm (free road construction). Width: 7.4 m."
			else:
				status_label.text = "Road system is unavailable."
		elif option_id == "road_upgrade":
			_start_road_upgrade_mode()
		elif option_id == "bulldoze_road":
			_start_bulldoze_road_mode()
	else:
		_show_building_info(option_id)

func _close_building_submenu(cancel_placement: bool = true) -> void:
	if cancel_placement:
		_on_cancel_pressed()
	elif submenu_scroll:
		submenu_scroll.hide()

func _unhandled_input(event: InputEvent) -> void:
	var residential_open := is_instance_valid(residential_overlay) and residential_overlay.is_visible_in_tree()
	if should_close_residential_panel(event, residential_open):
		_close_residential_panel()
		get_viewport().set_input_as_handled()
		return
	var production_open := is_instance_valid(production_overlay) and production_overlay.is_visible_in_tree()
	var build_menu_open := submenu_scroll != null and submenu_scroll.visible
	var escape_action := escape_tool_action(event, production_open, build_menu_open, _has_active_city_tool())
	match escape_action:
		"close_production":
			_close_production_panel()
		"close_build_menu":
			_close_build_menu()
		"cancel_tool":
			_on_cancel_pressed()
		_:
			pass
	if not escape_action.is_empty():
		get_viewport().set_input_as_handled()
		return
	if is_instance_valid(production_overlay) and event is InputEventKey and event.pressed and not event.echo and event.keycode == KEY_BACKSPACE:
		_close_production_panel()
		get_viewport().set_input_as_handled()
		return
	if event is InputEventKey and event.pressed and not event.echo and event.keycode == KEY_X:
		if submenu_scroll and submenu_scroll.visible:
			_close_build_menu()
		else:
			_on_cancel_pressed()
		get_viewport().set_input_as_handled()

static func should_close_residential_panel(event: InputEvent, panel_open: bool) -> bool:
	if not panel_open or not (event is InputEventKey):
		return false
	return event.pressed and not event.echo and (event.keycode == KEY_ESCAPE or event.keycode == KEY_BACKSPACE)


static func escape_tool_action(event: InputEvent, production_panel_open: bool, build_menu_open: bool, active_tool: bool) -> String:
	if not (event is InputEventKey and event.pressed and not event.echo and event.keycode == KEY_ESCAPE):
		return ""
	if production_panel_open:
		return "close_production"
	if build_menu_open:
		return "close_build_menu"
	if active_tool:
		return "cancel_tool"
	return ""

func _has_active_city_tool() -> bool:
	var scene := get_tree().current_scene
	var city_input = scene.get_node_or_null("CityInput") if is_instance_valid(scene) else null
	var road_system = scene.get_node_or_null("World/RoadSystem") if is_instance_valid(scene) else null
	return BuildManager.is_placing or BuildManager.is_moving \
		or (is_instance_valid(city_input) and (city_input.bulldoze_mode or city_input.bulldoze_road_mode)) \
		or (is_instance_valid(road_system) and (road_system.is_road_mode or road_system.is_road_upgrade_mode))

func _build_service_warning_banner() -> void:
	service_warning_panel = PanelContainer.new()
	service_warning_panel.name = "PersistentServiceWarnings"
	service_warning_panel.anchor_left = 0.5
	service_warning_panel.anchor_right = 0.5
	service_warning_panel.anchor_top = 0.0
	service_warning_panel.anchor_bottom = 0.0
	service_warning_panel.offset_left = -320.0
	service_warning_panel.offset_top = 112.0
	service_warning_panel.offset_right = 320.0
	service_warning_panel.offset_bottom = 300.0
	service_warning_panel.mouse_filter = Control.MOUSE_FILTER_STOP
	service_warning_panel.z_index = 70
	var panel_style := StyleBoxFlat.new()
	panel_style.bg_color = Color("#132D3B")
	panel_style.border_color = Color("#E5AD4D")
	panel_style.set_border_width_all(2)
	panel_style.set_corner_radius_all(14)
	panel_style.shadow_color = Color(0.0, 0.0, 0.0, 0.34)
	panel_style.shadow_size = 10
	panel_style.shadow_offset = Vector2(0.0, 4.0)
	panel_style.content_margin_left = 12.0
	panel_style.content_margin_right = 12.0
	panel_style.content_margin_top = 10.0
	panel_style.content_margin_bottom = 10.0
	service_warning_panel.add_theme_stylebox_override("panel", panel_style)
	add_child(service_warning_panel)

	var panel_content := HBoxContainer.new()
	panel_content.name = "ServiceWarningContent"
	panel_content.add_theme_constant_override("separation", int(12.0 * _ui_scale))
	panel_content.mouse_filter = Control.MOUSE_FILTER_PASS
	service_warning_panel.add_child(panel_content)

	var portrait := TextureRect.new()
	portrait.name = "ServiceAdvisorPortrait"
	portrait.texture = Icons.get_advisor_tex()
	portrait.custom_minimum_size = Vector2(76.0, 132.0) * _ui_scale
	portrait.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	portrait.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	portrait.texture_filter = CanvasItem.TEXTURE_FILTER_LINEAR
	portrait.mouse_filter = Control.MOUSE_FILTER_IGNORE
	panel_content.add_child(portrait)

	var details := VBoxContainer.new()
	details.name = "ServiceWarningDetails"
	details.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	details.add_theme_constant_override("separation", int(6.0 * _ui_scale))
	panel_content.add_child(details)

	var header := HBoxContainer.new()
	header.name = "ServiceWarningHeader"
	header.alignment = BoxContainer.ALIGNMENT_CENTER
	details.add_child(header)
	service_warning_label = Label.new()
	service_warning_label.name = "WarningText"
	service_warning_label.text = "CITY SERVICE ALERTS"
	service_warning_label.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	service_warning_label.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	service_warning_label.add_theme_color_override("font_color", Color("#FFE3A6"))
	service_warning_label.add_theme_font_size_override("font_size", maxi(15, _popup_font_size(17)))
	header.add_child(service_warning_label)
	var close_button := Button.new()
	close_button.name = "ServiceWarningsClose"
	close_button.text = "×"
	close_button.tooltip_text = "Dismiss current service alerts"
	close_button.custom_minimum_size = Vector2(34.0, 32.0) * _ui_scale
	close_button.focus_mode = Control.FOCUS_NONE
	close_button.add_theme_font_size_override("font_size", maxi(22, _popup_font_size(25)))
	close_button.add_theme_color_override("font_color", Color("#F7EAD2"))
	close_button.add_theme_stylebox_override("normal", StyleBoxEmpty.new())
	close_button.add_theme_stylebox_override("hover", _toolbar_style(Color("#6B3C32"), Color("#F4C17A")))
	close_button.pressed.connect(_dismiss_service_warning_panel)
	header.add_child(close_button)

	_service_warning_scroll = ScrollContainer.new()
	_service_warning_scroll.name = "ServiceWarningRowsScroll"
	_service_warning_scroll.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_service_warning_scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	_service_warning_scroll.vertical_scroll_mode = ScrollContainer.SCROLL_MODE_AUTO
	_service_warning_scroll.mouse_filter = Control.MOUSE_FILTER_STOP
	details.add_child(_service_warning_scroll)
	_service_warning_rows = VBoxContainer.new()
	_service_warning_rows.name = "ServiceWarningRows"
	_service_warning_rows.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_service_warning_rows.add_theme_constant_override("separation", int(5.0 * _ui_scale))
	_service_warning_scroll.add_child(_service_warning_rows)
	_update_service_warning_banner()

func _dismiss_service_warning_panel() -> void:
	_service_warning_dismissed = true
	if is_instance_valid(service_warning_panel):
		service_warning_panel.hide()

func _rebuild_service_warning_rows(active_specs: Array[Dictionary]) -> void:
	if not is_instance_valid(_service_warning_rows):
		return
	for child in _service_warning_rows.get_children():
		_service_warning_rows.remove_child(child)
		child.queue_free()
	for spec in active_specs:
		var service_id := str(spec.get("id", ""))
		var service_label := str(spec.get("label", ""))
		var affected := int(spec.get("count", 0))
		var button := Button.new()
		button.name = "ServiceAlert_" + service_id
		button.custom_minimum_size = Vector2(0.0, 46.0) * _ui_scale
		button.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		button.focus_mode = Control.FOCUS_ALL
		button.mouse_filter = Control.MOUSE_FILTER_STOP
		button.tooltip_text = "Open %s service options" % service_label
		button.add_theme_stylebox_override("normal", _toolbar_style(Color("#F7F1E5"), Color("#C99A4D")))
		button.add_theme_stylebox_override("hover", _toolbar_style(Color("#FFF7E5"), Color("#F2C56C")))
		button.add_theme_stylebox_override("pressed", _toolbar_style(Color("#E9D7B5"), Color("#E8B34D")))
		var row := HBoxContainer.new()
		row.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
		row.offset_left = 8.0 * _ui_scale
		row.offset_right = -8.0 * _ui_scale
		row.mouse_filter = Control.MOUSE_FILTER_IGNORE
		row.add_theme_constant_override("separation", int(10.0 * _ui_scale))
		button.add_child(row)
		var icon := Icons.make_icon(str(spec.get("icon", service_id)), Vector2(38.0, 38.0) * _ui_scale)
		icon.name = "ServiceAlertIcon"
		row.add_child(icon)
		var text_column := VBoxContainer.new()
		text_column.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		text_column.alignment = BoxContainer.ALIGNMENT_CENTER
		text_column.mouse_filter = Control.MOUSE_FILTER_IGNORE
		row.add_child(text_column)
		var message := Label.new()
		message.text = "%d homes lack %s" % [affected, service_label]
		message.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		message.add_theme_color_override("font_color", Color("#263B49"))
		message.add_theme_font_size_override("font_size", maxi(13, _popup_font_size(15)))
		message.mouse_filter = Control.MOUSE_FILTER_IGNORE
		text_column.add_child(message)
		var action_hint := Label.new()
		action_hint.text = "Tap to open the related service"
		action_hint.add_theme_color_override("font_color", Color("#71808A"))
		action_hint.add_theme_font_size_override("font_size", maxi(10, _popup_font_size(11)))
		action_hint.mouse_filter = Control.MOUSE_FILTER_IGNORE
		text_column.add_child(action_hint)
		var arrow := Label.new()
		arrow.text = "›"
		arrow.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
		arrow.add_theme_color_override("font_color", Color("#8C6428"))
		arrow.add_theme_font_size_override("font_size", maxi(24, _popup_font_size(28)))
		arrow.mouse_filter = Control.MOUSE_FILTER_IGNORE
		row.add_child(arrow)
		_service_warning_rows.add_child(button)
		button.pressed.connect(_on_service_warning_pressed.bind(service_id))
	if is_instance_valid(_service_warning_scroll):
		_service_warning_scroll.custom_minimum_size.y = minf(float(active_specs.size()) * 51.0, 255.0) * _ui_scale
		service_warning_panel.offset_bottom = service_warning_panel.offset_top + 100.0 * _ui_scale + _service_warning_scroll.custom_minimum_size.y
	var portrait := get_node_or_null("PersistentServiceWarnings/ServiceWarningContent/ServiceAdvisorPortrait") as TextureRect
	if is_instance_valid(portrait):
		portrait.custom_minimum_size.y = minf(maxf(110.0, 48.0 + float(active_specs.size()) * 51.0), 285.0) * _ui_scale

func _on_service_warning_pressed(service_id: String) -> void:
	var target_option := "group_" + service_id
	var target_category := "services"
	if service_id == "road":
		target_category = "road"
		target_option = "road_build"
	if is_instance_valid(service_warning_panel):
		service_warning_panel.hide()
	_on_category_pressed(target_category)
	call_deferred("_pulse_service_warning_target", target_option)

func _pulse_service_warning_target(option_id: String) -> void:
	await get_tree().process_frame
	if not is_instance_valid(submenu):
		return
	var button := submenu.get_node_or_null(NodePath(option_id)) as Button
	if not is_instance_valid(button):
		return
	_stop_service_warning_pulse()
	var artwork := button.find_child("SubmenuArtwork", true, false) as Control
	if not is_instance_valid(artwork):
		return
	_service_warning_pulse_button = button
	_service_warning_pulse_target = artwork
	button.grab_focus()
	button.add_theme_stylebox_override("normal", _toolbar_style(Color("#FFF0C8"), Color("#F0B33F")))
	button.add_theme_stylebox_override("hover", _toolbar_style(Color("#FFF5D9"), Color("#FFD36A")))
	artwork.pivot_offset = artwork.size * 0.5
	artwork.scale = Vector2.ONE
	_service_warning_pulse_tween = create_tween().set_loops()
	_service_warning_pulse_tween.tween_property(artwork, "scale", Vector2(1.18, 1.18), 0.38).set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_IN_OUT)
	_service_warning_pulse_tween.tween_property(artwork, "scale", Vector2.ONE, 0.38).set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_IN_OUT)

func _stop_service_warning_pulse() -> void:
	if is_instance_valid(_service_warning_pulse_tween):
		_service_warning_pulse_tween.kill()
	_service_warning_pulse_tween = null
	if is_instance_valid(_service_warning_pulse_target):
		_service_warning_pulse_target.scale = Vector2.ONE
	_service_warning_pulse_target = null
	if is_instance_valid(_service_warning_pulse_button):
		_service_warning_pulse_button.add_theme_stylebox_override("normal", StyleBoxEmpty.new())
		_service_warning_pulse_button.add_theme_stylebox_override("hover", StyleBoxEmpty.new())
	_service_warning_pulse_button = null

func _on_city_happiness_recalculated(average: float, _scores: Dictionary) -> void:
	# Keep the visible percentage tied to the authoritative completed city
	# calculation, not only to a secondary HUD update path.
	_on_happiness_changed(average)
	_update_service_warning_banner()

func _update_service_warning_banner() -> void:
	if not is_instance_valid(service_warning_panel) or not is_instance_valid(service_warning_label):
		return
	var warning_data: Dictionary = HappinessManager.get_city_service_warnings()
	var summary := str(warning_data.get("summary", ""))
	var counts: Dictionary = warning_data.get("counts", {})
	var warning_specs: Array[Dictionary] = [
		{"id":"road", "label":"road access", "icon":"road"},
		{"id":"power", "label":"power", "icon":"power"},
		{"id":"water", "label":"water", "icon":"water"},
		{"id":"sewage", "label":"sewage", "icon":"sewage"},
		{"id":"waste", "label":"waste collection", "icon":"waste"},
		{"id":"fire", "label":"fire coverage", "icon":"fire"},
		{"id":"police", "label":"police coverage", "icon":"police"},
		{"id":"health", "label":"health coverage", "icon":"health"}
	]
	var active_specs: Array[Dictionary] = []
	var signature_parts := PackedStringArray()
	for spec in warning_specs:
		var service_id := str(spec.get("id", ""))
		var affected := int(counts.get(service_id, 0))
		if affected <= 0:
			continue
		var active_spec: Dictionary = spec.duplicate()
		active_spec["count"] = affected
		active_specs.append(active_spec)
		signature_parts.append("%s:%d" % [service_id, affected])
	var signature := "|".join(signature_parts)
	if signature != _service_warning_signature:
		_service_warning_signature = signature
		_service_warning_dismissed = false
		_rebuild_service_warning_rows(active_specs)
	if summary.is_empty():
		_service_warning_dismissed = false
	service_warning_panel.visible = not summary.is_empty() and not _residential_focus_mode
	service_warning_label.text = "CITY SERVICE ALERTS"
	service_warning_label.tooltip_text = summary
	if submenu_scroll != null and submenu_scroll.visible:
		service_warning_panel.hide()
	if _service_warning_dismissed:
		service_warning_panel.hide()

func _set_residential_focus_mode(enabled: bool) -> void:
	_residential_focus_mode = enabled
	if is_instance_valid(_building_notification_layer) and _building_notification_layer.has_method("set_residential_focus_mode"):
		_building_notification_layer.call("set_residential_focus_mode", enabled)
	# Suppress rotating citizen complaints/hints while the player is choosing
	# residential upgrade materials. Restore them when the panel closes.
	var citizen_feedback := get_tree().current_scene.get_node_or_null("CitizenFeedback") if get_tree().current_scene else null
	if is_instance_valid(citizen_feedback) and citizen_feedback.has_method("set_residential_focus_mode"):
		citizen_feedback.call("set_residential_focus_mode", enabled)
	_update_service_warning_banner()

func _update_all() -> void:
	_on_level_changed(GameManager.level)
	_on_population_changed(GameManager.population)
	_on_happiness_changed(GameManager.happiness)
	_on_xp_changed(GameManager.experience, GameManager.get_xp_needed())
	_on_simoleons_changed(EconomyManager.simoleons)
	_on_keys_changed(EconomyManager.golden_keys)
	_on_storage_changed()
	_update_simcash()
	_on_power_changed(ServiceManager.total_power, ServiceManager.demand_power)
	_on_water_changed(ServiceManager.total_water, ServiceManager.demand_water)
	_update_service_summary()
	_update_service_warning_banner()

func _update_simcash() -> void:
	if simcash_label == null:
		return
	var amount := int(EconomyManager.sim_cash)
	if amount != _last_simcash_value:
		simcash_label.text = str(amount)
		_last_simcash_value = amount

func _on_level_changed(level: int) -> void:
	if level_label: level_label.text = str(level)
	_on_xp_changed(GameManager.experience, GameManager.get_xp_needed())
	if is_instance_valid(submenu_scroll) and submenu_scroll.visible and not active_category.is_empty():
		if not active_service_group.is_empty():
			_show_group_buildings(active_service_group, "services")
		elif not active_specialization_group.is_empty():
			_show_group_buildings(active_specialization_group, active_category)
		else:
			_show_submenu(active_category)

func _on_population_changed(population: int) -> void:
	if population_label: population_label.text = _format_count(population)

func _on_immigrants_arrived(amount: int, city_population: int) -> void:
	if status_label:
		status_label.text = "+%d new residents moved in! City population: %s" % [amount, _format_count(city_population)]

func _on_immigration_advice(message: String) -> void:
	if status_label:
		status_label.text = message

func _on_happiness_changed(value: float) -> void:
	if happiness_label:
		happiness_label.text = "%d%%" % roundi(value)

func _toggle_xp_info_panel() -> void:
	if not is_instance_valid(xp_info_panel):
		return
	_refresh_xp_info_panel()
	xp_info_panel.visible = not xp_info_panel.visible

func _refresh_xp_info_panel() -> void:
	if not is_instance_valid(xp_info_label):
		return
	var needed := maxi(1, GameManager.get_xp_needed())
	var remaining := maxi(0, needed - GameManager.experience)
	if GameManager.level >= 60:
		xp_info_label.text = "Mayor Level %d — maximum level reached.\nXP is earned by building and completing buildings, collecting production, unlocking achievements, and maintaining average city Happiness of at least 80 percent for each 60-second period." % GameManager.level
	else:
		xp_info_label.text = "Mayor Level %d → %d\nProgress: %d / %d XP — %d XP remaining.\nEarn XP by placing/completing buildings, collecting production, unlocking achievements, or keeping average city Happiness at 80 percent or higher for 60 seconds." % [GameManager.level, GameManager.level + 1, GameManager.experience, needed, remaining]

func _on_xp_changed(xp: int, needed: int) -> void:
	var safe_needed := maxi(1, needed)
	var remaining := maxi(0, safe_needed - xp)
	var next_level := mini(60, GameManager.level + 1)
	var progress_hint := "Level %d: %d XP remaining. XP comes from building, production collection, achievements and sustained happiness (80 percent or higher for 60 seconds)." % [next_level, remaining]
	if xp_text:
		xp_text.text = "%d / %d XP" % [xp, safe_needed]
		xp_text.tooltip_text = progress_hint
	if is_instance_valid(xp_progress):
		xp_progress.tooltip_text = progress_hint
	if is_instance_valid(level_badge_visual):
		level_badge_visual.tooltip_text = progress_hint
	if xp_progress:
		xp_progress.max_value = safe_needed
		xp_progress.value = clampi(xp, 0, safe_needed)
	if is_instance_valid(level_badge_visual):
		level_badge_visual.set_progress(float(clampi(xp, 0, safe_needed)) / float(safe_needed))
	_refresh_xp_info_panel()

func _on_level_up_rewarded(new_level: int, reward: int, keys: int) -> void:
	# level_changed updates the badge; reward signal is the single celebration trigger.
	# Queue multiple level-ups from one XP grant so every reward is celebrated exactly once.
	_level_up_queue.append({
		"level": new_level,
		"simoleons": reward,
		"keys": keys
	})
	_start_next_level_up_effect()

func _start_next_level_up_effect() -> void:
	if is_instance_valid(_level_up_effect) or _level_up_queue.is_empty():
		return

	var reward: Dictionary = _level_up_queue.pop_front()
	_level_up_effect = LevelUpEffectScript.new()
	_level_up_effect.name = "LevelUpCelebration"
	add_child(_level_up_effect)
	_level_up_effect.finished.connect(_on_level_up_effect_finished)
	_level_up_effect.play(
		int(reward["level"]),
		int(reward["simoleons"]),
		int(reward["keys"])
	)

	_level_up_camera = get_viewport().get_camera_3d()
	if is_instance_valid(_level_up_camera):
		_level_up_camera_origin = _level_up_camera.position
		_level_up_shake_elapsed = 0.0

func _process(delta: float) -> void:
	_sync_city_registration_keyboard_layout(delta)
	_sync_status_feedback_visibility()
	_factory_ready_scan_accum += delta
	if _factory_ready_scan_accum >= 0.5:
		_factory_ready_scan_accum = 0.0
		_refresh_factory_ready_icons()
	if is_instance_valid(production_panel):
		_production_tick_accum += delta
		if _production_tick_accum >= 0.25:
			_production_tick_accum = 0.0
			_update_production_timers()
		_update_production_orbit_projection()
	_update_residential_orbit_projection()
	_update_residential_material_carousel(delta)

	if not is_instance_valid(_level_up_effect) or not is_instance_valid(_level_up_camera):
		return

	# Tiny damped local offset; restore the exact camera position when the overlay ends.
	_level_up_shake_elapsed += delta
	var envelope := exp(-_level_up_shake_elapsed * 2.0)
	var shake := Vector3(
		sin(_level_up_shake_elapsed * 61.0) * 0.12,
		cos(_level_up_shake_elapsed * 47.0) * 0.08,
		0.0
	) * envelope
	_level_up_camera.position = _level_up_camera_origin + shake


func _sync_city_registration_keyboard_layout(delta: float) -> void:
	if not _city_registration_modal_active:
		_city_registration_keyboard_poll_accum = 0.0
		return
	_city_registration_keyboard_poll_accum += delta
	if _city_registration_keyboard_poll_accum < 0.12:
		return
	_city_registration_keyboard_poll_accum = 0.0
	var modal_layer := find_child("ChangeCityNameDialog", true, false) as Control
	if not is_instance_valid(modal_layer):
		return
	var form_scroll := modal_layer.find_child("CityNameFormScroll", true, false) as ScrollContainer
	var center := modal_layer.find_child("CityNameModalCenter", true, false) as CenterContainer
	var panel := modal_layer.find_child("CityNameModalPanel", true, false) as PanelContainer
	var input := modal_layer.find_child("CityNameInput", true, false) as LineEdit
	var heading_style := panel.get_theme_stylebox("panel") as StyleBoxFlat if is_instance_valid(panel) else null
	if not is_instance_valid(form_scroll) or not is_instance_valid(center) or not is_instance_valid(panel) or not is_instance_valid(heading_style):
		return
	var viewport_size := get_viewport().get_visible_rect().size
	var viewport_is_resized := _city_registration_initial_viewport_size.y > 0.0 and viewport_size.y < _city_registration_initial_viewport_size.y - 32.0
	var keyboard_height := 0.0
	if OS.has_feature("web") or OS.has_feature("android") or OS.has_feature("ios"):
		keyboard_height = float(DisplayServer.virtual_keyboard_get_height())
	if keyboard_height > 0.0:
		_city_registration_ime_height_observed = true
	elif _city_registration_keyboard_requested_at_ms > 0:
		if (_city_registration_ime_height_observed or _city_registration_viewport_was_resized) and not viewport_is_resized:
			_city_registration_keyboard_requested_at_ms = 0
			_city_registration_ime_height_observed = false
		elif not _city_registration_ime_height_observed:
			# Keep the form clear of the IME during its opening animation, and on
			# browser/Android builds that do not report a keyboard height.
			keyboard_height = viewport_size.y * (0.40 if viewport_size.x > viewport_size.y else 0.34)
	_city_registration_viewport_was_resized = viewport_is_resized
	var keyboard_visible := keyboard_height > 0.0 or (is_instance_valid(input) and input.has_focus() and viewport_is_resized)
	var previous_state := bool(modal_layer.get_meta("mshin_keyboard_visible", false))
	if keyboard_visible != previous_state:
		modal_layer.set_meta("mshin_keyboard_visible", keyboard_visible)
	_update_city_registration_modal_layout(modal_layer, form_scroll, center, panel, heading_style, input)

func _sync_status_feedback_visibility() -> void:
	if not is_instance_valid(status_label):
		return
	var scene := get_tree().current_scene
	var guide := scene.get_node_or_null("TutorialGuide") if is_instance_valid(scene) else null
	var guide_panel: Control = guide.get("_panel") as Control if is_instance_valid(guide) else null
	var coach_visible: bool = is_instance_valid(guide_panel) and guide_panel.visible
	if coach_visible:
		# The city coach already explains the current action. Suppress stale or
		# duplicate bottom status copy until the coach is dismissed/completed.
		status_label.text = ""
	status_label.visible = not coach_visible


func _refresh_factory_ready_icons() -> void:
	# Persistent action bubbles are rendered in screen space by a dedicated
	# layer. Keep legacy world labels hidden to avoid duplicate/overlapping icons.
	if is_instance_valid(_building_notification_layer):
		_building_notification_layer.refresh_now()
	for building in BuildManager.buildings.values():
		if not is_instance_valid(building):
			continue
		# Some simulation/test fixtures are lightweight Node3D objects and do
		# not expose the optional visual properties used by full building scenes.
		_hide_optional_building_visual(building, &"ready_item_sprite")
		_hide_optional_building_visual(building, &"action_notification_label")
		_hide_optional_building_visual(building, &"production_icon")


func _hide_optional_building_visual(building: Object, property_name: StringName) -> void:
	for property_info in building.get_property_list():
		if StringName(property_info.get("name", "")) != property_name:
			continue
		var visual: Variant = building.get(property_name)
		if visual is VisualInstance3D or visual is CanvasItem:
			visual.visible = false
		return


func _on_building_notification_collected(building_id: String, item_id: String, collected_count: int, blocked: bool) -> void:
	var item_name := str(ProductionManager.get_item_definition(item_id).get("name", item_id.capitalize()))
	if collected_count > 0:
		status_label.text = "Collected %s ×%d from %s." % [item_name, collected_count, building_id]
	elif blocked:
		status_label.text = "City Storage is full. Free space before collecting %s." % item_name
	else:
		status_label.text = "No ready %s remains at this building." % item_name
	if is_instance_valid(_building_notification_layer):
		_building_notification_layer.refresh_now()

func _on_level_up_effect_finished() -> void:
	if is_instance_valid(_level_up_camera):
		_level_up_camera.position = _level_up_camera_origin
	_level_up_camera = null
	if is_instance_valid(_level_up_effect):
		_level_up_effect.queue_free()
	_level_up_effect = null
	_start_next_level_up_effect()

func _on_simoleons_changed(_amount: int) -> void:
	if simoleons_label: simoleons_label.text = EconomyManager.get_formatted_simoleons()

func _on_keys_changed(amount: int) -> void:
	if keys_label: keys_label.text = _format_count(amount)

func _on_storage_changed() -> void:
	if storage_label: storage_label.text = StorageManager.get_storage_ratio()
	if is_instance_valid(storage_panel):
		_refresh_storage_panel()

func _on_power_changed(_total: int, _demand: int) -> void:
	_update_service_summary()

func _on_water_changed(_total: int, _demand: int) -> void:
	_update_service_summary()

func _on_sewage_changed(_total: int, _demand: int) -> void:
	_update_service_summary()

func _on_waste_changed(_total: int, _demand: int) -> void:
	_update_service_summary()

func _on_workforce_changed(_available: int, _demand: int, _employed: int) -> void:
	_update_service_summary()

func _on_traffic_changed(_demand: int, _capacity: int, _ratio: float) -> void:
	_update_service_summary()

func _service_summary_text() -> String:
	return "Demand / capacity — Power %d/%d · Water %d/%d · Sewage %d/%d · Waste %d/%d · Workers %d/%d employed (%d available) · Fire %d/%d homes · Police %d/%d homes · Health %d/%d homes · Traffic %d/%d (%d%%)" % [
		ServiceManager.demand_power, ServiceManager.total_power,
		ServiceManager.demand_water, ServiceManager.total_water,
		ServiceManager.demand_sewage, ServiceManager.total_sewage,
		ServiceManager.demand_waste, ServiceManager.total_waste,
		ServiceManager.employed_workers, ServiceManager.demand_workers, ServiceManager.available_workers,
		ServiceManager.served_fire_homes, ServiceManager.demand_fire_homes,
		ServiceManager.served_police_homes, ServiceManager.demand_police_homes,
		ServiceManager.served_health_homes, ServiceManager.demand_health_homes,
		TrafficManager.traffic_demand, TrafficManager.road_capacity, TrafficManager.get_congestion_percent()
	]

func _update_service_summary() -> void:
	var summary := _service_summary_text()
	if status_label:
		status_label.tooltip_text = summary
	if active_category == "services" and is_instance_valid(context_header_subtitle):
		context_header_subtitle.text = summary

func _format_count(value: int) -> String:
	if value >= 1000000:
		return "%.1fM" % (float(value) / 1000000.0)
	if value >= 10000:
		return "%.1fK" % (float(value) / 1000.0)
	return str(value)

func _on_currency_plus_pressed(currency: String) -> void:
	if not is_instance_valid(currency_panels):
		push_error("[HUD] Currency popup controller is missing.")
		return
	match currency.to_lower():
		"simoleons":
			currency_panels.open_conversion()
		"simcash", "money":
			currency_panels.open_store()
		_:
			push_warning("[HUD] Unknown currency plus action: " + currency)

func _on_sim_cash_changed(amount: int) -> void:
	if simcash_label:
		simcash_label.text = str(amount)
		_last_simcash_value = amount
	_refresh_storage_panel()


func _build_placement_controls() -> void:
	placement_controls = PanelContainer.new()
	placement_controls.name = "PlacementControls"
	placement_controls.anchor_left = 0.0
	placement_controls.anchor_right = 0.0
	placement_controls.anchor_top = 1.0
	placement_controls.anchor_bottom = 1.0
	placement_controls.offset_left = 12.0 * _ui_scale
	placement_controls.offset_right = 272.0 * _ui_scale
	placement_controls.offset_top = -82.0 * _ui_scale
	placement_controls.offset_bottom = -12.0 * _ui_scale
	placement_controls.z_index = 120
	placement_controls.mouse_filter = Control.MOUSE_FILTER_STOP
	var panel_style := StyleBoxFlat.new()
	panel_style.bg_color = Color("#102B3B")
	panel_style.border_color = Color("#8AD7F5")
	panel_style.set_border_width_all(2)
	panel_style.set_corner_radius_all(14)
	panel_style.content_margin_left = 5
	panel_style.content_margin_right = 5
	panel_style.content_margin_top = 5
	panel_style.content_margin_bottom = 5
	placement_controls.add_theme_stylebox_override("panel", panel_style)
	add_child(placement_controls)
	var actions := HBoxContainer.new()
	actions.add_theme_constant_override("separation", 6)
	placement_controls.add_child(actions)
	var rotate_button := Button.new()
	rotate_button.name = "RotatePlacementButton"
	rotate_button.text = "↻ Rotate"
	rotate_button.tooltip_text = "Rotate building 90 degrees"
	rotate_button.custom_minimum_size = Vector2(126, 54) * _ui_scale
	rotate_button.add_theme_font_size_override("font_size", int(21 * _ui_scale))
	rotate_button.add_theme_color_override("font_color", Color("#102B3B"))
	rotate_button.add_theme_stylebox_override("normal", _toolbar_style(Color("#8AD7F5"), Color("#D8F4FF")))
	rotate_button.add_theme_stylebox_override("hover", _toolbar_style(Color("#B2E8FA"), Color.WHITE))
	rotate_button.add_theme_stylebox_override("pressed", _toolbar_style(Color("#54B9E1"), Color("#D8F4FF")))
	rotate_button.pressed.connect(_on_rotate_placement_pressed)
	actions.add_child(rotate_button)
	var cancel_button := Button.new()
	cancel_button.name = "CancelPlacementButton"
	cancel_button.text = "✕ Cancel"
	cancel_button.tooltip_text = "Cancel building placement"
	cancel_button.custom_minimum_size = Vector2(104, 54) * _ui_scale
	cancel_button.add_theme_font_size_override("font_size", int(20 * _ui_scale))
	cancel_button.add_theme_color_override("font_color", Color("#FFFFFF"))
	cancel_button.add_theme_stylebox_override("normal", _toolbar_style(Color("#D94E56"), Color("#FFB7B7")))
	cancel_button.add_theme_stylebox_override("hover", _toolbar_style(Color("#EC6870"), Color.WHITE))
	cancel_button.add_theme_stylebox_override("pressed", _toolbar_style(Color("#B93440"), Color("#FFDADA")))
	cancel_button.pressed.connect(_on_cancel_pressed)
	actions.add_child(cancel_button)
	placement_controls.hide()

func _on_rotate_placement_pressed() -> void:
	if not BuildManager.rotate_placement():
		return
	var ghost := get_tree().current_scene.get_node_or_null("GhostPreview") if get_tree().current_scene else null
	if is_instance_valid(ghost) and ghost.visible:
		var previous_rotation := posmod(BuildManager.placement_rotation_quarters - 1, 4)
		var previous_size: Vector2i = BuildManager.get_building_size(BuildManager.selected_building_type, previous_rotation)
		var anchor_world: Vector3 = ghost.global_position - Vector3((previous_size.x - 1) * BuildManager.GRID_SIZE * 0.5, 0.95, (previous_size.y - 1) * BuildManager.GRID_SIZE * 0.5)
		var grid := BuildManager.world_to_grid(anchor_world)
		var definition: Dictionary = BuildManager.building_types.get(BuildManager.selected_building_type, {})
		ghost.show_at(BuildManager.grid_to_world(grid), BuildManager.get_selected_size(), BuildManager.can_place_at(grid, BuildManager.selected_building_type, BuildManager.placement_rotation_quarters), definition, float(BuildManager.placement_rotation_quarters) * PI * 0.5)
	status_label.text = "Building rotated 90 degrees. Check the green/red footprint, then tap to place."

func _on_placement_mode(active: bool) -> void:
	if is_instance_valid(placement_controls):
		placement_controls.visible = active
	if active:
		status_label.text = "Placement mode — rotate with ↻, cancel with X."
	else:
		status_label.text = ""

func _on_roads_pressed() -> void:
	BuildManager.cancel_placement()
	var road_system = get_tree().current_scene.get_node_or_null("World/RoadSystem")
	if road_system:
		road_system.set_road_mode(true)
		status_label.text = "Road mode — drag from a connected road, review the route and confirm for free (7.4 m wide)"

func open_construction_cancel_panel(building: Building) -> void:
	if not is_instance_valid(building) or building.status != "constructing":
		return
	_focus_camera_on_building(building)
	var refund_lines: Array[String] = []
	var refund_total := 0
	for item_id in building.construction_reserved_bom:
		var amount := int(building.construction_reserved_bom[item_id])
		refund_total += amount
		refund_lines.append("%s ×%d" % [str(item_id).capitalize(), amount])
	var dialog := ConfirmationDialog.new()
	dialog.name = "ConstructionCancellationDialog"
	dialog.title = "%s · CONSTRUCTION SITE" % str(building.definition.get("name", "Building"))
	dialog.dialog_text = "Construction is in progress. Canceling removes this site and returns §%d plus: %s" % [
		int(building.construction_reserved_simoleons), ", ".join(refund_lines) if not refund_lines.is_empty() else "no reserved materials"
	]
	dialog.get_ok_button().text = "CANCEL CONSTRUCTION"
	dialog.get_ok_button().disabled = false
	dialog.confirmed.connect(_cancel_construction_site.bind(building))
	dialog.confirmed.connect(dialog.queue_free)
	dialog.confirmed.connect(_restore_camera_focus)
	dialog.canceled.connect(dialog.queue_free)
	dialog.canceled.connect(_restore_camera_focus)
	add_child(dialog)
	dialog.popup_centered(Vector2i(480, 300))


func _cancel_construction_site(building: Building) -> void:
	if not is_instance_valid(building):
		return
	var refund_total := 0
	for item_id in building.construction_reserved_bom:
		refund_total += maxi(0, int(building.construction_reserved_bom[item_id]))
	if refund_total > StorageManager.get_free():
		_show_unlock_advisor(str(building.definition.get("name", "Construction")), "Canceling this site returns %d materials, but City Storage has only %d free slots." % [refund_total, StorageManager.get_free()], "Free at least %d City Storage slots, then tap CANCEL CONSTRUCTION again." % (refund_total - StorageManager.get_free()))
		return
	if not BuildManager.cancel_construction(building):
		_show_unlock_advisor(str(building.definition.get("name", "Construction")), "The construction cancellation transaction could not be completed.", "Check the reserved material refund and available City Storage, then retry.")
		return
	if is_instance_valid(status_label):
		status_label.text = "Construction canceled. Reserved materials and Simoleons were refunded."


func open_building_upgrade_panel(building: Building) -> void:
	if not is_instance_valid(building) or building.status != "completed":
		return
	_focus_camera_on_building(building)
	var stage := int(building.upgrade_stage)
	var cost := BuildManager.get_non_residential_upgrade_cost(building.building_type, stage)
	var duration := BuildManager.get_non_residential_upgrade_duration_seconds(building.building_type, stage)
	var requirements := BuildManager.get_non_residential_upgrade_bom(building.building_type, stage)
	var material_lines: Array[String] = []
	for item_id in requirements:
		material_lines.append("%s ×%d" % [str(item_id).capitalize(), int(requirements[item_id])])
	var lock_reason := BuildManager.get_non_residential_upgrade_lock_reason(building.building_type, stage)
	if not BuildManager.is_building_operational(building):
		lock_reason = "Restore Gateway road access and required operating services before upgrading."
	var dialog := ConfirmationDialog.new()
	dialog.name = "NonResidentialUpgradeDialog"
	dialog.title = "%s · UPGRADE" % str(building.definition.get("name", "Building"))
	if building.upgrade_in_progress:
		var refund_lines: Array[String] = []
		var refund_total := 0
		for item_id in building.upgrade_reserved_bom:
			var amount := int(building.upgrade_reserved_bom[item_id])
			refund_total += amount
			refund_lines.append("%s ×%d" % [str(item_id).capitalize(), amount])
		dialog.dialog_text = "Upgrade to Level %d is in progress. Remaining: %ds.\n\nCancel to refund §%d and return: %s" % [
			stage + 1, building.get_upgrade_remaining_seconds(), int(building.upgrade_reserved_simoleons), ", ".join(refund_lines)
		]
		dialog.get_ok_button().text = "CANCEL UPGRADE"
		dialog.get_ok_button().disabled = false
		dialog.confirmed.connect(_cancel_non_residential_upgrade.bind(building))
	else:
		dialog.dialog_text = "Level %d → %d\nCost: §%d\nConstruction time: %ds\nMaterials: %s" % [
			stage, stage + 1, cost, duration, ", ".join(material_lines)
		]
		if not lock_reason.is_empty():
			dialog.dialog_text += "\n\n" + lock_reason
		dialog.get_ok_button().text = "START UPGRADE"
		dialog.get_ok_button().disabled = false
		dialog.confirmed.connect(_start_non_residential_upgrade.bind(building))
	dialog.confirmed.connect(dialog.queue_free)
	dialog.confirmed.connect(_restore_camera_focus)
	dialog.canceled.connect(dialog.queue_free)
	dialog.canceled.connect(_restore_camera_focus)
	add_child(dialog)
	dialog.popup_centered(Vector2i(480, 340))

func _cancel_non_residential_upgrade(building: Building) -> void:
	if not is_instance_valid(building):
		return
	var refund_total := 0
	for item_id in building.upgrade_reserved_bom:
		refund_total += maxi(0, int(building.upgrade_reserved_bom[item_id]))
	if refund_total > StorageManager.get_free():
		_show_unlock_advisor(str(building.definition.get("name", "Building upgrade")), "Canceling this upgrade returns %d materials, but City Storage has only %d free slots." % [refund_total, StorageManager.get_free()], "Free at least %d City Storage slots, then tap CANCEL UPGRADE again." % (refund_total - StorageManager.get_free()))
		return
	if not building.cancel_upgrade():
		_show_unlock_advisor(str(building.definition.get("name", "Building upgrade")), "The upgrade cancellation transaction could not be completed.", "Check the reserved material refund and available City Storage, then retry.")
		return
	if is_instance_valid(status_label):
		status_label.text = "Upgrade canceled. Paid materials and Simoleons were refunded."
	if is_instance_valid(_production_building) and _production_building == building:
		open_production_panel(building)

func _start_non_residential_upgrade(building: Building) -> void:
	if not is_instance_valid(building):
		return
	var requirements := BuildManager.get_non_residential_upgrade_bom(building.building_type, int(building.upgrade_stage))
	if requirements.is_empty():
		_show_unlock_advisor(str(building.definition.get("name", "Building")), "No verified material bill (BOM) is configured for this upgrade stage.", "This is a building catalog-data issue; do not spend resources until the upgrade BOM is verified.")
		return
	if not BuildManager.is_building_operational(building):
		_show_unlock_advisor(str(building.definition.get("name", "Building")), "This building is not operational because its road access or required operating connection is missing.", "Restore the connected road and operational access, then start the upgrade again.")
		return
	var lock_reason := BuildManager.get_non_residential_upgrade_lock_reason(building.building_type, int(building.upgrade_stage))
	if not lock_reason.is_empty():
		_show_unlock_advisor(str(building.definition.get("name", "Building")), lock_reason, "Collect the missing materials or Simoleons, then select START UPGRADE again.")
		return
	if not building.try_upgrade():
		_show_unlock_advisor(str(building.definition.get("name", "Building")), "The upgrade transaction could not be completed.", "Check the building status and available storage, then retry.")
		return
	if is_instance_valid(status_label):
		status_label.text = "%s upgrade to Level %d started." % [str(building.definition.get("name", "Building")), int(building.upgrade_stage) + 1]
	if is_instance_valid(_production_building) and _production_building == building:
		open_production_panel(building)

func _popup_font_size(base_size: float) -> int:
	return maxi(16, roundi(base_size * _ui_scale))


func _settings_font_size(base_size: float) -> int:
	# Preserve readable text while allowing the compact landscape layout to fit.
	var viewport_size := get_viewport().get_visible_rect().size
	var responsive_scale := clampf(minf(viewport_size.x / 960.0, viewport_size.y / 520.0), 0.82, 1.12)
	return maxi(16, roundi(base_size * responsive_scale))


func open_production_panel(building: Building) -> void:
	if not is_instance_valid(building) or building.status != "completed":
		return
	var category := str(building.definition.get("category", ""))
	if category not in ["industrial", "commercial"]:
		return
	var selected_component = building.production_component
	if not is_instance_valid(selected_component) or selected_component.owner_building != building:
		return
	if bool(selected_component.is_factory) != (category == "industrial"):
		return
	if selected_component.is_factory:
		# A component must keep the exact factory catalog assigned to its owner.
		if str(selected_component.factory_type) != str(building.building_type):
			return
	else:
		var expected_shop_id := str(building.definition.get("shop_id", "building_supplies" if building.building_type == "shop_chain" else building.building_type))
		if str(selected_component.shop_id) != expected_shop_id:
			return

	# Only one building-detail modal may own input at a time. The residential
	# overlay has a higher z-index than production, so leaving it alive would
	# make a newly opened factory/store appear unresponsive or show stale data.
	_close_residential_panel()
	_close_city_needs_panel()
	_close_storage_panel()
	_close_trade_panel()
	_close_epic_project_panel()
	_close_production_panel()
	_focus_camera_on_building(building)
	_production_building = building
	_production_orbit_buttons.clear()
	if is_instance_valid(_production_world_orbit):
		_production_world_orbit.queue_free()
	_production_world_orbit = null
	var scene_root := get_tree().current_scene
	var camera_rig = scene_root.get_node_or_null("CameraRig") if scene_root else null
	if camera_rig != null and camera_rig.has_method("focus_on"):
		camera_rig.focus_on(building.global_position, 18.0)
	if is_instance_valid(production_overlay):
		production_overlay.queue_free()

	if selected_component.is_factory:
		_open_factory_production_panel(building, selected_component)
	else:
		_open_store_production_panel(building, selected_component)
	_add_procurement_return_button()


func _open_factory_production_panel(building: Building, component: ProductionComponent) -> void:
	# Factory ordering uses a dedicated, readable management sheet. Products and
	# the live order basket stay in one place; no floating orbit or drag gesture
	# is required to understand or start a production batch.
	var viewport_size := get_viewport().get_visible_rect().size
	var compact := viewport_size.y <= 600.0 or viewport_size.x <= 900.0
	var panel_width := minf(viewport_size.x * 0.96, 1080.0 * _ui_scale)
	var panel_height := minf(viewport_size.y * (0.98 if compact else 0.94), 760.0 * _ui_scale)

	production_overlay = Control.new()
	production_overlay.name = "ProductionOverlay"
	production_overlay.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	production_overlay.z_index = 100
	production_overlay.mouse_filter = Control.MOUSE_FILTER_STOP
	add_child(production_overlay)

	var shade := ColorRect.new()
	shade.name = "ProductionBackdrop"
	shade.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	shade.color = Color(0.015, 0.035, 0.055, 0.78)
	shade.mouse_filter = Control.MOUSE_FILTER_STOP
	production_overlay.add_child(shade)

	production_panel = PanelContainer.new()
	production_panel.name = "BuildingProductionPanel"
	production_panel.anchor_left = 0.5
	production_panel.anchor_right = 0.5
	production_panel.anchor_top = 1.0
	production_panel.anchor_bottom = 1.0
	production_panel.offset_left = -panel_width * 0.5
	production_panel.offset_right = panel_width * 0.5
	production_panel.offset_top = -panel_height - 12.0 * _ui_scale
	production_panel.offset_bottom = -12.0 * _ui_scale
	var panel_style := StyleBoxFlat.new()
	panel_style.bg_color = Color("#F4F8FB")
	panel_style.border_color = Color("#B8D5E4")
	panel_style.set_border_width_all(2)
	panel_style.set_corner_radius_all(22)
	panel_style.shadow_color = Color(0.0, 0.0, 0.0, 0.42)
	panel_style.shadow_size = 18
	panel_style.shadow_offset = Vector2(0, 5)
	panel_style.content_margin_left = 12 if compact else 18
	panel_style.content_margin_right = 12 if compact else 18
	panel_style.content_margin_top = 8 if compact else 14
	panel_style.content_margin_bottom = 8 if compact else 14
	production_panel.add_theme_stylebox_override("panel", panel_style)
	production_panel.mouse_filter = Control.MOUSE_FILTER_PASS
	production_overlay.add_child(production_panel)

	var root := VBoxContainer.new()
	root.name = "FactoryProductionLayout"
	root.add_theme_constant_override("separation", 7 if compact else 10)
	production_panel.add_child(root)

	var header := PanelContainer.new()
	header.name = "FactoryProductionHeader"
	header.add_theme_stylebox_override("panel", _toolbar_style(Color("#123F59"), Color("#2F7898")))
	root.add_child(header)
	var header_row := HBoxContainer.new()
	header_row.name = "ProductionHeaderRow"
	header_row.add_theme_constant_override("separation", 10)
	header.add_child(header_row)
	var icon := Icons.make_icon(str(component.factory_type), Vector2(52, 52) * _ui_scale)
	icon.name = "ProductionBuildingIcon"
	header_row.add_child(icon)
	var title_stack := VBoxContainer.new()
	title_stack.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	title_stack.add_theme_constant_override("separation", 1)
	header_row.add_child(title_stack)
	var title := Label.new()
	title.text = str(building.definition.get("name", "Factory")).to_upper()
	title.add_theme_font_size_override("font_size", _popup_font_size(19 if not compact else 16))
	title.add_theme_color_override("font_color", Color.WHITE)
	title_stack.add_child(title)
	var subtitle := Label.new()
	subtitle.text = "Choose a material to start a batch. Each batch runs independently."
	subtitle.add_theme_font_size_override("font_size", _popup_font_size(12))
	subtitle.add_theme_color_override("font_color", Color("#C7E1EC"))
	title_stack.add_child(subtitle)
	var balance := Label.new()
	balance.name = "FactoryCurrentBalance"
	balance.text = "§ %s" % _format_count(EconomyManager.simoleons)
	balance.add_theme_font_size_override("font_size", _popup_font_size(17))
	balance.add_theme_color_override("font_color", Color("#FFE08A"))
	header_row.add_child(balance)
	var close := Button.new()
	close.name = "ProductionClose"
	close.text = "✕"
	close.custom_minimum_size = Vector2(42, 42) * _ui_scale
	close.add_theme_font_size_override("font_size", _popup_font_size(20))
	close.add_theme_stylebox_override("normal", _toolbar_style(Color("#EAF3F7"), Color("#B8D5E4")))
	close.add_theme_color_override("font_color", Color("#17394D"))
	close.pressed.connect(_close_production_panel)
	header_row.add_child(close)

	var products_heading := HBoxContainer.new()
	products_heading.name = "FactoryProductsHeading"
	root.add_child(products_heading)
	var products_title := Label.new()
	products_title.text = "AVAILABLE MATERIALS"
	products_title.add_theme_font_size_override("font_size", _popup_font_size(15))
	products_title.add_theme_color_override("font_color", Color("#234B60"))
	products_title.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	products_heading.add_child(products_title)
	var products_hint := Label.new()
	products_hint.text = "Tap once to order"
	products_hint.add_theme_font_size_override("font_size", _popup_font_size(12))
	products_hint.add_theme_color_override("font_color", Color("#66808E"))
	products_heading.add_child(products_hint)

	var products_scroll := ScrollContainer.new()
	products_scroll.name = "FactoryProductsScroll"
	products_scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	products_scroll.vertical_scroll_mode = ScrollContainer.SCROLL_MODE_AUTO
	products_scroll.size_flags_vertical = Control.SIZE_EXPAND_FILL
	products_scroll.custom_minimum_size.y = minf(viewport_size.y * (0.62 if compact else 0.34), 300.0)
	root.add_child(products_scroll)
	var products_grid := GridContainer.new()
	products_grid.name = "FactoryProductsGrid"
	products_grid.columns = 1 if viewport_size.x < 560.0 else (2 if compact else (3 if viewport_size.x < 1000.0 else 4))
	products_grid.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	products_grid.add_theme_constant_override("h_separation", 9)
	products_grid.add_theme_constant_override("v_separation", 9)
	products_scroll.add_child(products_grid)

	var item_ids := ProductionManager.get_factory_material_ids(str(component.factory_type))
	for item_id_variant in item_ids:
		var item_id := str(item_id_variant)
		if not ProductionManager.raw_materials.has(item_id):
			continue
		var data: Dictionary = ProductionManager.raw_materials[item_id]
		var required_level := int(data.get("level", 1))
		var locked := required_level > GameManager.level
		var cost := ProductionManager.get_factory_order_cost(item_id)
		var free_slot := _find_first_available_production_slot(component)
		var affordable := cost > 0 and EconomyManager.simoleons >= cost
		var product_card := Button.new()
		product_card.name = "Slot%d_%s" % [free_slot, item_id]
		product_card.custom_minimum_size = Vector2(maxf(190.0, 240.0 * _ui_scale), maxf(240.0, 320.0 * _ui_scale))
		product_card.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		product_card.focus_mode = Control.FOCUS_NONE
		product_card.disabled = locked
		product_card.add_theme_stylebox_override("normal", _toolbar_style(Color("#FFFFFF"), Color("#D1E0E8")))
		product_card.add_theme_stylebox_override("hover", _toolbar_style(Color("#EAF7FC"), Color("#55A4C6")))
		product_card.add_theme_stylebox_override("pressed", _toolbar_style(Color("#D9EFF8"), Color("#287DA2")))
		product_card.add_theme_stylebox_override("disabled", _toolbar_style(Color("#E8ECEF"), Color("#CDD6DB")))
		product_card.add_theme_color_override("font_color", Color("#24495B"))
		var card_content := VBoxContainer.new()
		card_content.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
		card_content.alignment = BoxContainer.ALIGNMENT_CENTER
		card_content.add_theme_constant_override("separation", 2)
		card_content.mouse_filter = Control.MOUSE_FILTER_IGNORE
		product_card.add_child(card_content)
		var product_icon_size := maxf(160.0, (176.0 if compact else 160.0) * _ui_scale)
		var product_icon := Icons.make_item_icon("raw", item_id, Vector2(product_icon_size, product_icon_size))
		product_icon.mouse_filter = Control.MOUSE_FILTER_IGNORE
		card_content.add_child(product_icon)
		var product_name := Label.new()
		product_name.text = str(data.get("name", item_id.capitalize()))
		product_name.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		product_name.add_theme_font_size_override("font_size", _popup_font_size(14))
		product_name.add_theme_color_override("font_color", Color("#203F50"))
		card_content.add_child(product_name)
		var duration := Label.new()
		duration.text = _format_duration(int(data.get("time_sec", 60)))
		duration.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		duration.add_theme_font_size_override("font_size", _popup_font_size(11))
		duration.add_theme_color_override("font_color", Color("#5B7482"))
		card_content.add_child(duration)
		var price := Label.new()
		price.name = "FactoryOrderPrice_" + item_id
		price.text = "ORDER  §%s" % _format_count(cost)
		price.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		price.add_theme_font_size_override("font_size", _popup_font_size(12))
		price.add_theme_color_override("font_color", Color("#A87516") if affordable else Color("#A33A36"))
		card_content.add_child(price)
		var state := Label.new()
		state.text = "LEVEL %d" % required_level if locked else ("PRICE UNVERIFIED" if cost <= 0 else ("NO SLOT" if free_slot < 0 else ("NEED §%d" % cost if not affordable else "TAP TO ORDER")))
		state.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		state.add_theme_font_size_override("font_size", _popup_font_size(9))
		state.add_theme_color_override("font_color", Color("#A33A36") if locked or cost <= 0 or free_slot < 0 or not affordable else Color("#34734D"))
		card_content.add_child(state)
		product_card.set_meta("production_item_id", item_id)
		product_card.set_meta("production_building_id", building.get_instance_id())
		# Use BaseButton.pressed as the single activation path for both mouse
		# and the HUD native ScreenTouch router. This keeps touch taps independent
		# of the legacy world-orbit drag state.
		product_card.pressed.connect(_on_production_item_pressed.bind(building, item_id, free_slot, product_card))
		products_grid.add_child(product_card)

	var detail_scroll := ScrollContainer.new()
	detail_scroll.name = "ProductionDetailsScroll"
	detail_scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	detail_scroll.vertical_scroll_mode = ScrollContainer.SCROLL_MODE_AUTO
	detail_scroll.custom_minimum_size.y = 48.0 * _ui_scale
	detail_scroll.visible = not compact
	detail_scroll.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	root.add_child(detail_scroll)
	var detail_host := Control.new()
	detail_host.name = "ProductionDetailsHost"
	detail_host.custom_minimum_size = Vector2(maxf(240.0, panel_width - 70.0 * _ui_scale), 44.0 * _ui_scale)
	detail_host.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	detail_scroll.add_child(detail_host)

	var basket_header := HBoxContainer.new()
	basket_header.name = "ProductionQueueHeading"
	root.add_child(basket_header)
	var basket_title := Label.new()
	basket_title.text = "ACTIVE ORDERS"
	basket_title.add_theme_font_size_override("font_size", _popup_font_size(15))
	basket_title.add_theme_color_override("font_color", Color("#234B60"))
	basket_title.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	basket_header.add_child(basket_title)
	var basket_summary := Label.new()
	basket_summary.name = "ProductionBasketSummary"
	var paid_total := 0
	for i in range(component.get_slot_count()):
		paid_total += int(component.get_slot(i).get("order_cost", 0))
	basket_summary.text = "PAID §%s   ·   BALANCE §%s" % [_format_count(paid_total), _format_count(EconomyManager.simoleons)]
	basket_summary.add_theme_font_size_override("font_size", _popup_font_size(12))
	basket_summary.add_theme_color_override("font_color", Color("#93640F"))
	basket_header.add_child(basket_summary)
	var queue_count := Label.new()
	queue_count.name = "ProductionQueueCount"
	queue_count.text = "%d / %d" % [component.get_slot_count() - _count_empty_production_slots(component), component.get_slot_count()]
	queue_count.add_theme_font_size_override("font_size", _popup_font_size(12))
	queue_count.add_theme_color_override("font_color", Color("#526D7D"))
	basket_header.add_child(queue_count)

	var orders_scroll := ScrollContainer.new()
	orders_scroll.name = "ProductionOrdersScroll"
	orders_scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	orders_scroll.vertical_scroll_mode = ScrollContainer.SCROLL_MODE_AUTO
	orders_scroll.size_flags_vertical = Control.SIZE_EXPAND_FILL
	orders_scroll.custom_minimum_size.y = (88.0 if compact else 130.0) * _ui_scale
	root.add_child(orders_scroll)
	var orders_list := VBoxContainer.new()
	orders_list.name = "ProductionOrdersList"
	orders_list.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	orders_list.add_theme_constant_override("separation", 7)
	orders_scroll.add_child(orders_list)

	var visible_orders := 0
	for slot_index in range(component.get_slot_count()):
		var slot: Dictionary = component.get_slot(slot_index)
		if slot.is_empty():
			continue
		visible_orders += 1
		var item_id := str(slot.get("item_id", ""))
		var item_data: Dictionary = ProductionManager.raw_materials.get(item_id, {})
		var item_name := str(item_data.get("name", item_id.capitalize()))
		var ready := bool(slot.get("ready", false))
		var remaining := maxi(0, int(slot.get("finish_unix", 0)) - int(Time.get_unix_time_from_system()))
		var order_card := PanelContainer.new()
		order_card.name = "OrderCard%d" % slot_index
		order_card.custom_minimum_size = Vector2(120, 104) * _ui_scale
		order_card.add_theme_stylebox_override("panel", _toolbar_style(Color("#FFFFFF"), Color("#D3E0E7")))
		orders_list.add_child(order_card)
		var order_row := HBoxContainer.new()
		order_row.add_theme_constant_override("separation", 10)
		order_card.add_child(order_row)
		var order_icon := Icons.make_item_icon("raw", item_id, Vector2(48, 48) * _ui_scale)
		order_icon.name = "QueueItemIcon%d" % slot_index
		order_row.add_child(order_icon)
		var order_details := VBoxContainer.new()
		order_details.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		order_details.add_theme_constant_override("separation", 1)
		order_row.add_child(order_details)
		var order_name := Label.new()
		order_name.text = item_name
		order_name.add_theme_font_size_override("font_size", _popup_font_size(14))
		order_name.add_theme_color_override("font_color", Color("#24495B"))
		order_details.add_child(order_name)
		var order_state := Label.new()
		order_state.name = "OrderState%d" % slot_index
		order_state.text = "READY TO COLLECT" if ready else "IN PRODUCTION"
		order_state.add_theme_font_size_override("font_size", _popup_font_size(10))
		order_state.add_theme_color_override("font_color", Color("#28734A") if ready else Color("#587487"))
		order_details.add_child(order_state)
		var paid := int(slot.get("order_cost", 0))
		if paid > 0:
			var paid_label := Label.new()
			paid_label.name = "OrderPayment%d" % slot_index
			paid_label.text = "ORDER PAID  §%s" % _format_count(paid)
			paid_label.add_theme_font_size_override("font_size", _popup_font_size(10))
			paid_label.add_theme_color_override("font_color", Color("#93640F"))
			order_details.add_child(paid_label)
		if not ready:
			var timer := Label.new()
			timer.name = "TimerSlot%d" % slot_index
			timer.set_meta("slot_index", slot_index)
			timer.text = _format_clock_duration(remaining)
			timer.add_theme_font_size_override("font_size", _popup_font_size(17))
			timer.add_theme_color_override("font_color", Color("#A87516"))
			order_details.add_child(timer)
			var progress := ProgressBar.new()
			progress.name = "ProgressSlot%d" % slot_index
			progress.set_meta("slot_index", slot_index)
			progress.show_percentage = false
			progress.custom_minimum_size.y = 6.0 * _ui_scale
			progress.size_flags_horizontal = Control.SIZE_EXPAND_FILL
			progress.max_value = 1.0
			var total := maxf(1.0, component.get_item_production_time(item_id))
			var started := int(slot.get("start_unix", int(slot.get("finish_unix", 0)) - int(total)))
			progress.value = clampf(1.0 - float(remaining) / total, 0.0, 1.0)
			progress.set_meta("start_unix", started)
			progress.set_meta("finish_unix", int(slot.get("finish_unix", 0)))
			order_details.add_child(progress)
			_production_timer_labels.append(timer)
			_production_progress_bars.append(progress)
		else:
			var collect := Button.new()
			collect.name = "CollectSlot%d" % slot_index
			var has_room := StorageManager.can_add(item_id, 1)
			collect.text = "COLLECT" if has_room else "STORAGE FULL"
			collect.disabled = false
			collect.custom_minimum_size = Vector2(108, 42) * _ui_scale
			collect.add_theme_font_size_override("font_size", _popup_font_size(12))
			collect.add_theme_stylebox_override("normal", _toolbar_style(Color("#F1CB59"), Color("#E4B43B")))
			collect.add_theme_color_override("font_color", Color("#3B2D0A"))
			collect.pressed.connect(func():
				if component.collect(slot_index):
					status_label.text = "Collected %s into City Storage." % item_name
				else:
					_show_unlock_advisor(item_name, "City Storage has no free slot for this finished product.", "Free at least one City Storage slot, then tap COLLECT again.")
				open_production_panel(building)
			)
			order_row.add_child(collect)

	if visible_orders == 0:
		var empty_card := PanelContainer.new()
		empty_card.name = "ProductionOrdersEmptyState"
		empty_card.add_theme_stylebox_override("panel", _toolbar_style(Color("#FFFFFF"), Color("#D3E0E7")))
		orders_list.add_child(empty_card)
		var empty_text := Label.new()
		empty_text.text = "No active batches yet. Select a material above to place your first order."
		empty_text.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		empty_text.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		empty_text.add_theme_font_size_override("font_size", _popup_font_size(12))
		empty_text.add_theme_color_override("font_color", Color("#607987"))
		empty_card.add_child(empty_text)

	var footer := Label.new()
	footer.text = "Finished materials are transferred to City Storage when you collect them."
	footer.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	footer.add_theme_font_size_override("font_size", _popup_font_size(10))
	footer.add_theme_color_override("font_color", Color("#607987"))
	root.add_child(footer)
	if compact and visible_orders == 0:
		basket_header.visible = false
		orders_scroll.visible = false
		footer.visible = false




func _open_store_production_panel(building: Building, component: ProductionComponent) -> void:
	# Commercial stores use the same focused, touch-first workspace as factories.
	# Ingredient quantities and live City Storage counts are visible on every card.
	var viewport_size := get_viewport().get_visible_rect().size
	var compact := viewport_size.y <= 600.0 or viewport_size.x <= 900.0
	var panel_width := minf(viewport_size.x * 0.96, 1080.0 * _ui_scale)
	var panel_height := minf(viewport_size.y * 0.94, 760.0 * _ui_scale)

	production_overlay = Control.new()
	production_overlay.name = "ProductionOverlay"
	production_overlay.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	production_overlay.z_index = 100
	production_overlay.mouse_filter = Control.MOUSE_FILTER_STOP
	add_child(production_overlay)

	var shade := ColorRect.new()
	shade.name = "ProductionBackdrop"
	shade.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	shade.color = Color(0.015, 0.035, 0.055, 0.78)
	shade.mouse_filter = Control.MOUSE_FILTER_STOP
	production_overlay.add_child(shade)

	production_panel = PanelContainer.new()
	production_panel.name = "BuildingProductionPanel"
	production_panel.anchor_left = 0.5
	production_panel.anchor_right = 0.5
	production_panel.anchor_top = 1.0
	production_panel.anchor_bottom = 1.0
	production_panel.offset_left = -panel_width * 0.5
	production_panel.offset_right = panel_width * 0.5
	production_panel.offset_top = -panel_height - 12.0 * _ui_scale
	production_panel.offset_bottom = -12.0 * _ui_scale
	var panel_style := StyleBoxFlat.new()
	panel_style.bg_color = Color("#F4F8FB")
	panel_style.border_color = Color("#B8D5E4")
	panel_style.set_border_width_all(2)
	panel_style.set_corner_radius_all(22)
	panel_style.shadow_color = Color(0.0, 0.0, 0.0, 0.42)
	panel_style.shadow_size = 18
	panel_style.shadow_offset = Vector2(0, 5)
	panel_style.content_margin_left = 18.0 * _ui_scale
	panel_style.content_margin_right = 18.0 * _ui_scale
	panel_style.content_margin_top = 14.0 * _ui_scale
	panel_style.content_margin_bottom = 14.0 * _ui_scale
	production_panel.add_theme_stylebox_override("panel", panel_style)
	production_panel.mouse_filter = Control.MOUSE_FILTER_PASS
	production_overlay.add_child(production_panel)

	var margin := MarginContainer.new()
	margin.name = "StoreProductionMargins"
	margin.add_theme_constant_override("margin_left", 4)
	margin.add_theme_constant_override("margin_right", 4)
	margin.add_theme_constant_override("margin_top", 3)
	margin.add_theme_constant_override("margin_bottom", 3)
	production_panel.add_child(margin)
	var root := VBoxContainer.new()
	root.name = "StoreProductionLayout"
	root.add_theme_constant_override("separation", 10 if not compact else 7)
	margin.add_child(root)

	var header := PanelContainer.new()
	header.name = "StoreProductionHeader"
	header.add_theme_stylebox_override("panel", _toolbar_style(Color("#123F59"), Color("#2F7898")))
	root.add_child(header)
	var header_margin := MarginContainer.new()
	header_margin.add_theme_constant_override("margin_left", 10)
	header_margin.add_theme_constant_override("margin_right", 10)
	header_margin.add_theme_constant_override("margin_top", 7)
	header_margin.add_theme_constant_override("margin_bottom", 7)
	header.add_child(header_margin)
	var header_row := HBoxContainer.new()
	header_row.name = "ProductionHeaderRow"
	header_row.add_theme_constant_override("separation", 10)
	header_margin.add_child(header_row)
	var icon := Icons.make_icon(building.building_type, Vector2(42, 42) * _ui_scale)
	icon.name = "ProductionBuildingIcon"
	header_row.add_child(icon)
	var title_stack := VBoxContainer.new()
	title_stack.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	title_stack.add_theme_constant_override("separation", 2)
	header_row.add_child(title_stack)
	var title := Label.new()
	title.text = str(building.definition.get("name", "Store")).to_upper()
	title.add_theme_font_size_override("font_size", _popup_font_size(19 if not compact else 16))
	title.add_theme_color_override("font_color", Color.WHITE)
	title_stack.add_child(title)
	var subtitle := Label.new()
	subtitle.text = "Choose a product. Required materials are taken from City Storage when the order starts."
	subtitle.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	subtitle.add_theme_font_size_override("font_size", _popup_font_size(11 if compact else 12))
	subtitle.add_theme_color_override("font_color", Color("#C7E1EC"))
	title_stack.add_child(subtitle)
	if ProductionManager.is_store_star_upgrade_supported(str(component.shop_id)):
		var star_status := Label.new()
		star_status.name = "StoreStarStatus"
		star_status.text = "★".repeat(component.store_star_level) + "☆".repeat(3 - component.store_star_level)
		star_status.add_theme_font_size_override("font_size", _popup_font_size(13))
		star_status.add_theme_color_override("font_color", Color("#FFE08A"))
		header_row.add_child(star_status)
		var star_offer := ProductionManager.get_store_star_offer(str(component.shop_id), component.store_star_level)
		if not star_offer.is_empty():
			var star_button := Button.new()
			star_button.name = "UpgradeStoreStar"
			star_button.text = "UPGRADE"
			star_button.disabled = false
			star_button.tooltip_text = "Level %d · §%s · %d%% faster" % [int(star_offer.get("level", 999)), _format_count(int(star_offer.get("cost", 0))), int(star_offer.get("reduction", 0))]
			star_button.add_theme_font_size_override("font_size", _popup_font_size(11))
			star_button.pressed.connect(_upgrade_store_star.bind(building))
			header_row.add_child(star_button)
	var close := Button.new()
	close.name = "ProductionClose"
	close.text = "✕"
	close.custom_minimum_size = Vector2(42, 42) * _ui_scale
	close.add_theme_font_size_override("font_size", _popup_font_size(20))
	close.add_theme_stylebox_override("normal", _toolbar_style(Color("#EAF3F7"), Color("#B8D5E4")))
	close.add_theme_color_override("font_color", Color("#17394D"))
	close.pressed.connect(_close_production_panel)
	header_row.add_child(close)

	var products_heading := HBoxContainer.new()
	products_heading.name = "StoreProductsHeading"
	root.add_child(products_heading)
	var products_title := Label.new()
	products_title.text = "AVAILABLE PRODUCTS"
	products_title.add_theme_font_size_override("font_size", _popup_font_size(15))
	products_title.add_theme_color_override("font_color", Color("#234B60"))
	products_title.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	products_heading.add_child(products_title)
	var products_hint := Label.new()
	products_hint.text = "Tap to make · missing inputs offer a full chain"
	products_hint.add_theme_font_size_override("font_size", _popup_font_size(12))
	products_hint.add_theme_color_override("font_color", Color("#66808E"))
	products_heading.add_child(products_hint)

	var products_scroll := ScrollContainer.new()
	products_scroll.name = "StoreProductsScroll"
	products_scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	products_scroll.vertical_scroll_mode = ScrollContainer.SCROLL_MODE_AUTO
	products_scroll.size_flags_vertical = Control.SIZE_EXPAND_FILL
	products_scroll.custom_minimum_size.y = minf(viewport_size.y * (0.48 if compact else 0.34), 300.0 * _ui_scale)
	root.add_child(products_scroll)
	var products_grid := GridContainer.new()
	products_grid.name = "StoreProductsGrid"
	products_grid.columns = 1 if viewport_size.x < 560.0 else (2 if compact else (3 if viewport_size.x < 1100.0 else 4))
	products_grid.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	products_grid.add_theme_constant_override("h_separation", 10)
	products_grid.add_theme_constant_override("v_separation", 10)
	products_scroll.add_child(products_grid)

	var item_ids := ProductionManager.get_store_catalog_ids(str(component.shop_id))
	var free_slot := _find_first_available_production_slot(component)
	for item_variant in item_ids:
		var item_id := str(item_variant)
		var recipe := ProductionManager.get_recipe(item_id)
		var data: Dictionary = ProductionManager.get_store_item_definition(str(component.shop_id), item_id)
		if data.is_empty():
			continue
		var inputs: Dictionary = recipe.get("inputs", {})
		var lock_reason := ProductionManager.get_recipe_lock_reason(item_id, component.store_star_level)
		var inputs_unlocked := ProductionManager.are_recipe_inputs_unlocked(recipe)
		var missing_count := 0
		var ingredient_parts: Array[String] = []
		for input_variant in inputs.keys():
			var input_id := str(input_variant)
			var required := int(inputs[input_variant])
			var owned := StorageManager.get_count(input_id)
			missing_count += maxi(0, required - owned)
			var input_data := ProductionManager.get_item_definition(input_id)
			ingredient_parts.append("%s %d/%d" % [str(input_data.get("name", input_id.capitalize())), owned, required])
		var ingredients_text := " · ".join(ingredient_parts)
		var can_make := missing_count == 0 and lock_reason.is_empty() and inputs_unlocked and free_slot >= 0
		var card := Button.new()
		card.name = "Slot%d_%s" % [free_slot, item_id]
		card.custom_minimum_size = Vector2(maxf(190.0, 240.0 * _ui_scale), maxf(240.0, 300.0 * _ui_scale))
		card.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		card.focus_mode = Control.FOCUS_NONE
		card.disabled = lock_reason.begins_with("Unlocks at Level") or lock_reason.begins_with("Mshin custom unlock at Level")
		card.add_theme_stylebox_override("normal", _toolbar_style(Color("#FFFFFF"), Color("#D1E0E8")))
		card.add_theme_stylebox_override("hover", _toolbar_style(Color("#EAF7FC"), Color("#55A4C6")))
		card.add_theme_stylebox_override("pressed", _toolbar_style(Color("#D9EFF8"), Color("#287DA2")))
		card.add_theme_stylebox_override("disabled", _toolbar_style(Color("#EEF1F3"), Color("#CDD6DB")))
		card.add_theme_color_override("font_color", Color("#24495B"))
		var card_margin := MarginContainer.new()
		card_margin.add_theme_constant_override("margin_left", 8)
		card_margin.add_theme_constant_override("margin_right", 8)
		card_margin.add_theme_constant_override("margin_top", 7)
		card_margin.add_theme_constant_override("margin_bottom", 7)
		card_margin.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
		card.add_child(card_margin)
		var card_content := VBoxContainer.new()
		card_content.alignment = BoxContainer.ALIGNMENT_CENTER
		card_content.add_theme_constant_override("separation", 3)
		card_content.mouse_filter = Control.MOUSE_FILTER_IGNORE
		card_margin.add_child(card_content)
		var product_icon_size := maxf(144.0, (160.0 if compact else 144.0) * _ui_scale)
		var product_icon := Icons.make_item_icon("crafted", item_id, Vector2(product_icon_size, product_icon_size))
		product_icon.mouse_filter = Control.MOUSE_FILTER_IGNORE
		card_content.add_child(product_icon)
		var product_name := Label.new()
		product_name.text = str(data.get("name", item_id.capitalize()))
		product_name.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		product_name.add_theme_font_size_override("font_size", _popup_font_size(13))
		product_name.add_theme_color_override("font_color", Color("#203F50"))
		card_content.add_child(product_name)
		var duration := Label.new()
		duration.name = "Duration_%s" % item_id
		duration.text = "PRODUCTION · " + _format_duration(int(ceil(component.get_item_production_time(item_id))))
		duration.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		duration.add_theme_font_size_override("font_size", _popup_font_size(10))
		duration.add_theme_color_override("font_color", Color("#5B7482"))
		card_content.add_child(duration)
		var trade_value := int(data.get("value", 0))
		var trade_value_label := Label.new()
		trade_value_label.name = "TradeValue_%s" % item_id
		trade_value_label.text = "TRADE VALUE · §%s" % _format_count(trade_value) if trade_value > 0 else "TRADE VALUE · NOT VERIFIED"
		trade_value_label.tooltip_text = "Reference Trade Depot value; not a guaranteed sale price."
		trade_value_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		trade_value_label.add_theme_font_size_override("font_size", _popup_font_size(10))
		trade_value_label.add_theme_color_override("font_color", Color("#8A641F"))
		card_content.add_child(trade_value_label)
		var ingredients := Label.new()
		ingredients.name = "Ingredients_%s" % item_id
		ingredients.text = ingredients_text if not ingredients_text.is_empty() else "Recipe inputs not verified"
		ingredients.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		ingredients.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		ingredients.add_theme_font_size_override("font_size", _popup_font_size(9))
		ingredients.add_theme_color_override("font_color", Color("#34734D") if can_make else Color("#A33A36"))
		card_content.add_child(ingredients)
		var state := Label.new()
		state.name = "StoreProductState_%s" % item_id
		state.text = "READY TO MAKE" if can_make else (lock_reason if not lock_reason.is_empty() else ("INGREDIENT LOCKED" if not inputs_unlocked else ("NO FREE SLOT" if free_slot < 0 else ("TAP FOR FULL CHAIN" if missing_count > 0 else "NOT AVAILABLE"))))
		state.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		state.add_theme_font_size_override("font_size", _popup_font_size(9))
		state.add_theme_color_override("font_color", Color("#34734D") if can_make else Color("#A33A36"))
		card_content.add_child(state)
		card.set_meta("production_item_id", item_id)
		card.set_meta("production_building_id", building.get_instance_id())
		card.pressed.connect(_on_production_item_pressed.bind(building, item_id, -1, card))
		products_grid.add_child(card)

	var basket_header := HBoxContainer.new()
	basket_header.name = "ProductionQueueHeading"
	root.add_child(basket_header)
	var basket_title := Label.new()
	basket_title.text = "PRODUCTION QUEUE"
	basket_title.add_theme_font_size_override("font_size", _popup_font_size(15))
	basket_title.add_theme_color_override("font_color", Color("#234B60"))
	basket_title.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	basket_header.add_child(basket_title)
	var queue_count := Label.new()
	queue_count.name = "ProductionQueueCount"
	queue_count.text = "%d / %d" % [component.get_slot_count() - _count_empty_production_slots(component), component.get_slot_count()]
	queue_count.add_theme_font_size_override("font_size", _popup_font_size(13))
	queue_count.add_theme_color_override("font_color", Color("#526D7D"))
	basket_header.add_child(queue_count)
	var next_slot_cost := component.get_next_store_queue_slot_cost()
	var add_slot := Button.new()
	add_slot.name = "PurchaseQueueSlot"
	add_slot.text = ("+ SLOT · %d SC" % next_slot_cost) if next_slot_cost > 0 else ("MAX SLOTS" if component.get_slot_count() >= ProductionComponent.MAX_STORE_QUEUE_SLOTS else "UNAVAILABLE")
	add_slot.disabled = component.get_slot_count() >= ProductionComponent.MAX_STORE_QUEUE_SLOTS
	add_slot.tooltip_text = "Add one queue slot." if next_slot_cost > 0 else "Maximum capacity or no verified price for this custom store."
	add_slot.add_theme_font_size_override("font_size", _popup_font_size(11))
	add_slot.pressed.connect(_purchase_store_queue_slot.bind(building))
	basket_header.add_child(add_slot)

	var orders_scroll := ScrollContainer.new()
	orders_scroll.name = "ProductionOrdersScroll"
	orders_scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	orders_scroll.vertical_scroll_mode = ScrollContainer.SCROLL_MODE_AUTO
	orders_scroll.size_flags_vertical = Control.SIZE_EXPAND_FILL
	orders_scroll.custom_minimum_size.y = (76.0 if compact else 140.0) * _ui_scale
	root.add_child(orders_scroll)
	var orders_list := VBoxContainer.new()
	orders_list.name = "ProductionOrdersList"
	orders_list.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	orders_list.add_theme_constant_override("separation", 8)
	orders_scroll.add_child(orders_list)

	var visible_orders := 0
	for slot_index in range(component.get_slot_count()):
		var slot: Dictionary = component.get_slot(slot_index)
		if slot.is_empty():
			continue
		visible_orders += 1
		var item_id := str(slot.get("item_id", ""))
		var item_data := ProductionManager.get_item_definition(item_id)
		var item_name := str(item_data.get("name", item_id.capitalize()))
		var ready := bool(slot.get("ready", false))
		var waiting := not ready and int(slot.get("finish_unix", 0)) <= 0
		var remaining := maxi(0, int(slot.get("finish_unix", 0)) - int(Time.get_unix_time_from_system()))
		var order_card := PanelContainer.new()
		order_card.name = "QueueSlot%d" % slot_index
		order_card.custom_minimum_size = Vector2(120, 100) * _ui_scale
		order_card.add_theme_stylebox_override("panel", _toolbar_style(Color("#FFFFFF"), Color("#D3E0E7")))
		orders_list.add_child(order_card)
		var order_margin := MarginContainer.new()
		order_margin.add_theme_constant_override("margin_left", 10)
		order_margin.add_theme_constant_override("margin_right", 10)
		order_margin.add_theme_constant_override("margin_top", 7)
		order_margin.add_theme_constant_override("margin_bottom", 7)
		order_card.add_child(order_margin)
		var order_row := HBoxContainer.new()
		order_row.add_theme_constant_override("separation", 10)
		order_margin.add_child(order_row)
		var order_icon := Icons.make_item_icon("crafted", item_id, Vector2(46, 46) * _ui_scale)
		order_icon.name = "QueueItemIcon%d" % slot_index
		order_row.add_child(order_icon)
		var order_details := VBoxContainer.new()
		order_details.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		order_details.add_theme_constant_override("separation", 2)
		order_row.add_child(order_details)
		var order_name := Label.new()
		order_name.text = item_name
		order_name.add_theme_font_size_override("font_size", _popup_font_size(14))
		order_name.add_theme_color_override("font_color", Color("#24495B"))
		order_details.add_child(order_name)
		var state := Label.new()
		state.name = "OrderState%d" % slot_index
		state.text = "READY TO COLLECT" if ready else ("WAITING IN QUEUE" if waiting else "IN PRODUCTION")
		state.add_theme_font_size_override("font_size", _popup_font_size(11))
		state.add_theme_color_override("font_color", Color("#28734A") if ready else Color("#587487"))
		order_details.add_child(state)
		if not ready and not waiting:
			var timer := Label.new()
			timer.name = "TimerSlot%d" % slot_index
			timer.set_meta("slot_index", slot_index)
			timer.text = _format_clock_duration(remaining)
			timer.add_theme_font_size_override("font_size", _popup_font_size(17))
			timer.add_theme_color_override("font_color", Color("#A87516"))
			order_details.add_child(timer)
			var progress := ProgressBar.new()
			progress.name = "ProgressSlot%d" % slot_index
			progress.set_meta("slot_index", slot_index)
			progress.show_percentage = false
			progress.custom_minimum_size.y = 7.0 * _ui_scale
			progress.size_flags_horizontal = Control.SIZE_EXPAND_FILL
			progress.max_value = 1.0
			var total := maxf(1.0, component.get_item_production_time(item_id))
			var started := int(slot.get("start_unix", int(slot.get("finish_unix", 0)) - int(total)))
			progress.value = clampf(1.0 - float(remaining) / total, 0.0, 1.0)
			progress.set_meta("start_unix", started)
			progress.set_meta("finish_unix", int(slot.get("finish_unix", 0)))
			order_details.add_child(progress)
			_production_timer_labels.append(timer)
			_production_progress_bars.append(progress)
		if ready:
			var collect := Button.new()
			collect.name = "CollectSlot%d" % slot_index
			var has_room := StorageManager.can_add(item_id, 1)
			collect.text = "COLLECT" if has_room else "STORAGE FULL"
			collect.disabled = false
			collect.custom_minimum_size = Vector2(112, 44) * _ui_scale
			collect.add_theme_font_size_override("font_size", _popup_font_size(12))
			collect.add_theme_stylebox_override("normal", _toolbar_style(Color("#F1CB59"), Color("#E4B43B")))
			collect.add_theme_color_override("font_color", Color("#3B2D0A"))
			collect.pressed.connect(func():
				if component.collect(slot_index):
					status_label.text = "Collected %s into City Storage." % item_name
				else:
					_show_unlock_advisor(item_name, "City Storage has no free slot for this finished product.", "Free at least one City Storage slot, then tap COLLECT again.")
				open_production_panel(building)
			)
			order_row.add_child(collect)

	if visible_orders == 0:
		var empty_card := PanelContainer.new()
		empty_card.name = "ProductionOrdersEmptyState"
		empty_card.add_theme_stylebox_override("panel", _toolbar_style(Color("#FFFFFF"), Color("#D3E0E7")))
		orders_list.add_child(empty_card)
		var empty_margin := MarginContainer.new()
		empty_margin.add_theme_constant_override("margin_left", 10)
		empty_margin.add_theme_constant_override("margin_right", 10)
		empty_margin.add_theme_constant_override("margin_top", 9)
		empty_margin.add_theme_constant_override("margin_bottom", 9)
		empty_card.add_child(empty_margin)
		var empty_text := Label.new()
		empty_text.text = "No active orders. Tap a product when all required ingredients are in City Storage."
		empty_text.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		empty_text.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		empty_text.add_theme_font_size_override("font_size", _popup_font_size(12))
		empty_text.add_theme_color_override("font_color", Color("#607987"))
		empty_margin.add_child(empty_text)

	var footer := Label.new()
	footer.text = "Ingredients are deducted once when an order starts. Collect finished products into City Storage."
	footer.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	footer.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	footer.add_theme_font_size_override("font_size", _popup_font_size(10))
	footer.add_theme_color_override("font_color", Color("#607987"))
	root.add_child(footer)


func _purchase_store_queue_slot(building: Building) -> void:
	if not is_instance_valid(building) or not is_instance_valid(building.production_component):
		return
	var component: ProductionComponent = building.production_component
	var cost := component.get_next_store_queue_slot_cost()
	if component.get_slot_count() >= ProductionComponent.MAX_STORE_QUEUE_SLOTS:
		_show_unlock_advisor(str(building.definition.get("name", "Store queue")), "This store already has the maximum %d queue slots." % ProductionComponent.MAX_STORE_QUEUE_SLOTS, "Collect finished products or use the existing queue slots.")
	elif cost <= 0:
		_show_unlock_advisor(str(building.definition.get("name", "Store queue")), "A verified SimCash price is not available for another queue slot in this store.", "This store's queue expansion is not enabled in the current catalog.")
	elif EconomyManager.sim_cash < cost:
		_show_unlock_advisor(str(building.definition.get("name", "Store queue")), "The next queue slot costs %d SimCash; your balance is %d." % [cost, EconomyManager.sim_cash], "Earn or obtain more SimCash, then tap + SLOT again.")
	elif component.purchase_store_queue_slot(cost):
		status_label.text = "Queue capacity increased to %d slots." % component.get_slot_count()
	else:
		_show_unlock_advisor(str(building.definition.get("name", "Store queue")), "The queue-slot purchase could not be completed.", "Check the store's current queue capacity and SimCash balance, then retry.")
	open_production_panel(building)

func _upgrade_store_star(building: Building) -> void:
	if not is_instance_valid(building) or not is_instance_valid(building.production_component):
		return
	var component: ProductionComponent = building.production_component
	var offer := ProductionManager.get_store_star_offer(str(component.shop_id), component.store_star_level)
	if offer.is_empty():
		_show_unlock_advisor(str(building.definition.get("name", "Store")), "The next Store Star level has no verified unlock offer.", "Continue using the current store tier; no unverified upgrade price or Level has been invented.")
	elif GameManager.level < int(offer.get("level", 999)):
		_show_unlock_advisor(str(building.definition.get("name", "Store")), "This Store Star upgrade unlocks at Mayor Level %d; your current Level is %d." % [int(offer.get("level", 999)), GameManager.level], "Earn XP to reach the required Mayor Level.")
	elif EconomyManager.simoleons < int(offer.get("cost", 0)):
		_show_unlock_advisor(str(building.definition.get("name", "Store")), "This Store Star upgrade costs §%s; your current balance is §%s." % [_format_count(int(offer.get("cost", 0))), _format_count(EconomyManager.simoleons)], "Earn or collect more Simoleons, then tap UPGRADE again.")
	elif component.upgrade_store_star():
		status_label.text = "Store upgraded to %d star. New orders use the reduced production time." % component.store_star_level
	else:
		_show_unlock_advisor(str(building.definition.get("name", "Store")), "The Store Star transaction could not be completed.", "Review the offer and current store state, then retry.")
	open_production_panel(building)


func _show_production_item_details(building: Building, item_id: String, slot_index: int) -> void:
	if not is_instance_valid(production_panel) or not is_instance_valid(building):
		return
	var host := production_panel.find_child("ProductionDetailsHost", true, false) as Control
	if not is_instance_valid(host):
		return
	var detail_scroll := host.get_parent() as ScrollContainer
	if is_instance_valid(detail_scroll):
		detail_scroll.visible = true
	for child in host.get_children():
		child.queue_free()

	var component = building.production_component
	var is_factory: bool = bool(component.is_factory)
	var data: Dictionary = ProductionManager.raw_materials.get(item_id, ProductionManager.get_store_item_definition(str(component.shop_id), item_id))
	var recipe: Dictionary = {} if is_factory else ProductionManager.get_recipe(item_id)
	var inputs: Dictionary = recipe.get("inputs", {})
	var lock_reason := ProductionManager.get_recipe_lock_reason(item_id, component.store_star_level) if not is_factory else ("Unlocks at Level %d" % int(data.get("level", 1)) if int(data.get("level", 1)) > GameManager.level else "")
	var missing := "" if is_factory else ProductionManager.get_missing_inputs_text(item_id)
	# Crafted orders can start an automatic dependency chain even when
	# ingredients are not yet in City Storage. The scheduler reserves each
	# dependency when its real store/factory job is accepted.
	var factory_order_cost := ProductionManager.get_factory_order_cost(item_id) if is_factory else 0
	var can_start: bool = slot_index >= 0 and lock_reason.is_empty() and (not is_factory or EconomyManager.simoleons >= factory_order_cost) and (is_factory or (not recipe.is_empty() and StorageManager.has_items(inputs)))

	var detail := PanelContainer.new()
	detail.name = "ProductionItemDetails"
	detail.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	detail.add_theme_stylebox_override("panel", _toolbar_style(Color("#102D3D"), Color("#5BA8C2")))
	host.add_child(detail)
	var detail_row := HBoxContainer.new()
	detail_row.add_theme_constant_override("separation", 12)
	detail.add_child(detail_row)

	var selected_icon := Icons.make_item_icon("raw" if is_factory else "crafted", item_id, Vector2(52, 52) * _ui_scale)
	detail_row.add_child(selected_icon)
	var text_stack := VBoxContainer.new()
	text_stack.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	text_stack.add_theme_constant_override("separation", 1)
	detail_row.add_child(text_stack)
	var selected_name := Label.new()
	selected_name.text = str(data.get("name", item_id.capitalize()))
	selected_name.add_theme_font_size_override("font_size", _popup_font_size(18))
	selected_name.add_theme_color_override("font_color", Color("#F2F8FA"))
	text_stack.add_child(selected_name)
	var production_time := Label.new()
	var selected_recipe: Dictionary = {} if is_factory else ProductionManager.get_recipe(item_id)
	if is_factory:
		production_time.text = "PRODUCTION TIME  " + _format_duration(int(data.get("time_sec", 60)))
	elif selected_recipe.is_empty() and int(data.get("time_sec", 0)) > 0:
		production_time.text = "REFERENCE TIME  " + _format_duration(int(data.get("time_sec", 0))) + " · INPUTS DISPUTED"
	elif selected_recipe.is_empty():
		production_time.text = "PRODUCTION TIME  NOT VERIFIED"
	else:
		production_time.text = "PRODUCTION TIME  " + _format_duration(int(ceil(component.get_item_production_time(item_id))))
	production_time.add_theme_font_size_override("font_size", _popup_font_size(14))
	production_time.add_theme_color_override("font_color", Color("#B9D4DF"))
	text_stack.add_child(production_time)
	if is_factory:
		var order_price_label := Label.new()
		order_price_label.name = "FactoryOrderCost"
		order_price_label.text = "ORDER COST  §%s  ·  BALANCE  §%s" % [_format_count(factory_order_cost), _format_count(EconomyManager.simoleons)]
		order_price_label.add_theme_font_size_override("font_size", _popup_font_size(14))
		order_price_label.add_theme_color_override("font_color", Color("#F2C96D") if can_start else Color("#FF9D91"))
		text_stack.add_child(order_price_label)
	var provenance := str(data.get("source", ""))
	if provenance.to_lower().contains("conflict") or provenance.to_lower().contains("verify") or not bool(data.get("unlock_level_verified", true)):
		var provenance_warning := Label.new()
		provenance_warning.name = "RecipeDataWarning"
		provenance_warning.text = "REFERENCE DATA DISAGREES · VERIFY RECIPE BEFORE FINAL BALANCE" if provenance.to_lower().contains("conflict") else "MAYOR LEVEL GATE NOT VERIFIED · PRODUCTION LOCKED"
		provenance_warning.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		provenance_warning.add_theme_font_size_override("font_size", _popup_font_size(13))
		provenance_warning.add_theme_color_override("font_color", Color("#A13F35"))
		text_stack.add_child(provenance_warning)
	if is_factory:
		var storage_label := Label.new()
		storage_label.text = "IN CITY STORAGE  %d" % StorageManager.get_count(item_id)
		storage_label.add_theme_font_size_override("font_size", _popup_font_size(14))
		storage_label.add_theme_color_override("font_color", Color("#B9D4DF"))
		text_stack.add_child(storage_label)
	else:
		var ingredients_label := Label.new()
		ingredients_label.name = "IngredientsLabel"
		ingredients_label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		ingredients_label.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		var ingredient_lines: Array[String] = []
		for input_id in inputs:
			var input_data: Dictionary = ProductionManager.get_item_definition(str(input_id))
			var required := int(inputs[input_id])
			var owned := StorageManager.get_count(str(input_id))
			ingredient_lines.append("%s  %d/%d" % [str(input_data.get("name", str(input_id).capitalize())), owned, required])
			if owned < required:
				can_start = false
		var candidate_inputs: Array = data.get("candidate_inputs", [])
		if inputs.is_empty() and not candidate_inputs.is_empty():
			var candidate_lines: Array[String] = []
			for candidate_index in range(candidate_inputs.size()):
				var candidate: Dictionary = candidate_inputs[candidate_index]
				var candidate_parts: Array[String] = []
				for candidate_id in candidate:
					var candidate_definition := ProductionManager.get_item_definition(str(candidate_id))
					candidate_parts.append("%s ×%d" % [str(candidate_definition.get("name", str(candidate_id).capitalize())), int(candidate[candidate_id])])
				candidate_lines.append("Option %d: %s" % [candidate_index + 1, ", ".join(candidate_parts)])
			ingredients_label.text = "CONFLICTING REFERENCE INPUTS — NOT CRAFTABLE\n" + "\n".join(candidate_lines)
		else:
			ingredients_label.text = ("REQUIRED ITEMS  " + "   •   ".join(ingredient_lines)) if not inputs.is_empty() else "RECIPE INPUTS NOT VERIFIED — PRODUCTION DISABLED"
		ingredients_label.add_theme_font_size_override("font_size", _popup_font_size(14))
		ingredients_label.add_theme_color_override("font_color", Color("#B9D4DF") if can_start else Color("#FF9D91"))
		text_stack.add_child(ingredients_label)
		if int(data.get("value", 0)) > 0:
			var reference_value := Label.new()
			reference_value.name = "ReferenceTradeValue"
			reference_value.text = "REFERENCE MAX TRADE VALUE  %s SIMOLEONS" % _format_count(int(data.value))
			reference_value.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
			reference_value.add_theme_font_size_override("font_size", _popup_font_size(13))
			reference_value.add_theme_color_override("font_color", Color("#587487"))
			text_stack.add_child(reference_value)
		if not inputs.is_empty():
			var chain_label := Label.new()
			chain_label.name = "RecipeSupplyChain"
			var chain_estimate_seconds: float = ProductionManager.get_estimated_chain_seconds(item_id)
			var chain_estimate_text := "EST. REMAINING: " + _format_clock_duration(int(chain_estimate_seconds)) + " (APPROX.)" if chain_estimate_seconds >= 0.0 else "ESTIMATE UNAVAILABLE — RECIPE DATA NOT VERIFIED"
			chain_label.text = "SUPPLY CHAIN\n" + ProductionManager.get_recipe_dependency_text(item_id) + "\n" + chain_estimate_text
			chain_label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
			chain_label.add_theme_font_size_override("font_size", _popup_font_size(8))
			chain_label.add_theme_color_override("font_color", Color("#587487"))
			text_stack.add_child(chain_label)
	if not lock_reason.is_empty() or not missing.is_empty() or slot_index < 0 or (is_factory and EconomyManager.simoleons < factory_order_cost):
		var reason := Label.new()
		reason.name = "ProductionBlockReason"
		reason.text = lock_reason if not lock_reason.is_empty() else ("NO FREE PRODUCTION SLOT" if slot_index < 0 else ("NOT ENOUGH SIMOLEONS · NEED §%d" % factory_order_cost if is_factory and EconomyManager.simoleons < factory_order_cost else "MISSING CITY STORAGE: " + missing))
		reason.add_theme_font_size_override("font_size", _popup_font_size(13))
		reason.add_theme_color_override("font_color", Color("#A33A36"))
		text_stack.add_child(reason)

	# A store order with missing intermediate inputs can be explicitly started
	# as a dependency chain. The player remains in control; no ingredients are
	# silently fabricated and the scheduler only uses real connected suppliers.
	if not is_factory and slot_index >= 0 and not recipe.is_empty() and lock_reason.is_empty() and ProductionManager.are_recipe_inputs_unlocked(recipe) and not missing.is_empty():
		var chain_button := Button.new()
		chain_button.name = "StartAutomaticProductionChain"
		chain_button.text = "PRODUCE FULL CHAIN"
		chain_button.custom_minimum_size = Vector2(190, 46) * _ui_scale
		chain_button.add_theme_font_size_override("font_size", _popup_font_size(13))
		chain_button.add_theme_stylebox_override("normal", _toolbar_style(Color("#DDF2E4"), Color("#65A77A")))
		chain_button.add_theme_stylebox_override("hover", _toolbar_style(Color("#C8E8D3"), Color("#3F8D5C")))
		chain_button.add_theme_color_override("font_color", Color("#205C38"))
		chain_button.tooltip_text = "Schedule the missing ingredients through their real factories and stores, then produce this item."
		chain_button.pressed.connect(_start_store_automatic_chain.bind(building, item_id, slot_index))
		detail_row.add_child(chain_button)

	# Directly available orders still start on the first product tap. This
	# explicit action appears only when the player requests a missing-input chain.


func _start_store_automatic_chain(building: Building, item_id: String, slot_index: int) -> void:
	if not is_instance_valid(building) or not is_instance_valid(building.production_component):
		return
	if not is_instance_valid(_production_building) or _production_building != building or not is_instance_valid(production_overlay):
		return
	var component: ProductionComponent = building.production_component
	if slot_index < 0 or slot_index >= component.get_slot_count() or not component.get_slot(slot_index).is_empty():
		status_label.text = "No free production slot remains. Collect a product or wait for the queue."
		open_production_panel(building)
		return
	if ProductionManager.request_automatic_chain(component, item_id, slot_index):
		status_label.text = "Full production chain queued for %s." % str(ProductionManager.get_item_definition(item_id).get("name", item_id))
	else:
		status_label.text = "Chain unavailable: a required recipe, supplier, ingredient or road connection is missing."
	open_production_panel(building)


func _find_first_available_production_slot(component: ProductionComponent) -> int:
	if not is_instance_valid(component):
		return -1
	# Resolve capacity at interaction time. A slot number captured when the
	# orbit was built can become stale after another order, collection or refresh.
	for index in range(component.get_slot_count()):
		if component.get_slot(index).is_empty():
			return index
	return -1


func _on_production_item_pressed(building: Building, item_id: String, _slot_hint: int, item_button: Button) -> void:
	# A card from a previous modal session must never enqueue work on a
	# different building after the player has switched factories/stores.
	if not is_instance_valid(_production_building) or _production_building != building or not is_instance_valid(production_overlay):
		return
	if is_instance_valid(item_button) and item_button.has_meta("touch_drag_consumed") and bool(item_button.get_meta("touch_drag_consumed")):
		item_button.set_meta("touch_drag_consumed", false)
		return
	if not is_instance_valid(building) or not is_instance_valid(building.production_component):
		return
	var component: ProductionComponent = building.production_component
	var slot_index := _find_first_available_production_slot(component)
	var payload := {"kind": "production_item", "item_id": item_id, "building_id": building.get_instance_id()}

	if not BuildManager.is_production_building_operational(building):
		_show_production_item_details(building, item_id, slot_index)
		_show_unlock_advisor(str(ProductionManager.get_item_definition(item_id).get("name", item_id)), "This production building is not connected to the active Gateway road network.", "Build or connect a road to the building, then try the order again.")
		return
	if slot_index >= 0 and _can_accept_production_drop(Vector2.ZERO, payload, building, slot_index):
		_accept_production_drop(Vector2.ZERO, payload, building, slot_index)
		return

	# Only blocked products open the explanatory details panel. Eligible
	# products returned above directly into the queue on this same tap.
	# Keep this path so missing BOM ingredients and quantities remain visible.
	_show_production_item_details(building, item_id, slot_index)
	if slot_index < 0:
		_show_unlock_advisor(str(ProductionManager.get_item_definition(item_id).get("name", item_id)), "All production queue slots are occupied.", "Collect a finished item or wait for an active order to finish.")
	elif component.is_factory:
		var raw_definition: Dictionary = ProductionManager.raw_materials.get(item_id, {})
		if not ProductionManager.get_factory_material_ids(str(component.factory_type)).has(item_id) or raw_definition.is_empty():
			_show_unlock_advisor(str(raw_definition.get("name", item_id)), "This material is not part of this factory's production catalog.", "Select a material supported by this factory.")
		elif int(raw_definition.get("level", 1)) > GameManager.level:
			_show_unlock_advisor(str(raw_definition.get("name", item_id)), "This material unlocks at Mayor Level %d. Your current level is %d." % [int(raw_definition.get("level", 1)), GameManager.level], "Earn XP to reach the material's unlock Level.")
		elif ProductionManager.get_factory_order_cost(item_id) <= 0:
			_show_unlock_advisor(str(raw_definition.get("name", item_id)), "A verified factory order price is not configured for this material.", "This is a factory catalog-data issue; do not spend resources until its price is verified.")
		elif EconomyManager.simoleons < ProductionManager.get_factory_order_cost(item_id):
			_show_unlock_advisor(str(raw_definition.get("name", item_id)), "This factory order costs §%s. Your current balance is §%s." % [_format_count(ProductionManager.get_factory_order_cost(item_id)), _format_count(EconomyManager.simoleons)], "Earn or collect more Simoleons, then try the order again.")
		else:
			_show_unlock_advisor(str(raw_definition.get("name", item_id)), "The factory rejected this order because an operational requirement is not satisfied.", "Check the factory's road access, free queue slot and current production state.")
	else:
		var recipe := ProductionManager.get_recipe(item_id)
		var lock_reason := ProductionManager.get_recipe_lock_reason(item_id, component.store_star_level)
		if recipe.is_empty() or str(recipe.get("store", "")) != str(component.shop_id):
			_show_unlock_advisor(str(ProductionManager.get_item_definition(item_id).get("name", item_id)), "This product does not have a verified recipe assigned to this store yet.", "This is a catalog-data issue. It cannot be fixed by spending resources or gaining Levels.")
		elif not lock_reason.is_empty():
			_show_unlock_advisor(str(ProductionManager.get_item_definition(item_id).get("name", item_id)), lock_reason, "Review the store-star requirement or catalog verification status shown above.")
		elif not ProductionManager.are_recipe_inputs_unlocked(recipe):
			_show_unlock_advisor(str(ProductionManager.get_item_definition(item_id).get("name", item_id)), "A required ingredient has not reached its own unlock Level yet.", "Open the ingredient in the catalog to see its Level requirement.")
		else:
			var missing := ProductionManager.get_missing_inputs_text(item_id)
			_show_unlock_advisor(str(ProductionManager.get_item_definition(item_id).get("name", item_id)), "Missing City Storage: " + missing if not missing.is_empty() else "The store rejected this order because an operational requirement is not satisfied.", "Collect or produce the missing ingredients, then place the order again.")


func _on_production_item_gui_input(event: InputEvent, building: Building, item_id: String, _slot_index: int, item_button: Button) -> void:
	# Accept the native mobile touch event directly. A real desktop mouse click
	# uses the same single handler, without converting phone touches into mouse
	# events or depending on BaseButton.pressed signal ordering.
	# Native touch is routed centrally in _input() using viewport-space
	# hit testing. Keep this GUI callback for desktop mouse only, avoiding a
	# second activation path for the same phone touch.
	if not (event is InputEventMouseButton and event.pressed and event.button_index == MOUSE_BUTTON_LEFT):
		return
	if not is_instance_valid(building) or building != _production_building:
		return
	if not is_instance_valid(item_button) or item_button.disabled:
		return
	if not is_instance_valid(building.production_component) or not is_instance_valid(production_overlay):
		return
	if _production_touch_drag_active:
		return
	# Resolve the first empty slot at event time, then pass through the same
	# operation/catalog gates used by ProductionComponent.start_factory().
	_on_production_item_pressed(building, item_id, -1, item_button)
	get_viewport().set_input_as_handled()


# Capture the pointer globally after a touch starts on a product tile. This is
# essential: once the finger leaves the hexagon, its GUI control no longer owns
# the pointer, but the drag must continue all the way to the bottom queue dock.
func _input(event: InputEvent) -> void:
	# City-name onboarding is hosted under the SceneTree root, outside
	# current_scene. Delegate native touch before the scene-only UI hit-test,
	# otherwise taps pass through to world-anchored citizen hints underneath.
	var tree_root := get_tree().root if get_tree() else null
	var account_modal := tree_root.get_node_or_null("CityNameOnboardingHost") if is_instance_valid(tree_root) else null
	if is_instance_valid(account_modal) and account_modal.has_method("handle_native_modal_touch"):
		if account_modal.call("handle_native_modal_touch", event):
			get_viewport().set_input_as_handled()
			return

	# While registration is modal, keep the HUD's native touch router as the only
	# game-level input path. Route touches inside the modal and block gameplay
	# handlers below; mouse and keyboard events continue to normal GUI dispatch.
	if _city_registration_modal_active:
		if event is InputEventScreenTouch or event is InputEventScreenDrag:
			_route_native_ui_touch(event)
			get_viewport().set_input_as_handled()
		return

	# Route passive Residential panel taps at the viewport level before nested
	# controls can swallow a native touch. Action buttons keep their own handlers.
	if not is_instance_valid(_residential_expanded_panel):
		var residential_pointer := Vector2.ZERO
		var residential_pressed := false
		if event is InputEventMouseButton:
			var mouse_event := event as InputEventMouseButton
			residential_pressed = mouse_event.button_index == MOUSE_BUTTON_LEFT and mouse_event.pressed
			residential_pointer = mouse_event.position
		elif event is InputEventScreenTouch:
			var touch_event := event as InputEventScreenTouch
			residential_pressed = touch_event.pressed
			residential_pointer = touch_event.position
		if residential_pressed:
			for detail_panel in [_residential_rewards_panel, _residential_service_panel]:
				if not is_instance_valid(detail_panel) or not detail_panel.is_visible_in_tree() or not detail_panel.get_global_rect().has_point(residential_pointer):
					continue
				if not _residential_detail_has_action_at(detail_panel, residential_pointer):
					_expand_residential_detail_panel(detail_panel)
					get_viewport().set_input_as_handled()
					return

	# Residential material cards need a dedicated native-touch path. The generic
	# UI router treats a gesture as a scroll/tap and consumes ScreenDrag before
	# Control.gui_input can receive it on mobile WebGL.
	if _residential_touch_drag_active:
		if event is InputEventScreenDrag and event.index == _residential_touch_drag_index:
			if not _residential_dragging and _residential_drag_start_position.distance_to(event.position) >= 14.0 * _ui_scale:
				_start_residential_drag_preview(_residential_touch_drag_card, _residential_touch_drag_item_id)
			if _residential_dragging:
				_residential_drag_pointer = event.position
				_update_residential_drag_preview(event.position)
			get_viewport().set_input_as_handled()
			return
		if event is InputEventScreenTouch and not event.pressed and event.index == _residential_touch_drag_index:
			var was_dragged := _residential_dragging
			if not event.canceled:
				if was_dragged:
					_complete_residential_material_drop(_residential_touch_drag_home, _residential_touch_drag_item_id, _residential_touch_drag_required_amount, event.position)
				else:
					_on_residential_material_card_pressed(_residential_touch_drag_home, _residential_touch_drag_item_id, _residential_touch_drag_required_amount)
			else:
				_clear_residential_drag_preview()
			_residential_touch_drag_active = false
			_residential_touch_drag_index = -1
			_residential_touch_drag_card = null
			_residential_touch_drag_home = null
			_residential_touch_drag_item_id = ""
			_residential_touch_drag_required_amount = 0
			_residential_drag_item_id = ""
			get_viewport().set_input_as_handled()
			return

	if event is InputEventScreenTouch and event.pressed and is_instance_valid(residential_overlay) and residential_overlay.is_visible_in_tree() and is_instance_valid(_residential_building):
		for card_variant in _residential_orbit_buttons:
			var card := card_variant as Button
			if not is_instance_valid(card) or card.disabled or not _native_ui_control_has_point(card, event.position):
				continue
			_residential_touch_drag_active = true
			_residential_touch_drag_index = event.index
			_residential_touch_drag_card = card
			_residential_touch_drag_home = _residential_building
			_residential_touch_drag_item_id = str(card.get_meta("residential_item_id", ""))
			_residential_touch_drag_required_amount = int(card.get_meta("residential_required_amount", 0))
			_residential_drag_item_id = _residential_touch_drag_item_id
			_residential_dragging = false
			_residential_drag_start_position = event.position
			_residential_drag_pointer = event.position
			get_viewport().set_input_as_handled()
			return

	# The redesigned factory grid is a screen-space UI, not a world-space orbit.
	# Resolve its native touch directly on touch-down so a tap starts the batch
	# immediately; do not wait for a drag/release gesture or the legacy orbit list.
	if event is InputEventScreenTouch and event.pressed and is_instance_valid(production_overlay) and production_overlay.is_visible_in_tree() and is_instance_valid(_production_building):
		var product_grid := production_overlay.find_child("FactoryProductsGrid", true, false) as GridContainer
		if not is_instance_valid(product_grid):
			product_grid = production_overlay.find_child("StoreProductsGrid", true, false) as GridContainer
		if is_instance_valid(product_grid):
			for child in product_grid.get_children():
				var button := child as Button
				if not is_instance_valid(button) or not button.is_visible_in_tree() or button.disabled or not _native_ui_control_has_point(button, event.position):
					continue
				var target_item_id := str(button.get_meta("production_item_id", ""))
				if target_item_id.is_empty() or int(button.get_meta("production_building_id", 0)) != _production_building.get_instance_id():
					continue
				_native_ui_touch_excluded[event.index] = true
				_on_production_item_pressed(_production_building, target_item_id, -1, button)
				get_viewport().set_input_as_handled()
				return

	# Production product cards keep their dedicated native-touch route so one
	# touch can never submit twice through both the item orbit and a generic UI path.
	if event is InputEventScreenTouch and event.pressed:
		if is_instance_valid(production_overlay) and production_overlay.is_visible_in_tree() and is_instance_valid(_production_building):
			for button in _production_orbit_buttons:
				if not is_instance_valid(button):
					continue
				var rect := button.get_global_rect()
				if not button.is_visible_in_tree() or button.disabled or not rect.has_point(event.position):
					continue
				var target_building := _production_building
				var target_item_id := str(button.get_meta("production_item_id", ""))
				if not target_item_id.is_empty() and int(button.get_meta("production_building_id", 0)) == target_building.get_instance_id():
					_production_touch_drag_active = true
					_production_touch_dragged = false
					_production_touch_drag_index = event.index
					_production_touch_drag_origin = event.position
					_production_touch_drag_item_id = target_item_id
					_production_touch_drag_building = target_building
					_production_touch_drag_source_button = button
					button.set_meta("touch_drag_consumed", false)
					_native_ui_touch_excluded[event.index] = true
					get_viewport().set_input_as_handled()
					return

	if _production_touch_drag_active:
		if event is InputEventScreenDrag and event.index == _production_touch_drag_index:
			if not _production_touch_dragged and _production_touch_drag_origin.distance_to(event.position) >= 12.0 * _ui_scale:
				_production_touch_dragged = true
				if is_instance_valid(_production_touch_drag_building):
					_create_production_touch_drag_ghost(_production_touch_drag_building, _production_touch_drag_item_id)
			if _production_touch_dragged:
				_update_production_touch_drag_ghost(event.position)
				get_viewport().set_input_as_handled()
				return
		elif event is InputEventScreenTouch and not event.pressed and event.index == _production_touch_drag_index:
			var was_dragged := _production_touch_dragged
			if event.canceled:
				_clear_production_touch_drag(true)
				get_viewport().set_input_as_handled()
				return
			if was_dragged:
				_finish_production_touch_drag(event.position)
				if is_instance_valid(_production_touch_drag_source_button):
					_production_touch_drag_source_button.set_meta("touch_drag_consumed", true)
				get_viewport().set_input_as_handled()
			else:
				var tapped_building := _production_touch_drag_building
				var tapped_item_id := _production_touch_drag_item_id
				var tapped_button := _production_touch_drag_source_button
				if is_instance_valid(tapped_building) and is_instance_valid(tapped_button):
					_on_production_item_pressed(tapped_building, tapped_item_id, -1, tapped_button)
					if is_instance_valid(tapped_button):
						tapped_button.set_meta("touch_drag_consumed", true)
				_clear_production_touch_drag(true)
			return

	if _route_native_ui_touch(event):
		get_viewport().set_input_as_handled()

func _route_native_ui_touch(event: InputEvent) -> bool:
	if event is InputEventScreenTouch:
		var touch_index: int = event.index
		if event.pressed:
			if _native_ui_touch_excluded.has(touch_index):
				return true
			var modal_root: Node = find_child("ChangeCityNameDialog", true, false) if _city_registration_modal_active else null
			var target := _find_native_ui_touch_target(event.position, modal_root)
			if not is_instance_valid(target):
				return false
			_native_ui_touch_targets[touch_index] = target
			_native_ui_touch_origins[touch_index] = event.position
			_native_ui_touch_last_positions[touch_index] = event.position
			_native_ui_touch_scrolls[touch_index] = target as ScrollContainer if target is ScrollContainer else _find_native_ui_scroll_ancestor(target)
			_native_ui_touch_dragged[touch_index] = false
			if target is LineEdit:
				var line_edit := target as LineEdit
				line_edit.focus_mode = Control.FOCUS_ALL
				line_edit.grab_focus()
				line_edit.select_all()
				if line_edit.name == "CityNameInput":
					_request_city_registration_keyboard(line_edit)
			return true
		if _native_ui_touch_excluded.has(touch_index):
			_native_ui_touch_excluded.erase(touch_index)
			return true
		if not _native_ui_touch_targets.has(touch_index):
			return false
		var target := _native_ui_touch_targets[touch_index] as Control
		var dragged := bool(_native_ui_touch_dragged.get(touch_index, false))
		if should_activate_native_ui_touch(event, dragged) and is_instance_valid(target) and target.is_visible_in_tree() and _native_ui_control_has_point(target, event.position):
			NativeUITouchRouter.activate_target(target, event.position, dragged)
		_clear_native_ui_touch(touch_index)
		return true

	if event is InputEventScreenDrag:
		var drag_index: int = event.index
		if not _native_ui_touch_targets.has(drag_index):
			return false
		var origin: Vector2 = _native_ui_touch_origins.get(drag_index, event.position)
		var last_position: Vector2 = _native_ui_touch_last_positions.get(drag_index, event.position)
		if not bool(_native_ui_touch_dragged.get(drag_index, false)) and origin.distance_to(event.position) >= NATIVE_UI_TOUCH_DRAG_THRESHOLD * _ui_scale:
			_native_ui_touch_dragged[drag_index] = true
		if bool(_native_ui_touch_dragged.get(drag_index, false)):
			var scroll := _native_ui_touch_scrolls.get(drag_index) as ScrollContainer
			if is_instance_valid(scroll):
				_scroll_native_ui_container(scroll, last_position - event.position)
		_native_ui_touch_last_positions[drag_index] = event.position
		return true
	return false

# ScreenTouch positions arrive in viewport coordinates. Convert them through
# the Control's complete canvas transform before testing local bounds; comparing
# them directly with get_global_rect() can miss real HUD targets after WebGL
# stretch/aspect scaling on mobile landscape.
func _native_ui_control_has_point(control: Control, viewport_position: Vector2) -> bool:
	if not is_instance_valid(control) or not control.is_visible_in_tree():
		return false
	var local_position := control.get_global_transform_with_canvas().affine_inverse() * viewport_position
	return Rect2(Vector2.ZERO, control.size).has_point(local_position)

func _find_native_ui_touch_target(screen_position: Vector2, search_root: Node = null) -> Control:
	var scene := search_root if is_instance_valid(search_root) else get_tree().current_scene
	if scene == null:
		return null
	var controls := scene.find_children("*", "Control", true, false)
	for index in range(controls.size() - 1, -1, -1):
		var control := controls[index] as Control
		if not is_instance_valid(control) or not control.is_visible_in_tree() or not _native_ui_control_has_point(control, screen_position):
			continue
		var ancestor: Node = control
		while ancestor != null:
			# TabBar is not a BaseButton. Without a dedicated native-touch
			# activation path, mobile taps are consumed here but never select a tab.
			if ancestor is TabBar or ancestor is BaseButton or ancestor is LineEdit or ancestor is ScrollContainer:
				return ancestor as Control
			ancestor = ancestor.get_parent()
		if control.mouse_filter == Control.MOUSE_FILTER_IGNORE:
			continue
		if control.mouse_filter == Control.MOUSE_FILTER_STOP:
			return control
	return null

func _find_native_ui_scroll_ancestor(control: Control) -> ScrollContainer:
	var ancestor := control.get_parent()
	while ancestor != null:
		if ancestor is ScrollContainer:
			return ancestor as ScrollContainer
		ancestor = ancestor.get_parent()
	return null

func _scroll_native_ui_container(scroll: ScrollContainer, delta: Vector2) -> void:
	var horizontal := scroll.get_h_scroll_bar()
	if horizontal.max_value > horizontal.page:
		horizontal.value = clampf(horizontal.value + delta.x, horizontal.min_value, maxf(horizontal.min_value, horizontal.max_value - horizontal.page))
	var vertical := scroll.get_v_scroll_bar()
	if vertical.max_value > vertical.page:
		vertical.value = clampf(vertical.value + delta.y, vertical.min_value, maxf(vertical.min_value, vertical.max_value - vertical.page))

func _clear_native_ui_touch(touch_index: int) -> void:
	_native_ui_touch_targets.erase(touch_index)
	_native_ui_touch_origins.erase(touch_index)
	_native_ui_touch_last_positions.erase(touch_index)
	_native_ui_touch_scrolls.erase(touch_index)
	_native_ui_touch_dragged.erase(touch_index)

func _notification(what: int) -> void:
	if what != NOTIFICATION_APPLICATION_FOCUS_OUT:
		return
	_native_ui_touch_targets.clear()
	_native_ui_touch_origins.clear()
	_native_ui_touch_last_positions.clear()
	_native_ui_touch_scrolls.clear()
	_native_ui_touch_dragged.clear()
	_native_ui_touch_excluded.clear()
	_clear_production_touch_drag(true)
	_touch_selected_production_item = ""
	_touch_selected_production_building_id = 0

func has_active_native_ui_touch() -> bool:
	# Any UI-owned finger reserves the complete physical touch session.
	# This prevents another finger on the city from leaking into gameplay.
	return not _native_ui_touch_targets.is_empty() or not _native_ui_touch_excluded.is_empty() or _production_touch_drag_active

func _create_production_touch_drag_ghost(building: Building, item_id: String) -> void:
	if not is_instance_valid(production_overlay):
		return
	if is_instance_valid(_production_touch_drag_ghost):
		_production_touch_drag_ghost.queue_free()
	var ghost := PanelContainer.new()
	ghost.name = "ProductionTouchDragGhost"
	ghost.mouse_filter = Control.MOUSE_FILTER_IGNORE
	ghost.z_index = 120
	ghost.custom_minimum_size = Vector2(76, 76) * _ui_scale
	ghost.add_theme_stylebox_override("panel", _toolbar_style(Color("#EAF5FA"), Color("#E7BC43")))
	var content := VBoxContainer.new()
	content.mouse_filter = Control.MOUSE_FILTER_IGNORE
	content.alignment = BoxContainer.ALIGNMENT_CENTER
	ghost.add_child(content)
	var icon := Icons.make_item_icon("raw" if building.production_component.is_factory else "crafted", item_id, Vector2(42, 42) * _ui_scale)
	icon.mouse_filter = Control.MOUSE_FILTER_IGNORE
	content.add_child(icon)
	var name_label := Label.new()
	name_label.text = str(ProductionManager.get_item_definition(item_id).get("name", item_id.capitalize()))
	name_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	name_label.add_theme_font_size_override("font_size", _popup_font_size(9))
	name_label.add_theme_color_override("font_color", Color("#263F4B"))
	content.add_child(name_label)
	production_overlay.add_child(ghost)
	_production_touch_drag_ghost = ghost


func _update_production_touch_drag_ghost(screen_position: Vector2) -> void:
	if is_instance_valid(_production_touch_drag_ghost):
		_production_touch_drag_ghost.position = screen_position - _production_touch_drag_ghost.custom_minimum_size * 0.5
	if not is_instance_valid(production_panel):
		return
	var component: ProductionComponent = _production_building.production_component if is_instance_valid(_production_building) else null
	if not is_instance_valid(component):
		return
	var empty_state := production_panel.find_child("ProductionOrdersEmptyState", true, false) as PanelContainer
	if is_instance_valid(empty_state) and component.get_slot(0).is_empty():
		var empty_local_position: Vector2 = empty_state.get_global_transform_with_canvas().affine_inverse() * screen_position
		var empty_hovered := Rect2(Vector2.ZERO, empty_state.size).has_point(empty_local_position)
		if empty_hovered:
			empty_state.add_theme_stylebox_override("panel", _toolbar_style(Color("#245D70"), Color("#F3C94E")))
		else:
			empty_state.add_theme_stylebox_override("panel", _toolbar_style(Color("#EAF4F8"), Color("#9CC9DA")))
	for slot_index in range(component.get_slot_count()):
		var slot_card := production_panel.find_child("QueueSlot%d" % slot_index, true, false) as PanelContainer
		if not is_instance_valid(slot_card):
			continue
		var slot_local_position: Vector2 = slot_card.get_global_transform_with_canvas().affine_inverse() * screen_position
		var hovered := Rect2(Vector2.ZERO, slot_card.size).has_point(slot_local_position)
		var slot_available := component.get_slot(slot_index).is_empty()
		if hovered and slot_available:
			slot_card.add_theme_stylebox_override("panel", _toolbar_style(Color("#245D70"), Color("#F3C94E")))
		else:
			var slot_data: Dictionary = component.get_slot(slot_index)
			var refreshed_style := StyleBoxFlat.new()
			refreshed_style.bg_color = Color("#CDEEFF") if not slot_data.is_empty() else Color(0.025, 0.12, 0.19, 0.72)
			refreshed_style.border_color = Color("#7DD2F5") if not slot_data.is_empty() else Color("#E7F7FF")
			refreshed_style.set_border_width_all(3)
			refreshed_style.set_corner_radius_all(22)
			slot_card.add_theme_stylebox_override("panel", refreshed_style)


func _finish_production_touch_drag(screen_position: Vector2) -> void:
	var building := _production_touch_drag_building
	if not is_instance_valid(building) or not is_instance_valid(building.production_component):
		return
	var component: ProductionComponent = building.production_component
	var payload := {"kind": "production_item", "item_id": _production_touch_drag_item_id, "building_id": building.get_instance_id()}
	# Touch dragging must be able to land on the selected building itself,
	# not only on the queue cards. Test the projected building footprint using
	# the exact same polygon used by native drag-and-drop hit testing.
	# The projected target is a sibling of the compact queue panel under
	# ProductionOverlay, not a descendant of ProductionPanel.
	if is_instance_valid(production_overlay):
		var building_target := production_overlay.find_child("ProductionBuildingDropTarget", true, false) as ProductionBuildingDropTarget
		if is_instance_valid(building_target):
			# InputEventScreenTouch.position is in viewport coordinates. Convert
			# through the full canvas transform and use the actual footprint
			# polygon as the single source of truth (the axis-aligned rect is only
			# a broad-phase bound and can disagree under CanvasLayer transforms).
			var target_local_position: Vector2 = building_target.get_global_transform_with_canvas().affine_inverse() * screen_position
			if building_target._has_point(target_local_position):
				if _can_accept_building_drop(Vector2.ZERO, payload, building):
					_accept_building_drop(Vector2.ZERO, payload, building)
				else:
					status_label.text = "Cannot start this order: check missing ingredients, unlocks and free queue slots."
				return
	var empty_state := production_panel.find_child("ProductionOrdersEmptyState", true, false) as Control if is_instance_valid(production_panel) else null
	if is_instance_valid(empty_state) and component.get_slot(0).is_empty():
		var empty_local_position: Vector2 = empty_state.get_global_transform_with_canvas().affine_inverse() * screen_position
		if Rect2(Vector2.ZERO, empty_state.size).has_point(empty_local_position):
			if _can_accept_production_drop(Vector2.ZERO, payload, building, 0):
				_accept_production_drop(Vector2.ZERO, payload, building, 0)
			elif is_instance_valid(status_label):
				status_label.text = "This product cannot be started yet. Check its ingredients and unlocks."
			return
	for slot_index in range(component.get_slot_count()):
		var slot_card: Control = null
		if is_instance_valid(production_panel):
			slot_card = production_panel.find_child("QueueSlot%d" % slot_index, true, false) as Control
		if is_instance_valid(slot_card):
			var slot_local_position: Vector2 = slot_card.get_global_transform_with_canvas().affine_inverse() * screen_position
			var inside_slot := Rect2(Vector2.ZERO, slot_card.size).has_point(slot_local_position)
			if not inside_slot:
				continue
			if _can_accept_production_drop(Vector2.ZERO, payload, building, slot_index):
				_accept_production_drop(Vector2.ZERO, payload, building, slot_index)
			elif is_instance_valid(status_label):
				status_label.text = "This queue slot cannot accept that product. Choose an empty unlocked slot."
			return
	if is_instance_valid(status_label):
		status_label.text = "Tap a product to place the order. No empty queue slot is needed."


static func should_activate_native_ui_touch(event: InputEvent, dragged: bool) -> bool:
	return event is InputEventScreenTouch and not event.pressed and not event.canceled and not dragged

func _clear_production_touch_drag(clear_selection: bool = true) -> void:
	_production_touch_drag_active = false
	_production_touch_dragged = false
	_production_touch_drag_index = -1
	_production_touch_drag_item_id = ""
	_production_touch_drag_building = null
	_production_touch_drag_source_button = null
	if clear_selection:
		_touch_selected_production_item = ""
		_touch_selected_production_building_id = 0
	if is_instance_valid(_production_touch_drag_ghost):
		_production_touch_drag_ghost.queue_free()
	_production_touch_drag_ghost = null


func _on_production_building_gui_input(event: InputEvent, building: Building) -> void:
	var activated := false
	if event is InputEventScreenTouch and not event.pressed and not event.canceled:
		activated = true
	elif event is InputEventMouseButton and event.button_index == MOUSE_BUTTON_LEFT and not event.pressed:
		activated = true
	if not activated or _touch_selected_production_item.is_empty():
		return
	if not is_instance_valid(building) or building.get_instance_id() != _touch_selected_production_building_id:
		return
	var payload := {"kind": "production_item", "item_id": _touch_selected_production_item, "building_id": building.get_instance_id()}
	if _can_accept_building_drop(Vector2.ZERO, payload, building):
		_accept_building_drop(Vector2.ZERO, payload, building)
		_touch_selected_production_item = ""
		_touch_selected_production_building_id = 0
		get_viewport().set_input_as_handled()


func _can_accept_building_drop(_at_position: Vector2, data: Variant, building: Building) -> bool:
	if not (data is Dictionary) or str(data.get("kind", "")) != "production_item":
		return false
	if not is_instance_valid(building) or not is_instance_valid(building.production_component):
		return false
	if int(data.get("building_id", 0)) != building.get_instance_id():
		return false
	var component: ProductionComponent = building.production_component
	for slot_index in range(component.get_slot_count()):
		if component.get_slot(slot_index).is_empty():
			return _can_accept_production_drop(Vector2.ZERO, data, building, slot_index)
	return false


func _accept_building_drop(_at_position: Vector2, data: Variant, building: Building) -> void:
	if not _can_accept_building_drop(Vector2.ZERO, data, building):
		return
	var component: ProductionComponent = building.production_component
	for slot_index in range(component.get_slot_count()):
		if component.get_slot(slot_index).is_empty():
			_accept_production_drop(Vector2.ZERO, data, building, slot_index)
			return


func _on_production_slot_gui_input(event: InputEvent, building: Building, slot_index: int) -> void:
	var activated := false
	if event is InputEventScreenTouch and not event.pressed:
		activated = true
	elif event is InputEventMouseButton and event.button_index == MOUSE_BUTTON_LEFT and not event.pressed:
		activated = true
	if not activated or _touch_selected_production_item.is_empty():
		return
	if not is_instance_valid(building) or building.get_instance_id() != _touch_selected_production_building_id:
		return
	var payload := {"kind": "production_item", "item_id": _touch_selected_production_item, "building_id": building.get_instance_id()}
	if _can_accept_production_drop(Vector2.ZERO, payload, building, slot_index):
		_accept_production_drop(Vector2.ZERO, payload, building, slot_index)
		_touch_selected_production_item = ""
		_touch_selected_production_building_id = 0
		get_viewport().set_input_as_handled()


func _get_production_drag_data(_at_position: Vector2, building: Building, item_id: String, item_button: Button) -> Variant:
	if not is_instance_valid(building) or not is_instance_valid(building.production_component):
		return null
	var component: ProductionComponent = building.production_component
	var data: Dictionary = ProductionManager.raw_materials.get(item_id, ProductionManager.get_store_item_definition(str(component.shop_id), item_id))
	var lock_reason := ProductionManager.get_recipe_lock_reason(item_id, component.store_star_level) if not component.is_factory else ("Unlocks at Level %d" % int(data.get("level", 1)) if int(data.get("level", 1)) > GameManager.level else "")
	if not lock_reason.is_empty():
		return null
	if not component.is_factory:
		var recipe := ProductionManager.get_recipe(item_id)
		if recipe.is_empty() or not StorageManager.has_items(recipe.get("inputs", {})):
			return null
	# Native desktop drag can also emit Button.pressed on release; suppress the
	# click so a successful queue drop never opens the detail capsule afterward.
	if is_instance_valid(item_button):
		item_button.set_meta("touch_drag_consumed", true)
	return {"kind": "production_item", "item_id": item_id, "building_id": building.get_instance_id()}


func _can_accept_production_drop(_at_position: Vector2, data: Variant, building: Building, slot_index: int) -> bool:
	if not (data is Dictionary) or str(data.get("kind", "")) != "production_item":
		return false
	if not is_instance_valid(building) or not is_instance_valid(building.production_component):
		return false
	if int(data.get("building_id", 0)) != building.get_instance_id():
		return false
	# Keep the UI acceptance gate identical to the production component's
	# operational requirement; otherwise a product looks valid but is rejected
	# only after the click reaches start_factory/start_craft.
	if not BuildManager.is_production_building_operational(building):
		return false
	var component: ProductionComponent = building.production_component
	if slot_index < 0 or slot_index >= component.get_slot_count() or not component.get_slot(slot_index).is_empty():
		return false
	var item_id := str(data.get("item_id", ""))
	if component.is_factory:
		if not ProductionManager.get_factory_material_ids(str(component.factory_type)).has(item_id) or not ProductionManager.raw_materials.has(item_id):
			return false
		return int(ProductionManager.raw_materials[item_id].get("level", 1)) <= GameManager.level and EconomyManager.simoleons >= ProductionManager.get_factory_order_cost(item_id)
	var recipe: Dictionary = ProductionManager.get_recipe(item_id)
	if recipe.is_empty() or str(recipe.get("store", "")) != str(component.shop_id):
		return false
	if not ProductionManager.get_recipe_lock_reason(item_id, component.store_star_level).is_empty() or not ProductionManager.are_recipe_inputs_unlocked(recipe):
		return false
	# A manual order is accepted only when every ingredient is physically in
	# City Storage. Missing ingredients are never silently auto-produced.
	return StorageManager.has_items(recipe.get("inputs", {}))


func _accept_production_drop(_at_position: Vector2, data: Variant, building: Building, slot_index: int) -> void:
	if not _can_accept_production_drop(Vector2.ZERO, data, building, slot_index):
		return
	var component: ProductionComponent = building.production_component
	var item_id := str(data.get("item_id", ""))
	var started := false
	if component.is_factory:
		started = component.start_factory(item_id, slot_index)
	else:
		# No hidden dependency-chain start: the player must first manufacture
		# or collect each required input into City Storage.
		started = component.start_craft(item_id, slot_index)
	if started:
		status_label.text = "Production order accepted: %s." % str(ProductionManager.get_item_definition(item_id).get("name", item_id))
	else:
		status_label.text = "Order not accepted. Check materials, supplier chain, building operation and slot availability."
	open_production_panel(building)


func _count_empty_production_slots(component: ProductionComponent) -> int:
	var empty_count := 0
	for index in range(component.get_slot_count()):
		if component.get_slot(index).is_empty():
			empty_count += 1
	return empty_count

func _format_clock_duration(seconds: int) -> String:
	var safe_seconds := maxi(0, seconds)
	var hours := int(safe_seconds / 3600)
	var minutes := int((safe_seconds % 3600) / 60)
	var remainder := safe_seconds % 60
	return "%02d:%02d:%02d" % [hours, minutes, remainder] if hours > 0 else "%02d:%02d" % [minutes, remainder]

func _format_duration(seconds: int) -> String:
	return _format_clock_duration(seconds)

func _clear_production_timer_tracking() -> void:
	_production_timer_labels.clear()
	_production_progress_bars.clear()
	_production_building = null
	_production_tick_accum = 0.0

func _update_production_timers() -> void:
	if not is_instance_valid(production_panel) or not is_instance_valid(_production_building):
		return
	var component = _production_building.production_component
	if not is_instance_valid(component):
		return
	component.refresh_slots()
	var now := int(Time.get_unix_time_from_system())
	var need_rebuild := false
	# A queued commercial order may become the active job after the previous
	# order completes. Detect that transition even though waiting cards have no
	# timer label yet, then rebuild the card with its live countdown.
	for slot_index in range(component.get_slot_count()):
		var slot_state: Dictionary = component.get_slot(slot_index)
		if slot_state.is_empty():
			continue
		var should_show_timer: bool = not bool(slot_state.get("ready", false)) and (component.is_factory or int(slot_state.get("finish_unix", 0)) > 0)
		var existing_timer := production_panel.find_child("TimerSlot%d" % slot_index, true, false)
		if should_show_timer != is_instance_valid(existing_timer):
			need_rebuild = true
			break
	if need_rebuild:
		open_production_panel(_production_building)
		return
	for label in _production_timer_labels:
		if not is_instance_valid(label):
			continue
		var slot_index := int(label.get_meta("slot_index", -1))
		if slot_index < 0:
			continue
		var slot: Dictionary = component.get_slot(slot_index)
		if slot.is_empty() or bool(slot.get("ready", false)):
			need_rebuild = true
			break
		var item_id := str(slot.get("item_id", ""))
		var remaining := maxi(0, int(slot.get("finish_unix", 0)) - now)
		label.text = _format_clock_duration(remaining)
		for progress in _production_progress_bars:
			if is_instance_valid(progress) and int(progress.get_meta("slot_index", -1)) == slot_index:
				var total_seconds := maxf(1.0, _production_building.production_component.get_item_production_time(item_id))
				progress.value = clampf(1.0 - float(remaining) / total_seconds, 0.0, 1.0)
		if remaining <= 0:
			need_rebuild = true
	if need_rebuild:
		open_production_panel(_production_building)



func _focus_camera_on_building(building: Building) -> void:
	if not is_instance_valid(building) or not building.is_inside_tree():
		return
	var scene := get_tree().current_scene
	var camera_rig = scene.get_node_or_null("CameraRig") if is_instance_valid(scene) else null
	if is_instance_valid(camera_rig) and camera_rig.has_method("focus_on"):
		camera_rig.call("focus_on", building.global_position, 18.0)

func _restore_camera_focus() -> void:
	var scene := get_tree().current_scene
	var camera_rig = scene.get_node_or_null("CameraRig") if is_instance_valid(scene) else null
	if is_instance_valid(camera_rig) and camera_rig.has_method("restore_focus"):
		camera_rig.call("restore_focus")

func _close_production_panel() -> void:
	_restore_camera_focus()
	_clear_production_timer_tracking()
	_touch_selected_production_item = ""
	_touch_selected_production_building_id = 0
	_production_orbit_buttons.clear()
	if is_instance_valid(_production_world_orbit):
		_production_world_orbit.queue_free()
	_production_world_orbit = null
	if is_instance_valid(production_overlay):
		production_overlay.queue_free()
	production_overlay = null
	production_panel = null


func _production_product_tile_style(fill: Color, border: Color) -> StyleBoxFlat:
	var style := StyleBoxFlat.new()
	style.bg_color = fill
	style.border_color = border
	style.set_border_width_all(2)
	style.set_corner_radius_all(14)
	style.shadow_color = Color(0.02, 0.07, 0.11, 0.38)
	style.shadow_size = 8
	style.shadow_offset = Vector2(0, 3)
	style.content_margin_left = 5
	style.content_margin_right = 5
	style.content_margin_top = 4
	style.content_margin_bottom = 4
	return style


func _create_production_orbit_hex(index: int, world_position: Vector3) -> Node3D:
	return _create_world_hex_platform(_production_world_orbit, "ProductionHex_%d" % index, world_position)


func _create_world_hex_platform(parent: Node3D, node_name: String, world_position: Vector3) -> Node3D:
	var root := Node3D.new()
	root.name = node_name
	# A detached Node3D has no global transform. Keep a local fallback until it is parented.
	root.position = world_position
	if not is_instance_valid(parent):
		return root
	# 3D material platforms are presentation-only. Godot 4.3's headless dummy
	# renderer cannot allocate MeshInstance3D mesh RIDs; keep the logical orbit
	# anchors for UI projection/tests, but do not create renderer-backed nodes.
	if DisplayServer.get_name() == "headless":
		parent.add_child(root)
		return root
	var rim_mesh := CylinderMesh.new()
	rim_mesh.top_radius = 1.55
	rim_mesh.bottom_radius = 1.55
	rim_mesh.height = 0.42
	rim_mesh.radial_segments = 6
	var rim_material := StandardMaterial3D.new()
	rim_material.albedo_color = Color("#AFC6D4")
	rim_material.metallic = 0.32
	rim_material.roughness = 0.28
	var rim := MeshInstance3D.new()
	rim.name = "HexDepthAndRim"
	rim.mesh = rim_mesh
	rim.material_override = rim_material
	root.add_child(rim)
	var face_mesh := CylinderMesh.new()
	face_mesh.top_radius = 1.40
	face_mesh.bottom_radius = 1.40
	face_mesh.height = 0.30
	face_mesh.radial_segments = 6
	var face_material := StandardMaterial3D.new()
	face_material.albedo_color = Color("#F7FBFF")
	face_material.roughness = 0.24
	face_material.metallic = 0.08
	face_material.emission_enabled = true
	face_material.emission = Color(0.72, 0.84, 0.92, 1.0)
	face_material.emission_energy_multiplier = 0.10
	var face := MeshInstance3D.new()
	face.name = "WhiteHexFace"
	face.mesh = face_mesh
	face.material_override = face_material
	face.position.y = 0.21
	root.add_child(face)
	parent.add_child(root)
	root.global_position = world_position
	return root

func _update_production_orbit_projection() -> void:
	if _production_orbit_buttons.is_empty():
		return
	var camera := get_viewport().get_camera_3d()
	if not is_instance_valid(camera):
		return
	var viewport_size := get_viewport().get_visible_rect().size
	var dock_top := viewport_size.y * 0.58
	if is_instance_valid(production_panel) and production_panel.size.y > 0.0:
		dock_top = minf(dock_top, production_panel.get_global_rect().position.y - 8.0)
	var first_button := _production_orbit_buttons[0] as Control
	var button_size := first_button.size if is_instance_valid(first_button) else Vector2(100.0, 112.0)
	var gap := 8.0
	var columns := mini(_production_orbit_buttons.size(), maxi(1, int(floor((viewport_size.x - 16.0 + gap) / (button_size.x + gap)))))
	var rows := int(ceil(float(_production_orbit_buttons.size()) / float(columns)))
	var row_y := clampf(viewport_size.y * 0.18, 70.0, maxf(70.0, dock_top - button_size.y - float(rows - 1) * (button_size.y + gap)))
	var total_row_width := float(columns) * button_size.x + float(columns - 1) * gap
	var start_x := maxf(8.0, (viewport_size.x - total_row_width) * 0.5)
	for index in range(_production_orbit_buttons.size()):
		var button := _production_orbit_buttons[index]
		if not is_instance_valid(button):
			continue
		var world_position: Vector3 = button.get_meta("orbit_world_position", Vector3.ZERO)
		var projected := camera.unproject_position(world_position + Vector3(0.0, 0.24, 0.0))
		var behind := camera.is_position_behind(world_position)
		var col := index % columns
		var row_index := int(index / columns)
		var fallback_position := Vector2(start_x + float(col) * (button_size.x + gap), row_y + float(row_index) * (button_size.y + gap))
		var projected_rect := Rect2(projected - button_size * 0.5, button_size)
		var safe_rect := Rect2(Vector2(4.0, 66.0), Vector2(viewport_size.x - 8.0, maxf(0.0, dock_top - 70.0)))
		button.position = fallback_position if behind or not safe_rect.encloses(projected_rect) else projected - button_size * 0.5
		button.visible = true


func _update_residential_orbit_projection() -> void:
	if is_instance_valid(_residential_expanded_panel):
		return
	if not is_instance_valid(_residential_building):
		return
	var camera := get_viewport().get_camera_3d()
	if not is_instance_valid(camera):
		return
	var viewport_size := get_viewport().get_visible_rect().size
	var home_world := _residential_building.global_position + Vector3.UP * 0.9
	var home_screen := camera.unproject_position(home_world)
	if camera.is_position_behind(home_world):
		if is_instance_valid(_residential_spotlight):
			_residential_spotlight.visible = false
		return
	if is_instance_valid(_residential_spotlight):
		_residential_spotlight.visible = true
		# Keep the focus layer visible while its ellipse is positioned around the
		# complete house + materials + floating-card composition below.
	var first_button: Control = _residential_orbit_buttons[0] as Control if not _residential_orbit_buttons.is_empty() else null
	var button_size := Vector2(124.0, 128.0) * _ui_scale
	if is_instance_valid(first_button):
		button_size = first_button.size
	var count := _residential_orbit_buttons.size()
	var viewport_safe_edge := maxf(18.0, 24.0 * _ui_scale)
	var panel_width := minf(maxf(178.0 * _ui_scale, _residential_rewards_panel.size.x if is_instance_valid(_residential_rewards_panel) else 178.0 * _ui_scale), maxf(1.0, viewport_size.x - viewport_safe_edge * 2.0))
	var panel_gap := 18.0 * _ui_scale
	var safe_edge := viewport_safe_edge
	var right_panel_x := clampf(viewport_size.x - panel_width - safe_edge, safe_edge, maxf(safe_edge, viewport_size.x - panel_width - safe_edge))
	var left_panel_x := safe_edge
	var right_clearance := right_panel_x - home_screen.x - button_size.x * 0.5 - panel_gap
	var left_clearance := home_screen.x - (left_panel_x + panel_width) - button_size.x * 0.5 - panel_gap
	var panel_on_right := right_clearance >= 0.0 or right_clearance >= left_clearance
	var reward_x := right_panel_x if panel_on_right else left_panel_x
	var available_orbit_radius := right_clearance if panel_on_right else left_clearance
	var radius_x := minf(minf(120.0 * _ui_scale, viewport_size.x * 0.18), maxf(0.0, available_orbit_radius))
	for index in range(count):
		var button := _residential_orbit_buttons[index] as Control
		if not is_instance_valid(button):
			continue
		var t := 0.0 if count <= 1 else (float(index) / float(count - 1) - 0.5) * 2.0
		var base := home_screen + Vector2(t * radius_x, -154.0 * _ui_scale - (1.0 - absf(t)) * 14.0 * _ui_scale) - button_size * 0.5
		base.x = clampf(base.x, 6.0, viewport_size.x - button_size.x - 6.0)
		base.y = clampf(base.y, maxf(52.0, _residential_title_panel.size.y + _residential_navigation_container.get_combined_minimum_size().y + 24.0 * _ui_scale), viewport_size.y - button_size.y - 8.0)
		button.set_meta("orbit_base_position", base)
		button.position = base
		button.visible = not bool(button.get_meta("residential_material_delivered", false))
	var material_top := viewport_size.y
	for material_button_variant in _residential_orbit_buttons:
		var material_button := material_button_variant as Control
		if is_instance_valid(material_button):
			material_top = minf(material_top, material_button.position.y)
	if count <= 0:
		material_top = maxf(52.0, _residential_title_panel.size.y + _residential_navigation_container.get_combined_minimum_size().y + 24.0 * _ui_scale)
	var navigation_size := _residential_navigation_container.get_combined_minimum_size()
	var navigation_y := material_top - navigation_size.y - 8.0 * _ui_scale
	if is_instance_valid(_residential_title_panel):
		var title_size := _residential_title_panel.size
		_residential_title_panel.position = Vector2(
			clampf(home_screen.x - title_size.x * 0.5, 8.0, viewport_size.x - title_size.x - 8.0),
			clampf(navigation_y - title_size.y - 8.0 * _ui_scale, 8.0, viewport_size.y - title_size.y - 8.0) + float(_residential_title_panel.get_meta("entrance_offset_y", 0.0))
		)
		_residential_title_panel.pivot_offset = title_size * 0.5
		_residential_title_panel.scale = Vector2.ONE * (1.0 + 0.012 * sin(_residential_carousel_elapsed * 1.7))
	if is_instance_valid(_residential_navigation_container):
		_residential_navigation_container.size = navigation_size
		_residential_navigation_container.position = Vector2(
			clampf(home_screen.x - navigation_size.x * 0.5, 8.0, viewport_size.x - navigation_size.x - 8.0),
			clampf(navigation_y, 8.0, viewport_size.y - navigation_size.y - 8.0)
		)
	var rewards_height := _residential_rewards_panel.size.y if is_instance_valid(_residential_rewards_panel) else 96.0 * _ui_scale
	var services_height := _residential_service_panel.size.y if is_instance_valid(_residential_service_panel) else 80.0 * _ui_scale
	var panel_stack_gap := 14.0 * _ui_scale
	var stack_height := rewards_height + services_height + panel_stack_gap
	var vertical_safe_margin := maxf(16.0, 22.0 * _ui_scale)
	var reward_y := clampf(home_screen.y - stack_height * 0.5, vertical_safe_margin, maxf(vertical_safe_margin, viewport_size.y - stack_height - vertical_safe_margin))
	if is_instance_valid(_residential_spotlight) and _residential_spotlight.material is ShaderMaterial:
		var spotlight_material := _residential_spotlight.material as ShaderMaterial
		var focus_center := Vector2((home_screen.x + reward_x + panel_width * 0.5) * 0.5, (home_screen.y + reward_y + stack_height * 0.5) * 0.5)
		spotlight_material.set_shader_parameter("focus_position", focus_center / viewport_size)
		spotlight_material.set_shader_parameter("focus_radius", Vector2(0.34, 0.46))
		spotlight_material.set_shader_parameter("softness", 0.28)
	if is_instance_valid(_residential_rewards_panel):
		_residential_rewards_panel.position = Vector2(reward_x, reward_y + float(_residential_rewards_panel.get_meta("entrance_offset_y", 0.0)))
		_residential_rewards_panel.pivot_offset = _residential_rewards_panel.size * 0.5
		_residential_rewards_panel.scale = Vector2.ONE
	if is_instance_valid(_residential_service_panel):
		var service_y := reward_y + rewards_height + panel_stack_gap
		_residential_service_panel.position = Vector2(reward_x, service_y + float(_residential_service_panel.get_meta("entrance_offset_y", 0.0)))
		_residential_service_panel.pivot_offset = _residential_service_panel.size * 0.5
		_residential_service_panel.scale = Vector2.ONE
	_update_residential_drop_feedback(_residential_drag_pointer if _residential_dragging else Vector2(-10000, -10000))


func _residential_detail_has_action_at(node: Node, pointer_position: Vector2) -> bool:
	if node is BaseButton:
		var action_button := node as Control
		return action_button.is_visible_in_tree() and action_button.get_global_rect().has_point(pointer_position)
	for child in node.get_children():
		if _residential_detail_has_action_at(child, pointer_position):
			return true
	return false


func _connect_residential_detail_clicks(root: Control) -> void:
	if not is_instance_valid(root):
		return
	_connect_residential_detail_clicks_recursive(root, root)


func _connect_residential_detail_clicks_recursive(node: Node, panel: Control) -> void:
	# Preserve all actionable controls; passive content bubbles touch/mouse input
	# to the panel so blank labels and nested visual containers remain tappable.
	if node is BaseButton:
		return
	if node is Control:
		var control := node as Control
		if control == panel:
			control.mouse_filter = Control.MOUSE_FILTER_STOP
		else:
			control.mouse_filter = Control.MOUSE_FILTER_PASS
		var callback := _on_residential_detail_panel_input.bind(panel)
		if not control.gui_input.is_connected(callback):
			control.gui_input.connect(callback)
	for child in node.get_children():
		_connect_residential_detail_clicks_recursive(child, panel)


func _on_residential_detail_panel_input(event: InputEvent, panel: Control) -> void:
	var activate := false
	if event is InputEventMouseButton:
		var mouse_event := event as InputEventMouseButton
		activate = mouse_event.button_index == MOUSE_BUTTON_LEFT and mouse_event.pressed
	elif event is InputEventScreenTouch:
		var touch_event := event as InputEventScreenTouch
		activate = touch_event.pressed
	if activate:
		_expand_residential_detail_panel(panel)
		get_viewport().set_input_as_handled()


func _expand_residential_detail_panel(panel: Control) -> void:
	if not is_instance_valid(panel) or is_instance_valid(_residential_expanded_panel):
		return
	if panel != _residential_rewards_panel and panel != _residential_service_panel:
		return
	var parent := panel.get_parent() as Control
	if not is_instance_valid(parent):
		return
	_residential_expanded_panel = panel
	_residential_expanded_parent = parent
	_residential_expanded_index = panel.get_index()
	_residential_expanded_position = panel.position
	_residential_expanded_global_position = panel.global_position
	_residential_expanded_size = panel.size
	_residential_expanded_scale = panel.scale
	_residential_expanded_pivot_offset = panel.pivot_offset
	_residential_expanded_z_index = panel.z_index
	_residential_expanded_z_as_relative = panel.z_as_relative
	_residential_expanded_mouse_filter = panel.mouse_filter
	var viewport_size := get_viewport().get_visible_rect().size
	var modal := Control.new()
	modal.name = "ResidentialDetailModal"
	modal.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	modal.z_index = 80
	modal.mouse_filter = Control.MOUSE_FILTER_STOP
	residential_overlay.add_child(modal)
	_residential_detail_modal = modal
	var backdrop := ColorRect.new()
	backdrop.name = "ResidentialDetailBackdrop"
	backdrop.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	backdrop.color = Color(0.008, 0.018, 0.03, 0.0)
	backdrop.mouse_filter = Control.MOUSE_FILTER_STOP
	modal.add_child(backdrop)
	var close_button := Button.new()
	close_button.name = "ResidentialDetailClose"
	close_button.z_as_relative = false
	close_button.z_index = 4096
	close_button.mouse_filter = Control.MOUSE_FILTER_STOP
	close_button.text = "×  CLOSE"
	close_button.custom_minimum_size = Vector2(112, 48)
	close_button.add_theme_font_size_override("font_size", 18)
	close_button.add_theme_color_override("font_color", Color.WHITE)
	close_button.add_theme_stylebox_override("normal", _toolbar_style(Color("#B83E4A"), Color("#FFD8DC")))
	close_button.add_theme_stylebox_override("hover", _toolbar_style(Color("#D65360"), Color.WHITE))
	close_button.pressed.connect(_collapse_residential_detail_panel)
	close_button.gui_input.connect(_on_residential_detail_close_input)
	close_button.set_anchors_preset(Control.PRESET_TOP_RIGHT)
	close_button.offset_left = -128
	close_button.offset_top = 12
	close_button.offset_right = -12
	close_button.offset_bottom = 60
	modal.add_child(close_button)
	if parent is Container:
		var placeholder := Control.new()
		placeholder.name = "ResidentialDetailPlaceholder"
		placeholder.mouse_filter = Control.MOUSE_FILTER_IGNORE
		placeholder.custom_minimum_size = panel.custom_minimum_size
		placeholder.size_flags_horizontal = panel.size_flags_horizontal
		placeholder.size_flags_vertical = panel.size_flags_vertical
		placeholder.size_flags_stretch_ratio = panel.size_flags_stretch_ratio
		placeholder.size = panel.size
		parent.add_child(placeholder)
		parent.move_child(placeholder, _residential_expanded_index)
		_residential_expanded_placeholder = placeholder
	parent.remove_child(panel)
	modal.add_child(panel)
	modal.move_child(close_button, modal.get_child_count() - 1)
	panel.set_anchors_and_offsets_preset(Control.PRESET_TOP_LEFT)
	panel.position = modal.get_global_transform_with_canvas().affine_inverse() * _residential_expanded_global_position
	panel.size = _residential_expanded_size
	panel.scale = _residential_expanded_scale
	panel.z_index = 2
	panel.pivot_offset = panel.size * 0.5
	panel.mouse_filter = Control.MOUSE_FILTER_STOP
	var max_width := viewport_size.x * 0.84
	var max_height := viewport_size.y * 0.78
	var factor := minf(2.35, minf(max_width / maxf(panel.size.x, 1.0), max_height / maxf(panel.size.y, 1.0)))
	var target_scale := _residential_expanded_scale * factor
	# The panel pivots around its center, so center its unscaled layout rect.
	var target_position := (viewport_size - panel.size) * 0.5
	# Keep the dim layer reliable even when the scene is running under a paused or test-controlled tree.
	# The panel itself carries the focus animation; the backdrop is immediately readable.
	backdrop.color = Color(0.008, 0.018, 0.03, 0.68)
	_residential_detail_tween = create_tween().set_parallel(true)
	_residential_detail_tween.tween_property(panel, "position", target_position, 0.34).set_trans(Tween.TRANS_CUBIC).set_ease(Tween.EASE_OUT)
	_residential_detail_tween.tween_property(panel, "scale", target_scale, 0.34).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)


func _on_residential_detail_close_input(event: InputEvent) -> void:
	if event is InputEventScreenTouch and (event as InputEventScreenTouch).pressed:
		_collapse_residential_detail_panel()
		get_viewport().set_input_as_handled()


func _collapse_residential_detail_panel() -> void:
	if not is_instance_valid(_residential_expanded_panel) or not is_instance_valid(_residential_detail_modal):
		return
	if is_instance_valid(_residential_detail_tween):
		_residential_detail_tween.kill()
	var panel := _residential_expanded_panel
	var modal := _residential_detail_modal
	var backdrop := modal.get_node_or_null("ResidentialDetailBackdrop") as ColorRect
	var target_global_position: Vector2 = _residential_expanded_parent.get_global_transform_with_canvas() * _residential_expanded_position if is_instance_valid(_residential_expanded_parent) else _residential_expanded_global_position
	var target_position: Vector2 = modal.get_global_transform_with_canvas().affine_inverse() * target_global_position
	var target_scale := _residential_expanded_scale
	_residential_detail_tween = create_tween().set_parallel(true)
	_residential_detail_tween.tween_property(panel, "position", target_position, 0.28).set_trans(Tween.TRANS_CUBIC).set_ease(Tween.EASE_IN)
	_residential_detail_tween.tween_property(panel, "scale", target_scale, 0.28).set_trans(Tween.TRANS_CUBIC).set_ease(Tween.EASE_IN)
	if is_instance_valid(backdrop):
		_residential_detail_tween.tween_property(backdrop, "color:a", 0.0, 0.22)
	_residential_detail_tween.chain().tween_callback(_restore_residential_detail_panel)


func _restore_residential_detail_panel() -> void:
	if is_instance_valid(_residential_expanded_panel) and is_instance_valid(_residential_expanded_parent):
		var panel := _residential_expanded_panel
		var modal := _residential_detail_modal
		if is_instance_valid(modal):
			modal.remove_child(panel)
		if is_instance_valid(_residential_expanded_placeholder):
			var placeholder_parent := _residential_expanded_placeholder.get_parent()
			if is_instance_valid(placeholder_parent):
				placeholder_parent.remove_child(_residential_expanded_placeholder)
			_residential_expanded_placeholder.queue_free()
			_residential_expanded_placeholder = null
		_residential_expanded_parent.add_child(panel)
		_residential_expanded_parent.move_child(panel, clampi(_residential_expanded_index, 0, _residential_expanded_parent.get_child_count() - 1))
		if _residential_expanded_parent is Container:
			(_residential_expanded_parent as Container).queue_sort()
		else:
			panel.position = _residential_expanded_position
		panel.size = _residential_expanded_size
		panel.scale = _residential_expanded_scale
		panel.pivot_offset = _residential_expanded_pivot_offset
		panel.z_index = _residential_expanded_z_index
		panel.z_as_relative = _residential_expanded_z_as_relative
		panel.mouse_filter = _residential_expanded_mouse_filter
	if is_instance_valid(_residential_detail_modal):
		_residential_detail_modal.queue_free()
	_residential_expanded_panel = null
	_residential_expanded_parent = null
	_residential_expanded_index = -1
	_residential_detail_modal = null
	_residential_detail_tween = null


func _ensure_residential_drop_highlight() -> void:
	if is_instance_valid(_residential_drop_highlight) or not is_instance_valid(residential_overlay):
		return
	_residential_drop_highlight = Node2D.new()
	_residential_drop_highlight.name = "ResidentialDropHighlight"
	_residential_drop_highlight.z_index = 24
	_residential_drop_highlight.visible = false
	residential_overlay.add_child(_residential_drop_highlight)
	_residential_drop_ring = Line2D.new()
	_residential_drop_ring.name = "ResidentialDropRing"
	var ring_points := PackedVector2Array()
	for point_index in range(33):
		var angle := TAU * float(point_index) / 32.0
		ring_points.append(Vector2(cos(angle), sin(angle)) * 52.0 * _ui_scale)
	_residential_drop_ring.points = ring_points
	_residential_drop_ring.width = 5.0 * _ui_scale
	_residential_drop_ring.default_color = Color(0.35, 0.95, 0.73, 0.95)
	_residential_drop_ring.antialiased = true
	_residential_drop_highlight.add_child(_residential_drop_ring)


func _update_residential_drop_feedback(pointer: Vector2) -> void:
	if not is_instance_valid(_residential_drop_highlight) or not is_instance_valid(_residential_building):
		return
	var camera := get_viewport().get_camera_3d()
	if not is_instance_valid(camera):
		_residential_drop_highlight.visible = false
		return
	var home_world := _residential_building.global_position + Vector3.UP * 0.9
	if camera.is_position_behind(home_world):
		_residential_drop_highlight.visible = false
		return
	var home_screen := camera.unproject_position(home_world)
	var valid_target := _residential_dragging and pointer.distance_to(home_screen) <= 150.0 * _ui_scale
	_residential_drop_highlight.position = home_screen
	_residential_drop_highlight.visible = valid_target
	if valid_target:
		var pulse := 1.0 + 0.08 * sin(_residential_carousel_elapsed * 5.0)
		_residential_drop_highlight.scale = Vector2.ONE * pulse


func _on_residential_material_pressed(home: Building, item_id: String) -> void:
	if not is_instance_valid(home) or item_id.is_empty():
		return
	var item_definition := ProductionManager.get_item_definition(item_id)
	if item_definition.is_empty():
		status_label.text = "This upgrade item has no verified supplier record."
		return
	var suppliers: Array = CityDemandManager.get_suppliers_for_item(item_id)
	var supplier_name := str(item_definition.get("name", item_id.capitalize()))
	var constructing_supplier: Building = null
	var missing_supplier_type := ""

	# Supplier identity comes from the canonical product/factory catalog. Only
	# completed buildings registered in BuildManager.buildings count as placed.
	for supplier in suppliers:
		var supplier_status := str(supplier.get("status", ""))
		var supplier_id := str(supplier.get("building_id", ""))
		if supplier_status == "not_built":
			if missing_supplier_type.is_empty():
				missing_supplier_type = str(supplier.get("building_type", ""))
			continue
		if supplier_status == "constructing":
			for candidate_value in BuildManager.buildings.values():
				var candidate := candidate_value as Building
				if is_instance_valid(candidate) and str(candidate.building_id) == supplier_id:
					constructing_supplier = candidate
					break
			continue
		if supplier_status not in ["available", "catalog_only"] or supplier_id.is_empty():
			continue
		for candidate_value in BuildManager.buildings.values():
			var candidate := candidate_value as Building
			if not is_instance_valid(candidate) or str(candidate.building_id) != supplier_id or candidate.status != "completed":
				continue
			if not is_instance_valid(candidate.production_component):
				continue
			var component: ProductionComponent = candidate.production_component
			var supplies_item := false
			if ProductionManager.raw_materials.has(item_id):
				supplies_item = component.is_factory and ProductionManager.get_factory_material_ids(str(component.factory_type)).has(item_id)
			else:
				var expected_shop_id := str(ProductionManager.get_recipe(item_id).get("store", "")) if not ProductionManager.get_recipe(item_id).is_empty() else ProductionManager.get_catalog_supplier_id(item_id)
				supplies_item = not component.is_factory and str(component.shop_id) == expected_shop_id and ProductionManager.get_store_catalog_ids(expected_shop_id).has(item_id)
			if not supplies_item:
				continue

			_procurement_home = home
			_procurement_supplier_building_id = supplier_id
			_procurement_item_id = item_id
			_close_residential_panel()
			open_production_panel(candidate)
			if not is_instance_valid(production_panel) or _production_building != candidate:
				status_label.text = "The selected supplier could not open its production panel."
				return
			var slot_index := _find_first_available_production_slot(component)
			# Selection is informational only: do not silently enqueue a factory
			# batch or a store order. The player chooses the order in the supplier UI.
			_show_production_item_details(candidate, item_id, slot_index)
			_highlight_production_item_card(item_id)
			status_label.text = "Selected %s. Review the highlighted product and place the order when ready." % supplier_name
			return

	if is_instance_valid(constructing_supplier):
		_focus_camera_on_building(constructing_supplier)
		var constructing_name := str(constructing_supplier.definition.get("name", "Supplier"))
		status_label.text = "%s is already placed but still under construction. Complete it before ordering %s." % [constructing_name, supplier_name]
		return

	if not missing_supplier_type.is_empty():
		_guide_to_missing_supplier(missing_supplier_type, item_id)
		return

	status_label.text = "No completed, placed supplier for %s was found. Check its catalog mapping before ordering." % supplier_name

func _guide_to_missing_supplier(building_type: String, item_id: String) -> void:
	if not BuildManager.building_types.has(building_type):
		status_label.text = "No buildable supplier is mapped to %s." % item_id
		return
	var definition: Dictionary = BuildManager.building_types[building_type]
	var category := str(definition.get("category", ""))
	if category not in ["industrial", "commercial"]:
		status_label.text = "The mapped supplier %s is not in the industrial or commercial build catalog." % str(definition.get("name", building_type))
		return

	_procurement_home = null
	_procurement_supplier_building_id = ""
	_procurement_target_type_id = building_type
	_procurement_item_id = item_id
	_close_residential_panel()
	_close_production_panel()
	_close_storage_panel()
	_close_city_needs_panel()
	_set_tool_modes_off()
	BuildManager.cancel_placement()
	active_category = category
	active_service_group = ""
	active_specialization_group = ""
	submenu_level = 1
	_set_active_category_visuals(category)
	_show_submenu(category)
	if is_instance_valid(submenu_scroll):
		submenu_scroll.show()
	if is_instance_valid(bottom_actions):
		bottom_actions.show()
	status_label.text = "Build %s to produce %s. The required building is highlighted in the catalog." % [
		str(definition.get("name", building_type)),
		str(ProductionManager.get_item_definition(item_id).get("name", item_id))
	]
	call_deferred("_pulse_procurement_catalog_target", building_type)


func _pulse_procurement_catalog_target(building_type: String) -> void:
	if building_type != _procurement_target_type_id or not is_instance_valid(submenu):
		return
	var target := submenu.get_node_or_null(building_type) as Button
	if not is_instance_valid(target):
		status_label.text = "The required supplier %s is not visible in the current build catalog." % building_type
		return
	var artwork := target.find_child("SubmenuArtwork", true, false) as Control
	if not is_instance_valid(artwork):
		return
	artwork.pivot_offset = artwork.size * 0.5
	artwork.scale = Vector2.ONE
	artwork.modulate = Color("#FFE17A")
	target.tooltip_text = "REQUIRED SUPPLIER — build this to obtain %s" % str(ProductionManager.get_item_definition(_procurement_item_id).get("name", _procurement_item_id))
	var pulse := create_tween().set_loops(5).set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_IN_OUT)
	pulse.tween_property(artwork, "scale", Vector2.ONE * 1.24, 0.34)
	pulse.tween_property(artwork, "scale", Vector2.ONE, 0.34)
	pulse.finished.connect(func():
		if is_instance_valid(artwork):
			artwork.scale = Vector2.ONE
			artwork.modulate = Color.WHITE
	)


func _add_procurement_return_button() -> void:
	if not is_instance_valid(_procurement_home) or not is_instance_valid(production_panel) or not is_instance_valid(_production_building):
		return
	if str(_production_building.building_id) != _procurement_supplier_building_id:
		return
	var header := production_panel.find_child("FactoryProductionHeader", true, false)
	if not is_instance_valid(header):
		header = production_panel.find_child("StoreProductionHeader", true, false)
	if not is_instance_valid(header):
		return
	var header_row := header.find_child("ProductionHeaderRow", true, false) as HBoxContainer
	if not is_instance_valid(header_row):
		return
	if is_instance_valid(header_row.find_child("ProcurementReturnToHome", false, false)):
		return
	var back := Button.new()
	back.name = "ProcurementReturnToHome"
	back.text = "HOME"
	back.tooltip_text = "Return to the residential upgrade requirements"
	back.custom_minimum_size = Vector2(76, 40) * _ui_scale
	back.add_theme_font_size_override("font_size", _popup_font_size(12))
	back.add_theme_color_override("font_color", Color("#17394D"))
	back.add_theme_stylebox_override("normal", _toolbar_style(Color("#EAF3F7"), Color("#B8D5E4")))
	back.pressed.connect(_return_to_residential_upgrade)
	header_row.add_child(back)


func _return_to_residential_upgrade() -> void:
	var home := _procurement_home
	_procurement_home = null
	_procurement_supplier_building_id = ""
	_procurement_item_id = ""
	if is_instance_valid(home):
		_close_production_panel()
		open_residential_panel(home)
	else:
		_close_production_panel()

func _highlight_production_item_card(item_id: String) -> void:
	if not is_instance_valid(production_overlay):
		return
	var grid := production_overlay.find_child("FactoryProductsGrid", true, false) as GridContainer
	if not is_instance_valid(grid):
		grid = production_overlay.find_child("StoreProductsGrid", true, false) as GridContainer
	if not is_instance_valid(grid):
		return
	for child in grid.get_children():
		var card := child as Button
		if not is_instance_valid(card) or str(card.get_meta("production_item_id", "")) != item_id:
			continue
		var scroll := grid.get_parent() as ScrollContainer
		if is_instance_valid(scroll):
			scroll.ensure_control_visible(card)
		var highlight := _toolbar_style(Color("#FFF5CF"), Color("#E3A72F"))
		card.add_theme_stylebox_override("normal", highlight)
		card.add_theme_stylebox_override("hover", _toolbar_style(Color("#FFE9A6"), Color("#C98717")))
		card.add_theme_stylebox_override("pressed", _toolbar_style(Color("#FFE3A0"), Color("#B87912")))
		card.add_theme_stylebox_override("disabled", highlight)
		card.set_meta("residential_supplier_highlight", true)
		card.tooltip_text = "Required for the selected home upgrade. Tap to order when ready."
		card.pivot_offset = card.size * 0.5
		var pulse := card.create_tween().set_loops(4)
		pulse.tween_property(card, "scale", Vector2(1.075, 1.075), 0.24).set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_OUT)
		pulse.tween_property(card, "scale", Vector2.ONE, 0.24).set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_IN_OUT)
		return


func _highlight_catalog_supplier_choice(type_id: String) -> void:
	if not is_instance_valid(submenu):
		return
	for child in submenu.get_children():
		var button := child as Button
		if not is_instance_valid(button) or button.name != type_id:
			continue
		var icon := button.find_child("SubmenuArtwork", true, false) as Control
		button.add_theme_stylebox_override("normal", _toolbar_style(Color("#FFF5CF"), Color("#D9A22D")))
		button.add_theme_stylebox_override("hover", _toolbar_style(Color("#FFE9A6"), Color("#C98717")))
		button.add_theme_stylebox_override("pressed", _toolbar_style(Color("#FFE3A0"), Color("#B87912")))
		button.set_meta("residential_supplier_highlight", true)
		if is_instance_valid(icon):
			icon.pivot_offset = icon.size * 0.5
			var pulse := icon.create_tween().set_loops(5)
			pulse.tween_property(icon, "scale", Vector2(1.13, 1.13), 0.28).set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_OUT)
			pulse.tween_property(icon, "scale", Vector2.ONE, 0.28).set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_IN_OUT)
		return

func _on_city_needs_pressed() -> void:
	BuildManager.cancel_placement()
	_close_production_panel()
	_close_storage_panel()
	_close_residential_panel()
	open_city_needs_panel()

func _on_city_needs_changed(_snapshot: Dictionary) -> void:
	if is_instance_valid(city_needs_overlay):
		var previous_scroll := 0
		var previous_scroll_node = city_needs_overlay.find_child("CityNeedsScroll", true, false)
		if is_instance_valid(previous_scroll_node):
			previous_scroll = previous_scroll_node.scroll_vertical
		open_city_needs_panel()
		var refreshed_scroll_node = city_needs_overlay.find_child("CityNeedsScroll", true, false)
		if is_instance_valid(refreshed_scroll_node):
			refreshed_scroll_node.scroll_vertical = previous_scroll

func _city_panel_style() -> StyleBoxFlat:
	# Shared premium strategy-game window frame: warm ivory surface, deep blue
	# outer rim, gold accent and generous content inset for touch-first play.
	var style := StyleBoxFlat.new()
	style.bg_color = Color("#F7FAFC")
	style.border_color = Color("#D7B45A")
	style.set_border_width_all(3)
	style.set_corner_radius_all(24)
	style.shadow_color = Color(0.005, 0.025, 0.055, 0.58)
	style.shadow_size = 22
	style.shadow_offset = Vector2(0, 8)
	style.content_margin_left = 26
	style.content_margin_right = 26
	style.content_margin_top = 22
	style.content_margin_bottom = 22
	return style

func _city_panel_heading(parent: VBoxContainer, title_text: String, close_callback: Callable) -> void:
	var heading := HBoxContainer.new()
	heading.add_theme_constant_override("separation", 16)
	parent.add_child(heading)
	var title := Label.new()
	title.text = title_text
	title.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	title.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	title.add_theme_font_size_override("font_size", _popup_font_size(30))
	title.add_theme_color_override("font_color", Color("#17364A"))
	heading.add_child(title)
	var close := Button.new()
	close.name = "WindowCloseButton"
	close.text = "×"
	close.custom_minimum_size = Vector2(46, 46) * _ui_scale
	close.add_theme_font_size_override("font_size", _popup_font_size(38))
	close.add_theme_color_override("font_color", Color("#17364A"))
	close.add_theme_stylebox_override("normal", _toolbar_style(Color("#E8F0F5"), Color("#B6C9D6")))
	close.pressed.connect(close_callback)
	heading.add_child(close)

func open_city_needs_panel() -> void:
	_close_production_panel()
	_close_storage_panel()
	_close_residential_panel()
	if is_instance_valid(city_needs_overlay):
		city_needs_overlay.queue_free()
	city_needs_overlay = Control.new()
	city_needs_overlay.name = "CityNeedsOverlay"
	city_needs_overlay.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	city_needs_overlay.z_index = 120
	city_needs_overlay.mouse_filter = Control.MOUSE_FILTER_STOP
	add_child(city_needs_overlay)
	var shade := ColorRect.new()
	shade.name = "CityNeedsBackdrop"
	shade.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	shade.color = Color(0.015, 0.025, 0.035, 0.62)
	shade.mouse_filter = Control.MOUSE_FILTER_STOP
	city_needs_overlay.add_child(shade)
	var viewport_size := get_viewport().get_visible_rect().size
	var panel_width := minf(1080.0 * _ui_scale, viewport_size.x * 0.96)
	var panel_height := minf(830.0 * _ui_scale, viewport_size.y * 0.94)
	var panel := PanelContainer.new()
	panel.name = "CityNeedsPanel"
	panel.anchor_left = 0.5
	panel.anchor_right = 0.5
	panel.anchor_top = 0.5
	panel.anchor_bottom = 0.5
	panel.offset_left = -panel_width * 0.5
	panel.offset_right = panel_width * 0.5
	panel.offset_top = -panel_height * 0.5
	panel.offset_bottom = panel_height * 0.5
	panel.add_theme_stylebox_override("panel", _city_panel_style())
	panel.mouse_filter = Control.MOUSE_FILTER_STOP
	city_needs_overlay.add_child(panel)
	var layout := VBoxContainer.new()
	layout.name = "CityNeedsLayout"
	layout.add_theme_constant_override("separation", 8)
	panel.add_child(layout)
	_city_panel_heading(layout, "CITY NEEDS  ·  PRODUCTION OVERVIEW", _close_city_needs_panel)
	var snapshot: Dictionary = CityDemandManager.get_city_snapshot()
	var summary: Dictionary = snapshot.get("summary", {})
	var storage: Dictionary = snapshot.get("storage", {})
	var city: Dictionary = snapshot.get("city", {})
	var summary_label := Label.new()
	summary_label.name = "CityNeedsSummary"
	summary_label.text = "LEVEL %d   ·   XP %d/%d   ·   POPULATION %s   ·   HAPPINESS %d%%   ·   STORAGE %d/%d   ·   HOMES READY %d/%d   ·   UPGRADING %d   ·   WAITING %d   ·   ACTIVE ORDERS %d   ·   READY ORDERS %d" % [
		int(city.get("level", 1)), int(city.get("experience", 0)), int(city.get("xp_needed", 0)), _format_count(int(city.get("population", 0))), roundi(float(city.get("happiness", 0.0))),
		int(storage.get("used", 0)), int(storage.get("capacity", 0)),
		int(summary.get("ready_homes", 0)), int(summary.get("homes", 0)), int(summary.get("upgrading_homes", 0)),
		int(summary.get("waiting_homes", 0)), int(summary.get("active_orders", 0)), int(summary.get("ready_orders", 0))
	]
	summary_label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	summary_label.custom_minimum_size.y = 28 * _ui_scale
	summary_label.add_theme_font_size_override("font_size", _popup_font_size(15))
	summary_label.add_theme_color_override("font_color", Color("#31566B"))
	layout.add_child(summary_label)
	var tabs := HBoxContainer.new()
	tabs.name = "CityNeedsResourceSummary"
	tabs.add_theme_constant_override("separation", 8)
	layout.add_child(tabs)
	for metric in [
		["SIMOLEONS", str(int(snapshot.get("economy", {}).get("simoleons", 0)))],
		["SIMCASH", str(int(snapshot.get("economy", {}).get("sim_cash", 0)))],
		["GOLDEN KEYS", str(int(snapshot.get("economy", {}).get("keys", 0)))],
		["FREE STORAGE", str(int(storage.get("free", 0)))]
	]:
		var badge := PanelContainer.new()
		badge.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		badge.add_theme_stylebox_override("panel", _toolbar_style(Color("#E4F1F8"), Color("#C4DFED")))
		tabs.add_child(badge)
		var metric_label := Label.new()
		metric_label.text = str(metric[0]) + "\n" + str(metric[1])
		metric_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		metric_label.add_theme_font_size_override("font_size", _popup_font_size(15))
		metric_label.add_theme_color_override("font_color", Color("#1C4358"))
		badge.add_child(metric_label)
	var scroll := ScrollContainer.new()
	scroll.name = "CityNeedsScroll"
	scroll.size_flags_vertical = Control.SIZE_EXPAND_FILL
	scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	scroll.vertical_scroll_mode = ScrollContainer.SCROLL_MODE_AUTO
	layout.add_child(scroll)
	var content := VBoxContainer.new()
	content.add_theme_constant_override("separation", 8)
	content.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	scroll.add_child(content)
	var inventory_title := Label.new()
	inventory_title.text = "CITY STORAGE INVENTORY  ·  %d ITEM TYPES" % snapshot.get("inventory", []).size()
	inventory_title.add_theme_font_size_override("font_size", _popup_font_size(17))
	inventory_title.add_theme_color_override("font_color", Color("#17364A"))
	content.add_child(inventory_title)
	var inventory_grid := GridContainer.new()
	inventory_grid.name = "CityStorageInventory"
	inventory_grid.columns = 5
	inventory_grid.add_theme_constant_override("h_separation", 6)
	inventory_grid.add_theme_constant_override("v_separation", 6)
	content.add_child(inventory_grid)
	if snapshot.get("inventory", []).is_empty():
		var empty_inventory := Label.new()
		empty_inventory.text = "City Storage is currently empty."
		empty_inventory.add_theme_font_size_override("font_size", _popup_font_size(14))
		empty_inventory.add_theme_color_override("font_color", Color("#617A88"))
		inventory_grid.add_child(empty_inventory)
	for inventory_item in snapshot.get("inventory", []):
		var inventory_card := PanelContainer.new()
		inventory_card.add_theme_stylebox_override("panel", _toolbar_style(Color("#F5FAFC"), Color("#D9E8EF")))
		inventory_grid.add_child(inventory_card)
		var inventory_layout := VBoxContainer.new()
		inventory_layout.add_theme_constant_override("separation", 1)
		inventory_card.add_child(inventory_layout)
		var inventory_id := str(inventory_item.get("item_id", ""))
		var inventory_category := "raw" if ProductionManager.raw_materials.has(inventory_id) else "crafted"
		var inventory_icon := Icons.make_item_icon(inventory_category, inventory_id, Vector2(34, 34) * _ui_scale)
		inventory_icon.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
		inventory_layout.add_child(inventory_icon)
		var inventory_name := Label.new()
		inventory_name.text = str(inventory_item.get("name", inventory_id))
		inventory_name.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		inventory_name.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		inventory_name.add_theme_font_size_override("font_size", _popup_font_size(8))
		inventory_name.add_theme_color_override("font_color", Color("#24485B"))
		inventory_layout.add_child(inventory_name)
		var inventory_count := Label.new()
		inventory_count.text = "× %d" % int(inventory_item.get("count", 0))
		inventory_count.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		inventory_count.add_theme_font_size_override("font_size", _popup_font_size(14))
		inventory_count.add_theme_color_override("font_color", Color("#34734D"))
		inventory_layout.add_child(inventory_count)
	var items_title := Label.new()
	items_title.text = "CITY-WIDE MATERIAL SHORTAGES"
	items_title.add_theme_font_size_override("font_size", _popup_font_size(17))
	items_title.add_theme_color_override("font_color", Color("#17364A"))
	content.add_child(items_title)
	if snapshot.get("items", []).is_empty():
		var empty_needs := Label.new()
		empty_needs.text = "No active residential upgrade requirements. Build and complete a home to create the first city demand plan."
		empty_needs.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		empty_needs.add_theme_color_override("font_color", Color("#617A88"))
		content.add_child(empty_needs)
	for item in snapshot.get("items", []):
		var row := PanelContainer.new()
		row.name = "CityNeed_" + str(item.get("item_id", "unknown"))
		row.add_theme_stylebox_override("panel", _toolbar_style(Color("#FFFFFF"), Color("#D6E7F0")))
		content.add_child(row)
		var row_layout := HBoxContainer.new()
		row_layout.add_theme_constant_override("separation", 8)
		row.add_child(row_layout)
		var item_id := str(item.get("item_id", ""))
		var category := "raw" if ProductionManager.raw_materials.has(item_id) else "crafted"
		row_layout.add_child(Icons.make_item_icon(category, item_id, Vector2(44, 44) * _ui_scale))
		var text_stack := VBoxContainer.new()
		text_stack.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		text_stack.add_theme_constant_override("separation", 1)
		row_layout.add_child(text_stack)
		var item_title := Label.new()
		item_title.text = str(item.get("name", item_id))
		item_title.add_theme_font_size_override("font_size", _popup_font_size(17))
		item_title.add_theme_color_override("font_color", Color("#18394D"))
		text_stack.add_child(item_title)
		var counts := Label.new()
		counts.text = "Stored %d   ·   Required %d   ·   Producing %d   ·   Ready %d   ·   Deficit %d   ·   Next ready %s" % [
			int(item.get("stored", 0)), int(item.get("required", 0)), int(item.get("producing", 0)),
			int(item.get("ready", 0)), int(item.get("deficit", 0)), (_city_needs_duration(int(item.get("eta_seconds", -1))) if int(item.get("eta_seconds", -1)) >= 0 else "—")
		]
		counts.add_theme_font_size_override("font_size", _popup_font_size(14))
		counts.add_theme_color_override("font_color", Color("#A13F35") if int(item.get("deficit", 0)) > 0 else Color("#34734D"))
		text_stack.add_child(counts)
		var supplier_list: Array = item.get("suppliers", [])
		var supplier_status := str(supplier_list[0].get("status", "")) if not supplier_list.is_empty() else "missing"
		var supplier_name := str(supplier_list[0].get("name", "Available")) if not supplier_list.is_empty() else "No registered supplier"
		if supplier_status == "constructing":
			supplier_name += " · UNDER CONSTRUCTION"
		elif supplier_status == "catalog_only":
			supplier_name += " · RECIPE PENDING"
		var supplier_text := Label.new()
		supplier_text.text = "SUPPLIER  " + supplier_name
		supplier_text.add_theme_font_size_override("font_size", _popup_font_size(13))
		supplier_text.add_theme_color_override("font_color", Color("#607989"))
		text_stack.add_child(supplier_text)
		var action := Button.new()
		action.custom_minimum_size = Vector2(112, 38) * _ui_scale
		if int(item.get("deficit", 0)) > 0:
			action.text = "BUILD" if supplier_status == "not_built" else ("BUILDING" if supplier_status == "constructing" else ("VIEW" if supplier_status == "catalog_only" else "PRODUCE"))
		else:
			action.text = "COLLECT" if int(item.get("ready", 0)) > 0 else "COVERED"
		action.disabled = int(item.get("deficit", 0)) <= 0 and int(item.get("ready", 0)) <= 0
		action.add_theme_stylebox_override("normal", _toolbar_style(Color("#E9BF45"), Color("#F8D978")))
		if not supplier_list.is_empty():
			action.pressed.connect(_open_city_need_supplier_or_explain.bind(item))
		row_layout.add_child(action)
	var orders_title := Label.new()
	orders_title.text = "ACTIVE PRODUCTION QUEUE"
	orders_title.add_theme_font_size_override("font_size", _popup_font_size(17))
	orders_title.add_theme_color_override("font_color", Color("#17364A"))
	content.add_child(orders_title)
	if snapshot.get("orders", []).is_empty():
		var no_orders := Label.new()
		no_orders.text = "No active factory or store orders."
		no_orders.add_theme_font_size_override("font_size", _popup_font_size(14))
		no_orders.add_theme_color_override("font_color", Color("#617A88"))
		content.add_child(no_orders)
	for order in snapshot.get("orders", []):
		var order_row := PanelContainer.new()
		order_row.name = "CityProductionOrder_%s_%d" % [str(order.get("building_id", "")), int(order.get("slot_index", 0))]
		order_row.add_theme_stylebox_override("panel", _toolbar_style(Color("#F5FAFC"), Color("#D9E8EF")))
		content.add_child(order_row)
		var order_layout := HBoxContainer.new()
		order_layout.add_theme_constant_override("separation", 8)
		order_row.add_child(order_layout)
		var order_item_id := str(order.get("item_id", ""))
		var order_category := "raw" if ProductionManager.raw_materials.has(order_item_id) else "crafted"
		order_layout.add_child(Icons.make_item_icon(order_category, order_item_id, Vector2(34, 34) * _ui_scale))
		var order_info := Label.new()
		var order_ready := bool(order.get("ready", false))
		var order_timer := "READY TO COLLECT" if order_ready else _city_needs_duration(int(order.get("remaining", 0)))
		order_info.text = "%s  ·  %s  ·  SLOT %d  ·  %s" % [CityDemandManager.get_item_name(order_item_id), str(order.get("building_name", "Factory / Store")), int(order.get("slot", 0)) + 1, order_timer]
		order_info.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		order_info.add_theme_font_size_override("font_size", _popup_font_size(14))
		order_info.add_theme_color_override("font_color", Color("#9A6B1D") if order_ready else Color("#315C8A"))
		order_layout.add_child(order_info)
		var order_action := Button.new()
		order_action.text = "COLLECT" if order_ready else "OPEN"
		order_action.custom_minimum_size = Vector2(86, 34) * _ui_scale
		order_action.pressed.connect(_open_city_production_order.bind(str(order.get("building_id", ""))))
		order_layout.add_child(order_action)
	var homes_title := Label.new()
	homes_title.text = "RESIDENTIAL UPGRADE PLANS"
	homes_title.add_theme_font_size_override("font_size", _popup_font_size(17))
	homes_title.add_theme_color_override("font_color", Color("#17364A"))
	content.add_child(homes_title)
	var note := Label.new()
	note.text = "Shared stock is allocated once across home plans in this view. Producing and ready-to-collect batches stay separate until collected into City Storage."
	note.add_theme_font_size_override("font_size", _popup_font_size(13))
	note.add_theme_color_override("font_color", Color("#617A88"))
	content.add_child(note)
	for home in snapshot.get("homes", []):
		var home_card := PanelContainer.new()
		home_card.add_theme_stylebox_override("panel", _toolbar_style(Color("#FDFEFF"), Color("#D9E8EF")))
		content.add_child(home_card)
		var home_layout := VBoxContainer.new()
		home_layout.add_theme_constant_override("separation", 3)
		home_card.add_child(home_layout)
		var home_header := HBoxContainer.new()
		home_layout.add_child(home_header)
		var home_title := Label.new()
		home_title.text = "%s  ·  LEVEL %d → %d" % [str(home.get("name", "Home")), int(home.get("stage", 1)), int(home.get("next_stage", 6))]
		home_title.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		home_title.add_theme_font_size_override("font_size", _popup_font_size(15))
		home_title.add_theme_color_override("font_color", Color("#24485B"))
		home_header.add_child(home_title)
		var home_button := Button.new()
		home_button.name = "CityNeedsHomeUpgrade_" + str(home.get("building_id", ""))
		var home_upgrading := bool(home.get("upgrading", false))
		home_button.text = "UPGRADING" if home_upgrading else ("UPGRADE" if bool(home.get("ready", false)) and int(home.get("stage", 1)) < 6 else "WAITING")
		home_button.disabled = home_upgrading or int(home.get("stage", 1)) >= 6
		home_button.add_theme_stylebox_override("normal", _toolbar_style(Color("#55B96A"), Color("#A6E4A9")))
		home_button.pressed.connect(_upgrade_home_from_dashboard.bind(str(home.get("building_id", ""))))
		home_header.add_child(home_button)
		for need in home.get("needs", []):
			var need_line := Label.new()
			var need_status := "READY"
			var need_color := Color("#34734D")
			if int(need.get("stored", 0)) < int(need.get("required", 0)):
				if int(need.get("ready_to_collect", 0)) > 0:
					need_status = "READY TO COLLECT %d" % int(need.get("ready_to_collect", 0))
					need_color = Color("#9A6B1D")
				elif int(need.get("in_production", 0)) > 0:
					need_status = "IN PRODUCTION %d" % int(need.get("in_production", 0))
					need_color = Color("#315C8A")
				else:
					need_status = "SHORT %d" % int(need.get("shortage", 0))
					need_color = Color("#A13F35")
			need_line.text = "%s   %d / %d   ·   %s" % [
				str(need.get("name", need.get("item_id", ""))), int(need.get("stored", 0)), int(need.get("required", 0)), need_status
			]
			need_line.add_theme_font_size_override("font_size", _popup_font_size(13))
			need_line.add_theme_color_override("font_color", need_color)
			home_layout.add_child(need_line)

func _city_needs_duration(seconds: int) -> String:
	var safe := maxi(0, seconds)
	if safe >= 3600:
		return "%dh %02dm" % [safe / 3600, (safe % 3600) / 60]
	if safe >= 60:
		return "%dm %02ds" % [safe / 60, safe % 60]
	return "%ds" % safe

func _open_city_production_order(building_id: String) -> void:
	var building: Variant = BuildManager.buildings.get(building_id)
	if not is_instance_valid(building) or building.status != "completed":
		return
	_close_city_needs_panel()
	open_production_panel(building)

func _open_city_need_supplier_or_explain(item: Dictionary) -> void:
	var suppliers: Array = item.get("suppliers", [])
	if suppliers.is_empty():
		var item_name := str(item.get("name", item.get("item_id", "City material")))
		_show_unlock_advisor(item_name, "No completed or registered supplier is available for this city requirement yet.", "Build the listed supplier if one exists, or treat this as a catalog implementation gap rather than a missing resource.")
		return
	_open_city_need_supplier(suppliers[0])


func _open_city_need_supplier(supplier: Dictionary) -> void:
	var building_id := str(supplier.get("building_id", ""))
	var building = BuildManager.buildings.get(building_id) if not building_id.is_empty() else null
	if is_instance_valid(building):
		if building.status != "completed":
			_show_unlock_advisor(str(building.definition.get("name", "Supplier")), "This supplier is still under construction, so it cannot start production yet.", "Wait for construction to finish, then reopen the supplier from City Needs.")
			return
		_close_city_needs_panel()
		open_production_panel(building)
		return
	var type_id := str(supplier.get("building_type", ""))
	var definition: Dictionary = BuildManager.building_types.get(type_id, {})
	if definition.is_empty():
		_show_unlock_advisor(str(supplier.get("item_name", type_id)), "No verified supplier building is registered for this item.", "This is a supplier-catalog gap; no replacement building has been invented.")
		return
	_close_city_needs_panel()
	var category := str(definition.get("category", "commercial"))
	_on_category_pressed(category)
	_on_submenu_option(category, type_id)
	status_label.text = "Build %s to supply this city need." % str(definition.get("name", type_id))

func _upgrade_home_from_dashboard(building_id: String) -> void:
	var building = BuildManager.buildings.get(building_id)
	if not is_instance_valid(building):
		return
	if building.try_upgrade():
		_close_city_needs_panel()
		open_city_needs_panel()
		return
	var reason: String = str(building.get_residential_upgrade_block_reason())
	var missing: Array[String] = []
	for requirement in ProductionManager.get_upgrade_requirements(int(building.upgrade_stage), building.building_type):
		var item_id := str(requirement.get("item", ""))
		var required := int(requirement.get("amount", 0))
		var shortfall := maxi(0, required - StorageManager.get_count(item_id))
		if shortfall > 0:
			missing.append("%s ×%d" % [CityDemandManager.get_item_name(item_id), shortfall])
	if not missing.is_empty():
		reason = "Missing residential upgrade materials: " + ", ".join(missing)
	_show_unlock_advisor(str(building.definition.get("name", "Home")), reason if not reason.is_empty() else "The residential upgrade could not be completed.", "Produce or collect the missing materials in City Storage, or restore the connected road, then try again.")

func _close_city_needs_panel() -> void:
	if is_instance_valid(city_needs_overlay):
		city_needs_overlay.queue_free()
	city_needs_overlay = null

func open_residential_panel(building: Building) -> void:
	if not is_instance_valid(building) or building.status != "completed":
		return
	if str(building.definition.get("category", "")) != "residential":
		return
	_close_residential_panel()
	_close_city_needs_panel()
	_close_production_panel()
	_close_storage_panel()
	_close_trade_panel()
	_close_epic_project_panel()
	_focus_camera_on_building(building)
	building.set_residential_plan_selected(true)
	_residential_orbit_buttons.clear()
	_residential_material_cards.clear()
	_residential_rewards_panel = null
	_residential_orbit_buttons.clear()
	_residential_rewards_panel = null
	_residential_carousel_elapsed = 0.0
	_residential_building = building
	if is_instance_valid(_residential_world_orbit):
		_residential_world_orbit.queue_free()
	_residential_world_orbit = null
	if is_instance_valid(residential_overlay):
		residential_overlay.queue_free()
	residential_overlay = Control.new()
	residential_overlay.name = "ResidentialUpgradeOverlay"
	residential_overlay.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	residential_overlay.z_index = 125
	residential_overlay.mouse_filter = Control.MOUSE_FILTER_STOP
	add_child(residential_overlay)
	_set_residential_focus_mode(true)

	# Keep the selected home visible and make the upgrade interaction feel like
	# a premium city-builder resource carousel rather than a paperwork dialog.
	var shade := ColorRect.new()
	shade.name = "ResidentialSpotlightOverlay"
	shade.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	shade.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var spotlight_shader := Shader.new()
	spotlight_shader.code = "shader_type canvas_item;\nuniform vec2 focus_position = vec2(0.5, 0.5);\nuniform vec2 focus_radius = vec2(0.34, 0.46);\nuniform float softness = 0.28;\nuniform float darkness = 0.0;\nvoid fragment() {\n vec2 delta = (UV - focus_position) / max(focus_radius, vec2(0.001));\n float d = length(delta);\n float mask = smoothstep(1.0, 1.0 + softness, d);\n COLOR = vec4(0.006, 0.012, 0.022, mask * darkness);\n}"
	var spotlight_material := ShaderMaterial.new()
	spotlight_material.shader = spotlight_shader
	spotlight_material.set_shader_parameter("darkness", 0.0)
	_residential_spotlight = shade
	shade.material = spotlight_material
	residential_overlay.add_child(shade)

	var viewport_size := get_viewport().get_visible_rect().size
	var tray_height := clampf(viewport_size.y * 0.46 / maxf(_ui_scale, 0.62), 280.0, 360.0)
	var tray := PanelContainer.new()
	tray.name = "ResidentialUpgradePanel"
	tray.anchor_left = 0.025
	tray.anchor_right = 0.975
	tray.anchor_top = 1.0
	tray.anchor_bottom = 1.0
	tray.offset_top = -tray_height - 12.0
	tray.offset_bottom = -12.0
	tray.add_theme_stylebox_override("panel", _residential_tray_style())
	tray.mouse_filter = Control.MOUSE_FILTER_STOP
	residential_overlay.add_child(tray)

	var layout := VBoxContainer.new()
	layout.name = "ResidentialUpgradeLayout"
	layout.add_theme_constant_override("separation", 8)
	tray.add_child(layout)

	var stage := int(building.upgrade_stage)
	var is_upgrading := bool(building.upgrade_in_progress)
	var requirements: Array = [] if is_upgrading else ProductionManager.get_upgrade_requirements(stage, building.building_type)
	var all_available := not requirements.is_empty() and not is_upgrading
	var upgrade_block_reason: String = building.get_residential_upgrade_block_reason() if not is_upgrading else ""
	if not upgrade_block_reason.is_empty():
		all_available = false

	# Header mirrors the compact floating residential-zone label in the reference.
	var header := HBoxContainer.new()
	header.name = "ResidentialUpgradeHeader"
	header.add_theme_constant_override("separation", 12)
	layout.add_child(header)
	var home_icon := Icons.make_icon("hard_hat", Vector2(42, 42) * _ui_scale)
	home_icon.name = "ResidentialPlanHardHat"
	home_icon.modulate = Color("#E6A92E")
	header.add_child(home_icon)
	var identity := VBoxContainer.new()
	identity.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	identity.add_theme_constant_override("separation", 0)
	header.add_child(identity)
	var title := Label.new()
	title.name = "ResidentialHomeTitle"
	title.text = "%s   ·   LEVEL %d → %d" % [str(building.definition.get("name", "Home")), stage, mini(stage + 1, 6)]
	title.add_theme_font_size_override("font_size", _popup_font_size(20))
	title.add_theme_color_override("font_color", Color("#17384D"))
	identity.add_child(title)
	var subtitle := Label.new()
	subtitle.text = "RESIDENTIAL ZONE  ·  DRAG MATERIALS TO YOUR HOME"
	subtitle.add_theme_font_size_override("font_size", _popup_font_size(11))
	subtitle.add_theme_color_override("font_color", Color("#647F91"))
	identity.add_child(subtitle)

	var upgrade_rewards: Dictionary = ProductionManager.get_residential_upgrade_rewards(stage, int(building.current_population))
	var reward_text := Label.new()
	reward_text.name = "ResidentialUpgradeRewardPreview"
	if bool(upgrade_rewards.get("available", false)):
		reward_text.text = "POPULATION  +%d     XP  +%d     COINS  +%d" % [int(upgrade_rewards.population_gain), int(upgrade_rewards.xp), int(upgrade_rewards.simoleons)]
	else:
		reward_text.text = "MAXIMUM LEVEL"
	reward_text.add_theme_font_size_override("font_size", _popup_font_size(14))
	reward_text.add_theme_color_override("font_color", Color("#9A6B18"))
	reward_text.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	header.add_child(reward_text)

	var close := Button.new()
	close.name = "WindowCloseButton"
	close.text = "×"
	close.custom_minimum_size = Vector2(44, 44) * _ui_scale
	close.add_theme_font_size_override("font_size", _popup_font_size(30))
	close.add_theme_color_override("font_color", Color("#17384D"))
	close.add_theme_stylebox_override("normal", _toolbar_style(Color("#EAF2F6"), Color("#B5C9D4")))
	close.pressed.connect(_close_residential_panel)
	header.add_child(close)

	var separator := ColorRect.new()
	separator.custom_minimum_size.y = 1.0
	separator.color = Color(0.24, 0.39, 0.48, 0.22)
	layout.add_child(separator)

	var content_row := HBoxContainer.new()
	content_row.name = "ResidentialUpgradeContent"
	content_row.add_theme_constant_override("separation", 12)
	content_row.size_flags_vertical = Control.SIZE_EXPAND_FILL
	layout.add_child(content_row)

	var materials_scroll := ScrollContainer.new()
	materials_scroll.name = "ResidentialMaterialsScroll"
	materials_scroll.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	materials_scroll.size_flags_vertical = Control.SIZE_EXPAND_FILL
	materials_scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_AUTO
	materials_scroll.vertical_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	content_row.add_child(materials_scroll)
	var materials_row := HBoxContainer.new()
	materials_row.name = "ResidentialMaterialsRow"
	materials_row.add_theme_constant_override("separation", 12)
	materials_scroll.add_child(materials_row)

	var missing_item_id := ""
	var ready_count := 0
	var delivered_materials: Dictionary = building.get_meta("residential_delivered_materials", {})
	for requirement_index in range(requirements.size()):
		var requirement: Dictionary = requirements[requirement_index]
		var item_id := str(requirement.get("item", ""))
		if item_id.is_empty():
			continue
		var amount := int(requirement.get("amount", 0))
		var owned: int = StorageManager.get_count(item_id)
		var shortage := maxi(0, amount - owned)
		if shortage > 0:
			all_available = false
			if missing_item_id.is_empty():
				missing_item_id = item_id
		else:
			ready_count += 1

		var material_button := Button.new()
		material_button.name = "ResidentialNeed_%s" % item_id
		material_button.custom_minimum_size = Vector2(160.0, 152.0) * _ui_scale
		material_button.size = material_button.custom_minimum_size
		material_button.mouse_filter = Control.MOUSE_FILTER_STOP
		material_button.flat = true
		material_button.focus_mode = Control.FOCUS_NONE
		material_button.z_index = 30
		material_button.visible = not bool(delivered_materials.get(item_id, false))
		material_button.set_meta("residential_material_delivered", bool(delivered_materials.get(item_id, false)))
		material_button.add_theme_stylebox_override("normal", _residential_diamond_hit_style())
		material_button.add_theme_stylebox_override("hover", _residential_diamond_hit_style())
		material_button.add_theme_stylebox_override("pressed", _residential_diamond_hit_style())
		material_button.add_theme_stylebox_override("disabled", _residential_diamond_hit_style())
		var material_content := VBoxContainer.new()
		material_content.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
		material_content.alignment = BoxContainer.ALIGNMENT_CENTER
		material_content.add_theme_constant_override("separation", 0)
		material_content.mouse_filter = Control.MOUSE_FILTER_IGNORE
		material_content.z_index = 2
		material_button.add_child(material_content)
		var material_icon_type := "raw" if ProductionManager.raw_materials.has(item_id) else "crafted"
		var material_icon := Icons.make_item_icon(material_icon_type, item_id, Vector2(100, 100) * _ui_scale)
		material_icon.name = "ResidentialMaterialArtwork"
		# Preserve crisp pixel-art edges at the larger projected mobile size.
		material_icon.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
		material_icon.mouse_filter = Control.MOUSE_FILTER_IGNORE
		# Keep unavailable resources fully colored. Shortage is communicated by
		# the stock text, never by washing out the artwork or reducing its alpha.
		# A dedicated offset copy supplies a crisp, readable shadow on bright grass
		# and on the darkened residential-focus backdrop.
		var material_icon_frame := Control.new()
		material_icon_frame.name = "ResidentialMaterialIconFrame"
		material_icon_frame.custom_minimum_size = Vector2(100, 100) * _ui_scale
		material_icon_frame.mouse_filter = Control.MOUSE_FILTER_IGNORE
		var material_icon_shadow := TextureRect.new()
		material_icon_shadow.name = "ResidentialMaterialIconShadow"
		material_icon_shadow.texture = material_icon.texture
		material_icon_shadow.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
		material_icon_shadow.offset_left = 4.0 * _ui_scale
		material_icon_shadow.offset_top = 5.0 * _ui_scale
		material_icon_shadow.offset_right = 4.0 * _ui_scale
		material_icon_shadow.offset_bottom = 5.0 * _ui_scale
		material_icon_shadow.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
		material_icon_shadow.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
		material_icon_shadow.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
		material_icon_shadow.modulate = Color(0.005, 0.012, 0.022, 0.96)
		material_icon_shadow.mouse_filter = Control.MOUSE_FILTER_IGNORE
		material_icon_frame.add_child(material_icon_shadow)
		material_icon.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
		material_icon.z_index = 1
		material_icon_frame.add_child(material_icon)
		material_content.add_child(material_icon_frame)
		var material_name := Label.new()
		material_name.text = CityDemandManager.get_item_name(item_id)
		material_name.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		material_name.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		material_name.custom_minimum_size.x = 152.0 * _ui_scale
		material_name.add_theme_font_size_override("font_size", maxi(22, _popup_font_size(20)))
		material_name.add_theme_color_override("font_color", Color("#FFFFFF") if owned >= amount else Color("#FFF0D0"))
		material_name.add_theme_color_override("font_outline_color", Color("#101923"))
		material_name.add_theme_constant_override("outline_size", 5)
		material_name.add_theme_color_override("font_shadow_color", Color(0.0, 0.0, 0.0, 1.0))
		material_name.add_theme_constant_override("shadow_offset_x", 2)
		material_name.add_theme_constant_override("shadow_offset_y", 3)
		material_content.add_child(material_name)
		var material_stock := Label.new()
		material_stock.text = "%d / %d" % [owned, amount]
		material_stock.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		material_stock.add_theme_font_size_override("font_size", maxi(20, _popup_font_size(18)))
		material_stock.add_theme_color_override("font_color", Color("#9FF0B4") if owned >= amount else Color("#FFD27A"))
		material_stock.add_theme_color_override("font_outline_color", Color("#101923"))
		material_stock.add_theme_constant_override("outline_size", 4)
		material_stock.add_theme_color_override("font_shadow_color", Color(0.0, 0.0, 0.0, 1.0))
		material_stock.add_theme_constant_override("shadow_offset_x", 2)
		material_stock.add_theme_constant_override("shadow_offset_y", 3)
		material_content.add_child(material_stock)

		# Material artwork stays visually clean: no diamond, border, or backing box.

		material_button.disabled = false
		material_button.set_meta("residential_item_id", item_id)
		material_button.set_meta("residential_required_amount", amount)
		material_button.tooltip_text = "Drag the available material onto the home. Tap unavailable materials to open their supplier."
		material_button.pressed.connect(_on_residential_material_card_pressed.bind(building, item_id, amount))
		material_button.gui_input.connect(_on_residential_material_drag_input.bind(building, item_id, amount, material_button))
		materials_row.add_child(material_button)
		_residential_material_cards.append(material_button)

	var residential_panel_width := maxf(178.0 * _ui_scale, 236.0)
	var rewards_panel := PanelContainer.new()
	rewards_panel.name = "ResidentialRewardsPanel"
	_residential_rewards_panel = rewards_panel
	_connect_residential_detail_clicks(rewards_panel)
	rewards_panel.custom_minimum_size = Vector2(residential_panel_width, 128.0 * _ui_scale)
	rewards_panel.add_theme_stylebox_override("panel", _residential_rewards_style())
	content_row.add_child(rewards_panel)
	var rewards_content_root := Control.new()
	rewards_content_root.name = "ResidentialRewardsContentRoot"
	rewards_content_root.custom_minimum_size = Vector2(residential_panel_width, 128.0 * _ui_scale)
	rewards_panel.add_child(rewards_content_root)
	var progress_column := VBoxContainer.new()
	progress_column.name = "ResidentialUpgradeActions"
	progress_column.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	progress_column.offset_left = 12.0 * _ui_scale
	progress_column.offset_top = 8.0 * _ui_scale
	progress_column.offset_right = -12.0 * _ui_scale
	progress_column.offset_bottom = -8.0 * _ui_scale
	progress_column.size_flags_vertical = Control.SIZE_SHRINK_BEGIN
	progress_column.add_theme_constant_override("separation", 2)
	rewards_content_root.add_child(progress_column)

	progress_column.size_flags_vertical = Control.SIZE_SHRINK_BEGIN
	rewards_panel.size_flags_vertical = Control.SIZE_SHRINK_BEGIN
	var rewards_heading := Label.new()
	rewards_heading.name = "ResidentialBenefitsHeading"
	rewards_heading.text = "UPGRADE BENEFITS"
	rewards_heading.autowrap_mode = TextServer.AUTOWRAP_OFF
	rewards_heading.add_theme_font_size_override("font_size", _popup_font_size(12))
	rewards_heading.add_theme_color_override("font_color", Color("#F7D77B"))
	progress_column.add_child(rewards_heading)
	var rewards_subtitle := Label.new()
	rewards_subtitle.name = "ResidentialBenefitsSubtitle"
	rewards_subtitle.text = "Next level gains"
	rewards_subtitle.autowrap_mode = TextServer.AUTOWRAP_OFF
	rewards_subtitle.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	rewards_subtitle.add_theme_font_size_override("font_size", _popup_font_size(10))
	rewards_subtitle.add_theme_color_override("font_color", Color("#D6E6EF"))
	progress_column.add_child(rewards_subtitle)
	var reward_divider := ColorRect.new()
	reward_divider.custom_minimum_size.y = maxf(1.0, _ui_scale)
	reward_divider.color = Color(0.78, 0.86, 0.91, 0.28)
	progress_column.add_child(reward_divider)
	var reward_values_row := VBoxContainer.new()
	reward_values_row.name = "ResidentialRewardValues"
	reward_values_row.add_theme_constant_override("separation", 1)
	reward_values_row.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	progress_column.add_child(reward_values_row)
	for reward_entry in [
		{"name":"Population", "value":"+%d" % int(upgrade_rewards.get("population_gain", 0)), "node":"ResidentialPopulationReward"},
		{"name":"Simoleons", "value":"+%d" % int(upgrade_rewards.get("simoleons", 0)), "node":"ResidentialCoinsReward"},
		{"name":"Experience", "value":"+%d XP" % int(upgrade_rewards.get("xp", 0)), "node":"ResidentialXPReward"}
	]:
		var reward_line := HBoxContainer.new()
		reward_line.name = str(reward_entry.node) + "Row"
		reward_line.add_theme_constant_override("separation", 6)
		reward_line.custom_minimum_size.y = 18.0 * _ui_scale
		reward_values_row.add_child(reward_line)
		var reward_name := Label.new()
		reward_name.text = str(reward_entry.name)
		reward_name.autowrap_mode = TextServer.AUTOWRAP_OFF
		reward_name.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		reward_name.add_theme_font_size_override("font_size", _popup_font_size(12))
		reward_name.add_theme_color_override("font_color", Color("#EAF3F8"))
		reward_line.add_child(reward_name)
		var reward_value := Label.new()
		reward_value.name = str(reward_entry.node)
		reward_value.text = str(reward_entry.value)
		reward_value.autowrap_mode = TextServer.AUTOWRAP_OFF
		reward_value.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
		reward_value.add_theme_font_size_override("font_size", _popup_font_size(12))
		reward_value.add_theme_color_override("font_color", Color("#FFFFFF"))
		reward_line.add_child(reward_value)

	var material_progress := Label.new()
	material_progress.name = "ResidentialMaterialProgress"
	material_progress.text = "MATERIALS  %d / %d" % [ready_count, requirements.size()]
	material_progress.add_theme_font_size_override("font_size", _popup_font_size(12))
	material_progress.add_theme_color_override("font_color", Color("#D6E6EF"))
	progress_column.add_child(material_progress)

	var plan_status := Label.new()
	plan_status.name = "ResidentialPlanStatus"
	plan_status.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	plan_status.size_flags_vertical = Control.SIZE_EXPAND_FILL
	if is_upgrading:
		plan_status.text = "HOME UPGRADE IN PROGRESS"
		plan_status.add_theme_color_override("font_color", Color("#8CCCF1"))
	elif stage >= 6:
		plan_status.text = "MAXIMUM RESIDENTIAL LEVEL"
		plan_status.add_theme_color_override("font_color", Color("#F4D477"))
	elif all_available:
		plan_status.text = "ALL MATERIALS COLLECTED"
		plan_status.add_theme_color_override("font_color", Color("#8FE0A5"))
	else:
		plan_status.text = "DRAG A MATERIAL TO THE HOME OR TAP TO OPEN ITS SUPPLIER"
		plan_status.add_theme_color_override("font_color", Color("#FFCC8A"))
	plan_status.add_theme_font_size_override("font_size", _popup_font_size(11))
	progress_column.add_child(plan_status)

	var utility_load_summary := Label.new()
	utility_load_summary.name = "ResidentialUtilityLoadSummary"
	utility_load_summary.text = _get_residential_utility_load_preview(building)
	utility_load_summary.visible = false
	layout.add_child(utility_load_summary)
	var plan_note := Label.new()
	plan_note.name = "ResidentialPlanDataNote"
	plan_note.text = ProductionManager.get_upgrade_plan_note(stage, building.building_type)
	plan_note.visible = false
	layout.add_child(plan_note)

	if is_upgrading:
		var upgrade_state := Label.new()
		upgrade_state.name = "ResidentialUpgradeInProgress"
		upgrade_state.text = "UPGRADE IN PROGRESS  ·  %d SEC" % building.get_upgrade_remaining_seconds()
		upgrade_state.add_theme_font_size_override("font_size", _popup_font_size(12))
		upgrade_state.add_theme_color_override("font_color", Color("#8CCCF1"))
		progress_column.add_child(upgrade_state)
		var upgrade_progress := ProgressBar.new()
		upgrade_progress.name = "ResidentialUpgradeProgress"
		upgrade_progress.min_value = 0.0
		upgrade_progress.max_value = 1.0
		upgrade_progress.show_percentage = false
		var remaining_seconds := building.get_upgrade_remaining_seconds()
		upgrade_progress.value = clampf(1.0 - float(remaining_seconds) / 4.0, 0.0, 1.0)
		upgrade_progress.custom_minimum_size.y = 9.0 * _ui_scale
		progress_column.add_child(upgrade_progress)
		var progress_tween := upgrade_progress.create_tween()
		progress_tween.tween_property(upgrade_progress, "value", 1.0, float(maxi(1, remaining_seconds)))
		var cancel_upgrade := Button.new()
		cancel_upgrade.name = "ResidentialCancelUpgradeButton"
		cancel_upgrade.text = "CANCEL UPGRADE"
		cancel_upgrade.custom_minimum_size.y = 40.0 * _ui_scale
		cancel_upgrade.disabled = false
		cancel_upgrade.add_theme_stylebox_override("normal", _toolbar_style(Color("#A94C49"), Color("#E48B80")))
		cancel_upgrade.pressed.connect(_cancel_residential_upgrade_from_panel.bind(building))
		progress_column.add_child(cancel_upgrade)

	var upgrade := Button.new()
	upgrade.name = "ResidentialUpgradeButton"
	upgrade.custom_minimum_size.y = 44.0 * _ui_scale
	upgrade.disabled = is_upgrading or stage >= 6
	upgrade.add_theme_font_size_override("font_size", _popup_font_size(14))
	upgrade.add_theme_color_override("font_color", Color("#102C3B"))
	if is_upgrading:
		upgrade.text = "UPGRADING…"
		upgrade.disabled = true
	elif stage >= 6:
		upgrade.text = "MAX LEVEL"
		upgrade.disabled = true
	elif all_available:
		var all_materials_delivered := not requirements.is_empty()
		for requirement in requirements:
			var required_id := str(requirement.get("item", ""))
			if required_id.is_empty() or not bool(delivered_materials.get(required_id, false)):
				all_materials_delivered = false
				break
		upgrade.disabled = not all_materials_delivered
		upgrade.text = "UPGRADE HOME" if all_materials_delivered else "DRAG MATERIALS TO HOME"
		upgrade.add_theme_stylebox_override("normal", _toolbar_style(Color("#78D58B"), Color("#B5F1B8")))
		if all_materials_delivered:
			upgrade.pressed.connect(_upgrade_residential_from_panel.bind(building))
	elif not missing_item_id.is_empty():
		upgrade.disabled = false
		upgrade.text = "FIND MISSING ITEMS"
		upgrade.add_theme_stylebox_override("normal", _toolbar_style(Color("#78D58B"), Color("#B5F1B8")))
		upgrade.pressed.connect(_on_residential_material_pressed.bind(building, missing_item_id))
	else:
		upgrade.text = "ROAD ACCESS REQUIRED" if upgrade_block_reason.to_lower().contains("road") else "CHECK REQUIREMENTS"
		upgrade.disabled = true
	upgrade.tooltip_text = upgrade_block_reason
	progress_column.add_child(upgrade)

	if stage >= 6:
		var epic_action := Button.new()
		epic_action.name = "EpicProjectAction"
		epic_action.custom_minimum_size.y = 38.0 * _ui_scale
		if building.is_epic_building:
			epic_action.text = "EPIC BUILDING · TOKEN PARTS"
		elif str(EpicProjectManager.active_project.get("building_id", "")) == building.building_id:
			epic_action.text = "VIEW EPIC PROJECT"
		else:
			var epic_reason := EpicProjectManager.get_start_block_reason(building)
			epic_action.text = "START EPIC PROJECT" if epic_reason.is_empty() else "EPIC PROJECT LOCKED"
			epic_action.disabled = GameManager.level < EpicProjectManager.PROJECT_UNLOCK_LEVEL
			epic_action.tooltip_text = epic_reason
		epic_action.add_theme_stylebox_override("normal", _toolbar_style(Color("#B68A35"), Color("#F2D27B")))
		epic_action.add_theme_color_override("font_color", Color("#34280B"))
		epic_action.pressed.connect(_open_epic_project_panel.bind(building))
		progress_column.add_child(epic_action)

	# Convert the resource cards into a screen-projected carousel anchored to the
	# selected 3D home. The game remains a 3D scene; only the touch targets live
	# in the HUD canvas so they stay crisp and reliably tappable on mobile.
	for card in _residential_material_cards:
		if is_instance_valid(card) and card.get_parent() == materials_row:
			materials_row.remove_child(card)
			residential_overlay.add_child(card)
			_residential_orbit_buttons.append(card)
			card.set_meta("orbit_base_position", Vector2.ZERO)
		if is_instance_valid(card):
			card.custom_minimum_size = Vector2(132.0, 126.0) * _ui_scale
			card.size = card.custom_minimum_size
	if is_instance_valid(materials_scroll):
		content_row.remove_child(materials_scroll)
		materials_scroll.queue_free()
	if is_instance_valid(rewards_panel):
		content_row.remove_child(rewards_panel)
		residential_overlay.add_child(rewards_panel)
		rewards_panel.custom_minimum_size = Vector2(residential_panel_width, 108.0 * _ui_scale)
		rewards_panel.size = rewards_panel.custom_minimum_size
		rewards_panel.z_index = 32
	# The old full-width tray is retained only as a hidden action host. The
	# visible composition is a compact tag, material arc and two stacked cards.
	content_row.visible = false
	tray.visible = false

	var title_panel := PanelContainer.new()
	title_panel.name = "ResidentialZoneTag"
	title_panel.add_theme_stylebox_override("panel", _residential_floating_style())
	title_panel.z_index = 34
	title_panel.mouse_filter = Control.MOUSE_FILTER_STOP
	var title_row := HBoxContainer.new()
	title_row.add_theme_constant_override("separation", 8)
	title_panel.add_child(title_row)
	var zone_title := Label.new()
	zone_title.name = "ResidentialZoneLevel"
	zone_title.text = "Residential Zone – Lvl. %d/6" % stage
	# The world tag sits over a detailed, high-contrast 3D scene. Keep a
	# genuinely readable mobile minimum instead of scaling this key identifier
	# down with the compact HUD multiplier.
	zone_title.add_theme_font_size_override("font_size", maxi(30, _popup_font_size(32)))
	zone_title.add_theme_color_override("font_color", Color("#FFFFFF"))
	zone_title.add_theme_color_override("font_outline_color", Color("#07111B"))
	zone_title.add_theme_constant_override("outline_size", 5)
	zone_title.add_theme_color_override("font_shadow_color", Color(0.0, 0.0, 0.0, 0.95))
	zone_title.add_theme_constant_override("shadow_offset_x", 2)
	zone_title.add_theme_constant_override("shadow_offset_y", 3)
	title_row.add_child(zone_title)
	var close_floating := Button.new()
	close_floating.name = "ResidentialZoneClose"
	close_floating.text = "×  CLOSE"
	# This is a primary navigation control, not a decorative icon. Keep its
	# touch target at a fixed physical UI size instead of shrinking it with the
	# compact HUD scale used by world-anchored labels.
	# CanvasLayer's final transform includes the real viewport/stretch scale.
	# Compensate against that transform (not _ui_scale, which is only the
	# responsive layout factor) so the hit target stays physically large.
	var residential_exit_canvas_scale := get_final_transform().get_scale().abs()
	var exit_scale_x := maxf(residential_exit_canvas_scale.x, 0.01)
	var exit_scale_y := maxf(residential_exit_canvas_scale.y, 0.01)
	var exit_font_scale := maxf(minf(exit_scale_x, exit_scale_y), 0.01)
	close_floating.custom_minimum_size = Vector2(116.0 / exit_scale_x, 52.0 / exit_scale_y)
	close_floating.add_theme_font_size_override("font_size", roundi(18.0 / exit_font_scale))
	close_floating.add_theme_color_override("font_color", Color("#FFFFFF"))
	close_floating.add_theme_stylebox_override("normal", _toolbar_style(Color("#B83E4A"), Color("#FFD8DC")))
	close_floating.add_theme_stylebox_override("hover", _toolbar_style(Color("#D65360"), Color("#FFFFFF")))
	close_floating.add_theme_stylebox_override("pressed", _toolbar_style(Color("#8F2D38"), Color("#FFD8DC")))
	close_floating.add_theme_stylebox_override("focus", _toolbar_style(Color("#B83E4A"), Color("#FFFFFF")))
	close_floating.focus_mode = Control.FOCUS_ALL
	close_floating.mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND
	close_floating.tooltip_text = "Close home requirements and return to the city"
	close_floating.pressed.connect(_close_residential_panel)
	title_row.add_child(close_floating)
	title_panel.size = title_panel.get_combined_minimum_size()
	residential_overlay.add_child(title_panel)
	_residential_title_panel = title_panel
	_create_residential_navigation_controls()
	_refresh_residential_navigation_state()

	var service_panel := PanelContainer.new()
	service_panel.name = "ResidentialServiceDemandPanel"
	service_panel.custom_minimum_size = Vector2(residential_panel_width, 0.0)
	service_panel.add_theme_stylebox_override("panel", _residential_floating_style())
	service_panel.z_index = 32
	service_panel.mouse_filter = Control.MOUSE_FILTER_STOP
	var service_column := VBoxContainer.new()
	service_column.custom_minimum_size.x = maxf(120.0, residential_panel_width - 24.0 * _ui_scale)
	service_column.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	service_column.add_theme_constant_override("separation", 4)
	service_panel.add_child(service_column)
	var service_heading := Label.new()
	service_heading.name = "ResidentialServiceHeading"
	service_heading.text = "HOME SERVICE STATUS"
	service_heading.autowrap_mode = TextServer.AUTOWRAP_OFF
	service_heading.add_theme_font_size_override("font_size", maxi(12, roundi(12.0 * _ui_scale)))
	service_heading.add_theme_color_override("font_color", Color("#F7D77B"))
	service_column.add_child(service_heading)
	var service_subtitle := Label.new()
	service_subtitle.name = "ResidentialServiceSubtitle"
	service_subtitle.text = "City services needed as this home grows"
	service_subtitle.autowrap_mode = TextServer.AUTOWRAP_OFF
	service_subtitle.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	service_subtitle.add_theme_font_size_override("font_size", maxi(11, roundi(10.0 * _ui_scale)))
	service_subtitle.add_theme_color_override("font_color", Color("#D6E6EF"))
	service_column.add_child(service_subtitle)
	var service_divider := ColorRect.new()
	service_divider.custom_minimum_size.y = maxf(1.0, _ui_scale)
	service_divider.color = Color(0.78, 0.86, 0.91, 0.28)
	service_column.add_child(service_divider)
	var service_statuses: Array = building.get_residential_upgrade_service_status()
	if service_statuses.is_empty():
		var service_note := Label.new()
		service_note.text = "No additional services required yet"
		service_note.add_theme_font_size_override("font_size", _popup_font_size(10))
		service_note.add_theme_color_override("font_color", Color("#D9E7EF"))
		service_column.add_child(service_note)
	else:
		for service in service_statuses:
			var service_row := HBoxContainer.new()
			service_row.name = "ResidentialServiceRow_" + str(service.get("group", "service"))
			service_row.add_theme_constant_override("separation", 6)
			var service_name := Label.new()
			service_name.text = str(service.get("label", "Service"))
			service_name.size_flags_horizontal = Control.SIZE_EXPAND_FILL
			service_name.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
			service_name.add_theme_font_size_override("font_size", maxi(12, roundi(11.0 * _ui_scale)))
			service_name.add_theme_color_override("font_color", Color("#EAF3F8"))
			service_row.add_child(service_name)
			var service_state := Label.new()
			service_state.text = "SUPPLIED" if bool(service.get("served", false)) else "NEEDED"
			service_state.add_theme_font_size_override("font_size", maxi(11, roundi(10.0 * _ui_scale)))
			service_state.add_theme_color_override("font_color", Color("#A9E8B8") if bool(service.get("served", false)) else Color("#F1C18D"))
			service_row.add_child(service_state)
			service_column.add_child(service_row)
	residential_overlay.add_child(service_panel)
	_residential_service_panel = service_panel
	_connect_residential_detail_clicks(service_panel)

	# Keep Rewards genuinely compact: only the three reward values stay in the
	# upper card. Move the live upgrade/progress actions into Service Demand.
	for child in progress_column.get_children():
		if child == rewards_heading or child == rewards_subtitle or child == reward_divider or child == reward_values_row:
			continue
		if child.name == "ResidentialMaterialProgress":
			progress_column.remove_child(child)
			child.queue_free()
			continue
		if child.name == "ResidentialPlanStatus":
			progress_column.remove_child(child)
			child.autowrap_mode = TextServer.AUTOWRAP_OFF
			child.text = "NEEDS MATERIALS" if not all_available else "MATERIALS READY"
			child.size_flags_vertical = Control.SIZE_SHRINK_BEGIN
			service_column.add_child(child)
			continue
		progress_column.remove_child(child)
		service_column.add_child(child)
	service_panel.custom_minimum_size = Vector2(residential_panel_width, 0.0)
	service_panel.size_flags_vertical = Control.SIZE_SHRINK_BEGIN
	service_column.size_flags_vertical = Control.SIZE_SHRINK_BEGIN
	service_panel.size = Vector2(residential_panel_width, service_panel.get_combined_minimum_size().y)
	rewards_panel.custom_minimum_size = Vector2(residential_panel_width, 128.0 * _ui_scale)
	rewards_panel.size_flags_vertical = Control.SIZE_SHRINK_BEGIN
	rewards_panel.set_anchors_and_offsets_preset(Control.PRESET_TOP_LEFT)
	rewards_panel.size = Vector2(residential_panel_width, 128.0 * _ui_scale)
	rewards_panel.clip_contents = false

	for animated_panel in [title_panel, rewards_panel, service_panel]:
		animated_panel.modulate.a = 0.0
		animated_panel.set_meta("entrance_offset_y", 10.0 * _ui_scale)
		var fade: Tween = animated_panel.create_tween()
		fade.tween_property(animated_panel, "modulate:a", 1.0, 0.28).set_trans(Tween.TRANS_CUBIC).set_ease(Tween.EASE_OUT)
		var slide: Tween = animated_panel.create_tween()
		slide.tween_method(_set_residential_panel_entrance_offset.bind(animated_panel), 10.0 * _ui_scale, 0.0, 0.32).set_trans(Tween.TRANS_CUBIC).set_ease(Tween.EASE_OUT)
	_ensure_residential_drop_highlight()
	# Rebind after the complete panel trees are assembled. The rewards panel is
	# created before its children, and service actions are moved here afterward.
	_connect_residential_detail_clicks(rewards_panel)
	_connect_residential_detail_clicks(service_panel)
	_update_residential_orbit_projection()
	if is_instance_valid(_residential_spotlight):
		var spotlight_tween := create_tween()
		spotlight_tween.tween_method(_set_residential_spotlight_darkness, 0.0, 0.72, 0.42).set_trans(Tween.TRANS_CUBIC).set_ease(Tween.EASE_OUT)


func _create_residential_navigation_controls() -> void:
	if not is_instance_valid(residential_overlay):
		return
	var navigation := HBoxContainer.new()
	navigation.name = "ResidentialHomeNavigation"
	navigation.z_index = 36
	navigation.mouse_filter = Control.MOUSE_FILTER_STOP
	navigation.add_theme_constant_override("separation", 8)
	var previous_button := Button.new()
	previous_button.name = "ResidentialPreviousHome"
	previous_button.text = "‹"
	previous_button.custom_minimum_size = Vector2(56.0, 48.0)
	previous_button.add_theme_font_size_override("font_size", 32)
	previous_button.add_theme_color_override("font_color", Color("#FFFFFF"))
	previous_button.add_theme_stylebox_override("normal", _toolbar_style(Color("#174B68"), Color("#8ED9F2")))
	previous_button.add_theme_stylebox_override("hover", _toolbar_style(Color("#236F91"), Color("#D7F5FF")))
	previous_button.add_theme_stylebox_override("pressed", _toolbar_style(Color("#10384F"), Color("#F5D477")))
	previous_button.focus_mode = Control.FOCUS_ALL
	previous_button.mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND
	previous_button.tooltip_text = "Previous home"
	previous_button.pressed.connect(_navigate_residential_building.bind(-1))
	navigation.add_child(previous_button)
	var counter := Label.new()
	counter.name = "ResidentialHomeNavigationCounter"
	counter.custom_minimum_size = Vector2(82.0, 48.0)
	counter.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	counter.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	counter.add_theme_font_size_override("font_size", 18)
	counter.add_theme_color_override("font_color", Color("#FFFFFF"))
	counter.add_theme_color_override("font_outline_color", Color("#071522"))
	counter.add_theme_constant_override("outline_size", 4)
	counter.add_theme_color_override("font_shadow_color", Color(0.0, 0.0, 0.0, 0.95))
	counter.add_theme_constant_override("shadow_offset_x", 1)
	counter.add_theme_constant_override("shadow_offset_y", 2)
	navigation.add_child(counter)
	var next_button := Button.new()
	next_button.name = "ResidentialNextHome"
	next_button.text = "›"
	next_button.custom_minimum_size = Vector2(56.0, 48.0)
	next_button.add_theme_font_size_override("font_size", 32)
	next_button.add_theme_color_override("font_color", Color("#FFFFFF"))
	next_button.add_theme_stylebox_override("normal", _toolbar_style(Color("#174B68"), Color("#8ED9F2")))
	next_button.add_theme_stylebox_override("hover", _toolbar_style(Color("#236F91"), Color("#D7F5FF")))
	next_button.add_theme_stylebox_override("pressed", _toolbar_style(Color("#10384F"), Color("#F5D477")))
	next_button.focus_mode = Control.FOCUS_ALL
	next_button.mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND
	next_button.tooltip_text = "Next home"
	next_button.pressed.connect(_navigate_residential_building.bind(1))
	navigation.add_child(next_button)
	residential_overlay.add_child(navigation)
	_residential_navigation_container = navigation
	_residential_navigation_buttons = [previous_button, next_button]
	_residential_navigation_label = counter


func _get_residential_navigation_buildings() -> Array[Building]:
	var homes: Array[Building] = []
	for building_variant in BuildManager.buildings.values():
		var home := building_variant as Building
		if not is_instance_valid(home) or home.status != "completed":
			continue
		if str(home.definition.get("category", "")) != "residential":
			continue
		homes.append(home)
	homes.sort_custom(func(a: Building, b: Building) -> bool:
		return a.building_id < b.building_id
	)
	return homes


func _get_residential_navigation_target_index(current_index: int, direction: int, home_count: int) -> int:
	if home_count <= 0:
		return -1
	return posmod(current_index + (1 if direction > 0 else -1), home_count)


func _refresh_residential_navigation_state() -> void:
	_residential_navigation_buildings = _get_residential_navigation_buildings()
	var home_count := _residential_navigation_buildings.size()
	var current_index := _residential_navigation_buildings.find(_residential_building)
	if is_instance_valid(_residential_navigation_label):
		_residential_navigation_label.text = "%d / %d" % [current_index + 1, home_count] if current_index >= 0 else "— / %d" % home_count
	for button in _residential_navigation_buttons:
		if is_instance_valid(button):
			button.visible = home_count > 1
			button.disabled = home_count <= 1 or _residential_navigation_transitioning


func _navigate_residential_building(direction: int) -> void:
	if _residential_navigation_transitioning or not is_instance_valid(_residential_building):
		return
	_refresh_residential_navigation_state()
	var home_count := _residential_navigation_buildings.size()
	if home_count < 2:
		return
	var current_index := _residential_navigation_buildings.find(_residential_building)
	if current_index < 0:
		return
	var target_index := _get_residential_navigation_target_index(current_index, direction, home_count)
	if target_index < 0 or target_index >= home_count:
		return
	var next_home := _residential_navigation_buildings[target_index]
	if not is_instance_valid(next_home) or next_home == _residential_building:
		return

	_residential_navigation_transitioning = true
	_refresh_residential_navigation_state()
	if is_instance_valid(residential_overlay):
		residential_overlay.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var old_home := _residential_building
	var old_visual_states: Array[Dictionary] = []
	if is_instance_valid(old_home):
		for visual_variant in old_home.find_children("*", "GeometryInstance3D", true, false):
			var visual := visual_variant as GeometryInstance3D
			if is_instance_valid(visual):
				old_visual_states.append({"node":visual, "transparency":visual.transparency})
	var fade_out := create_tween().set_parallel(true)
	fade_out.set_trans(Tween.TRANS_CUBIC).set_ease(Tween.EASE_IN_OUT)
	if is_instance_valid(residential_overlay):
		fade_out.tween_property(residential_overlay, "modulate:a", 0.0, 0.24)
	for visual_state in old_visual_states:
		var old_visual := visual_state.get("node") as GeometryInstance3D
		if is_instance_valid(old_visual):
			fade_out.tween_property(old_visual, "transparency", 1.0, 0.24)
	await fade_out.finished
	for visual_state in old_visual_states:
		var restored_visual := visual_state.get("node") as GeometryInstance3D
		if is_instance_valid(restored_visual):
			restored_visual.transparency = float(visual_state.get("transparency", 0.0))

	_residential_navigation_rebuilding = true
	open_residential_panel(next_home)
	_residential_navigation_rebuilding = false
	if not is_instance_valid(residential_overlay):
		_residential_navigation_transitioning = false
		return
	residential_overlay.modulate.a = 0.0
	var fade_in := create_tween().set_parallel(true)
	fade_in.set_trans(Tween.TRANS_CUBIC).set_ease(Tween.EASE_OUT)
	fade_in.tween_property(residential_overlay, "modulate:a", 1.0, 0.34)
	for visual_variant in next_home.find_children("*", "GeometryInstance3D", true, false):
		var new_visual := visual_variant as GeometryInstance3D
		if not is_instance_valid(new_visual):
			continue
		var target_transparency := new_visual.transparency
		new_visual.transparency = 1.0
		fade_in.tween_property(new_visual, "transparency", target_transparency, 0.34)
	await fade_in.finished
	_residential_navigation_transitioning = false
	_refresh_residential_navigation_state()


func _set_residential_panel_entrance_offset(value: float, panel: Control) -> void:
	if is_instance_valid(panel):
		panel.set_meta("entrance_offset_y", value)


func _update_residential_material_carousel(delta: float) -> void:
	if _residential_material_cards.is_empty() or not is_instance_valid(residential_overlay):
		return
	_residential_carousel_elapsed += delta
	for index in range(_residential_material_cards.size()):
		var card: Control = _residential_material_cards[index]
		if not is_instance_valid(card):
			continue
		card.pivot_offset = card.size * 0.5
		var phase := _residential_carousel_elapsed * 0.58 + float(index) * 0.62
		var base: Vector2 = card.get_meta("orbit_base_position", card.position)
		card.position = base + Vector2(0.0, sin(phase * 1.7) * 3.2 * _ui_scale)
		var breathe := 1.0 + 0.025 * sin(phase * 2.0)
		card.scale = Vector2((0.82 + 0.18 * absf(cos(phase))) * breathe, breathe)



func _on_residential_material_card_pressed(home: Building, item_id: String, required_amount: int) -> void:
	if StorageManager.get_count(item_id) >= required_amount:
		if is_instance_valid(status_label):
			status_label.text = "%s is ready. Drag it to the selected home or confirm the upgrade." % CityDemandManager.get_item_name(item_id)
		return
	_on_residential_material_pressed(home, item_id)


func _on_residential_material_drag_input(event: InputEvent, home: Building, item_id: String, required_amount: int, card: Button) -> void:
	if not is_instance_valid(home) or not is_instance_valid(card) or not is_instance_valid(residential_overlay):
		return
	var pointer: Vector2 = Vector2.ZERO
	if event is InputEventMouse:
		pointer = card.get_global_transform_with_canvas() * (event as InputEventMouse).position
	elif event is InputEventScreenTouch:
		pointer = (event as InputEventScreenTouch).position
	elif event is InputEventScreenDrag:
		pointer = (event as InputEventScreenDrag).position
	if event is InputEventMouseButton and event.button_index == MOUSE_BUTTON_LEFT:
		if event.pressed:
			_residential_drag_item_id = item_id
			_residential_dragging = false
			_residential_drag_start_position = pointer
			_residential_drag_pointer = pointer
		elif _residential_drag_item_id == item_id:
			var was_dragging: bool = _residential_dragging
			var drop_point: Vector2 = pointer
			if was_dragging:
				_complete_residential_material_drop(home, item_id, required_amount, drop_point)
			else:
				_clear_residential_drag_preview()
			_residential_drag_item_id = ""
	elif event is InputEventMouseMotion and _residential_drag_item_id == item_id:
		_residential_drag_pointer = pointer
		if not _residential_dragging and pointer.distance_to(_residential_drag_start_position) >= 14.0:
			_start_residential_drag_preview(card, item_id)
		if _residential_dragging:
			_update_residential_drag_preview(pointer)
	elif event is InputEventScreenTouch:
		if event.pressed:
			_residential_drag_item_id = item_id
			_residential_dragging = false
			_residential_drag_start_position = pointer
			_residential_drag_pointer = pointer
		elif _residential_drag_item_id == item_id:
			var was_touch_dragging: bool = _residential_dragging
			var touch_drop_point: Vector2 = pointer
			if was_touch_dragging:
				_complete_residential_material_drop(home, item_id, required_amount, touch_drop_point)
			else:
				_clear_residential_drag_preview()
			_residential_drag_item_id = ""
	elif event is InputEventScreenDrag and _residential_drag_item_id == item_id:
		_residential_drag_pointer = pointer
		if not _residential_dragging and pointer.distance_to(_residential_drag_start_position) >= 14.0:
			_start_residential_drag_preview(card, item_id)
		if _residential_dragging:
			_update_residential_drag_preview(pointer)


func _start_residential_drag_preview(card: Button, item_id: String) -> void:
	if not is_instance_valid(residential_overlay):
		return
	if not is_instance_valid(card) or StorageManager.get_count(item_id) < int(card.get_meta("residential_required_amount", 1)):
		return
	_residential_dragging = true
	_residential_drag_item_id = item_id
	_residential_drag_source_card = card
	# Keep the Control alive for desktop gui_input while making its product artwork disappear.
	card.modulate.a = 0.0
	var source_icon: TextureRect = card.find_child("ResidentialMaterialArtwork", true, false) as TextureRect
	if not is_instance_valid(source_icon):
		return
	_residential_drag_preview = TextureRect.new()
	_residential_drag_preview.name = "ResidentialMaterialDragPreview"
	_residential_drag_preview.texture = source_icon.texture
	_residential_drag_preview.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	_residential_drag_preview.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	_residential_drag_preview.custom_minimum_size = Vector2(84, 84) * _ui_scale
	_residential_drag_preview.size = _residential_drag_preview.custom_minimum_size
	_residential_drag_preview.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_residential_drag_preview.z_index = 40
	_residential_drag_preview.rotation = -0.10
	_residential_drag_preview.scale = Vector2(1.08, 1.08)
	residential_overlay.add_child(_residential_drag_preview)
	_update_residential_drag_preview(_residential_drag_pointer)


func _update_residential_drag_preview(pointer: Vector2) -> void:
	if not is_instance_valid(_residential_drag_preview):
		return
	# Keep the artwork above the finger so the drop target remains visible.
	_residential_drag_preview.position = pointer - Vector2(_residential_drag_preview.size.x * 0.5, _residential_drag_preview.size.y + 28.0 * _ui_scale)
	_update_residential_drop_feedback(pointer)


func _clear_residential_drag_preview() -> void:
	if is_instance_valid(_residential_drag_preview):
		_residential_drag_preview.queue_free()
	_residential_drag_preview = null
	_residential_dragging = false
	_residential_drag_item_id = ""
	if is_instance_valid(_residential_drag_source_card):
		_residential_drag_source_card.modulate = Color.WHITE
		_residential_drag_source_card.visible = not bool(_residential_drag_source_card.get_meta("residential_material_delivered", false))
	_residential_drag_source_card = null
	if is_instance_valid(_residential_drop_highlight):
		_residential_drop_highlight.visible = false


func _complete_residential_material_drop(home: Building, item_id: String, required_amount: int, drop_point: Vector2) -> void:
	var camera: Camera3D = get_viewport().get_camera_3d()
	if not is_instance_valid(camera) or not is_instance_valid(home):
		_clear_residential_drag_preview()
		_residential_drag_item_id = ""
		return
	var home_point: Vector2 = camera.unproject_position(home.global_position + Vector3.UP * 0.8)
	if camera.is_position_behind(home.global_position) or drop_point.distance_to(home_point) > 150.0 * _ui_scale:
		_clear_residential_drag_preview()
		return
	var owned := StorageManager.get_count(item_id)
	if owned < required_amount:
		_clear_residential_drag_preview()
		_on_residential_material_pressed(home, item_id)
		return
	# A material can be delivered only once to this home's current upgrade plan.
	var delivered: Dictionary = home.get_meta("residential_delivered_materials", {}).duplicate(true)
	if bool(delivered.get(item_id, false)):
		_clear_residential_drag_preview()
		return
	delivered[item_id] = true
	home.set_meta("residential_delivered_materials", delivered)
	if is_instance_valid(_residential_drag_source_card):
		_residential_drag_source_card.set_meta("residential_material_delivered", true)
		_residential_drag_source_card.visible = false
	var requirements: Array = ProductionManager.get_upgrade_requirements(int(home.upgrade_stage), home.building_type)
	var all_delivered := not requirements.is_empty()
	for requirement in requirements:
		var required_id := str(requirement.get("item", ""))
		if required_id.is_empty() or not bool(delivered.get(required_id, false)):
			all_delivered = false
			break
	if all_delivered:
		# Keep the final delivery animation alive, then atomically consume the
		# complete bill of materials through Building.try_upgrade().
		if is_instance_valid(_residential_drag_preview):
			var final_delivery_tween := create_tween()
			final_delivery_tween.tween_property(_residential_drag_preview, "position", home_point - _residential_drag_preview.size * 0.5, 0.20).set_trans(Tween.TRANS_CUBIC).set_ease(Tween.EASE_OUT)
			final_delivery_tween.tween_callback(_clear_residential_drag_preview)
			final_delivery_tween.tween_callback(_finish_residential_material_delivery.bind(home))
		else:
			_clear_residential_drag_preview()
			_finish_residential_material_delivery(home)
		return
	if is_instance_valid(_residential_drag_preview):
		var delivery_tween := create_tween()
		delivery_tween.tween_property(_residential_drag_preview, "position", home_point - _residential_drag_preview.size * 0.5, 0.20).set_trans(Tween.TRANS_CUBIC).set_ease(Tween.EASE_OUT)
		delivery_tween.tween_callback(_clear_residential_drag_preview)
	else:
		_clear_residential_drag_preview()
	var delivery_status := residential_overlay.find_child("ResidentialPlanStatus", true, false) as Label
	if is_instance_valid(delivery_status):
		var delivered_count := delivered.size()
		delivery_status.text = "MATERIALS DELIVERED  %d / %d" % [delivered_count, requirements.size()]
		delivery_status.add_theme_color_override("font_color", Color("#8FE0A5"))
	if is_instance_valid(status_label):
		status_label.text = "%s delivered. Continue with the remaining materials." % CityDemandManager.get_item_name(item_id)


func _finish_residential_material_delivery(home: Building) -> void:
	if not is_instance_valid(home):
		return
	# The Building transaction validates and removes the entire BOM atomically.
	if home.try_upgrade():
		home.set_meta("residential_delivered_materials", {})
		_close_residential_panel()
		return
	home.set_meta("residential_delivered_materials", {})
	open_residential_panel(home)


func _residential_rewards_style() -> StyleBoxFlat:
	return _residential_floating_style()

func _residential_floating_style() -> StyleBoxFlat:
	var style := StyleBoxFlat.new()
	style.bg_color = Color(0.035, 0.065, 0.09, 0.80)
	style.border_color = Color(0.82, 0.91, 0.98, 0.20)
	style.set_border_width_all(1)
	style.set_corner_radius_all(12)
	style.shadow_color = Color(0.0, 0.0, 0.0, 0.38)
	style.shadow_size = 9
	style.shadow_offset = Vector2(0, 4)
	style.content_margin_left = 9
	style.content_margin_right = 9
	style.content_margin_top = 6
	style.content_margin_bottom = 6
	return style

func _set_residential_spotlight_darkness(value: float) -> void:
	if not is_instance_valid(_residential_spotlight):
		return
	var spotlight_material := _residential_spotlight.material as ShaderMaterial
	if is_instance_valid(spotlight_material):
		spotlight_material.set_shader_parameter("darkness", value)


func _residential_diamond_hit_style() -> StyleBoxFlat:
	var style := StyleBoxFlat.new()
	style.bg_color = Color(0, 0, 0, 0)
	style.set_border_width_all(0)
	style.content_margin_left = 0
	style.content_margin_right = 0
	style.content_margin_top = 0
	style.content_margin_bottom = 0
	return style

func _residential_tray_style() -> StyleBoxFlat:
	var style := StyleBoxFlat.new()
	style.bg_color = Color("#F4F8FA")
	style.border_color = Color("#D8B85D")
	style.set_border_width_all(2)
	style.set_corner_radius_all(20)
	style.shadow_color = Color(0.0, 0.0, 0.0, 0.34)
	style.shadow_size = 18
	style.shadow_offset = Vector2(0, 6)
	style.content_margin_left = 16
	style.content_margin_right = 16
	style.content_margin_top = 10
	style.content_margin_bottom = 10
	return style


func _residential_material_style(ready: bool, hovered: bool = false, pressed: bool = false) -> StyleBoxFlat:
	var style := StyleBoxFlat.new()
	style.bg_color = Color("#36566A") if not ready else Color("#315C4B")
	if hovered:
		style.bg_color = Color("#47758D")
	if pressed:
		style.bg_color = Color("#243E50")
	style.border_color = Color("#8EB4C8") if not ready else Color("#8AD7A1")
	style.set_border_width_all(2)
	style.set_corner_radius_all(13)
	style.content_margin_left = 6
	style.content_margin_right = 6
	style.content_margin_top = 5
	style.content_margin_bottom = 5
	return style


func _upgrade_residential_from_panel(building: Building) -> void:
	if not is_instance_valid(building) or _residential_building != building or not is_instance_valid(residential_overlay):
		return
	if building.try_upgrade():
		_close_residential_panel()
		return
	var reason := building.get_residential_upgrade_block_reason()
	var missing: Array[String] = []
	for requirement in ProductionManager.get_upgrade_requirements(int(building.upgrade_stage), building.building_type):
		var item_id := str(requirement.get("item", ""))
		var required := int(requirement.get("amount", 0))
		var shortfall := maxi(0, required - StorageManager.get_count(item_id))
		if shortfall > 0:
			missing.append("%s ×%d" % [CityDemandManager.get_item_name(item_id), shortfall])
	if not missing.is_empty():
		reason = "Missing residential upgrade materials: " + ", ".join(missing)
	_show_unlock_advisor(str(building.definition.get("name", "Home")), reason if not reason.is_empty() else "The residential upgrade could not be completed.", "Produce or collect the missing materials in City Storage, or restore the connected road, then try again.")


func _cancel_residential_upgrade_from_panel(building: Building) -> void:
	if not is_instance_valid(building) or _residential_building != building or not is_instance_valid(residential_overlay):
		return
	var refund_total := 0
	for item_id in building.upgrade_reserved_bom:
		refund_total += maxi(0, int(building.upgrade_reserved_bom[item_id]))
	if refund_total > StorageManager.get_free():
		_show_unlock_advisor(str(building.definition.get("name", "Home upgrade")), "Canceling this upgrade returns %d materials, but City Storage has only %d free slots." % [refund_total, StorageManager.get_free()], "Free at least %d City Storage slots, then tap CANCEL UPGRADE again." % (refund_total - StorageManager.get_free()))
		return
	if not building.cancel_upgrade():
		_show_unlock_advisor(str(building.definition.get("name", "Home upgrade")), "The residential upgrade cancellation transaction could not be completed.", "Check the reserved material refund and available City Storage, then retry.")
		return
	if is_instance_valid(status_label):
		status_label.text = "Residential upgrade canceled. Materials were refunded."
	open_residential_panel(building)


func _open_epic_project_panel(building: Building) -> void:
	if not is_instance_valid(building) or _residential_building != building or not is_instance_valid(residential_overlay):
		return
	_close_residential_panel()
	_close_epic_project_panel()
	_epic_panel_building = building
	epic_project_overlay = Control.new()
	epic_project_overlay.name = "EpicProjectOverlay"
	epic_project_overlay.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	epic_project_overlay.z_index = 130
	epic_project_overlay.mouse_filter = Control.MOUSE_FILTER_STOP
	add_child(epic_project_overlay)
	var shade := ColorRect.new()
	shade.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	shade.color = Color(0.015, 0.025, 0.035, 0.68)
	epic_project_overlay.add_child(shade)
	var viewport_size := get_viewport().get_visible_rect().size
	var width := minf(900.0 * _ui_scale, viewport_size.x * 0.96)
	var height := minf(770.0 * _ui_scale, viewport_size.y * 0.94)
	var panel := PanelContainer.new()
	panel.name = "EpicProjectPanel"
	panel.anchor_left = 0.5
	panel.anchor_right = 0.5
	panel.anchor_top = 0.5
	panel.anchor_bottom = 0.5
	panel.offset_left = -width * 0.5
	panel.offset_right = width * 0.5
	panel.offset_top = -height * 0.5
	panel.offset_bottom = height * 0.5
	panel.add_theme_stylebox_override("panel", _city_panel_style())
	epic_project_overlay.add_child(panel)
	var layout := VBoxContainer.new()
	layout.add_theme_constant_override("separation", 9)
	panel.add_child(layout)
	_city_panel_heading(layout, "EPIC PROJECTS", _close_epic_project_panel)
	var subtitle := Label.new()
	subtitle.text = str(building.definition.get("name", "Residential Building"))
	subtitle.add_theme_font_size_override("font_size", _popup_font_size(19))
	subtitle.add_theme_color_override("font_color", Color("#24485B"))
	layout.add_child(subtitle)

	if building.is_epic_building:
		var tier_names: Array[String] = ["", "BRONZE · TURTLE", "SILVER · LLAMA", "GOLD · CHEETAH"]
		var tier_name: String = tier_names[clampi(building.epic_tier, 1, 3)]
		var tier_label := Label.new()
		tier_label.text = "EPIC BUILDING  ·  " + tier_name
		tier_label.add_theme_font_size_override("font_size", _popup_font_size(18))
		tier_label.add_theme_color_override("font_color", Color("#A87522"))
		layout.add_child(tier_label)
		var parts := Label.new()
		parts.text = "TOKEN PARTS  ·  %d" % EpicProjectManager.get_token_part_count(["", "bronze", "silver", "gold"][clampi(building.epic_tier, 1, 3)])
		layout.add_child(parts)
		var entry: Dictionary = EpicProjectManager.epic_buildings.get(building.building_id, {})
		var next_collect := int(entry.get("next_token_part_unix", 0))
		var remaining := maxi(0, next_collect - int(Time.get_unix_time_from_system()))
		var collect_status := Label.new()
		collect_status.text = "NEXT TOKEN PART  ·  READY" if remaining <= 0 else "NEXT TOKEN PART  ·  %s" % _format_clock_duration(remaining)
		layout.add_child(collect_status)
		var collect := Button.new()
		collect.name = "CollectEpicTokenPart"
		collect.text = "COLLECT TOKEN PART"
		collect.disabled = false
		collect.custom_minimum_size.y = 44 * _ui_scale
		collect.pressed.connect(_collect_epic_token_part.bind(building))
		layout.add_child(collect)
		return

	var active: Dictionary = EpicProjectManager.active_project
	if active.is_empty():
		var reason := EpicProjectManager.get_start_block_reason(building)
		var explanation := Label.new()
		explanation.text = reason if not reason.is_empty() else "A 24-hour community project converts this fully upgraded home into an Epic Building. Contribute items through specialization tasks to earn project points."
		explanation.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		layout.add_child(explanation)
		var start := Button.new()
		start.name = "StartEpicProject"
		start.text = "START 24-HOUR EPIC PROJECT"
		start.disabled = GameManager.level < EpicProjectManager.PROJECT_UNLOCK_LEVEL
		start.custom_minimum_size.y = 46 * _ui_scale
		start.pressed.connect(_start_epic_project_from_panel.bind(building))
		layout.add_child(start)
		return

	if str(active.get("building_id", "")) != building.building_id:
		var busy := Label.new()
		busy.text = "Another Epic Project is already active. Only one project can run at a time."
		busy.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		layout.add_child(busy)
		return

	var points := int(active.get("points", 0))
	var tier := str(active.get("tier", "none")).to_upper()
	var project_status := Label.new()
	project_status.text = "EPIC POINTS  ·  %d / 200  ·  %s" % [points, tier]
	project_status.add_theme_font_size_override("font_size", _popup_font_size(17))
	project_status.add_theme_color_override("font_color", Color("#A87522"))
	layout.add_child(project_status)
	var progress := ProgressBar.new()
	progress.name = "EpicProjectProgress"
	progress.min_value = 0
	progress.max_value = 200
	progress.value = clampi(points, 0, 200)
	progress.show_percentage = false
	progress.custom_minimum_size.y = 12 * _ui_scale
	layout.add_child(progress)
	var finished := bool(active.get("finished", false))
	if finished:
		var finish_label := Label.new()
		finish_label.text = "PROJECT COMPLETE · " + tier
		finish_label.add_theme_color_override("font_color", Color("#34734D") if tier != "NONE" else Color("#A13F35"))
		layout.add_child(finish_label)
		var finish_button := Button.new()
		finish_button.name = "FinishEpicProject"
		finish_button.custom_minimum_size.y = 46 * _ui_scale
		if tier == "NONE":
			finish_button.text = "CLOSE · NO EPIC TIER EARNED"
			finish_button.pressed.connect(_dismiss_epic_project_from_panel.bind(building))
		else:
			finish_button.text = "UPGRADE TO EPIC BUILDING"
			finish_button.pressed.connect(_claim_epic_project_from_panel.bind(building))
		layout.add_child(finish_button)
		return

	var remaining_label := Label.new()
	remaining_label.text = "TIME REMAINING  ·  %s" % _format_clock_duration(EpicProjectManager.get_project_remaining_seconds())
	layout.add_child(remaining_label)
	var task_scroll := ScrollContainer.new()
	task_scroll.name = "EpicTaskScroll"
	task_scroll.size_flags_vertical = Control.SIZE_EXPAND_FILL
	task_scroll.custom_minimum_size.y = 220 * _ui_scale
	layout.add_child(task_scroll)
	var task_list := VBoxContainer.new()
	task_list.add_theme_constant_override("separation", 6)
	task_scroll.add_child(task_list)
	for task in active.get("tasks", []):
		var task_row := HBoxContainer.new()
		task_row.add_theme_constant_override("separation", 8)
		task_list.add_child(task_row)
		var item_id := str(task.get("item_id", ""))
		var amount := int(task.get("amount", 0))
		var points_value := int(task.get("points", 0))
		task_row.add_child(Icons.make_item_icon("raw" if ProductionManager.raw_materials.has(item_id) else "crafted", item_id, Vector2(38, 38) * _ui_scale))
		var task_label := Label.new()
		task_label.text = "%s × %d  ·  +%d EPIC POINTS" % [CityDemandManager.get_item_name(item_id), amount, points_value]
		task_label.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		task_label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		task_row.add_child(task_label)
		var contribute := Button.new()
		contribute.name = "EpicTaskContribute_" + str(task.get("id", ""))
		contribute.text = "CONTRIBUTE"
		contribute.disabled = false
		contribute.pressed.connect(_contribute_epic_task_from_panel.bind(str(task.get("id", "")), building))
		task_row.add_child(contribute)

func _start_epic_project_from_panel(building: Building) -> void:
	if not is_instance_valid(building):
		return
	if GameManager.level < EpicProjectManager.PROJECT_UNLOCK_LEVEL:
		_show_unlock_advisor("Epic Projects", "Epic Projects unlock at Mayor Level %d; your current Level is %d." % [EpicProjectManager.PROJECT_UNLOCK_LEVEL, GameManager.level], "Earn XP to reach the required Mayor Level.")
		return
	if not EpicProjectManager.start_project(building.building_id):
		var reason := EpicProjectManager.get_start_block_reason(building)
		_show_unlock_advisor("Epic Project · " + str(building.definition.get("name", "Home")), reason, "Complete the listed prerequisite, then start the Epic Project again.")

func _contribute_epic_task_from_panel(task_id: String, building: Node3D) -> void:
	var task: Dictionary = {}
	for candidate in EpicProjectManager.active_project.get("tasks", []):
		if str(candidate.get("id", "")) == task_id:
			task = candidate
			break
	if task.is_empty():
		_show_unlock_advisor("Epic Project contribution", "This task is no longer active.", "Refresh the Epic Project panel and select a current task.")
		return
	var item_id := str(task.get("item_id", ""))
	var amount := maxi(0, int(task.get("amount", 0)))
	var available := StorageManager.get_count(item_id)
	if available < amount:
		_show_unlock_advisor(CityDemandManager.get_item_name(item_id), "Epic contribution requires %d units; City Storage has %d, so %d more are needed." % [amount, available, amount - available], "Produce or collect the missing items into City Storage, then tap CONTRIBUTE again.")
		return
	if not EpicProjectManager.contribute_to_task(task_id):
		_show_unlock_advisor("Epic Project contribution", "The task could not accept this contribution. Its specialization building may no longer be completed or the project may have finished.", "Refresh the Epic Project panel and verify the active project and task status.")

func _claim_epic_project_from_panel(_building: Building) -> void:
	EpicProjectManager.claim_project()

func _dismiss_epic_project_from_panel(_building: Building) -> void:
	EpicProjectManager.dismiss_finished_project()

func _collect_epic_token_part(building: Building) -> void:
	if not is_instance_valid(building):
		return
	if not EpicProjectManager.collect_token_part(building.building_id):
		var entry: Dictionary = EpicProjectManager.epic_buildings.get(building.building_id, {})
		var next_collect := int(entry.get("next_token_part_unix", 0))
		var remaining := maxi(0, next_collect - int(Time.get_unix_time_from_system()))
		_show_unlock_advisor("Epic token part", "The next token part is not ready yet. Remaining time: %s." % _format_clock_duration(remaining), "Wait for the timer to finish, then tap COLLECT TOKEN PART again.")

func _on_epic_project_state_changed() -> void:
	if is_instance_valid(epic_project_overlay) and is_instance_valid(_epic_panel_building):
		_open_epic_project_panel(_epic_panel_building)

func _close_epic_project_panel() -> void:
	_restore_camera_focus()
	if is_instance_valid(epic_project_overlay):
		epic_project_overlay.queue_free()
	epic_project_overlay = null
	_epic_panel_building = null

func _get_residential_utility_load_preview(building: Building) -> String:
	if not is_instance_valid(building):
		return ""
	var utility_profiles: Array[Dictionary] = [
		{"key":"power", "label":"Power"},
		{"key":"water", "label":"Water"},
		{"key":"sewage", "label":"Sewage"},
		{"key":"waste", "label":"Waste"}
	]
	var load_parts: Array[String] = []
	for profile in utility_profiles:
		var utility_key := str(profile.key)
		var current_load := ServiceManager.get_home_utility_demand(building, utility_key)
		# Residential level currently gates service coverage but does not scale
		# the catalog-defined per-home utility demand.
		var after_upgrade_load := current_load
		if current_load > 0:
			load_parts.append("%s %d → %d" % [str(profile.label), current_load, after_upgrade_load])
	var summary := "UTILITY LOAD (CURRENT → AFTER)"
	if load_parts.is_empty():
		summary += " · No household utility demand is unlocked at this Mayor Level."
	else:
		summary += " · " + "  |  ".join(load_parts)
	return summary + "\nPer-home utility demand remains constant across residential stages in current Mshin rules."


func _close_residential_panel() -> void:
	if _residential_navigation_transitioning and not _residential_navigation_rebuilding:
		return
	if is_instance_valid(_residential_expanded_panel):
		if is_instance_valid(_residential_detail_tween):
			_residential_detail_tween.kill()
		_restore_residential_detail_panel()
	_set_residential_focus_mode(false)
	_set_residential_spotlight_darkness(0.0)
	_residential_spotlight = null
	_residential_title_panel = null
	_residential_service_panel = null
	_residential_rewards_panel = null
	_residential_navigation_container = null
	_residential_navigation_buttons.clear()
	_residential_navigation_label = null
	_residential_navigation_buildings.clear()
	if not _residential_navigation_rebuilding:
		_restore_camera_focus()
	_residential_building = null
	_residential_drag_item_id = ""
	_residential_touch_drag_active = false
	_residential_touch_drag_index = -1
	_residential_touch_drag_card = null
	_residential_touch_drag_home = null
	_residential_touch_drag_item_id = ""
	_residential_touch_drag_required_amount = 0
	_clear_residential_drag_preview()
	_residential_material_cards.clear()
	_residential_orbit_buttons.clear()
	if is_instance_valid(_residential_world_orbit):
		_residential_world_orbit.queue_free()
	_residential_world_orbit = null
	for city_building in BuildManager.buildings.values():
		if is_instance_valid(city_building) and str(city_building.definition.get("category", "")) == "residential":
			city_building.set_residential_plan_selected(false)
	if is_instance_valid(residential_overlay):
		residential_overlay.queue_free()
	residential_overlay = null

func _on_storage_pressed() -> void:
	BuildManager.cancel_placement()
	_show_storage_panel()

func _show_storage_panel() -> void:
	_close_storage_panel()
	var viewport_size := get_viewport().get_visible_rect().size
	storage_overlay = Control.new()
	storage_overlay.name = "StorageOverlay"
	storage_overlay.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	storage_overlay.z_index = 100
	storage_overlay.mouse_filter = Control.MOUSE_FILTER_STOP
	add_child(storage_overlay)

	var shade := ColorRect.new()
	shade.name = "StorageBackdrop"
	shade.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	shade.color = Color(0.015, 0.025, 0.035, 0.70)
	shade.mouse_filter = Control.MOUSE_FILTER_STOP
	storage_overlay.add_child(shade)

	var panel_width := minf(620.0 * _ui_scale, viewport_size.x * 0.92)
	var panel_height := minf(680.0 * _ui_scale, viewport_size.y * 0.92)
	storage_panel = PanelContainer.new()
	storage_panel.name = "CityStoragePanel"
	storage_panel.anchor_left = 0.5
	storage_panel.anchor_right = 0.5
	storage_panel.anchor_top = 0.5
	storage_panel.anchor_bottom = 0.5
	storage_panel.offset_left = -panel_width * 0.5
	storage_panel.offset_right = panel_width * 0.5
	storage_panel.offset_top = -panel_height * 0.5
	storage_panel.offset_bottom = panel_height * 0.5
	storage_panel.z_index = 1
	storage_panel.mouse_filter = Control.MOUSE_FILTER_STOP
	storage_panel.add_theme_stylebox_override("panel", _city_panel_style())
	storage_overlay.add_child(storage_panel)

	var layout := VBoxContainer.new()
	layout.name = "StorageLayout"
	layout.add_theme_constant_override("separation", 12)
	storage_panel.add_child(layout)

	var heading := HBoxContainer.new()
	heading.name = "StorageHeading"
	heading.add_theme_constant_override("separation", 8)
	layout.add_child(heading)
	var storage_icon := Icons.make_icon("storage", Vector2(62, 62) * _ui_scale)
	storage_icon.name = "StorageHeaderIcon"
	heading.add_child(storage_icon)
	var title := Label.new()
	title.name = "StorageTitle"
	title.text = "City Storage"
	title.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	title.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	title.add_theme_font_size_override("font_size", _popup_font_size(27))
	title.add_theme_color_override("font_color", Color("#172330"))
	title.add_theme_color_override("font_outline_color", Color.WHITE)
	title.add_theme_constant_override("outline_size", 5)
	heading.add_child(title)
	var close := Button.new()
	close.name = "StorageClose"
	close.text = "×"
	close.custom_minimum_size = Vector2(46, 46) * _ui_scale
	close.add_theme_font_size_override("font_size", _popup_font_size(40))
	close.add_theme_color_override("font_color", Color("#123B59"))
	close.add_theme_stylebox_override("normal", _toolbar_style(Color("#39A8E8"), Color("#8BD5FF")))
	close.add_theme_stylebox_override("hover", _toolbar_style(Color("#65C3F3"), Color.WHITE))
	close.add_theme_stylebox_override("pressed", _toolbar_style(Color("#2386C5"), Color("#D9F2FF")))
	close.pressed.connect(_close_storage_panel)
	heading.add_child(close)

	var capacity_wrap := Control.new()
	capacity_wrap.name = "StorageCapacityWrap"
	capacity_wrap.custom_minimum_size = Vector2(0, 48) * _ui_scale
	layout.add_child(capacity_wrap)
	var capacity_bar := ProgressBar.new()
	capacity_bar.name = "StorageCapacityBar"
	capacity_bar.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	capacity_bar.min_value = 0
	capacity_bar.max_value = maxi(1, StorageManager.capacity)
	capacity_bar.value = StorageManager.get_used()
	capacity_bar.show_percentage = false
	capacity_bar.add_theme_stylebox_override("background", _toolbar_style(Color("#BCE5F8"), Color("#D5F0FC")))
	capacity_bar.add_theme_stylebox_override("fill", _toolbar_style(Color("#FFB52E"), Color("#FFD36A")))
	capacity_wrap.add_child(capacity_bar)
	var capacity_label := Label.new()
	capacity_label.name = "StorageCapacity"
	capacity_label.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	capacity_label.text = "%d/%d" % [StorageManager.get_used(), StorageManager.capacity]
	capacity_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	capacity_label.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	capacity_label.add_theme_font_size_override("font_size", _popup_font_size(23))
	capacity_label.add_theme_color_override("font_color", Color("#172330"))
	capacity_label.add_theme_color_override("font_outline_color", Color.WHITE)
	capacity_label.add_theme_constant_override("outline_size", 4)
	capacity_wrap.add_child(capacity_label)

	var divider := HSeparator.new()
	divider.name = "StorageDivider"
	divider.add_theme_color_override("separator", Color("#C8DFEC"))
	layout.add_child(divider)

	var scroll := ScrollContainer.new()
	scroll.name = "StorageItemsScroll"
	scroll.size_flags_vertical = Control.SIZE_EXPAND_FILL
	scroll.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	scroll.vertical_scroll_mode = ScrollContainer.SCROLL_MODE_AUTO
	layout.add_child(scroll)
	var content := VBoxContainer.new()
	content.name = "StorageScrollableContent"
	content.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	content.add_theme_constant_override("separation", 10)
	scroll.add_child(content)
	var grid := GridContainer.new()
	grid.name = "StorageItemsGrid"
	grid.columns = 2
	grid.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	grid.add_theme_constant_override("h_separation", 8)
	grid.add_theme_constant_override("v_separation", 12)
	content.add_child(grid)

	var special_heading := Label.new()
	special_heading.name = "StorageSpecialItemsHeading"
	special_heading.text = "STORAGE SPECIAL ITEMS · 18 SIMCASH EACH"
	special_heading.add_theme_font_size_override("font_size", _popup_font_size(17))
	special_heading.add_theme_color_override("font_color", Color("#28799C"))
	content.add_child(special_heading)
	for item_id in StorageManager.STORAGE_ITEM_IDS:
		var item_row := HBoxContainer.new()
		item_row.name = "StorageSpecialItem_" + item_id
		content.add_child(item_row)
		var item_label := Label.new()
		item_label.name = "StorageSpecialItemCount_" + item_id
		item_label.text = "%s  ×%d" % [str(StorageManager.item_definitions.get(item_id, {}).get("name", item_id)), StorageManager.get_count(item_id)]
		item_label.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		item_label.add_theme_font_size_override("font_size", _popup_font_size(15))
		item_label.add_theme_color_override("font_color", Color("#243B4A"))
		item_label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		item_row.custom_minimum_size.y = 42.0 * _ui_scale
		item_row.add_child(item_label)
		var buy_item := Button.new()
		buy_item.name = "Buy_" + item_id
		buy_item.text = "BUY · 18"
		buy_item.custom_minimum_size = Vector2(112, 42) * _ui_scale
		buy_item.disabled = GameManager.level < StorageManager.STORAGE_UNLOCK_LEVEL
		buy_item.pressed.connect(_on_buy_storage_special_item.bind(item_id))
		buy_item.add_theme_font_size_override("font_size", _popup_font_size(14))
		buy_item.add_theme_color_override("font_color", Color("#17344A"))
		buy_item.add_theme_color_override("font_disabled_color", Color("#647987"))
		buy_item.add_theme_stylebox_override("disabled", _toolbar_style(Color("#DCE5EA"), Color("#B9C9D2")))
		item_row.add_child(buy_item)
	var required_each := StorageManager.get_next_storage_upgrade_requirement()
	var requirement := Label.new()
	requirement.name = "StorageUpgradeRequirement"
	requirement.text = "Next upgrade: +5 capacity · %d of each Storage Bar, Lock and Camera" % required_each
	requirement.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	requirement.add_theme_font_size_override("font_size", _popup_font_size(14))
	requirement.add_theme_color_override("font_color", Color("#29495B"))
	content.add_child(requirement)
	var upgrade := Button.new()
	upgrade.name = "ConfirmStorageSpecialItemUpgrade"
	upgrade.text = "CONFIRM CAPACITY UPGRADE (+5)"
	upgrade.custom_minimum_size.y = 54 * _ui_scale
	upgrade.add_theme_font_size_override("font_size", _popup_font_size(19))
	upgrade.add_theme_stylebox_override("normal", _toolbar_style(Color("#83D900"), Color("#B7F44C")))
	upgrade.disabled = GameManager.level < StorageManager.STORAGE_UNLOCK_LEVEL or StorageManager.capacity >= StorageManager.STORAGE_MAX_CAPACITY
	upgrade.pressed.connect(_on_storage_capacity_upgrade_pressed)
	content.add_child(upgrade)
	_refresh_storage_panel()


func _on_buy_storage_special_item(item_id: String) -> void:
	var result := EconomyManager.buy_special_item_with_simcash(item_id, StorageManager.STORAGE_ITEM_SIMCASH_PRICE, StorageManager.STORAGE_UNLOCK_LEVEL)
	if not bool(result.get("success", false)):
		var reason := str(result.get("reason", "unknown"))
		var message := "The City Storage is full. Free at least one slot before buying this item." if reason == "warehouse_capacity" else ("This item costs %d SimCash; your current balance is %d." % [int(result.get("cost", StorageManager.STORAGE_ITEM_SIMCASH_PRICE)), EconomyManager.sim_cash] if reason == "insufficient_simcash" else ("This item unlocks at Mayor Level %d." % int(result.get("unlock_level", StorageManager.STORAGE_UNLOCK_LEVEL)) if reason == "item_locked" else "The special item purchase could not be completed: %s." % reason))
		_show_unlock_advisor(str(StorageManager.item_definitions.get(item_id, {}).get("name", item_id)), message, "Resolve the requirement above, then tap BUY again.")
		return
	SaveManager.save_game()
	_show_storage_panel()

func _on_storage_capacity_upgrade_pressed() -> void:
	var result := StorageManager.upgrade_storage_with_items()
	if not bool(result.get("success", false)):
		var reason := str(result.get("reason", "unknown"))
		var required_each := int(result.get("required_each", StorageManager.get_next_storage_upgrade_requirement()))
		var missing: Array[String] = []
		for item_id in StorageManager.STORAGE_ITEM_IDS:
			var shortfall := maxi(0, required_each - StorageManager.get_count(str(item_id)))
			if shortfall > 0:
				missing.append("%s ×%d" % [str(StorageManager.item_definitions.get(str(item_id), {}).get("name", item_id)), shortfall])
		var message := "Missing upgrade items: " + ", ".join(missing) if not missing.is_empty() else ("Storage upgrades unlock at Mayor Level %d." % StorageManager.STORAGE_UNLOCK_LEVEL if reason == "storage_upgrade_locked" else ("City Storage is already at maximum capacity." if reason == "storage_capacity_maximum" else "The storage upgrade could not be completed: %s." % reason))
		_show_unlock_advisor("City Storage capacity", message, "Collect the missing Storage Bars, Locks and Cameras, then tap CONFIRM CAPACITY UPGRADE.")
		return
	SaveManager.save_game()
	status_label.text = "Storage expanded to %d slots." % StorageManager.capacity
	_show_storage_panel()


func _refresh_storage_panel() -> void:
	if not is_instance_valid(storage_panel):
		return
	var used := StorageManager.get_used()
	var capacity_label := storage_panel.find_child("StorageCapacity", true, false) as Label
	if capacity_label:
		capacity_label.text = "%d/%d" % [used, StorageManager.capacity]
	var capacity_bar := storage_panel.find_child("StorageCapacityBar", true, false) as ProgressBar
	if capacity_bar:
		capacity_bar.max_value = maxi(1, StorageManager.capacity)
		capacity_bar.value = used
	var grid := storage_panel.find_child("StorageItemsGrid", true, false) as GridContainer
	if grid == null:
		return
	for child in grid.get_children():
		grid.remove_child(child)
		child.queue_free()
	for item_id in StorageManager.STORAGE_ITEM_IDS:
		var special_label := storage_panel.find_child("StorageSpecialItemCount_" + str(item_id), true, false) as Label
		if is_instance_valid(special_label):
			special_label.text = "%s  ×%d" % [str(StorageManager.item_definitions.get(item_id, {}).get("name", item_id)), StorageManager.get_count(str(item_id))]
		var buy_button := storage_panel.find_child("Buy_" + str(item_id), true, false) as Button
		if is_instance_valid(buy_button):
			buy_button.disabled = GameManager.level < StorageManager.STORAGE_UNLOCK_LEVEL or StorageManager.get_free() < 1 or EconomyManager.sim_cash < StorageManager.STORAGE_ITEM_SIMCASH_PRICE
	var required_each := StorageManager.get_next_storage_upgrade_requirement()
	var requirement_label := storage_panel.find_child("StorageUpgradeRequirement", true, false) as Label
	if is_instance_valid(requirement_label):
		requirement_label.text = "Next upgrade: +5 capacity · %d of each Storage Bar, Lock and Camera" % required_each
	var upgrade_button := storage_panel.find_child("ConfirmStorageSpecialItemUpgrade", true, false) as Button
	if is_instance_valid(upgrade_button):
		upgrade_button.disabled = not StorageManager.can_upgrade_storage_with_items()
		upgrade_button.tooltip_text = "Collect %d of each Storage Bar, Storage Lock and Storage Camera to upgrade." % required_each
	var special_heading := storage_panel.find_child("StorageSpecialItemsHeading", true, false) as Label
	if is_instance_valid(special_heading):
		special_heading.text = "STORAGE SPECIAL ITEMS · %d SIMCASH EACH" % StorageManager.STORAGE_ITEM_SIMCASH_PRICE
	var items := StorageManager.get_all_items()
	if items.is_empty():
		var empty_label := Label.new()
		empty_label.name = "StorageEmptyState"
		empty_label.text = "Your City Storage is empty."
		empty_label.custom_minimum_size = Vector2(0, 120) * _ui_scale
		empty_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		empty_label.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
		empty_label.add_theme_font_size_override("font_size", _popup_font_size(22))
		empty_label.add_theme_color_override("font_color", Color("#526C7C"))
		grid.add_child(empty_label)
		return
	var ids: Array = items.keys()
	ids.sort()
	for item_id in ids:
		var item_key := str(item_id)
		var definition: Dictionary = StorageManager.item_definitions.get(item_key, {})
		var item_name := str(definition.get("name", item_key.capitalize()))
		var item_category := str(definition.get("type", "crafted"))
		var item_cell := Control.new()
		item_cell.name = "StorageItem_" + item_key
		item_cell.custom_minimum_size = Vector2(180, 100) * _ui_scale
		item_cell.tooltip_text = item_name
		grid.add_child(item_cell)
		var item_row := HBoxContainer.new()
		item_row.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
		item_row.alignment = BoxContainer.ALIGNMENT_CENTER
		item_row.add_theme_constant_override("separation", 3)
		item_cell.add_child(item_row)
		var item_icon := Icons.make_item_icon(item_category, item_key, Vector2(78, 78) * _ui_scale)
		item_icon.name = "StorageItemIcon"
		item_row.add_child(item_icon)
		var count_label := Label.new()
		count_label.name = "StorageItemCount"
		count_label.text = str(int(items[item_id]))
		count_label.custom_minimum_size.x = 30 * _ui_scale
		count_label.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
		count_label.add_theme_font_size_override("font_size", _popup_font_size(25))
		count_label.add_theme_color_override("font_color", Color("#101820"))
		count_label.add_theme_color_override("font_outline_color", Color.WHITE)
		count_label.add_theme_constant_override("outline_size", 2)
		item_row.add_child(count_label)


func _close_storage_panel() -> void:
	if is_instance_valid(storage_overlay):
		storage_overlay.queue_free()
	storage_overlay = null
	storage_panel = null

func open_trade_panel(tab: String = "depot") -> void:
	BuildManager.cancel_placement()
	_show_trade_panel(tab)

func _close_trade_panel() -> void:
	_restore_camera_focus()
	if is_instance_valid(trade_overlay):
		trade_overlay.queue_free()
	trade_overlay = null
	trade_panel = null

func _show_trade_panel(tab: String = "depot") -> void:
	_close_trade_panel()
	var viewport_size := get_viewport().get_visible_rect().size
	trade_overlay = Control.new()
	trade_overlay.name = "TradeOverlay"
	trade_overlay.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	trade_overlay.z_index = 110
	trade_overlay.mouse_filter = Control.MOUSE_FILTER_STOP
	add_child(trade_overlay)

	var backdrop := ColorRect.new()
	backdrop.name = "TradeBackdrop"
	backdrop.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	backdrop.color = Color(0.015, 0.025, 0.035, 0.42)
	backdrop.mouse_filter = Control.MOUSE_FILTER_STOP
	trade_overlay.add_child(backdrop)

	var panel_width := minf(920.0 * _ui_scale, viewport_size.x * 0.96)
	var panel_height := minf(790.0 * _ui_scale, viewport_size.y * 0.94)
	trade_panel = PanelContainer.new()
	trade_panel.name = "TradePanel"
	trade_panel.anchor_left = 0.5
	trade_panel.anchor_right = 0.5
	trade_panel.anchor_top = 0.5
	trade_panel.anchor_bottom = 0.5
	trade_panel.offset_left = -panel_width * 0.5
	trade_panel.offset_right = panel_width * 0.5
	trade_panel.offset_top = -panel_height * 0.5
	trade_panel.offset_bottom = panel_height * 0.5
	trade_panel.mouse_filter = Control.MOUSE_FILTER_STOP
	trade_panel.add_theme_stylebox_override("panel", _city_panel_style())
	trade_overlay.add_child(trade_panel)

	var layout := VBoxContainer.new()
	layout.name = "TradeLayout"
	layout.add_theme_constant_override("separation", 10)
	trade_panel.add_child(layout)

	var heading := HBoxContainer.new()
	layout.add_child(heading)
	var title := Label.new()
	title.text = "City Trade"
	title.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	title.add_theme_font_size_override("font_size", _popup_font_size(26))
	title.add_theme_color_override("font_color", Color("#172330"))
	heading.add_child(title)
	var close := Button.new()
	close.name = "TradeClose"
	close.text = "×"
	close.custom_minimum_size = Vector2(44, 44) * _ui_scale
	close.add_theme_font_size_override("font_size", _popup_font_size(32))
	close.pressed.connect(_close_trade_panel)
	heading.add_child(close)

	var tabs := HBoxContainer.new()
	tabs.add_theme_constant_override("separation", 8)
	layout.add_child(tabs)
	var depot_tab := Button.new()
	depot_tab.name = "TradeDepotTab"
	depot_tab.text = "TRADE DEPOT"
	depot_tab.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	depot_tab.pressed.connect(_show_trade_panel.bind("depot"))
	tabs.add_child(depot_tab)
	var market_tab := Button.new()
	market_tab.name = "GlobalMarketTab"
	market_tab.text = "GLOBAL TRADE"
	market_tab.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	market_tab.pressed.connect(_show_trade_panel.bind("market"))
	tabs.add_child(market_tab)
	var ship_tab := Button.new()
	ship_tab.name = "CargoShipTab"
	ship_tab.text = "CARGO SHIP"
	ship_tab.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	ship_tab.pressed.connect(_show_trade_panel.bind("ship"))
	tabs.add_child(ship_tab)
	var regional_tab := Button.new()
	regional_tab.name = "RegionalTradeTab"
	regional_tab.text = "REGIONAL"
	regional_tab.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	regional_tab.pressed.connect(_show_trade_panel.bind("regional"))
	tabs.add_child(regional_tab)

	var players_tab := Button.new()
	players_tab.name = "PlayerMarketTab"
	players_tab.text = "PLAYER MARKET"
	players_tab.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	players_tab.pressed.connect(_show_trade_panel.bind("players"))
	tabs.add_child(players_tab)

	var scroll := ScrollContainer.new()
	scroll.name = "TradeContentScroll"
	scroll.size_flags_vertical = Control.SIZE_EXPAND_FILL
	scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	layout.add_child(scroll)
	var body := VBoxContainer.new()
	body.name = "TradeContent"
	body.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	body.add_theme_constant_override("separation", 8)
	scroll.add_child(body)

	_trade_active_tab = tab if tab in ["depot", "market", "ship", "regional", "players"] else "depot"
	if _trade_active_tab == "market":
		market_tab.add_theme_stylebox_override("normal", _catalog_action_style())
	elif _trade_active_tab == "ship":
		ship_tab.add_theme_stylebox_override("normal", _catalog_action_style())
	elif _trade_active_tab == "regional":
		regional_tab.add_theme_stylebox_override("normal", _catalog_action_style())
	elif _trade_active_tab == "players":
		players_tab.add_theme_stylebox_override("normal", _catalog_action_style())
	else:
		depot_tab.add_theme_stylebox_override("normal", _catalog_action_style())
	_refresh_trade_panel_content()
	if _trade_active_tab == "players":
		call_deferred("_refresh_player_market")

func _refresh_trade_panel_content() -> void:
	if not is_instance_valid(trade_panel):
		return
	var body := trade_panel.find_child("TradeContent", true, false) as VBoxContainer
	if body == null:
		return
	for child in body.get_children():
		body.remove_child(child)
		child.queue_free()
	if _trade_active_tab == "market":
		_build_global_trade_content(body)
	elif _trade_active_tab == "ship":
		_build_cargo_ship_content(body)
	elif _trade_active_tab == "regional":
		_build_regional_trade_content(body)
	elif _trade_active_tab == "players":
		_build_player_market_content(body)
	else:
		_build_trade_depot_content(body)

func _on_trade_state_changed() -> void:
	if is_instance_valid(trade_panel) and trade_panel.visible:
		_refresh_trade_panel_content()

func _trade_message(parent: VBoxContainer, message: String) -> void:
	var label := Label.new()
	label.text = message
	label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	label.custom_minimum_size.y = 70 * _ui_scale
	label.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	label.add_theme_font_size_override("font_size", _popup_font_size(21))
	label.add_theme_color_override("font_color", Color("#526C7C"))
	parent.add_child(label)

func _build_trade_depot_content(parent: VBoxContainer) -> void:
	if GameManager.population < TradeManager.DEPOT_UNLOCK_POPULATION:
		_show_unlock_advisor("Trade Depot", "The Trade Depot feature is available in the catalog, but selling is operational after your city reaches %s population." % _format_count(TradeManager.DEPOT_UNLOCK_POPULATION), "Grow residential population; then complete a Trade Depot to list products.")
		_trade_message(parent, "Selling operations require %s population and a completed Trade Depot." % _format_count(TradeManager.DEPOT_UNLOCK_POPULATION))
		return
	if not TradeManager.has_trade_building("trade_depot"):
		_show_unlock_advisor("Trade Depot", "Your city meets the population requirement, but the Trade Depot has not been placed and completed.", "Open Services → Trade, build the Trade Depot and wait for construction to finish.")
		_trade_message(parent, "Complete the Trade Depot building to start selling city products.")
		return

	var title_row := HBoxContainer.new()
	title_row.add_child(Icons.make_item_icon("ui", "trade_depot", Vector2(36, 36) * _ui_scale))
	parent.add_child(title_row)
	var heading := Label.new()
	heading.text = "LIST PRODUCTS · 4 MARKET SLOTS"
	heading.add_theme_font_size_override("font_size", _popup_font_size(21))
	heading.add_theme_color_override("font_color", Color("#24465A"))
	title_row.add_child(heading)
	var items := StorageManager.get_all_items()
	var item_ids: Array = items.keys()
	item_ids.sort()
	if item_ids.is_empty():
		_trade_message(parent, "City Storage is empty. Produce or collect items before listing them.")
	for item_value in item_ids:
		var item_id := str(item_value)
		var count := int(items[item_value])
		var row := HBoxContainer.new()
		row.name = "TradeListRow_" + item_id
		row.custom_minimum_size.y = 48 * _ui_scale
		parent.add_child(row)
		var label := Label.new()
		label.text = "%s  ×%d" % [str(StorageManager.item_definitions.get(item_id, {}).get("name", item_id.capitalize())), count]
		label.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		label.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
		label.add_theme_color_override("font_color", Color("#263746"))
		row.add_child(label)
		var list_button := Button.new()
		list_button.name = "TradeList_" + item_id
		list_button.text = "LIST 1 · §%d" % ProductionManager.get_item_value(item_id)
		list_button.disabled = false
		list_button.pressed.connect(_on_trade_list_item.bind(item_id))
		row.add_child(list_button)

	var listings_heading := Label.new()
	listings_heading.text = "YOUR LISTINGS"
	listings_heading.add_theme_font_size_override("font_size", _popup_font_size(21))
	listings_heading.add_theme_color_override("font_color", Color("#24465A"))
	parent.add_child(listings_heading)
	var listings := TradeManager.get_sell_slots()
	if listings.is_empty():
		_trade_message(parent, "No active listings.")
	for index in range(listings.size()):
		var listing: Dictionary = listings[index]
		var row := HBoxContainer.new()
		row.name = "TradeListing_%d" % index
		row.custom_minimum_size.y = 48 * _ui_scale
		parent.add_child(row)
		var item_name := str(StorageManager.item_definitions.get(str(listing.get("item_id", "")), {}).get("name", str(listing.get("item_id", "Item")).capitalize()))
		var ready := bool(listing.get("ready", false))
		var status := "READY TO COLLECT" if ready else "%ds remaining" % ceili(float(listing.get("time_left", 0.0)))
		var label := Label.new()
		label.text = "%s ×%d · %s" % [item_name, int(listing.get("amount", 0)), status]
		label.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		label.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
		label.add_theme_color_override("font_color", Color("#263746"))
		row.add_child(label)
		var collect := Button.new()
		collect.name = "TradeCollect_%d" % index
		collect.text = "COLLECT §%d" % int(listing.get("price", 0))
		collect.disabled = false
		collect.pressed.connect(_on_trade_collect_sale.bind(index))
		row.add_child(collect)
		var cancel := Button.new()
		cancel.name = "TradeCancel_%d" % index
		cancel.text = "CANCEL"
		cancel.tooltip_text = "Return the reserved goods to City Storage and remove this listing."
		cancel.disabled = false
		cancel.pressed.connect(_on_trade_cancel_sale.bind(index))
		row.add_child(cancel)

func _build_global_trade_content(parent: VBoxContainer) -> void:
	if GameManager.population < TradeManager.GLOBAL_TRADE_UNLOCK_POPULATION:
		_show_unlock_advisor("Global Trade HQ", "Global Trade HQ access is visible, but market operations require %s city population." % _format_count(TradeManager.GLOBAL_TRADE_UNLOCK_POPULATION), "Grow residential population to the required threshold.")
		_trade_message(parent, "Market operations require %s population and a completed Global Trade HQ." % _format_count(TradeManager.GLOBAL_TRADE_UNLOCK_POPULATION))
		return
	if not TradeManager.has_trade_building("global_trade_hq"):
		_show_unlock_advisor("Global Trade HQ", "The population requirement is met, but Global Trade HQ is not yet completed.", "Build and complete Global Trade HQ from Services → Trade.")
		_trade_message(parent, "Complete Global Trade HQ to access the market.")
		return
	_trade_message(parent, "Offline local market simulation. These offers are generated by the game; live player-to-player trading is not connected.")
	var offers := TradeManager.get_market_offers()
	for index in range(offers.size()):
		var offer: Dictionary = offers[index]
		var item_id := str(offer.get("item_id", ""))
		var amount := int(offer.get("amount", 0))
		var price := int(offer.get("price", 0))
		var row := HBoxContainer.new()
		row.name = "GlobalOffer_%d" % index
		row.custom_minimum_size.y = 54 * _ui_scale
		parent.add_child(row)
		var label := Label.new()
		label.text = "%s ×%d · §%d" % [str(StorageManager.item_definitions.get(item_id, {}).get("name", item_id.capitalize())), amount, price]
		label.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		label.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
		label.add_theme_color_override("font_color", Color("#263746"))
		row.add_child(label)
		var buy := Button.new()
		buy.name = "GlobalBuy_%d" % index
		buy.text = "SOLD" if bool(offer.get("sold", false)) else "BUY"
		buy.disabled = bool(offer.get("sold", false))
		buy.pressed.connect(_on_trade_buy_offer.bind(index))
		row.add_child(buy)

func _ensure_regional_trade_selection() -> void:
	var unlocked: Array[String] = RegionManager.unlocked_regions.duplicate()
	if unlocked.is_empty():
		return
	if _regional_trade_source_id not in unlocked:
		_regional_trade_source_id = RegionManager.active_region_id
	if _regional_trade_source_id not in unlocked:
		_regional_trade_source_id = unlocked[0]
	if _regional_trade_target_id not in unlocked or _regional_trade_target_id == _regional_trade_source_id:
		_regional_trade_target_id = ""
		for region_id in unlocked:
			if region_id != _regional_trade_source_id:
				_regional_trade_target_id = region_id
				break
	var eligible_items := TradeManager.get_trade_eligible_item_ids()
	eligible_items.sort()
	if _regional_trade_item_id not in eligible_items and not eligible_items.is_empty():
		_regional_trade_item_id = eligible_items[0]

func _on_regional_trade_source_selected(index: int, option: OptionButton) -> void:
	_regional_trade_source_id = str(option.get_item_metadata(index))
	if _regional_trade_source_id == _regional_trade_target_id:
		_regional_trade_target_id = ""
	_ensure_regional_trade_selection()
	_refresh_trade_panel_content()

func _on_regional_trade_target_selected(index: int, option: OptionButton) -> void:
	_regional_trade_target_id = str(option.get_item_metadata(index))
	if _regional_trade_target_id == _regional_trade_source_id:
		_regional_trade_target_id = ""
	_ensure_regional_trade_selection()
	_refresh_trade_panel_content()

func _on_regional_trade_item_selected(index: int, option: OptionButton) -> void:
	_regional_trade_item_id = str(option.get_item_metadata(index))
	_refresh_trade_panel_content()

func _on_regional_trade_amount_changed(value: float, source_id: String, target_id: String, item_id: String, transfer_button: Button) -> void:
	_regional_trade_amount = maxi(1, int(value))
	if is_instance_valid(transfer_button):
		transfer_button.disabled = false

func _on_regional_trade_transfer_pressed(source_id: String, target_id: String, item_id: String, amount_control: SpinBox) -> void:
	var amount := maxi(1, int(amount_control.value))
	if not TradeManager.transfer_between_regions(source_id, target_id, item_id, amount):
		var reason := ""
		if GameManager.population < TradeManager.GLOBAL_TRADE_UNLOCK_POPULATION:
			reason = "Regional transfers require %s city population." % _format_count(TradeManager.GLOBAL_TRADE_UNLOCK_POPULATION)
		elif not TradeManager.is_global_trade_operational():
			reason = "Complete Global Trade HQ in the active region before transferring goods."
		elif source_id == target_id or source_id not in RegionManager.unlocked_regions or target_id not in RegionManager.unlocked_regions:
			reason = "Both source and target regions must be unlocked and different."
		elif not TradeManager.is_trade_eligible_item(item_id):
			reason = "This item is not eligible for regional trade at the current Mayor Level."
		else:
			var source_snapshot := TradeManager.get_region_storage_snapshot(source_id)
			var source_items: Dictionary = source_snapshot.get("items", {})
			var source_count := int(source_items.get(item_id, 0))
			if source_count < amount:
				reason = "Source warehouse has %d units; transfer requests %d." % [source_count, amount]
		if reason.is_empty():
			var target_snapshot := TradeManager.get_region_storage_snapshot(target_id)
			var target_items: Dictionary = target_snapshot.get("items", {})
			var target_used := 0
			for count in target_items.values():
				target_used += maxi(0, int(count))
			var target_free := maxi(0, int(target_snapshot.get("capacity", StorageManager.DEFAULT_CAPACITY)) - target_used)
			if target_free < amount:
				reason = "Target warehouse has %d free slots; transfer requires %d." % [target_free, amount]
		_show_unlock_advisor("Regional warehouse transfer", reason, "Resolve the listed requirement, then tap TRANSFER GOODS again.")
		return
	if is_instance_valid(status_label):
		status_label.text = "Transferred %s ×%d from %s to %s." % [item_id.capitalize(), amount, source_id, target_id]
	_show_trade_panel("regional")

func _build_regional_trade_content(parent: VBoxContainer) -> void:
	if GameManager.population < TradeManager.GLOBAL_TRADE_UNLOCK_POPULATION:
		_show_unlock_advisor("Regional trade", "Regional trade is listed, but transfers require %s city population." % _format_count(TradeManager.GLOBAL_TRADE_UNLOCK_POPULATION), "Grow your residential population to the required threshold.")
		_trade_message(parent, "Regional transfers require %s population and a completed Global Trade HQ." % _format_count(TradeManager.GLOBAL_TRADE_UNLOCK_POPULATION))
		return
	if not TradeManager.is_global_trade_operational():
		_show_unlock_advisor("Regional trade", "Global Trade HQ must be completed in the active region before transfers can start.", "Build and complete Global Trade HQ, then reopen regional trade.")
		_trade_message(parent, "Complete Global Trade HQ in the active region to initiate regional warehouse transfers.")
		return
	_ensure_regional_trade_selection()
	var unlocked: Array[String] = RegionManager.unlocked_regions.duplicate()
	if unlocked.size() < 2 or _regional_trade_target_id.is_empty():
		var next_region_level := CityRules.REGION_SUNNY_ISLES_UNLOCK_LEVEL
		_show_unlock_advisor("Regional warehouse transfer", "At least two regions must be Level-unlocked before goods can move between warehouses.", "Reach Mayor Level %d to unlock the first additional region." % next_region_level)
		_trade_message(parent, "Unlock a second region before transferring warehouse items between regions.")
		return
	_trade_message(parent, "Move goods between independent regional warehouses. Transfers are validated atomically and saved immediately.")
	var source_row := HBoxContainer.new()
	parent.add_child(source_row)
	var source_label := Label.new()
	source_label.text = "FROM"
	source_label.custom_minimum_size.x = 74 * _ui_scale
	source_row.add_child(source_label)
	var source_option := OptionButton.new()
	source_option.name = "RegionalTradeSource"
	source_option.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	for region_id in unlocked:
		var definition := RegionManager.get_region_definition(region_id)
		source_option.add_item(str(definition.get("name", region_id)))
		source_option.set_item_metadata(source_option.item_count - 1, region_id)
		if region_id == _regional_trade_source_id:
			source_option.select(source_option.item_count - 1)
	source_option.item_selected.connect(_on_regional_trade_source_selected.bind(source_option))
	source_row.add_child(source_option)

	var target_row := HBoxContainer.new()
	parent.add_child(target_row)
	var target_label := Label.new()
	target_label.text = "TO"
	target_label.custom_minimum_size.x = 74 * _ui_scale
	target_row.add_child(target_label)
	var target_option := OptionButton.new()
	target_option.name = "RegionalTradeTarget"
	target_option.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	for region_id in unlocked:
		if region_id == _regional_trade_source_id:
			continue
		var definition := RegionManager.get_region_definition(region_id)
		target_option.add_item(str(definition.get("name", region_id)))
		target_option.set_item_metadata(target_option.item_count - 1, region_id)
		if region_id == _regional_trade_target_id:
			target_option.select(target_option.item_count - 1)
	target_option.item_selected.connect(_on_regional_trade_target_selected.bind(target_option))
	target_row.add_child(target_option)

	var eligible_items := TradeManager.get_trade_eligible_item_ids()
	eligible_items.sort()
	if eligible_items.is_empty():
		_trade_message(parent, "No unlocked trade-eligible products are available yet.")
		return
	var item_row := HBoxContainer.new()
	parent.add_child(item_row)
	var item_label := Label.new()
	item_label.text = "ITEM"
	item_label.custom_minimum_size.x = 74 * _ui_scale
	item_row.add_child(item_label)
	var item_option := OptionButton.new()
	item_option.name = "RegionalTradeItem"
	item_option.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	for item_id in eligible_items:
		var item_name := str(StorageManager.item_definitions.get(item_id, {}).get("name", item_id.capitalize()))
		item_option.add_item(item_name)
		item_option.set_item_metadata(item_option.item_count - 1, item_id)
		if item_id == _regional_trade_item_id:
			item_option.select(item_option.item_count - 1)
	item_option.item_selected.connect(_on_regional_trade_item_selected.bind(item_option))
	item_row.add_child(item_option)

	var source_storage := TradeManager.get_region_storage_snapshot(_regional_trade_source_id)
	var target_storage := TradeManager.get_region_storage_snapshot(_regional_trade_target_id)
	var source_items: Dictionary = source_storage.get("items", {})
	var target_items: Dictionary = target_storage.get("items", {})
	var source_count := int(source_items.get(_regional_trade_item_id, 0))
	var target_used := 0
	for count in target_items.values():
		target_used += maxi(0, int(count))
	var target_capacity := maxi(1, int(target_storage.get("capacity", StorageManager.DEFAULT_CAPACITY)))
	var amount_row := HBoxContainer.new()
	parent.add_child(amount_row)
	var amount_label := Label.new()
	amount_label.text = "AMOUNT"
	amount_label.custom_minimum_size.x = 74 * _ui_scale
	amount_row.add_child(amount_label)
	var amount_control := SpinBox.new()
	amount_control.name = "RegionalTradeAmount"
	amount_control.min_value = 1
	amount_control.max_value = maxi(1, source_count)
	amount_control.value = clampi(_regional_trade_amount, 1, maxi(1, source_count))
	amount_control.custom_minimum_size.x = 140 * _ui_scale
	amount_row.add_child(amount_control)

	var capacity_label := Label.new()
	capacity_label.name = "RegionalTradeCapacity"
	capacity_label.text = "Source stock: %d · Target free: %d/%d" % [source_count, maxi(0, target_capacity - target_used), target_capacity]
	capacity_label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	parent.add_child(capacity_label)
	var transfer_button := Button.new()
	transfer_button.name = "RegionalTradeTransfer"
	transfer_button.text = "TRANSFER GOODS"
	transfer_button.custom_minimum_size.y = 48 * _ui_scale
	transfer_button.disabled = false
	amount_control.value_changed.connect(_on_regional_trade_amount_changed.bind(_regional_trade_source_id, _regional_trade_target_id, _regional_trade_item_id, transfer_button))
	transfer_button.pressed.connect(_on_regional_trade_transfer_pressed.bind(_regional_trade_source_id, _regional_trade_target_id, _regional_trade_item_id, amount_control))
	parent.add_child(transfer_button)

func _build_cargo_ship_content(parent: VBoxContainer) -> void:
	if GameManager.population < TradeManager.CARGO_SHIP_UNLOCK_POPULATION:
		_show_unlock_advisor("Cargo Ship", "Cargo shipping is visible, but port operations require %s city population." % _format_count(TradeManager.CARGO_SHIP_UNLOCK_POPULATION), "Grow residential population to the required threshold.")
		_trade_message(parent, "Cargo shipping requires %s population and a completed Cargo Port." % _format_count(TradeManager.CARGO_SHIP_UNLOCK_POPULATION))
		return
	if not TradeManager.has_trade_building("cargo_port"):
		_show_unlock_advisor("Cargo Port", "Your city meets the population requirement, but the Cargo Port is not yet completed.", "Build and complete Cargo Port from Services → Trade to open the harbor.")
		_trade_message(parent, "Complete Cargo Port to open the harbor.")
		return
	if TradeManager.ship_departed:
		_trade_message(parent, "Your cargo ship is sailing. It will return in %d seconds with a fresh manifest." % ceili(TradeManager.ship_return_time_left))
		return
	_trade_message(parent, "Load all three crates. Completing the manifest earns 1 Golden Key and sends the ship out; a new ship returns after 3 minutes.")
	var crates := TradeManager.get_ship_crates()
	for index in range(crates.size()):
		var crate: Dictionary = crates[index]
		var item_id := str(crate.get("item_id", ""))
		var amount := int(crate.get("amount", 0))
		var delivered := bool(crate.get("delivered", false))
		var row := HBoxContainer.new()
		row.name = "CargoCrate_%d" % index
		row.custom_minimum_size.y = 56 * _ui_scale
		parent.add_child(row)
		var item_name := str(StorageManager.item_definitions.get(item_id, {}).get("name", item_id.capitalize()))
		var label := Label.new()
		label.text = "%s ×%d · %s" % [item_name, amount, "LOADED" if delivered else "NEEDED"]
		label.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		label.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
		label.add_theme_color_override("font_color", Color("#263746"))
		row.add_child(label)
		var load_button := Button.new()
		load_button.name = "CargoLoad_%d" % index
		load_button.text = "LOADED" if delivered else "LOAD"
		load_button.disabled = delivered
		load_button.pressed.connect(_on_trade_deliver_ship_crate.bind(index))
		row.add_child(load_button)

func _on_trade_deliver_ship_crate(crate_index: int) -> void:
	var crates := TradeManager.get_ship_crates()
	if crate_index >= 0 and crate_index < crates.size():
		var crate: Dictionary = crates[crate_index]
		var item_id := str(crate.get("item_id", ""))
		var amount := int(crate.get("amount", 0))
		var missing := maxi(0, amount - StorageManager.get_count(item_id))
		if missing > 0:
			_show_unlock_advisor(str(StorageManager.item_definitions.get(item_id, {}).get("name", item_id)), "Cargo manifest requires %d units; City Storage currently has %d. You are missing %d." % [amount, StorageManager.get_count(item_id), missing], "Produce or collect the missing units, then tap LOAD again.")
		elif bool(crate.get("delivered", false)):
			_show_unlock_advisor("Cargo crate", "This crate has already been loaded.", "Load one of the remaining crates.")
		elif not TradeManager.is_cargo_ship_operational():
			_show_unlock_advisor("Cargo Ship", "Cargo operations require the population threshold and a completed Cargo Port.", "Complete the Cargo Port and meet the population requirement.")
		elif not TradeManager.deliver_ship_crate(crate_index):
			_show_unlock_advisor("Cargo crate", "The cargo transaction could not be completed.", "Check the crate requirements and City Storage, then retry.")
	_show_trade_panel("ship")

func _on_trade_list_item(item_id: String) -> void:
	if not TradeManager.list_for_sale(item_id, 1):
		var reason := ""
		if TradeManager.sell_slots.size() >= TradeManager.MAX_SELL_SLOTS:
			reason = "All %d Trade Depot market slots are occupied." % TradeManager.MAX_SELL_SLOTS
		elif not TradeManager.is_trade_eligible_item(item_id):
			reason = "This item is not eligible for Trade Depot sale at your current Mayor Level or has no verified market value."
		elif StorageManager.get_count(item_id) < 1:
			reason = "City Storage does not contain this item."
		else:
			reason = "The Trade Depot is not operational. Check population and building completion."
		_show_unlock_advisor(str(StorageManager.item_definitions.get(item_id, {}).get("name", item_id)), reason, "Resolve the listed requirement, then tap LIST again.")
	_show_trade_panel("depot")

func _on_trade_collect_sale(slot_index: int) -> void:
	if not TradeManager.collect_sale(slot_index):
		if slot_index >= 0 and slot_index < TradeManager.sell_slots.size():
			var listing: Dictionary = TradeManager.sell_slots[slot_index]
			_show_unlock_advisor("Trade sale", "This listing is not ready yet. Approximately %d seconds remain." % ceili(float(listing.get("time_left", 0.0))), "Wait for the listing timer to finish, then tap COLLECT.")
		else:
			_show_unlock_advisor("Trade sale", "This listing no longer exists or the Trade Depot is not operational.", "Refresh the Trade Depot and check its building status.")
	_show_trade_panel("depot")

func _on_trade_cancel_sale(slot_index: int) -> void:
	if not TradeManager.cancel_sale_listing(slot_index):
		var reserved := int(TradeManager.sell_slots[slot_index].get("amount", 0)) if slot_index >= 0 and slot_index < TradeManager.sell_slots.size() else 0
		_show_unlock_advisor("Cancel trade listing", "Returning this listing requires %d free City Storage slots; currently %d are available." % [reserved, StorageManager.get_free()], "Collect or use stored goods to free enough capacity, then cancel the listing.")
	else:
		status_label.text = "Listing cancelled; reserved goods returned to City Storage."
	_show_trade_panel("depot")

func _build_player_market_content(parent: VBoxContainer) -> void:
	if not PlayerAccountManager.is_authenticated():
		_trade_message(parent, "Sign in to a player account to buy and sell with other mayors.")
		return
	var refresh_row := HBoxContainer.new()
	parent.add_child(refresh_row)
	var refresh_label := Label.new()
	refresh_label.text = "PLAYER-TO-PLAYER MARKET · Simoleons"
	refresh_label.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	refresh_label.add_theme_font_size_override("font_size", _popup_font_size(20))
	refresh_label.add_theme_color_override("font_color", Color("#24465A"))
	refresh_row.add_child(refresh_label)
	var refresh_button := Button.new()
	refresh_button.text = "REFRESH"
	refresh_button.pressed.connect(_refresh_player_market)
	refresh_row.add_child(refresh_button)

	var market_heading := Label.new()
	market_heading.text = "AVAILABLE FROM OTHER PLAYERS"
	market_heading.add_theme_font_size_override("font_size", _popup_font_size(17))
	market_heading.add_theme_color_override("font_color", Color("#28799C"))
	parent.add_child(market_heading)
	if PlayerMarketManager.public_listings.is_empty():
		_trade_message(parent, "No player listings are available. Refresh later or list goods from your warehouse.")
	for listing in PlayerMarketManager.public_listings:
		var listing_id := str(listing.get("listing_id", ""))
		var item_id := str(listing.get("item_id", ""))
		var quantity := int(listing.get("quantity", 0))
		var total_price := int(listing.get("total_price", 0))
		var row := HBoxContainer.new()
		row.custom_minimum_size.y = 48 * _ui_scale
		parent.add_child(row)
		var info := Label.new()
		info.text = "%s ×%d · §%d · Mayor #%d" % [str(StorageManager.item_definitions.get(item_id, {}).get("name", item_id.capitalize())), quantity, total_price, int(listing.get("seller_id", 0))]
		info.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		info.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
		info.add_theme_color_override("font_color", Color("#263746"))
		row.add_child(info)
		var buy := Button.new()
		buy.text = "BUY"
		buy.disabled = false
		buy.pressed.connect(_buy_player_market_listing.bind(listing_id))
		row.add_child(buy)

	var shop_heading := Label.new()
	shop_heading.text = "MY SHOP · RESERVED GOODS"
	shop_heading.add_theme_font_size_override("font_size", _popup_font_size(17))
	shop_heading.add_theme_color_override("font_color", Color("#28799C"))
	parent.add_child(shop_heading)
	for item_variant in StorageManager.get_all_items().keys():
		var item_id := str(item_variant)
		var count := StorageManager.get_count(item_id)
		var row := HBoxContainer.new()
		row.custom_minimum_size.y = 44 * _ui_scale
		parent.add_child(row)
		var item_label := Label.new()
		item_label.text = "%s ×%d" % [str(StorageManager.item_definitions.get(item_id, {}).get("name", item_id.capitalize())), count]
		item_label.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		item_label.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
		row.add_child(item_label)
		var sell := Button.new()
		sell.text = "SELL 1 · §%d" % ProductionManager.get_item_value(item_id)
		sell.disabled = false
		sell.pressed.connect(_list_player_market_item.bind(item_id))
		row.add_child(sell)

	for listing in PlayerMarketManager.my_listings:
		var listing_status := str(listing.get("status", ""))
		var row := HBoxContainer.new()
		row.custom_minimum_size.y = 44 * _ui_scale
		parent.add_child(row)
		var info := Label.new()
		info.text = "%s ×%d · §%d each · %s" % [
			str(listing.get("item_id", "Item")).capitalize(),
			int(listing.get("quantity", 0)),
			int(listing.get("unit_price", 0)),
			listing_status.to_upper()
		]
		info.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		info.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
		row.add_child(info)
		if listing_status == "active":
			var cancel := Button.new()
			cancel.text = "CANCEL"
			cancel.pressed.connect(_cancel_player_market_listing.bind(str(listing.get("listing_id", ""))))
			row.add_child(cancel)

	var orders_heading := Label.new()
	orders_heading.text = "MY RECENT MARKET ORDERS"
	orders_heading.add_theme_font_size_override("font_size", _popup_font_size(17))
	orders_heading.add_theme_color_override("font_color", Color("#28799C"))
	parent.add_child(orders_heading)
	var market_transactions: Array[Dictionary] = []
	for transaction in EconomyManager.get_recent_transactions(30):
		var transaction_type := str(transaction.get("type", ""))
		if transaction_type in ["player_market_purchase", "player_market_sale", "player_market_listing_reserved", "player_market_listing_cancelled"]:
			market_transactions.append(transaction)
	market_transactions.reverse()
	if market_transactions.is_empty():
		_trade_message(parent, "Your player-market activity will appear here.")
	for transaction in market_transactions.slice(0, 10):
		var metadata: Dictionary = transaction.get("metadata", {})
		var order_row := HBoxContainer.new()
		order_row.custom_minimum_size.y = 36 * _ui_scale
		parent.add_child(order_row)
		var order_label := Label.new()
		var action_label := str(transaction.get("type", "")).replace("player_market_", "").replace("_", " ").to_upper()
		order_label.text = "%s · %s ×%d · §%d" % [
			action_label,
			str(metadata.get("item_id", "Goods")).capitalize(),
			int(metadata.get("quantity", transaction.get("amount", 0))),
			int(transaction.get("amount", 0)) if str(transaction.get("currency", "")) == "simoleons" else 0
		]
		order_label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		order_label.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		order_row.add_child(order_label)

func _refresh_player_market() -> void:
	await PlayerMarketManager.refresh_market()
	await PlayerMarketManager.refresh_my_shop()
	_refresh_trade_panel_content()

func _list_player_market_item(item_id: String) -> void:
	var item_name := str(StorageManager.item_definitions.get(item_id, {}).get("name", item_id))
	if not TradeManager.is_trade_eligible_item(item_id):
		_show_unlock_advisor(item_name, "This item is not eligible for player-market sale at the current Mayor Level or has no verified market value.", "Choose an eligible product with a verified sale value.")
		_show_trade_panel("players")
		return
	if StorageManager.get_count(item_id) < 1:
		_show_unlock_advisor(item_name, "City Storage does not contain this item.", "Produce or collect at least one unit, then tap SELL again.")
		_show_trade_panel("players")
		return
	var result := await PlayerMarketManager.create_listing(item_id, 1, ProductionManager.get_item_value(item_id))
	if not bool(result.get("success", false)):
		_show_unlock_advisor(item_name, "Could not create the player-market listing: %s" % str(result.get("reason", "unknown error")), "Check your account session and market connection, then retry.")
	else:
		status_label.text = "Item listed. It is reserved until sold or cancelled."
	_show_trade_panel("players")

func _buy_player_market_listing(listing_id: String) -> void:
	var listing: Dictionary = {}
	for candidate in PlayerMarketManager.public_listings:
		if str(candidate.get("listing_id", "")) == listing_id:
			listing = candidate
			break
	if listing.is_empty():
		_show_unlock_advisor("Player market listing", "This listing is no longer available or has already been purchased.", "Refresh the player market and select an active listing.")
		_show_trade_panel("players")
		return
	var total_price := int(listing.get("total_price", 0))
	var quantity := int(listing.get("quantity", 0))
	if EconomyManager.simoleons < total_price:
		_show_unlock_advisor(str(StorageManager.item_definitions.get(str(listing.get("item_id", "")), {}).get("name", "Market item")), "This listing costs §%s; your current balance is §%s." % [_format_count(total_price), _format_count(EconomyManager.simoleons)], "Earn or collect more Simoleons, then tap BUY again.")
	elif StorageManager.get_free() < quantity:
		_show_unlock_advisor(str(StorageManager.item_definitions.get(str(listing.get("item_id", "")), {}).get("name", "Market item")), "This listing contains %d units; City Storage has only %d free slots." % [quantity, StorageManager.get_free()], "Free enough City Storage slots, then tap BUY again.")
	else:
		var result := await PlayerMarketManager.buy_listing(listing_id)
		if not bool(result.get("success", false)):
			_show_unlock_advisor("Player market listing", "The market rejected this purchase: %s." % str(result.get("reason", "unknown error")), "Refresh the market to verify that the listing is still available, then retry.")
		else:
			status_label.text = "Purchase complete. Goods and Simoleons were transferred."
	_show_trade_panel("players")

func _cancel_player_market_listing(listing_id: String) -> void:
	var result := await PlayerMarketManager.cancel_listing(listing_id)
	if not bool(result.get("success", false)):
		_show_unlock_advisor("Cancel player-market listing", "Could not cancel the listing: %s" % str(result.get("reason", "unknown error")), "Check your account session and market connection, then retry.")
	else:
		status_label.text = "Listing cancelled; reserved goods returned to your warehouse."
	_show_trade_panel("players")

func _on_trade_buy_offer(offer_index: int) -> void:
	if not TradeManager.buy_global_offer(offer_index):
		var offers := TradeManager.get_market_offers()
		var reason := "The offer is no longer available." if offer_index < 0 or offer_index >= offers.size() else ""
		if reason.is_empty():
			var offer: Dictionary = offers[offer_index]
			var amount := int(offer.get("amount", 0))
			var price := int(offer.get("price", 0))
			if not TradeManager.is_global_trade_operational():
				reason = "Global Trade HQ requires %s city population and a completed HQ building." % _format_count(TradeManager.GLOBAL_TRADE_UNLOCK_POPULATION)
			elif StorageManager.get_free() < amount:
				reason = "This offer needs %d free storage slots; only %d are available." % [amount, StorageManager.get_free()]
			elif not EconomyManager.can_afford(price):
				reason = "This offer costs §%s; your current balance is §%s." % [_format_count(price), _format_count(EconomyManager.simoleons)]
			else:
				reason = "The offer could not be completed. It may have been purchased or refreshed."
		_show_unlock_advisor("Global Trade offer", reason, "Resolve the requirement and refresh the market if the offer has changed.")
	_show_trade_panel("market")



func _update_settings_login_indicator() -> void:
	if not is_instance_valid(_settings_login_indicator):
		return
	_settings_login_indicator.visible = not PlayerAccountManager.is_authenticated()
	if is_instance_valid(_settings_login_blink_timer):
		if PlayerAccountManager.is_authenticated():
			_settings_login_blink_timer.stop()
			_settings_login_indicator.visible = false
		else:
			if _settings_login_blink_timer.is_stopped():
				_settings_login_blink_timer.start()
			_settings_login_indicator.visible = true

func _blink_settings_login_indicator() -> void:
	if PlayerAccountManager.is_authenticated():
		_update_settings_login_indicator()
		return
	if is_instance_valid(_settings_login_indicator):
		_settings_login_indicator.visible = not _settings_login_indicator.visible

func _refresh_settings_account_section() -> void:
	if not is_instance_valid(_settings_account_status) or not is_instance_valid(_settings_account_action):
		return
	if PlayerAccountManager.is_authenticated():
		var google_name := PlayerAccountManager.google_display_name if not PlayerAccountManager.google_display_name.is_empty() else "Google player"
		_settings_account_status.text = "Connected securely · %s · Mayor #%d\nWelcome and daily rewards are claimed automatically." % [google_name, PlayerAccountManager.player_id]
		_refresh_settings_profile_avatar()
		var avatar_frame := _settings_profile_avatar.get_parent() as Control if is_instance_valid(_settings_profile_avatar) else null
		if is_instance_valid(avatar_frame):
			avatar_frame.visible = true
		_settings_account_action.text = "Sign out"
		if is_instance_valid(_settings_account_action.get_node_or_null("GmailButtonContent")):
			_settings_account_action.get_node("GmailButtonContent").hide()
	else:
		if is_instance_valid(_settings_profile_avatar):
			_settings_profile_avatar.texture = null
			var avatar_frame := _settings_profile_avatar.get_parent() as Control
			if is_instance_valid(avatar_frame):
				avatar_frame.visible = false
		if is_instance_valid(_settings_avatar_placeholder):
			_settings_avatar_placeholder.texture = load("res://assets/icons/ui/avatar_placeholder.png") as Texture2D
			_settings_avatar_placeholder.show()
		_settings_avatar_request_url = ""
		_settings_account_status.text = "Guest mode\nSign in to unlock city registration, secure your progress and receive login rewards."
		_settings_account_action.text = ""
		if is_instance_valid(_settings_account_action.get_node_or_null("GmailButtonContent")):
			_settings_account_action.get_node("GmailButtonContent").show()
	var city_name_action := find_child("SettingsChangeCityNameButton", true, false) as Button
	if is_instance_valid(city_name_action):
		var city_name_unlocked := PlayerAccountManager.is_authenticated()
		city_name_action.disabled = not city_name_unlocked
		city_name_action.tooltip_text = "" if city_name_unlocked else "Sign in with Google to register or rename your city."

func _on_settings_account_action_pressed() -> void:
	if PlayerAccountManager.is_authenticated():
		_settings_account_action.disabled = true
		if is_instance_valid(_settings_account_status):
			_settings_account_status.text = "Saving your city before sign-out…"
		var logout_ok: bool = await PlayerAccountManager.logout()
		if not logout_ok:
			_refresh_settings_account_section()
			_settings_account_action.disabled = false
			if is_instance_valid(_settings_account_status):
				_settings_account_status.text = "Cloud sync failed. You are still signed in; retry when online."
			return
		# logout() has saved the authenticated city, disabled Google auto-select,
		# cleared the Mshin bearer session, and switched SaveManager to the guest
		# save. Reload the scene so no authenticated HUD/city state survives.
		if is_instance_valid(_settings_account_status):
			_settings_account_status.text = "Signed out. Restarting Mshin…"
		_close_settings_panel()
		call_deferred("_restart_after_account_sign_out")
		return
	_settings_account_action.disabled = true
	var sign_in_started := PlayerAccountManager.begin_google_sign_in()
	if not sign_in_started:
		# begin_google_sign_in emits a specific failure message (for example,
		# web-only availability or missing client configuration). Do not
		# overwrite that feedback with the generic Guest-mode status.
		_settings_account_action.disabled = false
		return
	if is_instance_valid(_settings_account_status):
		_settings_account_status.text = "Connecting to Google securely…"


func _restart_after_account_sign_out() -> void:
	if get_tree().current_scene == null:
		return
	get_tree().reload_current_scene()

func _on_settings_account_session_changed(_player_id: int, authenticated: bool) -> void:
	_update_settings_login_indicator()
	_refresh_settings_account_section()
	_update_city_name_banner()
	if not authenticated:
		SaveManager.load_preferences_from_active_save()


func _on_city_banner_profile_loaded(_player_id: int, _revision: int) -> void:
	_update_city_name_banner()

func _on_city_name_registration_feedback(_message: String, success: bool) -> void:
	if success:
		_update_city_name_banner()

func _on_city_name_updated(_city_name: String) -> void:
	# One authoritative profile signal refreshes every HUD consumer immediately.
	_update_city_name_banner()
	_refresh_settings_account_section()

func _build_city_name_banner() -> void:
	var top_hud := get_node_or_null("TopHUD") as Control
	if not is_instance_valid(top_hud):
		return
	var banner := CityNameBannerScript.new()
	banner.name = "CityNameBanner"
	banner.anchor_left = 0.5
	banner.anchor_right = 0.5
	banner.anchor_top = 0.0
	banner.anchor_bottom = 0.0
	banner.offset_left = -180.0 * _ui_scale
	banner.offset_right = 180.0 * _ui_scale
	banner.offset_top = 10.0 * _ui_scale
	banner.offset_bottom = 78.0 * _ui_scale
	banner.custom_minimum_size = Vector2(330.0, 68.0) * _ui_scale
	top_hud.add_child(banner)
	_city_name_banner = banner
	_update_city_name_banner()

func _update_city_name_banner() -> void:
	if not is_instance_valid(_city_name_banner):
		return
	var registered_city := ""
	if PlayerAccountManager.is_authenticated():
		registered_city = PlayerAccountManager.city_name.strip_edges()
	if registered_city.is_empty():
		registered_city = GameManager.city_name.strip_edges()
	_city_name_banner.set_city_name(registered_city)

func _on_settings_profile_loaded(_player_id: int, _revision: int) -> void:
	SaveManager.load_preferences_from_active_save()


func _on_settings_profile_save_failed(reason: String) -> void:
	if is_instance_valid(status_label):
		status_label.text = "Settings are saved on this device, but cloud sync failed. They will retry when the connection is restored."
	push_warning("Player profile settings sync failed: " + reason)


func _on_local_save_failed(reason: String) -> void:
	if is_instance_valid(status_label):
		status_label.text = "Could not save the latest city changes locally. Please keep the game open and try again."
	push_warning("Local city JSON save failed: " + reason)

func _on_settings_account_feedback(message: String, success: bool) -> void:
	if is_instance_valid(_settings_account_status):
		_settings_account_status.text = message
	if is_instance_valid(_settings_account_action):
		_settings_account_action.disabled = false
		_settings_account_action.text = "Sign out" if success and PlayerAccountManager.is_authenticated() else ("" if not PlayerAccountManager.is_authenticated() else "Sign out")
		var gmail_content := _settings_account_action.get_node_or_null("GmailButtonContent")
		if is_instance_valid(gmail_content):
			gmail_content.visible = not PlayerAccountManager.is_authenticated()

func _on_settings_pressed() -> void:
	_show_settings_panel()

func _close_settings_panel() -> void:
	var city_modal := get_node_or_null("ChangeCityNameDialog")
	if is_instance_valid(city_modal):
		city_modal.queue_free()
	if not is_instance_valid(settings_overlay):
		settings_overlay = null
		return
	var closing_overlay := settings_overlay
	settings_overlay = null
	closing_overlay.mouse_filter = Control.MOUSE_FILTER_IGNORE
	# Disabling only the root/panel does not disable their child Buttons and
	# TabBar controls. Make the entire fading modal input-transparent so the
	# next screen (for example the city coach) can receive taps immediately.
	for descendant in closing_overlay.find_children("*", "Control", true, false):
		var control := descendant as Control
		control.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var closing_panel := closing_overlay.find_child("SettingsPanel", true, false) as Control
	var closing_backdrop := closing_overlay.find_child("SettingsBackdrop", true, false) as Control
	if is_instance_valid(closing_panel):
		closing_panel.mouse_filter = Control.MOUSE_FILTER_IGNORE
		var close_tween := closing_overlay.create_tween().set_parallel(true)
		close_tween.tween_property(closing_panel, "scale", Vector2(0.985, 0.985), 0.12).set_trans(Tween.TRANS_CUBIC).set_ease(Tween.EASE_IN)
		close_tween.tween_property(closing_panel, "modulate:a", 0.0, 0.12).set_trans(Tween.TRANS_CUBIC).set_ease(Tween.EASE_IN)
		if is_instance_valid(closing_backdrop):
			close_tween.tween_property(closing_backdrop, "color:a", 0.0, 0.12)
		close_tween.finished.connect(closing_overlay.queue_free)
	else:
		closing_overlay.queue_free()

func _show_settings_panel() -> void:
	_close_settings_dialogs()
	_close_settings_panel()
	var viewport_size := get_viewport().get_visible_rect().size
	# Settings is designed for the game's landscape-first mobile viewport.
	# Keep the dialog comfortably inset and avoid oversized desktop proportions.
	var safe_inset := clampf(minf(viewport_size.x, viewport_size.y) * 0.035, 14.0, 28.0)
	var panel_width := minf(1120.0, viewport_size.x - safe_inset * 2.0)
	var panel_height := minf(760.0, viewport_size.y - safe_inset * 2.0)
	var compact_scale := clampf(minf(viewport_size.x / 1040.0, viewport_size.y / 560.0), 0.72, 1.0)
	settings_overlay = Control.new()
	settings_overlay.name = "SettingsOverlay"
	settings_overlay.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	settings_overlay.z_index = 130
	settings_overlay.mouse_filter = Control.MOUSE_FILTER_STOP
	add_child(settings_overlay)

	var backdrop := ColorRect.new()
	backdrop.name = "SettingsBackdrop"
	backdrop.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	backdrop.color = Color(0.015, 0.025, 0.035, 0.0)
	backdrop.mouse_filter = Control.MOUSE_FILTER_STOP
	settings_overlay.add_child(backdrop)
	var backdrop_tween := settings_overlay.create_tween()
	backdrop_tween.tween_property(backdrop, "color:a", 0.76, 0.18).set_trans(Tween.TRANS_CUBIC).set_ease(Tween.EASE_OUT)

	var panel := PanelContainer.new()
	panel.name = "SettingsPanel"
	panel.anchor_left = 0.5
	panel.anchor_right = 0.5
	panel.anchor_top = 0.5
	panel.anchor_bottom = 0.5
	panel.offset_left = -panel_width * 0.5
	panel.offset_right = panel_width * 0.5
	panel.offset_top = -panel_height * 0.5
	panel.offset_bottom = panel_height * 0.5
	panel.mouse_filter = Control.MOUSE_FILTER_STOP
	panel.pivot_offset = Vector2(panel_width, panel_height) * 0.5
	panel.scale = Vector2(0.965, 0.965)
	panel.modulate.a = 0.0
	var panel_style := StyleBoxFlat.new()
	panel_style.bg_color = Color("#10243A")
	panel_style.border_color = Color("#3B91B5")
	panel_style.set_border_width_all(1)
	panel_style.set_corner_radius_all(24)
	panel_style.shadow_color = Color(0.005, 0.025, 0.065, 0.62)
	panel_style.shadow_size = 24
	panel_style.shadow_offset = Vector2(0, 8)
	panel_style.content_margin_left = 24 * compact_scale
	panel_style.content_margin_right = 24 * compact_scale
	panel_style.content_margin_top = 18 * compact_scale
	panel_style.content_margin_bottom = 18 * compact_scale
	panel.add_theme_stylebox_override("panel", panel_style)
	settings_overlay.add_child(panel)
	var entrance := settings_overlay.create_tween().set_parallel(true)
	entrance.tween_property(panel, "scale", Vector2.ONE, 0.20).set_trans(Tween.TRANS_CUBIC).set_ease(Tween.EASE_OUT)
	entrance.tween_property(panel, "modulate:a", 1.0, 0.18).set_trans(Tween.TRANS_CUBIC).set_ease(Tween.EASE_OUT)

	var layout := VBoxContainer.new()
	layout.name = "SettingsLayout"
	layout.add_theme_constant_override("separation", 14 * compact_scale)
	panel.add_child(layout)

	var heading := HBoxContainer.new()
	heading.name = "SettingsHeading"
	heading.custom_minimum_size.y = 58.0 * compact_scale
	heading.add_theme_constant_override("separation", 16 * compact_scale)
	layout.add_child(heading)
	var avatar_frame := PanelContainer.new()
	avatar_frame.name = "SettingsProfileAvatarFrame"
	avatar_frame.custom_minimum_size = Vector2(72, 72) * compact_scale
	avatar_frame.visible = PlayerAccountManager.is_authenticated()
	avatar_frame.clip_contents = true
	var avatar_frame_style := StyleBoxFlat.new()
	avatar_frame_style.bg_color = Color("#244D6B")
	avatar_frame_style.border_color = Color("#63D8F4")
	avatar_frame_style.set_border_width_all(2)
	avatar_frame_style.set_corner_radius_all(40)
	avatar_frame.add_theme_stylebox_override("panel", avatar_frame_style)
	_settings_profile_avatar = TextureRect.new()
	_settings_profile_avatar.name = "SettingsProfileAvatar"
	_settings_profile_avatar.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_settings_profile_avatar.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	_settings_profile_avatar.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_COVERED
	_settings_profile_avatar.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var avatar_shader := Shader.new()
	avatar_shader.code = "shader_type canvas_item; void fragment() { vec2 p = UV - vec2(0.5); if (length(p) > 0.49) discard; COLOR = texture(TEXTURE, UV) * COLOR; }"
	var avatar_material := ShaderMaterial.new()
	avatar_material.shader = avatar_shader
	_settings_profile_avatar.material = avatar_material
	avatar_frame.add_child(_settings_profile_avatar)
	_settings_avatar_placeholder = TextureRect.new()
	_settings_avatar_placeholder.name = "SettingsProfileAvatarFallback"
	_settings_avatar_placeholder.texture = load("res://assets/icons/ui/avatar_placeholder.png") as Texture2D
	_settings_avatar_placeholder.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_settings_avatar_placeholder.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	_settings_avatar_placeholder.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_COVERED
	_settings_avatar_placeholder.mouse_filter = Control.MOUSE_FILTER_IGNORE
	avatar_frame.add_child(_settings_avatar_placeholder)
	heading.add_child(avatar_frame)
	var title := Label.new()
	title.name = "SettingsTitle"
	title.text = "SETTINGS"
	title.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	title.add_theme_font_size_override("font_size", _settings_font_size(28))
	title.add_theme_color_override("font_color", Color("#F5FBFF"))
	title.add_theme_color_override("font_shadow_color", Color("#48CFF5"))
	title.add_theme_constant_override("shadow_offset_x", 1)
	title.add_theme_constant_override("shadow_offset_y", 2)
	heading.add_child(title)
	var close := Button.new()
	close.name = "SettingsClose"
	close.text = "✖"
	close.custom_minimum_size = Vector2.ONE * maxf(44.0, 48.0 * compact_scale)
	close.tooltip_text = "Close settings"
	close.focus_mode = Control.FOCUS_ALL
	close.add_theme_stylebox_override("focus", _settings_close_style(Color("#2D789D")))
	close.add_theme_font_size_override("font_size", _settings_font_size(25))
	close.add_theme_stylebox_override("normal", _settings_close_style(Color("#244C6C")))
	close.add_theme_stylebox_override("hover", _settings_close_style(Color("#2D789D")))
	close.add_theme_stylebox_override("pressed", _settings_close_style(Color("#143A57")))
	close.pressed.connect(_close_settings_panel)
	heading.add_child(close)

	var tabs := TabContainer.new()
	tabs.name = "SettingsCategories"
	tabs.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	tabs.size_flags_vertical = Control.SIZE_EXPAND_FILL
	tabs.add_theme_font_size_override("font_size", _settings_font_size(16))
	tabs.tab_alignment = TabBar.ALIGNMENT_CENTER
	tabs.clip_tabs = false
	tabs.add_theme_constant_override("h_separation", 8 * compact_scale)
	var settings_tab_bar := tabs.get_tab_bar()
	settings_tab_bar.custom_minimum_size.y = maxf(48.0, 54.0 * compact_scale)
	settings_tab_bar.focus_mode = Control.FOCUS_ALL
	settings_tab_bar.add_theme_constant_override("h_separation", 8 * compact_scale)
	var tab_selected := StyleBoxFlat.new()
	tab_selected.bg_color = Color("#39BDE2")
	tab_selected.border_color = Color("#8CEBFF")
	tab_selected.set_border_width_all(1)
	tab_selected.set_corner_radius_all(12)
	tab_selected.content_margin_left = 20 * compact_scale
	tab_selected.content_margin_right = 20 * compact_scale
	tab_selected.content_margin_top = 11 * compact_scale
	tab_selected.content_margin_bottom = 11 * compact_scale
	var tab_idle := StyleBoxFlat.new()
	tab_idle.bg_color = Color("#1A3854")
	tab_idle.border_color = Color("#315A78")
	tab_idle.set_border_width_all(1)
	tab_idle.set_corner_radius_all(12)
	tab_idle.content_margin_left = 20 * compact_scale
	tab_idle.content_margin_right = 20 * compact_scale
	tab_idle.content_margin_top = 11 * compact_scale
	tab_idle.content_margin_bottom = 11 * compact_scale
	var tab_hover := tab_idle.duplicate() as StyleBoxFlat
	tab_hover.bg_color = Color("#285675")
	tabs.add_theme_stylebox_override("tab_selected", tab_selected)
	tabs.add_theme_stylebox_override("tab_unselected", tab_idle)
	tabs.add_theme_stylebox_override("tab_hovered", tab_hover)
	tabs.add_theme_color_override("font_selected_color", Color("#082B3D"))
	tabs.add_theme_color_override("font_unselected_color", Color("#C6DFEF"))
	tabs.add_theme_color_override("font_hovered_color", Color("#FFFFFF"))
	tabs.add_theme_color_override("font_disabled_color", Color("#7895A8"))
	var tabs_panel := StyleBoxFlat.new()
	tabs_panel.bg_color = Color("#142D46")
	tabs_panel.border_color = Color("#294D68")
	tabs_panel.set_border_width_all(1)
	tabs_panel.set_corner_radius_all(16)
	tabs_panel.content_margin_left = 8 * compact_scale
	tabs_panel.content_margin_right = 8 * compact_scale
	tabs_panel.content_margin_top = 8 * compact_scale
	tabs_panel.content_margin_bottom = 8 * compact_scale
	tabs.add_theme_stylebox_override("panel", tabs_panel)
	layout.add_child(tabs)

	var city_scroll := ScrollContainer.new()
	city_scroll.name = "CitySettingsScroll"
	city_scroll.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	city_scroll.size_flags_vertical = Control.SIZE_EXPAND_FILL
	city_scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	var content := VBoxContainer.new()
	content.name = "SettingsContent"
	content.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	content.add_theme_constant_override("separation", 16 * compact_scale)
	_settings_add_page_padding(city_scroll, content, compact_scale)
	tabs.add_child(city_scroll)
	tabs.set_tab_title(tabs.get_tab_count() - 1, "City")

	var sound_scroll := ScrollContainer.new()
	sound_scroll.name = "SoundSettingsScroll"
	sound_scroll.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	sound_scroll.size_flags_vertical = Control.SIZE_EXPAND_FILL
	sound_scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	var audio_content := VBoxContainer.new()
	audio_content.name = "SoundSettingsContent"
	audio_content.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	audio_content.add_theme_constant_override("separation", 16 * compact_scale)
	_settings_add_page_padding(sound_scroll, audio_content, compact_scale)
	tabs.add_child(sound_scroll)
	tabs.set_tab_title(tabs.get_tab_count() - 1, "Sound")

	var account_scroll := ScrollContainer.new()
	account_scroll.name = "AccountSettingsScroll"
	account_scroll.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	account_scroll.size_flags_vertical = Control.SIZE_EXPAND_FILL
	account_scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	var account_content := VBoxContainer.new()
	account_content.name = "AccountSettingsContent"
	account_content.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	account_content.add_theme_constant_override("separation", 16 * compact_scale)
	_settings_add_page_padding(account_scroll, account_content, compact_scale)
	tabs.add_child(account_scroll)
	tabs.set_tab_title(tabs.get_tab_count() - 1, "Account")

	var more_scroll := ScrollContainer.new()
	more_scroll.name = "MoreSettingsScroll"
	more_scroll.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	more_scroll.size_flags_vertical = Control.SIZE_EXPAND_FILL
	more_scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	var more_content := VBoxContainer.new()
	more_content.name = "MoreSettingsContent"
	more_content.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	more_content.add_theme_constant_override("separation", 16 * compact_scale)
	_settings_add_page_padding(more_scroll, more_content, compact_scale)
	tabs.add_child(more_scroll)
	tabs.set_tab_title(tabs.get_tab_count() - 1, "More")

	var audio_row := GridContainer.new()
	audio_row.name = "SettingsAudioToggles"
	audio_row.columns = 1
	audio_row.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	audio_row.add_theme_constant_override("h_separation", 12 * compact_scale)
	audio_row.add_theme_constant_override("v_separation", 8)
	audio_content.add_child(audio_row)
	_add_settings_switch(audio_row, "MusicToggle", "Background music", AudioManager.music_enabled, AudioManager.set_music_enabled)
	_add_settings_switch(audio_row, "SfxToggle", "Sound effects", AudioManager.sfx_enabled, AudioManager.set_sfx_enabled)
	var volume_heading := Label.new()
	volume_heading.name = "SettingsVolumeHeading"
	volume_heading.text = "VOLUME LEVELS"
	volume_heading.add_theme_font_size_override("font_size", _settings_font_size(18))
	volume_heading.add_theme_color_override("font_color", Color("#A9E9FA"))
	audio_content.add_child(volume_heading)
	_add_audio_setting_slider(audio_content, "SettingsMasterVolume", "Master volume", AudioManager.master_volume, AudioManager.set_master_volume)
	_add_audio_setting_slider(audio_content, "SettingsMusicVolume", "Background music", AudioManager.music_volume, AudioManager.set_music_volume)
	_add_audio_setting_slider(audio_content, "SettingsSfxVolume", "Sound effects", AudioManager.sfx_volume, AudioManager.set_sfx_volume)

	var actions := GridContainer.new()
	actions.name = "SettingsMainActions"
	actions.columns = 2
	actions.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	actions.size_flags_vertical = Control.SIZE_SHRINK_BEGIN
	actions.add_theme_constant_override("h_separation", 12 * compact_scale)
	actions.add_theme_constant_override("v_separation", 7 * compact_scale)
	content.add_child(actions)
	_add_settings_action(actions, "SettingsChangeCityNameButton", "Change City Name", _show_change_city_name)
	_add_settings_action(actions, "SettingsHelpButton", "Help & Tutorials", _show_settings_help)

	var more_heading := Label.new()
	more_heading.text = "MORE OPTIONS"
	more_heading.add_theme_font_size_override("font_size", _settings_font_size(18))
	more_heading.add_theme_color_override("font_color", Color("#A9E9FA"))
	more_content.add_child(more_heading)
	var more_actions := GridContainer.new()
	more_actions.name = "SettingsMoreActions"
	more_actions.columns = 2
	more_actions.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	more_actions.add_theme_constant_override("v_separation", 10 * compact_scale)
	more_content.add_child(more_actions)
	_add_settings_action(more_actions, "SettingsNotificationsButton", "Notifications", _show_notification_settings)
	if PlayerAccountManager.player_id == 100001 or OS.has_feature("editor"):
		_add_settings_action(more_actions, "SettingsGrantTestInventoryButton", "TEST: +500 Every Item / +10,000 Storage", _confirm_test_inventory_grant)
	_add_settings_action(more_actions, "SettingsWalletButton", "City Wallet", _show_wallet_panel)
	_add_settings_action(more_actions, "SettingsAboutButton", "About & Advanced", _show_settings_about)

	_settings_account_status = Label.new()
	_settings_account_status.name = "SettingsAccountStatus"
	_settings_account_status.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_settings_account_status.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_settings_account_status.add_theme_font_size_override("font_size", _settings_font_size(18))
	_settings_account_status.add_theme_color_override("font_color", Color("#D3E9FA"))
	account_content.add_child(_settings_account_status)

	_settings_account_action = Button.new()
	_settings_account_action.name = "SettingsGoogleAccountAction"
	_settings_account_action.custom_minimum_size = Vector2(0, 62 * compact_scale)
	_settings_account_action.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_settings_account_action.add_theme_stylebox_override("normal", _settings_google_button_style(Color("#FFFFFF")))
	_settings_account_action.add_theme_stylebox_override("hover", _settings_google_button_style(Color("#FFF1F0")))
	_settings_account_action.add_theme_stylebox_override("pressed", _settings_google_button_style(Color("#FFE0DD")))
	_settings_account_action.focus_mode = Control.FOCUS_ALL
	_settings_account_action.tooltip_text = "Connect or disconnect your Google account"
	_settings_account_action.add_theme_stylebox_override("focus", _settings_google_button_style(Color("#FFF1F0")))
	_settings_account_action.pressed.connect(_on_settings_account_action_pressed)
	var gmail_content := HBoxContainer.new()
	gmail_content.name = "GmailButtonContent"
	gmail_content.alignment = BoxContainer.ALIGNMENT_CENTER
	gmail_content.add_theme_constant_override("separation", 14)
	gmail_content.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_settings_account_action.add_child(gmail_content)
	var gmail_icon := TextureRect.new()
	gmail_icon.name = "GmailIcon"
	gmail_icon.texture = load("res://assets/ui/gmail-mark.svg") as Texture2D
	gmail_icon.custom_minimum_size = Vector2(44, 44)
	gmail_icon.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	gmail_icon.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	gmail_icon.mouse_filter = Control.MOUSE_FILTER_IGNORE
	gmail_content.add_child(gmail_icon)
	var gmail_text := RichTextLabel.new()
	gmail_text.name = "GmailButtonText"
	gmail_text.bbcode_enabled = true
	gmail_text.fit_content = true
	gmail_text.scroll_active = false
	gmail_text.autowrap_mode = TextServer.AUTOWRAP_OFF
	gmail_text.selection_enabled = false
	gmail_text.mouse_filter = Control.MOUSE_FILTER_IGNORE
	gmail_text.add_theme_font_size_override("normal_font_size", _settings_font_size(23))
	gmail_text.text = "[center][color=#EA4335]Continue with [/color][color=#4285F4]G[/color][color=#EA4335]o[/color][color=#FBBC05]o[/color][color=#4285F4]g[/color][color=#34A853]l[/color][color=#EA4335]e[/color][/center]"
	gmail_content.add_child(gmail_text)
	_settings_account_action.pivot_offset = Vector2(panel_width * 0.5 - 22 * compact_scale, 31 * compact_scale)
	_settings_account_action.mouse_entered.connect(func() -> void: _settings_button_hover(_settings_account_action, true))
	_settings_account_action.mouse_exited.connect(func() -> void: _settings_button_hover(_settings_account_action, false))
	_settings_account_action.pressed.connect(func() -> void: _settings_button_press(_settings_account_action))
	account_content.add_child(_settings_account_action)
	_refresh_settings_account_section()
	# Guests must land on Account so the Google sign-in action is immediately visible.
	# Keep the City tab as the default for authenticated Mayors.
	tabs.current_tab = 2 if not PlayerAccountManager.is_authenticated() else 0
	tabs.tab_changed.connect(_on_settings_tab_changed.bind(tabs))
	_on_settings_tab_changed(tabs.current_tab, tabs)


func _refresh_settings_profile_avatar() -> void:
	if not is_instance_valid(_settings_profile_avatar) or not PlayerAccountManager.is_authenticated():
		return
	var frame := _settings_profile_avatar.get_parent() as Control
	if is_instance_valid(frame):
		frame.visible = true
	# Profile artwork is bundled with the game; account settings must render offline.
	_settings_profile_avatar.texture = null
	if is_instance_valid(_settings_avatar_placeholder):
		_settings_avatar_placeholder.show()


func _on_settings_profile_avatar_downloaded(
	result: int,
	response_code: int,
	_headers: PackedStringArray,
	body: PackedByteArray,
	request: HTTPRequest,
	avatar_url: String
) -> void:
	# Compatibility decoder only: normal HUD operation uses the bundled avatar
	# artwork and deliberately does not initiate a remote profile-photo request.
	if is_instance_valid(request):
		request.queue_free()
	if avatar_url.is_empty() or _settings_avatar_request_url != avatar_url:
		return
	_settings_avatar_request_url = ""
	if result != HTTPRequest.RESULT_SUCCESS or response_code != 200 or body.is_empty() or body.size() > 4 * 1024 * 1024:
		_restore_settings_profile_avatar_fallback()
		return

	var avatar_image := Image.new()
	var decode_error := ERR_FILE_UNRECOGNIZED
	if body.size() >= 8 and body.slice(0, 8) == PackedByteArray([137, 80, 78, 71, 13, 10, 26, 10]):
		decode_error = avatar_image.load_png_from_buffer(body)
	elif body.size() >= 3 and body[0] == 255 and body[1] == 216 and body[2] == 255:
		decode_error = avatar_image.load_jpg_from_buffer(body)
	elif body.size() >= 12 and body.slice(0, 4).get_string_from_ascii() == "RIFF" and body.slice(8, 12).get_string_from_ascii() == "WEBP":
		decode_error = avatar_image.load_webp_from_buffer(body)
	if decode_error != OK or avatar_image.is_empty():
		_restore_settings_profile_avatar_fallback()
		return
	if avatar_image.get_width() < 1 or avatar_image.get_height() < 1 or avatar_image.get_width() > 1024 or avatar_image.get_height() > 1024:
		_restore_settings_profile_avatar_fallback()
		return
	if not is_instance_valid(_settings_profile_avatar) or not is_instance_valid(_settings_avatar_placeholder):
		return
	_settings_profile_avatar.texture = ImageTexture.create_from_image(avatar_image)
	_settings_avatar_placeholder.hide()
	var avatar_frame := _settings_profile_avatar.get_parent() as Control
	if is_instance_valid(avatar_frame):
		avatar_frame.show()


func _restore_settings_profile_avatar_fallback() -> void:
	if is_instance_valid(_settings_profile_avatar):
		_settings_profile_avatar.texture = null
	if is_instance_valid(_settings_avatar_placeholder):
		_settings_avatar_placeholder.show()
	if is_instance_valid(_settings_profile_avatar):
		var avatar_frame := _settings_profile_avatar.get_parent() as Control
		if is_instance_valid(avatar_frame):
			avatar_frame.show()


func _settings_add_page_padding(scroll: ScrollContainer, content: Control, compact_scale: float) -> void:
	var padding := MarginContainer.new()
	padding.name = "SettingsPagePadding"
	padding.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	padding.size_flags_vertical = Control.SIZE_EXPAND_FILL
	padding.add_theme_constant_override("margin_left", roundi(14.0 * compact_scale))
	padding.add_theme_constant_override("margin_right", roundi(14.0 * compact_scale))
	padding.add_theme_constant_override("margin_top", roundi(12.0 * compact_scale))
	padding.add_theme_constant_override("margin_bottom", roundi(12.0 * compact_scale))
	scroll.add_child(padding)
	padding.add_child(content)


func _on_settings_tab_changed(tab_index: int, tabs: TabContainer) -> void:
	if not is_instance_valid(tabs) or tab_index < 0 or tab_index >= tabs.get_tab_count():
		return
	var page := tabs.get_tab_control(tab_index) as Control
	if not is_instance_valid(page):
		return
	page.modulate.a = 0.72
	var tween := page.create_tween()
	tween.tween_property(page, "modulate:a", 1.0, 0.16).set_trans(Tween.TRANS_CUBIC).set_ease(Tween.EASE_OUT)


func _settings_google_button_style(fill: Color) -> StyleBoxFlat:
	var style := StyleBoxFlat.new()
	style.bg_color = fill
	style.border_color = Color("#EA4335")
	style.set_border_width_all(2)
	style.set_corner_radius_all(16)
	style.shadow_color = Color(0.55, 0.12, 0.10, 0.24)
	style.shadow_size = 6
	style.shadow_offset = Vector2(0, 4)
	style.content_margin_left = 14
	style.content_margin_right = 14
	style.content_margin_top = 8
	style.content_margin_bottom = 8
	return style


func _settings_action_style(fill: Color) -> StyleBoxFlat:
	var style := StyleBoxFlat.new()
	style.bg_color = fill
	style.border_color = Color("#D7F7FF", 0.48)
	style.set_border_width_all(1)
	style.set_corner_radius_all(15)
	style.shadow_color = Color(0.01, 0.04, 0.10, 0.38)
	style.shadow_size = 7
	style.shadow_offset = Vector2(0, 4)
	style.content_margin_left = 14
	style.content_margin_right = 14
	style.content_margin_top = 10
	style.content_margin_bottom = 10
	return style


func _settings_green_button_style(fill: Color) -> StyleBoxFlat:
	var style := StyleBoxFlat.new()
	style.bg_color = fill
	style.border_color = Color("#B6F2FF")
	style.set_border_width_all(1)
	style.border_width_bottom = 4
	style.set_corner_radius_all(16)
	style.shadow_color = Color(0.01, 0.04, 0.10, 0.38)
	style.shadow_size = 6
	style.shadow_offset = Vector2(0, 4)
	style.content_margin_left = 16
	style.content_margin_right = 16
	style.content_margin_top = 12
	style.content_margin_bottom = 14
	return style


func _settings_close_style(fill: Color) -> StyleBoxFlat:
	var style := StyleBoxFlat.new()
	style.bg_color = fill
	style.border_color = Color("#67D7F6")
	style.set_border_width_all(1)
	style.set_corner_radius_all(36)
	style.shadow_color = Color(0.01, 0.04, 0.10, 0.32)
	style.shadow_size = 6
	style.shadow_offset = Vector2(0, 4)
	return style


func _settings_button_hover(button: Control, hovered: bool) -> void:
	if not is_instance_valid(button):
		return
	var target := Color(1.045, 1.065, 1.08, 1.0) if hovered else Color.WHITE
	var tween := button.create_tween()
	tween.tween_property(button, "modulate", target, 0.12).set_trans(Tween.TRANS_CUBIC).set_ease(Tween.EASE_OUT)


func _settings_button_press(button: Control) -> void:
	if not is_instance_valid(button):
		return
	var tween := button.create_tween()
	tween.tween_property(button, "modulate", Color(0.88, 0.94, 0.98, 1.0), 0.055).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_OUT)
	tween.tween_property(button, "modulate", Color.WHITE, 0.12).set_trans(Tween.TRANS_CUBIC).set_ease(Tween.EASE_OUT)


func _add_settings_action(parent: GridContainer, node_name: String, caption: String, action: Callable) -> void:
	var compact_scale := minf(1.0, get_viewport().get_visible_rect().size.y / 520.0)
	var button := Button.new()
	button.name = node_name
	button.text = caption
	var icon_by_action := {
		"SettingsAboutButton": "info",
		"SettingsChangeCityNameButton": "level",
		"SettingsHelpButton": "info",
		"SettingsNotificationsButton": "warning",
		"SettingsWalletButton": "money"
	}
	var action_icon_id := str(icon_by_action.get(node_name, ""))
	if not action_icon_id.is_empty():
		button.icon = Icons.get_icon_tex(action_icon_id)
		button.icon_alignment = HORIZONTAL_ALIGNMENT_LEFT
		button.expand_icon = false
		button.add_theme_constant_override("h_separation", 14 * compact_scale)
	button.custom_minimum_size = Vector2(0, 66 * compact_scale)
	button.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	button.size_flags_vertical = Control.SIZE_EXPAND_FILL
	button.add_theme_font_size_override("font_size", _settings_font_size(21))
	button.add_theme_color_override("font_color", Color("#F5FBFF"))
	button.add_theme_color_override("font_shadow_color", Color("#12334C"))
	button.add_theme_constant_override("shadow_offset_x", 1)
	button.add_theme_constant_override("shadow_offset_y", 2)
	button.add_theme_stylebox_override("normal", _settings_green_button_style(Color("#23658B")))
	button.add_theme_stylebox_override("hover", _settings_green_button_style(Color("#2C85AF")))
	button.add_theme_stylebox_override("pressed", _settings_green_button_style(Color("#164A6D")))
	button.focus_mode = Control.FOCUS_ALL
	button.tooltip_text = caption
	button.add_theme_stylebox_override("focus", _settings_green_button_style(Color("#2C85AF")))
	button.pivot_offset = button.custom_minimum_size * 0.5
	button.mouse_entered.connect(func() -> void: _settings_button_hover(button, true))
	button.mouse_exited.connect(func() -> void: _settings_button_hover(button, false))
	button.pressed.connect(func() -> void: _settings_button_press(button))
	button.pressed.connect(action)
	parent.add_child(button)


func _add_settings_switch(parent: GridContainer, node_name: String, caption: String, enabled: bool, setter: Callable) -> void:
	var compact_scale := clampf(get_viewport().get_visible_rect().size.y / 520.0, 0.86, 1.0)
	var row := HBoxContainer.new()
	row.name = node_name + "Row"
	row.add_theme_constant_override("separation", 20)
	row.alignment = BoxContainer.ALIGNMENT_BEGIN
	parent.add_child(row)
	var toggle := Button.new()
	toggle.name = node_name
	toggle.toggle_mode = true
	toggle.button_pressed = enabled
	toggle.text = "On" if enabled else "Off"
	toggle.custom_minimum_size = Vector2(96, maxf(44.0, 52.0 * compact_scale))
	toggle.add_theme_font_size_override("font_size", _settings_font_size(20))
	toggle.add_theme_color_override("font_color", Color("#FFFFFF"))
	toggle.add_theme_color_override("font_shadow_color", Color("#385C00"))
	toggle.add_theme_constant_override("shadow_offset_x", 1)
	toggle.add_theme_constant_override("shadow_offset_y", 2)
	toggle.add_theme_stylebox_override("normal", _settings_green_button_style(Color("#286D91")))
	toggle.add_theme_stylebox_override("hover", _settings_green_button_style(Color("#3598BD")))
	toggle.add_theme_stylebox_override("pressed", _settings_green_button_style(Color("#175273")))
	toggle.focus_mode = Control.FOCUS_ALL
	toggle.tooltip_text = caption
	toggle.add_theme_stylebox_override("focus", _settings_green_button_style(Color("#3598BD")))
	toggle.pivot_offset = toggle.custom_minimum_size * 0.5
	toggle.mouse_entered.connect(func() -> void: _settings_button_hover(toggle, true))
	toggle.mouse_exited.connect(func() -> void: _settings_button_hover(toggle, false))
	toggle.toggled.connect(func(value: bool) -> void:
		toggle.text = "On" if value else "Off"
		setter.call(value)
	)
	row.add_child(toggle)
	var label := Label.new()
	label.name = node_name + "Label"
	label.text = caption
	label.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	label.add_theme_font_size_override("font_size", _settings_font_size(22))
	label.add_theme_color_override("font_color", Color("#F2FAFF"))
	row.add_theme_color_override("font_shadow_color", Color("#0A2338"))
	label.add_theme_constant_override("shadow_offset_x", 1)
	label.add_theme_constant_override("shadow_offset_y", 1)
	row.add_child(label)


func _close_settings_dialogs() -> void:
	# A settings sub-form consists of a hidden compatibility Window and a
	# visible HUD Control overlay. Clear both synchronously; otherwise an old
	# overlay can keep owning touch input after Settings is reopened.
	for child in get_children().duplicate():
		if child is Window and (
			str(child.name).begins_with("Settings")
			or str(child.name).begins_with("NotificationSettings")
			or str(child.name).begins_with("WalletPurchaseInfo")
		):
			_close_settings_modal(child)
	for child in get_children().duplicate():
		if child is Control and _is_settings_modal_overlay(str(child.name)):
			_detach_settings_modal_overlay(child)


func _is_settings_modal_overlay(node_name: String) -> bool:
	return node_name.ends_with("Overlay") and (
		node_name.begins_with("Settings")
		or node_name.begins_with("NotificationSettings")
		or node_name.begins_with("WalletPurchaseInfo")
	)


func _detach_settings_modal_overlay(overlay: Control) -> void:
	if not is_instance_valid(overlay):
		return
	overlay.hide()
	overlay.mouse_filter = Control.MOUSE_FILTER_IGNORE
	if overlay.get_parent() == self:
		remove_child(overlay)
	if not overlay.is_queued_for_deletion():
		overlay.queue_free()


func _close_settings_modal(dialog: Window) -> void:
	if not is_instance_valid(dialog):
		return
	var overlay := get_node_or_null(str(dialog.name) + "Overlay") as Control
	if is_instance_valid(overlay):
		_detach_settings_modal_overlay(overlay)
	dialog.hide()
	if dialog.get_parent() == self:
		remove_child(dialog)
	if not dialog.is_queued_for_deletion():
		dialog.queue_free()


func _style_settings_dialog(dialog: AcceptDialog, size: Vector2i) -> void:
	# Render settings sub-forms inside the game's CanvasLayer. Native Window
	# popups can capture the HTML5/mobile input stream and make the city appear
	# frozen after a tap. The hidden Window remains only as a compatibility
	# handle for existing settings state and automated tests.
	var viewport_size := get_viewport().get_visible_rect().size
	var scale_factor := maxf(0.62, minf(_ui_scale, minf(viewport_size.x / 360.0, viewport_size.y / 280.0)))
	dialog.visible = false
	var overlay := Control.new()
	overlay.name = str(dialog.name) + "Overlay"
	overlay.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	overlay.z_index = 230 + get_child_count()
	overlay.mouse_filter = Control.MOUSE_FILTER_STOP
	add_child(overlay)
	var backdrop := ColorRect.new()
	backdrop.name = "SettingsDialogBackdrop"
	backdrop.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	backdrop.color = Color(0.005, 0.015, 0.03, 0.82)
	backdrop.mouse_filter = Control.MOUSE_FILTER_STOP
	overlay.add_child(backdrop)
	var center := CenterContainer.new()
	center.name = "SettingsDialogCenter"
	center.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	center.mouse_filter = Control.MOUSE_FILTER_IGNORE
	overlay.add_child(center)
	var panel := PanelContainer.new()
	panel.name = "SettingsDialogPanel"
	panel.custom_minimum_size = Vector2(minf(float(size.x), viewport_size.x * 0.92), minf(float(size.y), viewport_size.y * 0.84))
	panel.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
	panel.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	panel.mouse_filter = Control.MOUSE_FILTER_STOP
	var panel_style := StyleBoxFlat.new()
	panel_style.bg_color = Color("#142E49")
	panel_style.border_color = Color("#51D4F3")
	panel_style.set_border_width_all(2)
	panel_style.set_corner_radius_all(22)
	panel_style.shadow_color = Color(0.01, 0.04, 0.12, 0.58)
	panel_style.shadow_size = 22
	panel_style.shadow_offset = Vector2(0, 8)
	panel_style.content_margin_left = 20 * scale_factor
	panel_style.content_margin_right = 20 * scale_factor
	panel_style.content_margin_top = 16 * scale_factor
	panel_style.content_margin_bottom = 16 * scale_factor
	panel.add_theme_stylebox_override("panel", panel_style)
	center.add_child(panel)
	var layout := VBoxContainer.new()
	layout.name = "SettingsDialogLayout"
	layout.add_theme_constant_override("separation", 12 * scale_factor)
	layout.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	layout.size_flags_vertical = Control.SIZE_EXPAND_FILL
	panel.add_child(layout)
	var heading := HBoxContainer.new()
	heading.name = "SettingsDialogHeading"
	layout.add_child(heading)
	var title := Label.new()
	title.text = dialog.title
	title.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	title.add_theme_font_size_override("font_size", _settings_font_size(22))
	title.add_theme_color_override("font_color", Color("#F5FBFF"))
	heading.add_child(title)
	var close := Button.new()
	close.name = "SettingsDialogClose"
	close.text = "✕"
	close.custom_minimum_size = Vector2(46, 46) * scale_factor
	close.add_theme_font_size_override("font_size", _settings_font_size(22))
	close.add_theme_stylebox_override("normal", _settings_close_style(Color("#244C6C")))
	close.add_theme_stylebox_override("hover", _settings_close_style(Color("#2D789D")))
	close.pressed.connect(_close_settings_modal.bind(dialog))
	heading.add_child(close)
	var scroll := ScrollContainer.new()
	scroll.name = "SettingsDialogScroll"
	scroll.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	scroll.size_flags_vertical = Control.SIZE_EXPAND_FILL
	scroll.custom_minimum_size = Vector2(0, minf(float(size.y) * 0.66, viewport_size.y * 0.66))
	scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	scroll.vertical_scroll_mode = ScrollContainer.SCROLL_MODE_AUTO
	layout.add_child(scroll)
	var body := VBoxContainer.new()
	body.name = "SettingsDialogBody"
	body.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	body.add_theme_constant_override("separation", 10 * scale_factor)
	scroll.add_child(body)
	if not dialog.dialog_text.strip_edges().is_empty():
		var message := Label.new()
		message.name = "SettingsDialogMessage"
		message.text = dialog.dialog_text
		message.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		message.add_theme_color_override("font_color", Color("#D7EAF7"))
		message.add_theme_font_size_override("font_size", _popup_font_size(17))
		body.add_child(message)
		dialog.dialog_text = ""
	for child in dialog.get_children():
		if child is Control:
			dialog.remove_child(child)
			body.add_child(child)
	dialog.tree_exiting.connect(func() -> void:
		if is_instance_valid(overlay) and not overlay.is_queued_for_deletion():
			overlay.queue_free()
	)
	dialog.close_requested.connect(_close_settings_modal.bind(dialog))
	close.call_deferred("grab_focus")


func _show_settings_about() -> void:
	var dialog := AcceptDialog.new()
	dialog.name = "SettingsAboutDialog"
	dialog.title = "About Mshin · Advanced settings"
	var viewport_size := get_viewport().get_visible_rect().size
	var advanced_scroll := ScrollContainer.new()
	advanced_scroll.name = "AdvancedSettingsScroll"
	advanced_scroll.custom_minimum_size = Vector2(0, minf(480.0, viewport_size.y * 0.62))
	advanced_scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	advanced_scroll.vertical_scroll_mode = ScrollContainer.SCROLL_MODE_AUTO
	dialog.add_child(advanced_scroll)
	var content := VBoxContainer.new()
	content.name = "AdvancedSettingsContent"
	content.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	content.add_theme_constant_override("separation", 10)
	advanced_scroll.add_child(content)
	var about_text := Label.new()
	about_text.text = "Mshin City Builder — build, grow and manage your own city. Your progress is saved locally and can be synchronized after signing in with Google."
	about_text.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	content.add_child(about_text)
	var graphics_heading := Label.new()
	graphics_heading.text = "3D GRAPHICS QUALITY"
	content.add_child(graphics_heading)
	var graphics_select := OptionButton.new()
	graphics_select.name = "GraphicsQualitySelect"
	var quality_names := GraphicsSettingsManager.get_quality_names()
	for quality_name in quality_names:
		var preset: Dictionary = GraphicsSettingsManager.get_quality_preset(quality_name)
		graphics_select.add_item(str(preset.get("label", quality_name.capitalize())))
	graphics_select.select(quality_names.find(GraphicsSettingsManager.quality))
	graphics_select.item_selected.connect(_on_graphics_quality_selected)
	content.add_child(graphics_select)
	var audio_heading := Label.new()
	audio_heading.text = "ADVANCED VOLUME"
	content.add_child(audio_heading)
	_add_audio_setting_slider(content, "MasterVolumeSlider", "Master volume", AudioManager.master_volume, AudioManager.set_master_volume)
	_add_audio_setting_slider(content, "SfxVolumeSlider", "Sound effects", AudioManager.sfx_volume, AudioManager.set_sfx_volume)
	var benchmark := Button.new()
	benchmark.name = "RunDeviceBenchmarkButton"
	benchmark.text = "Run 30-second device test"
	benchmark.pressed.connect(_start_performance_benchmark)
	content.add_child(benchmark)
	add_child(dialog)
	dialog.confirmed.connect(_close_settings_modal.bind(dialog))
	dialog.canceled.connect(_close_settings_modal.bind(dialog))
	_style_settings_dialog(dialog, Vector2i(roundi(minf(720.0, viewport_size.x * 0.90)), roundi(minf(640.0, viewport_size.y * 0.88))))



func _confirm_test_inventory_grant() -> void:
	var dialog := ConfirmationDialog.new()
	dialog.name = "GrantTestInventoryConfirmation"
	dialog.title = "Developer Test Inventory"
	dialog.dialog_text = "Add 500 of every registered raw material and product to the current inventory, and increase warehouse capacity by 10,000?\n\nThis is a test-only grant and changes the current city's saved inventory."
	dialog.ok_button_text = "Add 500 Each + 10,000 Capacity"
	dialog.cancel_button_text = "Cancel"
	add_child(dialog)
	dialog.confirmed.connect(func() -> void:
		var result: Dictionary = StorageManager.fill_catalog_inventory_for_testing(
			ProductionManager.raw_materials,
			ProductionManager.crafted_items,
			ProductionManager.store_catalog,
			500
		)
		var report := AcceptDialog.new()
		report.name = "TestInventoryGrantResult"
		report.title = "Test Inventory"
		if bool(result.get("success", false)):
			report.dialog_text = "Inventory updated.\n%d item types · %s items added · %s total items · +%s capacity (now %s)." % [
				int(result.get("item_types", 0)),
				str(result.get("total_added", 0)),
				str(result.get("total_items", 0)),
				str(result.get("capacity_added", 0)),
				str(result.get("capacity", 0))
			]
		else:
			report.dialog_text = "Inventory could not be updated: " + str(result.get("reason", "unknown error"))
		add_child(report)
		report.popup_centered()
		report.confirmed.connect(report.queue_free)
		report.canceled.connect(report.queue_free)
	)
	dialog.canceled.connect(dialog.queue_free)
	dialog.confirmed.connect(dialog.queue_free)
	dialog.popup_centered()

func _show_settings_help() -> void:
	_close_settings_panel()
	var scene := get_tree().current_scene
	var guide := scene.get_node_or_null("TutorialGuide") if scene != null else null
	if is_instance_valid(guide) and guide.has_method("open_help"):
		guide.open_help()
		return
	var dialog := AcceptDialog.new()
	dialog.name = "SettingsHelpDialog"
	dialog.title = "How to play"
	dialog.dialog_text = "Build roads first, then place buildings beside connected roads.\n\nTap a building to manage it. Drag production items into an empty queue slot. Use the bottom action bar for storage, city needs, trade, regions and saving."
	add_child(dialog)
	dialog.confirmed.connect(_close_settings_modal.bind(dialog))
	dialog.canceled.connect(_close_settings_modal.bind(dialog))
	_style_settings_dialog(dialog, Vector2i(640, 360))


func _show_change_city_name() -> void:
	if not PlayerAccountManager.is_authenticated():
		if is_instance_valid(_settings_account_status):
			_settings_account_status.text = "Sign in with Google before registering or renaming your city."
		return
	# Keep one registration modal at the HUD CanvasLayer root. A nested modal
	# inherits the Settings overlay's input/lifetime stack and can become
	# inaccessible when the overlay is rebuilt or the mobile viewport changes.
	var existing_modal := find_child("ChangeCityNameDialog", true, false) as Control
	if is_instance_valid(existing_modal):
		var existing_input := existing_modal.find_child("CityNameInput", true, false) as LineEdit
		if is_instance_valid(existing_input):
			existing_input.focus_mode = Control.FOCUS_ALL
			existing_input.grab_focus()
			existing_input.select_all()
		return
	var viewport_size := get_viewport().get_visible_rect().size
	_city_registration_initial_viewport_size = viewport_size
	_city_registration_keyboard_requested_at_ms = 0
	_city_registration_ime_height_observed = false
	_city_registration_viewport_was_resized = false
	var compact_landscape := viewport_size.x > viewport_size.y and viewport_size.y < 560.0
	# Use an independent, highest-priority CanvasLayer. A high z_index inside
	# the HUD CanvasLayer is not sufficient when another UI owns a later layer.
	# The modal now renders and receives pointer input above every game panel.
	var modal_canvas_layer := CanvasLayer.new()
	modal_canvas_layer.name = "CityRegistrationModalCanvasLayer"
	modal_canvas_layer.layer = 127
	modal_canvas_layer.process_mode = Node.PROCESS_MODE_ALWAYS
	add_child(modal_canvas_layer)

	var modal_layer := Control.new()
	modal_layer.name = "ChangeCityNameDialog"
	modal_layer.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	modal_layer.z_index = 0
	modal_layer.mouse_filter = Control.MOUSE_FILTER_STOP
	modal_layer.focus_mode = Control.FOCUS_ALL
	modal_layer.process_mode = Node.PROCESS_MODE_ALWAYS
	modal_canvas_layer.add_child(modal_layer)
	_city_registration_previous_tree_paused = get_tree().paused
	_city_registration_previous_hud_process_mode = process_mode
	_city_registration_modal_active = true
	# HUD owns the native-touch router in _input(). Keep it alive while the
	# game tree is paused so mobile taps can activate modal controls.
	process_mode = Node.PROCESS_MODE_ALWAYS
	get_tree().paused = true
	modal_canvas_layer.tree_exiting.connect(_release_city_registration_modal_state)
	if is_instance_valid(settings_overlay):
		settings_overlay.hide()

	var backdrop := ColorRect.new()
	backdrop.name = "CityNameModalBackdrop"
	backdrop.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	backdrop.color = Color(0.005, 0.015, 0.03, 0.84)
	backdrop.mouse_filter = Control.MOUSE_FILTER_STOP
	modal_layer.add_child(backdrop)

	# Scroll the complete card, not only its inner form. This prevents the
	# header, close action and Save/Cancel row from being clipped by a landscape
	# viewport or the on-screen keyboard.
	var form_scroll := ScrollContainer.new()
	form_scroll.name = "CityNameFormScroll"
	form_scroll.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	form_scroll.offset_left = 14.0
	form_scroll.offset_right = -14.0
	form_scroll.offset_top = 12.0
	form_scroll.offset_bottom = -12.0
	form_scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	form_scroll.vertical_scroll_mode = ScrollContainer.SCROLL_MODE_AUTO
	form_scroll.mouse_filter = Control.MOUSE_FILTER_STOP
	modal_layer.add_child(form_scroll)

	var center := CenterContainer.new()
	center.name = "CityNameModalCenter"
	center.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	center.mouse_filter = Control.MOUSE_FILTER_IGNORE
	form_scroll.add_child(center)

	var panel := PanelContainer.new()
	panel.name = "CityNameModalPanel"
	panel.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
	var panel_style := StyleBoxFlat.new()
	panel_style.bg_color = Color("#142E49")
	panel_style.border_color = Color("#51D4F3")
	panel_style.set_border_width_all(2)
	panel_style.set_corner_radius_all(22)
	panel_style.shadow_color = Color(0.01, 0.04, 0.12, 0.62)
	panel_style.shadow_size = 22
	panel_style.shadow_offset = Vector2(0, 8)
	panel.add_theme_stylebox_override("panel", panel_style)
	center.add_child(panel)

	var content := VBoxContainer.new()
	content.name = "CityNameForm"
	content.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	content.add_theme_constant_override("separation", 12)
	panel.add_child(content)

	var modal_header := HBoxContainer.new()
	modal_header.name = "CityNameModalHeader"
	modal_header.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	modal_header.alignment = BoxContainer.ALIGNMENT_END
	content.add_child(modal_header)

	var close_button := Button.new()
	close_button.name = "CityNameClose"
	close_button.text = "×"
	close_button.tooltip_text = "Close city registration"
	close_button.custom_minimum_size = Vector2(46, 46)
	close_button.focus_mode = Control.FOCUS_ALL
	close_button.mouse_filter = Control.MOUSE_FILTER_STOP
	close_button.add_theme_font_size_override("font_size", _settings_font_size(28))
	close_button.add_theme_color_override("font_color", Color("#EAF8FF"))
	close_button.add_theme_stylebox_override("normal", _settings_action_style(Color("#294A64")))
	close_button.add_theme_stylebox_override("hover", _settings_action_style(Color("#3A6684")))
	close_button.add_theme_stylebox_override("pressed", _settings_action_style(Color("#1D3A52")))
	close_button.pressed.connect(_close_city_registration_modal.bind(modal_layer))
	modal_header.add_child(close_button)

	var heading := Label.new()
	heading.name = "CityNameHeading"
	heading.text = "REGISTER YOUR CITY"
	heading.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	heading.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	heading.add_theme_font_size_override("font_size", _settings_font_size(25))
	heading.add_theme_color_override("font_color", Color("#F5FBFF"))
	content.add_child(heading)

	var description := Label.new()
	description.name = "CityNameDescription"
	description.text = "Choose a name for your city. You can change it again later."
	description.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	description.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	description.add_theme_font_size_override("font_size", _settings_font_size(16))
	description.add_theme_color_override("font_color", Color("#C4DDED"))
	content.add_child(description)

	var field_label := Label.new()
	field_label.name = "CityNameFieldLabel"
	field_label.text = "CITY NAME"
	field_label.add_theme_font_size_override("font_size", _settings_font_size(13))
	field_label.add_theme_color_override("font_color", Color("#B9D7E8"))
	content.add_child(field_label)

	var input := LineEdit.new()
	input.name = "CityNameInput"
	input.text = GameManager.city_name
	input.max_length = 15
	input.placeholder_text = "Tap here to enter your city name"
	input.editable = true
	input.focus_mode = Control.FOCUS_ALL
	input.mouse_filter = Control.MOUSE_FILTER_STOP
	input.virtual_keyboard_enabled = true
	input.virtual_keyboard_type = LineEdit.KEYBOARD_TYPE_DEFAULT
	input.select_all_on_focus = true
	input.caret_blink = true
	input.caret_blink_interval = 0.55
	input.custom_minimum_size = Vector2(0, 60)
	input.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	input.add_theme_font_size_override("font_size", _settings_font_size(21))
	input.add_theme_color_override("font_color", Color("#142B45"))
	input.add_theme_color_override("font_placeholder_color", Color("#758A9A"))
	input.add_theme_color_override("caret_color", Color("#007FAE"))
	input.add_theme_color_override("selection_color", Color("#B9E9FF"))
	input.add_theme_color_override("font_selected_color", Color("#102B40"))
	input.add_theme_stylebox_override("normal", _city_name_input_style(false))
	input.add_theme_stylebox_override("focus", _city_name_input_style(true))
	content.add_child(input)
	input.gui_input.connect(_on_city_name_input_gui_input.bind(input, form_scroll))
	input.focus_entered.connect(func() -> void:
		call_deferred("_refresh_city_registration_modal_after_keyboard", modal_layer, form_scroll, center, panel, panel_style, input)
	)
	input.focus_exited.connect(_on_city_registration_input_focus_exited.bind(modal_layer, form_scroll, center, panel, panel_style, input))

	var validation := Label.new()
	validation.name = "CityNameValidation"
	validation.text = "%d / 15 characters" % input.text.length()
	validation.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	validation.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	validation.add_theme_font_size_override("font_size", _settings_font_size(14))
	validation.add_theme_color_override("font_color", Color("#A8D7EB"))
	content.add_child(validation)

	var actions: BoxContainer = VBoxContainer.new() if compact_landscape else HBoxContainer.new()
	actions.name = "CityNameActions"
	actions.alignment = BoxContainer.ALIGNMENT_CENTER
	actions.add_theme_constant_override("separation", 10 if compact_landscape else 12)
	content.add_child(actions)

	var cancel_button := Button.new()
	cancel_button.name = "CityNameCancel"
	cancel_button.text = "Cancel"
	cancel_button.focus_mode = Control.FOCUS_ALL
	cancel_button.mouse_filter = Control.MOUSE_FILTER_STOP
	cancel_button.custom_minimum_size = Vector2(0, 50)
	cancel_button.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	cancel_button.add_theme_font_size_override("font_size", _settings_font_size(18))
	cancel_button.add_theme_stylebox_override("normal", _settings_action_style(Color("#31516B")))
	cancel_button.add_theme_stylebox_override("hover", _settings_action_style(Color("#426B88")))
	cancel_button.pressed.connect(_close_city_registration_modal.bind(modal_layer))
	actions.add_child(cancel_button)

	var save_button := Button.new()
	save_button.name = "CityNameSave"
	save_button.text = "Save City"
	save_button.focus_mode = Control.FOCUS_ALL
	save_button.mouse_filter = Control.MOUSE_FILTER_STOP
	save_button.custom_minimum_size = Vector2(0, 50)
	save_button.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	save_button.add_theme_font_size_override("font_size", _settings_font_size(18))
	save_button.add_theme_stylebox_override("normal", _settings_green_button_style(Color("#16865F")))
	save_button.add_theme_stylebox_override("hover", _settings_green_button_style(Color("#20A879")))
	save_button.add_theme_stylebox_override("pressed", _settings_green_button_style(Color("#116346")))
	actions.add_child(save_button)

	input.text_changed.connect(func(next_text: String) -> void:
		validation.text = "%d / 15 characters" % next_text.length()
		var valid_name := not next_text.strip_edges().is_empty()
		save_button.disabled = not valid_name
		validation.add_theme_color_override("font_color", Color("#A8D7EB") if valid_name else Color("#FFB8A8"))
	)
	save_button.disabled = input.text.strip_edges().is_empty()
	save_button.pressed.connect(_save_city_name_from_form.bind(input, validation, save_button, modal_layer))
	input.text_submitted.connect(func(_submitted_text: String) -> void:
		if not save_button.disabled:
			_save_city_name_from_form(input, validation, save_button, modal_layer)
	)

	# Keep the action row above the field on short landscape screens. The full
	# card remains scrollable, so Save/Cancel and the focused field stay reachable.
	if compact_landscape:
		content.move_child(actions, 4)
	modal_layer.modulate.a = 0.0
	var entrance := modal_layer.create_tween()
	entrance.tween_property(modal_layer, "modulate:a", 1.0, 0.14).set_trans(Tween.TRANS_CUBIC).set_ease(Tween.EASE_OUT)
	_update_city_registration_modal_layout(modal_layer, form_scroll, center, panel, panel_style, input)
	modal_layer.resized.connect(_update_city_registration_modal_layout.bind(modal_layer, form_scroll, center, panel, panel_style, input))


func _on_city_name_input_gui_input(event: InputEvent, input: LineEdit, form_scroll: ScrollContainer) -> void:
	var pressed := false
	if event is InputEventMouseButton:
		pressed = event.pressed and event.button_index == MOUSE_BUTTON_LEFT
	elif event is InputEventScreenTouch:
		pressed = event.pressed
	if not pressed or not is_instance_valid(input):
		return
	input.editable = true
	input.focus_mode = Control.FOCUS_ALL
	input.grab_focus()
	# A deliberate tap starts a clean replacement edit; the selection and blinking
	# caret make the active field obvious on both desktop and mobile.
	input.select_all()
	_request_city_registration_keyboard(input)
	if is_instance_valid(form_scroll):
		form_scroll.call_deferred("ensure_control_visible", input)


func _city_name_input_style(focused: bool) -> StyleBoxFlat:
	var style := StyleBoxFlat.new()
	style.bg_color = Color("#FFFFFF")
	style.border_color = Color("#0789B8") if focused else Color("#AFC4D2")
	style.set_border_width_all(3 if focused else 1)
	style.set_corner_radius_all(12)
	style.content_margin_left = 16
	style.content_margin_right = 16
	style.content_margin_top = 12
	style.content_margin_bottom = 12
	return style


func _close_city_registration_modal(modal_layer: Control) -> void:
	_hide_city_registration_keyboard()
	if is_instance_valid(modal_layer):
		var modal_canvas_layer := modal_layer.get_parent() as CanvasLayer
		if is_instance_valid(modal_canvas_layer):
			modal_canvas_layer.queue_free()
		else:
			modal_layer.queue_free()
	_release_city_registration_modal_state()


func _release_city_registration_modal_state() -> void:
	if not _city_registration_modal_active:
		return
	_city_registration_modal_active = false
	if is_inside_tree():
		get_tree().paused = _city_registration_previous_tree_paused
	process_mode = _city_registration_previous_hud_process_mode
	if is_instance_valid(settings_overlay):
		settings_overlay.show()


func _hide_city_registration_keyboard() -> void:
	# Headless/Desktop display servers do not expose a virtual keyboard. Avoid
	# issuing unsupported display-server calls outside mobile/Web runtimes.
	if OS.has_feature("web") or OS.has_feature("android") or OS.has_feature("ios"):
		DisplayServer.virtual_keyboard_hide()
	_city_registration_keyboard_requested_at_ms = 0
	_city_registration_ime_height_observed = false
	_city_registration_viewport_was_resized = false
	_city_registration_initial_viewport_size = Vector2.ZERO


func _refresh_city_registration_modal_after_keyboard(modal_layer: Control, form_scroll: ScrollContainer, center: CenterContainer, panel: PanelContainer, panel_style: StyleBoxFlat, input: LineEdit) -> void:
	await get_tree().process_frame
	await get_tree().process_frame
	_update_city_registration_modal_layout(modal_layer, form_scroll, center, panel, panel_style, input)
	if is_instance_valid(input) and input.has_focus() and is_instance_valid(form_scroll):
		form_scroll.ensure_control_visible(input)


func _update_city_registration_modal_layout(modal_layer: Control, form_scroll: ScrollContainer, center: CenterContainer, panel: PanelContainer, panel_style: StyleBoxFlat, input: LineEdit) -> void:
	if not is_instance_valid(modal_layer) or not is_instance_valid(form_scroll) or not is_instance_valid(center) or not is_instance_valid(panel):
		return
	var viewport_size := get_viewport().get_visible_rect().size
	if viewport_size.x <= 0.0 or viewport_size.y <= 0.0:
		return
	var safe_margin := 14.0 if viewport_size.x < 520.0 else 22.0
	var keyboard_height := 0.0
	var mobile_or_web := OS.has_feature("web") or OS.has_feature("android") or OS.has_feature("ios")
	if mobile_or_web:
		keyboard_height = float(DisplayServer.virtual_keyboard_get_height())
	if keyboard_height > 0.0:
		_city_registration_ime_height_observed = true
	elif _city_registration_keyboard_requested_at_ms > 0 and not _city_registration_ime_height_observed:
		keyboard_height = viewport_size.y * (0.40 if viewport_size.x > viewport_size.y else 0.34)
	var window_size := _city_registration_initial_viewport_size if _city_registration_initial_viewport_size != Vector2.ZERO else Vector2(DisplayServer.window_get_size())
	var input_focused := is_instance_valid(input) and input.has_focus()
	var layout_policy := CityKeyboardLayout.calculate(viewport_size, window_size, keyboard_height, input_focused, safe_margin)
	var layout_signature := "%s|%.1f|%.1f|%.1f" % [str(viewport_size), keyboard_height, float(layout_policy.available_height), float(layout_policy.form_width)]
	if str(modal_layer.get_meta("mshin_keyboard_layout_signature", "")) == layout_signature:
		return
	modal_layer.set_meta("mshin_keyboard_layout_signature", layout_signature)
	var available_height := float(layout_policy.available_height)
	var landscape_ime_layout := bool(layout_policy.landscape_ime_layout)
	# If the IME overlays the app instead of resizing it, shorten the scroll
	# viewport itself so the centered card cannot sit behind the keyboard.
	var overlay_keyboard_height := float(layout_policy.overlay_keyboard_height)
	form_scroll.offset_left = safe_margin
	form_scroll.offset_right = -safe_margin
	form_scroll.offset_top = safe_margin
	form_scroll.offset_bottom = -safe_margin - overlay_keyboard_height
	if landscape_ime_layout:
		# Keep the Godot form in the left portion of the app-owned viewport.
		# The native IME remains OS-owned; its width and position cannot be
		# requested by the game, so this is an adaptive fallback, not a promise
		# that Android will dock its keyboard on the right.
		var left_column_width := viewport_size.x * 0.48
		center.size_flags_horizontal = Control.SIZE_SHRINK_BEGIN
		center.custom_minimum_size = Vector2(left_column_width, maxf(120.0, available_height - safe_margin * 2.0))
		panel.custom_minimum_size.x = float(layout_policy.form_width)
	else:
		center.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		center.custom_minimum_size = Vector2(0.0, maxf(120.0, available_height - safe_margin * 2.0))
		panel.custom_minimum_size.x = float(layout_policy.form_width)
	var horizontal_padding := 22.0 if panel.custom_minimum_size.x >= 420.0 else 14.0
	var vertical_padding := 18.0 if available_height >= 420.0 else 9.0
	panel_style.content_margin_left = horizontal_padding
	panel_style.content_margin_right = horizontal_padding
	panel_style.content_margin_top = vertical_padding
	panel_style.content_margin_bottom = vertical_padding
	if is_instance_valid(input) and input.has_focus():
		call_deferred("_ensure_city_registration_input_visible", form_scroll, input)

func _request_city_registration_keyboard(input: LineEdit) -> void:
	if not is_instance_valid(input) or not input.is_visible_in_tree():
		return
	if not (OS.has_feature("android") or OS.has_feature("ios") or OS.has_feature("web")):
		return
	var now_ms := Time.get_ticks_msec()
	if now_ms - _city_registration_last_keyboard_request_ms < 500:
		return
	_city_registration_last_keyboard_request_ms = now_ms
	_city_registration_keyboard_requested_at_ms = now_ms
	_city_registration_ime_height_observed = false
	input.set_caret_column(input.text.length())
	var modal_layer := find_child("ChangeCityNameDialog", true, false) as Control
	if is_instance_valid(modal_layer):
		var form_scroll := modal_layer.find_child("CityNameFormScroll", true, false) as ScrollContainer
		var center := modal_layer.find_child("CityNameModalCenter", true, false) as CenterContainer
		var panel := modal_layer.find_child("CityNameModalPanel", true, false) as PanelContainer
		var panel_style := panel.get_theme_stylebox("panel") as StyleBoxFlat if is_instance_valid(panel) else null
		if is_instance_valid(form_scroll) and is_instance_valid(center) and is_instance_valid(panel) and is_instance_valid(panel_style):
			_update_city_registration_modal_layout(modal_layer, form_scroll, center, panel, panel_style, input)
	DisplayServer.virtual_keyboard_show(
		input.text,
		input.get_global_rect(),
		DisplayServer.KEYBOARD_TYPE_DEFAULT,
		input.max_length,
		input.caret_column,
		input.caret_column
	)

func _on_city_registration_input_focus_exited(modal_layer: Control, form_scroll: ScrollContainer, center: CenterContainer, panel: PanelContainer, panel_style: StyleBoxFlat, input: LineEdit) -> void:
	if DisplayServer.virtual_keyboard_get_height() <= 0 and get_viewport().get_visible_rect().size.y >= _city_registration_initial_viewport_size.y - 32.0:
		_city_registration_keyboard_requested_at_ms = 0
		_city_registration_ime_height_observed = false
	_update_city_registration_modal_layout(modal_layer, form_scroll, center, panel, panel_style, input)

func _ensure_city_registration_input_visible(form_scroll: ScrollContainer, input: LineEdit) -> void:
	if is_instance_valid(form_scroll) and is_instance_valid(input) and input.is_visible_in_tree():
		form_scroll.ensure_control_visible(input)


func _save_city_name_from_form(input: LineEdit, validation: Label, save_button: Button, modal_layer: Control) -> void:
	if not is_instance_valid(input) or not is_instance_valid(validation) or not is_instance_valid(save_button) or not is_instance_valid(modal_layer):
		return
	if not PlayerAccountManager.is_authenticated():
		save_button.disabled = true
		validation.text = "Sign in with Google before saving your city name."
		validation.add_theme_color_override("font_color", Color("#FFB8A8"))
		return
	if save_button.disabled:
		validation.text = "Please enter a city name before saving."
		return

	var next_name := input.text.strip_edges()
	var previous_name := GameManager.city_name
	var modal_canvas_layer := modal_layer.get_parent() as CanvasLayer
	var cancel_button := modal_layer.find_child("CityNameCancel", true, false) as Button
	var close_button := modal_layer.find_child("CityNameClose", true, false) as Button
	var active_save_path := SaveManager.get_active_save_path()
	var previous_save_exists := FileAccess.file_exists(active_save_path)
	var previous_save_json := FileAccess.get_file_as_string(active_save_path) if previous_save_exists else ""
	save_button.disabled = true
	save_button.text = "Saving…"
	if is_instance_valid(cancel_button):
		cancel_button.disabled = true
	if is_instance_valid(close_button):
		close_button.disabled = true
	validation.text = "Saving your city name to your player profile…"
	validation.add_theme_color_override("font_color", Color("#A8D7EB"))

	if not GameManager.set_city_name(next_name):
		save_button.disabled = false
		save_button.text = "Save City"
		if is_instance_valid(cancel_button):
			cancel_button.disabled = false
		if is_instance_valid(close_button):
			close_button.disabled = false
		validation.text = "Please enter a valid city name."
		validation.add_theme_color_override("font_color", Color("#FFB8A8"))
		input.grab_focus()
		input.select_all()
		return
	# Write the player-scoped local JSON first. The server is not changed unless
	# this durable local snapshot succeeds.
	if not SaveManager.save_game(false):
		GameManager.city_name = previous_name
		save_button.disabled = false
		save_button.text = "Save City"
		if is_instance_valid(cancel_button):
			cancel_button.disabled = false
		if is_instance_valid(close_button):
			close_button.disabled = false
		validation.text = "Could not save locally. Your previous city name is unchanged."
		validation.add_theme_color_override("font_color", Color("#FFB8A8"))
		input.grab_focus()
		input.select_all()
		return

	# Use the existing authenticated city-name endpoint: it updates the same
	# account-owned profile JSON and revision, without queuing a failed full-state
	# snapshot that could later overwrite the restored name.
	var profile_saved: bool = await PlayerAccountManager.register_city_name(next_name)
	var modal_still_open := is_instance_valid(modal_layer) and not modal_layer.is_queued_for_deletion() and is_instance_valid(modal_canvas_layer) and not modal_canvas_layer.is_queued_for_deletion()
	if not profile_saved:
		GameManager.city_name = previous_name
		if previous_save_exists:
			var rollback_file := FileAccess.open(active_save_path, FileAccess.WRITE)
			if rollback_file != null:
				rollback_file.store_string(previous_save_json)
				rollback_file.close()
			else:
				push_error("City name sync failed and the previous local player JSON could not be restored.")
		else:
			var remove_error := DirAccess.remove_absolute(ProjectSettings.globalize_path(active_save_path))
			if remove_error != OK and FileAccess.file_exists(active_save_path):
				push_error("City name sync failed and the uncommitted local player JSON could not be removed.")
		var failure_message := PlayerAccountManager.last_city_name_error if not PlayerAccountManager.last_city_name_error.is_empty() else "Could not sync your city name. Your previous name has been restored."
		if modal_still_open and is_instance_valid(validation):
			validation.text = failure_message
			validation.add_theme_color_override("font_color", Color("#FFB8A8"))
		if modal_still_open and is_instance_valid(save_button):
			save_button.disabled = false
			save_button.text = "Save City"
		if modal_still_open and is_instance_valid(cancel_button):
			cancel_button.disabled = false
		if modal_still_open and is_instance_valid(close_button):
			close_button.disabled = false
		if modal_still_open and is_instance_valid(input):
			input.grab_focus()
			input.select_all()
		elif is_instance_valid(_settings_account_status):
			_settings_account_status.text = "City name was not changed: " + failure_message
		return

	if is_instance_valid(status_label):
		status_label.text = "City name updated and securely synced to your player profile."
	if not modal_still_open:
		return
	_hide_city_registration_keyboard()
	modal_canvas_layer.queue_free()
	_release_city_registration_modal_state()


func _apply_notification_preference(key: String, enabled: bool) -> void:
	var scene := get_tree().current_scene
	if scene == null:
		return
	if key == "building_alerts":
		var alert_layer := scene.get_node_or_null("HUD/BuildingNotificationLayer")
		if is_instance_valid(alert_layer) and alert_layer.has_method("set_building_alerts_enabled"):
			alert_layer.set_building_alerts_enabled(enabled)
	elif key == "city_updates":
		var citizen_feedback := scene.get_node_or_null("CitizenFeedback")
		if is_instance_valid(citizen_feedback) and citizen_feedback.has_method("set_city_updates_enabled"):
			citizen_feedback.set_city_updates_enabled(enabled)


func _on_notification_preference_toggled(enabled: bool, key: String, toggle: CheckButton, feedback: Label) -> void:
	if not SaveManager.set_notification_preference(key, enabled):
		toggle.set_pressed_no_signal(not enabled)
		feedback.text = "Could not save this setting. Your previous choice has been restored."
		feedback.add_theme_color_override("font_color", Color("#FFB8A8"))
		return
	_apply_notification_preference(key, enabled)
	feedback.text = "Preferences saved to this city profile."
	feedback.add_theme_color_override("font_color", Color("#A8F0D0"))


func _show_notification_settings() -> void:
	var preferences := SaveManager.get_notification_preferences()
	var dialog := AcceptDialog.new()
	dialog.name = "NotificationSettingsDialog"
	dialog.title = "Notification Settings"
	var content := VBoxContainer.new()
	content.name = "NotificationSettingsContent"
	content.add_theme_constant_override("separation", 14)
	dialog.add_child(content)
	var intro := Label.new()
	intro.text = "Choose which city events can interrupt your building session. Changes apply immediately."
	intro.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	intro.add_theme_color_override("font_color", Color("#D7EAF7"))
	content.add_child(intro)
	var feedback := Label.new()
	feedback.name = "NotificationSettingsFeedback"
	feedback.text = "Changes are saved automatically."
	feedback.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	feedback.add_theme_color_override("font_color", Color("#A8D7EB"))
	content.add_child(feedback)
	for preference in [{"key":"building_alerts","node_name":"BuildingAlertsToggle","label":"Building and production alerts"},{"key":"city_updates","node_name":"CityUpdatesToggle","label":"City progress updates"}]:
		var key := str(preference.key)
		var toggle := CheckButton.new()
		toggle.name = str(preference.node_name)
		toggle.text = str(preference.label)
		toggle.button_pressed = bool(preferences.get(key, true))
		toggle.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		toggle.custom_minimum_size.y = 52 * _ui_scale
		toggle.add_theme_font_size_override("font_size", _settings_font_size(19))
		toggle.toggled.connect(_on_notification_preference_toggled.bind(key, toggle, feedback))
		content.add_child(toggle)
	dialog.confirmed.connect(_close_settings_modal.bind(dialog))
	dialog.canceled.connect(_close_settings_modal.bind(dialog))
	add_child(dialog)
	_style_settings_dialog(dialog, Vector2i(560, 300))


func _show_wallet_panel() -> void:
	var dialog := AcceptDialog.new()
	dialog.name = "SettingsWalletDialog"
	dialog.title = "City Wallet"
	var wallet_lines := [
		"Simoleons: %s" % _format_compact_number(EconomyManager.simoleons),
		"SimCash: %s" % _format_compact_number(EconomyManager.sim_cash),
		"Golden Keys: %s" % _format_compact_number(EconomyManager.golden_keys)
	]
	var recent_transactions := EconomyManager.get_recent_transactions(3)
	recent_transactions.reverse()
	wallet_lines.append("\nRecent activity")
	if recent_transactions.is_empty():
		wallet_lines.append("No transactions recorded yet.")
	else:
		for transaction in recent_transactions:
			var transaction_type := str(transaction.get("type", "transaction"))
			var sign := "+" if transaction_type.contains("gain") else "−"
			var currency := str(transaction.get("currency", "currency")).replace("_", " ").capitalize()
			wallet_lines.append("%s%s %s" % [sign, _format_compact_number(int(transaction.get("amount", 0))), currency])
	dialog.dialog_text = "\n".join(wallet_lines) + "\n\nYour balances and recent activity are saved with your city profile."
	var purchase_info := Button.new()
	purchase_info.name = "WalletTopUpInfo"
	purchase_info.text = "About adding funds"
	purchase_info.custom_minimum_size = Vector2(300, 48) * _ui_scale
	purchase_info.pressed.connect(_show_wallet_purchase_info)
	dialog.add_child(purchase_info)
	dialog.confirmed.connect(_close_settings_modal.bind(dialog))
	dialog.canceled.connect(_close_settings_modal.bind(dialog))
	add_child(dialog)
	_style_settings_dialog(dialog, Vector2i(560, 320))


func _show_wallet_purchase_info() -> void:
	var info := AcceptDialog.new()
	info.name = "WalletPurchaseInfoDialog"
	info.title = "Purchases are not available yet"
	info.dialog_text = "Real-money purchases and bank payments are not enabled in this version. No payment will be requested or processed. You can continue earning and using in-game currencies through city gameplay."
	info.confirmed.connect(_close_settings_modal.bind(info))
	info.canceled.connect(_close_settings_modal.bind(info))
	add_child(info)
	_style_settings_dialog(info, Vector2i(520, 260))


func _format_compact_number(value: int) -> String:
	if value >= 1000000:
		return "%.1fM" % (float(value) / 1000000.0)
	if value >= 1000:
		return "%.1fK" % (float(value) / 1000.0)
	return str(value)


func _add_audio_setting_toggle(parent: GridContainer, node_name: String, label_text: String, initial_value: bool, setter: Callable) -> void:
	var toggle := CheckButton.new()
	toggle.name = node_name
	toggle.text = label_text
	toggle.button_pressed = initial_value
	toggle.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	toggle.add_theme_font_size_override("font_size", _popup_font_size(17))
	toggle.toggled.connect(func(enabled: bool) -> void: setter.call(enabled))
	parent.add_child(toggle)

func _add_audio_setting_slider(parent: VBoxContainer, node_name: String, label_text: String, initial_value: float, setter: Callable) -> void:
	var row := VBoxContainer.new()
	row.name = node_name + "Row"
	row.add_theme_constant_override("separation", 3)
	parent.add_child(row)
	var header := HBoxContainer.new()
	row.add_child(header)
	var label := Label.new()
	label.text = label_text
	label.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	label.add_theme_color_override("font_color", Color("#243C4B"))
	label.add_theme_font_size_override("font_size", _popup_font_size(18))
	header.add_child(label)
	var value_label := Label.new()
	value_label.name = node_name + "Value"
	value_label.text = "%d%%" % int(round(initial_value * 100.0))
	value_label.custom_minimum_size.x = 48 * _ui_scale
	value_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	value_label.add_theme_color_override("font_color", Color("#28799C"))
	header.add_child(value_label)
	var slider := HSlider.new()
	slider.name = node_name
	slider.min_value = 0
	slider.max_value = 100
	slider.step = 1
	slider.value = initial_value * 100.0
	slider.custom_minimum_size.y = 44.0
	slider.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	slider.value_changed.connect(func(next_value: float) -> void:
		setter.call(next_value / 100.0)
		value_label.text = "%d%%" % int(round(next_value))
	)
	row.add_child(slider)

func _reset_audio_settings() -> void:
	AudioManager.set_master_volume(0.8)
	AudioManager.set_sfx_volume(0.72)
	AudioManager.set_sfx_enabled(true)
	AudioManager.set_music_volume(0.35)
	AudioManager.set_music_enabled(true)
	HapticsManager.set_enabled(true)
	GraphicsSettingsManager.set_quality("balanced")
	_show_settings_panel()


func _on_graphics_quality_selected(index: int) -> void:
	var quality_names := GraphicsSettingsManager.get_quality_names()
	if index < 0 or index >= quality_names.size():
		return
	GraphicsSettingsManager.set_quality(quality_names[index])
	status_label.text = "3D graphics quality set to %s." % str(GraphicsSettingsManager.get_quality_preset(quality_names[index]).get("label", quality_names[index]))

func _start_performance_benchmark() -> void:
	_close_settings_dialogs()
	_close_settings_panel()
	if PerformanceMonitor.start_benchmark(30.0):
		status_label.text = "30s DEVICE TEST: pan continuously across the city and zoom in/out several times. Keep the game in foreground."
	else:
		status_label.text = "A device benchmark is already running."

func _on_performance_benchmark_progress(elapsed_seconds: float, duration_seconds: float) -> void:
	if not PerformanceMonitor.benchmark_running:
		return
	status_label.text = "Device benchmark: %d / %d seconds — keep playing normally." % [int(elapsed_seconds), int(duration_seconds)]

func _on_performance_benchmark_finished(report: Dictionary) -> void:
	var summary: Dictionary = report.get("summary", {})
	var low_end_result := "PASS" if bool(summary.get("target_30fps_pass", false)) else "FAIL"
	var average_fps := float(summary.get("average_fps", 0.0))
	var p95_frame_ms := float(summary.get("p95_frame_ms", 0.0))
	var render_metrics: Dictionary = report.get("render_metrics", {})
	var draw_calls: Dictionary = render_metrics.get("draw_calls", {})
	var p95_draw_calls := float(draw_calls.get("p95", 0.0))
	var cpu_metrics: Dictionary = report.get("cpu_metrics", {})
	var process_times: Dictionary = cpu_metrics.get("process_time_ms", {})
	var p95_process_ms := float(process_times.get("p95", 0.0))
	var memory_metrics: Dictionary = report.get("memory_metrics", {})
	var texture_memory: Dictionary = memory_metrics.get("texture_memory_bytes", {})
	var texture_memory_mb := float(texture_memory.get("p95", 0.0)) / (1024.0 * 1024.0)
	var camera_metrics: Dictionary = report.get("camera_metrics", {})
	var camera_movement_percent := float(camera_metrics.get("movement_frame_percent", 0.0))
	var report_path := str(report.get("report_path", "save failed"))
	var camera_check := "CAMERA MOVED" if camera_movement_percent >= 5.0 else "CAMERA NOT MOVED — repeat test"
	status_label.text = "Device test %s · %.1f FPS · p95 %.1f ms · draw p95 %.0f · script p95 %.1f ms · texture %.0f MB · camera %.0f%% · %s · %s" % [low_end_result, average_fps, p95_frame_ms, p95_draw_calls, p95_process_ms, texture_memory_mb, camera_movement_percent, camera_check, report_path]

func _on_trade_pressed() -> void:
	BuildManager.cancel_placement()
	_show_trade_panel("depot")

func _on_cancel_pressed() -> void:
	var scene := get_tree().current_scene
	var city_input = scene.get_node_or_null("CityInput") if scene else null
	var was_bulldozing: bool = city_input != null and (city_input.bulldoze_mode or city_input.bulldoze_road_mode)
	var was_moving: bool = BuildManager.is_moving
	if was_moving:
		BuildManager.cancel_move()
		if city_input:
			city_input.move_pointer_id = -999
			city_input.pointer_start.clear()
			city_input.pointer_moved.clear()
			city_input.pointer_hold_elapsed.clear()
	_set_bulldozer_indicator(false)
	_set_tool_modes_off()
	BuildManager.cancel_placement()
	if submenu_scroll:
		submenu_scroll.hide()
	if submenu:
		submenu.hide()
	var catalog_close := get_node_or_null("CatalogCloseButton") as Control
	if catalog_close:
		catalog_close.hide()
	if catalog_base_bar:
		catalog_base_bar.hide()
	if catalog_advisor:
		catalog_advisor.hide()
	if context_header:
		context_header.hide()
	_hide_building_info()
	active_category = ""
	active_service_group = ""
	active_specialization_group = ""
	submenu_level = 0
	_set_active_category_visuals("")
	var category_toolbar := get_node_or_null("RightToolbar") as Control
	if category_toolbar:
		category_toolbar.show()
	if bottom_actions:
		bottom_actions.show()
	if was_moving:
		status_label.text = "Move cancelled. Building returned to its original location."
	elif was_bulldozing:
		status_label.text = "Bulldozer cancelled."
	else:
		status_label.text = "Cancelled."

func _on_regions_pressed() -> void:
	BuildManager.cancel_placement()
	_close_production_panel()
	_close_storage_panel()
	_close_residential_panel()
	_close_trade_panel()
	_close_city_needs_panel()
	_close_achievements_panel()
	open_regions_panel()

func _on_region_changed(region_id: String) -> void:
	var region := RegionManager.get_region_definition(region_id)
	status_label.text = "Entered region: %s" % str(region.get("name", region_id))

func _on_region_state_changed() -> void:
	if is_instance_valid(regions_overlay):
		open_regions_panel()

func open_regions_panel() -> void:
	_close_regions_panel()
	var viewport_size := get_viewport().get_visible_rect().size
	regions_overlay = Control.new()
	regions_overlay.name = "RegionsOverlay"
	regions_overlay.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	regions_overlay.z_index = 138
	regions_overlay.mouse_filter = Control.MOUSE_FILTER_STOP
	add_child(regions_overlay)
	var shade := ColorRect.new()
	shade.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	shade.color = Color(0.015, 0.025, 0.035, 0.70)
	regions_overlay.add_child(shade)
	var width := minf(920.0 * _ui_scale, viewport_size.x * 0.96)
	var height := minf(790.0 * _ui_scale, viewport_size.y * 0.94)
	var panel := PanelContainer.new()
	panel.name = "RegionsPanel"
	panel.anchor_left = 0.5
	panel.anchor_right = 0.5
	panel.anchor_top = 0.5
	panel.anchor_bottom = 0.5
	panel.offset_left = -width * 0.5
	panel.offset_right = width * 0.5
	panel.offset_top = -height * 0.5
	panel.offset_bottom = height * 0.5
	panel.add_theme_stylebox_override("panel", _city_panel_style())
	regions_overlay.add_child(panel)
	var layout := VBoxContainer.new()
	layout.add_theme_constant_override("separation", 8)
	panel.add_child(layout)
	_city_panel_heading(layout, "REGIONS", _close_regions_panel)
	var summary := Label.new()
	summary.text = "Choose a region. Each region keeps its own roads, buildings and Epic Project state."
	summary.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	summary.add_theme_color_override("font_color", Color("#526D7D"))
	layout.add_child(summary)
	var scroll := ScrollContainer.new()
	scroll.name = "RegionListScroll"
	scroll.size_flags_vertical = Control.SIZE_EXPAND_FILL
	layout.add_child(scroll)
	var entries := VBoxContainer.new()
	entries.add_theme_constant_override("separation", 8)
	scroll.add_child(entries)
	for region in RegionManager.get_region_list():
		var card := PanelContainer.new()
		card.add_theme_stylebox_override("panel", _toolbar_style(Color("#EAF2F7"), Color("#C7D9E5")))
		entries.add_child(card)
		var row := HBoxContainer.new()
		row.add_theme_constant_override("separation", 10)
		card.add_child(row)
		var details := VBoxContainer.new()
		details.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		details.add_theme_constant_override("separation", 2)
		row.add_child(details)
		var title := Label.new()
		title.text = str(region.get("name", "Region"))
		title.add_theme_font_size_override("font_size", _popup_font_size(18))
		title.add_theme_color_override("font_color", Color("#A87522") if bool(region.get("active", false)) else Color("#24485B"))
		details.add_child(title)
		var climate := Label.new()
		climate.text = "%s climate  ·  Mayor Level %d+" % [str(region.get("climate", "temperate")).capitalize(), int(region.get("unlock_level", 1))]
		climate.add_theme_font_size_override("font_size", _popup_font_size(14))
		details.add_child(climate)
		var population := Label.new()
		population.text = "Saved regional population: %s" % str(int(region.get("population", 0)))
		population.add_theme_font_size_override("font_size", _popup_font_size(14))
		population.add_theme_color_override("font_color", Color("#526D7D"))
		details.add_child(population)
		if str(region.get("id", "")) != "capital":
			var regional_content := Label.new()
			regional_content.text = "Regional resource: %s  ·  Building: %s" % [str(region.get("signature_material", "—")), str(region.get("signature_building", "—"))]
			regional_content.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
			regional_content.add_theme_font_size_override("font_size", _popup_font_size(13))
			regional_content.add_theme_color_override("font_color", Color("#8A672B"))
			details.add_child(regional_content)
		var action := Button.new()
		action.custom_minimum_size = Vector2(116, 44) * _ui_scale
		if bool(region.get("active", false)):
			action.text = "CURRENT"
			action.disabled = true
		elif bool(region.get("unlocked", false)):
			action.text = "TRAVEL"
			action.pressed.connect(_travel_to_region.bind(str(region.get("id", ""))))
		else:
			action.text = "LOCKED"
			action.disabled = true
			action.tooltip_text = "Reach Mayor Level %d" % int(region.get("unlock_level", 1))
		row.add_child(action)

func _travel_to_region(region_id: String) -> void:
	var definition := RegionManager.get_region_definition(region_id)
	var required_level := int(definition.get("unlock_level", 1))
	if GameManager.level < required_level:
		_show_unlock_advisor(str(definition.get("name", region_id)), "This region unlocks at Mayor Level %d; your current Level is %d." % [required_level, GameManager.level], "Earn XP to reach the region's unlock Level.")
		return
	if RegionManager.switch_region(region_id):
		_close_regions_panel()
	else:
		_show_unlock_advisor(str(definition.get("name", region_id)), "The region is Level-unlocked, but its city snapshot could not be loaded or saved safely.", "Retry after the city finishes saving. Your current region has not been intentionally discarded.")

func _close_regions_panel() -> void:
	if is_instance_valid(regions_overlay):
		regions_overlay.queue_free()
	regions_overlay = null

func _on_achievements_pressed() -> void:
	BuildManager.cancel_placement()
	_close_production_panel()
	_close_storage_panel()
	_close_residential_panel()
	_close_trade_panel()
	_close_city_needs_panel()
	open_achievements_panel()

func _on_achievement_unlocked(_id: String, title: String, simoleons_reward: int, xp_reward: int) -> void:
	status_label.text = "Achievement unlocked: %s  ·  +%d Simoleons  ·  +%d XP" % [title, simoleons_reward, xp_reward]

func _on_achievement_state_changed() -> void:
	if is_instance_valid(achievements_overlay):
		open_achievements_panel()

func open_achievements_panel() -> void:
	_close_achievements_panel()
	var viewport_size := get_viewport().get_visible_rect().size
	achievements_overlay = Control.new()
	achievements_overlay.name = "AchievementsOverlay"
	achievements_overlay.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	achievements_overlay.z_index = 135
	achievements_overlay.mouse_filter = Control.MOUSE_FILTER_STOP
	add_child(achievements_overlay)
	var shade := ColorRect.new()
	shade.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	shade.color = Color(0.015, 0.025, 0.035, 0.68)
	achievements_overlay.add_child(shade)
	var width := minf(910.0 * _ui_scale, viewport_size.x * 0.96)
	var height := minf(800.0 * _ui_scale, viewport_size.y * 0.94)
	var panel := PanelContainer.new()
	panel.name = "AchievementsPanel"
	panel.anchor_left = 0.5
	panel.anchor_right = 0.5
	panel.anchor_top = 0.5
	panel.anchor_bottom = 0.5
	panel.offset_left = -width * 0.5
	panel.offset_right = width * 0.5
	panel.offset_top = -height * 0.5
	panel.offset_bottom = height * 0.5
	panel.add_theme_stylebox_override("panel", _city_panel_style())
	achievements_overlay.add_child(panel)
	var layout := VBoxContainer.new()
	layout.add_theme_constant_override("separation", 8)
	panel.add_child(layout)
	_city_panel_heading(layout, "CITY ACHIEVEMENTS", _close_achievements_panel)
	var summary := Label.new()
	summary.name = "AchievementSummary"
	summary.text = "UNLOCKED  ·  %d / %d" % [AchievementManager.get_unlocked_count(), AchievementManager.get_total_count()]
	summary.add_theme_font_size_override("font_size", _popup_font_size(18))
	summary.add_theme_color_override("font_color", Color("#9A6A20"))
	layout.add_child(summary)
	var scroll := ScrollContainer.new()
	scroll.name = "AchievementScroll"
	scroll.size_flags_vertical = Control.SIZE_EXPAND_FILL
	layout.add_child(scroll)
	var entries := VBoxContainer.new()
	entries.add_theme_constant_override("separation", 8)
	scroll.add_child(entries)
	for entry in AchievementManager.get_entries():
		var card := PanelContainer.new()
		card.add_theme_stylebox_override("panel", _toolbar_style(Color("#EAF2F7"), Color("#C7D9E5")))
		entries.add_child(card)
		var content := VBoxContainer.new()
		content.add_theme_constant_override("separation", 3)
		card.add_child(content)
		var header := HBoxContainer.new()
		header.add_theme_constant_override("separation", 8)
		content.add_child(header)
		var title := Label.new()
		title.text = str(entry.get("title", "Achievement"))
		title.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		title.add_theme_font_size_override("font_size", _popup_font_size(17))
		title.add_theme_color_override("font_color", Color("#A87522") if bool(entry.get("unlocked", false)) else Color("#24485B"))
		header.add_child(title)
		var state := Label.new()
		state.text = "UNLOCKED" if bool(entry.get("unlocked", false)) else "%d / %d" % [int(entry.get("progress", 0)), int(entry.get("target", 1))]
		state.add_theme_font_size_override("font_size", _popup_font_size(14))
		state.add_theme_color_override("font_color", Color("#34734D") if bool(entry.get("unlocked", false)) else Color("#607989"))
		header.add_child(state)
		var description := Label.new()
		description.text = str(entry.get("description", ""))
		description.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		description.add_theme_font_size_override("font_size", _popup_font_size(14))
		description.add_theme_color_override("font_color", Color("#526D7D"))
		content.add_child(description)
		var progress_bar := ProgressBar.new()
		progress_bar.min_value = 0
		progress_bar.max_value = maxi(1, int(entry.get("target", 1)))
		progress_bar.value = int(entry.get("progress", 0))
		progress_bar.show_percentage = false
		progress_bar.custom_minimum_size.y = 7 * _ui_scale
		content.add_child(progress_bar)
		var reward := Label.new()
		reward.text = "REWARD  ·  +%d SIMOLEONS  ·  +%d XP" % [int(entry.get("simoleons", 0)), int(entry.get("xp", 0))]
		reward.add_theme_font_size_override("font_size", _popup_font_size(13))
		reward.add_theme_color_override("font_color", Color("#8A672B"))
		content.add_child(reward)

func _close_achievements_panel() -> void:
	if is_instance_valid(achievements_overlay):
		achievements_overlay.queue_free()
	achievements_overlay = null

func _on_save_pressed() -> void:
	status_label.text = "City saved successfully." if SaveManager.save_game() else "Could not save the city."
