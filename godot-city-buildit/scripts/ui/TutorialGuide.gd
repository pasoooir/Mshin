extends CanvasLayer
## Clear, mobile-first onboarding for the first city-building loop.
## Milestones are completed only by real gameplay events; this guide never
## grants items or mutates city state.

class TutorialPointerVisual extends Control:
	func _draw() -> void:
		# A clear raised-index-finger silhouette, rather than a generic arrow.
		var hand := PackedVector2Array([
			Vector2(22.0, 5.0), Vector2(31.0, 5.0), Vector2(34.0, 9.0),
			Vector2(34.0, 29.0), Vector2(39.0, 25.0), Vector2(45.0, 27.0),
			Vector2(47.0, 32.0), Vector2(52.0, 31.0), Vector2(57.0, 35.0),
			Vector2(56.0, 43.0), Vector2(48.0, 56.0), Vector2(21.0, 56.0),
			Vector2(14.0, 47.0), Vector2(9.0, 39.0), Vector2(4.0, 33.0),
			Vector2(6.0, 27.0), Vector2(12.0, 25.0), Vector2(21.0, 34.0),
			Vector2(21.0, 9.0)
		])
		var shadow := PackedVector2Array()
		for point in hand:
			shadow.append(point + Vector2(2.0, 3.0))
		draw_colored_polygon(shadow, Color(0.02, 0.08, 0.13, 0.55))
		draw_colored_polygon(hand, Color("#FFD36E"))
		var outline := hand.duplicate()
		outline.append(hand[0])
		draw_polyline(outline, Color("#744A16"), 2.5, true)
		draw_line(Vector2(25.0, 11.0), Vector2(25.0, 29.0), Color("#FFF1B8"), 2.0, true)
		draw_line(Vector2(27.0, 37.0), Vector2(44.0, 37.0), Color("#FFF1B8"), 1.5, true)

class TutorialTargetHighlight extends Control:
	func _draw() -> void:
		var outline := StyleBoxFlat.new()
		outline.bg_color = Color(0.0, 0.0, 0.0, 0.0)
		outline.border_color = Color("#FFD36E")
		outline.set_border_width_all(3)
		outline.set_corner_radius_all(10)
		draw_style_box(outline, Rect2(Vector2.ZERO, size))

class TutorialBubbleTail extends Control:
	func _draw() -> void:
		var points := PackedVector2Array([
			Vector2(0.0, 0.0),
			Vector2(30.0, 0.0),
			Vector2(7.0, 20.0)
		])
		draw_colored_polygon(points, Color(0.045, 0.13, 0.19, 0.88))
		var outline := points.duplicate()
		outline.append(points[0])
		draw_polyline(outline, Color(0.45, 0.80, 0.94, 0.90), 2.0, true)

var save_path := "user://tutorial_progress.cfg"
var _profile_progress_loaded := false
var _first_run_auto_opened := false
const STEP_DATA: Array[Dictionary] = [
	{
		"id": "city_name",
		"title": "Name your city",
		"description": "Choose a name for your city to begin.",
		"hint": "Enter a name, then tap SAVE CITY.",
		"result": "YOU SHOULD SEE  Your city name is saved with your city."
	},
	{
		"id": "road",
		"target": "Tool_Road",
		"title": "Build your first road",
		"description": "Open Roads, select Build Road, and follow the finger to draw a snapped asphalt route from the city entrance. Review the live preview before deciding to Confirm or Cancel.",
		"hint": "1/4  TAP ROADS  →  2/4  BUILD ROAD  →  3/4  DRAW  →  4/4  CONFIRM",
		"result": "YOU SHOULD SEE  A connected road only after you confirm the preview. Cancel must leave the road network unchanged."
	},
	{
		"id": "home",
		"target": "Tool_Residential",
		"title": "Build your first home",
		"description": "Open Residential, choose Small House, then tap BUILD in its information card. The finger will then point to a valid empty plot beside a connected road.",
		"hint": "TAP PATH  Residential  →  Small House  →  Empty plot",
		"result": "YOU SHOULD SEE  A house construction site appear on the selected plot."
	},
	{
		"id": "factory",
		"target": "Tool_Industrial",
		"title": "Build a factory",
		"description": "Tap Industrial, choose Small Factory, then tap BUILD in its information card. Follow the finger to a valid empty plot beside a connected road.",
		"hint": "TAP  Industrial  →  Small Factory  →  BUILD  →  Highlighted plot",
		"result": "YOU SHOULD SEE  Your factory appear and begin its construction timer."
	},
	{
		"id": "raw",
		"target": "ProductionProductCards",
		"title": "Make and collect Metal",
		"description": "Tap the completed factory. Tap the Metal product card once to place an order in the first empty production slot. Wait for the countdown, then collect the ready Metal.",
		"hint": "TAP IN ORDER  Factory  →  Metal card  →  Wait  →  Collect",
		"result": "YOU SHOULD SEE  Metal in a queue slot, a seconds countdown, then Metal added to City Storage after Collect."
	},
	{
		"id": "store",
		"target": "Tool_Commercial",
		"title": "Build a supply store",
		"description": "Tap Commercial, choose Building Supplies, then tap BUILD in its information card. Follow the finger to a valid empty plot beside a connected road.",
		"hint": "TAP  Commercial  →  Building Supplies  →  BUILD  →  Highlighted plot",
		"result": "YOU SHOULD SEE  The store finish construction and become selectable."
	},
	{
		"id": "crafted",
		"target": "ProductionProductCards",
		"title": "Craft and collect a product",
		"description": "Tap the Building Supplies store. Choose a product whose ingredients are available in City Storage. Wait for its timer, then collect it.",
		"hint": "TAP IN ORDER  Building Supplies  →  Available product  →  Wait  →  Collect",
		"result": "YOU SHOULD SEE  The product added to City Storage. Products with missing ingredients stay unavailable."
	},
	{
		"id": "upgrade",
		"target": "ResidentialUpgradeButton",
		"title": "Upgrade your home",
		"description": "Select your completed home. Review the required materials, then deliver them to start the next construction stage.",
		"hint": "TAP IN ORDER  Select home  →  Review materials  →  Deliver",
		"result": "YOU SHOULD SEE  The home enter construction and its upgrade stage advance when complete."
	},
	{
		"id": "storage_upgrade",
		"target": "ConfirmStorageSpecialItemUpgrade",
		"title": "Expand City Storage",
		"description": "At Mayor Level 4, open Storage. Collect or buy the required Storage Bars, Locks and Cameras, then confirm the +5 capacity upgrade.",
		"hint": "LEVEL 4+  Storage  →  Required parts  →  Confirm +5",
		"result": "YOU SHOULD SEE  Capacity increase by five only after all three item costs are consumed."
	},
	{
		"id": "land_expansion",
		"target": "ConfirmLandExpansion",
		"title": "Expand your city land",
		"description": "At Mayor Level 10, open Land Expansion, select an adjacent available plot, collect its three Dozer parts and confirm the purchase.",
		"hint": "LEVEL 10+  Land Expansion  →  Select adjacent plot  →  Confirm",
		"result": "YOU SHOULD SEE  The selected plot become owned and its full buildable area unlock."
	}
]

var milestones: Dictionary = {
	"city_name": false,
	"road": false,
	"home": false,
	"factory": false,
	"raw": false,
	"store": false,
	"crafted": false,
	"upgrade": false,
	"storage_upgrade": false,
	"land_expansion": false
}
var current_step := 0
var completed := false
var tutorial_enabled := true
var _panel: PanelContainer
var _title: Label
var _description: Label
var _hint: Label
var _result: Label
var _progress: ProgressBar
var _counter: Label
var _icon_legend: Label
var _skip_button: Button
var _later_button: Button
var _dismissed := false
var _city_name_input: LineEdit
var _city_name_row: HBoxContainer
var _city_name_button: Button
var _finger_pointer: Control
var _advisor_portrait: TextureRect
var _target_highlight: Control
var _bubble_tail: Control
var _panel_tween: Tween
var _coach_toggle_button: Button
var _show_next_time_checkbox: CheckBox
var auto_show_next_time := true
var _production_panel_was_open := false
var _finger_elapsed := 0.0
var _road_tutorial_phase := ""
var _state_poll_elapsed := 0.0

func _ready() -> void:
	if OS.has_feature("web") and bool(JavaScriptBridge.eval("new URLSearchParams(window.location.search).get('mshin_audit_hide_tutorial') === '1' || new URLSearchParams(window.location.search).get('mshin_audit_hide_all_ui') === '1'")):
		tutorial_enabled = false
	if not tutorial_enabled:
		return
	get_viewport().size_changed.connect(_on_viewport_size_changed)
	call_deferred("_initialize_after_city_restore")

func _initialize_after_city_restore() -> void:
	await get_tree().process_frame
	await get_tree().process_frame
	_load_progress()
	_connect_gameplay_events()
	_sync_existing_city_state()
	# Road construction is the first required action for a new city. City naming
	# remains optional and can be changed later; do not put it ahead of the road lesson.
	if current_step == 0 and not bool(milestones.get("city_name", false)):
		milestones["city_name"] = true
		_save_progress(false)
	_advance_completed_steps(false)
	_build_guide_panel()
	_build_coach_toggle_button()
	if completed:
		_show_completion()
	else:
		_refresh_guide()
	# First-time onboarding is visible automatically. Players can dismiss it,
	# but the initial road pointer must not depend on discovering the help button.
	_dismissed = not auto_show_next_time
	if _dismissed:
		_panel.hide()
		if is_instance_valid(_bubble_tail):
			_bubble_tail.hide()
	else:
		_panel.show()
		if is_instance_valid(_bubble_tail):
			_bubble_tail.show()
		_first_run_auto_opened = true
		_save_progress(false)
		_layout_guide_panel()
		_update_finger_pointer()

func _build_coach_toggle_button() -> void:
	var coach_button := Button.new()
	_coach_toggle_button = coach_button
	coach_button.name = "CityCoachToggle"
	coach_button.text = "?"
	coach_button.tooltip_text = "Open City Coach"
	coach_button.custom_minimum_size = Vector2(54.0, 54.0)
	coach_button.anchor_left = 0.0
	coach_button.anchor_top = 1.0
	coach_button.anchor_right = 0.0
	coach_button.anchor_bottom = 1.0
	coach_button.offset_left = 14.0
	# The Settings gear occupies the bottom-left dock; place Help directly above it.
	coach_button.offset_top = -158.0
	coach_button.offset_right = 68.0
	coach_button.offset_bottom = -104.0
	coach_button.add_theme_font_size_override("font_size", 28)
	coach_button.add_theme_color_override("font_color", Color("#F4FAFF"))
	var style := StyleBoxFlat.new()
	style.bg_color = Color("#173B50")
	style.border_color = Color("#73C7D9")
	style.set_border_width_all(2)
	style.set_corner_radius_all(27)
	style.shadow_color = Color(0.0, 0.0, 0.0, 0.32)
	style.shadow_size = 6
	coach_button.add_theme_stylebox_override("normal", style)
	var hover_style := style.duplicate() as StyleBoxFlat
	hover_style.bg_color = Color("#245A70")
	coach_button.add_theme_stylebox_override("hover", hover_style)
	coach_button.pressed.connect(_toggle_guide_panel)
	add_child(coach_button)


func _toggle_guide_panel() -> void:
	if not is_instance_valid(_panel):
		return
	var should_show := not _panel.visible
	_dismissed = not should_show
	_animate_guide_panel(should_show)
	if should_show:
		_update_finger_pointer()


func _animate_guide_panel(should_show: bool) -> void:
	if not is_instance_valid(_panel):
		return
	if _panel_tween != null and _panel_tween.is_running():
		_panel_tween.kill()
	if should_show:
		_panel.show()
		if is_instance_valid(_bubble_tail):
			_bubble_tail.show()
		_panel.pivot_offset = _panel.size * 0.5
		_panel.scale = Vector2(0.97, 0.97)
		_panel.modulate.a = 0.0
		_panel_tween = create_tween()
		_panel_tween.set_parallel(true)
		_panel_tween.set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_OUT)
		_panel_tween.tween_property(_panel, "modulate:a", 1.0, 0.18)
		_panel_tween.tween_property(_panel, "scale", Vector2.ONE, 0.18)
	else:
		_panel_tween = create_tween()
		_panel_tween.set_parallel(true)
		_panel_tween.set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_IN)
		_panel_tween.tween_property(_panel, "modulate:a", 0.0, 0.14)
		_panel_tween.tween_property(_panel, "scale", Vector2(0.985, 0.985), 0.14)
		_panel_tween.chain().tween_callback(func() -> void:
			if is_instance_valid(_panel):
				_panel.hide()
				_panel.modulate.a = 1.0
				_panel.scale = Vector2.ONE
			if is_instance_valid(_bubble_tail):
				_bubble_tail.hide()
		)


func _connect_gameplay_events() -> void:
	if not BuildManager.building_placed.is_connected(_on_building_placed):
		BuildManager.building_placed.connect(_on_building_placed)
	if not ProductionManager.item_collected.is_connected(_on_item_collected):
		ProductionManager.item_collected.connect(_on_item_collected)
	if not StorageManager.storage_upgraded.is_connected(_on_tutorial_storage_upgraded):
		StorageManager.storage_upgraded.connect(_on_tutorial_storage_upgraded)
	if not LandExpansionManager.tile_expanded.is_connected(_on_tutorial_tile_expanded):
		LandExpansionManager.tile_expanded.connect(_on_tutorial_tile_expanded)
	if not GameManager.level_changed.is_connected(_on_tutorial_level_changed):
		GameManager.level_changed.connect(_on_tutorial_level_changed)
	# Reconnect to the exact starter home after save restoration. Upgrade
	# completion is signalled by Building only after the stage has really changed.
	for building in BuildManager.buildings.values():
		_connect_home_upgrade_event(building)
	var scene := get_tree().current_scene
	var road_system = scene.get_node_or_null("World/RoadSystem") if scene else null
	if road_system != null and not road_system.road_placed.is_connected(_on_tutorial_road_placed):
		road_system.road_placed.connect(_on_tutorial_road_placed)

func _on_tutorial_road_placed(grid_position: Vector2i) -> void:
	if current_step != 1 or bool(milestones.get("road", false)):
		return
	var scene := get_tree().current_scene
	var road_system = scene.get_node_or_null("World/RoadSystem") if scene else null
	if road_system == null or not road_system.has_method("is_road_connected_to_gateway"):
		return
	if road_system.has_method("is_starter_access_cell") and road_system.is_starter_access_cell(grid_position):
		return
	if not road_system.is_road_connected_to_gateway(grid_position):
		return
	milestones["road"] = true
	_advance_completed_steps()

## Resolve the unlock from the authoritative road graph, not only from a
## transient road_placed callback. This recovers saves/session timing where the
## road was committed before TutorialGuide connected its signal.
func _has_confirmed_player_road() -> bool:
	var scene := get_tree().current_scene
	var road_system = scene.get_node_or_null("World/RoadSystem") if scene else null
	if road_system == null or not road_system.has_method("get_gateway_connected_roads"):
		return false
	var road_cells: Variant = road_system.get("roads")
	if typeof(road_cells) != TYPE_DICTIONARY:
		return false
	var connected_roads: Dictionary = road_system.get_gateway_connected_roads()
	for cell_variant in road_cells.keys():
		var cell: Vector2i = cell_variant
		if road_system.has_method("is_starter_access_cell") and bool(road_system.is_starter_access_cell(cell)):
			continue
		if connected_roads.has(cell):
			return true
	return false

func is_initial_road_required() -> bool:
	if not tutorial_enabled or completed or current_step > 1 or bool(milestones.get("road", false)):
		return false
	# Placement can be attempted after the road has already been committed but
	# before its tutorial event was observed. Reconcile here before blocking it.
	if _has_confirmed_player_road():
		milestones["road"] = true
		_advance_completed_steps(false)
		return false
	return true

func _sync_existing_city_state() -> void:
	for building in BuildManager.buildings.values():
		if not is_instance_valid(building):
			continue
		var type_id := str(building.get("building_type"))
		if type_id.is_empty():
			type_id = str(building.get("type"))
		var definition: Dictionary = building.get("definition") if building.get("definition") is Dictionary else {}
		var category := str(definition.get("category", BuildManager.building_types.get(type_id, {}).get("category", "")))
		if get_building_tutorial_milestone(category, type_id) == "home":
			milestones["home"] = true
			if int(building.get("upgrade_stage")) >= 2:
				milestones["upgrade"] = true
		elif get_building_tutorial_milestone(category, type_id) == "factory":
			milestones["factory"] = true
		elif get_building_tutorial_milestone(category, type_id) == "store":
			milestones["store"] = true
	# Restore only the exact products demonstrated by this guide. Unrelated
	# inventory must not silently skip a tutorial milestone after loading.
	if StorageManager.get_count("metal") > 0:
		milestones["raw"] = true
	for item_variant in ProductionManager.crafted_items.keys():
		var item_id := str(item_variant)
		var recipe: Dictionary = ProductionManager.get_recipe(item_id)
		if str(recipe.get("store", "")) == "building_supplies" and StorageManager.get_count(item_id) > 0:
			milestones["crafted"] = true
			break
	if StorageManager.storage_upgrades_completed > 0 or StorageManager.capacity > StorageManager.DEFAULT_CAPACITY:
		milestones["storage_upgrade"] = true
	if LandExpansionManager.get_owned_tile_count() > 36:
		milestones["land_expansion"] = true
	if not GameManager.city_name.strip_edges().is_empty():
		milestones["city_name"] = true
	# Any saved building proves this city has already completed its road-access
	# onboarding; never retroactively lock an established city on an old save.
	if not BuildManager.buildings.is_empty():
		milestones["road"] = true
	var scene := get_tree().current_scene
	var road_system = scene.get_node_or_null("World/RoadSystem") if scene else null
	# Recognize both the new short starter connector and legacy saves that still
	# contain the former 50-cell Gateway corridor. Only roads outside either
	# permanent corridor count as player-built progress.
	if road_system != null and road_system.has_method("has_player_built_roads") and road_system.has_player_built_roads() and _has_confirmed_player_road():
		milestones["road"] = true
	_advance_completed_steps()

static func get_building_tutorial_milestone(category: String, type_id: String) -> String:
	# Match the exact catalog entries named by the onboarding copy. A different
	# industrial or commercial building must not skip the demonstrated action.
	match type_id:
		"residential_villa":
			return "home" if category == "residential" else ""
		"factory_small":
			return "factory" if category == "industrial" else ""
		"building_supplies":
			return "store" if category == "commercial" else ""
		_:
			return ""


static func get_production_tutorial_milestone(item_id: String, active_step: String, supplier_id: String = "") -> String:
	if active_step == "raw" and item_id == "metal" and supplier_id == "factory_small":
		return "raw"
	if active_step == "crafted" and not item_id.is_empty() and supplier_id == "building_supplies":
		return "crafted"
	return ""


static func get_upgrade_tutorial_milestone(building_type_id: String, completed_stage: int) -> String:
	# The lesson is specifically about upgrading the Small House placed earlier.
	return "upgrade" if building_type_id == "residential_villa" and completed_stage >= 2 else ""


func _connect_home_upgrade_event(building: Node) -> void:
	if not is_instance_valid(building) or str(building.get("building_type")) != "residential_villa":
		return
	if building.has_signal("upgraded") and not building.upgraded.is_connected(_on_tutorial_home_upgraded):
		building.upgraded.connect(_on_tutorial_home_upgraded)


func _on_tutorial_level_changed(_new_level: int) -> void:
	if current_step < STEP_DATA.size() and GameManager.level >= get_step_required_level(str(STEP_DATA[current_step].get("id", ""))):
		_refresh_guide()
		_update_finger_pointer()


func _on_tutorial_storage_upgraded(new_capacity: int, previous_capacity: int) -> void:
	if current_step >= STEP_DATA.size() or str(STEP_DATA[current_step].get("id", "")) != "storage_upgrade":
		return
	if new_capacity <= previous_capacity:
		return
	milestones["storage_upgrade"] = true
	_advance_completed_steps()


func _on_tutorial_tile_expanded(_tile: Vector2i) -> void:
	if current_step >= STEP_DATA.size() or str(STEP_DATA[current_step].get("id", "")) != "land_expansion":
		return
	milestones["land_expansion"] = true
	_advance_completed_steps()


func _on_tutorial_home_upgraded(new_stage: int) -> void:
	if current_step >= STEP_DATA.size():
		return
	var active_step := str(STEP_DATA[current_step].get("id", ""))
	var milestone := get_upgrade_tutorial_milestone("residential_villa", new_stage)
	if active_step != "upgrade" or milestone.is_empty():
		return
	milestones[milestone] = true
	_advance_completed_steps()


func _on_building_placed(building_data: Dictionary) -> void:
	var type_id := str(building_data.get("type", ""))
	var category := str(BuildManager.building_types.get(type_id, {}).get("category", ""))
	var milestone := get_building_tutorial_milestone(category, type_id)
	if milestone.is_empty():
		return
	if milestone == "home":
		for placed_building in BuildManager.buildings.values():
			_connect_home_upgrade_event(placed_building)
	# BuildManager emits this signal only after a valid placement has been
	# registered in the city; selecting a catalog card is never sufficient.
	milestones[milestone] = true
	_advance_completed_steps()

func _on_item_collected(item_id: String, _amount: int, supplier_id: String) -> void:
	var active_step := str(STEP_DATA[current_step].get("id", "")) if current_step < STEP_DATA.size() else ""
	var milestone := get_production_tutorial_milestone(item_id, active_step, supplier_id)
	if milestone.is_empty():
		return
	# ProductionComponent.collect and Building.collect_production emit this
	# source-aware event only after the product has entered City Storage.
	milestones[milestone] = true
	_advance_completed_steps()

func _process(delta: float) -> void:
	var production_overlay := get_tree().root.find_child("ProductionOverlay", true, false) as Control
	var production_open := is_instance_valid(production_overlay) and production_overlay.visible
	if production_open != _production_panel_was_open:
		_production_panel_was_open = production_open
		if production_open:
			if is_instance_valid(_panel):
				_panel.hide()
			if is_instance_valid(_bubble_tail):
				_bubble_tail.hide()
			if is_instance_valid(_finger_pointer):
				_finger_pointer.hide()
			if is_instance_valid(_target_highlight):
				_target_highlight.hide()
		else:
			if is_instance_valid(_coach_toggle_button):
				_coach_toggle_button.show()
			if not completed and not _dismissed:
				if is_instance_valid(_panel):
					_panel.show()
				if is_instance_valid(_bubble_tail):
					_bubble_tail.show()
				_update_finger_pointer()
	if is_instance_valid(_coach_toggle_button):
		_coach_toggle_button.visible = not production_open
	if production_open or completed or _dismissed:
		return
	_state_poll_elapsed += delta
	if _state_poll_elapsed >= 1.0:
		_state_poll_elapsed = 0.0
		# Recover if gameplay events fired before the guide connected.
		_sync_existing_city_state()
		_advance_completed_steps()
	if not is_instance_valid(_panel):
		return
	_finger_elapsed += delta
	if is_instance_valid(_finger_pointer) and _finger_pointer.visible:
		# A gentle compress/release makes the hand read as a tap, not a static icon.
		var tap_phase := fposmod(_finger_elapsed, 1.15)
		var tap_scale := 0.86 if tap_phase >= 0.42 and tap_phase <= 0.58 else 1.0
		_finger_pointer.scale = Vector2.ONE * tap_scale
	_update_finger_pointer()
	if is_instance_valid(_target_highlight) and _target_highlight.visible:
		_target_highlight.modulate.a = 0.76 + 0.24 * sin(_finger_elapsed * 4.0)

func _build_guide_panel() -> void:
	_panel = PanelContainer.new()
	_panel.name = "FirstCityTutorial"
	_panel.z_index = 110
	# This full-screen shell is visual only. IGNORE removes it from GUI hit-testing
	# without disabling child controls; its LineEdit and Buttons keep their own filters.
	_panel.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_panel.add_theme_stylebox_override("panel", _make_panel_style())
	add_child(_panel)

	_bubble_tail = TutorialBubbleTail.new()
	_bubble_tail.name = "AdvisorSpeechBubbleTail"
	_bubble_tail.size = Vector2(30.0, 20.0)
	_bubble_tail.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_bubble_tail.z_index = 109
	add_child(_bubble_tail)

	var layout := VBoxContainer.new()
	layout.mouse_filter = Control.MOUSE_FILTER_IGNORE
	layout.add_theme_constant_override("separation", 10)
	_panel.add_child(layout)

	var header := HBoxContainer.new()
	header.mouse_filter = Control.MOUSE_FILTER_IGNORE
	header.add_theme_constant_override("separation", 10)
	layout.add_child(header)

	# The advisor uses the repository-owned portrait; no remote image or
	# generated substitute is loaded at runtime.
	var advisor_frame := PanelContainer.new()
	advisor_frame.name = "AdvisorPortraitFrame"
	advisor_frame.custom_minimum_size = Vector2(64.0, 64.0)
	advisor_frame.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	advisor_frame.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var advisor_frame_style := StyleBoxFlat.new()
	advisor_frame_style.bg_color = Color("#173B50")
	advisor_frame_style.border_color = Color("#73C7D9")
	advisor_frame_style.set_border_width_all(2)
	advisor_frame_style.set_corner_radius_all(16)
	advisor_frame_style.content_margin_left = 3
	advisor_frame_style.content_margin_right = 3
	advisor_frame_style.content_margin_top = 3
	advisor_frame_style.content_margin_bottom = 3
	advisor_frame.add_theme_stylebox_override("panel", advisor_frame_style)
	_advisor_portrait = TextureRect.new()
	_advisor_portrait.name = "AdvisorPortrait"
	_advisor_portrait.texture = load("res://assets/icons/ui/advisor.png") as Texture2D
	_advisor_portrait.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	_advisor_portrait.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	_advisor_portrait.mouse_filter = Control.MOUSE_FILTER_IGNORE
	advisor_frame.add_child(_advisor_portrait)
	if _advisor_portrait.texture == null:
		push_warning("[TutorialGuide] Advisor portrait could not be loaded from res://assets/icons/ui/advisor.png")
	header.add_child(advisor_frame)

	var eyebrow := Label.new()
	eyebrow.text = "CITY COACH  •  YOUR NEXT TASK"
	eyebrow.mouse_filter = Control.MOUSE_FILTER_IGNORE
	eyebrow.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	eyebrow.add_theme_color_override("font_color", Color("#8AD7F5"))
	eyebrow.add_theme_font_size_override("font_size", 15)
	header.add_child(eyebrow)

	_counter = Label.new()
	_counter.add_theme_color_override("font_color", Color("#F5FAFF"))
	_counter.add_theme_font_size_override("font_size", 17)
	_counter.mouse_filter = Control.MOUSE_FILTER_IGNORE
	header.add_child(_counter)

	_icon_legend = Label.new()
	_icon_legend.text = "Roads  ·  Homes  ·  Factory  ·  Shops  ·  Storage"
	_icon_legend.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_icon_legend.add_theme_color_override("font_color", Color("#D7F0FA"))
	_icon_legend.add_theme_font_size_override("font_size", 16)
	_icon_legend.mouse_filter = Control.MOUSE_FILTER_IGNORE
	layout.add_child(_icon_legend)

	_title = Label.new()
	_title.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_title.add_theme_color_override("font_color", Color.WHITE)
	_title.add_theme_font_size_override("font_size", 21)
	_title.mouse_filter = Control.MOUSE_FILTER_IGNORE
	layout.add_child(_title)

	_city_name_row = HBoxContainer.new()
	_city_name_row.name = "CityNameEntryRow"
	_city_name_row.add_theme_constant_override("separation", 8)
	_city_name_row.mouse_filter = Control.MOUSE_FILTER_IGNORE
	layout.add_child(_city_name_row)

	_city_name_input = LineEdit.new()
	_city_name_input.name = "CityNameInput"
	_city_name_input.placeholder_text = "Enter your city name"
	_city_name_input.max_length = 28
	_city_name_input.virtual_keyboard_enabled = true
	_city_name_input.text_submitted.connect(func(_submitted: String) -> void: _submit_city_name())
	_city_name_input.custom_minimum_size = Vector2(0, 48)
	_city_name_input.add_theme_font_size_override("font_size", 19)
	_city_name_input.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_city_name_input.text = GameManager.city_name
	_city_name_input.mouse_filter = Control.MOUSE_FILTER_STOP
	_city_name_row.add_child(_city_name_input)

	_city_name_button = _make_action_button("SAVE CITY", Color("#55D6A0"), Color("#123348"), 136)
	_city_name_button.name = "SaveCityNameButton"
	_city_name_button.mouse_filter = Control.MOUSE_FILTER_STOP
	_city_name_button.pressed.connect(_submit_city_name)
	_city_name_row.add_child(_city_name_button)

	var scroll := ScrollContainer.new()
	scroll.mouse_filter = Control.MOUSE_FILTER_STOP
	scroll.size_flags_vertical = Control.SIZE_EXPAND_FILL
	scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	layout.add_child(scroll)

	var body := VBoxContainer.new()
	body.mouse_filter = Control.MOUSE_FILTER_IGNORE
	body.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	body.add_theme_constant_override("separation", 12)
	scroll.add_child(body)

	_description = Label.new()
	_description.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_description.add_theme_color_override("font_color", Color("#F0F6FA"))
	_description.add_theme_font_size_override("font_size", 17)
	_description.mouse_filter = Control.MOUSE_FILTER_IGNORE
	body.add_child(_description)

	_hint = Label.new()
	_hint.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_hint.add_theme_color_override("font_color", Color("#A8E7B0"))
	_hint.add_theme_font_size_override("font_size", 16)
	_hint.mouse_filter = Control.MOUSE_FILTER_IGNORE
	body.add_child(_hint)

	_result = Label.new()
	_result.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_result.add_theme_color_override("font_color", Color("#D5E8FF"))
	_result.add_theme_font_size_override("font_size", 15)
	_result.mouse_filter = Control.MOUSE_FILTER_IGNORE
	body.add_child(_result)

	_progress = ProgressBar.new()
	_progress.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_progress.min_value = 0
	_progress.max_value = STEP_DATA.size()
	_progress.show_percentage = false
	_progress.custom_minimum_size.y = 12
	_progress.add_theme_stylebox_override("background", _make_progress_style(Color("#24465A")))
	_progress.add_theme_stylebox_override("fill", _make_progress_style(Color("#45C5A0")))
	layout.add_child(_progress)

	var actions := HBoxContainer.new()
	actions.mouse_filter = Control.MOUSE_FILTER_IGNORE
	actions.alignment = BoxContainer.ALIGNMENT_END
	actions.add_theme_constant_override("separation", 10)
	layout.add_child(actions)

	_later_button = _make_action_button("Later", Color("#29485B"), Color.WHITE, 112)
	_later_button.name = "TutorialLaterButton"
	_later_button.mouse_filter = Control.MOUSE_FILTER_STOP
	_later_button.pressed.connect(_hide_for_later)
	actions.add_child(_later_button)

	_skip_button = _make_action_button("Skip guide", Color("#D9F2FF"), Color("#123348"), 142)
	_skip_button.name = "TutorialSkipButton"
	_skip_button.mouse_filter = Control.MOUSE_FILTER_STOP
	_skip_button.pressed.connect(_skip_tutorial)
	actions.add_child(_skip_button)

	_show_next_time_checkbox = CheckBox.new()
	_show_next_time_checkbox.name = "ShowGuideNextTimeCheckBox"
	_show_next_time_checkbox.text = "Show this guide automatically next time"
	_show_next_time_checkbox.button_pressed = auto_show_next_time
	_show_next_time_checkbox.focus_mode = Control.FOCUS_ALL
	_show_next_time_checkbox.add_theme_font_size_override("font_size", 15)
	_show_next_time_checkbox.add_theme_color_override("font_color", Color("#D7F0FA"))
	_show_next_time_checkbox.mouse_filter = Control.MOUSE_FILTER_STOP
	_show_next_time_checkbox.toggled.connect(_on_show_next_time_toggled)
	layout.add_child(_show_next_time_checkbox)

	_target_highlight = TutorialTargetHighlight.new()
	_target_highlight.name = "TutorialTargetHighlight"
	_target_highlight.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_target_highlight.z_index = 210
	_target_highlight.hide()
	add_child(_target_highlight)

	_finger_pointer = TutorialPointerVisual.new()
	_finger_pointer.name = "ActionFingerPointer"
	_finger_pointer.size = Vector2(64, 64)
	_finger_pointer.custom_minimum_size = Vector2(64, 64)
	_finger_pointer.pivot_offset = Vector2(32.0, 32.0)
	_finger_pointer.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_finger_pointer.z_index = 220
	# Keep the pointer under TutorialGuide so it remains discoverable as part
	# of the guide and is cleaned up with it. _pointer_position_from_viewport()
	# converts screen coordinates through this CanvasLayer final transform,
	# so HUD targets still align correctly without reparenting across layers.
	add_child(_finger_pointer)

	_layout_guide_panel()
	_update_city_name_controls()

func _make_panel_style() -> StyleBoxFlat:
	var style := StyleBoxFlat.new()
	style.bg_color = Color(0.045, 0.13, 0.19, 0.88)
	style.border_color = Color(0.45, 0.80, 0.94, 0.90)
	style.set_border_width_all(2)
	style.set_corner_radius_all(28)
	style.content_margin_left = 16
	style.content_margin_right = 16
	style.content_margin_top = 12
	style.content_margin_bottom = 10
	style.shadow_color = Color(0, 0, 0, 0.22)
	style.shadow_size = 8
	return style

func _make_progress_style(color: Color) -> StyleBoxFlat:
	var style := StyleBoxFlat.new()
	style.bg_color = color
	style.set_corner_radius_all(8)
	return style

func _make_action_button(label: String, background: Color, foreground: Color, width: float) -> Button:
	var button := Button.new()
	button.text = label
	button.custom_minimum_size = Vector2(width, 50)
	button.add_theme_font_size_override("font_size", 19)
	button.add_theme_color_override("font_color", foreground)
	button.add_theme_color_override("font_hover_color", foreground)
	button.add_theme_stylebox_override("normal", _make_button_style(background))
	button.add_theme_stylebox_override("hover", _make_button_style(background.lightened(0.10)))
	button.add_theme_stylebox_override("pressed", _make_button_style(background.darkened(0.10)))
	return button

func _make_button_style(color: Color) -> StyleBoxFlat:
	var style := StyleBoxFlat.new()
	style.bg_color = color
	style.set_corner_radius_all(14)
	style.content_margin_left = 14
	style.content_margin_right = 14
	style.content_margin_top = 8
	style.content_margin_bottom = 8
	return style

static func get_panel_layout(viewport_size: Vector2, first_step: bool) -> Dictionary:
	var compact_profile := viewport_size.x < 900.0 or viewport_size.y < 520.0
	var panel_top := 78.0
	var panel_width := minf(380.0 if compact_profile else 430.0, maxf(260.0, viewport_size.x - 24.0))
	var desired_height := (270.0 if compact_profile else 310.0) if first_step else (230.0 if compact_profile else 245.0)
	var available_height := maxf(150.0, viewport_size.y - panel_top - 12.0)
	return {
		"left": 12.0,
		"top": panel_top,
		"width": panel_width,
		"height": minf(desired_height, available_height)
	}

func _layout_guide_panel() -> void:
	if not is_instance_valid(_panel):
		return
	var layout := get_panel_layout(get_viewport().get_visible_rect().size, current_step == 0 and not completed)
	_panel.anchor_left = 0.0
	_panel.anchor_right = 0.0
	_panel.anchor_top = 0.0
	_panel.anchor_bottom = 0.0
	_panel.offset_left = float(layout.get("left", 12.0))
	_panel.offset_right = _panel.offset_left + float(layout.get("width", 430.0))
	_panel.offset_top = float(layout.get("top", 78.0))
	_panel.offset_bottom = _panel.offset_top + float(layout.get("height", 270.0))
	if is_instance_valid(_bubble_tail):
		_bubble_tail.position = Vector2(_panel.offset_left + 36.0, _panel.offset_bottom - 2.0)

func _on_viewport_size_changed() -> void:
	_layout_guide_panel()

func _refresh_guide() -> void:
	if not is_instance_valid(_panel):
		return
	if current_step != 1:
		_road_tutorial_phase = ""
	_layout_guide_panel()
	if current_step >= STEP_DATA.size():
		_show_completion()
		return
	var step: Dictionary = STEP_DATA[current_step]
	_update_city_name_controls()
	_title.text = str(step.get("title", ""))
	var required_level := get_step_required_level(str(step.get("id", "")))
	if GameManager.level < required_level:
		_description.text = "This lesson unlocks at Mayor Level %d. Continue growing your city; the guide will activate it automatically." % required_level
		_hint.text = "UNLOCKS AT MAYOR LEVEL %d" % required_level
	else:
		_description.text = str(step.get("description", ""))
		_hint.text = str(step.get("hint", ""))
	_result.text = str(step.get("result", ""))
	_counter.text = "STEP %d OF %d" % [current_step + 1, STEP_DATA.size()]
	_progress.value = current_step
	_update_finger_pointer()

func _update_city_name_controls() -> void:
	var is_name_step := current_step == 0 and not completed
	if is_instance_valid(_city_name_row):
		_city_name_row.visible = is_name_step
	if is_instance_valid(_icon_legend):
		_icon_legend.visible = not is_name_step
	if is_instance_valid(_result):
		_result.visible = not is_name_step
	if is_instance_valid(_icon_legend) and not GameManager.city_name.is_empty():
		_icon_legend.text = GameManager.city_name + "  ·  Roads  ·  Homes  ·  Factory  ·  Shops  ·  Storage"

func _submit_city_name() -> void:
	if not is_instance_valid(_city_name_input):
		return
	var chosen_name := _city_name_input.text.strip_edges()
	if chosen_name.is_empty():
		_city_name_input.placeholder_text = "Please enter a city name first"
		_city_name_input.grab_focus()
		return
	if not GameManager.set_city_name(chosen_name):
		return
	milestones["city_name"] = true
	_save_progress()
	SaveManager.save_game()
	var hud := get_tree().current_scene.get_node_or_null("HUD") if get_tree().current_scene else null
	if is_instance_valid(hud):
		var status := hud.get("status_label") as Label
		if is_instance_valid(status):
			status.text = "Welcome to %s! Your city is ready to grow." % GameManager.city_name
	_advance_completed_steps()
	_refresh_guide()

func _update_finger_pointer() -> void:
	if not is_instance_valid(_finger_pointer) or _dismissed or completed:
		_hide_target_highlight()
		if is_instance_valid(_finger_pointer):
			_finger_pointer.hide()
		return
	var step_id := str(STEP_DATA[current_step].get("id", ""))
	if GameManager.level < get_step_required_level(step_id):
		_finger_pointer.hide()
		_hide_target_highlight()
		return
	if current_step == 0:
		# The name field and SAVE CITY action are already visible and self-explanatory.
		# Hiding the pointer here avoids covering the instruction or mobile keyboard.
		_finger_pointer.hide()
		_hide_target_highlight()
		return

	var hud := get_tree().current_scene.get_node_or_null("HUD") if get_tree().current_scene else null
	var target: Control = null
	var world_target := Vector3.ZERO
	var has_world_target := false
	if step_id == "road":
		var scene := get_tree().current_scene
		var road_system = scene.get_node_or_null("World/RoadSystem") if scene else null
		var active_category := str(hud.get("active_category")) if is_instance_valid(hud) else ""
		var city_input := scene.find_child("CityInput", true, false) if scene else null
		var pending_route: Variant = city_input.get("pending_road_confirmation") if is_instance_valid(city_input) else []
		var pending_count: int = pending_route.size() if pending_route is Array else 0
		var road_phase := get_road_tutorial_phase(
			active_category,
			is_instance_valid(road_system) and bool(road_system.get("is_road_mode")),
			pending_count,
			bool(milestones.get("road", false))
		)
		_refresh_road_tutorial_copy(road_phase)
		match road_phase:
			"select_roads":
				if is_instance_valid(hud):
					target = hud.find_child("Tool_Road", true, false) as Control
			"select_build_road":
				if is_instance_valid(hud):
					target = hud.find_child("road_build", true, false) as Control
			"draw_preview":
				if is_instance_valid(road_system):
					var route_phase := fposmod(_finger_elapsed / 4.0, 1.0)
					var route_x := lerpf(-23.0, -19.0, route_phase)
					world_target = BuildManager.grid_to_world(Vector2i(roundi(route_x), -1)) + Vector3(0.0, 0.35, 0.0)
					has_world_target = true
			"confirm_preview":
				if is_instance_valid(city_input):
					target = city_input.find_child("ConfirmRoadButton", true, false) as Control
	elif is_instance_valid(hud):
		match step_id:
			"storage_upgrade":
				var storage_panel := hud.get("storage_panel") as Control
				if is_instance_valid(storage_panel) and storage_panel.is_visible_in_tree():
					target = storage_panel.find_child("ConfirmStorageSpecialItemUpgrade", true, false) as Control
				else:
					target = hud.find_child("StorageAction", true, false) as Control
			"land_expansion":
				var expansion_panel := hud.find_child("LandExpansionPanel", true, false) as Control
				if is_instance_valid(expansion_panel) and expansion_panel.is_visible_in_tree():
					target = expansion_panel.find_child("ConfirmLandExpansion", true, false) as Control
				else:
					target = hud.find_child("Tool_LandExpansion", true, false) as Control
			"home", "factory", "store":
				var category := "residential" if step_id == "home" else ("industrial" if step_id == "factory" else "commercial")
				var option_id := "residential_villa" if step_id == "home" else ("factory_small" if step_id == "factory" else "building_supplies")
				var info_panel := hud.get("catalog_info_panel") as Control
				if is_instance_valid(info_panel) and info_panel.visible:
					target = info_panel.find_child("CatalogBuildButton", true, false) as Control
				elif BuildManager.is_placing:
					var placement := _get_valid_placement_world_target()
					has_world_target = bool(placement.get("valid", false))
					world_target = placement.get("position", Vector3.ZERO)
				elif str(hud.get("active_category")) == category:
					# ToolSubmenu is nested inside ToolSubmenuScroll, not a direct HUD child.
					# Search recursively so the pointer advances from the category icon to its real card.
					var submenu := hud.find_child("ToolSubmenu", true, false) as Control
					if is_instance_valid(submenu) and submenu.is_visible_in_tree():
						target = hud.find_child(option_id, true, false) as Control
				if not is_instance_valid(target) and not has_world_target:
					target = hud.find_child("Tool_" + category.capitalize(), true, false) as Control
			_:
				var target_name := str(STEP_DATA[current_step].get("target", ""))
				target = hud.find_child(target_name, true, false) as Control if not target_name.is_empty() else null

	if is_instance_valid(target) and target.is_visible_in_tree():
		_point_to_control(target)
		return
	if not has_world_target:
		var wanted_category := ""
		match step_id:
			"raw": wanted_category = "industrial"
			"crafted": wanted_category = "commercial"
			"upgrade": wanted_category = "residential"
		if not wanted_category.is_empty():
			var camera := get_viewport().get_camera_3d()
			if camera != null:
				for building in BuildManager.buildings.values():
					if not is_instance_valid(building) or str(building.get("status")) != "completed":
						continue
					var definition: Dictionary = building.get("definition") if building.get("definition") is Dictionary else {}
					if str(definition.get("category", "")) != wanted_category:
						continue
					world_target = building.global_position + Vector3(0.0, 5.0, 0.0)
					if not camera.is_position_behind(world_target):
						has_world_target = true
						break
	if has_world_target:
		_point_to_world_position(world_target)
	else:
		_finger_pointer.hide()
		_hide_target_highlight()

func _pointer_position_from_viewport(viewport_position: Vector2) -> Vector2:
	var pointer_layer := _finger_pointer.get_parent() as CanvasLayer if is_instance_valid(_finger_pointer) else null
	var layer_transform := pointer_layer.get_final_transform() if is_instance_valid(pointer_layer) else get_final_transform()
	return layer_transform.affine_inverse() * viewport_position

static func get_road_tutorial_phase(active_category: String, road_mode: bool, pending_route_size: int, road_complete: bool) -> String:
	if road_complete:
		return "road_complete"
	if pending_route_size > 0:
		return "confirm_preview"
	if road_mode:
		return "draw_preview"
	if active_category == "road":
		return "select_build_road"
	return "select_roads"


func _refresh_road_tutorial_copy(phase: String) -> void:
	if current_step != 1 or phase == _road_tutorial_phase:
		return
	_road_tutorial_phase = phase
	if not is_instance_valid(_description) or not is_instance_valid(_hint):
		return
	match phase:
		"select_roads":
			_description.text = "Tap the Roads category on the right toolbar. The highlighted Roads icon opens the road tools."
			_hint.text = "1/4  OPEN ROADS"
		"select_build_road":
			_description.text = "Choose Build Road from the Roads tools. The finger highlights the real Build Road control."
			_hint.text = "2/4  SELECT BUILD ROAD"
		"draw_preview":
			_description.text = "Drag from the connected city entrance. The road snaps to a straight direction; release to inspect the asphalt preview. Nothing is saved yet."
			_hint.text = "3/4  DRAW A ROUTE  ·  RELEASE TO PREVIEW"
		"confirm_preview":
			_description.text = "Inspect the highlighted confirmation control. Confirm saves the preview to your city; Cancel discards it and returns you to drawing. Only Confirm completes this lesson."
			_hint.text = "4/4  CONFIRM TO BUILD  ·  CANCEL TO REDRAW"
		"road_complete":
			_description.text = "Your connected road has been confirmed and added to the city."
			_hint.text = "ROAD BUILT"


static func get_target_highlight_rect(target_transform: Transform2D, target_size: Vector2, layer_transform: Transform2D, padding: float = 5.0) -> Rect2:
	var inverse_layer := layer_transform.affine_inverse()
	var corners: Array[Vector2] = [
		Vector2.ZERO,
		Vector2(target_size.x, 0.0),
		target_size,
		Vector2(0.0, target_size.y)
	]
	var first_point: Vector2 = inverse_layer * (target_transform * corners[0])
	var minimum: Vector2 = first_point
	var maximum: Vector2 = first_point
	for index in range(1, corners.size()):
		var point: Vector2 = inverse_layer * (target_transform * corners[index])
		minimum = minimum.min(point)
		maximum = maximum.max(point)
	var inset := Vector2.ONE * maxf(0.0, padding)
	return Rect2(minimum - inset, maximum - minimum + inset * 2.0)


func _position_target_highlight(target: Control) -> void:
	if not is_instance_valid(_target_highlight) or not is_instance_valid(target) or not target.is_visible_in_tree():
		if is_instance_valid(_target_highlight):
			_target_highlight.hide()
		return
	var pointer_layer := _finger_pointer.get_parent() as CanvasLayer
	var layer_transform := pointer_layer.get_final_transform() if is_instance_valid(pointer_layer) else get_final_transform()
	var target_rect := get_target_highlight_rect(target.get_global_transform_with_canvas(), target.size, layer_transform, 5.0)
	var bounds_changed := not _target_highlight.size.is_equal_approx(target_rect.size)
	_target_highlight.position = target_rect.position
	_target_highlight.size = target_rect.size
	if bounds_changed:
		_target_highlight.queue_redraw()
	_target_highlight.show()


func _hide_target_highlight() -> void:
	if is_instance_valid(_target_highlight):
		_target_highlight.hide()


func _point_to_control(target: Control) -> void:
	if not is_instance_valid(target) or not target.is_visible_in_tree():
		_finger_pointer.hide()
		_hide_target_highlight()
		return
	_position_target_highlight(target)
	# The pointer is hosted by HUD's CanvasLayer so it uses the exact same
	# canvas transform as the toolbar and dynamically-created catalog cards.
	var target_anchor_in_viewport := target.get_global_transform_with_canvas() * Vector2(target.size.x * 0.72, target.size.y * 0.5)
	var pointer_center := target_anchor_in_viewport + Vector2(0.0, 27.0 + sin(_finger_elapsed * 5.0) * 4.0)
	var pointer_origin := pointer_center - _finger_pointer.size * 0.5
	_finger_pointer.position = _pointer_position_from_viewport(pointer_origin)
	_finger_pointer.show()

func _point_to_world_position(world_position: Vector3) -> void:
	_hide_target_highlight()
	var camera := get_viewport().get_camera_3d()
	if camera == null or camera.is_position_behind(world_position):
		_finger_pointer.hide()
		return
	var world_anchor_in_viewport := camera.unproject_position(world_position)
	var pointer_center := world_anchor_in_viewport + Vector2(0.0, 27.0 + sin(_finger_elapsed * 5.0) * 4.0)
	var pointer_origin := pointer_center - _finger_pointer.size * 0.5
	_finger_pointer.position = _pointer_position_from_viewport(pointer_origin)
	_finger_pointer.show()

func _get_valid_placement_world_target() -> Dictionary:
	var type_id := BuildManager.selected_building_type
	if type_id.is_empty() or not BuildManager.building_types.has(type_id):
		return {"valid": false}
	var definition: Dictionary = BuildManager.building_types[type_id]
	var footprint: Vector2i = definition.get("size", Vector2i(2, 2))
	var scene := get_tree().current_scene
	var road_system := scene.get_node_or_null("World/RoadSystem") if scene else null
	if road_system == null:
		return {"valid": false}
	for road_cell in road_system.roads.keys():
		for direction in [Vector2i.UP, Vector2i.DOWN, Vector2i.LEFT, Vector2i.RIGHT]:
			var candidate: Vector2i = road_cell + direction
			if not BuildManager.can_place_at(candidate, type_id):
				continue
			var world_position: Vector3 = BuildManager.grid_to_world(candidate) + Vector3((footprint.x - 1) * BuildManager.GRID_SIZE * 0.5, 0.0, (footprint.y - 1) * BuildManager.GRID_SIZE * 0.5)
			return {"valid": true, "position": world_position + Vector3(0.0, 4.0, 0.0)}
	return {"valid": false}

func _show_completion() -> void:
	if not is_instance_valid(_panel):
		return
	_layout_guide_panel()
	_update_city_name_controls()
	if is_instance_valid(_finger_pointer):
		_finger_pointer.hide()
	_title.text = "Your city is taking shape!"
	_description.text = "You have completed the starter guide. Keep building, producing goods, upgrading homes and improving city services."
	_hint.text = "OPEN ANY TIME  Tap the GUIDE button to review this guide."
	_result.text = "NEXT  Expand your road network and grow your city."
	_counter.text = "ALL STEPS DONE"
	_progress.value = STEP_DATA.size()
	_skip_button.text = "Close guide"
	if _skip_button.pressed.is_connected(_skip_tutorial):
		_skip_button.pressed.disconnect(_skip_tutorial)
	if not _skip_button.pressed.is_connected(_close_guide):
		_skip_button.pressed.connect(_close_guide)

static func get_step_required_level(step_id: String) -> int:
	match step_id:
		"storage_upgrade":
			return CityRules.STORAGE_UPGRADE_UNLOCK_LEVEL
		"land_expansion":
			return CityRules.LAND_EXPANSION_UNLOCK_LEVEL
		_:
			return 1


func _advance_completed_steps(persist_city: bool = true) -> void:
	var old_step := current_step
	while current_step < STEP_DATA.size():
		var step_id := str(STEP_DATA[current_step].get("id", ""))
		if GameManager.level < get_step_required_level(step_id):
			break
		if not bool(milestones.get(step_id, false)):
			break
		current_step += 1
	if current_step != old_step:
		_save_progress(persist_city)
		if is_instance_valid(_panel):
			_refresh_guide()
	if current_step >= STEP_DATA.size():
		completed = true
		_save_progress(persist_city)
		if is_instance_valid(_panel):
			_show_completion()

func _skip_tutorial() -> void:
	completed = true
	current_step = STEP_DATA.size()
	_save_progress()
	_show_completion()

func _hide_for_later() -> void:
	_dismissed = true
	_animate_guide_panel(false)
	if is_instance_valid(_finger_pointer):
		_finger_pointer.hide()

func _close_guide() -> void:
	_hide_for_later()

func open_help() -> void:
	_reopen_guide()


func _on_show_next_time_toggled(enabled: bool) -> void:
	auto_show_next_time = enabled
	_save_progress(false)


func _reopen_guide() -> void:
	_dismissed = false
	if is_instance_valid(_panel):
		_layout_guide_panel()
		_animate_guide_panel(true)
		_update_city_name_controls()
		_update_finger_pointer()
		if completed:
			_show_completion()
		else:
			_refresh_guide()

func set_player_scope(path: String) -> void:
	save_path = path
	if not _profile_progress_loaded:
		_load_progress()
		if is_instance_valid(_panel):
			_refresh_guide()

func to_save_dict() -> Dictionary:
	return {
		"current_step": current_step,
		"completed": completed,
		"tutorial_enabled": tutorial_enabled,
		"auto_show_next_time": auto_show_next_time,
		"milestones": milestones.duplicate(true)
	}

func from_save_dict(data: Dictionary) -> void:
	if data.is_empty():
		return
	_profile_progress_loaded = true
	current_step = clampi(int(data.get("current_step", 0)), 0, STEP_DATA.size())
	completed = bool(data.get("completed", false))
	tutorial_enabled = bool(data.get("tutorial_enabled", true))
	auto_show_next_time = bool(data.get("auto_show_next_time", auto_show_next_time))
	if is_instance_valid(_show_next_time_checkbox):
		_show_next_time_checkbox.set_pressed_no_signal(auto_show_next_time)
	var saved_milestones: Variant = data.get("milestones", {})
	if saved_milestones is Dictionary:
		for key in milestones:
			milestones[key] = bool(saved_milestones.get(key, false))
		if completed and (not saved_milestones.has("storage_upgrade") or not saved_milestones.has("land_expansion")):
			completed = false
			current_step = STEP_DATA.size() - 2
	if completed:
		current_step = STEP_DATA.size()
	if is_instance_valid(_panel):
		if completed:
			_show_completion()
		else:
			_refresh_guide()

func _load_progress() -> void:
	if _profile_progress_loaded:
		return
	var config := ConfigFile.new()
	if config.load(save_path) != OK:
		return
	current_step = clampi(int(config.get_value("tutorial", "current_step", 0)), 0, STEP_DATA.size())
	completed = bool(config.get_value("tutorial", "completed", false))
	_first_run_auto_opened = bool(config.get_value("tutorial", "first_run_auto_opened", false))
	auto_show_next_time = bool(config.get_value("tutorial", "auto_show_next_time", true))
	var saved_milestones: Variant = config.get_value("tutorial", "milestones", {})
	var has_city_name_history: bool = false
	if saved_milestones is Dictionary:
		has_city_name_history = saved_milestones.has("city_name")
		for key in milestones:
			milestones[key] = bool(saved_milestones.get(key, false))
		if completed and (not saved_milestones.has("storage_upgrade") or not saved_milestones.has("land_expansion")):
			completed = false
			current_step = STEP_DATA.size() - 2
	# A pre-city-name save must not silently skip the new real input step,
	# even if an older tutorial version had already been marked complete.
	if not has_city_name_history and GameManager.city_name.is_empty():
		completed = false
		current_step = 0
		milestones["city_name"] = false
	elif completed:
		current_step = STEP_DATA.size()

func _save_progress(persist_city: bool = true) -> void:
	var config := ConfigFile.new()
	config.set_value("tutorial", "current_step", current_step)
	config.set_value("tutorial", "completed", completed)
	config.set_value("tutorial", "first_run_auto_opened", _first_run_auto_opened)
	config.set_value("tutorial", "auto_show_next_time", auto_show_next_time)
	config.set_value("tutorial", "milestones", milestones)
	var directory := ProjectSettings.globalize_path(save_path.get_base_dir())
	DirAccess.make_dir_recursive_absolute(directory)
	var error := config.save(save_path)
	if error != OK:
		push_warning("[TutorialGuide] Could not save tutorial progress: %s" % error_string(error))
	elif persist_city and SaveManager.persistence_ready:
		SaveManager.save_game()

static func get_step_count() -> int:
	return STEP_DATA.size()

static func get_step_definition(index: int) -> Dictionary:
	if index < 0 or index >= STEP_DATA.size():
		return {}
	return STEP_DATA[index].duplicate(true)
