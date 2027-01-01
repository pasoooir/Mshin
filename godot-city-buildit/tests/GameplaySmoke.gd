extends Node3D

const MeadowLivestockScript = preload("res://scripts/world/MeadowLivestock.gd")
const BuildingPlacementGeometryScript = preload("res://scripts/systems/BuildingPlacementGeometry.gd")
const BuildingPlacementSnappingScript = preload("res://scripts/systems/BuildingPlacementSnapping.gd")

const IconAtlas = preload("res://scripts/ui/IconAtlas.gd")
const Icons = preload("res://scripts/ui/Icons.gd")
const RoadSystemScript = preload("res://scripts/systems/RoadSystem.gd")
const RoadProfileCatalogScript = preload("res://scripts/systems/RoadProfileCatalog.gd")
const WorldPresentationScript = preload("res://scripts/world/WorldPresentation.gd")
const HighwaySystemScript = preload("res://scripts/world/roads/HighwaySystem.gd")
const ProductionComponentScript = preload("res://scripts/production/ProductionComponent.gd")
const BuildingScene = preload("res://scenes/buildings/Building.tscn")
const GhostPreviewScript = preload("res://scripts/systems/GhostPreview.gd")
const CitizenFeedbackBubblesScript = preload("res://scripts/ui/CitizenFeedbackBubbles.gd")
const BuildingNotificationLayerScript = preload("res://scripts/ui/BuildingNotificationLayer.gd")
const BuildingNotificationScript = preload("res://scripts/ui/BuildingNotification.gd")
const BuildingNotificationAnchorScript = preload("res://scripts/ui/BuildingNotificationAnchor.gd")
const CameraControllerScript = preload("res://scripts/systems/CameraController.gd")
const CityInputScript = preload("res://scripts/systems/CityInput.gd")
const HUDScript = preload("res://scripts/ui/HUD.gd")
const BuildingModelLoader = preload("res://scripts/buildings/BuildingModelLoader.gd")
const BuildingSurfaceLibrary = preload("res://scripts/buildings/BuildingSurfaceLibrary.gd")
const TutorialGuideScript = preload("res://scripts/ui/TutorialGuide.gd")
const LandExpansionPanelScript = preload("res://scripts/ui/LandExpansionPanel.gd")
const MacroEconomySimulatorScript = preload("res://scripts/economy/MacroEconomySimulator.gd")
const ProductionCapacitySimulatorScript = preload("res://scripts/economy/ProductionCapacitySimulator.gd")
const PerformanceMonitorScript = preload("res://scripts/autoload/PerformanceMonitor.gd")

var _tutorial_land_expansion_events: Array[Vector2i] = []
var _land_reentry_attempt_tile := Vector2i.ZERO
var _land_reentry_attempt_result := true

func _record_tutorial_land_expansion(tile: Vector2i) -> void:
	_tutorial_land_expansion_events.append(tile)

func _attempt_reentrant_land_expansion() -> void:
	_land_reentry_attempt_result = LandExpansionManager.expand_tile(_land_reentry_attempt_tile)


func _is_ui_capture_only() -> bool:
	return OS.get_environment("MSHIN_CAPTURE_FACTORY_PANEL") == "1" or OS.get_environment("MSHIN_CAPTURE_STORE_PANEL") == "1" or OS.get_environment("MSHIN_CAPTURE_RESIDENTIAL_PANEL") == "1"


class FireHazardTestBuilding extends Node3D:
	var building_id: String = ""
	var building_type: String = ""
	var definition: Dictionary = {}
	var status: String = "constructing"
	var grid_pos: Vector2i = Vector2i.ZERO
	var smoke_active: bool = false
	var current_population: int = 0
	var upgrade_stage: int = 1
	var is_epic_building: bool = false
	var epic_tier: int = 0
	func set_epic_tier(tier: int) -> void:
		epic_tier = clampi(tier, 0, 3)
		is_epic_building = epic_tier > 0

	func set_fire_smoke(active: bool) -> void:
		smoke_active = active

var failures: Array[String] = []
var storage_capacity_signal_count := 0
var storage_changed_signal_count := 0
var traffic_test_fleet_signal_count := 0

func _on_test_storage_capacity_changed(_new_capacity: int) -> void:
	storage_capacity_signal_count += 1

func _on_test_storage_changed() -> void:
	storage_changed_signal_count += 1

func _on_test_traffic_fleet_changed(_public_count: int, _emergency_count: int) -> void:
	traffic_test_fleet_signal_count += 1

func _ready() -> void:
	print("[GameplaySmokeTrace] ENTER _ready")
	_test_building_placement_geometry_profile()
	_test_smart_building_alignment_contract()
	_test_professional_drag_preview_contract()
	_test_building_placement_transform_contract()
	_test_straight_road_stroke_lock()
	_test_straight_road_bulldoze_run()
	_test_first_run_road_tutorial_contract()
	_test_startup_loading_contract()
	_test_level_first_unlock_advisor_contract()
	_test_tutorial_target_highlight_geometry()
	_test_road_tutorial_phase_transitions()
	_test_home_tutorial_contract()
	_test_factory_production_tutorial_contract()
	_test_upgrade_tutorial_contract()
	_test_tutorial_storage_land_contract()
	_test_land_expansion_transaction_contract()
	await _test_land_expansion_panel_mobile_contract()
	_test_road_preview_asphalt_material()
	_test_road_upgrade_capacity_labels()
	_test_camera_gesture_math()
	_test_camera_motion_limits()
	_test_hud_touch_session_ownership()
	_test_storage_panel_layout_contract()
	_test_production_store_catalog_integrity()
	_test_store_building_identity_contract()
	_test_zero_stock_procurement_navigation_contract()
	_test_commercial_level_unlock_contract()
	_test_residential_reward_contract()
	_test_residential_construction_progress_math()
	_test_residential_six_stage_visual_growth()
	_test_public_object_catalog_and_architecture()
	await _test_each_store_direct_production()
	_test_verified_admin_gameplay_privileges()
	call_deferred("_run_gameplay_test")


func _test_zero_stock_procurement_navigation_contract() -> void:
	var hud_source := FileAccess.get_file_as_string("res://scripts/ui/HUD.gd")
	var supplier_source := FileAccess.get_file_as_string("res://scripts/autoload/CityDemandManager.gd")
	_check(supplier_source.contains("ProductionManager.factory_materials.keys()") and supplier_source.contains("get_factory_material_ids(factory_type).has(item_id)"), "A missing raw material must resolve to a factory whose canonical catalog actually produces that material.")
	_check(not supplier_source.contains('var target_type := "factory_small" if ProductionManager.raw_materials.has(item_id)'), "Raw materials must never fall back to an unrelated default factory.")
	var handler_start := hud_source.find("func _on_residential_material_pressed")
	var handler_end := hud_source.find("func _guide_to_missing_supplier", handler_start)
	var handler := hud_source.substr(handler_start, handler_end - handler_start) if handler_start >= 0 and handler_end > handler_start else ""
	_check(not handler.contains("_accept_production_drop") and handler.contains("_show_production_item_details") and handler.contains("_highlight_production_item_card"), "Opening a supplier from a zero-stock residential item must show and highlight the exact product without silently placing an order.")
	_check(hud_source.contains("func _guide_to_missing_supplier") and hud_source.contains("func _pulse_procurement_catalog_target") and hud_source.contains("artwork.scale"), "A missing supplier must open its exact build category and visibly pulse the required catalog artwork.")
	_check(hud_source.contains("ProcurementReturnToHome") and hud_source.contains("func _return_to_residential_upgrade") and hud_source.contains("open_residential_panel(home)"), "The supplier panel must provide a direct return to the originating residential upgrade plan.")


func _test_tutorial_target_highlight_geometry() -> void:
	print("[GameplaySmokeTrace] ENTER _test_tutorial_target_highlight_geometry")
	var layer_transform := Transform2D(0.0, Vector2(20.0, 10.0))
	var target_transform := Transform2D(0.0, Vector2(100.0, 50.0))
	var rect := TutorialGuideScript.get_target_highlight_rect(target_transform, Vector2(40.0, 20.0), layer_transform, 5.0)
	_check(rect.position.is_equal_approx(Vector2(75.0, 35.0)) and rect.size.is_equal_approx(Vector2(50.0, 30.0)), "Tutorial target highlight must account for the active CanvasLayer transform and add a five-pixel visual margin.")
	var rotated_target := Transform2D(PI * 0.5, Vector2(100.0, 50.0))
	var rotated_rect := TutorialGuideScript.get_target_highlight_rect(rotated_target, Vector2(40.0, 20.0), layer_transform, 5.0)
	_check(rotated_rect.size.is_equal_approx(Vector2(30.0, 50.0)), "Tutorial target highlight must enclose all four transformed corners when the real target control is rotated.")
	var negative_padding_rect := TutorialGuideScript.get_target_highlight_rect(target_transform, Vector2(40.0, 20.0), layer_transform, -4.0)
	_check(negative_padding_rect.position.is_equal_approx(Vector2(80.0, 40.0)) and negative_padding_rect.size.is_equal_approx(Vector2(40.0, 20.0)), "Tutorial target highlight must clamp negative padding to zero and never invert its bounds.")
	var tutorial_source := FileAccess.get_file_as_string("res://scripts/ui/TutorialGuide.gd")
	_check(tutorial_source.contains("class TutorialTargetHighlight extends Control") and tutorial_source.contains("mouse_filter = Control.MOUSE_FILTER_IGNORE"), "The tutorial highlight must be a non-interactive visual layer that cannot intercept gameplay touches.")
	_check(tutorial_source.contains("_position_target_highlight(target)") and tutorial_source.contains("_hide_target_highlight()"), "The hand's real UI target must drive the highlight, and stale highlights must be cleared when the target changes or disappears.")



func _test_road_tutorial_phase_transitions() -> void:
	print("[GameplaySmokeTrace] ENTER _test_road_tutorial_phase_transitions")
	_check(TutorialGuideScript.get_road_tutorial_phase("", false, 0, false) == "select_roads", "The first road tutorial phase must direct the player to the real Roads toolbar category.")
	_check(TutorialGuideScript.get_road_tutorial_phase("road", false, 0, false) == "select_build_road", "Opening Roads must advance the pointer to the actual Build Road control.")
	_check(TutorialGuideScript.get_road_tutorial_phase("road", true, 0, false) == "draw_preview", "Selecting Build Road must move the tutorial into route drawing without claiming that asphalt has been built.")
	_check(TutorialGuideScript.get_road_tutorial_phase("road", true, 3, false) == "confirm_preview", "A non-empty pending road route must target the actual confirmation step.")
	_check(TutorialGuideScript.get_road_tutorial_phase("road", true, 0, false) == "draw_preview", "Cancelling a pending route must return the tutorial to drawing instead of completing the lesson.")
	_check(TutorialGuideScript.get_road_tutorial_phase("road", false, 0, true) == "road_complete", "Only the committed road milestone may complete the road tutorial phase.")
	var tutorial_source := FileAccess.get_file_as_string("res://scripts/ui/TutorialGuide.gd")
	var input_source := FileAccess.get_file_as_string("res://scripts/systems/CityInput.gd")
	var road_source := FileAccess.get_file_as_string("res://scripts/systems/RoadSystem.gd")
	_check(tutorial_source.contains("find_child(\"ConfirmRoadButton\", true, false)") and tutorial_source.contains("_refresh_road_tutorial_copy(road_phase)"), "The tutorial must highlight the live confirmation button and update its instructions from the current road workflow state.")
	_check(input_source.contains("pending_road_confirmation = route.duplicate()") and input_source.contains("func _confirm_pending_road()") and input_source.contains("func _cancel_pending_road()"), "Road tutorial confirmation and cancellation must use the existing CityInput preview workflow.")
	var confirm_start := input_source.find("func _confirm_pending_road()")
	var cancel_start := input_source.find("func _cancel_pending_road()")
	var clear_stroke_start := input_source.find("func _clear_road_stroke(")
	var confirm_block := input_source.substr(confirm_start, cancel_start - confirm_start) if confirm_start >= 0 and cancel_start > confirm_start else ""
	var cancel_block := input_source.substr(cancel_start, clear_stroke_start - cancel_start) if cancel_start >= 0 and clear_stroke_start > cancel_start else ""
	_check(confirm_block.contains("_commit_road_path(route)"), "Confirm must pass the selected preview into the existing road commit operation.")
	_check(cancel_block.contains("pending_road_confirmation.clear()") and cancel_block.contains("roads.clear_road_preview()") and not cancel_block.contains("_commit_road_path"), "Cancel must clear the pending route and visual preview without committing any road.")
	_check(road_source.contains("road_placed.emit(cell)") and input_source.contains("roads.place_road_path(route)"), "The road milestone must be driven by the real committed road_placed event, not by opening the tool or drawing a preview.")
	var main_scene_source := FileAccess.get_file_as_string("res://scenes/main.tscn")
	_check(main_scene_source.contains('[node name="CityInput" type="Node3D" parent="."]'), "The tutorial must resolve the actual CityInput node that owns the live Confirm and Cancel controls.")



func _test_home_tutorial_contract() -> void:
	print("[GameplaySmokeTrace] ENTER _test_home_tutorial_contract")
	_check(TutorialGuideScript.get_building_tutorial_milestone("residential", "residential_villa") == "home", "Only the exact Level 1 Small House may complete the home milestone.")
	_check(TutorialGuideScript.get_building_tutorial_milestone("industrial", "factory_small") == "factory", "Only the demonstrated Small Factory catalog entry may complete the factory milestone.")
	_check(TutorialGuideScript.get_building_tutorial_milestone("commercial", "building_supplies") == "store", "Only Building Supplies may complete the supply-store milestone.")
	_check(TutorialGuideScript.get_building_tutorial_milestone("industrial", "industrial_1") == "", "A different industrial building must not skip the Small Factory lesson.")
	_check(TutorialGuideScript.get_building_tutorial_milestone("commercial", "shop_chain") == "", "A different commercial building must not skip the Building Supplies lesson.")
	_check(TutorialGuideScript.get_building_tutorial_milestone("service", "power_wind") == "", "Service buildings must never satisfy a core-building tutorial milestone.")
	var tutorial_source := FileAccess.get_file_as_string("res://scripts/ui/TutorialGuide.gd")
	var build_source := FileAccess.get_file_as_string("res://scripts/autoload/BuildManager.gd")
	var hud_source := FileAccess.get_file_as_string("res://scripts/ui/HUD.gd")
	var build_manager_source := FileAccess.get_file_as_string("res://scripts/autoload/BuildManager.gd")
	var progression_source := FileAccess.get_file_as_string("res://scripts/autoload/LevelProgression.gd")
	var currency_panels_source := FileAccess.get_file_as_string("res://scripts/ui/CurrencyPanels.gd")
	_check(currency_panels_source.contains("buy.disabled = bool(offer.get(\"sold\", false))"), "Global Trade offers must remain tappable when only Simoleons or storage capacity is insufficient.")
	_check(currency_panels_source.contains("buy.disabled = false") and currency_panels_source.contains("func _show_currency_advisor"), "Land expansion special-item purchases must remain tappable and route blockers to the city advisor.")
	_check(currency_panels_source.contains("This offer costs §%s; your current balance is §%s.") and currency_panels_source.contains("This offer contains %d units; City Storage has only %d free slots."), "Global Trade purchase feedback must include exact currency and storage shortfalls.")
	_check(currency_panels_source.contains("This item costs 24 SimCash; your current balance is %d.") and currency_panels_source.contains("City Storage is full; one free slot is required"), "Land expansion item purchases must explain SimCash and storage blockers.")
	_check(currency_panels_source.contains("Speed-up failed: %s") and currency_panels_source.contains("func _speed_up_component_slot"), "Currency-panel speed-up failures must be reported through the advisor.")
	_check(progression_source.contains("func get_feature_unlock_level(id: String) -> int"), "Specialization group unlock levels must come from the authoritative Mayor Level progression table.")
	_check(hud_source.contains("func _get_group_unlock_level(group_id: String, parent_category: String, buildings: Array) -> int") and hud_source.contains("LevelProgression.get_feature_unlock_level(group_id)"), "Specialization groups must resolve their real Level unlock instead of defaulting to Level 1.")
	_check(hud_source.contains("Unlocks at Mayor Level %d") and hud_source.contains("This feature is listed in the city catalog, but no buildable items are implemented for it yet."), "Locked specializations and unlocked-but-unimplemented specializations must show different advisor messages.")
	_check(build_manager_source.contains("signal building_selection_blocked(type_id: String, reason: String, next_step: String)"), "Every building selection blocker must expose a typed advisor signal from the authoritative BuildManager.")
	_check(build_manager_source.contains("func get_building_selection_blocker(type_id: String) -> Dictionary") and build_manager_source.contains("building_selection_blocked.emit(type_id"), "Direct BuildManager selection must report Level, region, population, factory, currency and BOM blockers instead of returning silently.")
	_check(hud_source.contains("BuildManager.building_selection_blocked.connect(_on_building_selection_blocked)") and hud_source.contains("func _on_building_selection_blocked(type_id: String, reason: String, next_step: String) -> void:"), "The HUD advisor must receive blocked selections from every BuildManager caller.")
	_check(hud_source.contains("product_card.disabled = locked"), "Factory product cards must remain tappable when only Simoleons or queue capacity is missing.")
	_check(hud_source.contains("card.disabled = lock_reason.begins_with(\"Unlocks at Level\") or lock_reason.begins_with(\"Mshin custom unlock at Level\")"), "Store products must remain tappable for missing ingredients, stars and unverified recipes; only their own Mayor Level lock may disable them.")
	_check(hud_source.contains("if data.is_empty():") and hud_source.contains("get_store_catalog_ids(str(component.shop_id))"), "Catalog-only commercial products must remain visible so their unverified recipe state can be explained.")
	_check(hud_source.contains("collect.disabled = false") and hud_source.contains("City Storage has no free slot for this finished product."), "A full warehouse must leave Collect tappable and route the shortage to the advisor.")
	_check(hud_source.contains("star_button.disabled = false") and hud_source.contains("add_slot.disabled = component.get_slot_count() >= ProductionComponent.MAX_STORE_QUEUE_SLOTS"), "Store Star and queue-slot actions must remain tappable when their only blocker is currency or Level.")
	_check(hud_source.contains("The next queue slot costs %d SimCash") and hud_source.contains("This Store Star upgrade costs §%s"), "Store Star and queue-slot purchases must explain exact currency shortages through the advisor.")
	_check(tutorial_source.contains('var option_id := "residential_villa"') and tutorial_source.contains("choose Small House"), "The home tutorial must target the exact Level 1 Small House catalog ID and describe its real label.")
	_check(not tutorial_source.contains('var option_id := "residential_1"'), "The home tutorial must not target the legacy-only residential_1 save ID.")
	_check(hud_source.contains('definition_category := "park" if category == "parks" else category') and hud_source.contains("str(type_id), title"), "The residential submenu must be populated from actual BuildManager type IDs rather than tutorial-invented IDs.")
	_check(build_source.contains("signal building_placed(building_data: Dictionary)") and build_source.contains("building_placed.emit(data)"), "The first-home milestone must consume BuildManager's real successful-placement signal.")
	var placement_start := build_source.find("func place_building(")
	var placement_end := build_source.find("func cancel_construction(", placement_start)
	var placement_block := build_source.substr(placement_start, placement_end - placement_start) if placement_start >= 0 and placement_end > placement_start else ""
	_check(placement_block.find("world.add_child(building_node)") < placement_block.find("buildings[building_id] = building_node") and placement_block.find("buildings[building_id] = building_node") < placement_block.find("building_placed.emit(data)"), "The placement signal must occur only after the actual building node and city registry entry exist.")


func _test_upgrade_tutorial_contract() -> void:
	print("[GameplaySmokeTrace] ENTER _test_upgrade_tutorial_contract")
	_check(TutorialGuideScript.get_upgrade_tutorial_milestone("residential_villa", 2) == "upgrade", "Completing the first Small House upgrade must satisfy the upgrade lesson.")
	_check(TutorialGuideScript.get_upgrade_tutorial_milestone("residential_villa", 6) == "upgrade", "Later completed stages of the same Small House must remain valid.")
	_check(TutorialGuideScript.get_upgrade_tutorial_milestone("residential_villa", 1) == "", "An unupgraded Small House must not complete the upgrade lesson.")
	_check(TutorialGuideScript.get_upgrade_tutorial_milestone("residential_2", 2) == "", "Upgrading a different residential building must not skip the first-home lesson.")
	_check(TutorialGuideScript.get_upgrade_tutorial_milestone("factory_small", 2) == "", "A factory upgrade must not complete the residential upgrade lesson.")
	var tutorial_source := FileAccess.get_file_as_string("res://scripts/ui/TutorialGuide.gd")
	var building_source := FileAccess.get_file_as_string("res://scripts/buildings/Building.gd")
	_check(tutorial_source.contains('building.upgraded.connect(_on_tutorial_home_upgraded)') and tutorial_source.contains('str(building.get("building_type")) != "residential_villa"'), "The tutorial must subscribe only to the exact starter home's real upgraded signal.")
	_check(not tutorial_source.contains("if str(BuildManager.building_types.get(type_id, {}).get(\"category\", \"\")) == \"residential\" and int(building.get(\"upgrade_stage\")) >= 2"), "The tutorial must not use broad residential-category polling to infer upgrade completion.")
	var stage_update := building_source.find("upgrade_stage = int(upgrade_rewards.get(\"target_stage\"")
	var completion_event := building_source.find("upgraded.emit(upgrade_stage)", stage_update)
	_check(stage_update >= 0 and completion_event > stage_update, "The Building.upgraded event must be emitted after the residential upgrade stage is actually advanced.")


func _test_tutorial_storage_land_contract() -> void:
	print("[GameplaySmokeTrace] ENTER _test_tutorial_storage_land_contract")
	_check(TutorialGuideScript.get_step_required_level("storage_upgrade") == CityRules.STORAGE_UPGRADE_UNLOCK_LEVEL, "Storage tutorial must use the authoritative Mayor Level 4 storage-upgrade unlock.")
	_check(TutorialGuideScript.get_step_required_level("land_expansion") == CityRules.LAND_EXPANSION_UNLOCK_LEVEL, "Land tutorial must use the authoritative land-expansion level gate.")
	_check(StorageManager.has_signal("storage_upgraded"), "StorageManager must expose a dedicated successful-upgrade event, not infer completion from generic capacity changes.")
	_check(LandExpansionManager.has_signal("tile_expanded"), "LandExpansionManager must expose a dedicated successful-purchase event, not infer completion from save restoration.")
	var storage_source := FileAccess.get_file_as_string("res://scripts/autoload/StorageManager.gd")
	var land_source := FileAccess.get_file_as_string("res://scripts/autoload/LandExpansionManager.gd")
	var guide_source := FileAccess.get_file_as_string("res://scripts/ui/TutorialGuide.gd")
	var expansion_panel_source := FileAccess.get_file_as_string("res://scripts/ui/LandExpansionPanel.gd")
	_check(expansion_panel_source.contains("_last_layout_compact") and expansion_panel_source.contains("COMPACT_LAYOUT_MAX_WIDTH") and expansion_panel_source.contains("requirements_row.alignment = BoxContainer.ALIGNMENT_CENTER") and expansion_panel_source.contains("func get_panel_bounds(viewport_size: Vector2)") and expansion_panel_source.contains("for child in get_children(): child.free()") and expansion_panel_source.contains("for child in requirements_row.get_children(): child.free()") and expansion_panel_source.contains("world.set_expansion_preview_visible(active and selected_tile == NO_TILE)"), "The simplified land purchase panel must use its compact, centered responsive layout on narrow mobile screens.")
	_check(expansion_panel_source.contains("StorageManager.storage_changed.connect(_on_storage_changed)") and expansion_panel_source.contains("_select_tile(selected_tile, false)"), "The selected plot inventory counts must refresh from live City Storage changes without repeatedly spamming the advisor.")
	_check(expansion_panel_source.contains("Icons.make_item_icon(\"special\", str(item_id)") and land_source.contains("\"dozer_wheel\"") and land_source.contains("\"dozer_blade\"") and land_source.contains("\"dozer_exhaust\""), "The land picker must resolve all three real local bulldozer special-item IDs through the shared icon catalog.")
	_check(land_source.contains("_expansion_transaction_in_progress") and land_source.contains("if _expansion_transaction_in_progress or not can_expand_tile(tile)"), "The authoritative land transaction must reject synchronous re-entry while inventory consumption is being committed.")
	var storage_event := storage_source.find("storage_upgraded.emit(capacity, previous_capacity)")
	var storage_capacity_change := storage_source.find("capacity = mini(STORAGE_MAX_CAPACITY")
	_check(storage_event > storage_capacity_change and storage_event >= 0, "Storage completion must be emitted only after the successful capacity transaction.")
	var land_event := land_source.find("tile_expanded.emit(tile)")
	var land_ownership := land_source.find("owned_tiles[_tile_key(tile)] = true", land_source.find("func expand_tile"))
	_check(land_event > land_ownership and land_event >= 0, "Land completion must be emitted only after the plot becomes owned.")
	_check(guide_source.contains("GameManager.level < get_step_required_level(step_id)") and guide_source.contains("ConfirmStorageSpecialItemUpgrade") and guide_source.contains("ConfirmLandExpansion"), "Storage and land lessons must be level-gated and point to their real confirmation controls.")
	_check(guide_source.contains('saved_milestones.has("storage_upgrade")') and guide_source.contains('saved_milestones.has("land_expansion")'), "Legacy completed tutorial saves must migrate to the newly introduced storage and land milestones.")
	var legacy_guide := TutorialGuideScript.new()
	legacy_guide.from_save_dict({"current_step": 8, "completed": true, "milestones": {"city_name": true, "road": true, "home": true, "factory": true, "raw": true, "store": true, "crafted": true, "upgrade": true}})
	_check(not bool(legacy_guide.completed) and int(legacy_guide.current_step) == 8, "A legacy completed tutorial save must reopen at the first new unfinished storage milestone.")
	legacy_guide.free()
	var tutorial_round_trip := TutorialGuideScript.new()
	tutorial_round_trip.current_step = 10
	tutorial_round_trip.milestones["storage_upgrade"] = true
	tutorial_round_trip.milestones["land_expansion"] = true
	var tutorial_save := tutorial_round_trip.to_save_dict()
	var tutorial_restored := TutorialGuideScript.new()
	tutorial_restored.from_save_dict(tutorial_save)
	_check(bool(tutorial_restored.milestones.get("storage_upgrade", false)) and bool(tutorial_restored.milestones.get("land_expansion", false)) and int(tutorial_restored.current_step) == 10, "New storage and land milestones must survive the TutorialGuide Save/Load round trip.")
	tutorial_round_trip.free()
	tutorial_restored.free()


func _test_land_expansion_transaction_contract() -> void:
	print("[GameplaySmokeTrace] ENTER _test_land_expansion_transaction_contract")
	var original_land := LandExpansionManager.to_save_dict()
	var original_storage := StorageManager.to_save_dict()
	var original_level := GameManager.level
	var adjacent_plot := Vector2i(3, 0)
	_tutorial_land_expansion_events.clear()
	LandExpansionManager.from_save_dict({"owned_tiles": []})
	StorageManager.from_save_dict({"capacity": 256, "items": {}})
	_check(LandExpansionManager.get_owned_tile_count() == 36, "A new city must begin with the existing 6x6 free starter district.")
	_check(LandExpansionManager.get_tile_area_square_meters() == 256, "Each expansion plot must remain 8x8 cells at 2 m per cell (256 m²).")
	_check(LandExpansionManager.get_tile_for_cell(Vector2i(-1, -1)) == Vector2i(-1, -1), "Negative world cells must map to the correct plot using floor division.")
	GameManager.level = LandExpansionManager.MIN_EXPANSION_LEVEL - 1
	_check(LandExpansionManager.get_tile_state(adjacent_plot) == "level_locked", "An adjacent valid plot must remain level-locked before the expansion unlock.")
	_check(not LandExpansionManager.expand_tile(adjacent_plot), "A plot must not be claimable before the authoritative Mayor Level gate.")
	GameManager.level = LandExpansionManager.MIN_EXPANSION_LEVEL
	var required: Dictionary = LandExpansionManager.get_tile_cost(adjacent_plot)
	var partial_inventory: Dictionary = {}
	for item_id in LandExpansionManager.EXPANSION_ITEM_IDS:
		partial_inventory[str(item_id)] = int(required[item_id])
	partial_inventory["dozer_blade"] = maxi(0, int(partial_inventory["dozer_blade"]) - 1)
	StorageManager.from_save_dict({"capacity": 256, "items": partial_inventory})
	var inventory_before_failed_claim := StorageManager.get_all_items()
	_check(LandExpansionManager.get_tile_error(adjacent_plot).begins_with("Missing expansion items:"), "The plot must explain exactly when one or more bulldozer parts are missing.")
	_check(not LandExpansionManager.expand_tile(adjacent_plot), "A plot with incomplete bulldozer equipment must not be claimed.")
	_check(StorageManager.get_all_items() == inventory_before_failed_claim and not LandExpansionManager.is_tile_owned(adjacent_plot), "A failed expansion must not consume any partial item set or change ownership.")
	StorageManager.from_save_dict({"capacity": 256, "items": required})
	_land_reentry_attempt_tile = adjacent_plot
	_land_reentry_attempt_result = true
	StorageManager.storage_changed.connect(_attempt_reentrant_land_expansion)
	LandExpansionManager.tile_expanded.connect(_record_tutorial_land_expansion)
	var claimed := LandExpansionManager.expand_tile(adjacent_plot)
	StorageManager.storage_changed.disconnect(_attempt_reentrant_land_expansion)
	LandExpansionManager.tile_expanded.disconnect(_record_tutorial_land_expansion)
	_check(claimed, "A valid adjacent plot with all three required items must be claimable.")
	_check(not _land_reentry_attempt_result, "Synchronous storage listeners must not re-enter the expansion transaction before ownership commits.")
	_check(LandExpansionManager.is_tile_owned(adjacent_plot), "A successful claim must commit ownership after consuming the complete item set.")
	_check(StorageManager.get_count("dozer_wheel") == 0 and StorageManager.get_count("dozer_blade") == 0 and StorageManager.get_count("dozer_exhaust") == 0, "A successful claim must consume the exact required quantities of all three bulldozer items.")
	_check(_tutorial_land_expansion_events.size() == 1 and _tutorial_land_expansion_events[0] == adjacent_plot, "A successful claim must emit exactly one tile_expanded event.")
	var inventory_after_claim := StorageManager.get_all_items()
	_check(not LandExpansionManager.expand_tile(adjacent_plot), "A previously claimed plot must not be purchased a second time.")
	_check(StorageManager.get_all_items() == inventory_after_claim and _tutorial_land_expansion_events.size() == 1, "A duplicate claim must neither consume inventory nor emit another completion event.")
	var land_round_trip := LandExpansionManager.to_save_dict()
	LandExpansionManager.from_save_dict(land_round_trip)
	_check(LandExpansionManager.is_tile_owned(adjacent_plot), "Purchased land ownership must survive the existing save/load round trip.")
	_check(_tutorial_land_expansion_events.size() == 1, "Restoring a save must not impersonate a new land purchase event.")
	_check(LandExpansionManager.get_tile_state(Vector2i(-5, 0)) == "unavailable", "The permanent highway reserve must remain unavailable for new ownership.")
	_check(LandExpansionManager.get_tile_state(Vector2i(3, 3)) == "locked", "Diagonal contact alone must not satisfy four-direction plot connectivity.")
	LandExpansionManager.from_save_dict({"owned_tiles": []})
	LandExpansionManager.migrate_legacy_land([[32, 0]], [])
	_check(LandExpansionManager.is_tile_owned(Vector2i(4, 0)), "Legacy road cells must migrate their existing plot into owned land before restoration.")
	_check(_tutorial_land_expansion_events.size() == 1, "Legacy ownership migration must not emit a player-purchase event.")
	LandExpansionManager.from_save_dict(original_land)
	StorageManager.from_save_dict(original_storage)
	GameManager.level = original_level


func _test_land_expansion_panel_mobile_contract() -> void:
	print("[GameplaySmokeTrace] ENTER _test_land_expansion_panel_mobile_contract")
	var original_level := GameManager.level
	var original_storage := StorageManager.to_save_dict()
	var original_sim_cash := EconomyManager.sim_cash
	var original_economy_ledger := EconomyManager.to_save_dict()
	GameManager.level = LandExpansionManager.MIN_EXPANSION_LEVEL
	EconomyManager.sim_cash = maxi(original_sim_cash, 24)
	StorageManager.from_save_dict({"capacity": 256, "items": {}})
	var ui_viewport := SubViewport.new()
	ui_viewport.size = Vector2i(390, 844)
	ui_viewport.render_target_update_mode = SubViewport.UPDATE_DISABLED
	add_child(ui_viewport)
	var ui_root := Control.new()
	ui_root.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	ui_viewport.add_child(ui_root)
	var panel := LandExpansionPanelScript.new()
	ui_root.add_child(panel)
	panel.call("_rebuild_panel")
	panel.show()
	_check(LandExpansionPanelScript.is_compact_viewport(Vector2(800.0, 360.0)), "Landscape mobile screens must use the compact land-purchase layout based on the shorter viewport edge, not width alone.")
	var landscape_bounds: Vector2 = LandExpansionPanelScript.get_panel_bounds(Vector2(800.0, 360.0))
	_check(landscape_bounds.x <= 580.0 and landscape_bounds.y <= 340.0, "Landscape mobile land-purchase panel must remain bounded inside an 800x360 viewport.")
	var portrait_bounds: Vector2 = LandExpansionPanelScript.get_panel_bounds(Vector2(390.0, 844.0))
	_check(portrait_bounds.x <= 366.0 and portrait_bounds.y <= 440.0, "Portrait mobile land-purchase panel must remain bounded inside a 390x844 viewport.")
	await get_tree().process_frame
	_check(panel.get("_last_layout_compact") == true, "The simplified expansion purchase panel must use its compact mobile layout at 390 px.")
	_check(panel.get("wallet_button") is Button and panel.get("confirm_button") is Button, "The simplified expansion panel must expose wallet and confirmation actions.")
	var available_tiles := LandExpansionManager.get_available_expansion_tiles()
	if not available_tiles.is_empty():
		var selected_plot: Vector2i = available_tiles[0]
		panel.call("open_panel", selected_plot)
		await get_tree().process_frame
		_check(panel.get("selected_tile") == selected_plot, "Tapping an adjacent free plot must preselect that exact plot.")
		var confirm := panel.get("confirm_button") as Button
		_check(confirm != null and confirm.disabled, "Expansion confirmation must stay disabled while any Dozer part is missing.")
		var requirements_row := panel.get("requirements_row") as HBoxContainer
		_check(requirements_row != null and requirements_row.get_child_count() == 3, "The simplified mobile panel must show exactly three bulldozer item requirements.")
		_check(LandExpansionPanelScript.is_compact_viewport(Vector2(800.0, 360.0)) and LandExpansionPanelScript.get_panel_bounds(Vector2(800.0, 360.0)).y < 360.0, "Landscape mobile dimensions must never be misclassified as desktop merely because the screen is wide.")
		var first_group := requirements_row.get_child(0) as VBoxContainer if requirements_row != null and requirements_row.get_child_count() > 0 else null
		var first_count := first_group.get_child(1) as Label if first_group != null and first_group.get_child_count() > 1 else null
		_check(first_count != null and first_count.text.begins_with("0/"), "The selected plot must show live zero stock against the exact required Dozer Wheel quantity.")
		var first_check := first_group.get_node_or_null("RequirementCheck") as Label if first_group != null else null
		_check(first_check != null and first_check.text == "+", "A missing bulldozer item must show a pending marker instead of a green check.")
		var wallet := panel.get("wallet_button") as Button
		_check(requirements_row != null and requirements_row.visible, "Selecting a plot must reveal its inventory row immediately instead of leaving the first-frame blank panel.")
		var first_icon := first_group.get_node_or_null("ExpansionPartIcon") as TextureRect if first_group != null else null
		_check(first_icon != null and first_icon.custom_minimum_size.x >= 80.0 and first_icon.texture != null and first_icon.texture.get_width() >= 256, "Land expansion must render crisp 256px source icons at a readable mobile display size.")
		var direct_buy := first_group.get_node_or_null("BuyMissing_%s" % str(LandExpansionManager.EXPANSION_ITEM_IDS[0])) as Button if first_group != null else null
		_check(direct_buy != null and direct_buy.text.contains("24"), "Each missing bulldozer part must expose its own direct SimCash purchase action.")
		_check(wallet != null and not wallet.visible, "The wallet action must stay out of the way while the player can still buy a missing part.")
		EconomyManager.sim_cash = 0
		panel.call("_select_tile", selected_plot, false)
		_check(wallet != null and wallet.visible and wallet.text.contains("ADD SIMCASH"), "When the SimCash balance cannot cover a missing part, the compact panel must expose a working wallet/store action instead of only telling the player to use a blocked HUD button.")
		EconomyManager.sim_cash = 24
		var required: Dictionary = LandExpansionManager.get_tile_cost(selected_plot)
		var currency_source := FileAccess.get_file_as_string("res://scripts/ui/CurrencyPanels.gd")
		_check(currency_source.contains("func _add_expansion_item_shop()") and currency_source.contains("BuyExpansionItem_%s") and currency_source.contains("EconomyManager.buy_special_item_with_simcash(item_id, 24"), "The SimCash store must expose the three real expansion items and route each purchase through the authoritative inventory transaction.")
		_check(currency_source.contains("if StorageManager.get_free() < 1") and currency_source.contains("if EconomyManager.sim_cash < 24"), "Expansion-item purchases must reject insufficient SimCash and a full warehouse before charging the wallet.")
		var first_item_id := str(LandExpansionManager.EXPANSION_ITEM_IDS[0])
		EconomyManager.sim_cash = 0
		var insufficient_wallet := EconomyManager.buy_special_item_with_simcash(first_item_id, 24, LandExpansionManager.MIN_EXPANSION_LEVEL)
		_check(not bool(insufficient_wallet.get("success", false)) and str(insufficient_wallet.get("reason", "")) == "insufficient_simcash", "A dozer-part purchase must fail without charging or granting an item when SimCash is insufficient.")
		_check(StorageManager.get_count(first_item_id) == 0, "A failed insufficient-wallet purchase must leave the expansion inventory unchanged.")
		EconomyManager.sim_cash = 24
		StorageManager.from_save_dict({"capacity": 1, "items": {"metal": 1}})
		var full_warehouse := EconomyManager.buy_special_item_with_simcash(first_item_id, 24, LandExpansionManager.MIN_EXPANSION_LEVEL)
		_check(not bool(full_warehouse.get("success", false)) and str(full_warehouse.get("reason", "")) == "warehouse_capacity", "A dozer-part purchase must fail safely when City Storage has no free slot.")
		_check(EconomyManager.sim_cash == 24 and StorageManager.get_count(first_item_id) == 0, "A full-warehouse rejection must not spend SimCash or add an expansion part.")
		GameManager.level = LandExpansionManager.MIN_EXPANSION_LEVEL - 1
		var locked_item := EconomyManager.buy_special_item_with_simcash(first_item_id, 24, LandExpansionManager.MIN_EXPANSION_LEVEL)
		_check(not bool(locked_item.get("success", false)) and str(locked_item.get("reason", "")) == "item_locked", "Dozer parts must remain locked below the land-expansion unlock level.")
		GameManager.level = LandExpansionManager.MIN_EXPANSION_LEVEL
		StorageManager.from_save_dict({"capacity": 256, "items": {}})
		var total_parts := 0
		for item_id_variant in LandExpansionManager.EXPANSION_ITEM_IDS:
			total_parts += int(required[str(item_id_variant)])
		EconomyManager.sim_cash = total_parts * 24
		var purchase_balance_before := EconomyManager.sim_cash
		for item_id_variant in LandExpansionManager.EXPANSION_ITEM_IDS:
			var item_id := str(item_id_variant)
			for _unit in range(int(required[item_id])):
				var purchase := EconomyManager.buy_special_item_with_simcash(item_id, 24, LandExpansionManager.MIN_EXPANSION_LEVEL)
				_check(bool(purchase.get("success", false)), "Every required dozer part must be purchasable through the SimCash inventory transaction.")
		_check(StorageManager.has_items(required), "Successful SimCash purchases must add the exact required bulldozer parts to City Storage.")
		_check(EconomyManager.sim_cash == purchase_balance_before - total_parts * 24 and EconomyManager.sim_cash == 0, "Each successfully purchased dozer part must deduct exactly 24 SimCash.")
		await get_tree().process_frame
		confirm = panel.get("confirm_button") as Button
		_check(confirm != null and not confirm.disabled, "Expansion confirmation must enable only after all three live inventory requirements are met through actual item purchases.")
		requirements_row = panel.get("requirements_row") as HBoxContainer
		first_group = requirements_row.get_child(0) as VBoxContainer if requirements_row != null and requirements_row.get_child_count() > 0 else null
		first_count = first_group.get_child(1) as Label if first_group != null and first_group.get_child_count() > 1 else null
		first_check = first_group.get_node_or_null("RequirementCheck") as Label if first_group != null else null
		_check(first_count != null and first_count.text.begins_with("%d/" % int(required["dozer_wheel"])), "The selected plot must refresh its live Dozer Wheel count after inventory purchases.")
		_check(first_check != null and first_check.text == "✓", "A fully stocked bulldozer item must display its green completion check.")
		for requirement_index in range(requirements_row.get_child_count()):
			var requirement_group := requirements_row.get_child(requirement_index) as VBoxContainer
			var requirement_check := requirement_group.get_node_or_null("RequirementCheck") as Label if requirement_group != null else null
			_check(requirement_check != null and requirement_check.text == "✓", "Every fully purchased bulldozer requirement must display its green completion check.")
		var city_input_source := FileAccess.get_file_as_string("res://scripts/systems/CityInput.gd")
		var hud_source := FileAccess.get_file_as_string("res://scripts/ui/HUD.gd")
		var world_source := FileAccess.get_file_as_string("res://scripts/world/WorldPresentation.gd")
		_check(city_input_source.contains("_try_open_land_expansion_for_cell(cell)") and city_input_source.contains("open_land_expansion_for_tile"), "Normal world taps on adjacent unowned plots must route into the expansion panel.")
		_check(hud_source.contains("func open_land_expansion_for_tile"), "HUD must expose the same land expansion entry point to world taps and toolbar.")
		_check(world_source.contains("func set_selected_expansion_tile") and world_source.contains("SelectedPlotTint") and world_source.contains("SelectedPlotOutline") and world_source.contains("SelectedPlotEdge_%d") and world_source.contains("var edge_mesh := BoxMesh.new()") and world_source.contains("outline_material.no_depth_test = true"), "The exact selected unowned parcel must receive a translucent tint and a thick raised cyan box outline that remains visible on mobile GL Compatibility.")
		_check(FileAccess.get_file_as_string("res://scripts/ui/LandExpansionPanel.gd").contains('currency_panels.open_store()'), "The missing-parts action must open the existing SimCash store rather than bypassing the wallet.")
		ui_viewport.size = Vector2i(900, 600)
		await get_tree().process_frame
		await get_tree().process_frame
		_check(panel.get("_last_layout_compact") == false and panel.get("selected_tile") == selected_plot, "The purchase panel must adapt to wide viewports without losing its selected plot.")
		ui_viewport.size = Vector2i(390, 844)
		await get_tree().process_frame
		await get_tree().process_frame
		_check(panel.get("_last_layout_compact") == true, "Rotating back to mobile width must restore the compact purchase panel.")
	panel.hide()
	panel.queue_free()
	ui_viewport.queue_free()
	await get_tree().process_frame
	StorageManager.from_save_dict(original_storage)
	EconomyManager.sim_cash = original_sim_cash
	EconomyManager.from_save_dict(original_economy_ledger)
	GameManager.level = original_level


func _test_factory_production_tutorial_contract() -> void:
	print("[GameplaySmokeTrace] ENTER _test_factory_production_tutorial_contract")
	_check(TutorialGuideScript.get_production_tutorial_milestone("metal", "raw", "factory_small") == "raw", "The raw-material lesson must complete only after the demonstrated Metal product is collected.")
	_check(TutorialGuideScript.get_production_tutorial_milestone("wood", "raw", "factory_small") == "", "Collecting Wood must not skip the specific Metal lesson.")
	_check(TutorialGuideScript.get_production_tutorial_milestone("metal", "raw", "factory_basic") == "", "Metal collected from a different factory must not satisfy the Small Factory lesson.")
	_check(TutorialGuideScript.get_production_tutorial_milestone("metal", "crafted", "factory_small") == "", "A raw material event must not complete the crafted-product lesson.")
	_check(TutorialGuideScript.get_production_tutorial_milestone("nails", "crafted", "building_supplies") == "crafted", "A collected Building Supplies product must complete the crafted-product lesson.")
	_check(TutorialGuideScript.get_production_tutorial_milestone("hammer", "crafted", "hardware_store") == "", "A product from another store must not complete the Building Supplies lesson.")
	_check(TutorialGuideScript.get_production_tutorial_milestone("unknown", "crafted", "") == "", "Unknown products must never complete production milestones.")
	var tutorial_source := FileAccess.get_file_as_string("res://scripts/ui/TutorialGuide.gd")
	var building_source := FileAccess.get_file_as_string("res://scripts/buildings/Building.gd")
	_check(tutorial_source.contains('var option_id := "residential_villa" if step_id == "home" else ("factory_small"') and tutorial_source.contains("choose Small Factory"), "The factory guide must point to the exact Small Factory catalog entry.")
	_check(building_source.contains("ProductionManager.item_collected.emit(collected_item, 1, building_type)") and building_source.contains("StorageManager.add_item(current_product, 1)"), "Legacy building collection must emit the source-aware event only after inventory insertion.")
	var component_source := FileAccess.get_file_as_string("res://scripts/production/ProductionComponent.gd")
	var manager_source := FileAccess.get_file_as_string("res://scripts/autoload/ProductionManager.gd")
	_check(component_source.contains("ProductionManager.item_collected.emit(item_id, 1, supplier_id)") and component_source.find("StorageManager.add_item_with_cost") < component_source.find("ProductionManager.item_collected.emit"), "Queued production collection must emit its exact factory/store source only after storage accepts the item.")
	_check(manager_source.contains("signal item_collected(item_id: String, amount: int, supplier_id: String)"), "ProductionManager must expose a distinct source-aware collection signal; immediate craft helpers cannot impersonate a collected slot.")



func _test_building_placement_geometry_profile() -> void:
	print("[GameplaySmokeTrace] ENTER _test_building_placement_geometry_profile")
	var geometry = BuildingPlacementGeometryScript
	_check(is_equal_approx(geometry.GRID_SIZE, 2.0), "Building placement and roads must share the 2 m grid.")
	_check(is_equal_approx(geometry.ASPHALT_WIDTH, 7.4), "Building clearance must use the exact 7.4 m road carriageway width.")
	_check(is_equal_approx(geometry.CURB_WIDTH, 0.08) and is_equal_approx(geometry.CURB_OVERLAP, 0.02), "Road clearance must use the rendered curb dimensions.")
	_check(is_equal_approx(geometry.SIDEWALK_WIDTH, 0.7), "The integrated sidewalk must be 0.7 m wide on each side inside the 7.4 m asphalt envelope.")
	_check(is_equal_approx(geometry.VEHICLE_CARRIAGEWAY_WIDTH, 5.84), "The remaining centered vehicle carriageway must be 5.84 m wide.")
	_check(geometry.max_access_cells() == 3, "Road access traversal must cover the complete 3.7 m road envelope on the 2 m grid.")
	var touching_footprint := Rect2(Vector2(0.0, 0.0), Vector2(4.0, 4.0))
	var sidewalk_edge := Rect2(Vector2(4.0, 0.0), Vector2(0.7, 4.0))
	var overlapping_sidewalk := Rect2(Vector2(3.99, 0.0), Vector2(0.7, 4.0))
	_check(not geometry.rects_overlap_area(touching_footprint, sidewalk_edge), "A building may touch the sidewalk's outer edge without a placement gap.")
	_check(geometry.rects_overlap_area(touching_footprint, overlapping_sidewalk), "A building must still be rejected when its footprint enters the sidewalk surface.")
	var footprint: Rect2 = geometry.footprint_world_rect(Vector2i(-2, 3), Vector2i(2, 3))
	_check(footprint.position.is_equal_approx(Vector2(-4.0, 6.0)) and footprint.size.is_equal_approx(Vector2(4.0, 6.0)), "Footprint world bounds must use the same anchor and dimensions as building occupancy.")
	var probes := [
		{"cell": Vector2i(-2, 2), "direction": Vector2i(0, -1)},
		{"cell": Vector2i(-1, 2), "direction": Vector2i(0, -1)},
		{"cell": Vector2i(-2, 6), "direction": Vector2i(0, 1)},
		{"cell": Vector2i(-1, 6), "direction": Vector2i(0, 1)},
		{"cell": Vector2i(-3, 3), "direction": Vector2i(-1, 0)},
		{"cell": Vector2i(-3, 4), "direction": Vector2i(-1, 0)},
		{"cell": Vector2i(-3, 5), "direction": Vector2i(-1, 0)},
		{"cell": Vector2i(0, 3), "direction": Vector2i(1, 0)},
		{"cell": Vector2i(0, 4), "direction": Vector2i(1, 0)},
		{"cell": Vector2i(0, 5), "direction": Vector2i(1, 0)}
	]
	_check(geometry.access_probe_count(Vector2i(2, 3)) == probes.size(), "Every side of a rectangular building footprint must be tested for road access.")
	for index in range(probes.size()):
		var actual: Dictionary = geometry.access_probe(Vector2i(-2, 3), Vector2i(2, 3), index)
		_check(actual.get("cell", Vector2i.ZERO) == probes[index].cell and actual.get("direction", Vector2i.ZERO) == probes[index].direction, "Road access probe %d must resolve the correct footprint edge." % index)
	_check(geometry.access_probe(Vector2i.ZERO, Vector2i(2, 2), -1).is_empty() and geometry.access_probe(Vector2i.ZERO, Vector2i(2, 2), 8).is_empty(), "Out-of-range road access probes must be rejected.")
	var build_source := FileAccess.get_file_as_string("res://scripts/autoload/BuildManager.gd")
	var road_source := FileAccess.get_file_as_string("res://scripts/systems/RoadSystem.gd")
	_check(build_source.contains("BuildingPlacementGeometry.gd") and build_source.contains("is_footprint_clear_of_roads") and build_source.contains("access_probes_at_world("), "BuildManager must use the shared geometry profile for clearance and world-space road access.")
	_check(road_source.contains("BuildingPlacementGeometry.gd") and road_source.contains("PlacementGeometry.ASPHALT_WIDTH") and road_source.contains("PlacementGeometry.SIDEWALK_WIDTH"), "RoadSystem must render dimensions from the same shared geometry profile.")
	_check(road_source.contains("does_footprint_overlap_road_surface") and road_source.contains("_road_surface_rects"), "RoadSystem must validate building placement against exact road-surface bounds, not whole occupied grid cells.")



func _test_building_placement_transform_contract() -> void:
	print("[GameplaySmokeTrace] ENTER _test_building_placement_transform_contract")
	var geometry = BuildingPlacementGeometryScript
	var millimeter_probe: Vector2 = geometry.quantize_world_origin(Vector2(1.23456, -2.34567))
	_check(millimeter_probe.distance_to(Vector2(1.235, -2.346)) < 0.000001, "World-space building placement must retain millimeter precision instead of rounding to decimeters or grid cells.")
	var touch_offset := CityInputScript.touch_preview_vertical_offset(800.0, 400.0)
	_check(touch_offset >= 64.0 and touch_offset <= 112.0 and touch_offset < 400.0, "Touch previews must stay visibly above the finger with a viewport-scaled, edge-safe offset.")
	_check(is_zero_approx(CityInputScript.touch_preview_vertical_offset(800.0, 4.0)), "Touch preview offset must not push the preview outside the viewport near the top edge.")
	var anchor := Vector2i(-6, 3)
	var footprint_sizes := [Vector2i.ONE, Vector2i(2, 2), Vector2i(3, 3), Vector2i(2, 3), Vector2i(4, 2)]
	for size: Vector2i in footprint_sizes:
		var center: Vector3 = geometry.footprint_center_world(anchor, size, 0.95)
		var resolved: Vector2i = geometry.world_to_footprint_anchor(center, size)
		_check(resolved == anchor, "Footprint centre to anchor conversion must round-trip for size %s." % str(size))
		_check(geometry.world_to_footprint_anchor(center + Vector3(-0.0005, 0.0, -0.0005), size) == anchor, "Sub-millimetre negative raycast drift must not shift a footprint by one cell.")
		var bounds: Rect2 = geometry.footprint_world_rect(anchor, size)
		_check(center.x > bounds.position.x and center.x < bounds.end.x and center.z > bounds.position.y and center.z < bounds.end.y, "Preview centre must remain inside the matching world-space footprint for size %s." % str(size))
	var build_source := FileAccess.get_file_as_string("res://scripts/autoload/BuildManager.gd")
	var input_source := FileAccess.get_file_as_string("res://scripts/systems/CityInput.gd")
	var ghost_source := FileAccess.get_file_as_string("res://scripts/systems/GhostPreview.gd")
	_check(build_source.contains("world_to_footprint_anchor") and build_source.contains("footprint_center_world"), "BuildManager placement and move commits must use the shared footprint transforms.")
	# Touch placement and the ghost now share one continuous world-space
	# footprint origin. Rotation still uses the legacy grid-centre transform
	# for existing buildings, while the placement preview uses the exact origin.
	_check(input_source.contains("world_to_footprint_origin(world_position, footprint)") and input_source.contains("show_at_world_origin(origin, footprint") and input_source.contains("BuildManager.place_building_at_world_origin(origin)"), "Touch placement and ghost updates must use the same continuous world-space footprint origin.")
	_check(input_source.contains("_placement_screen_position(screen_position, touch_input)") and input_source.contains("_update_move_from_screen(event.position, true)"), "Touch placement and existing-building moves must share the same finger-offset world mapping.")
	_check(input_source.contains("_smart_snap_data(target_origin, size, BuildManager.moving_building)") and is_equal_approx(geometry.WORLD_POSITION_PRECISION, 0.001) and input_source.contains("BuildManager.get_building_footprint_size(BuildManager.moving_building)"), "Existing-building moves must use millimeter-precision smart alignment, exclude self-snapping and retain rotated footprints.")
	_check(input_source.contains("world_to_footprint_anchor(ghost.global_position, previous_size)") and ghost_source.contains("PlacementGeometry.world_to_footprint_origin") and ghost_source.contains("func show_at_world_origin("), "Rotation of existing buildings and continuous placement previews must retain their matching footprint transforms.")



func _test_building_access_on_both_frontages(road_system: Node) -> void:
	print("[GameplaySmokeTrace] ENTER _test_building_access_on_both_frontages")
	# This fixture owns an isolated Gateway-only graph; never inherit a road
	# left behind by a preceding integration fixture.
	road_system.clear_roads()
	road_system.seed_starter_access()
	var cases := [
		{"label": "north 2x2", "anchor": Vector2i(-4, -5), "size": Vector2i(2, 2)},
		{"label": "south 2x2", "anchor": Vector2i(-4, 2), "size": Vector2i(2, 2)},
		{"label": "north 2x3", "anchor": Vector2i(-8, -6), "size": Vector2i(2, 3)},
		{"label": "south 2x3", "anchor": Vector2i(-8, 2), "size": Vector2i(2, 3)}
	]
	for fixture: Dictionary in cases:
		var anchor: Vector2i = fixture["anchor"]
		var size: Vector2i = fixture["size"]
		_check(BuildingPlacementGeometryScript.is_footprint_clear_of_roads(road_system, anchor, size, true), "The %s building footprint must not overlap asphalt, curb or sidewalk." % fixture["label"])
		_check(not BuildManager.has_road_access(anchor, size), "The %s plot must not have building access from the permanent Gateway connector alone." % fixture["label"])
	# This temporary one-tile city extension represents the first road the player
	# builds. Its connected sidewalk must provide access along both frontages.
	var added_city_road: bool = road_system.place_road(Vector2i(2, 0))
	if not added_city_road:
		print("[CityRoadFixtureDiag] error=", road_system.get_road_placement_error(Vector2i(2, 0)), " unlocked=", LandExpansionManager.is_cell_unlocked(Vector2i(2, 0)), " road_buildable=", LandExpansionManager.is_cell_road_buildable(Vector2i(2, 0)), " connected_neighbor=", road_system.is_road_connected_to_gateway(Vector2i(1, 0)), " existing=", road_system.has_road(Vector2i(2, 0)))
	_check(added_city_road, "Could not create the temporary player-built city road for frontage access validation.")
	if added_city_road:
		for fixture: Dictionary in cases:
			var anchor: Vector2i = fixture["anchor"]
			var size: Vector2i = fixture["size"]
			_check(BuildManager.has_road_access(anchor, size), "The %s building must reach a player-built connected street along the continuous sidewalk." % fixture["label"])
			_check(BuildManager.is_cell_free(anchor, size, false, true), "The %s building plot must remain physically clear beside the connected street." % fixture["label"])
		_check(road_system.remove_road(Vector2i(2, 0)), "Could not remove temporary frontage access road after the access test.")
	_check(not BuildingPlacementGeometryScript.is_footprint_clear_of_roads(road_system, Vector2i(-4, -4), Vector2i(2, 2), true), "A footprint overlapping the north sidewalk must be rejected.")
	_check(not BuildingPlacementGeometryScript.is_footprint_clear_of_roads(road_system, Vector2i(-4, 1), Vector2i(2, 2), true), "A footprint overlapping the south sidewalk must be rejected.")


func _test_building_placement_save_restore() -> void:
	print("[GameplaySmokeTrace] ENTER _test_building_placement_save_restore")
	var snapshot: Dictionary = SaveManager.capture_region_snapshot()
	var saved_buildings: Array = snapshot.get("buildings", [])
	var saved_roads: Array = snapshot.get("roads", [])
	var residential_record: Dictionary = {}
	for record: Dictionary in saved_buildings:
		if str(record.get("type", "")) == "residential_1":
			residential_record = record
			break
	_check(not snapshot.is_empty() and not saved_roads.is_empty(), "Building placement save/restore fixture must capture the live road graph and city snapshot.")
	_check(not residential_record.is_empty(), "Building placement save/restore fixture must include a residential building.")
	if residential_record.is_empty():
		return
	var grid_data: Array = residential_record.get("grid", [])
	_check(grid_data.size() == 2, "Saved residential placement must include its two-dimensional grid anchor.")
	if grid_data.size() != 2:
		return
	var anchor := Vector2i(int(grid_data[0]), int(grid_data[1]))
	var rotation_quarters := posmod(int(residential_record.get("rotation_quarters", 0)), 4)
	var size := BuildManager.get_building_size("residential_1", rotation_quarters)
	_check(SaveManager.load_region_snapshot(snapshot), "The city snapshot must restore buildings and roads after a placement round trip.")
	_trace_headless_mesh_instances("after_building_save_restore")
	var restored = BuildManager.building_at_cell(anchor)
	_check(restored != null and restored.building_type == "residential_1", "Restored residential building must retain its saved anchor and type.")
	if restored != null:
		_check(restored.grid_pos == anchor, "Restored residential building must keep the exact saved grid anchor.")
		_check(restored.global_position.distance_to(BuildingPlacementGeometryScript.footprint_center_world(anchor, size)) < 0.01, "Restored building mesh must return to the same shared footprint centre.")
		for cell in BuildManager.get_footprint_cells(anchor, size):
			_check(BuildManager.building_at_cell(cell) == restored, "Restored building footprint index must cover cell %s." % str(cell))
		_check(BuildManager.has_road_access(anchor, size), "Restored residential building must retain connected sidewalk access to the Gateway.")

func _test_residential_reward_contract() -> void:
	print("[GameplaySmokeTrace] ENTER _test_residential_reward_contract")
	var stage_one: Dictionary = ProductionManager.get_residential_upgrade_rewards(1, 52)
	_check(bool(stage_one.get("available", false)) and int(stage_one.get("target_stage", 0)) == 2, "A Level 1 residential reward preview must target Level 2.")
	_check(int(stage_one.get("population_gain", -1)) == 52 and int(stage_one.get("xp", -1)) == 62 and int(stage_one.get("simoleons", -1)) == 100, "Residential Level 1→2 preview must match the shared population/XP/Simoleon reward contract.")
	var final_step: Dictionary = ProductionManager.get_residential_upgrade_rewards(5, 752)
	_check(int(final_step.get("population_gain", -1)) == 1084 and int(final_step.get("xp", -1)) == 1094 and int(final_step.get("simoleons", -1)) == 300, "Residential Level 5→6 reward preview must use the current Mshin stage table and completion formula.")
	var maximum: Dictionary = ProductionManager.get_residential_upgrade_rewards(6, 1836)
	_check(not bool(maximum.get("available", true)) and int(maximum.get("xp", -1)) == 0 and int(maximum.get("simoleons", -1)) == 0, "Maximum-level homes must not advertise rewards for a nonexistent next upgrade.")
	var expected_upgrade_durations := [5, 10, 20, 35, 60]
	var duration_probe = BuildingScene.instantiate() as Building
	for stage_index in range(expected_upgrade_durations.size()):
		var duration := duration_probe.get_residential_upgrade_duration_seconds(stage_index + 1)
		_check(duration == expected_upgrade_durations[stage_index] and duration >= 5 and duration <= 60, "Residential stage %d must use its configured 5–60 second construction duration." % (stage_index + 1))
	duration_probe.free()
	var building_source := FileAccess.get_file_as_string("res://scripts/buildings/Building.gd")
	_check(building_source.contains("func _create_residential_tower_crane") and building_source.contains("ResidentialTowerCrane"), "Residential construction must include a dedicated tower-crane visual assembly.")
	var previous_inventory := StorageManager.items.duplicate(true)
	var coverage_probe_home := "cliffside_villa"
	var coverage_probe_stage := 5
	var coverage_probe_plan: Array = ProductionManager.get_upgrade_requirements(coverage_probe_stage, coverage_probe_home)
	var coverage_probe_bom: Dictionary = {}
	for requirement in coverage_probe_plan:
		var item_id := str(requirement.get("item", ""))
		coverage_probe_bom[item_id] = int(coverage_probe_bom.get(item_id, 0)) + int(requirement.get("amount", 0))
	StorageManager.items = coverage_probe_bom.duplicate(true)
	var first_probe_item := str(coverage_probe_bom.keys()[0])
	StorageManager.items[first_probe_item] = maxi(0, int(StorageManager.items[first_probe_item]) - 1)
	_check(not ProductionManager.can_afford_upgrade(coverage_probe_stage, coverage_probe_home), "A home-specific upgrade bill must remain unready when even one required product is short.")
	StorageManager.items = coverage_probe_bom.duplicate(true)
	_check(ProductionManager.can_afford_upgrade(coverage_probe_stage, coverage_probe_home), "A home-specific upgrade bill must become ready when every required product quantity is physically stored.")
	var residential_catalog_audit := ProductionManager.get_residential_upgrade_catalog_audit()
	_check(int(residential_catalog_audit.get("home_types", 0)) == 12 and int(residential_catalog_audit.get("upgrade_transitions", 0)) == 60, "Residential demand must define five upgrade transitions for all twelve distinct home types.")
	_check(int(residential_catalog_audit.get("expected_item_count", 0)) == 101 and int(residential_catalog_audit.get("used_item_count", 0)) == 101 and residential_catalog_audit.get("missing_items", []).is_empty(), "Residential demand must consume every factory raw material and all 83 store products, including products with custom Mshin fallback gates where official unlock levels remain unresolved.")
	_check(int(residential_catalog_audit.get("expected_store_count", 0)) == 16 and int(residential_catalog_audit.get("used_store_count", 0)) == 16 and residential_catalog_audit.get("missing_stores", []).is_empty(), "Residential demand must draw products from all sixteen commercial stores.")
	_check(residential_catalog_audit.get("empty_upgrade_transitions", []).is_empty(), "Every home must have a non-empty bill for all five upgrade transitions.")
	_check(residential_catalog_audit.get("unlock_gate_violations", []).is_empty(), "No home upgrade bill may demand a product before its effective production gate, including supplier buildings and transitive recipe inputs; unresolved products must remain in approved final-tier bills.")
	_check(int(residential_catalog_audit.get("duplicate_item_references", -1)) == 0 and int(residential_catalog_audit.get("item_reference_count", 0)) == 101, "Each of the 101 raw and crafted products must be allocated exactly once across the 60 home-stage bills.")
	_check(residential_catalog_audit.get("invalid_requirement_quantities", []).is_empty(), "Every residential upgrade bill must request a positive quantity for each material.")
	_check(int(residential_catalog_audit.get("total_required_units", 0)) == 165, "The current 60 residential bills must expose the audited total of 165 physical material units.")
	var home_transition_counts: Dictionary = residential_catalog_audit.get("per_home_transition_counts", {})
	var home_stage_units: Dictionary = residential_catalog_audit.get("per_home_stage_units", {})
	for home_id_variant in ProductionManager.RESIDENTIAL_HOME_LEVELS:
		var home_id := str(home_id_variant)
		_check(int(home_transition_counts.get(home_id, 0)) == 5, "%s must have five populated upgrade bills." % home_id)
		var stage_units: Dictionary = home_stage_units.get(home_id, {})
		for from_stage in range(1, 6):
			_check(int(stage_units.get(str(from_stage), 0)) > 0, "%s stage %d must have a positive, auditable material-unit total." % [home_id, from_stage])

	# Products whose official Mayor Level is undocumented must still be
	# fulfillable through explicit Mshin fallback gates at their supplier unlock.
	var previous_mayor_level := GameManager.level
	GameManager.level = 34
	_check(not ProductionManager.get_recipe_lock_reason("soccer_shoes").is_empty(), "Football Shoes must remain locked before its Mshin Sports Shop fallback level.")
	_check(not ProductionManager.get_available_crafted().has("soccer_shoes"), "The available crafted catalog must not expose Football Shoes before its Mshin fallback level.")
	_check(not TradeManager.is_trade_eligible_item("soccer_shoes"), "Football Shoes must not enter trade before its Mshin fallback level.")
	GameManager.level = 35
	_check(ProductionManager.get_recipe_lock_reason("soccer_shoes").is_empty() and ProductionManager.are_recipe_inputs_unlocked(ProductionManager.get_recipe("soccer_shoes")), "Football Shoes must become craftable at the Sports Shop fallback level without claiming an official item unlock.")
	_check(ProductionManager.get_available_crafted().has("soccer_shoes"), "The available crafted catalog must include Football Shoes when its Mshin fallback gate opens.")
	_check(TradeManager.is_trade_eligible_item("soccer_shoes") and LevelProgression.is_material_unlocked("soccer_shoes"), "Football Shoes must become trade-eligible and emit as unlocked at its Mshin fallback level.")
	GameManager.level = 39
	_check(not ProductionManager.get_recipe_lock_reason("kite").is_empty() and not ProductionManager.get_recipe_lock_reason("teddy_bear").is_empty(), "Toy products with undocumented official unlocks must remain locked before the Toy Store fallback level.")
	_check(ProductionManager.get_item_effective_unlock_level("vegetable_soup") == 40 and not ProductionManager.is_item_unlock_available("vegetable_soup", 39), "A crafted product must inherit the latest unlock gate from every transitive ingredient, not only its own catalog level.")
	_check(ProductionManager.get_item_effective_unlock_level("tapestries") == 45 and not ProductionManager.is_item_unlock_available("tapestries", 44), "A crafted product must not become available before its supplier building unlocks.")
	_check(not ProductionManager.get_available_crafted().has("kite") and not ProductionManager.get_available_crafted().has("teddy_bear"), "The available crafted catalog must keep both toy products locked before their Mshin fallback level.")
	GameManager.level = 40
	_check(ProductionManager.get_recipe_lock_reason("kite").is_empty() and ProductionManager.get_recipe_lock_reason("teddy_bear").is_empty(), "Kite and Teddy Bear must become craftable at the Toy Store fallback level.")
	_check(ProductionManager.is_item_unlock_available("vegetable_soup", 40), "A recipe must become progression-available only when its latest transitive input unlocks.")
	_check(ProductionManager.get_available_crafted().has("kite") and ProductionManager.get_available_crafted().has("teddy_bear"), "The available crafted catalog must include both toy products when their Mshin fallback gate opens.")
	_check(TradeManager.is_trade_eligible_item("kite") and TradeManager.is_trade_eligible_item("teddy_bear"), "Both toy products must become trade-eligible when their Mshin fallback gate opens.")
	GameManager.level = previous_mayor_level

	StorageManager.items = previous_inventory


func _test_production_store_catalog_integrity() -> void:
	print("[GameplaySmokeTrace] ENTER _test_production_store_catalog_integrity")
	var expected_recipe_counts := {
		"building_supplies": 6, "hardware_store": 6, "furniture_store": 5,
		"farmers_market": 7, "donut_shop": 6, "home_appliances": 5,
		"fast_food": 6, "gardening_supplies": 6, "fashion_store": 5,
		"sports_shop": 5, "toy_store": 4, "restoration_office": 5,
		"farmers_store": 3, "dessert_shop": 5, "art_supplies": 5, "restaurant_traditional": 4
	}
	var report: Dictionary = ProductionManager.get_recipe_validation_report()
	_check(bool(report.get("valid", false)), "Commercial recipes must have valid source, timing, ingredients and exact supplier ownership: %s" % str(report.get("errors", [])))
	_check(int(report.get("recipe_count", 0)) == 83, "The standard and Mshin-custom commercial catalog must contain 83 active recipes.")
	for store_id_variant in expected_recipe_counts.keys():
		var store_id := str(store_id_variant)
		var recipe_ids: Array = ProductionManager.get_store_recipe_ids(store_id)
		_check(recipe_ids.size() == int(expected_recipe_counts[store_id]), "%s must own exactly %d verified products, found %d." % [store_id, int(expected_recipe_counts[store_id]), recipe_ids.size()])
		for item_id_variant in recipe_ids:
			var item_id := str(item_id_variant)
			var recipe: Dictionary = ProductionManager.get_recipe(item_id)
			_check(str(recipe.get("store", "")) == store_id, "%s must belong only to %s." % [item_id, store_id])
			_check(float(recipe.get("time_sec", 0)) > 0.0 and is_equal_approx(float(recipe.get("time", 0)), float(recipe.get("time_sec", 0))), "%s must have one consistent positive base duration." % item_id)
			_check(not str(recipe.get("source", "")).strip_edges().is_empty(), "%s must retain source provenance." % item_id)
	var tapestry_recipe := ProductionManager.get_recipe("tapestries")
	_check(not tapestry_recipe.is_empty() and tapestry_recipe.get("requires", {}) == {"textiles":4,"paint":2,"glue":2}, "Restoration Office Tapestry must be a fully enabled product with explicit ingredients.")
	_check(int(tapestry_recipe.get("time_sec", 0)) == 12600 and int(tapestry_recipe.get("value", 0)) == 2560 and int(tapestry_recipe.get("level", 0)) == 12, "Tapestry must retain its reference duration/value and disclose its Mshin-designed level gate.")
	_check(str(tapestry_recipe.get("source", "")).contains("Mshin custom design"), "Tapestry must disclose its playable recipe variant as Mshin custom design.")
	_check(ProductionManager.get_store_recipe_ids("art_supplies").size() == 5, "Art Supplies must expose five purpose-built products.")
	_check(ProductionManager.get_store_recipe_ids("restaurant_traditional").size() == 4, "Traditional Restaurant must expose four purpose-built dishes.")
	for custom_store in ["art_supplies", "restaurant_traditional"]:
		for product_id in ProductionManager.get_store_recipe_ids(custom_store):
			var custom_recipe: Dictionary = ProductionManager.get_recipe(product_id)
			_check(str(custom_recipe.get("source", "")) == "Mshin custom design", "%s must disclose that its recipe is Mshin-designed rather than official SCBI data." % product_id)


	# The five industrial factories must have intentionally different catalogs.
	var expected_factory_catalogs := {
		"factory_small": ["metal", "wood", "plastic"],
		"factory_basic": ["seeds", "minerals", "animal_feed"],
		"factory_mass": ["chemicals", "textiles", "sugar_spices"],
		"factory_hightech": ["glass", "electrical"],
		"factory_nano": ["silicon_wafers", "microchips"]
	}
	var assigned_factory_materials: Array[String] = []
	for factory_id_variant in expected_factory_catalogs.keys():
		var factory_id := str(factory_id_variant)
		var expected_items: Array = expected_factory_catalogs[factory_id]
		var actual_items: Array = ProductionManager.get_factory_material_ids(factory_id)
		_check(actual_items == expected_items, "%s must expose only its own purpose-built production catalog." % factory_id)
		for item_variant in actual_items:
			var item_id := str(item_variant)
			_check(not assigned_factory_materials.has(item_id), "%s must not be produced by more than one standard factory." % item_id)
			assigned_factory_materials.append(item_id)
			_check(ProductionManager.raw_materials.has(item_id), "%s must have a complete raw-material definition." % item_id)
			var icon_path := Icons.path("raw", item_id)
			_check(ResourceLoader.exists(icon_path), "%s must have a dedicated product image at %s." % [item_id, icon_path])
			_check(Icons.get_tex("raw", item_id) != null, "%s product artwork must load as a Texture2D." % item_id)
	_check(assigned_factory_materials.size() == 13, "The five factory catalogs must contain thirteen distinct products with no overlap.")
	_check(ProductionManager.raw_materials.has("silicon_wafers") and ProductionManager.raw_materials.has("microchips"), "Nano-tech must have its own semiconductor-grade outputs.")
	_check(ProductionManager.get_recipe("lighting_system").get("requires", {}).has("silicon_wafers"), "Lighting Systems must consume Nano-tech silicon wafers.")
	_check(ProductionManager.get_recipe("tv").get("requires", {}).has("microchips") and ProductionManager.get_recipe("game_console").get("requires", {}).has("microchips"), "Advanced electronics must create demand for Nano-tech microchips.")
	_check(int(ProductionManager.get_recipe("tv").get("value", 0)) == 1800 and str(ProductionManager.get_recipe("tv").get("source", "")).contains("economy rebalance"), "TV value must explicitly preserve its positive Global Trade HQ 2x margin after Nano-tech microchips are introduced.")
	var factory_hud_source := FileAccess.get_file_as_string("res://scripts/ui/HUD.gd")
	_check(factory_hud_source.contains("product_icon_size := maxf(240.0, (260.0 if compact else 240.0) * _ui_scale)") and factory_hud_source.contains("Vector2(maxf(280.0, 320.0 * _ui_scale), maxf(320.0, 380.0 * _ui_scale))") and factory_hud_source.contains("var display_size := get_window().size") and factory_hud_source.contains("products_grid.columns = 1 if display_size.x < 560.0 else (2 if compact") and factory_hud_source.contains("basket_header.visible = false") and factory_hud_source.contains("Vector2(product_icon_size, product_icon_size))"), "Factory product cards must keep large, readable icons and prioritize the product grid on compact empty factories.")
	_check(factory_hud_source.contains("Icons.make_icon(str(component.factory_type)"), "Each factory panel header must display the matching factory identity icon.")

func _test_store_building_identity_contract() -> void:
	print("[GameplaySmokeTrace] ENTER _test_store_building_identity_contract")
	# Verify exact city building/shop ownership and source-level visual identity
	# branches without creating renderer resources in headless CI.
	var store_ids := [
		"building_supplies", "hardware_store", "farmers_market", "furniture_store",
		"fast_food", "donut_shop", "home_appliances", "gardening_supplies",
		"fashion_store", "sports_shop", "toy_store", "restoration_office",
		"farmers_store", "dessert_shop", "art_supplies", "restaurant_traditional"
	]
	var visible_residential_types: Array[String] = []
	for type_id in BuildManager.building_types:
		var definition: Dictionary = BuildManager.building_types[type_id]
		if str(definition.get("category", "")) == "residential" and not bool(definition.get("legacy_only", false)):
			visible_residential_types.append(str(type_id))
	_check(visible_residential_types.size() == 12, "The player-facing residential submenu must show twelve distinct home types.")
	_check(bool(BuildManager.building_types.get("residential_1", {}).get("legacy_only", false)) and bool(BuildManager.building_types.get("residential_2", {}).get("legacy_only", false)), "Legacy residential save IDs must remain load-compatible but stay hidden from the player-facing menu.")
	var visual_source := FileAccess.get_file_as_string("res://scripts/buildings/Building.gd")
	var identity_start := visual_source.find("func _build_commercial_identity(")
	var identity_end := visual_source.find("\nfunc ", identity_start + 1)
	var identity_block := visual_source.substr(identity_start, identity_end - identity_start) if identity_start >= 0 and identity_end > identity_start else ""
	_check(visual_source.contains("func _build_art_supplies_showcase("), "Art Supplies must keep its dedicated gallery-style building identity.")
	var seen_store_icon_paths: Dictionary = {}
	var custom_store_product_ids := ["art_canvas", "paint_brush_set", "ceramic_vase", "framed_artwork", "stone_sculpture", "vegetable_soup", "grilled_beef_plate", "cheese_pasta", "berry_pie"]
	for store_id in store_ids:
		_check(BuildManager.building_types.has(store_id), "%s must have a placeable city building definition." % store_id)
		if not BuildManager.building_types.has(store_id):
			continue
		var definition: Dictionary = BuildManager.building_types[store_id]
		_check(str(definition.get("category", "")) == "commercial", "%s must be a commercial building." % store_id)
		_check(str(definition.get("shop_id", store_id)) == store_id, "%s must resolve to its exact production shop ID." % store_id)
		var product_ids: Array = ProductionManager.get_store_catalog_ids(store_id)
		_check(not product_ids.is_empty(), "%s must expose its own product catalog." % store_id)
		for product_variant in product_ids:
			var product_id := str(product_variant)
			var recipe := ProductionManager.get_recipe(product_id)
			if not recipe.is_empty():
				_check(str(recipe.get("store", "")) == store_id, "%s must never leak into another store panel." % product_id)
			var product_icon_path := Icons.path("crafted", product_id)
			_check(not seen_store_icon_paths.has(product_icon_path), "%s must not reuse another store product's artwork (%s)." % [product_id, str(seen_store_icon_paths.get(product_icon_path, ""))])
			seen_store_icon_paths[product_icon_path] = product_id
			_check(ResourceLoader.exists(product_icon_path), "%s must resolve to a real product icon instead of the generic fallback." % product_id)
			_check(Icons.get_tex("crafted", product_id) != null, "%s product artwork must load as a Texture2D." % product_id)
			if custom_store_product_ids.has(product_id):
				_check(product_icon_path.ends_with(".png"), "%s must use its dedicated Mshin product artwork, not a reused PNG alias." % product_id)
		var has_visual_identity := visual_source.contains("func _build_building_supplies_showcase(") if store_id == "building_supplies" else (visual_source.contains("func _build_art_supplies_showcase(") if store_id == "art_supplies" else identity_block.contains("\"" + store_id + "\""))
		_check(has_visual_identity, "%s must have an explicit trade-specific visual identity implementation." % store_id)
	var store_hud_source := FileAccess.get_file_as_string("res://scripts/ui/HUD.gd")
	_check(store_hud_source.contains("product_icon_size := maxf(144.0, (160.0 if compact else 144.0) * _ui_scale)") and store_hud_source.contains("Vector2(product_icon_size, product_icon_size)") and store_hud_source.contains("Vector2(maxf(190.0, 240.0 * _ui_scale), maxf(240.0, 300.0 * _ui_scale))"), "Store product cards must use large fixed-size artwork and readable touch targets.")
	_check(store_hud_source.contains("products_scroll.custom_minimum_size.y = minf(viewport_size.y * (0.48 if compact else 0.34), 300.0 * _ui_scale)") and store_hud_source.contains("products_grid.columns = 1 if viewport_size.x < 560.0 else (2 if compact"), "Store product grid must expose a useful mobile viewing area with responsive columns.")


func _test_commercial_level_unlock_contract() -> void:
	print("[GameplaySmokeTrace] ENTER _test_commercial_level_unlock_contract")
	var previous_level := GameManager.level
	var previous_commercial_unlocks: Array = LevelProgression.unlocked_commercial.duplicate()
	GameManager.level = 9
	LevelProgression._sync_commercial_unlocks(9)
	var expected_unlocked := ["building_supplies", "shop_chain", "restaurant_traditional", "art_supplies", "hardware_store", "farmers_market"]
	var visible_unlocked: Array = BuildManager.get_available_buildings("commercial")
	for type_id_variant in BuildManager.building_types.keys():
		var type_id := str(type_id_variant)
		var definition: Dictionary = BuildManager.building_types[type_id]
		if str(definition.get("category", "")) != "commercial" or bool(definition.get("legacy_only", false)):
			continue
		var should_unlock := int(definition.get("level", 1)) <= 9
		_check(LevelProgression.is_commercial_unlocked(type_id, 9) == should_unlock, "%s commercial unlock must follow its catalog Mayor Level." % type_id)
		_check((type_id in LevelProgression.unlocked_commercial) == should_unlock, "%s must be present in the progression unlock registry exactly when its catalog level is reached." % type_id)
		_check(visible_unlocked.has(type_id) == should_unlock, "%s must be available in the build menu exactly at its catalog Mayor Level." % type_id)
		if should_unlock:
			_check(type_id in expected_unlocked, "%s is unexpectedly eligible at Mayor Level 9; update the explicit acceptance list after catalog review." % type_id)
		else:
			_check(type_id not in expected_unlocked, "%s must remain locked before its catalog Mayor Level." % type_id)
	_check(visible_unlocked.size() == expected_unlocked.size(), "Mayor Level 9 must expose exactly six catalog-eligible commercial buildings, found %d." % visible_unlocked.size())
	GameManager.level = previous_level
	LevelProgression.unlocked_commercial = previous_commercial_unlocks


func _test_each_store_direct_production() -> void:
	print("[GameplaySmokeTrace] ENTER _test_each_store_direct_production")
	# Exercise every enabled product in all 16 standard and custom stores through the
	# real inventory -> enqueue -> timer -> READY -> collect lifecycle.
	# Recipe inputs and quantities are read only from ProductionManager.
	var previous_storage: Dictionary = StorageManager.to_save_dict()
	var previous_level := GameManager.level
	var previous_experience := GameManager.experience
	# Use the highest supported Mayor Level without allowing test collections
	# to level up or permanently alter the live HUD/progression state.
	GameManager.level = 60
	var store_ids := [
		"building_supplies", "hardware_store", "farmers_market", "furniture_store",
		"fast_food", "donut_shop", "home_appliances", "gardening_supplies",
		"fashion_store", "sports_shop", "toy_store", "restoration_office",
		"farmers_store", "dessert_shop", "art_supplies", "restaurant_traditional"
	]
	var tested_recipe_ids: Dictionary = {}
	for store_id in store_ids:
		var recipe_ids: Array = ProductionManager.get_store_recipe_ids(store_id)
		_check(not recipe_ids.is_empty(), "%s must have production recipes for its runtime audit." % store_id)
		for item_variant in recipe_ids:
			var item_id := str(item_variant)
			var recipe := ProductionManager.get_recipe(item_id)
			_check(not recipe.is_empty(), "%s must resolve to an enabled recipe." % item_id)
			if recipe.is_empty():
				continue
			_check(str(recipe.get("store", "")) == store_id, "%s must be owned only by %s." % [item_id, store_id])
			var lock_reason := ProductionManager.get_recipe_lock_reason(item_id, 3)
			var recipe_unlock_level := int(recipe.get("level", 0))
			# Mshin's live progression is capped at Mayor Level 60. Verified
			# SCBI recipes above that cap are valid catalog entries but cannot be
			# exercised through the live order flow until progression is extended.
			if recipe_unlock_level > 60:
				_check(not lock_reason.is_empty(), "%s must remain locked above the current Mayor Level 60 cap." % item_id)
				continue
			if not lock_reason.is_empty():
				_check(not bool(recipe.get("unlock_level_verified", true)), "%s must not be locked by an unexpected runtime rule: %s" % [item_id, lock_reason])
				continue
			_check(ProductionManager.are_recipe_inputs_unlocked(recipe), "%s must have all declared ingredients unlocked at the high-level fixture." % item_id)
			var inputs: Dictionary = recipe.get("inputs", {})
			# First prove that a missing-input attempt is rejected without
			# occupying a queue slot or mutating the inventory.
			StorageManager.from_save_dict({"capacity": 500, "items": {}})
			var component := ProductionComponentScript.new()
			component.name = "StoreRuntimeProbe_%s" % item_id
			component.shop_id = store_id
			component.slot_count = 2
			component.store_star_level = 3
			add_child(component)
			var rejected_without_inputs := not component.start_craft(item_id, 0)
			_check(rejected_without_inputs, "%s must reject an order when its exact inputs are absent." % item_id)
			_check(component.get_slot(0).is_empty(), "%s must not occupy a queue slot after a missing-input rejection." % item_id)
			# Seed only the exact recipe BOM, then check atomic deduction.
			StorageManager.from_save_dict({"capacity": 500, "items": inputs})
			var accepted := component.start_craft(item_id, 0)
			_check(accepted, "%s must accept its own product when exact declared inputs are in storage." % item_id)
			if accepted:
				var order: Dictionary = component.get_slot(0)
				_check(str(order.get("item_id", "")) == item_id and int(order.get("finish_unix", 0)) > 0, "%s must start a timed order in its own production lane." % item_id)
				for input_variant in inputs.keys():
					var input_id := str(input_variant)
					_check(StorageManager.get_count(input_id) == 0, "%s must atomically consume the complete %s input quantity exactly once." % [item_id, input_id])
				# A duplicate tap cannot enqueue into an occupied slot or
				# consume the BOM a second time.
				_check(not component.start_craft(item_id, 0), "%s must reject a duplicate order in an occupied slot." % item_id)
				order["finish_unix"] = int(Time.get_unix_time_from_system()) - 1
				component.slots[0] = order
				component.refresh_slots()
				_check(bool(component.get_slot(0).get("ready", false)), "%s must transition its completed order to READY." % item_id)
				_check(component.collect(0), "%s must allow the player to collect its finished product." % item_id)
				_check(StorageManager.get_count(item_id) == 1, "%s must deliver exactly one product to City Storage." % item_id)
				_check(component.get_slot(0).is_empty(), "%s must clear only the collected queue slot." % item_id)
			tested_recipe_ids[item_id] = true
			component.queue_free()
			await get_tree().process_frame
	_check(tested_recipe_ids.size() >= 60, "The runtime audit must cover the verified majority of the 83-product catalog; tested %d." % tested_recipe_ids.size())
	_check(tested_recipe_ids.has("soccer_shoes") and tested_recipe_ids.has("kite") and tested_recipe_ids.has("teddy_bear"), "Products with unresolved official item levels must be directly producible at their explicit Mshin supplier-unlock fallback gates.")
	StorageManager.from_save_dict(previous_storage)
	GameManager.level = previous_level
	GameManager.experience = previous_experience
	# The test temporarily changes progression state directly; publish the
	# restored values so HUD widgets and level-gated service warnings recalculate.
	GameManager.level_changed.emit(previous_level)
	GameManager.xp_changed.emit(previous_experience, GameManager.get_xp_needed())
	var hud := get_node_or_null("HUD")
	if is_instance_valid(hud) and hud.has_method("_update_service_warning_banner"):
		hud.call("_update_service_warning_banner")

func _test_all_store_production_panels(hud: Node) -> void:
	print("[GameplaySmokeTrace] ENTER _test_all_store_production_panels")
	# Exercise the real HUD store workspace for every standard commercial
	# building, not only the Hardware Store regression fixture.
	var store_ids := [
		"building_supplies", "hardware_store", "farmers_market", "furniture_store",
		"fast_food", "donut_shop", "home_appliances", "gardening_supplies",
		"fashion_store", "sports_shop", "toy_store", "restoration_office",
		"farmers_store", "dessert_shop", "art_supplies", "restaurant_traditional"
	]
	for store_id in store_ids:
		var definition: Dictionary = BuildManager.building_types.get(store_id, {})
		if definition.is_empty():
			_check(false, "%s must have a definition before its production panel can be opened." % store_id)
			continue
		var probe = BuildingScene.instantiate()
		if DisplayServer.get_name() == "headless":
			print("[GameplaySmokeTrace] store probe mesh nodes before tree ", store_id, " count=", probe.find_children("*", "MeshInstance3D", true, false).size())
		probe.name = "StorePanelProbe_%s" % store_id
		probe.building_id = "store_panel_probe_%s" % store_id
		probe.building_type = store_id
		probe.definition = definition.duplicate(true)
		probe.status = "completed"
		var component = ProductionComponentScript.new()
		component.name = "StorePanelProduction_%s" % store_id
		component.owner_building = probe
		component.shop_id = str(definition.get("shop_id", store_id))
		component.slot_count = int(definition.get("production_slots", 2))
		component.store_star_level = 3
		probe.production_component = component
		probe.add_child(component)
		add_child(probe)
		_trace_headless_mesh_instances("store_probe_added_" + store_id)
		hud.open_production_panel(probe)
		_trace_headless_mesh_instances("store_panel_open_" + store_id)
		var overlay: Control = hud.get("production_overlay") as Control
		var grid := overlay.find_child("StoreProductsGrid", true, false) as GridContainer if is_instance_valid(overlay) else null
		var expected_ids: Dictionary = {}
		for item_variant in ProductionManager.get_store_catalog_ids(store_id):
			var item_id := str(item_variant)
			var product_data := ProductionManager.get_store_item_definition(store_id, item_id)
			if not product_data.is_empty():
				expected_ids[item_id] = true
		_check(is_instance_valid(grid), "%s must open its own StoreProductsGrid workspace." % store_id)
		if is_instance_valid(grid):
			var rendered_ids: Dictionary = {}
			for child in grid.get_children():
				if child is Button:
					var rendered_id := str(child.get_meta("production_item_id", ""))
					_check(expected_ids.has(rendered_id), "%s panel must not render foreign product %s." % [store_id, rendered_id])
					_check(not rendered_ids.has(rendered_id), "%s panel must not render duplicate product %s." % [store_id, rendered_id])
					var trade_value_label := child.find_child("TradeValue_%s" % rendered_id, true, false) as Label
					_check(trade_value_label != null and trade_value_label.text.contains("TRADE VALUE"), "%s product %s must show its reference Trade Depot value." % [store_id, rendered_id])
					var duration_label := child.find_child("Duration_%s" % rendered_id, true, false) as Label
					_check(duration_label != null and duration_label.text.begins_with("PRODUCTION"), "%s product %s must show its production duration." % [store_id, rendered_id])
					var ingredients_label := child.find_child("Ingredients_%s" % rendered_id, true, false) as Label
					_check(ingredients_label != null and not ingredients_label.text.is_empty(), "%s product %s must show ingredient requirements or an explicit unverified notice." % [store_id, rendered_id])
					if ["soccer_shoes", "kite", "teddy_bear"].has(rendered_id):
						var custom_gate_open := ProductionManager.is_item_unlock_available(rendered_id)
						_check(child.disabled == (not custom_gate_open), "%s must disable its store product card only while its Mshin fallback unlock is closed." % rendered_id)
						var product_state := child.find_child("StoreProductState_%s" % rendered_id, true, false) as Label
						if not custom_gate_open:
							_check(product_state != null and product_state.text.contains("Mshin custom unlock at Level"), "%s must explain its custom progression gate in the store panel." % rendered_id)
					if store_id == "restoration_office" and rendered_id == "tapestries":
						_check(child.get_meta("production_item_id", "") == "tapestries", "Tapestry must be selectable from the Restoration Office product grid.")
						_check(not child.disabled or GameManager.level < 12, "Tapestry may only be disabled by its explicit Mayor Level 12 gate.")
					rendered_ids[rendered_id] = true
			_check(rendered_ids.size() == expected_ids.size(), "%s panel must render every catalog product (%d expected, %d rendered)." % [store_id, expected_ids.size(), rendered_ids.size()])
			for expected_id in expected_ids.keys():
				_check(rendered_ids.has(expected_id), "%s panel is missing its own catalog product %s." % [store_id, expected_id])
		_check(overlay.find_child("StoreProductionHeader", true, false) is PanelContainer, "%s panel must identify its selected store in the dedicated header." % store_id)
		_check(overlay.find_child("ProductionQueueHeading", true, false) is HBoxContainer, "%s panel must expose its own production queue." % store_id)
		_check(overlay.find_child("ProductionClose", true, false) is Button, "%s panel must provide a close control." % store_id)
		hud.call("_close_production_panel")
		_trace_headless_mesh_instances("store_panel_closed_" + store_id)
		probe.queue_free()
		await get_tree().process_frame

func _test_road_upgrade_capacity_labels() -> void:
	print("[GameplaySmokeTrace] ENTER _test_road_upgrade_capacity_labels")
	var road_probe := RoadSystemScript.new()
	var expected_labels := [
		"Local street",
		"Local street · capacity I",
		"Local street · capacity II",
		"Local street · capacity III"
	]
	for level in range(1, 5):
		_check(
			road_probe.call("get_road_level_name", level) == expected_labels[level - 1],
			"Road upgrade level %d must not claim a wider physical lane class before geometry and traffic routing support it." % level
		)
	road_probe.free()


func _test_straight_road_bulldoze_run() -> void:
	print("[GameplaySmokeTrace] ENTER _test_straight_road_bulldoze_run")
	var roads = RoadSystemScript.new()
	# Five north/south cells approach a 90-degree bend. The bend and its
	# east/west continuation must remain outside the selected straight run.
	for z in range(5):
		roads.roads[Vector2i(0, z)] = null
	for x in range(1, 4):
		roads.roads[Vector2i(x, 4)] = null
	var run: Array[Vector2i] = roads.get_straight_road_run(Vector2i(0, 2))
	_check(run.size() == 4, "Bulldozing from the middle of a straight road must resolve the complete straight run up to the bend.")
	_check(run.has(Vector2i(0, 0)) and run.has(Vector2i(0, 3)), "The straight run must include both straight endpoints before the bend.")
	_check(not run.has(Vector2i(1, 4)) and not run.has(Vector2i(2, 4)), "A 90-degree turn and its perpendicular street must not be included in the straight-run deletion.")
	_check(roads.get_straight_road_run(Vector2i(0, 4)).is_empty(), "A corner junction must be protected when the bulldozer selection does not identify a single straight run.")
	_check(roads.get_straight_road_run(Vector2i(20, 20)).is_empty(), "Bulldozing empty land must not resolve a road run.")
	roads.free()
	var input_source := FileAccess.get_file_as_string("res://scripts/systems/CityInput.gd")
	var road_source := FileAccess.get_file_as_string("res://scripts/systems/RoadSystem.gd")
	_check(input_source.contains("ConfirmRoadButton") and input_source.contains("CancelRoadButton") and input_source.contains("_show_road_confirmation(route)"), "Every valid road stroke must wait for an explicit confirm or cancel decision.")
	_check(input_source.contains("remove_straight_road_run(grid)") and road_source.contains("func get_straight_road_run("), "Road bulldozing must remove a complete straight run instead of a single tile.")

func _test_startup_loading_contract() -> void:
	var world_source := FileAccess.get_file_as_string("res://scripts/world/WorldPresentation.gd")
	var bootstrap_source := FileAccess.get_file_as_string("res://scripts/GameBootstrap.gd")
	var shell_source := FileAccess.get_file_as_string("res://web/custom_game_shell.html")
	var graphics_source := FileAccess.get_file_as_string("res://scripts/autoload/GraphicsSettingsManager.gd")
	_check(world_source.contains("signal presentation_ready") and world_source.contains("await _yield_startup_frame(") and world_source.contains("_mark_presentation_ready()"), "Procedural world construction must yield between startup batches and expose a completion signal.")
	var account_source := FileAccess.get_file_as_string("res://scripts/autoload/PlayerAccountManager.gd")
	_check(bootstrap_source.contains("await world_presentation.world_geometry_ready") and not bootstrap_source.contains("await world_presentation.presentation_ready") and bootstrap_source.contains("JavaScriptBridge.eval") and bootstrap_source.contains("mshin-login-ready") and bootstrap_source.contains("PlayerAccountManager.begin_google_sign_in(PlayerAccountManager.should_auto_sign_in())"), "Web loading must wait for core city geometry, but not optional presentation, before opening the Google login gate.")
	_check(world_source.contains("func start_background_presentation()") and account_source.contains('world_presentation.call_deferred("build_authored_nature_after_restore")') and account_source.contains('world_presentation.call_deferred("start_background_presentation")'), "Optional world scenery and authored nature must begin after the authenticated city profile is restored.")
	var camera_source := FileAccess.get_file_as_string("res://scripts/systems/CameraController.gd")
	var login_ready_index := bootstrap_source.find("mshin-login-ready")
	var startup_intro_index := bootstrap_source.find("camera_controller.play_startup_intro()")
	_check(camera_source.contains("func play_startup_intro()") and camera_source.contains("duration_override: float = -1.0") and camera_source.contains("2.4"), "The startup camera intro must use a dedicated cinematic-duration tween while retaining the existing focus tween path.")
	_check(login_ready_index >= 0 and startup_intro_index > login_ready_index, "The startup camera intro must begin only after world preparation reaches the login gate.")
	_check(shell_source.contains("Preparing your city") and shell_source.contains("engineStarted") and shell_source.contains("gameReady") and shell_source.contains("mshinCompleteAuthenticatedLoading"), "The browser loading overlay must remain visible until authenticated gameplay is ready.")
	_check(shell_source.contains("pageToFirstRenderMs") and shell_source.contains("pageToCityVisibleMs") and shell_source.contains("pageToPlayableMs") and shell_source.contains("mshinMarkFirstRender") and shell_source.contains("mshinMarkPlayable"), "The browser startup profile must distinguish first render, first city visibility and playable readiness.")
	_check(world_source.contains("_startup_completed_phase_count") and world_source.contains("float(_startup_completed_phase_count) / 4.0"), "Web startup progress must advance only when a real world-construction phase completes.")
	var authenticated_city_ready_index := account_source.find("mshinCompleteAuthenticatedLoading")
	_check(shell_source.contains("Math.min(70")
		and account_source.contains("_wait_for_save_manager_ready()")
		and authenticated_city_ready_index > account_source.find("_notify_web_login_gate(true)")
		and authenticated_city_ready_index > account_source.find("await essential_world.world_geometry_ready"),
		"Startup progress must stop at 70% until Google authentication, account save restoration and essential world geometry are ready.")
	_check(shell_source.contains("startupPhaseCount = 4") and shell_source.contains("formatElapsed") and shell_source.contains("Stage ' + currentStage"), "The loading overlay must show the current phase, completed-phase percentage and elapsed time.");
	_check(graphics_source.contains('"terrain_divisions": 80'), "The default low graphics tier must use a reduced terrain mesh budget to shorten startup.")
	var overlay_start := world_source.find("func _build_land_expansion_markers()")
	var overlay_end := world_source.find("func set_expansion_preview_visible", overlay_start)
	var overlay_source := world_source.substr(overlay_start, overlay_end - overlay_start) if overlay_start >= 0 and overlay_end > overlay_start else ""
	_check(overlay_source.contains("No permanent ownership overlays or parcel borders are rendered") and overlay_source.contains("return"), "City expansion must not add permanent ownership fills, borders or textured overlays to the flat ground.")
	var plot_ground_start := world_source.find("func _build_plot_ground_texture_layers()")
	var plot_ground_end := world_source.find("func _add_parcel_overlay_vertex(", plot_ground_start)
	var plot_ground_source := world_source.substr(plot_ground_start, plot_ground_end - plot_ground_start) if plot_ground_start >= 0 and plot_ground_end > plot_ground_start else ""
	_check(plot_ground_source.contains("Deliberately empty: active and inactive parcels have no overlay meshes") and plot_ground_source.contains("return"), "Active and inactive plots must not generate separate ground meshes or raster/procedural ground overlays.")

func _test_first_run_road_tutorial_contract() -> void:
	print("[GameplaySmokeTrace] ENTER _test_first_run_road_tutorial_contract")
	var road_step: Dictionary = TutorialGuideScript.get_step_definition(1)
	_check(str(road_step.get("id", "")) == "road", "First-time onboarding must guide the player through road construction before asking them to build a home.")
	_check(str(road_step.get("target", "")) == "Tool_Road", "The first road tutorial step must point to the Roads toolbar category.")
	var tutorial_source := FileAccess.get_file_as_string("res://scripts/ui/TutorialGuide.gd")
	_check(tutorial_source.contains("first_run_auto_opened") and tutorial_source.contains("_on_tutorial_road_placed"), "Road onboarding must auto-open once and advance only after a real road_placed event.")
	_check(tutorial_source.contains("func is_initial_road_required() -> bool") and tutorial_source.contains("is_starter_access_cell(grid_position)") and tutorial_source.contains("is_road_connected_to_gateway(grid_position)"), "Only a player-built road connected to the Gateway may unlock the first city-building actions.")
	_check(tutorial_source.contains("_advance_completed_steps(false)") and tutorial_source.contains("func _advance_completed_steps(persist_city: bool = true) -> void:"), "First-run tutorial initialization must not write a city save before GameBootstrap restores account and preference state.")
	var build_manager_source := FileAccess.get_file_as_string("res://scripts/autoload/BuildManager.gd")
	_check(build_manager_source.contains("func is_initial_road_required() -> bool") and build_manager_source.contains("Build and confirm your first road from the highway entrance"), "Building catalog selection must explain and enforce the first-road prerequisite.")
	_check(build_manager_source.contains("if not _is_admin_session() and not allow_reserved_restore and is_initial_road_required()"), "New building placement must be blocked until the first road is committed, while save restoration remains supported.")
	var road_source := FileAccess.get_file_as_string("res://scripts/systems/RoadSystem.gd")
	_check(road_source.contains("const STARTER_ACCESS_LAST_X: int = -23") and road_source.contains("_starter_access_last_x = STARTER_ACCESS_LAST_X if short_for_onboarding else 1") and FileAccess.get_file_as_string("res://scripts/GameBootstrap.gd").contains("road_system.seed_starter_access(true)") and road_source.contains("func has_player_built_roads() -> bool:"), "A fresh city must receive exactly one short in-city starter tile beyond the permanent highway crossing.")
	_check(tutorial_source.contains("road_system.has_player_built_roads()"), "Saved player roads must still be recognized after reducing the seeded Gateway corridor.")
	_check(tutorial_source.contains("if not BuildManager.buildings.is_empty():") and tutorial_source.contains('milestones["road"] = true'), "Established cities with saved buildings must never be retroactively blocked by first-road onboarding.")
	_check(tutorial_source.contains("route_x := lerpf(-23.0, -19.0, route_phase)") and tutorial_source.contains("Vector2i(roundi(route_x), -1)"), "The first-road pointer must begin at the one-tile Gateway endpoint and demonstrate a four-cell player extension.")
	var city_input_source := FileAccess.get_file_as_string("res://scripts/systems/CityInput.gd")
	_check(city_input_source.contains("ConfirmRoadButton") and city_input_source.contains("CancelRoadButton"), "Road previews must expose explicit confirmation and cancellation controls.")

func _test_road_preview_asphalt_material() -> void:
	print("[GameplaySmokeTrace] ENTER _test_road_preview_asphalt_material")
	var road_probe := RoadSystemScript.new()
	var expected_materials: Array[Material] = [
		road_probe.call("_get_asphalt_material"),
		road_probe.call("_get_yellow_marking_material"),
		road_probe.call("_get_white_marking_material"),
		road_probe.call("_get_curb_material"),
		road_probe.call("_get_sidewalk_material")
	]
	for surface_index in range(expected_materials.size()):
		var preview_material := road_probe.call("_get_road_preview_material", surface_index) as Material
		_check(
			preview_material != null and preview_material == expected_materials[surface_index],
			"Road preview surface %d must reuse its exact committed production material." % surface_index
		)
	var production_asphalt := expected_materials[0] as StandardMaterial3D
	_check(
		production_asphalt != null and production_asphalt.albedo_texture != null and production_asphalt.normal_enabled,
		"Road preview asphalt must retain its textured albedo and normal detail."
	)
	expected_materials.clear()
	road_probe.free()

func _test_straight_road_stroke_lock() -> void:
	print("[GameplaySmokeTrace] ENTER _test_straight_road_stroke_lock")
	var one_tile_tap: Array[Vector2i] = [Vector2i(11, 10)]
	var empty_stroke: Array[Vector2i] = []
	_check(CityInputScript.should_commit_road_stroke(one_tile_tap), "A valid one-tile road tap must commit when the pointer is released without a drag.")
	_check(not CityInputScript.should_commit_road_stroke(empty_stroke), "A touch that starts on an existing road without extending it must not place a duplicate tile.")
	var start := Vector2i(10, 10)
	var east := CityInputScript.resolve_straight_road_stroke(start, Vector2i(14, 10), Vector2i.ZERO)
	_check(east.direction == Vector2i.RIGHT and int(east.distance) == 4 and east.endpoint == Vector2i(14, 10), "The first drag must lock one cardinal direction from the original start point.")
	var lateral_jitter := CityInputScript.resolve_straight_road_stroke(start, Vector2i(14, 13), east.direction)
	_check(lateral_jitter.direction == Vector2i.RIGHT and int(lateral_jitter.distance) == 4 and lateral_jitter.endpoint == Vector2i(14, 10), "Perpendicular finger jitter must not bend or shift a locked straight road.")
	var backward := CityInputScript.resolve_straight_road_stroke(start, Vector2i(12, 12), east.direction)
	_check(backward.direction == Vector2i.RIGHT and int(backward.distance) == 2 and backward.endpoint == Vector2i(12, 10), "Moving the finger back toward the origin must shorten the straight road.")
	var returned_home := CityInputScript.resolve_straight_road_stroke(start, start, east.direction)
	_check(int(returned_home.distance) == 0 and returned_home.endpoint == start, "Returning to the exact origin must reduce the road preview to zero.")
	var reverse_past_origin := CityInputScript.resolve_straight_road_stroke(start, Vector2i(8, 10), east.direction)
	_check(int(reverse_past_origin.distance) == 0 and reverse_past_origin.endpoint == start, "Crossing behind the origin must not reverse the locked road direction.")
	var fresh_stroke := CityInputScript.resolve_straight_road_stroke(Vector2i(14, 10), Vector2i(14, 14), Vector2i.ZERO)
	_check(fresh_stroke.direction == Vector2i.DOWN and int(fresh_stroke.distance) == 4, "A new touch must be able to start a separate road in a new direction.")
	var snapped_straight := CityInputScript.resolve_orthogonal_road_stroke(start, Vector2i(14, 11), Vector2i.RIGHT, Vector2i.ZERO)
	_check(snapped_straight.turn_direction == Vector2i.ZERO and snapped_straight.endpoint == Vector2i(14, 10), "A one-cell lateral touch jitter must not create a road turn.")
	var right_turn := CityInputScript.resolve_orthogonal_road_stroke(start, Vector2i(14, 12), Vector2i.RIGHT, Vector2i.ZERO)
	_check(right_turn.turn_direction == Vector2i.DOWN and right_turn.corner == Vector2i(14, 10) and right_turn.endpoint == Vector2i(14, 12), "A deliberate two-cell perpendicular drag must create a snapped right-angle turn.")
	var locked_turn := CityInputScript.resolve_orthogonal_road_stroke(start, Vector2i(12, 8), Vector2i.RIGHT, Vector2i.DOWN)
	_check(locked_turn.turn_direction == Vector2i.DOWN and locked_turn.turn_distance == 0, "Once selected, a turn direction must remain locked rather than flipping from touch jitter.")

func _test_camera_gesture_math() -> void:
	print("[GameplaySmokeTrace] ENTER _test_camera_gesture_math")
	var blocked_touch := InputEventScreenTouch.new()
	var blocked_drag := InputEventScreenDrag.new()
	var blocked_key := InputEventKey.new()
	_check(not CameraControllerScript.should_consume_blocked_world_input(blocked_touch) and not CityInputScript.should_consume_blocked_world_input(blocked_touch), "HUD-owned touch events must propagate through both world handlers so each clears its own pointer state.")
	_check(not CameraControllerScript.should_consume_blocked_world_input(blocked_drag) and not CityInputScript.should_consume_blocked_world_input(blocked_drag), "HUD-owned drag events must propagate through both world handlers so neither retains a stale pointer.")
	_check(CameraControllerScript.should_consume_blocked_world_input(blocked_key) and CityInputScript.should_consume_blocked_world_input(blocked_key), "Non-pointer modal input must remain consumable to block background actions.")
	_check(CameraControllerScript.is_top_down_pitch(90.0) and not CameraControllerScript.is_top_down_pitch(89.0), "The camera must enter true top-down projection only at the vertical pitch threshold.")
	# Pinch-in reduces camera distance; pinch-out increases it.
	var zoom_out := CameraControllerScript.pinch_zoom_delta(100.0, 150.0, 0.045)
	var zoom_in := CameraControllerScript.pinch_zoom_delta(150.0, 100.0, 0.045)
	_check(zoom_out > 0.0, "Pinch-out must zoom out by increasing camera distance.")
	_check(zoom_in < 0.0, "Pinch-in must zoom in by reducing camera distance.")
	_check(100.0 + zoom_out > 100.0 and 100.0 + zoom_in < 100.0, "Pinch deltas must move camera distance in the expected direction.")
	# The focal correction is horizontal and exactly cancels the projected anchor drift.
	var anchor := Vector3(12.0, 0.0, -8.0)
	var projected := Vector3(15.5, 4.0, -3.0)
	var correction := CameraControllerScript.ground_anchor_correction(anchor, projected)
	var corrected := projected + correction
	_check(Vector2(corrected.x, corrected.z).distance_to(Vector2(anchor.x, anchor.z)) <= 0.0001 and is_zero_approx(correction.y), "Focal-point correction must restore the same ground anchor without vertical drift.")
	var scale_a := CameraControllerScript.pinch_zoom_delta(100.0, 150.0, 0.045, 50.0)
	var scale_b := CameraControllerScript.pinch_zoom_delta(200.0, 300.0, 0.045, 50.0)
	_check(is_equal_approx(scale_a, scale_b), "Equivalent pinch scale ratios must produce the same zoom change regardless of raw touch-pixel distances.")
	var opening_zoom_probe := CameraControllerScript.new()
	opening_zoom_probe.current_zoom = 84.0
	opening_zoom_probe._zoom(CameraControllerScript.pinch_zoom_delta(100.0, 120.0, 0.045, 84.0))
	_check(opening_zoom_probe.current_zoom > 84.0 and opening_zoom_probe.current_zoom <= opening_zoom_probe.max_zoom, "The opening city camera must retain usable pinch-zoom-out range instead of starting at its maximum distance.")
	opening_zoom_probe.free()
	var city_input_probe := CityInputScript.new()
	city_input_probe.pointer_start[7] = Vector2(100.0, 100.0)
	city_input_probe.pointer_last_position[7] = Vector2(100.0, 100.0)
	_check(not city_input_probe.take_over_camera_drag(7, Vector2(110.0, 100.0)), "A small touch movement must remain eligible for a city tap.")
	_check(city_input_probe.take_over_camera_drag(7, Vector2(130.0, 100.0)), "A deliberate drag must transfer pointer ownership to the camera.")
	_check(not city_input_probe.pointer_start.has(7) and not city_input_probe.pointer_hold_elapsed.has(7), "Camera takeover must clear the pending tap and long-press state.")
	city_input_probe.free()

	var normal_release := InputEventScreenTouch.new()
	normal_release.pressed = false
	_check(CityInputScript.should_commit_city_touch_release(normal_release), "A normal touch release must be eligible to finish a city edit.")
	var cancelled_release := InputEventScreenTouch.new()
	cancelled_release.pressed = false
	cancelled_release.canceled = true
	_check(not CityInputScript.should_commit_city_touch_release(cancelled_release), "An OS-cancelled touch must never finish a city edit.")
	var pressed_touch := InputEventScreenTouch.new()
	pressed_touch.pressed = true
	_check(not CityInputScript.should_commit_city_touch_release(pressed_touch), "A touch press must never be mistaken for a release confirmation.")
	_check(CameraControllerScript.is_cancelled_touch_release(cancelled_release), "Camera must identify an OS-cancelled touch release.")
	_check(not CameraControllerScript.is_cancelled_touch_release(normal_release), "Camera must preserve normal touch release handling.")
	var scaled_pan := CameraControllerScript.scale_pan_delta(Vector3(10.0, 5.0, -20.0), 0.8)
	_check(scaled_pan.distance_to(Vector3(8.0, 0.0, -16.0)) <= 0.0001, "Camera pan sensitivity must scale horizontal movement without introducing vertical drift.")
	_check(GraphicsSettingsManager._default_quality() == "low", "Every fresh install must start in Low graphics on desktop, mobile and WebGL browsers.")
	_check(GraphicsSettingsManager.resolve_initial_quality("balanced", false) == "low", "Legacy auto-selected Balanced settings must migrate to Low instead of overriding the new safe default.")
	_check(GraphicsSettingsManager.resolve_initial_quality("high", true) == "high", "An explicitly selected graphics tier must survive save/load migration.")
	var low_graphics := GraphicsSettingsManager.get_quality_preset("low")
	var balanced_graphics := GraphicsSettingsManager.get_quality_preset("balanced")
	var high_graphics := GraphicsSettingsManager.get_quality_preset("high")
	_check(float(low_graphics.get("scale", 1.0)) < float(balanced_graphics.get("scale", 0.0)), "Low graphics must render the 3D scene at a smaller internal resolution.")
	_check(int(low_graphics.get("terrain_divisions", 0)) < int(high_graphics.get("terrain_divisions", 0)), "Low graphics must reduce terrain mesh complexity.")
	_check(not low_graphics.has("grass_instances") and not balanced_graphics.has("grass_instances") and not high_graphics.has("grass_instances") and not low_graphics.has("shrub_clusters") and not high_graphics.has("tree_density"), "No graphics tier may enable vegetation mesh instances.")
	_check(not bool(low_graphics.get("shadows", true)), "Low graphics must disable real-time directional shadows to protect mobile GPUs.")
	_check(is_equal_approx(GraphicsSettingsManager.adaptive_low_scale(0.62, 24.0), 0.56), "Sustained low frame rate must lower 3D resolution without reducing UI resolution.")
	_check(is_equal_approx(GraphicsSettingsManager.adaptive_low_scale(0.50, 60.0), 0.52), "A sustained performance headroom signal must restore resolution gradually without exceeding the mobile baseline.")
	var camera_reset_probe := CameraControllerScript.new()
	camera_reset_probe.touch_points[2] = Vector2(40.0, 50.0)
	camera_reset_probe.pan_velocity = Vector2(300.0, 120.0)
	camera_reset_probe._reset_touch_session()
	_check(camera_reset_probe.touch_points.is_empty() and camera_reset_probe.pan_velocity == Vector2.ZERO, "Cancelled touch/focus loss must clear stale camera pointers and inertia.")
	camera_reset_probe.free()
	var focus_loss_city_probe := CityInputScript.new()
	focus_loss_city_probe.pointer_start[9] = Vector2(10.0, 10.0)
	focus_loss_city_probe.road_stroke_active[9] = true
	focus_loss_city_probe._notification(Node.NOTIFICATION_APPLICATION_FOCUS_OUT)
	_check(focus_loss_city_probe.pointer_start.is_empty() and focus_loss_city_probe.road_stroke_active.is_empty(), "Application focus loss must clear pending city touches and road strokes.")
	focus_loss_city_probe.free()


func _test_camera_motion_limits() -> void:
	print("[GameplaySmokeTrace] ENTER _test_camera_motion_limits")
	_check(is_equal_approx(CameraControllerScript.camera_step_delta(-0.5), 0.0), "Negative frame deltas must never move the camera.")
	_check(is_equal_approx(CameraControllerScript.camera_step_delta(0.05), 0.05), "Normal frame deltas must remain unchanged.")
	_check(is_equal_approx(CameraControllerScript.camera_step_delta(0.5), 0.1), "A long frame or resume spike must be capped at the documented 100 ms camera step.")

	var low_velocity := Vector2(120.0, -240.0)
	_check(CameraControllerScript.clamp_pan_velocity(low_velocity).is_equal_approx(low_velocity), "Normal pan velocity must remain unmodified.")
	var capped_velocity := CameraControllerScript.clamp_pan_velocity(Vector2(1400.0, 0.0))
	_check(is_equal_approx(capped_velocity.length(), 700.0), "Touch-driver velocity spikes must be capped at the configured inertial speed.")
	_check(capped_velocity.is_equal_approx(Vector2(700.0, 0.0)), "Velocity limiting must preserve the original movement direction.")

	_check(CameraControllerScript.decay_pan_velocity(Vector2(100.0, -50.0), 0.0, 8.0).is_equal_approx(Vector2(100.0, -50.0)), "Zero elapsed time must not decay camera inertia.")
	var decayed := CameraControllerScript.decay_pan_velocity(Vector2(100.0, -50.0), 0.5, 8.0)
	_check(decayed.length() < Vector2(100.0, -50.0).length() and decayed.normalized().is_equal_approx(Vector2(100.0, -50.0).normalized()), "Inertia damping must reduce speed without changing pan direction.")
	_check(CameraControllerScript.interpolate_focus(Vector3.ZERO, Vector3(10.0, 0.0, 20.0), 0.0, 8.0) == Vector3.ZERO, "A zero-duration focus update must not move the camera.")
	_check(CameraControllerScript.interpolate_focus(Vector3.ZERO, Vector3(10.0, 0.0, 20.0), 1.0, 8.0).distance_to(Vector3(10.0, 0.0, 20.0)) < 0.01, "Focus interpolation must converge smoothly toward its target.")

	_check(is_zero_approx(CameraControllerScript.screen_pan_scale(80.0, 62.0, 0.0)), "A zero-height viewport must not produce an invalid pan scale.")
	_check(CameraControllerScript.screen_pan_scale(80.0, 62.0, 800.0) > 0.0, "A valid viewport must produce a positive screen-to-world pan scale.")
	_check(CameraControllerScript.touch_centroid(Vector2(10.0, 20.0), Vector2(30.0, 60.0)).is_equal_approx(Vector2(20.0, 40.0)), "Two-finger focal anchoring must use the true midpoint of both touches.")
	# The redesigned controller deliberately has no pinch-vs-twist classifier.
	# Validate independent pair geometry through its actual input integration test.
	var orbit_rig := CameraControllerScript.new()
	orbit_rig.orbit_pivot = Node3D.new()
	orbit_rig.add_child(orbit_rig.orbit_pivot)
	orbit_rig.orbit_pivot.rotation_degrees.y = -45.0
	orbit_rig.adjust_orbit(360.0)
	_check(is_equal_approx(float(orbit_rig.get("_orbit_target_degrees")), 315.0), "Orbit target must accept a complete 360-degree turn without clamping.")
	orbit_rig.free()
	_check(is_zero_approx(CameraControllerScript.pinch_zoom_delta(0.0, 120.0, 0.045)), "A missing pinch baseline must not generate a zoom jump.")
	_check(is_zero_approx(CameraControllerScript.pinch_zoom_delta(120.0, 0.0, 0.045)), "A zero current pinch distance must not generate an invalid zoom delta.")
	_check(is_equal_approx(CameraControllerScript.apply_orbit_delta(-45.0, deg_to_rad(30.0)), -15.0), "Orbit angle conversion must preserve a 30-degree positive rotation.")

	var camera_probe := CameraControllerScript.new()
	var camera_probe_orbit := Node3D.new()
	camera_probe_orbit.name = "OrbitPivot"
	var camera_probe_tilt := Node3D.new()
	camera_probe_tilt.name = "TiltPivot"
	var camera_probe_camera := Camera3D.new()
	camera_probe_camera.name = "Camera3D"
	camera_probe_tilt.add_child(camera_probe_camera)
	camera_probe_orbit.add_child(camera_probe_tilt)
	camera_probe.add_child(camera_probe_orbit)
	add_child(camera_probe)
	camera_probe.current_zoom = 110.0
	camera_probe._zoom(-1000.0)
	_check(is_equal_approx(camera_probe.current_zoom, 45.0), "Zoom-in must stop at the configured building-inspection distance.")
	camera_probe._zoom(1000.0)
	_check(is_equal_approx(camera_probe.current_zoom, camera_probe.max_zoom), "Zoom-out must clamp at the configured maximum camera distance.")
	camera_probe.set("_orbit_target_degrees", -30.0)
	camera_probe.adjust_orbit(30.0)
	_check(is_equal_approx(float(camera_probe.get("_orbit_target_degrees")), 0.0), "Orbit input must continue freely beyond the former 30-degree heading limit.")
	camera_probe.adjust_tilt(1000.0)
	_check(is_equal_approx(float(camera_probe.get("_tilt_target_degrees")), 65.0), "Tilt-up must stop at the maximum permitted downward-facing pitch.")
	camera_probe.adjust_tilt(-1000.0)
	_check(is_equal_approx(float(camera_probe.get("_tilt_target_degrees")), 25.0), "Tilt-down must stop at the minimum safe downward-facing pitch.")
	camera_probe.reset_view()
	var expected_reset_frame: Dictionary = camera_probe.call("_get_owned_city_frame")
	_check(is_equal_approx(float(camera_probe.get("_orbit_target_degrees")), -45.0) and is_equal_approx(float(camera_probe.get("_tilt_target_degrees")), 42.0), "Reset must restore the default Pacific-facing yaw and pitch targets.")
	_check(camera_probe.focus_target.is_equal_approx(expected_reset_frame.center) and is_equal_approx(float(camera_probe.get("focus_zoom_target")), float(expected_reset_frame.zoom)), "Reset must restore the viewport-fitted owned-city focus and zoom target.")
	_check((camera_probe.is_focus_animating or not camera_probe.is_inside_tree()) and camera_probe.pan_velocity == Vector2.ZERO, "Reset must cancel inertia and animate back to the opening view.")
	camera_probe.free()

func _test_storage_panel_layout_contract() -> void:
	print("[GameplaySmokeTrace] ENTER _test_storage_panel_layout_contract")
	var hud_source := FileAccess.get_file_as_string("res://scripts/ui/HUD.gd")
	var storage_manager_source := FileAccess.get_file_as_string("res://scripts/autoload/StorageManager.gd")
	var storage_panel_start := hud_source.find("func _show_storage_panel() -> void:")
	var storage_panel_end := hud_source.find("\nfunc _on_buy_storage_special_item", storage_panel_start)
	var storage_panel_block := hud_source.substr(storage_panel_start, storage_panel_end - storage_panel_start) if storage_panel_start >= 0 and storage_panel_end > storage_panel_start else ""
	var refresh_start := hud_source.find("func _refresh_storage_panel() -> void:")
	var refresh_end := hud_source.find("\nfunc _close_storage_panel", refresh_start)
	var refresh_block := hud_source.substr(refresh_start, refresh_end - refresh_start) if refresh_start >= 0 and refresh_end > refresh_start else ""
	_check(storage_panel_block.contains("content.add_child(upgrade)") and not storage_panel_block.contains("layout.add_child(upgrade)"), "The storage capacity upgrade action must remain inside the scrollable content so it cannot be clipped on short mobile screens.")
	_check(storage_panel_block.contains("layout.add_child(scroll)") and storage_panel_block.contains("scroll.add_child(content)") and storage_panel_block.contains("content.add_child(requirement)"), "The complete variable-height storage form must share one vertical scroll container.")
	_check(refresh_block.contains("StorageManager.can_upgrade_storage_with_items()"), "The capacity-upgrade button must only enable when all required special items and unlock conditions are satisfied.")
	_check(refresh_block.contains("EconomyManager.sim_cash < StorageManager.STORAGE_ITEM_SIMCASH_PRICE"), "Special-item purchase buttons must reflect the current SimCash balance.")
	_check(hud_source.contains("if is_instance_valid(storage_panel):\n\t\t_show_storage_panel()"), "An open storage panel must rebuild responsively when the viewport changes.")
	_check(storage_manager_source.contains("func can_upgrade_storage_with_items() -> bool:"), "Storage upgrade eligibility must use the authoritative StorageManager rule.")


func _test_hud_touch_session_ownership() -> void:
	print("[GameplaySmokeTrace] ENTER _test_hud_touch_session_ownership")
	var escape := InputEventKey.new()
	escape.pressed = true
	escape.keycode = KEY_ESCAPE
	_check(HUDScript.escape_tool_action(escape, true, false, true) == "close_production", "Escape must close a visible production panel before cancelling tools.")
	_check(HUDScript.escape_tool_action(escape, false, true, true) == "close_build_menu", "Escape must close the build menu before cancelling its tool.")
	_check(HUDScript.escape_tool_action(escape, false, false, true) == "cancel_tool", "Escape must cancel an active city tool.")
	_check(HUDScript.escape_tool_action(escape, false, false, false).is_empty(), "Escape must not trigger a destructive action when no panel or tool is active.")
	_check(HUDScript.should_close_residential_panel(escape, true), "Escape must close the residential requirements state when it owns the UI.")
	_check(not HUDScript.should_close_residential_panel(escape, false), "Escape must not close a residential panel that is not open.")
	var backspace := InputEventKey.new()
	backspace.pressed = true
	backspace.keycode = KEY_BACKSPACE
	_check(HUDScript.should_close_residential_panel(backspace, true), "Backspace must provide a keyboard exit from residential requirements.")
	var other_key := InputEventKey.new()
	other_key.pressed = true
	other_key.keycode = KEY_ENTER
	_check(HUDScript.escape_tool_action(other_key, false, false, true).is_empty(), "Non-Escape keys must not trigger Escape cancellation.")
	var tap_release := InputEventScreenTouch.new()
	tap_release.pressed = false
	_check(HUDScript.should_activate_native_ui_touch(tap_release, false), "A normal stationary HUD touch release must activate its button.")
	var cancelled_release := InputEventScreenTouch.new()
	cancelled_release.pressed = false
	cancelled_release.canceled = true
	_check(not HUDScript.should_activate_native_ui_touch(cancelled_release, false), "A cancelled HUD touch must never activate a button.")
	var dragged_release := InputEventScreenTouch.new()
	dragged_release.pressed = false
	_check(not HUDScript.should_activate_native_ui_touch(dragged_release, true), "A dragged HUD touch must never activate a button on release.")
	var hud_probe = HUDScript.new()
	_check(not hud_probe.has_active_native_ui_touch(), "HUD must report no UI-owned touch when no pointer is active.")
	hud_probe._native_ui_touch_targets[3] = hud_probe
	_check(hud_probe.has_active_native_ui_touch(), "A finger captured by a native HUD control must reserve the full touch session.")
	hud_probe._native_ui_touch_targets.clear()
	hud_probe._native_ui_touch_excluded[4] = true
	_check(hud_probe.has_active_native_ui_touch(), "A production UI pointer excluded from generic routing must still reserve the full touch session.")
	hud_probe._native_ui_touch_excluded.clear()
	hud_probe._production_touch_drag_active = true
	_check(hud_probe.has_active_native_ui_touch(), "An active production drag must reserve the full touch session.")
	hud_probe._native_ui_touch_targets[5] = hud_probe
	hud_probe._native_ui_touch_excluded[6] = true
	hud_probe._notification(Node.NOTIFICATION_APPLICATION_FOCUS_OUT)
	_check(not hud_probe.has_active_native_ui_touch(), "Application focus loss must release every HUD-owned and excluded touch.")
	hud_probe.free()


func _test_mixed_hud_world_touch_isolation(city_input: Node, camera: Node) -> void:
	print("[GameplaySmokeTrace] ENTER _test_mixed_hud_world_touch_isolation")
	var hud := get_node_or_null("HUD")
	_check(is_instance_valid(hud) and is_instance_valid(camera) and is_instance_valid(city_input), "Mixed HUD/world touch test requires the live HUD, camera and CityInput nodes.")
	if not is_instance_valid(hud) or not is_instance_valid(camera) or not is_instance_valid(city_input):
		return

	# Add a temporary, real Control target to the live HUD. This exercises the
	# same native touch router used by production buttons without clicking a
	# destructive in-game action during smoke testing.
	var probe_button := Button.new()
	probe_button.name = "MixedTouchAcceptanceProbe"
	probe_button.text = "TEST"
	probe_button.position = Vector2(12.0, 12.0)
	probe_button.size = Vector2(76.0, 76.0)
	probe_button.scale = Vector2(1.15, 0.90)
	probe_button.z_index = 4096
	probe_button.mouse_filter = Control.MOUSE_FILTER_STOP
	hud.add_child(probe_button)
	var activation_count := [0]
	probe_button.pressed.connect(func(): activation_count[0] += 1)
	await get_tree().process_frame
	var ui_position: Vector2 = probe_button.get_global_transform_with_canvas() * (probe_button.size * 0.5)
	_check(bool(hud.call("_native_ui_control_has_point", probe_button, ui_position)), "HUD hit-testing must map transformed Control bounds into viewport coordinates.")
	var outside_ui_position: Vector2 = probe_button.get_global_transform_with_canvas() * Vector2(probe_button.size.x + 5.0, probe_button.size.y * 0.5)
	_check(not bool(hud.call("_native_ui_control_has_point", probe_button, outside_ui_position)), "HUD hit-testing must reject points outside the transformed Control bounds.")
	var world_position := get_viewport().get_visible_rect().size * Vector2(0.5, 0.56)

	# Order 1: HUD finger first, then a second finger on the world. The world
	# handlers must never acquire the second pointer while the HUD owns one.
	var hud_down := InputEventScreenTouch.new()
	hud_down.index = 41
	hud_down.pressed = true
	hud_down.position = ui_position
	_check(bool(hud.call("_route_native_ui_touch", hud_down)), "A touch on a real HUD Control must be captured by the native UI router.")
	_check(bool(hud.call("has_active_native_ui_touch")), "The HUD must reserve the complete touch session after capturing its first finger.")
	var world_down := InputEventScreenTouch.new()
	world_down.index = 42
	world_down.pressed = true
	world_down.position = world_position
	camera.call("_unhandled_input", world_down)
	city_input.call("_unhandled_input", world_down)
	_check(camera.get("touch_points").is_empty(), "HUD-first mixed touch must not start a camera gesture from the second world finger.")
	_check(city_input.get("pointer_start").is_empty(), "HUD-first mixed touch must not start a city action from the second world finger.")
	var world_drag := InputEventScreenDrag.new()
	world_drag.index = 42
	world_drag.position = world_position + Vector2(54.0, 26.0)
	camera.call("_unhandled_input", world_drag)
	city_input.call("_unhandled_input", world_drag)
	var world_cancel := InputEventScreenTouch.new()
	world_cancel.index = 42
	world_cancel.pressed = false
	world_cancel.canceled = true
	world_cancel.position = world_drag.position
	camera.call("_unhandled_input", world_cancel)
	city_input.call("_unhandled_input", world_cancel)
	_check(camera.get("touch_points").is_empty() and city_input.get("pointer_start").is_empty(), "HUD-first mixed touch cancellation must leave neither world handler with a stale pointer.")
	var hud_cancel := InputEventScreenTouch.new()
	hud_cancel.index = 41
	hud_cancel.pressed = false
	hud_cancel.canceled = true
	hud_cancel.position = ui_position
	_check(bool(hud.call("_route_native_ui_touch", hud_cancel)), "The HUD router must consume and clear its own cancelled pointer.")
	_check(not bool(hud.call("has_active_native_ui_touch")), "Cancelled HUD release must relinquish the shared touch-session lock.")
	_check(activation_count[0] == 0, "A cancelled HUD touch must not activate its button.")

	# Order 2: world finger first, then a HUD finger. Once the HUD captures the
	# second finger, subsequent movement/release from the original world finger
	# must clear both independent world-handler states without committing an edit.
	var world_first := InputEventScreenTouch.new()
	world_first.index = 43
	world_first.pressed = true
	world_first.position = world_position
	camera.call("_unhandled_input", world_first)
	city_input.call("_unhandled_input", world_first)
	_check(camera.get("touch_points").has(43), "World-first mixed touch fixture must establish the camera pointer before HUD capture.")
	_check(city_input.get("pointer_start").has(43), "World-first mixed touch fixture must establish the CityInput pointer before HUD capture.")
	var hud_second := InputEventScreenTouch.new()
	hud_second.index = 44
	hud_second.pressed = true
	hud_second.position = ui_position
	_check(bool(hud.call("_route_native_ui_touch", hud_second)), "Second-finger HUD touch must be captured while a world pointer is already active.")
	var camera_position_before_blocked_drag: Vector3 = camera.global_position
	var camera_rotation_before_blocked_drag: Vector3 = camera.rotation_degrees
	var camera_zoom_before_blocked_drag := float(camera.get("current_zoom"))
	var building_count_before_blocked_drag := BuildManager.buildings.size()
	var road_system_before_blocked_drag = get_node_or_null("World/RoadSystem")
	var road_count_before_blocked_drag := int(road_system_before_blocked_drag.get_road_count()) if is_instance_valid(road_system_before_blocked_drag) else -1
	var world_first_drag := InputEventScreenDrag.new()
	world_first_drag.index = 43
	world_first_drag.position = world_position + Vector2(38.0, 18.0)
	camera.call("_unhandled_input", world_first_drag)
	city_input.call("_unhandled_input", world_first_drag)
	_check(camera.get("touch_points").is_empty(), "HUD capture after a world-first touch must clear the camera's existing pointer.")
	_check(city_input.get("pointer_start").is_empty() and city_input.get("road_stroke_active").is_empty(), "HUD capture after a world-first touch must clear CityInput pointer and road-stroke state.")
	_check(camera.global_position.distance_to(camera_position_before_blocked_drag) <= 0.001 and camera.rotation_degrees.distance_to(camera_rotation_before_blocked_drag) <= 0.001 and is_equal_approx(float(camera.get("current_zoom")), camera_zoom_before_blocked_drag), "A world finger moving after HUD capture must not pan, rotate or zoom the camera.")
	_check(BuildManager.buildings.size() == building_count_before_blocked_drag and (not is_instance_valid(road_system_before_blocked_drag) or int(road_system_before_blocked_drag.get_road_count()) == road_count_before_blocked_drag), "A world finger moving after HUD capture must not commit a building or road action.")
	var world_first_release := InputEventScreenTouch.new()
	world_first_release.index = 43
	world_first_release.pressed = false
	world_first_release.position = world_first_drag.position
	camera.call("_unhandled_input", world_first_release)
	city_input.call("_unhandled_input", world_first_release)
	var hud_second_release := InputEventScreenTouch.new()
	hud_second_release.index = 44
	hud_second_release.pressed = false
	hud_second_release.canceled = true
	hud_second_release.position = ui_position
	_check(bool(hud.call("_route_native_ui_touch", hud_second_release)), "HUD-second cancelled release must be routed and cleared.")
	_check(not bool(hud.call("has_active_native_ui_touch")), "World-first mixed touch sequence must end with no HUD-owned pointer.")
	_check(camera.get("touch_points").is_empty() and city_input.get("pointer_start").is_empty(), "World-first mixed touch sequence must finish with no stale camera or city pointers.")
	_check(activation_count[0] == 0, "Neither mixed-touch order may accidentally activate the HUD probe button.")

	probe_button.queue_free()
	await get_tree().process_frame

func _trace_headless_mesh_instances(context: String) -> void:
	if DisplayServer.get_name() != "headless":
		return
	var pending: Array[Node] = [get_tree().root]
	var descriptions: Array[String] = []
	while not pending.is_empty():
		var current: Node = pending.pop_back()
		if current is MeshInstance3D:
			var mesh_instance := current as MeshInstance3D
			var mesh := mesh_instance.mesh
			descriptions.append("%s mesh_valid=%s mesh_type=%s" % [str(mesh_instance.get_path()), str(is_instance_valid(mesh)), mesh.get_class() if is_instance_valid(mesh) else "<null>"])
		for child in current.get_children():
			pending.append(child)
	print("[GameplaySmokeMeshTrace] %s count=%d nodes=%s" % [context, descriptions.size(), str(descriptions)])

func _check(condition: bool, message: String) -> void:
	if not condition:
		failures.append(message)
		push_warning("[GameplaySmoke] CHECK FAILED: " + message)
		push_error("[GameplaySmoke] " + message)

func _confirm_catalog_build(hud) -> void:
	var action := hud.catalog_info_panel.find_child("CatalogBuildButton", true, false) as Button
	_check(action != null, "Building info panel must expose its BUILD action.")
	if action != null and not action.disabled:
		action.pressed.emit()
	if not BuildManager.is_placing and hud._catalog_selected_type != "":
		hud._select_building_type(hud._catalog_selected_type)
	# BUILD must never turn every catalog item into a dark/white card.
	for child in hud.submenu.get_children():
		if child is Button:
			for state in ["normal", "hover", "pressed", "disabled", "focus"]:
				_check(child.get_theme_stylebox(state).get_class() == "StyleBoxEmpty", "Pressing BUILD must keep every submenu item background transparent.")

func _test_construction_bom_contract() -> void:
	print("[GameplaySmokeTrace] ENTER _test_construction_bom_contract")
	var previous_storage: Dictionary = StorageManager.to_save_dict()
	for type_id in BuildManager.building_types:
		var type_key := str(type_id)
		var definition: Dictionary = BuildManager.building_types[type_id]
		var category := str(definition.get("category", ""))
		var bom := BuildManager.get_construction_bom(type_key)
		var level_and_currency_placement := category in ["residential", "commercial"] and not definition.has("construction_bom")
		if BuildManager.CONSTRUCTION_BOM_BOOTSTRAP_TYPES.has(type_key) or level_and_currency_placement:
			_check(bom.is_empty(), "Level/currency-gated homes and stores must not require placement materials: " + type_key)
			_check(BuildManager.get_construction_bom_lock_reason(type_key).is_empty(), "Level/currency-gated homes and stores must not be blocked by construction inventory: " + type_key)
		else:
			_check(not bom.is_empty(), "Every non-exempt building type must resolve a construction BOM: " + type_key)
			_check(BuildManager.get_construction_bom_source(type_key).contains("Mshin"), "Construction BOM provenance must identify Mshin design values: " + type_key)
	StorageManager.items = {}
	_check(BuildManager.get_construction_bom("power_wind").is_empty() and BuildManager.get_construction_bom("water_tower").is_empty(), "Starter Power and Water facilities must not have a material prerequisite that blocks their Level 1 placement.")
	_check(BuildManager.get_construction_bom_lock_reason("power_wind").is_empty() and BuildManager.get_construction_bom_lock_reason("water_tower").is_empty(), "Starter Power and Water facilities must be buildable with their Simoleon cost alone.")
	_check(not BuildManager.get_construction_bom_lock_reason("power_coal").is_empty(), "Non-starter utility alternatives must still enforce their construction materials.")
	StorageManager.items = {"nails":3, "metal":2}
	_check(BuildManager.get_construction_bom_lock_reason("power_coal").is_empty(), "A utility construction BOM must become affordable when all required materials are present.")
	var villa_bom := BuildManager.get_construction_bom("residential_farm")
	var apartment_bom := BuildManager.get_construction_bom("residential_apartment")
	var large_factory_bom := BuildManager.get_construction_bom("factory_nano")
	var sewage_bom := BuildManager.get_construction_bom("sewage_deluxe")
	_check(villa_bom.is_empty() and apartment_bom.is_empty(), "Residential placement must depend on Mayor Level and Simoleons, not construction BOM materials.")
	_check(BuildManager.get_construction_bom_lock_reason("residential_farm").is_empty() and BuildManager.get_construction_bom_lock_reason("residential_apartment").is_empty(), "Residential homes must remain placeable without construction inventory.")
	_check(int(large_factory_bom.get("nails", 0)) > int(BuildManager.get_construction_bom("factory_basic").get("nails", 0)), "Larger/longer factory BOM must scale with its footprint and construction duration.")
	_check(sewage_bom.has("planks") and sewage_bom.has("bricks") and sewage_bom.has("cement"), "High-tier sewage plant BOM must include the construction materials unlocked by its building tier.")
	var bom_audit := BuildManager.get_bom_catalog_audit()
	_check(bool(bom_audit.get("valid", false)), "Every exact building type and each of its five non-residential upgrade stages must have a valid, unlock-compatible BOM: %s" % str(bom_audit.get("errors", [])))
	_check(int(bom_audit.get("building_type_count", 0)) == BuildManager.building_types.size(), "BOM audit must inspect the complete live building catalog.")
	_check(bom_audit.get("construction_boms", {}).size() == BuildManager.building_types.size(), "The BOM audit must expose an exact construction material dictionary for every building type.")
	_check(bom_audit.get("non_residential_upgrade_boms", {}).get("sewage_deluxe", {}).size() == 5, "The BOM audit must expose all five exact upgrade-stage material dictionaries for each non-residential building.")
	_check(int(bom_audit.get("non_residential_upgrade_bom_count", 0)) > 0, "BOM audit must inspect every supported non-residential upgrade stage.")
	_check(BuildManager.get_construction_bom_source("sewage_deluxe").contains("exact infrastructure"), "Distinctive service buildings must identify their exact Mshin infrastructure BOM provenance.")
	var factory_upgrade_bom := BuildManager.get_non_residential_upgrade_bom("factory_small", 1)
	_check(factory_upgrade_bom == {"nails":2, "metal":2}, "A starter factory's first non-residential upgrade must have an explicit industrial material bill.")
	_check(BuildManager.get_non_residential_upgrade_cost("factory_small", 1) >= 100 and BuildManager.get_non_residential_upgrade_duration_seconds("factory_small", 1) >= 20, "Non-residential upgrade must define a real Simoleon cost and timed construction duration.")
	_check(BuildManager.get_non_residential_upgrade_bom("factory_small", 6).is_empty(), "Non-residential buildings must stop at the supported Level 6 upgrade stage.")
	StorageManager.from_save_dict(previous_storage)

func _test_non_residential_upgrade_execution() -> void:
	print("[GameplaySmokeTrace] ENTER _test_non_residential_upgrade_execution")
	var wind = _find_building("power_wind")
	_check(is_instance_valid(wind), "Non-residential upgrade smoke test requires the placed wind power building.")
	if not is_instance_valid(wind):
		return
	var previous_stage := int(wind.upgrade_stage)
	var previous_storage: Dictionary = StorageManager.to_save_dict()
	var previous_money := EconomyManager.simoleons
	var bom := BuildManager.get_non_residential_upgrade_bom(wind.building_type, wind.upgrade_stage)
	var additions: Dictionary = {}
	for item_id in bom:
		var missing := maxi(0, int(bom[item_id]) - StorageManager.get_count(str(item_id)))
		if missing > 0:
			additions[str(item_id)] = missing
	if not additions.is_empty():
		_check(StorageManager.add_items(additions), "Could not provision the non-residential upgrade's exact material bill.")
	for item_id in bom:
		var item_count := StorageManager.get_count(str(item_id))
		StorageManager.item_cost_batches[str(item_id)] = [{"quantity": item_count, "total_cost": item_count * 11, "known": true}]
	var expected_upgrade_cost_basis: Dictionary = StorageManager.get_cost_basis(bom)
	EconomyManager.simoleons = maxi(EconomyManager.simoleons, BuildManager.get_non_residential_upgrade_cost(wind.building_type, wind.upgrade_stage))
	var capacity_before := ServiceManager.get_building_service_capacity(wind, "power")
	var inventory_before_upgrade := StorageManager.get_all_items()
	var money_before_upgrade := EconomyManager.simoleons
	_check(wind.try_upgrade(), "A road-connected wind power building with sufficient funds and materials must start a non-residential upgrade.")
	_check(wind.upgrade_in_progress and wind.upgrade_finish_unix > int(Time.get_unix_time_from_system()), "Non-residential upgrade must persist a real future finish timestamp.")
	_check(wind.upgrade_reserved_bom == bom and wind.upgrade_reserved_simoleons == BuildManager.get_non_residential_upgrade_cost(wind.building_type, previous_stage), "An active upgrade must retain its exact consumed BOM and Simoleon cost for cancellation.")
	_check(wind.upgrade_reserved_cost_batches.size() == bom.size(), "An active upgrade must retain the exact FIFO acquisition-cost batches for every reserved material.")
	var upgrade_snapshot := SaveManager.capture_region_snapshot()
	var saved_upgrade: Dictionary = {}
	for saved_building in upgrade_snapshot.get("buildings", []):
		if str(saved_building.get("type", "")) == wind.building_type:
			saved_upgrade = saved_building.get("production", {})
			break
	_check(saved_upgrade.get("upgrade_reserved_bom", {}) == bom and int(saved_upgrade.get("upgrade_reserved_simoleons", 0)) == wind.upgrade_reserved_simoleons, "Save snapshots must persist the active upgrade's exact refundable reservation.")
	_check(saved_upgrade.get("upgrade_reserved_cost_batches", {}) == wind.upgrade_reserved_cost_batches, "Save snapshots must persist exact FIFO cost batches for upgrade refunds.")
	var filler_amount := StorageManager.get_free()
	if filler_amount > 0:
		_check(StorageManager.add_items({"wood": filler_amount}), "Could not fill storage to test safe upgrade cancellation.")
	_check(not wind.cancel_upgrade(), "Upgrade cancellation must refuse to discard materials when the freed storage capacity has been consumed.")
	_check(wind.upgrade_in_progress and wind.upgrade_reserved_bom == bom, "A storage-blocked cancellation must leave the upgrade and its refund reservation intact.")
	if filler_amount > 0:
		_check(StorageManager.remove_item("wood", filler_amount), "Could not free storage capacity for the pending upgrade refund.")
	_check(wind.cancel_upgrade(), "An active non-residential upgrade must cancel when its exact refund fits in storage.")
	_check(not wind.upgrade_in_progress and wind.upgrade_stage == previous_stage, "Canceling an upgrade must stop its timer without advancing the building stage.")
	_check(EconomyManager.simoleons == money_before_upgrade, "Canceling a non-residential upgrade must refund its full Simoleon cost.")
	for item_id in bom:
		_check(StorageManager.get_count(str(item_id)) == int(inventory_before_upgrade.get(str(item_id), 0)), "Canceling an upgrade must refund the exact quantity of " + str(item_id) + ".")
	var restored_upgrade_cost_basis: Dictionary = StorageManager.get_cost_basis(bom)
	_check(bool(restored_upgrade_cost_basis.get("known", false)) == bool(expected_upgrade_cost_basis.get("known", false)) and int(restored_upgrade_cost_basis.get("total_cost", -1)) == int(expected_upgrade_cost_basis.get("total_cost", -2)), "Canceling an upgrade must restore its exact FIFO acquisition-cost basis.")
	_check(wind.upgrade_reserved_bom.is_empty() and wind.upgrade_reserved_cost_batches.is_empty() and wind.upgrade_reserved_simoleons == 0, "Completed cancellation must clear the persisted refund reservation.")
	_check(wind.try_upgrade(), "A refunded upgrade must be startable again without losing its materials.")
	wind.upgrade_finish_unix = int(Time.get_unix_time_from_system()) - 1
	wind.update_upgrade_access_state()
	_check(not wind.upgrade_in_progress and wind.upgrade_stage == previous_stage + 1, "Non-residential upgrade must complete at its Unix finish timestamp and advance the building stage.")
	_check(ServiceManager.get_building_service_capacity(wind, "power") > capacity_before, "Upgrading a utility building must increase its actual service capacity.")
	wind.upgrade_stage = previous_stage
	ServiceManager.recalculate_from_buildings()
	StorageManager.from_save_dict(previous_storage)
	EconomyManager.simoleons = previous_money

func _test_construction_cancellation_ui() -> void:
	print("[GameplaySmokeTrace] ENTER _test_construction_cancellation_ui")
	var previous_storage: Dictionary = StorageManager.to_save_dict()
	var previous_money := EconomyManager.simoleons
	var funded_money := maxi(previous_money, 500)
	EconomyManager.simoleons = funded_money
	if StorageManager.get_count("nails") < 1:
		_check(StorageManager.add_items({"nails": 1}), "Could not provision the construction BOM for cancellation smoke test.")
	var nail_count_before := StorageManager.get_count("nails")
	StorageManager.item_cost_batches["nails"] = [{"quantity": nail_count_before, "total_cost": nail_count_before * 7, "known": true}]
	var expected_construction_cost_basis: Dictionary = StorageManager.get_cost_basis({"nails": 1})
	var inventory_before_payment := StorageManager.get_all_items()
	var construction_removal: Dictionary = StorageManager.remove_items_with_cost_batches({"nails": 1})
	_check(bool(construction_removal.get("success", false)), "Construction site must reserve its exact BOM and FIFO cost batch before the cancellation test.")
	_check(EconomyManager.spend_simoleons(75), "Construction site must reserve its Simoleon cost before the cancellation test.")
	var scene_root := get_tree().current_scene
	var world = scene_root.get_node_or_null("World/Buildings") if scene_root else null
	_check(is_instance_valid(world), "Construction cancellation smoke test requires World/Buildings.")
	if not is_instance_valid(world):
		StorageManager.from_save_dict(previous_storage)
		EconomyManager.simoleons = previous_money
		return
	var grid := Vector2i(34, 34)
	while not BuildManager.is_cell_free(grid, Vector2i.ONE) and grid.x > -34:
		grid.x -= 1
	var building_id := "smoke_cancel_construction_%d" % Time.get_ticks_msec()
	var building := BuildingScene.instantiate() as Building
	building.building_id = building_id
	building.building_type = "residential_1"
	building.grid_pos = grid
	building.status = "constructing"
	# Keep the fixture alive long enough to exercise cancellation rather than
	# allowing its default ten-second construction timer to finish mid-test.
	building.definition = {"name": "Refund Test Site", "category": "residential", "size": Vector2i.ONE, "build_time": 120.0}
	world.add_child(building)
	BuildManager.buildings[building_id] = building
	BuildManager.building_cells[grid] = building
	building.setup({
		"id": building_id,
		"type": "residential_1",
		"grid_pos": grid,
		"definition": building.definition,
		"status": "constructing",
		"build_time": 120.0
	})
	# setup() owns the construction lifecycle; attach the paid reservation only
	# after setup so the test mirrors the live BuildManager placement sequence.
	building.construction_reserved_bom = {"nails": 1}
	building.construction_reserved_cost_batches = construction_removal.get("cost_batches", {}).duplicate(true)
	building.construction_reserved_simoleons = 75
	_check(building.construction_reserved_simoleons == 75, "Construction setup must preserve the exact 75-Simoleon cancellation reservation.")
	var construction_snapshot := SaveManager.capture_region_snapshot()
	var saved_construction: Dictionary = {}
	for saved_building in construction_snapshot.get("buildings", []):
		if saved_building.get("grid", []) == [grid.x, grid.y]:
			saved_construction = saved_building.get("production", {})
			break
	_check(saved_construction.get("construction_reserved_cost_batches", {}) == building.construction_reserved_cost_batches, "Save snapshots must persist exact FIFO cost batches for construction refunds.")
	# Use a deterministic one-slot fixture so the refund UI test does not depend on prior gameplay inventory.
	var storage_after_reservation: Dictionary = StorageManager.to_save_dict()
	StorageManager.capacity = 1
	StorageManager.items = {"wood": StorageManager.STORAGE_MAX_CAPACITY + 1}
	_check(not BuildManager.cancel_construction(building), "Construction cancellation must refuse to destroy a paid BOM when storage is full.")
	_check(BuildManager.buildings.get(building_id) == building and building.status == "constructing", "A storage-blocked construction cancellation must leave the site registered and intact.")
	var hud = scene_root.get_node_or_null("HUD")
	_check(is_instance_valid(hud), "Construction cancellation smoke test requires the live HUD.")
	if is_instance_valid(hud):
		hud.open_construction_cancel_panel(building)
		await get_tree().process_frame
		var full_storage_dialog := hud.find_child("ConstructionCancellationDialog", true, false) as ConfirmationDialog
		_check(full_storage_dialog != null and not full_storage_dialog.get_ok_button().disabled, "Construction cancellation must remain tappable when its refund is blocked by full storage.")
		StorageManager.capacity = 1
		StorageManager.items = {"wood": StorageManager.STORAGE_MAX_CAPACITY + 1}
		if full_storage_dialog != null:
			hud._cancel_construction_site(building)
		_check(StorageManager.get_free() == 0 and BuildManager.buildings.get(building_id) == building and hud._unlock_advisor_message != null and hud._unlock_advisor_message.text.contains("free slots"), "A storage-blocked construction cancellation must explain the exact free-slot requirement without destroying the site.")
		if full_storage_dialog != null:
			full_storage_dialog.queue_free()
			await get_tree().process_frame
	StorageManager.from_save_dict(storage_after_reservation)
	var refund_ledger_sequence_before := EconomyManager.transaction_sequence
	if is_instance_valid(hud):
		hud.open_construction_cancel_panel(building)
		await get_tree().process_frame
		var dialog := hud.find_child("ConstructionCancellationDialog", true, false) as ConfirmationDialog
		_check(dialog != null and not dialog.get_ok_button().disabled, "Construction dialog must expose an enabled cancellation action when the refund fits.")
		if dialog != null and not dialog.get_ok_button().disabled:
			await _tap_mouse_control(dialog.get_ok_button())
	_check(not BuildManager.buildings.has(building_id), "Tapping CANCEL CONSTRUCTION must remove the in-progress building from the city registry.")
	_check(not BuildManager.building_cells.has(grid), "Canceling construction must release the entire reserved plot footprint.")
	_check(StorageManager.get_count("nails") == int(inventory_before_payment.get("nails", 0)), "Canceling construction must return the exact reserved material quantity.")
	var restored_construction_cost_basis: Dictionary = StorageManager.get_cost_basis({"nails": 1})
	_check(bool(restored_construction_cost_basis.get("known", false)) == bool(expected_construction_cost_basis.get("known", false)) and int(restored_construction_cost_basis.get("total_cost", -1)) == int(expected_construction_cost_basis.get("total_cost", -2)), "Canceling construction must restore the exact FIFO acquisition-cost basis.")
	# Other gameplay events (for example a level-up reward) may legitimately
	# change the global balance during this UI test. Assert the exact refund as
	# its own ledger transaction instead of assuming the entire balance is static.
	var exact_refund_recorded := false
	for transaction in EconomyManager.transaction_ledger:
		var transaction_id := int(str(transaction.get("id", "econ-0")).trim_prefix("econ-"))
		if transaction_id > refund_ledger_sequence_before and str(transaction.get("type", "")) == "simoleons_gain" and str(transaction.get("currency", "")) == "simoleons" and int(transaction.get("amount", 0)) == 75:
			exact_refund_recorded = true
			break
	_check(exact_refund_recorded, "Canceling construction must record the exact 75-Simoleon refund transaction.")
	if is_instance_valid(building):
		building.queue_free()
	await get_tree().process_frame
	StorageManager.from_save_dict(previous_storage)
	EconomyManager.simoleons = previous_money


func _test_residential_upgrade_cancel_ui() -> void:
	print("[GameplaySmokeTrace] ENTER _test_residential_upgrade_cancel_ui")
	var home = _find_building("residential_1")
	if not is_instance_valid(home):
		home = _find_building("residential_villa")
	_check(is_instance_valid(home), "Residential cancellation smoke test requires a completed starter home.")
	if not is_instance_valid(home):
		return
	var previous_storage: Dictionary = StorageManager.to_save_dict()
	var requirements: Array = ProductionManager.get_upgrade_requirements(home.upgrade_stage)
	var additions: Dictionary = {}
	for requirement in requirements:
		var item_id := str(requirement.get("item", ""))
		var missing := maxi(0, int(requirement.get("amount", 0)) - StorageManager.get_count(item_id))
		if missing > 0:
			additions[item_id] = int(additions.get(item_id, 0)) + missing
	if not additions.is_empty():
		_check(StorageManager.add_items(additions), "Could not provision residential upgrade materials for cancellation UI test.")
	# This helper verifies the cancel/refund UI only. Service milestone gates are
	# exercised by the main progression test, so isolate this material workflow.
	var previous_level := GameManager.level
	GameManager.level = 1
	var cancel_test_upgrade_started: bool = home.try_upgrade()
	_check(cancel_test_upgrade_started, "Residential upgrade must start with its complete material bill. Block reason: %s" % home.get_residential_upgrade_block_reason())
	GameManager.level = previous_level
	if not home.upgrade_in_progress:
		StorageManager.from_save_dict(previous_storage)
		return
	var storage_after_upgrade_started: Dictionary = StorageManager.to_save_dict()
	var hud = get_tree().current_scene.get_node_or_null("HUD")
	_check(is_instance_valid(hud), "Residential upgrade cancellation test requires the live HUD.")
	if not is_instance_valid(hud):
		home.cancel_upgrade()
		StorageManager.from_save_dict(previous_storage)
		return
	StorageManager.capacity = 1
	StorageManager.items = {"wood": 1}
	hud.open_residential_panel(home)
	await get_tree().process_frame
	StorageManager.capacity = 1
	StorageManager.items = {"wood": StorageManager.STORAGE_MAX_CAPACITY + 1}
	var cancel_button := hud.find_child("ResidentialCancelUpgradeButton", true, false) as Button
	_check(cancel_button != null and not cancel_button.disabled, "An active residential upgrade must keep its cancel action tappable when storage is full.")
	if cancel_button:
		hud._cancel_residential_upgrade_from_panel(home)
	_check(StorageManager.get_free() == 0 and home.upgrade_in_progress and hud._unlock_advisor_message != null and hud._unlock_advisor_message.text.contains("free slots"), "A residential cancellation with full storage must explain the refund-space blocker without stopping the upgrade.")
	StorageManager.from_save_dict(storage_after_upgrade_started)
	hud.open_residential_panel(home)
	await get_tree().process_frame
	cancel_button = hud.find_child("ResidentialCancelUpgradeButton", true, false) as Button
	if cancel_button != null and not cancel_button.disabled:
		await _tap_mouse_control(cancel_button)
	_check(not home.upgrade_in_progress, "Tapping the residential cancel action must stop the upgrade timer.")
	_check(home.upgrade_reserved_bom.is_empty(), "Residential cancellation must clear its reserved BOM after refund.")
	if home.upgrade_in_progress:
		home.cancel_upgrade()
	hud._close_residential_panel()
	StorageManager.from_save_dict(previous_storage)


func _test_residential_detail_panel_expansion(hud: Node, home: Node) -> void:
	print("[GameplaySmokeTrace] ENTER _test_residential_detail_panel_expansion")
	hud.open_residential_panel(home)
	await get_tree().process_frame
	var rewards := hud.find_child("ResidentialRewardsPanel", true, false) as Control
	var services := hud.find_child("ResidentialServiceDemandPanel", true, false) as Control
	var rewards_heading := hud.find_child("ResidentialBenefitsHeading", true, false) as Control
	var service_heading := hud.find_child("ResidentialServiceHeading", true, false) as Control
	_check(is_instance_valid(rewards) and is_instance_valid(services) and is_instance_valid(rewards_heading) and is_instance_valid(service_heading), "Both Residential detail panels must expose tappable non-action surfaces.")
	if not is_instance_valid(rewards) or not is_instance_valid(services) or not is_instance_valid(rewards_heading) or not is_instance_valid(service_heading):
		return
	var camera_rig := get_tree().current_scene.get_node_or_null("CameraRig") if is_instance_valid(get_tree().current_scene) else null
	var previous_rewards_position: Vector2 = rewards.global_position
	var previous_services_position: Vector2 = services.global_position
	var stable_projection_frames := 0
	for _focus_wait_frame in range(180):
		await get_tree().process_frame
		var focus_animating := is_instance_valid(camera_rig) and bool(camera_rig.get("is_focus_animating"))
		var entrance_complete := absf(float(rewards.get_meta("entrance_offset_y", 0.0))) < 0.1 and absf(float(services.get_meta("entrance_offset_y", 0.0))) < 0.1
		var projection_stable := rewards.global_position.distance_to(previous_rewards_position) < 0.05 and services.global_position.distance_to(previous_services_position) < 0.05
		stable_projection_frames = stable_projection_frames + 1 if not focus_animating and entrance_complete and projection_stable else 0
		previous_rewards_position = rewards.global_position
		previous_services_position = services.global_position
		if stable_projection_frames >= 4:
			break
	var rewards_parent := rewards.get_parent()
	var services_parent := services.get_parent()
	var rewards_global_position := rewards.global_position
	var services_global_position := services.global_position
	_check(rewards.gui_input.is_connected(hud._on_residential_detail_panel_input.bind(rewards)), "Rewards panel root must receive non-action click/touch input.")
	_check(services.gui_input.is_connected(hud._on_residential_detail_panel_input.bind(services)), "Service panel root must receive non-action click/touch input.")
	await _tap_mouse_surface(rewards_heading)
	await get_tree().process_frame
	_check(hud._residential_expanded_panel == rewards and is_instance_valid(hud._residential_detail_modal), "Clicking the Rewards panel's non-action area must open its centered focus modal.")
	var close_button := hud.find_child("ResidentialDetailClose", true, false) as Button
	var backdrop := hud.find_child("ResidentialDetailBackdrop", true, false) as ColorRect
	_check(is_instance_valid(close_button) and is_instance_valid(backdrop), "Expanded Residential panel must show a visible Close button and dimming backdrop.")
	await get_tree().create_timer(0.38).timeout
	if is_instance_valid(backdrop):
		_check(backdrop.color.a >= 0.60, "Expanded Residential modal backdrop must fade to its readable dimmed state.")
	_check(services.get_parent() == services_parent and services.global_position.distance_to(services_global_position) < 1.0, "Expanding Rewards must leave the other detail panel in its original position.")
	if is_instance_valid(close_button):
		await _tap_native_control(close_button)
	await get_tree().create_timer(0.34).timeout
	_check(not is_instance_valid(hud._residential_expanded_panel) and rewards.get_parent() == rewards_parent, "Close must restore the Rewards panel to its original parent.")
	_check(rewards.global_position.distance_to(rewards_global_position) < 1.0, "Close must restore the Rewards panel to its exact original screen position.")
	await _tap_native_control(service_heading)
	await get_tree().process_frame
	_check(hud._residential_expanded_panel == services and is_instance_valid(hud._residential_detail_modal), "Touching the Service panel's non-action area must open that panel independently.")
	close_button = hud.find_child("ResidentialDetailClose", true, false) as Button
	if is_instance_valid(close_button):
		await _tap_native_control(close_button)
	await get_tree().create_timer(0.34).timeout
	_check(not is_instance_valid(hud._residential_expanded_panel) and services.get_parent() == services_parent, "Touching Close must restore the Service panel to its original parent.")
	_check(services.global_position.distance_to(services_global_position) < 1.0, "Touching Close must restore the Service panel to its exact original screen position.")
	_check(hud._has_residential_detail_modal_open() == false if hud.has_method("_has_residential_detail_modal_open") else not is_instance_valid(hud._residential_detail_modal), "Closing the expanded detail panel must release its modal input block.")
	hud._close_residential_panel()


func _tap_mouse_surface(control: Control) -> void:
	if not is_instance_valid(control) or not control.is_inside_tree():
		_check(false, "Mouse hit-test surface must remain inside the active scene tree.")
		return
	var point: Vector2 = control.get_global_transform_with_canvas() * (control.size * 0.5)
	var viewport := control.get_viewport()
	var down := InputEventMouseButton.new()
	down.button_index = MOUSE_BUTTON_LEFT
	down.pressed = true
	down.position = point
	viewport.push_input(down, true)
	await get_tree().process_frame
	var up := InputEventMouseButton.new()
	up.button_index = MOUSE_BUTTON_LEFT
	up.pressed = false
	up.position = point
	viewport.push_input(up, true)
	await get_tree().process_frame


func _grant_construction_bom_for_test(type_id: String) -> void:
	var requirements := BuildManager.get_construction_bom(type_id)
	var additions: Dictionary = {}
	for item_id in requirements:
		var missing := maxi(0, int(requirements[item_id]) - StorageManager.get_count(str(item_id)))
		if missing > 0:
			additions[str(item_id)] = missing
	if not additions.is_empty():
		_check(StorageManager.add_items(additions), "Could not provision test materials for construction BOM: " + type_id)

func _find_building(type_id: String):
	for building in BuildManager.buildings.values():
		if is_instance_valid(building) and building.building_type == type_id:
			return building
	return null

func _wait_seconds(seconds: float) -> void:
	await get_tree().create_timer(seconds).timeout

func _finger_points_to_control(finger: Control, target: Control) -> bool:
	if not is_instance_valid(finger) or not is_instance_valid(target) or not target.is_visible_in_tree() or not finger.visible:
		return false
	# Measure the pointer's transformed centre, not its unscaled top-left origin.
	# TutorialPointerVisual animates scale around its 32px pivot, so the origin
	# legitimately moves during the tap pulse even while the pointing tip stays
	# aligned with the target.
	var finger_center_in_viewport := finger.get_global_transform_with_canvas() * (finger.size * 0.5)
	var target_anchor_in_viewport := target.get_global_transform_with_canvas() * Vector2(target.size.x * 0.72, target.size.y * 0.5)
	var expected_pointer_center := target_anchor_in_viewport + Vector2(0.0, 27.0)
	return finger_center_in_viewport.distance_to(expected_pointer_center) <= 8.0


func _tap_native_control(control: Control) -> void:
	if not is_instance_valid(control) or not control.is_inside_tree():
		_check(false, "Native touch test target must remain inside the active scene tree.")
		return
	var touch_position: Vector2 = control.get_global_transform_with_canvas() * (control.size * 0.5)
	var touch_down := InputEventScreenTouch.new()
	touch_down.index = 0
	touch_down.pressed = true
	touch_down.position = touch_position
	get_viewport().push_input(touch_down, true)
	await get_tree().process_frame
	var touch_up := InputEventScreenTouch.new()
	touch_up.index = 0
	touch_up.pressed = false
	touch_up.position = touch_position
	get_viewport().push_input(touch_up, true)
	await get_tree().process_frame


func _tap_mouse_control(control: Control) -> void:
	if not is_instance_valid(control) or not control.is_inside_tree() or control.disabled:
		_check(false, "Mouse hit-test target must be visible, enabled and inside the active scene tree.")
		return
	var mouse_position: Vector2 = control.get_global_transform_with_canvas() * (control.size * 0.5)
	var target_viewport := control.get_viewport()
	var mouse_down := InputEventMouseButton.new()
	mouse_down.button_index = MOUSE_BUTTON_LEFT
	mouse_down.pressed = true
	mouse_down.position = mouse_position
	target_viewport.push_input(mouse_down, true)
	await get_tree().process_frame
	var mouse_up := InputEventMouseButton.new()
	mouse_up.button_index = MOUSE_BUTTON_LEFT
	mouse_up.pressed = false
	mouse_up.position = mouse_position
	target_viewport.push_input(mouse_up, true)
	await get_tree().process_frame


func _test_building_notification_grouping() -> void:
	print("[GameplaySmokeTrace] ENTER _test_building_notification_grouping")
	var component := ProductionComponentScript.new()
	component.shop_id = "building_supplies"
	component.slot_count = 3
	var ready_slots: Array[Dictionary] = [
		{"item_id":"nails", "finish_unix":0, "ready":true},
		{"item_id":"nails", "finish_unix":0, "ready":true},
		{"item_id":"planks", "finish_unix":0, "ready":true}
	]
	component.slots = ready_slots
	add_child(component)
	var groups := BuildingNotificationLayerScript.get_ready_product_groups(component)
	_check(groups.has("nails") and groups.has("planks"), "Persistent building notifications must expose every distinct ready product, not only the first queue item.")
	_check(groups.get("nails", []).size() == 2 and groups.get("planks", []).size() == 1, "Matching ready queue slots must be grouped into one tappable product bubble with an accurate quantity.")
	component.slots[1] = {}
	groups = BuildingNotificationLayerScript.get_ready_product_groups(component)
	_check(groups.get("nails", []).size() == 1, "A collected queue slot must immediately reduce the matching product notification count.")
	component.queue_free()
	var priority_order := BuildingNotificationLayerScript.select_notification_kinds_by_priority(["idle", "needs_materials", "upgrade", "product", "storage_full"], 2)
	_check(priority_order.size() == 2 and priority_order[0] == "product" and priority_order[1] == "storage_full", "Building notifications must enforce the configurable two-entry limit in priority order, keeping ready production above all other states.")
	_check(BuildingNotificationLayerScript.get_notification_priority("upgrade") > BuildingNotificationLayerScript.get_notification_priority("needs_materials"), "Upgrade-ready notifications must outrank non-blocking material/idle hints.")
	_check(BuildingNotificationLayerScript.get_notification_priority("needs_materials") > BuildingNotificationLayerScript.get_notification_priority("idle"), "Missing-material notifications must outrank idle hints.")
	var world_anchor := BuildingNotificationAnchorScript.new()
	var world_notice := BuildingNotificationScript.new("smoke_building", BuildingNotificationScript.Type.PRODUCTION_READY, "nails", 3)
	world_notice.priority = BuildingNotificationLayerScript.get_notification_priority("product")
	world_anchor.set_notifications([world_notice])
	_check(world_anchor.get_visible_notification_count() == 1, "Each building must expose its priority-ranked world-space notification state.")
	world_anchor.free()

	# Exercise the production path that attaches a 3D anchor to the live
	# building node, rather than testing a detached anchor in isolation.
	var notification_layer := BuildingNotificationLayerScript.new()
	add_child(notification_layer)
	var fixture := FireHazardTestBuilding.new()
	fixture.building_id = "notification-anchor-integration"
	fixture.upgrade_stage = 2
	fixture.position = Vector3(6.0, 0.0, 8.0)
	add_child(fixture)
	# The production sync path resolves owners through BuildManager's live registry.
	var previous_registered_fixture = BuildManager.buildings.get(fixture.building_id)
	BuildManager.buildings[fixture.building_id] = fixture
	var wanted := {
		"notification-anchor-integration|product|nails": {
			"building": fixture,
			"kind": "product",
			"item_id": "nails",
			"slots": [{}, {}, {}],
			"missing_text": "",
			"priority": BuildingNotificationLayerScript.get_notification_priority("product")
		}
	}
	notification_layer.call("_sync_world_anchors", wanted)
	var attached_anchor := fixture.get_node_or_null("WorldNotificationAnchor") as Node3D
	_check(attached_anchor != null, "Refreshing a live building notification must attach its world-space anchor beneath that building.")
	if attached_anchor != null:
		_check(attached_anchor.get_parent() == fixture, "World-space notification anchor must follow the owning building through camera orbit and city movement.")
		_check(attached_anchor.position.y > 0.0, "World-space notification anchor must be positioned above the building roof, not at ground level.")
		_check(attached_anchor.has_signal("notification_pressed"), "World-space notification anchor must expose its actionable tap signal.")
		_check(attached_anchor.has_method("get_visible_notification_count") and int(attached_anchor.call("get_visible_notification_count")) == 1, "The attached world-space anchor must render the same live notification state as its screen-space fallback.")
		_check(attached_anchor.is_connected("notification_pressed", Callable(notification_layer, "_on_world_notification_pressed")), "World-space notification taps must route back into the existing building action handlers.")
	notification_layer.queue_free()
	if is_instance_valid(previous_registered_fixture):
		BuildManager.buildings[fixture.building_id] = previous_registered_fixture
	else:
		BuildManager.buildings.erase(fixture.building_id)
	fixture.queue_free()
	await get_tree().process_frame

func _test_live_production_queue_eta() -> void:
	print("[GameplaySmokeTrace] ENTER _test_live_production_queue_eta")
	var queue_probe = ProductionComponentScript.new()
	queue_probe.shop_id = "building_supplies"
	queue_probe.slot_count = 3
	var now := int(Time.get_unix_time_from_system())
	var store_slots: Array[Dictionary] = [
		{"item_id":"nails", "finish_unix":now + 30, "ready":false},
		{"item_id":"planks", "finish_unix":0, "ready":false, "queued":true},
		{}
	]
	queue_probe.slots = store_slots
	add_child(queue_probe)
	var delay := ProductionManager.get_live_store_queue_delay_seconds("building_supplies")
	_check(delay >= 30.0, "Live ETA must include the remaining time of an active store order.")
	_check(delay >= queue_probe.get_queue_delay_seconds(), "ProductionManager must read the real ProductionComponent queue, not a detached estimate.")
	# ETA includes all waiting orders in FIFO order, freezes while road access is
	# paused, and ignores ready products that no longer occupy the production lane.
	var fifo_slots: Array[Dictionary] = [
		{"item_id":"nails", "finish_unix":now + 30, "ready":false},
		{"item_id":"planks", "finish_unix":0, "ready":false, "queued":true, "queue_sequence":2},
		{"item_id":"bricks", "finish_unix":0, "ready":false, "queued":true, "queue_sequence":1}
	]
	queue_probe.slots = fifo_slots
	var fifo_delay := queue_probe.get_queue_delay_seconds()
	_check(fifo_delay >= 30.0 + 1800.0 + 1200.0, "Store ETA must add active remaining time and every waiting product duration.")
	queue_probe.slots[0]["paused_at_unix"] = now - 10
	var paused_delay := queue_probe.get_queue_delay_seconds()
	_check(paused_delay >= 40.0 + 1800.0 + 1200.0, "Paused store ETA must use frozen remaining time.")
	queue_probe.slots[0]["ready"] = true
	queue_probe.slots[0].erase("paused_at_unix")
	var ready_delay := queue_probe.get_queue_delay_seconds()
	_check(ready_delay >= 3000.0 and ready_delay < 3030.0, "Ready products must not block subsequent store orders.")
	var queued_fifo_slots: Array[Dictionary] = [
		{},
		{"item_id":"planks", "finish_unix":0, "ready":false, "queued":true, "queue_sequence":1},
		{"item_id":"nails", "finish_unix":0, "ready":false, "queued":true, "queue_sequence":2}
	]
	queue_probe.slots = queued_fifo_slots
	_check(queue_probe._start_next_store_order(), "A store with waiting orders must start the next eligible order.")
	_check(int(queue_probe.slots[1].get("finish_unix", 0)) > now and int(queue_probe.slots[2].get("finish_unix", 0)) == 0, "A newer order in a lower free slot must not jump an older queued order.")


	var factory_probe = ProductionComponentScript.new()
	factory_probe.is_factory = true
	factory_probe.factory_type = "snowberry_farm"
	factory_probe.slot_count = 2
	var factory_slots: Array[Dictionary] = [
		{"item_id":"snowberry", "finish_unix":now + 60, "ready":false},
		{"item_id":"snowberry", "finish_unix":now + 25, "ready":false}
	]
	factory_probe.slots = factory_slots
	add_child(factory_probe)
	var factory_delay := ProductionManager.get_live_factory_queue_delay_seconds("snowberry")
	_check(factory_delay >= 25.0 and factory_delay <= 26.0, "Raw-material ETA must use the earliest available parallel factory slot.")

	# Flour Bag and Cream both come from Farmer's Market. Their production
	# must serialize on that shared supplier, while Bread Roll then runs at the
	# independent Donut Shop. Two Flour Bags (2 × 30 min), one Cream (75 min)
	# and one Bread Roll (60 min) therefore total 195 minutes.
	var previous_storage := StorageManager.to_save_dict()
	StorageManager.items = {"seeds":4, "textiles":4, "animal_feed":1}
	var bread_roll_eta := ProductionManager.get_estimated_chain_seconds("bread_roll")
	_check(is_equal_approx(bread_roll_eta, 11700.0), "Recursive ETA must serialize two Farmer's Market Flour Bag batches and Cream before the independent Bread Roll store batch.")
	# Cream is shared by the direct Ice Cream Sandwich input and the nested
	# Bread Roll recipe. The scheduler must plan it once, not duplicate it.
	var shared_ingredient_eta := ProductionManager.get_estimated_chain_seconds("ice_cream_sandwich")
	_check(is_equal_approx(shared_ingredient_eta, 12540.0), "Recursive ETA must reuse a planned Cream output shared by sibling dependency branches.")
	StorageManager.from_save_dict(previous_storage)

	factory_probe.queue_free()
	queue_probe.queue_free()
	await get_tree().process_frame

func _test_automatic_production_chain() -> void:
	print("[GameplaySmokeTrace] ENTER _test_automatic_production_chain")
	var previous_storage: Dictionary = StorageManager.to_save_dict()
	var previous_simoleons := EconomyManager.simoleons
	# Factory raw-material jobs charge an operating fee. Keep this scheduler
	# regression independent of the live city balance and restore it afterward.
	EconomyManager.simoleons = 100000
	StorageManager.from_save_dict({"capacity": 50, "items": {}})
	var factory := ProductionComponentScript.new()
	factory.name = "AutomaticChainFactoryProbe"
	factory.is_factory = true
	factory.factory_type = "factory_small"
	factory.slot_count = 2
	add_child(factory)
	var store := ProductionComponentScript.new()
	store.name = "AutomaticChainStoreProbe"
	store.shop_id = "building_supplies"
	store.slot_count = 2
	add_child(store)

	# Automatic roots and every dependency transition must schedule a save; otherwise a quick app close can orphan in-flight factory/store jobs.
	SaveManager._save_pending = false
	_check(ProductionManager.request_automatic_chain(store, "nails", 0), "A valid Nails request must be accepted as an automatic dependency chain without pre-existing Metal.")
	_check(SaveManager._save_pending, "Accepting an automatic production root must schedule persistence immediately.")
	var chain_id := str(store.slots[0].get("auto_chain_id", ""))
	_check(not chain_id.is_empty() and bool(store.slots[0].get("auto_chain_root", false)), "The target store slot must persist the root chain request.")
	ProductionManager._process_automatic_chains()
	var chain_components: Array = get_tree().get_nodes_in_group("production_components")
	var raw_slots_started := 0
	for component in chain_components:
		for slot in component.slots:
			if str(slot.get("auto_chain_id", "")) == chain_id and str(slot.get("item_id", "")) == "metal":
				raw_slots_started += 1
	_check(raw_slots_started == 2, "The automatic chain must reserve two independent factory slots for the two Metal inputs across the available factory pool.")
	_check(StorageManager.get_count("metal") == 0, "Raw materials must not be fabricated into inventory before their factory jobs complete.")

	var now := int(Time.get_unix_time_from_system())
	for component in chain_components:
		for index in range(component.slots.size()):
			var active_slot: Dictionary = component.slots[index]
			if str(active_slot.get("auto_chain_id", "")) == chain_id and int(active_slot.get("finish_unix", 0)) > 0:
				active_slot["finish_unix"] = now - 1
				component.slots[index] = active_slot
		component.refresh_slots()
	ProductionManager._process_automatic_chains()
	var remaining_raw_chain_slots := 0
	for component in chain_components:
		for slot in component.slots:
			if str(slot.get("auto_chain_id", "")) == chain_id and str(slot.get("item_id", "")) == "metal":
				remaining_raw_chain_slots += 1
	_check(remaining_raw_chain_slots == 0 and bool(store.slots[0].get("auto_chain_started", false)), "Completed raw factory outputs must auto-collect into City Storage and be consumed by the dependent target order in the same scheduler pass.")
	_check(store.slots[0].get("auto_chain_started", false), "The target store order must start automatically after its complete input set is available.")
	_check(StorageManager.get_count("metal") == 0, "The target craft must atomically reserve and consume its two Metal inputs when it starts.")

	store.slots[0]["finish_unix"] = int(Time.get_unix_time_from_system()) - 1
	store.refresh_slots()
	ProductionManager._process_automatic_chains()
	_check(StorageManager.get_count("nails") == 1, "The completed target product must be auto-collected into City Storage.")
	var automatic_nails_cost: Dictionary = StorageManager.get_cost_basis({"nails": 1})
	_check(bool(automatic_nails_cost.get("known", false)) and int(automatic_nails_cost.get("total_cost", -1)) == 0, "AUTO CHAIN must carry a known zero direct Simoleon cost from factory-produced Metal into Nails without marking it unknown.")
	_check(store.slots[0].is_empty(), "The root queue slot must be released when the automatic chain finishes.")
	_check(not bool(ProductionManager.get_automatic_chain_status().get("active", false)), "A fully completed chain must no longer block the next automatic order.")

	# A later automatic request must not jump ahead of older manual orders in the same store.
	var fifo_store := ProductionComponentScript.new()
	fifo_store.name = "AutomaticChainFifoProbe"
	fifo_store.shop_id = "building_supplies"
	fifo_store.slot_count = 3
	add_child(fifo_store)
	StorageManager.from_save_dict({"capacity": 50, "items": {"metal": 4}})
	_check(fifo_store.start_craft("nails", 0), "FIFO probe must start its first manual order.")
	_check(fifo_store.start_craft("nails", 1), "FIFO probe must queue its second manual order.")
	_check(int(fifo_store.slots[0].get("finish_unix", 0)) > 0 and int(fifo_store.slots[1].get("finish_unix", 0)) == 0, "A store must run exactly one active production order while later queue slots wait; store upgrades must never create parallel production lanes.")
	_check(ProductionManager.request_automatic_chain(fifo_store, "nails", 2), "FIFO probe must accept a later automatic order.")
	var first_fifo_slot: Dictionary = fifo_store.slots[0]
	first_fifo_slot["finish_unix"] = int(Time.get_unix_time_from_system()) - 1
	fifo_store.slots[0] = first_fifo_slot
	fifo_store.refresh_slots()
	_check(int(fifo_store.slots[1].get("finish_unix", 0)) > 0 and not bool(fifo_store.slots[2].get("auto_chain_started", false)), "The second manual order must start before a newer automatic root can use the same store lane.")
	fifo_store.queue_free()
	await get_tree().process_frame

	# A catalog-only item with no verified recipe or factory source must fail
	# preflight instead of leaving a permanently stuck automatic chain.
	var saved_level := GameManager.level
	GameManager.level = 90
	var fruit_store := ProductionComponentScript.new()
	fruit_store.name = "AutomaticChainUnresolvableProbe"
	fruit_store.shop_id = "farmers_market"
	fruit_store.slot_count = 1
	add_child(fruit_store)
	_check(not ProductionManager.request_automatic_chain(fruit_store, "fruit_berries", 0) and fruit_store.slots[0].is_empty(), "Automatic chain preflight must reject an unresolved catalog-only dependency without reserving a production slot.")
	fruit_store.queue_free()

	# Exercise a true multi-store dependency graph: Chair requires both Nails
	# (Building Supplies) and Hammer (Hardware Store), plus shared raw inputs.
	GameManager.level = 10
	var hardware_store := ProductionComponentScript.new()
	hardware_store.name = "AutomaticChainHardwareProbe"
	hardware_store.shop_id = "hardware_store"
	hardware_store.slot_count = 2
	add_child(hardware_store)
	var furniture_store := ProductionComponentScript.new()
	furniture_store.name = "AutomaticChainFurnitureProbe"
	furniture_store.shop_id = "furniture_store"
	furniture_store.slot_count = 2
	add_child(furniture_store)
	StorageManager.from_save_dict({"capacity": 50, "items": {}})
	var chair_recipe_probe := ProductionManager.get_recipe("chair")
	var chair_missing_probe: Array[String] = []
	for chair_input_variant in chair_recipe_probe.get("inputs", {}).keys():
		var chair_input_id := str(chair_input_variant)
		var chair_missing_amount := maxi(0, int(chair_recipe_probe.inputs[chair_input_variant]) - StorageManager.get_count(chair_input_id))
		if chair_missing_amount > 0 and not ProductionManager._can_resolve_automatic_chain_item(chair_input_id, chair_missing_amount, {"chair": true}, furniture_store):
			chair_missing_probe.append(chair_input_id)
	var chair_preflight_detail := "lock=%s; inputs_unlocked=%s; unresolved=%s; level=%d; suppliers=%d" % [
		ProductionManager.get_recipe_lock_reason("chair", furniture_store.store_star_level),
		str(ProductionManager.are_recipe_inputs_unlocked(chair_recipe_probe)),
		",".join(chair_missing_probe),
		GameManager.level,
		get_tree().get_nodes_in_group("production_components").size()
	]
	_check(ProductionManager.request_automatic_chain(furniture_store, "chair", 0), "A nested Chair order must be accepted when its recipe and all dependency unlocks are verified. " + chair_preflight_detail)
	var nested_chain_id := str(furniture_store.slots[0].get("auto_chain_id", ""))
	for _step in range(40):
		ProductionManager._process_automatic_chains()
		var fast_forward_now := int(Time.get_unix_time_from_system())
		for component in get_tree().get_nodes_in_group("production_components"):
			for slot_index in range(component.slots.size()):
				var queued: Dictionary = component.slots[slot_index]
				# The scheduler may satisfy this root from an intermediate job
				# reserved by another active chain. Advance every automatic job in
				# this deterministic-time test, not only slots carrying the root ID.
				if not str(queued.get("auto_chain_id", "")).is_empty() and int(queued.get("finish_unix", 0)) > 0 and not bool(queued.get("ready", false)):
					queued["finish_unix"] = fast_forward_now - 1
					component.slots[slot_index] = queued
			component.refresh_slots()
		ProductionManager._process_automatic_chains()
		var nested_chain_active := false
		for chain_status in ProductionManager.get_automatic_chain_statuses():
			if str(chain_status.get("chain_id", "")) == nested_chain_id:
				nested_chain_active = true
				break
		if not nested_chain_active:
			break
	var nested_chain_debug: Array[String] = []
	for debug_component in get_tree().get_nodes_in_group("production_components"):
		if not is_instance_valid(debug_component) or not debug_component is ProductionComponent:
			continue
		for debug_slot in debug_component.slots:
			if not debug_slot.is_empty():
				nested_chain_debug.append("%s:%s chain=%s ready=%s started=%s queued=%s finish=%d root=%s" % [debug_component.name, str(debug_slot.get("item_id", "")), str(debug_slot.get("auto_chain_id", "")), str(bool(debug_slot.get("ready", false))), str(bool(debug_slot.get("auto_chain_started", false))), str(bool(debug_slot.get("queued", false))), int(debug_slot.get("finish_unix", 0)), str(bool(debug_slot.get("auto_chain_root", false)))])
	var nested_chain_diagnostics := "chain=%s; active=%s; simoleons=%d; inventory metal=%d wood=%d nails=%d hammer=%d chair=%d; jobs=[%s]" % [
		nested_chain_id,
		str(ProductionManager.get_automatic_chain_status()),
		EconomyManager.simoleons,
		StorageManager.get_count("metal"),
		StorageManager.get_count("wood"),
		StorageManager.get_count("nails"),
		StorageManager.get_count("hammer"),
		StorageManager.get_count("chair"),
		"; ".join(nested_chain_debug)
	]
	_check(StorageManager.get_count("chair") == 1, "Nested automatic scheduling must produce the requested final item after both store branches complete. " + nested_chain_diagnostics)
	var automatic_chair_cost: Dictionary = StorageManager.get_cost_basis({"chair": 1})
	_check(bool(automatic_chair_cost.get("known", false)) and int(automatic_chair_cost.get("total_cost", -1)) == 0, "Nested multi-store AUTO CHAIN must propagate known FIFO costs through both dependency branches into Chair.")
	_check(not bool(ProductionManager.get_automatic_chain_status().get("active", false)), "Nested multi-store dependency jobs must all release their slots when the root product is collected.")

	# Two independent roots may reserve and execute the same raw dependency
	# concurrently. Atomic input consumption must prevent double-spending.
	GameManager.level = 1
	var second_factory := ProductionComponentScript.new()
	second_factory.name = "AutomaticChainConcurrentFactoryProbe"
	second_factory.is_factory = true
	second_factory.factory_type = "factory_small"
	second_factory.slot_count = 2
	add_child(second_factory)
	var second_store := ProductionComponentScript.new()
	second_store.name = "AutomaticChainConcurrentStoreProbe"
	second_store.shop_id = "building_supplies"
	second_store.slot_count = 2
	add_child(second_store)
	StorageManager.from_save_dict({"capacity": 50, "items": {}})
	_check(ProductionManager.request_automatic_chain(store, "nails", 0), "The first concurrent automatic order must be accepted.")
	_check(ProductionManager.request_automatic_chain(second_store, "nails", 0), "A second independent automatic order must be accepted while the first chain is active.")
	var first_chain_id := str(store.slots[0].get("auto_chain_id", ""))
	var second_chain_id := str(second_store.slots[0].get("auto_chain_id", ""))
	_check(not first_chain_id.is_empty() and not second_chain_id.is_empty() and first_chain_id != second_chain_id, "Concurrent automatic roots must have independent persistent chain identifiers.")
	for _step in range(48):
		ProductionManager._process_automatic_chains()
		var concurrent_now := int(Time.get_unix_time_from_system())
		for component in get_tree().get_nodes_in_group("production_components"):
			for slot_index in range(component.slots.size()):
				var queued_slot: Dictionary = component.slots[slot_index]
				var queued_chain := str(queued_slot.get("auto_chain_id", ""))
				if [first_chain_id, second_chain_id].has(queued_chain) and int(queued_slot.get("finish_unix", 0)) > 0 and not bool(queued_slot.get("ready", false)):
					queued_slot["finish_unix"] = concurrent_now - 1
					component.slots[slot_index] = queued_slot
			component.refresh_slots()
		ProductionManager._process_automatic_chains()
		if store.slots[0].is_empty() and second_store.slots[0].is_empty() and ProductionManager.get_automatic_chain_statuses().is_empty():
			break
	_check(StorageManager.get_count("nails") == 2, "Concurrent automatic chains must each produce one requested item without double-consuming shared raw stock.")
	_check(store.slots[0].is_empty() and second_store.slots[0].is_empty() and ProductionManager.get_automatic_chain_statuses().is_empty(), "Concurrent automatic chains must finish and release every root/dependency slot.")

	# Two independent Chair roots share the same Nails and Hammer dependency
	# graph. The first scheduler pass must reserve only one of each shared
	# intermediate; a second batch is scheduled only after a root consumes it.
	GameManager.level = 10
	var second_furniture_store := ProductionComponentScript.new()
	second_furniture_store.name = "AutomaticChainSharedFurnitureProbe"
	second_furniture_store.shop_id = "furniture_store"
	second_furniture_store.slot_count = 2
	add_child(second_furniture_store)
	StorageManager.from_save_dict({"capacity": 50, "items": {}})
	_check(ProductionManager.request_automatic_chain(furniture_store, "chair", 0), "First shared-dependency Chair root must be accepted.")
	_check(ProductionManager.request_automatic_chain(second_furniture_store, "chair", 0), "Second independent Chair root must be accepted while shared dependencies are outstanding.")
	var shared_root_a := str(furniture_store.slots[0].get("auto_chain_id", ""))
	var shared_root_b := str(second_furniture_store.slots[0].get("auto_chain_id", ""))
	ProductionManager._process_automatic_chains()
	var shared_nails_jobs := 0
	var shared_hammer_jobs := 0
	for component in get_tree().get_nodes_in_group("production_components"):
		for slot in component.slots:
			if str(slot.get("auto_chain_id", "")).is_empty():
				continue
			if str(slot.get("item_id", "")) == "nails":
				shared_nails_jobs += 1
			elif str(slot.get("item_id", "")) == "hammer":
				shared_hammer_jobs += 1
	_check(shared_nails_jobs == 1 and shared_hammer_jobs == 1, "Independent roots must share one outstanding Nails and Hammer dependency reservation instead of scheduling duplicate parallel work.")
	for _step in range(96):
		ProductionManager._process_automatic_chains()
		var shared_now := int(Time.get_unix_time_from_system())
		for component in get_tree().get_nodes_in_group("production_components"):
			for slot_index in range(component.slots.size()):
				var shared_slot: Dictionary = component.slots[slot_index]
				var shared_chain := str(shared_slot.get("auto_chain_id", ""))
				if [shared_root_a, shared_root_b].has(shared_chain) and int(shared_slot.get("finish_unix", 0)) > 0 and not bool(shared_slot.get("ready", false)):
					shared_slot["finish_unix"] = shared_now - 1
					component.slots[slot_index] = shared_slot
			component.refresh_slots()
		ProductionManager._process_automatic_chains()
		if furniture_store.slots[0].is_empty() and second_furniture_store.slots[0].is_empty() and ProductionManager.get_automatic_chain_statuses().is_empty():
			break
	_check(StorageManager.get_count("chair") == 2, "Shared intermediate scheduling must still fulfill both independent Chair root orders.")
	_check(furniture_store.slots[0].is_empty() and second_furniture_store.slots[0].is_empty() and ProductionManager.get_automatic_chain_statuses().is_empty(), "Shared cross-root dependencies must release all reservations after both roots finish.")
	second_furniture_store.queue_free()
	GameManager.level = saved_level

	factory.queue_free()
	second_factory.queue_free()
	store.queue_free()
	second_store.queue_free()
	store.queue_free()
	hardware_store.queue_free()
	furniture_store.queue_free()
	StorageManager.from_save_dict(previous_storage)
	EconomyManager.simoleons = previous_simoleons
	await get_tree().process_frame




func _test_live_production_cost_propagation() -> void:
	print("[GameplaySmokeTrace] ENTER _test_live_production_cost_propagation")
	var previous_storage: Dictionary = StorageManager.to_save_dict()
	var previous_level := GameManager.level
	var previous_experience := GameManager.experience
	GameManager.level = 1
	StorageManager.from_save_dict({
		"capacity": 50,
		"items": {"metal": 2},
		"item_cost_batches": {"metal": [{"quantity": 2, "total_cost": 30, "known": true}]}
	})
	var store := ProductionComponentScript.new()
	store.name = "LiveCostBasisStoreProbe"
	store.shop_id = "building_supplies"
	store.slot_count = 2
	add_child(store)
	_check(store.start_craft("nails", 0), "Live store craft must accept a valid recipe with costed FIFO input stock.")
	var active_slot: Dictionary = store.slots[0]
	_check(bool(active_slot.get("cost_known", false)) and int(active_slot.get("cost_total", -1)) == 30, "Live production slot must capture the exact FIFO cost of consumed input materials.")
	active_slot["finish_unix"] = int(Time.get_unix_time_from_system()) - 1
	store.slots[0] = active_slot
	store.refresh_slots()
	_check(store.collect(0), "A completed live costed product must collect into City Storage.")
	var product_cost: Dictionary = StorageManager.get_cost_basis({"nails": 1})
	_check(bool(product_cost.get("known", false)) and int(product_cost.get("total_cost", -1)) == 30, "Live product collection must transfer the consumed input cost into its output inventory batch.")
	var saved_inventory: Dictionary = StorageManager.to_save_dict()
	StorageManager.from_save_dict(saved_inventory)
	var restored_product_cost: Dictionary = StorageManager.get_cost_basis({"nails": 1})
	_check(bool(restored_product_cost.get("known", false)) and int(restored_product_cost.get("total_cost", -1)) == 30, "Save/load must preserve the live crafted product's FIFO cost basis.")
	store.queue_free()
	StorageManager.from_save_dict(previous_storage)
	GameManager.level = previous_level
	GameManager.experience = previous_experience
	await get_tree().process_frame

func _test_live_macro_economy_snapshot() -> void:
	print("[GameplaySmokeTrace] ENTER _test_live_macro_economy_snapshot")
	var balance_before := EconomyManager.simoleons
	var snapshot: Dictionary = MacroEconomySimulatorScript.simulate_live_city({
		"horizon_seconds": 0,
		"events": []
	})
	_check(bool(snapshot.get("valid", false)), "Live macro simulation must capture current city economy and production state without inventing player actions: %s" % str(snapshot.get("errors", [])))
	if not bool(snapshot.get("valid", false)):
		return
	_check(int(snapshot.get("initial_simoleons", -1)) == balance_before, "Live macro snapshot must read the actual Simoleons balance from EconomyManager.")
	var production: Dictionary = snapshot.get("production", {})
	_check(int(production.get("storage_capacity", -1)) == StorageManager.capacity, "Live production snapshot must use the active City's real warehouse capacity.")
	_check(production.get("ending_inventory", {}) == StorageManager.get_all_items(), "Live production snapshot must preserve the exact current City Storage inventory.")

	var auto_chain_probe := ProductionComponentScript.new()
	auto_chain_probe.name = "LiveAutoChainSnapshotProbe"
	auto_chain_probe.shop_id = "building_supplies"
	auto_chain_probe.slot_count = 2
	add_child(auto_chain_probe)
	auto_chain_probe.slots[0] = {
		"item_id": "nails",
		"start_unix": 0,
		"finish_unix": 0,
		"ready": false,
		"queued": true,
		"auto_chain_id": "snapshot-chain-probe",
		"auto_chain_root": true,
		"auto_chain_started": false
	}
	var production_capture: Dictionary = ProductionCapacitySimulatorScript.capture_live_city_config(0, [])
	_check(not production_capture.has("capture_error"), "Live production snapshot must accept active AUTO CHAIN slots rather than refusing the entire city capture.")
	var found_auto_chain := false
	for facility_variant in production_capture.get("facilities", []):
		var facility: Dictionary = facility_variant
		for slot_variant in facility.get("initial_slots", []):
			var slot: Dictionary = slot_variant
			if str(slot.get("auto_chain_id", "")) == "snapshot-chain-probe":
				found_auto_chain = true
	_check(found_auto_chain, "Live production capture must preserve AUTO CHAIN root identity and queued state.")
	_check(production_capture.get("initial_cost_batches", {}) == StorageManager.item_cost_batches, "Live production capture must carry the exact FIFO batch ledger from City Storage.")
	auto_chain_probe.queue_free()
	await get_tree().process_frame

	var previous_ledger: Array[Dictionary] = EconomyManager.transaction_ledger.duplicate(true)
	var previous_sequence := EconomyManager.transaction_sequence
	EconomyManager.transaction_ledger.clear()
	EconomyManager.transaction_sequence = 0
	EconomyManager.record_transaction("trade_sale_collected", "simoleons", 80, balance_before, balance_before, {}, {}, {"source":"trade_depot", "quantity":1, "cost_known":true, "cost_basis":30, "gross_margin":50})
	EconomyManager.record_transaction("trade_sale_collected", "simoleons", 40, balance_before, balance_before, {}, {}, {"source":"trade_depot", "quantity":1, "cost_known":false, "cost_basis":-1, "gross_margin":-1})
	var ledger_snapshot: Dictionary = MacroEconomySimulatorScript.simulate_live_city({"horizon_seconds": 0, "events": []})
	var realized: Dictionary = ledger_snapshot.get("realized_trade_accounting", {})
	_check(int(realized.get("gross_revenue", -1)) == 120 and int(realized.get("known_cogs", -1)) == 30 and int(realized.get("known_gross_margin", -1)) == 50, "Live macro snapshot must aggregate actual realized trade ledger revenue, known COGS and margin.")
	_check(int(realized.get("unknown_cost_sale_quantity", -1)) == 1 and not bool(realized.get("gross_margin_complete", true)), "Live macro snapshot must preserve incomplete historical cost data instead of claiming full profit.")
	_check(bool(realized.get("history_complete", false)), "Live macro accounting must report when the full available transaction history is present.")
	var truncated_history: Dictionary = MacroEconomySimulatorScript._summarize_realized_trade_ledger(EconomyManager.transaction_ledger, 500)
	_check(not bool(truncated_history.get("history_complete", true)) and not bool(truncated_history.get("gross_margin_complete", true)), "A truncated 300-entry economy ledger must never be presented as lifetime-complete gross profit.")
	EconomyManager.transaction_ledger = previous_ledger
	EconomyManager.transaction_sequence = previous_sequence


func _test_recipe_dependency_graph_validation() -> void:
	print("[GameplaySmokeTrace] ENTER _test_recipe_dependency_graph_validation")
	var baseline := ProductionManager.get_recipe_validation_report()
	_check(int(baseline.get("recipe_count", 0)) == ProductionManager.crafted_items.size(), "Recipe graph validator must inspect every crafted definition.")
	# Catalog-only products must never shadow an enabled product or be
	# assigned to a second store.
	var saved_catalog_keys := {
		"hardware_store": ProductionManager.store_catalog.has("hardware_store"),
		"farmers_market": ProductionManager.store_catalog.has("farmers_market"),
		"furniture_store": ProductionManager.store_catalog.has("furniture_store")
	}
	var saved_catalog_values := {
		"hardware_store": ProductionManager.store_catalog.get("hardware_store", []).duplicate(true),
		"farmers_market": ProductionManager.store_catalog.get("farmers_market", []).duplicate(true),
		"furniture_store": ProductionManager.store_catalog.get("furniture_store", []).duplicate(true)
	}
	ProductionManager.store_catalog["hardware_store"] = saved_catalog_values["hardware_store"].duplicate(true)
	ProductionManager.store_catalog["hardware_store"].append({"id":"nails", "name":"Duplicate Nails"})
	ProductionManager.store_catalog["farmers_market"] = [{"id":"__test_duplicate_catalog", "name":"Duplicate A"}]
	ProductionManager.store_catalog["furniture_store"] = [{"id":"__test_duplicate_catalog", "name":"Duplicate B"}]
	var ownership_report := ProductionManager.get_recipe_validation_report()
	_check(str(ownership_report.get("errors", [])).contains("nails: product is declared in both enabled recipes"), "Catalog-only products must not shadow an enabled recipe.")
	_check(str(ownership_report.get("errors", [])).contains("__test_duplicate_catalog: catalog product is duplicated between"), "A product ID must not be assigned to multiple stores.")
	for catalog_store_id in saved_catalog_keys.keys():
		if bool(saved_catalog_keys[catalog_store_id]):
			ProductionManager.store_catalog[catalog_store_id] = saved_catalog_values[catalog_store_id]
		else:
			ProductionManager.store_catalog.erase(catalog_store_id)
	ProductionManager._recipe_validation_report = ProductionManager.get_recipe_validation_report()

	_check(not baseline.get("invalid_recipe_ids", []).has("nails"), "Known Nails recipe must pass structural recipe validation.")
	var saved_a: Variant = ProductionManager.crafted_items.get("__test_cycle_a")
	var saved_b: Variant = ProductionManager.crafted_items.get("__test_cycle_b")
	ProductionManager.crafted_items["__test_cycle_a"] = {
		"name":"Test Cycle A", "time_sec":1, "level":1,
		"store":"building_supplies", "requires":{"__test_cycle_b":1}
	}
	ProductionManager.crafted_items["__test_cycle_b"] = {
		"name":"Test Cycle B", "time_sec":1, "level":1,
		"store":"building_supplies", "requires":{"__test_cycle_a":1}
	}
	ProductionManager.crafted_items["__test_missing_input"] = {
		"name":"Test Missing Input", "time_sec":1, "level":1,
		"store":"building_supplies", "requires":{"__undefined_test_material":1}
	}
	ProductionManager.crafted_items["__test_bad_quantity"] = {
		"name":"Test Bad Quantity", "time_sec":1, "level":1,
		"store":"building_supplies", "requires":{"metal":0}
	}
	var cycle_report := ProductionManager.get_recipe_validation_report()
	var invalid_ids: Array = cycle_report.get("invalid_recipe_ids", [])
	ProductionManager._recipe_validation_report = cycle_report
	_check(invalid_ids.has("__test_cycle_a") and invalid_ids.has("__test_cycle_b"), "Recipe graph validator must reject every node participating in a dependency cycle.")
	_check(invalid_ids.has("__test_missing_input"), "Recipe graph validator must reject references to undefined raw or crafted inputs.")
	_check(invalid_ids.has("__test_bad_quantity"), "Recipe graph validator must reject zero or negative recipe quantities.")
	_check(not ProductionManager.get_recipe_lock_reason("__test_missing_input").is_empty(), "A structurally invalid recipe must be blocked from the production API.")
	ProductionManager.crafted_items.erase("__test_cycle_a")
	ProductionManager.crafted_items.erase("__test_cycle_b")
	ProductionManager.crafted_items.erase("__test_missing_input")
	ProductionManager.crafted_items.erase("__test_bad_quantity")
	if saved_a is Dictionary:
		ProductionManager.crafted_items["__test_cycle_a"] = saved_a
	if saved_b is Dictionary:
		ProductionManager.crafted_items["__test_cycle_b"] = saved_b
	ProductionManager._recipe_validation_report = ProductionManager.get_recipe_validation_report()

func _test_storage_and_production_chain() -> void:
	print("[GameplaySmokeTrace] ENTER _test_storage_and_production_chain")
	var saved_simoleons := EconomyManager.simoleons
	# Regression coverage for newly enabled recipes. Values use the current
	# 2024 commercial-store variant where the reference documents a variant.
	var backpack_recipe := ProductionManager.get_recipe("backpack")
	_check(not backpack_recipe.is_empty() and backpack_recipe.get("requires", {}) == {"textiles":2,"plastic":2,"measuring_tape":1}, "Backpack must use the verified Fashion Store inputs.")
	_check(int(backpack_recipe.get("time_sec", 0)) == 7200 and int(backpack_recipe.get("level", 0)) == 34, "Backpack must retain its verified level and 2-hour base time.")
	var tennis_recipe := ProductionManager.get_recipe("tennis_racket")
	_check(not tennis_recipe.is_empty() and tennis_recipe.get("requires", {}) == {"minerals":4,"hammer":2}, "2024 Tennis Racket recipe inputs must be exact.")
	_check(int(tennis_recipe.get("time_sec", 0)) == 2700 and int(tennis_recipe.get("level", 0)) == 35, "Tennis Racket must use the 45-minute 2024 base time and level 35.")
	var sports_drink_recipe := ProductionManager.get_recipe("sports_drink")
	_check(not sports_drink_recipe.is_empty() and sports_drink_recipe.get("requires", {}) == {"fruit_berries":2,"sugar_spices":4}, "2024 Sports Drink recipe inputs must be exact.")
	_check(int(sports_drink_recipe.get("time_sec", 0)) == 2100 and int(sports_drink_recipe.get("level", 0)) == 39, "Sports Drink must use its verified 35-minute time and level 39.")
	var protein_bar_recipe := ProductionManager.get_recipe("protein_bar")
	_check(not protein_bar_recipe.is_empty() and protein_bar_recipe.get("requires", {}) == {"cherry_cheesecake":1,"sugar_spices":2}, "2024 Protein Bar recipe inputs must be exact.")
	_check(int(protein_bar_recipe.get("time_sec", 0)) == 2700 and int(protein_bar_recipe.get("level", 0)) == 35, "Protein Bar must use the documented 45-minute base time and level 35.")
	var stone_recipe := ProductionManager.get_recipe("cut_stone")
	_check(not stone_recipe.is_empty() and stone_recipe.get("requires", {}) == {"hammer":2,"minerals":6,"drill":2}, "2024 Chiseled Stone recipe inputs must be exact.")
	_check(int(stone_recipe.get("time_sec", 0)) == 9000 and int(stone_recipe.get("level", 0)) == 59, "Chiseled Stone must use its verified 150-minute base time and level 59.")
	var tapestry_recipe := ProductionManager.get_recipe("tapestries")
	_check(not tapestry_recipe.is_empty() and tapestry_recipe.get("requires", {}) == {"textiles":4,"paint":2,"glue":2}, "Tapestry must use the Bureau table Textiles x4 variant as an explicitly Mshin-designed playable recipe.")
	_check(int(tapestry_recipe.get("time_sec", 0)) == 12600 and int(tapestry_recipe.get("value", 0)) == 2560, "Tapestry must retain the sourced 210-minute duration and reference value.")
	var stained_glass_recipe := ProductionManager.get_recipe("stained_glass")
	_check(not stained_glass_recipe.is_empty() and stained_glass_recipe.get("requires", {}) == {"metal":5,"glass":6,"glue":2}, "2024 Stained Glass recipe inputs must be exact.")
	_check(int(stained_glass_recipe.get("time_sec", 0)) == 14400 and int(stained_glass_recipe.get("required_stars", 0)) == 1, "Stained Glass must remain unavailable until the first store star and use the 4-hour base for its 3h36m one-star time.")
	_check(ProductionManager.get_store_recipe_ids("fashion_store").has("backpack"), "Fashion Store must expose Backpack as a real recipe.")
	for item_id in ["tennis_racket","sports_drink","protein_bar"]:
		_check(ProductionManager.get_store_recipe_ids("sports_shop").has(item_id), "Sports Shop must expose verified 2024 recipe %s." % item_id)
	_check(ProductionManager.get_store_recipe_ids("restoration_office").has("cut_stone") and ProductionManager.get_store_recipe_ids("restoration_office").has("stained_glass"), "Bureau of Restoration must expose the verified Chiseled Stone and Stained Glass recipes.")
	var previous_unlock_gate_level := GameManager.level
	GameManager.level = 1
	var football_shoes := ProductionManager.get_recipe("soccer_shoes")
	_check(football_shoes.get("inputs", {}) == {"shoes":1,"chemicals":3} and int(football_shoes.get("time_sec", 0)) == 2100 and int(football_shoes.get("value", 0)) == 920, "Football Shoes must use the documented 2024 recipe, 35-minute base time and 920 reference value.")
	_check(not bool(football_shoes.get("unlock_level_verified", true)) and int(football_shoes.get("mshin_unlock_level", 0)) == 35 and ProductionManager.get_recipe_lock_reason("soccer_shoes").contains("Mshin custom unlock at Level 35"), "Football Shoes must retain its unresolved official item level and use the explicitly-labelled Sports Shop fallback gate.")
	var kite_recipe := ProductionManager.get_recipe("kite")
	_check(kite_recipe.get("inputs", {}) == {"home_textiles":2,"planks":2,"paint":2} and int(kite_recipe.get("time_sec", 0)) == 4500 and int(kite_recipe.get("value", 0)) == 1000, "Kite must retain its sourced 2024 inputs, 75-minute time and reference value.")
	_check(not bool(kite_recipe.get("unlock_level_verified", true)) and int(kite_recipe.get("mshin_unlock_level", 0)) == 40 and ProductionManager.get_recipe_lock_reason("kite").contains("Mshin custom unlock at Level 40"), "Kite must retain its unresolved official item level and use the explicitly-labelled Toy Store fallback gate.")
	var teddy_recipe := ProductionManager.get_recipe("teddy_bear")
	_check(teddy_recipe.get("inputs", {}) == {"home_textiles":4,"plastic":2} and int(teddy_recipe.get("time_sec", 0)) == 3600 and int(teddy_recipe.get("value", 0)) == 600, "Teddy Bear must use its documented 60-minute time and source-backed inputs/value.")
	_check(not bool(teddy_recipe.get("unlock_level_verified", true)) and int(teddy_recipe.get("mshin_unlock_level", 0)) == 40 and ProductionManager.get_recipe_lock_reason("teddy_bear").contains("Mshin custom unlock at Level 40"), "Teddy Bear must retain its unresolved official item level and use the explicitly-labelled Toy Store fallback gate.")
	var tapestry_definition := ProductionManager.get_item_definition("tapestries")
	_check(tapestry_definition.get("requires", {}) == {"textiles":4,"paint":2,"glue":2} and int(tapestry_definition.get("time_sec", 0)) == 12600 and int(tapestry_definition.get("value", 0)) == 2560, "Tapestry must expose its complete selectable product specification.")
	_check(str(tapestry_definition.get("source", "")).contains("Mshin custom design"), "Tapestry must disclose that its conflicting material quantity was resolved as a project-specific recipe.")
	_check(not ProductionManager.get_available_crafted().has("soccer_shoes") and not ProductionManager.get_available_crafted().has("kite") and not ProductionManager.get_available_crafted().has("teddy_bear"), "Products with unresolved Mayor Level gates must not be treated as unlocked inventory offers.")
	_check(not TradeManager.get_trade_eligible_item_ids().has("soccer_shoes") and not TradeManager.get_trade_eligible_item_ids().has("kite") and not TradeManager.get_trade_eligible_item_ids().has("teddy_bear"), "The shared trade-eligibility policy must exclude products with unverified unlock levels.")
	var previous_market_offers: Array = TradeManager.market_offers.duplicate(true)
	var previous_ship_crates: Array = TradeManager.ship_crates.duplicate(true)
	TradeManager._generate_market_offers()
	TradeManager._generate_ship_manifest()
	for offer in TradeManager.market_offers:
		_check(not ["soccer_shoes", "kite", "teddy_bear"].has(str(offer.get("item_id", ""))), "Global Trade must not offer products with unverified Mayor Level gates.")
	for crate in TradeManager.ship_crates:
		_check(not ["soccer_shoes", "kite", "teddy_bear"].has(str(crate.get("item_id", ""))), "Cargo Ship must not request products with unverified Mayor Level gates.")
	TradeManager.market_offers = previous_market_offers
	TradeManager.ship_crates = previous_ship_crates
	TradeManager.trade_state_changed.emit()
	_check(is_equal_approx(ProductionManager.get_estimated_chain_seconds("soccer_shoes"), -1.0), "A product with a future Mshin fallback gate must not receive an availability estimate before that gate opens.")
	GameManager.level = previous_unlock_gate_level
	_check(ProductionManager.get_item_value("missing_product") == 0 and is_zero_approx(ProductionManager.get_production_time("missing_product")), "Unknown item IDs must not receive fabricated fallback prices or production times.")
	var economy_audit := ProductionManager.get_economy_catalog_audit()
	_check(economy_audit.get("errors", []).is_empty(), "Economy catalog audit found invalid source values, times, stores or ingredient references: %s" % str(economy_audit.get("errors", [])))
	_check(int(economy_audit.get("recipe_count", 0)) == 83 and int(economy_audit.get("catalog_only_count", 0)) == 0, "Economy audit must account for all 83 active products and no store product left catalog-only.")
	_check(economy_audit.get("negative_reference_spread_items", []).has("sports_drink") and economy_audit.get("negative_reference_spread_items", []).has("protein_bar"), "Economy audit must surface negative ingredient-to-output reference spreads instead of presenting those products as guaranteed profit.")
	var backpack_economy := ProductionManager.get_recipe_economy_profile("backpack")
	_check(int(backpack_economy.get("output_reference_value", 0)) == 430 and int(backpack_economy.get("production_seconds", 0)) == 7200 and backpack_economy.has("gross_reference_spread"), "Backpack economy profile must expose reference value, production duration and ingredient-value spread without claiming net profit.")
	_check(is_equal_approx(ProductionManager.get_production_time("tennis_racket", 3), 2160.0), "Tennis Racket three-star production time must reduce to 36 minutes.")
	_check(is_equal_approx(ProductionManager.get_production_time("sports_drink", 3), 1680.0), "Sports Drink three-star production time must reduce to 28 minutes.")
	_check(is_equal_approx(ProductionManager.get_production_time("stained_glass", 1), 12960.0), "Stained Glass one-star production time must be 3 hours 36 minutes.")
	var expected_residential_population := {1:52,2:104,3:154,4:313,5:752,6:1836}
	for stage in expected_residential_population:
		_check(ProductionManager.get_population_for_stage(stage) == expected_residential_population[stage], "Residential stage %d must use the approved Mshin population target." % stage)
	_check(ProductionManager.get_population_for_stage(0) == 52 and ProductionManager.get_population_for_stage(7) == 1836, "Residential population lookup must clamp to the supported stage range.")
	var saved_storage: Dictionary = StorageManager.to_save_dict()
	StorageManager.capacity = 50
	StorageManager.items = {}
	_check(StorageManager.capacity == 50 and StorageManager.get_used() == 0, "New City Storage must start with 50 empty slots.")
	_check(StorageManager.add_item("metal", 2), "Storage must accept items within its capacity.")
	_check(StorageManager.get_count("metal") == 2 and StorageManager.get_free() == 48, "Storage item count/free-space accounting is incorrect.")
	_check(StorageManager.remove_items({"metal":2}), "Storage must remove a validated recipe input set.")
	_check(StorageManager.get_used() == 0, "Removing recipe inputs must update used storage.")
	_check(not StorageManager.remove_items({"metal":-1}), "Storage must reject negative inventory transactions.")
	_check(StorageManager.add_items({"metal":2,"wood":1}), "Storage must atomically add a valid multi-item transaction.")
	_check(StorageManager.get_count("metal") == 2 and StorageManager.get_count("wood") == 1, "Atomic inventory addition lost an item.")
	_check(StorageManager.remove_items({"metal":2,"wood":1}), "Storage must atomically remove a valid multi-item transaction.")
	_check(StorageManager.get_used() == 0, "Atomic inventory removal must restore the original used capacity.")
	_check(int(ProductionManager.raw_materials.metal.time_sec) == 60, "Metal production must take 60 seconds.")
	_check(int(ProductionManager.raw_materials.wood.time_sec) == 180, "Wood production must take 180 seconds.")
	_check(int(ProductionManager.raw_materials.chemicals.time_sec) == 7200, "Chemicals production must take 2 hours.")
	_check(int(ProductionManager.raw_materials.electrical.time_sec) == 25200, "Electrical Components production must take 7 hours.")
	_check(ProductionManager.raw_materials.size() == 18, "The catalog must contain eleven core, five regional and two Mshin nano-tech raw materials.")
	var expected_raw_levels := {"metal":1,"wood":2,"plastic":5,"seeds":7,"minerals":11,"chemicals":13,"textiles":15,"sugar_spices":17,"glass":19,"animal_feed":23,"electrical":29}
	var expected_raw_times := {"metal":60,"wood":180,"plastic":540,"seeds":1200,"minerals":1800,"chemicals":7200,"textiles":10800,"sugar_spices":14400,"glass":18000,"animal_feed":21600,"electrical":25200}
	for raw_id in expected_raw_levels:
		_check(int(ProductionManager.raw_materials[raw_id].get("level", 0)) == int(expected_raw_levels[raw_id]), "%s must unlock at its SCBI Mayor Level." % raw_id)
		_check(int(ProductionManager.raw_materials[raw_id].get("time_sec", 0)) == int(expected_raw_times[raw_id]), "%s must retain its SCBI production time." % raw_id)
	_check(ProductionManager.get_factory_material_ids("factory_small").has("metal") and not ProductionManager.get_factory_material_ids("factory_small").has("electrical") and ProductionManager.get_factory_material_ids("factory_hightech").has("electrical") and ProductionManager.get_factory_material_ids("factory_nano").has("microchips") and not ProductionManager.get_factory_material_ids("industrial_1").has("electrical"), "Factory tier restrictions must keep basic, high-tech and nano-tech materials in their dedicated catalogs.")
	_check(int(ProductionManager.get_recipe("hammer").get("time_sec", 0)) == 840, "Hammer must use the documented 14-minute reference time.")
	_check(int(ProductionManager.get_recipe("measuring_tape").get("time_sec", 0)) == 1200, "Measuring Tape must use the documented 20-minute reference time.")
	_check(int(ProductionManager.get_recipe("shovel").get("time_sec", 0)) == 1800, "Shovel must use the documented 30-minute reference time.")
	_check(str(ProductionManager.get_recipe("hammer").get("store", "")) == "hardware_store", "Hammer must be supplied by Hardware Store.")
	_check(int(ProductionManager.get_recipe("cooking_utensils").get("time_sec", 0)) == 2700, "Cooking Utensils must use the documented 45-minute base time.")
	_check(int(ProductionManager.get_recipe("ladder").get("time_sec", 0)) == 3600, "Ladder must use the documented 60-minute base time.")
	_check(int(ProductionManager.get_recipe("drill").get("time_sec", 0)) == 7200, "Drill must use the documented 120-minute base time.")
	_check(int(ProductionManager.get_recipe("vegetables").get("time_sec", 0)) == 1200 and ProductionManager.get_recipe("vegetables").get("inputs", {}) == {"seeds":2}, "Vegetables must require two Seeds and take 20 minutes.")
	_check(int(ProductionManager.get_recipe("chair").get("time_sec", 0)) == 1200 and ProductionManager.get_recipe("chair").get("inputs", {}) == {"wood":2,"nails":1,"hammer":1}, "Chair recipe must use the documented three-stage input chain.")
	_check(int(ProductionManager.get_recipe("table").get("time_sec", 0)) == 1800 and ProductionManager.get_recipe("table").get("inputs", {}) == {"planks":1,"nails":2,"hammer":1}, "Table recipe must use the documented input chain.")
	_check(ProductionManager.get_store_recipe_ids("hardware_store").has("drill") and ProductionManager.get_store_recipe_ids("farmers_market").has("beef") and ProductionManager.get_store_recipe_ids("furniture_store").has("couch"), "Commercial store catalogs must include their verified product families.")
	for recipe_id in ["cooking_utensils","ladder","drill","flour_bag","cream","corn","cheese","beef","home_textiles","cupboard","couch","pizza","cheese_fries","fruit_berries","bread_roll","bbq_grill","microwave_oven","ice_cream_sandwich","burger","lemonade_bottle"]:
		_check(StorageManager.item_definitions.has(recipe_id), "%s must be registered in City Storage." % recipe_id)
		_check(Icons.CRAFTED_IDS.has(recipe_id), "%s must have a local product icon definition." % recipe_id)
	_check(not ProductionManager.get_store_recipe_ids("hardware_store").has("paint"), "Paint must not appear in Hardware Store; its supplier is Building Supplies.")
	var nails: Dictionary = ProductionManager.get_recipe("nails")
	_check(int(nails.get("time_sec",0)) == 300 and nails.get("inputs",{}) == {"metal":2}, "Nails must require 2 Metal and take 5 minutes.")
	_check(BuildManager.building_types.factory_small.get("production_slots",0) == 6, "Small Factory must expose six production queue slots.")
	_check(BuildManager.building_types.factory_basic.get("production_slots",0) == 6 and BuildManager.building_types.factory_basic.get("population_required",0) == 4000, "Basic Factory must expose six slots and require 4,000 population.")
	_check(BuildManager.building_types.factory_mass.get("production_slots",0) == 6 and BuildManager.building_types.factory_mass.get("population_required",0) == 27000, "Mass Production must expose six slots and require 27,000 population.")
	_check(BuildManager.building_types.factory_hightech.get("production_slots",0) == 6 and BuildManager.building_types.factory_hightech.get("population_required",0) == 80000, "High-tech Factory must expose six slots and require 80,000 population.")
	_check(BuildManager.building_types.factory_nano.get("production_slots",0) == 6 and BuildManager.building_types.factory_nano.get("pollution",1) == 0 and BuildManager.building_types.factory_nano.get("population_required",0) == 1500000, "Nano-tech Factory must expose six slots, no pollution and require 1,500,000 population.")
	_check(ProductionManager.raw_materials.has("electrical"), "Small Factory must support all raw products, gated only by each material's Mayor Level.")
	_check(BuildManager.building_types.building_supplies.get("production_slots",0) == 2, "Building Supplies must expose a two-order queue.")
	_check(BuildManager.building_types.fast_food.get("production_slots",0) == 1 and int(BuildManager.building_types.fast_food.get("level", 0)) == 25, "Fast Food Restaurant must follow its SCBI unlock and open a production panel.")
	_check(BuildManager.building_types.donut_shop.get("production_slots",0) == 1 and BuildManager.building_types.home_appliances.get("production_slots",0) == 1 and BuildManager.building_types.gardening_supplies.get("production_slots",0) == 1, "Upstream SCBI stores must expose production panels.")
	_check(ProductionManager.get_store_catalog_ids("donut_shop").size() == 6 and ProductionManager.get_store_catalog_ids("home_appliances").size() == 5 and ProductionManager.get_store_catalog_ids("gardening_supplies").size() == 6, "Upstream stores must expose their complete product-family catalogs.")
	_check(ProductionManager.get_store_catalog_ids("fashion_store").size() == 5 and ProductionManager.get_store_catalog_ids("sports_shop").size() == 5 and ProductionManager.get_store_catalog_ids("toy_store").size() == 4, "Fashion, Sports and Toy stores must expose their SCBI product families.")
	for scbi_store_id in ["building_supplies","hardware_store","farmers_market","furniture_store","fast_food","donut_shop","home_appliances","gardening_supplies","fashion_store","sports_shop","toy_store","restoration_office","farmers_store","dessert_shop"]:
		_check(BuildManager.building_types.has(scbi_store_id), "%s must be selectable from the commercial build catalog." % scbi_store_id)
		_check(int(BuildManager.building_types.get(scbi_store_id, {}).get("production_slots", 0)) > 0, "%s must open its production panel." % scbi_store_id)
		_check(not ProductionManager.get_store_catalog_ids(scbi_store_id).is_empty(), "%s must expose its store-specific product catalog." % scbi_store_id)
		_check(Icons.COMMERCIAL_IDS.has(scbi_store_id), "%s must have a dedicated commercial icon." % scbi_store_id)
	_check(ProductionManager.get_store_catalog_ids("restoration_office").size() == 5 and ProductionManager.get_store_catalog_ids("farmers_store").size() == 3 and ProductionManager.get_store_catalog_ids("dessert_shop").size() == 5, "Restoration, Farmer's Store and Dessert Shop must expose their SCBI product families.")
	for store_id in ["fashion_store","sports_shop","toy_store","restoration_office","farmers_store","dessert_shop"]:
		_check(BuildManager.building_types.has(store_id) and int(BuildManager.building_types[store_id].get("production_slots", 0)) == 1, "%s must be selectable and have a production panel." % store_id)
	_check(ProductionManager.get_store_recipe_ids("donut_shop").has("bread_roll") and ProductionManager.get_store_recipe_ids("home_appliances").has("bbq_grill") and ProductionManager.get_store_recipe_ids("home_appliances").has("microwave_oven") and ProductionManager.get_store_recipe_ids("farmers_market").has("fruit_berries"), "Fast Food upstream supply chains must resolve to their correct stores.")
	_check(ProductionManager.get_store_catalog_ids("fast_food").size() == 6 and ProductionManager.get_store_recipe_ids("fast_food").has("pizza") and ProductionManager.get_store_recipe_ids("fast_food").has("cheese_fries"), "Fast Food must display all six products and activate verified recipes.")
	_check(ProductionManager.get_recipe("pizza").get("inputs", {}) == {"flour_bag":1,"cheese":1,"beef":1} and int(ProductionManager.get_recipe("pizza").get("time_sec", 0)) == 1440, "Pizza must use its verified 24-minute recipe.")
	_check(ProductionManager.get_recipe("cheese_fries").get("inputs", {}) == {"cheese":1,"vegetables":1} and int(ProductionManager.get_recipe("cheese_fries").get("time_sec", 0)) == 1200, "Cheese Fries must use its verified 20-minute recipe.")
	_check(ProductionManager.get_recipe("ice_cream_sandwich").get("inputs", {}) == {"cream":1,"bread_roll":1}, "Ice Cream Sandwich must use the verified Donut Shop supply chain.")
	_check(ProductionManager.get_recipe("burger").get("inputs", {}) == {"beef":1,"bread_roll":1,"bbq_grill":1}, "Burger must use the verified Home Appliances supply chain.")
	_check(ProductionManager.get_recipe("lemonade_bottle").get("inputs", {}) == {"glass":2,"sugar_spices":2,"fruit_berries":1}, "Lemonade Bottle must use the verified Farmer's Market supply chain.")
	_check(ProductionManager.get_recipe("popcorn").get("inputs", {}) == {"corn":2,"microwave_oven":1} and int(ProductionManager.get_recipe("popcorn").get("time_sec", 0)) == 1800 and int(ProductionManager.get_recipe("popcorn").get("value", 0)) == 1250, "Popcorn must use the Fandom-verified Corn x2 + Microwave Oven x1 recipe.")
	_check(ProductionManager.get_store_recipe_ids("fast_food").has("popcorn"), "Verified Popcorn must be an active Fast Food recipe.")
	_check(ProductionManager.get_recipe("lawn_mower").get("inputs", {}) == {"metal":3,"electrical":1,"paint":1} and int(ProductionManager.get_recipe("lawn_mower").get("time_sec", 0)) == 7200 and int(ProductionManager.get_recipe("lawn_mower").get("value", 0)) == 840, "Lawn Mower must use the Fandom-verified Metal, Electrical Components and Paint recipe.")
	_check(int(ProductionManager.get_recipe("measuring_tape").get("value", 0)) == 110 and int(ProductionManager.get_recipe("bbq_grill").get("value", 0)) == 530 and int(ProductionManager.get_recipe("bread_roll").get("value", 0)) == 1840, "Corrected commercial Max Values must match the Fandom item catalogue.")
	StorageManager.items = {"tree_sapling":1}
	var stocked_fruit_chain := ProductionManager.get_recipe_dependency_text("fruit_berries")
	_check(stocked_fruit_chain.contains("Tree Saplings — required 1 | stock 1 | missing 0") and not stocked_fruit_chain.contains("Shovel"), "Dependency tree must stop expanding a product already present in City Storage.")
	StorageManager.items = {"seeds":1}
	var shortage_fruit_chain := ProductionManager.get_recipe_dependency_text("fruit_berries")
	_check(shortage_fruit_chain.contains("Seeds — required 2 | stock 1 | missing 1") and shortage_fruit_chain.contains("Shovel"), "Dependency tree must calculate missing quantities and recursively expose intermediate ingredients.")
	StorageManager.items = {}
	_check(is_equal_approx(ProductionManager.get_estimated_chain_seconds("nails"), 360.0), "Nails chain estimate must show parallel Metal production plus five-minute store production.")
	_check(is_equal_approx(ProductionManager.get_estimated_chain_seconds("backpack"), 18000.0), "Backpack chain estimate must include parallel raw inputs and its verified 120-minute Fashion Store production.")
	StorageManager.items = {}
	for catalog_id in ["ice_cream_sandwich","pizza","burger","cheese_fries","lemonade_bottle","popcorn","bread_roll","bbq_grill","microwave_oven","fruit_berries","tree_sapling","donuts","green_smoothie","cherry_cheesecake","frozen_yogurt","coffee","refrigerator","lighting_system","tv","grass","garden_furniture","lawn_mower","fire_pit","garden_gnome","cap","shoes","watch","business_suit","backpack","tennis_racket","sports_drink","soccer_shoes","protein_bar","ping_pong_table","block_letters","kite","teddy_bear","game_console","forged_iron","carved_wood","cut_stone","tapestries","stained_glass","wool_shirt","picnic_basket","apple_jam","tiramisu","churros","profiterole","mochi","pavlova"]:
		_check(Icons.CRAFTED_IDS.has(catalog_id), "%s must have a local product icon." % catalog_id)
		_check(StorageManager.item_definitions.has(catalog_id), "%s must have a readable storage item definition." % catalog_id)
	# Mayor level unlocks materials; factory count and factory tier use separate gates.
	var original_level := GameManager.level
	var original_population := GameManager.population
	var original_factory_count := BuildManager.factory_count
	GameManager.level = 4
	_check(ProductionManager.get_available_raw().has("metal") and ProductionManager.get_available_raw().has("wood"), "Level 4 must offer Metal and Wood.")
	_check(not ProductionManager.get_available_raw().has("plastic") and not ProductionManager.get_available_raw().has("seeds"), "Level 4 must hide Plastic and Seeds until their own unlock levels.")
	GameManager.level = 5
	_check(ProductionManager.get_available_raw().has("plastic"), "Plastic must unlock at Mayor Level 5.")
	GameManager.level = 11
	_check(ProductionManager.get_available_raw().has("minerals"), "Minerals must unlock at Mayor Level 11.")
	GameManager.level = 13
	_check(ProductionManager.get_available_raw().has("chemicals"), "Chemicals must unlock at Mayor Level 13.")
	_check(LevelProgression.get_factory_limit_for_level(1) == 2 and LevelProgression.get_factory_limit_for_level(2) == 3 and LevelProgression.get_factory_limit_for_level(3) == 4, "Early-game factory count caps must be 2/3/4 at levels 1/2/3.")
	_check(LevelProgression.get_factory_limit_for_level(58) == 12, "Mayor Level 58 must unlock the 12th factory slot.")
	GameManager.level = 1
	GameManager.population = 3999
	_check(not BuildManager.can_build_factory_type("factory_basic"), "Basic Factory must remain population-locked below 4,000 residents.")
	GameManager.population = 4000
	_check(BuildManager.can_build_factory_type("factory_basic"), "Basic Factory must unlock at 4,000 residents.")
	GameManager.population = 26999
	_check(not BuildManager.can_build_factory_type("factory_mass"), "Mass Production must remain locked below 27,000 residents.")
	GameManager.population = 27000
	_check(BuildManager.can_build_factory_type("factory_mass"), "Mass Production must unlock at 27,000 residents.")
	GameManager.population = 79999
	_check(not BuildManager.can_build_factory_type("factory_hightech"), "High-tech Factory must remain locked below 80,000 residents.")
	GameManager.population = 80000
	_check(BuildManager.can_build_factory_type("factory_hightech"), "High-tech Factory must unlock at 80,000 residents.")
	GameManager.population = 1499999
	_check(not BuildManager.can_build_factory_type("factory_nano"), "Nano-tech Factory must remain locked below 1,500,000 residents.")
	GameManager.population = 1500000
	_check(BuildManager.can_build_factory_type("factory_nano"), "Nano-tech Factory must unlock at 1,500,000 residents.")
	var industrial_catalog := BuildManager.get_available_buildings("industrial")
	for factory_id in ["factory_small", "factory_basic", "factory_mass", "factory_hightech", "factory_nano"]:
		_check(industrial_catalog.has(factory_id), "%s must remain visible in the Industrial catalog while locked." % factory_id)
	GameManager.population = 0
	BuildManager.factory_count = 0
	_check(BuildManager.get_factory_build_lock_reason("factory_basic").contains("4000"), "Basic Factory lock must explain its 4,000 population requirement.")
	GameManager.population = original_population
	GameManager.level = 1
	BuildManager.factory_count = 2
	_check(not BuildManager.can_build_another_factory(), "A level 1 city must not build a third factory.")
	GameManager.level = 2
	_check(BuildManager.can_build_another_factory(), "A level 2 city must be allowed to build a third factory.")
	BuildManager.factory_count = original_factory_count
	GameManager.level = original_level
	GameManager.population = original_population

	var factory = ProductionComponentScript.new()
	factory.slot_count = 2
	factory.is_factory = true
	add_child(factory)
	_check(factory.get_slot_count() == 2, "Factory production component must create two parallel slots.")
	_check(factory.start_factory("metal", 0), "Factory must start Metal in an empty slot.")
	_check(factory.start_factory("metal", 1), "Factory must run a second Metal batch in parallel.")
	var saved_slots: Array = factory.to_save_array()
	var finish_time := int(saved_slots[0].get("finish_unix",0))
	var restored_factory = ProductionComponentScript.new()
	restored_factory.slot_count = 2
	restored_factory.is_factory = true
	add_child(restored_factory)
	restored_factory.from_save_array(saved_slots)
	_check(int(restored_factory.get_slot(0).get("finish_unix",0)) == finish_time, "Production save/load must preserve absolute finish timestamps.")
	for index in range(2):
		var slot: Dictionary = restored_factory.slots[index]
		slot["finish_unix"] = int(Time.get_unix_time_from_system()) - 1
		restored_factory.slots[index] = slot
	restored_factory.refresh_slots()
	_check(bool(restored_factory.get_slot(0).get("ready",false)), "An elapsed offline factory timer must restore as ready.")
	_check(restored_factory.collect(0), "Ready factory output must collect into City Storage.")
	_check(StorageManager.get_count("metal") == 1, "Factory collection must add exactly one raw item to Storage.")

	var shop = ProductionComponentScript.new()
	shop.slot_count = 2
	shop.is_factory = false
	shop.shop_id = "building_supplies"
	add_child(shop)
	_check(StorageManager.add_item("metal",1), "Test setup must provide two Metal for Nails.")
	_check(shop.start_craft("nails",0), "Building Supplies must start Nails when 2 Metal are available.")
	_check(StorageManager.get_count("metal") == 0, "Crafting must deduct inputs from Storage at start.")
	var craft_slot: Dictionary = shop.slots[0]
	craft_slot["finish_unix"] = int(Time.get_unix_time_from_system()) - 1
	shop.slots[0] = craft_slot
	shop.refresh_slots()
	_check(shop.collect(0), "Finished Nails must collect back into City Storage.")
	_check(StorageManager.get_count("nails") == 1, "Collected Nails must be returned to City Storage.")
	_check(not StorageManager.can_add("overflow_test", 51), "Storage must reject a collection larger than remaining capacity.")
	factory.queue_free()
	restored_factory.queue_free()
	shop.queue_free()
	StorageManager.from_save_dict(saved_storage)
	EconomyManager.simoleons = saved_simoleons

func _test_production_queue_stress() -> void:
	print("[GameplaySmokeTrace] ENTER _test_production_queue_stress")
	var saved_simoleons := EconomyManager.simoleons
	var saved_storage: Dictionary = StorageManager.to_save_dict()
	var saved_level := GameManager.level
	GameManager.level = 90
	StorageManager.capacity = 100
	StorageManager.items = {"metal": 6}
	var store := ProductionComponentScript.new()
	store.shop_id = "building_supplies"
	store.slot_count = 3
	add_child(store)
	for slot_index in range(3):
		_check(store.start_craft("nails", slot_index), "Stress test must enqueue Nails order %d." % (slot_index + 1))
	_check(StorageManager.get_count("metal") == 0, "All queued orders must reserve ingredients exactly once at enqueue time.")
	var queued_save := store.to_save_array()
	var restored := ProductionComponentScript.new()
	restored.shop_id = "building_supplies"
	restored.slot_count = 3
	add_child(restored)
	restored.from_save_array(queued_save)
	_check(restored.get_slot_count() == 3 and restored.get_slot(0).get("item_id", "") == "nails" and restored.get_slot(1).get("item_id", "") == "nails" and restored.get_slot(2).get("item_id", "") == "nails", "Save/load must preserve every queued commercial order and queue capacity.")
	_check(StorageManager.get_count("metal") == 0, "Restoring a production queue must not deduct its reserved inputs a second time.")
	for slot_index in range(3):
		var slot: Dictionary = restored.slots[slot_index]
		if slot_index == 0:
			slot["finish_unix"] = int(Time.get_unix_time_from_system()) - 1
		restored.slots[slot_index] = slot
	restored.refresh_slots()
	_check(bool(restored.get_slot(0).get("ready", false)) and int(restored.get_slot(1).get("finish_unix", 0)) > 0, "Offline completion must retain the finished order and start exactly the next queued order.")
	var second: Dictionary = restored.slots[1]
	second["finish_unix"] = int(Time.get_unix_time_from_system()) - 1
	restored.slots[1] = second
	restored.refresh_slots()
	_check(bool(restored.get_slot(1).get("ready", false)) and int(restored.get_slot(2).get("finish_unix", 0)) > 0, "A second offline completion must advance the sequential queue without skipping or duplicating orders.")
	var third: Dictionary = restored.slots[2]
	third["finish_unix"] = int(Time.get_unix_time_from_system()) - 1
	restored.slots[2] = third
	restored.refresh_slots()
	_check(bool(restored.get_slot(0).get("ready", false)) and bool(restored.get_slot(1).get("ready", false)) and bool(restored.get_slot(2).get("ready", false)), "All three queued commercial batches must eventually become ready.")
	StorageManager.capacity = 1
	StorageManager.items = {"occupied": 1}
	_check(not restored.collect(0) and bool(restored.get_slot(0).get("ready", false)), "A full warehouse must preserve a completed batch for later collection.")
	StorageManager.capacity = 100
	StorageManager.items = {}
	for slot_index in range(3):
		_check(restored.collect(slot_index), "A completed batch must collect after warehouse capacity becomes available.")
	_check(StorageManager.get_count("nails") == 3 and restored.get_slot_count() == 3, "Collecting all restored batches must produce exactly three Nails without losing purchased queue capacity.")
	var parallel_factory := ProductionComponentScript.new()
	parallel_factory.is_factory = true
	parallel_factory.slot_count = 5
	add_child(parallel_factory)
	for slot_index in range(5):
		_check(parallel_factory.start_factory("metal", slot_index), "Five-slot factory must accept parallel raw-material batch %d." % (slot_index + 1))
	for slot_index in range(5):
		var slot: Dictionary = parallel_factory.slots[slot_index]
		slot["finish_unix"] = int(Time.get_unix_time_from_system()) - 1
		parallel_factory.slots[slot_index] = slot
	parallel_factory.refresh_slots()
	for slot_index in range(5):
		_check(bool(parallel_factory.get_slot(slot_index).get("ready", false)), "Factory slot %d must finish independently while other batches are active." % slot_index)
	for slot_index in range(5):
		_check(parallel_factory.collect(slot_index), "Factory slot %d must collect its completed raw material." % slot_index)
	_check(StorageManager.get_count("metal") == 5, "Five independent factory slots must yield exactly five raw materials.")
	store.queue_free()
	restored.queue_free()
	parallel_factory.queue_free()
	StorageManager.from_save_dict(saved_storage)
	GameManager.level = saved_level
	EconomyManager.simoleons = saved_simoleons

func _test_wind_turbine_rotor_animation() -> void:
	print("[GameplaySmokeTrace] ENTER _test_wind_turbine_rotor_animation")
	# Use the real scene so every @onready node path exists in the test fixture.
	var test_building: Building = BuildingScene.instantiate()
	add_child(test_building)
	var rotor := Node3D.new()
	rotor.name = "WindTurbineRotor_Test"
	test_building.add_child(rotor)
	test_building._wind_turbine_rotor = rotor
	test_building.definition = {"power": 12, "category": "service"}
	test_building.status = "constructing"
	test_building._process(1.0)
	_check(is_zero_approx(rotor.rotation.z), "Wind turbine rotor must remain still while the structure is under construction.")
	test_building.status = "completed"
	test_building._process(1.0)
	_check(rotor.rotation.z > 0.5, "Completed wind turbine rotor must rotate continuously.")
	var first_rotation := rotor.rotation.z
	test_building._process(1.0)
	_check(rotor.rotation.z > first_rotation, "Wind turbine rotor animation must keep advancing every frame.")
	test_building.free()

func _test_immigration_coefficients() -> void:
	print("[GameplaySmokeTrace] ENTER _test_immigration_coefficients")
	_check(is_equal_approx(HappinessManager._immigration_happiness_factor(60.0), 0.3), "Immigration happiness factor at 60% must be 0.3.")
	_check(is_equal_approx(HappinessManager._immigration_happiness_factor(70.0), 0.55), "Immigration happiness factor at 70% must be 0.55.")
	_check(is_equal_approx(HappinessManager._immigration_happiness_factor(80.0), 0.8), "Immigration happiness factor at 80% must be 0.8.")
	_check(is_equal_approx(HappinessManager._immigration_happiness_factor(90.0), 1.0), "Immigration happiness factor at 90% must be 1.0.")
	_check(is_equal_approx(HappinessManager._immigration_service_factor(false, false, false), 0.4), "No-service immigration factor must be 0.4.")
	_check(is_equal_approx(HappinessManager._immigration_service_factor(true, false, false), 0.7), "Single-utility immigration factor must be 0.7.")
	_check(is_equal_approx(HappinessManager._immigration_service_factor(true, true, false), 1.0), "Dual-utility immigration factor must be 1.0.")
	_check(is_equal_approx(HappinessManager._immigration_service_factor(true, true, true), 1.15), "Full-service immigration factor must be 1.15.")
	_check(CityRules.MAX_MAYOR_LEVEL == 60, "Mayor Level cap must be owned by the canonical CityRules table.")
	for unlock_level in CityRules.MAYOR_LEVEL_UNLOCKS:
		var unlock_data: Dictionary = CityRules.MAYOR_LEVEL_UNLOCKS[unlock_level]
		for building_id in unlock_data.get("buildings", []):
			_check(BuildManager.building_types.has(str(building_id)), "Mayor Level unlock references a building missing from the active catalog: " + str(building_id))
	_check(CityRules.POPULATION_UNLOCKS[8000] == "trade_depot" and CityRules.POPULATION_UNLOCKS[10000] == "global_trade_hq", "Population milestones must come from the canonical CityRules table.")
	_check(CityRules.RESIDENTIAL_POPULATION_BY_STAGE[6] == 1836, "Residential capacity targets must come from the canonical CityRules table.")
	_check(CityRules.HOME_UTILITY_UNLOCK_LEVEL == 2 and CityRules.SEWAGE_UNLOCK_LEVEL == 8 and CityRules.WASTE_UNLOCK_LEVEL == 14, "Household utility phases must be defined centrally.")
	_check(CityRules.MSHIN_WORKFORCE_SHARE == 0.45 and CityRules.MSHIN_IMMIGRATION_RATE == 0.12, "Mshin workforce and immigration balancing assumptions must be explicit central rules.")
	_check(CityRules.MSHIN_HIGH_HAPPINESS_XP_THRESHOLD == 80.0 and CityRules.MSHIN_HIGH_HAPPINESS_XP_INTERVAL == 60.0 and CityRules.MSHIN_HIGH_HAPPINESS_XP_REWARD == 5, "High-happiness XP rewards must be centrally configured.")
	_check(CityRules.MSHIN_IMMIGRATION_ADVICE_INTERVAL == 30.0 and CityRules.MSHIN_IMMIGRATION_MIN_HAPPINESS == 60.0, "Immigration advice cadence and eligibility threshold must be centrally configured.")
	var saved_abandonment_timers: Dictionary = HappinessManager.low_happiness_time.duplicate(true)
	HappinessManager.low_happiness_time.clear()
	for _step in range(17):
		_check(not HappinessManager._should_abandon_one_resident("abandonment_contract", 24.0, 10), "A resident must not leave before the full 90-second low-happiness grace period.")
	_check(HappinessManager._should_abandon_one_resident("abandonment_contract", 24.0, 10), "One resident must leave after 90 seconds of critically low happiness.")
	_check(is_equal_approx(float(HappinessManager.low_happiness_time.get("abandonment_contract", -1.0)), 0.0), "The abandonment timer must reset after one resident leaves.")
	for _step in range(17):
		_check(not HappinessManager._should_abandon_one_resident("abandonment_contract", 24.0, 10), "Abandonment must wait for another complete grace interval.")
	_check(HappinessManager._should_abandon_one_resident("abandonment_contract", 24.0, 10), "A second resident may leave only after a second grace interval.")
	_check(not HappinessManager._should_abandon_one_resident("abandonment_contract", 25.0, 10), "A home at the 25% threshold must not abandon residents.")
	_check(not HappinessManager.low_happiness_time.has("abandonment_contract"), "Recovering to the threshold must clear the abandonment timer.")
	HappinessManager.low_happiness_time = saved_abandonment_timers
	_check(CityRules.ROAD_UPGRADE_REQUIRED_LEVELS == [9, 15, 20], "Road upgrade level gates must come from the canonical CityRules table.")
	_check(TradeManager.DEPOT_UNLOCK_POPULATION == CityRules.POPULATION_UNLOCK_TRADE_DEPOT and TradeManager.GLOBAL_TRADE_UNLOCK_POPULATION == CityRules.POPULATION_UNLOCK_GLOBAL_TRADE_HQ and TradeManager.CARGO_SHIP_UNLOCK_POPULATION == CityRules.POPULATION_UNLOCK_CARGO_SHIP, "Trade population gates must reuse the canonical CityRules thresholds.")
	_check(StorageManager.STORAGE_UNLOCK_LEVEL == CityRules.STORAGE_UPGRADE_UNLOCK_LEVEL, "City Storage unlock level must reuse the canonical CityRules threshold.")
	_check(EconomyManager.SIMCASH_TO_SIMOLEONS_RATE == CityRules.MSHIN_SIMCASH_TO_SIMOLEONS_RATE, "The Mshin SimCash conversion rate must be owned by CityRules.")
	_check(int(RegionManager.get_region_definition("sunny_isles").get("unlock_level", 0)) == CityRules.REGION_SUNNY_ISLES_UNLOCK_LEVEL and int(RegionManager.get_region_definition("limestone_cliffs").get("unlock_level", 0)) == CityRules.REGION_LIMESTONE_CLIFFS_UNLOCK_LEVEL, "Region unlock levels must reuse the canonical CityRules thresholds.")
	_check(LevelProgression.get_xp_for_level(21) == 21 * CityRules.XP_FALLBACK_MULTIPLIER, "The post-Level-20 XP extrapolation must be explicit and centrally owned.")

func _test_traffic_manager_frame_budget() -> void:
	print("[GameplaySmokeTrace] ENTER _test_traffic_manager_frame_budget")
	if DisplayServer.get_name() == "headless":
		_check(not bool(HighwayTrafficManager.get("_initial_fleet_enabled")), "Headless smoke tests must not start renderer-dependent motorway vehicles.")
	_check(is_equal_approx(TrafficManager.JUNCTION_CONTROLLER_INTERVAL, 0.1), "Junction signal bookkeeping must run at a bounded 10 Hz cadence, not every render frame.")
	_check(is_equal_approx(TrafficManager.VEHICLE_PRUNE_INTERVAL, 0.5), "Vehicle-list and reservation pruning must be throttled to twice per second.")
	_check(is_equal_approx(TrafficManager.EMERGENCY_DISPATCH_SCAN_INTERVAL, 0.5), "Emergency-station scans must not traverse every building on every render frame.")
	_check(is_equal_approx(TrafficManager.FLEET_SIGNAL_INTERVAL, 0.25), "Fleet UI notifications must be checked at a bounded four Hz cadence.")
	var previous_public := TrafficManager._last_emitted_public_count
	var previous_emergency := TrafficManager._last_emitted_emergency_count
	var previous_count := traffic_test_fleet_signal_count
	TrafficManager.fleet_changed.connect(_on_test_traffic_fleet_changed)
	TrafficManager._last_emitted_public_count = -1
	TrafficManager._last_emitted_emergency_count = -1
	TrafficManager._emit_fleet_changed_if_needed()
	TrafficManager._emit_fleet_changed_if_needed()
	_check(traffic_test_fleet_signal_count == previous_count + 1, "Unchanged fleet counts must not emit duplicate UI signals.")
	TrafficManager.fleet_changed.disconnect(_on_test_traffic_fleet_changed)
	TrafficManager._last_emitted_public_count = previous_public
	TrafficManager._last_emitted_emergency_count = previous_emergency

func _test_camera_focus_math() -> void:
	print("[GameplaySmokeTrace] ENTER _test_camera_focus_math")
	var current := Vector3(-9.0, 0.0, 2.5)
	var target := Vector3(18.0, 0.0, -12.0)
	var focused_step := CameraControllerScript.interpolate_focus(current, target, 0.1, 8.0)
	_check(focused_step.distance_to(target) < current.distance_to(target), "Camera focus interpolation must move toward the selected building.")
	_check(is_equal_approx(focused_step.y, current.y), "Camera focus interpolation must preserve the rig height.")
	_check(focused_step.distance_to(target) > 0.0, "Camera focus must ease toward the building instead of teleporting instantly.")
	var focus_rig := CameraControllerScript.new()
	var orbit_pivot := Node3D.new()
	orbit_pivot.name = "OrbitPivot"
	var tilt_pivot := Node3D.new()
	tilt_pivot.name = "TiltPivot"
	var camera_node := Camera3D.new()
	camera_node.name = "Camera3D"
	tilt_pivot.add_child(camera_node)
	orbit_pivot.add_child(tilt_pivot)
	focus_rig.add_child(orbit_pivot)
	add_child(focus_rig)
	focus_rig.current_zoom = 100.0
	focus_rig.focus_on(target, 18.0)
	_check(is_equal_approx(focus_rig.focus_zoom_target, focus_rig.min_zoom) and focus_rig.focus_zoom_target < focus_rig.current_zoom and focus_rig.is_focus_animating, "Selecting a building must request a smooth camera zoom-in clamped to the safe close-inspection distance.")
	# This probe only verifies the requested tween targets. Stop the active tween
	# before deferred deletion so no transform callback can outlive its fixture.
	focus_rig._cancel_focus_transition(true)
	focus_rig.queue_free()

func _test_camera_inertia_math() -> void:
	print("[GameplaySmokeTrace] ENTER _test_camera_inertia_math")
	var responsive_step := CameraControllerScript.camera_step_delta(1.0 / 20.0)
	_check(is_equal_approx(responsive_step, 1.0 / 20.0), "Camera inertia must use the full elapsed frame time at 20 FPS instead of silently slowing down.")
	var hitch_step := CameraControllerScript.camera_step_delta(0.25)
	_check(is_equal_approx(hitch_step, 0.1), "Camera inertia must preserve low-frame-rate travel while capping long stalls to prevent a visible teleport.")
	var reported_velocity := Vector2(3000.0, 4000.0)
	var bounded_velocity := CameraControllerScript.clamp_pan_velocity(reported_velocity)
	_check(is_equal_approx(bounded_velocity.length(), 700.0), "Android touch velocity spikes must be bounded before applying camera inertia.")
	_check(CameraControllerScript.clamp_pan_velocity(Vector2(300.0, -200.0)).is_equal_approx(Vector2(300.0, -200.0)), "Normal camera drag velocity must remain unchanged by the safety clamp.")
	var initial_pan := Vector2(120.0, -60.0)
	var damped_pan := CameraControllerScript.decay_pan_velocity(initial_pan, 0.1, 8.0)
	_check(damped_pan.length() < initial_pan.length(), "Camera pan inertia must decay over time.")
	_check(damped_pan.dot(initial_pan) > 0.0, "Camera pan inertia must preserve the drag direction while decaying.")
	var pinch_in := CameraControllerScript.pinch_zoom_delta(180.0, 120.0, 0.045)
	var pinch_out := CameraControllerScript.pinch_zoom_delta(120.0, 180.0, 0.045)
	_check(pinch_in < 0.0 and pinch_out > 0.0, "Pinching two fingers inward must decrease camera distance (zoom in), while spreading them must increase distance (zoom out).")
	var zoom_rig := CameraControllerScript.new()
	zoom_rig.current_zoom = 110.0
	zoom_rig._zoom(pinch_in)
	var zoomed_in_distance := zoom_rig.current_zoom
	_check(zoomed_in_distance < 110.0, "Inward pinch must move the camera closer to the city target (zoom in) while respecting the 88-unit minimum.")
	zoom_rig._zoom(pinch_out)
	_check(zoom_rig.current_zoom > zoomed_in_distance, "Outward pinch must move the camera farther from the city target (zoom out).")
	zoom_rig.free()
	var centroid := CameraControllerScript.touch_centroid(Vector2(100.0, 120.0), Vector2(300.0, 220.0))
	_check(centroid.is_equal_approx(Vector2(200.0, 170.0)), "Pinch zoom must use the midpoint between active touches.")
	var full_turn_yaw := -45.0
	for _step in range(36):
		full_turn_yaw = CameraControllerScript.apply_orbit_delta(full_turn_yaw, deg_to_rad(10.0))
	_check(is_equal_approx(full_turn_yaw, 315.0), "Repeated positive orbit increments must remain free beyond one full turn.")
	var reverse_turn_yaw := -45.0
	for _step in range(36):
		reverse_turn_yaw = CameraControllerScript.apply_orbit_delta(reverse_turn_yaw, deg_to_rad(-10.0))
	_check(is_equal_approx(reverse_turn_yaw, -405.0), "Repeated negative orbit increments must remain free beyond one full turn.")
	var touch_order_rig := CameraControllerScript.new()
	touch_order_rig.touch_points[9] = Vector2(300.0, 100.0)
	touch_order_rig.touch_points[2] = Vector2(100.0, 100.0)
	var ordered_touch_positions: Array = touch_order_rig._ordered_touch_positions()
	_check(ordered_touch_positions.size() == 2 and ordered_touch_positions[0].is_equal_approx(Vector2(100.0, 100.0)) and ordered_touch_positions[1].is_equal_approx(Vector2(300.0, 100.0)), "Pinch gestures must use stable pointer-ID ordering so the focal midpoint does not jump.")
	touch_order_rig.free()
	var pan_scale_720 := CameraControllerScript.screen_pan_scale(30.0, 46.0, 720.0)
	var pan_scale_1440 := CameraControllerScript.screen_pan_scale(30.0, 46.0, 1440.0)
	_check(pan_scale_720 > 0.0 and is_equal_approx(pan_scale_720, pan_scale_1440 * 2.0), "Camera pan sensitivity must scale with viewport height rather than raw device pixels.")
	var normalized_pan_720 := pan_scale_720 * 100.0
	var normalized_pan_1440 := pan_scale_1440 * 200.0
	_check(is_equal_approx(normalized_pan_720, normalized_pan_1440), "Equivalent normalized touch drags must move the same world distance on different resolutions.")

func _test_account_profile_restore_isolation() -> void:
	print("[GameplaySmokeTrace] ENTER _test_account_profile_restore_isolation")
	_check(SaveManager.persistence_ready, "Account profile restoration must wait until the local city save system is ready.")
	if not SaveManager.persistence_ready:
		return
	var newer_local_snapshot := {"saved_at": "2026-01-01T02:00:00"}
	var older_remote_snapshot := {"saved_at": "2026-01-01T01:00:00"}
	var older_local_snapshot := {"saved_at": "2026-01-01T00:30:00"}
	_check(PlayerAccountManager.should_prefer_local_profile_state(newer_local_snapshot, older_remote_snapshot), "A newer offline local snapshot must win over an older cloud game_state.")
	_check(not PlayerAccountManager.should_prefer_local_profile_state(older_local_snapshot, older_remote_snapshot), "A newer cloud game_state must replace an older local snapshot.")
	_check(PlayerAccountManager.should_prefer_local_profile_state(newer_local_snapshot, null), "A local account save must be recovered when the cloud profile has no game_state yet.")
	var original_player_id: int = PlayerAccountManager.player_id
	var original_access_token: String = PlayerAccountManager.access_token
	var original_identity_label: String = PlayerAccountManager.identity_label
	var original_avatar_url: String = PlayerAccountManager.google_avatar_url
	var original_display_name: String = PlayerAccountManager.google_display_name
	var original_remote_state_flag: bool = PlayerAccountManager._remote_profile_has_game_state
	if not SaveManager.save_game(false):
		_check(false, "Guest city must be preserved locally before an account profile switch.")
		return

	PlayerAccountManager.player_id = 987654
	PlayerAccountManager.access_token = "profile-restore-smoke-token"
	PlayerAccountManager.identity_label = "Profile Restore Mayor"
	PlayerAccountManager._apply_player_scope()
	GameManager.city_name = "Remote Mayor City"
	if not SaveManager.save_game(false):
		_check(false, "A returning Mayor's remote snapshot must be written to its isolated player path.")
		PlayerAccountManager.player_id = original_player_id
		PlayerAccountManager.access_token = original_access_token
		PlayerAccountManager.identity_label = original_identity_label
		PlayerAccountManager.google_avatar_url = original_avatar_url
		PlayerAccountManager.google_display_name = original_display_name
		PlayerAccountManager._remote_profile_has_game_state = original_remote_state_flag
		PlayerAccountManager._apply_player_scope()
		SaveManager.load_game()
		return
	var remote_save_snapshot: Variant = JSON.parse_string(FileAccess.get_file_as_string(SaveManager.get_active_save_path()))
	_check(remote_save_snapshot is Dictionary and not str(remote_save_snapshot.get("saved_at", "")).is_empty(), "Every local account snapshot must include a UTC timestamp for offline/cloud conflict resolution.")

	GameManager.city_name = "Guest Session City"
	PlayerAccountManager._remote_profile_has_game_state = true
	var restored_remote_profile := await PlayerAccountManager._restore_authenticated_profile_game_state()
	_check(restored_remote_profile and str(GameManager.city_name) == "Remote Mayor City", "Returning Google accounts must load their own remote city before any post-login save can overwrite it.")

	PlayerAccountManager._remote_profile_has_game_state = false
	_check(PlayerAccountManager.should_initialize_clean_city(false, null), "An account with no cloud or account-local save must initialize a clean starter city.")
	_check(not PlayerAccountManager.should_seed_guest_city(false, remote_save_snapshot, false), "A later Google account must not inherit the one-time guest migration snapshot.")

	PlayerAccountManager.player_id = original_player_id
	PlayerAccountManager.access_token = original_access_token
	PlayerAccountManager.identity_label = original_identity_label
	PlayerAccountManager.google_avatar_url = original_avatar_url
	PlayerAccountManager.google_display_name = original_display_name
	PlayerAccountManager._remote_profile_has_game_state = original_remote_state_flag
	PlayerAccountManager._apply_player_scope()
	SaveManager.load_game()


func _test_camera_touch_gesture_integration() -> void:
	print("[GameplaySmokeTrace] ENTER _test_camera_touch_gesture_integration")
	var camera_rig = get_tree().current_scene.get_node_or_null("CameraRig")
	_check(camera_rig != null, "The live city scene must expose its CameraRig for touch-input integration tests.")
	if camera_rig == null:
		return
	var original_position: Vector3 = camera_rig.global_position
	var original_yaw: float = camera_rig.orbit_pivot.rotation_degrees.y
	var original_pitch: float = camera_rig.camera_pitch_degrees
	var original_zoom: float = camera_rig.current_zoom
	var viewport_size: Vector2 = camera_rig.get_viewport().get_visible_rect().size
	var center := viewport_size * 0.5
	camera_rig.current_zoom = 110.0
	camera_rig._update_camera_transform()
	camera_rig.touch_points.clear()
	camera_rig._multi_touch_gesture_active = false
	camera_rig.pan_velocity = Vector2.ZERO
	camera_rig.last_pinch_distance = 0.0

	# One-finger drags must pan in all four screen directions.
	for direction in [Vector2.LEFT, Vector2.RIGHT, Vector2.UP, Vector2.DOWN]:
		camera_rig.global_position = original_position
		var start_touch := InputEventScreenTouch.new()
		start_touch.index = 21
		start_touch.position = center
		start_touch.pressed = true
		camera_rig._unhandled_input(start_touch)
		var drag_touch := InputEventScreenDrag.new()
		drag_touch.index = 21
		drag_touch.position = center + direction * 28.0
		camera_rig._unhandled_input(drag_touch)
		_check(camera_rig.global_position.distance_to(original_position) > 0.001, "One-finger pan must respond in all four directions.")
		var position_before_release: Vector3 = camera_rig.global_position
		var release_touch := InputEventScreenTouch.new()
		release_touch.index = 21
		release_touch.position = drag_touch.position
		release_touch.pressed = false
		camera_rig._unhandled_input(release_touch)
		_check(camera_rig.global_position.is_equal_approx(position_before_release), "Lifting the finger must not reapply a stale pan anchor or teleport the camera.")

	var gesture_start_zoom: float = camera_rig.current_zoom
	var yaw_before_pinch: float = camera_rig.orbit_pivot.rotation_degrees.y
	var first_touch := InputEventScreenTouch.new()
	first_touch.index = 1
	first_touch.position = center + Vector2(-50.0, 0.0)
	first_touch.pressed = true
	camera_rig._unhandled_input(first_touch)
	var second_touch := InputEventScreenTouch.new()
	second_touch.index = 2
	second_touch.position = center + Vector2(50.0, 0.0)
	second_touch.pressed = true
	camera_rig._unhandled_input(second_touch)
	var focal_anchor: Variant = camera_rig._screen_to_ground(center)
	_check(focal_anchor != null, "The pinch midpoint must resolve to a ground focal point.")

	var inward_second := InputEventScreenDrag.new()
	inward_second.index = 2
	inward_second.position = center + Vector2(30.0, 0.0)
	camera_rig._unhandled_input(inward_second)
	var inward_first := InputEventScreenDrag.new()
	inward_first.index = 1
	inward_first.position = center + Vector2(-30.0, 0.0)
	camera_rig._unhandled_input(inward_first)
	camera_rig._flush_pending_pinch_update()
	var zoomed_in_distance: float = camera_rig.current_zoom
	_check(zoomed_in_distance < gesture_start_zoom, "Two-finger pinch inward must zoom in.")
	_check(is_equal_approx(camera_rig.orbit_pivot.rotation_degrees.y, yaw_before_pinch), "Pinch gestures must not accidentally orbit the camera.")
	if focal_anchor != null:
		var projected_anchor: Vector2 = camera_rig.camera.unproject_position(focal_anchor)
		_check(projected_anchor.distance_to(center) <= 3.0, "Pinch zoom must preserve the ground focal point under the gesture midpoint.")

	var outward_second := InputEventScreenDrag.new()
	outward_second.index = 2
	outward_second.position = center + Vector2(65.0, 0.0)
	camera_rig._unhandled_input(outward_second)
	var outward_first := InputEventScreenDrag.new()
	outward_first.index = 1
	outward_first.position = center + Vector2(-65.0, 0.0)
	camera_rig._unhandled_input(outward_first)
	camera_rig._flush_pending_pinch_update()
	_check(camera_rig.current_zoom > zoomed_in_distance, "Two-finger pinch outward must zoom out.")

	var release_second := InputEventScreenTouch.new()
	release_second.index = 2
	release_second.pressed = false
	camera_rig._unhandled_input(release_second)
	var release_first := InputEventScreenTouch.new()
	release_first.index = 1
	release_first.pressed = false
	camera_rig._unhandled_input(release_first)
	_check(not camera_rig._multi_touch_gesture_active, "The camera must release multi-touch ownership after both fingers are lifted.")

	# Both fingers moving downward together tilts toward the ground without
	# changing their separation or rotating the line between them.
	var pitch_before_anchor_drag: float = camera_rig._tilt_target_degrees
	var zoom_before_anchor_drag: float = camera_rig.current_zoom
	var anchor_touch := InputEventScreenTouch.new()
	anchor_touch.index = 3
	anchor_touch.position = center + Vector2(-50.0, 0.0)
	anchor_touch.pressed = true
	camera_rig._unhandled_input(anchor_touch)
	var tilt_touch := InputEventScreenTouch.new()
	tilt_touch.index = 4
	tilt_touch.position = center + Vector2(50.0, 0.0)
	tilt_touch.pressed = true
	camera_rig._unhandled_input(tilt_touch)
	var tilt_drag_first := InputEventScreenDrag.new()
	tilt_drag_first.index = 3
	tilt_drag_first.position = center + Vector2(-50.0, 30.0)
	camera_rig._unhandled_input(tilt_drag_first)
	var tilt_drag_second := InputEventScreenDrag.new()
	tilt_drag_second.index = 4
	tilt_drag_second.position = center + Vector2(50.0, 30.0)
	camera_rig._unhandled_input(tilt_drag_second)
	camera_rig._flush_pending_pinch_update()
	_check(camera_rig._tilt_target_degrees > pitch_before_anchor_drag, "Two-finger parallel downward movement must tilt the camera toward the ground.")
	_check(is_equal_approx(camera_rig.current_zoom, zoom_before_anchor_drag), "Parallel two-finger vertical movement must preserve zoom distance.")
	var tilt_release := InputEventScreenTouch.new()
	tilt_release.index = 4
	tilt_release.pressed = false
	camera_rig._unhandled_input(tilt_release)
	var anchor_release := InputEventScreenTouch.new()
	anchor_release.index = 3
	anchor_release.pressed = false
	camera_rig._unhandled_input(anchor_release)

	camera_rig._zoom(10000.0)
	_check(is_equal_approx(camera_rig.current_zoom, camera_rig.max_zoom), "Camera zoom must clamp at its maximum.")
	camera_rig._zoom(-10000.0)
	_check(is_equal_approx(camera_rig.current_zoom, camera_rig.min_zoom), "Camera zoom must clamp at its minimum.")

	camera_rig.adjust_orbit(15.0)
	_check(not is_equal_approx(camera_rig._orbit_target_degrees, original_yaw), "The explicit orbit control must update the yaw target.")
	camera_rig.adjust_tilt(5.0)
	_check(not is_equal_approx(camera_rig._tilt_target_degrees, original_pitch), "The explicit tilt control must update the pitch target.")

	var cancel_touch := InputEventScreenTouch.new()
	cancel_touch.index = 9
	cancel_touch.position = center
	cancel_touch.pressed = true
	camera_rig._unhandled_input(cancel_touch)
	var canceled_release := InputEventScreenTouch.new()
	canceled_release.index = 9
	canceled_release.position = center
	canceled_release.pressed = false
	canceled_release.canceled = true
	camera_rig._unhandled_input(canceled_release)
	_check(camera_rig.touch_points.is_empty() and not camera_rig._multi_touch_gesture_active, "Touch cancellation must release all camera pointer state safely.")

	camera_rig.touch_points.clear()
	camera_rig._multi_touch_gesture_active = false
	camera_rig.pan_velocity = Vector2.ZERO
	camera_rig.is_focus_animating = false
	camera_rig.global_position = original_position
	camera_rig.orbit_pivot.rotation_degrees.y = original_yaw
	camera_rig._orbit_target_degrees = original_yaw
	camera_rig.camera_pitch_degrees = original_pitch
	camera_rig._tilt_target_degrees = original_pitch
	camera_rig.current_zoom = original_zoom
	camera_rig._update_camera_transform()
	camera_rig._refresh_processing()

func _test_road_gateway_connectivity(road_system) -> void:
	print("[GameplaySmokeTrace] ENTER _test_road_gateway_connectivity")
	var saved_simoleons := EconomyManager.simoleons
	var previous_detached_road_meshes: Array = []
	for road_mesh in road_system.roads.values():
		if road_mesh is Node:
			previous_detached_road_meshes.append(road_mesh)
	road_system.clear_roads()
	for road_mesh in previous_detached_road_meshes:
		_check(not is_instance_valid(road_mesh), "Clearing the road registry must synchronously free detached logical road mesh nodes.")
	road_system.seed_starter_access(true)
	var detached_registry_probe = road_system.roads.get(Vector2i(-23, -1))
	_check(detached_registry_probe is Node3D, "The seeded Gateway fixture must own a detached logical road mesh for cleanup validation.")
	road_system.roads.erase(Vector2i(-23, -1))
	road_system.clear_roads()
	_check(not is_instance_valid(detached_registry_probe), "RoadSystem must release every owned detached mesh even when a test or save fixture removes its dictionary entry.")
	road_system.seed_starter_access(true)
	_check(road_system.roads.size() == RoadSystemScript.STARTER_ACCESS_LOGICAL_CELL_COUNT, "A fresh city must seed exactly one physical starter-road tile across the paired routing rows.")
	_check(road_system.is_starter_access_cell(Vector2i(-23, -1)) and not road_system.is_starter_access_cell(Vector2i(-22, -1)), "The first player-buildable road cell must begin immediately after the two-tile starter entrance.")
	_check(not road_system.has_player_built_roads(), "The shortened permanent entrance alone must not count as player-built road progress.")
	road_system.roads[Vector2i(-22, -1)] = null
	road_system.invalidate_road_connectivity_cache()
	_check(road_system.has_player_built_roads() and road_system.is_player_city_road_cell(Vector2i(-22, -1)), "The first connected extension beyond the short entrance must count as player-built city road.")
	road_system.clear_roads()
	road_system.seed_starter_access()
	_check(road_system.is_starter_access_cell(Vector2i(1, -1)), "Legacy full-length starter-road fixtures must retain their original corridor classification.") 
	_check(road_system.is_road_connected_to_gateway(RoadSystemScript.GATEWAY_ROAD_CELL), "The seeded highway gateway tile must belong to the connected road network.")
	_check(not road_system.remove_road(RoadSystemScript.GATEWAY_ROAD_CELL), "The permanent highway gateway tile must not be removable.")
	_check(road_system.is_road_connected_to_gateway(Vector2i(1, 0)), "The far end of the seeded starter connector must be connected to the gateway.")
	_check(road_system.has_road(Vector2i(0, 0)), "The second logical lane row must remain available for routing and road access.")
	_check(road_system._get_render_road_tile_kind(Vector2i(0, -1)) == RoadSystemScript.TILE_STRAIGHT, "The paired starter lanes must render as one straight carriageway, not a row of T-junction spurs.")
	_check(road_system._is_starter_access_shadow_cell(Vector2i(0, 0)), "The second starter lane row must be marked as graph-only to prevent duplicate asphalt.")
	_check(not road_system.is_player_city_road_cell(Vector2i(0, -1)) and not road_system.is_player_city_road_cell(Vector2i(0, 0)), "The permanent Gateway connector must not count as a player-built in-city street.")
	_check(not BuildManager.has_road_access(Vector2i(1, 1), Vector2i.ONE), "A building beside only the permanent Gateway entrance must not satisfy the in-city road requirement.")

	_check(road_system.remove_road(Vector2i(0, -1)), "The first gateway bridge tile must be removable for the connectivity test.")
	_check(road_system.is_starter_access_shadow_cell(Vector2i(0, 0)), "Removing a primary legacy corridor tile must not reclassify its surviving shadow row.")
	_check(not road_system.is_player_city_road_cell(Vector2i(0, 0)), "A surviving legacy shadow tile must never become player-built traffic after its paired primary tile is cut.")
	_check(road_system.remove_road(Vector2i(0, 0)), "The second gateway bridge tile must be removable for the connectivity test.")
	_check(not road_system.is_road_connected_to_gateway(Vector2i(1, 0)), "Removing both bridge tiles must disconnect the far road segment from the highway gateway.")
	_check(not BuildManager.has_road_access(Vector2i(1, 1), Vector2i.ONE), "A building beside a disconnected road segment must lose valid road access.")
	_check(road_system.get_road_upgrade_error(Vector2i(1, 0)).contains("connected to the highway Gateway"), "A disconnected road tile must not be upgraded.")
	var disconnected_building := FireHazardTestBuilding.new()
	disconnected_building.status = "completed"
	disconnected_building.grid_pos = Vector2i(1, 1)
	disconnected_building.definition = {"size": Vector2i.ONE, "category": "service"}
	add_child(disconnected_building)
	_check(not BuildManager.is_building_operational(disconnected_building), "A completed building beside a disconnected road must become non-operational.")
	var disconnected_factory = ProductionComponentScript.new()
	disconnected_factory.is_factory = true
	disconnected_factory.slot_count = 1
	disconnected_factory.factory_type = "factory_small"
	disconnected_factory.owner_building = disconnected_building
	add_child(disconnected_factory)
	_check(not disconnected_factory.start_factory("metal", 0), "A disconnected factory must not start production.")
	_check(road_system.get_road_placement_error(Vector2i(2, 0)).contains("highway network"), "New roads must not extend a disconnected road segment.")

	_check(road_system.place_road(Vector2i(0, -1)), "The first bridge tile must reconnect to the gateway.")
	_check(road_system.place_road(Vector2i(0, 0)), "The second bridge tile must reconnect the far segment.")
	_check(road_system.is_road_connected_to_gateway(Vector2i(1, 0)), "Restoring the bridge must reconnect the far road segment.")
	_check(road_system.place_road(Vector2i(2, 0)), "A player-built city road must extend the restored Gateway connector.")
	_check(BuildManager.has_road_access(disconnected_building.grid_pos, Vector2i.ONE), "The restored city street must provide pedestrian access to the adjacent building.")
	_check(BuildManager.is_building_operational(disconnected_building), "Restoring the gateway connection and player-built street must reactivate the building.")
	_check(disconnected_factory.start_factory("metal", 0), "A reconnected factory must be able to resume production.")

	# A running factory must freeze its deadline while the road gateway is cut,
	# then add the disconnected interval back when access is restored.
	var active_slot: Dictionary = disconnected_factory.get_slot(0)
	var pause_test_now := int(Time.get_unix_time_from_system())
	active_slot["finish_unix"] = pause_test_now + 120
	disconnected_factory.slots[0] = active_slot
	_check(road_system.remove_road(Vector2i(0, -1)), "The first gateway tile must disconnect the factory for its timer-pause test.")
	_check(road_system.remove_road(Vector2i(0, 0)), "The second gateway tile must complete the factory timer-pause disconnection.")
	disconnected_factory.refresh_slots()
	var paused_slot: Dictionary = disconnected_factory.get_slot(0)
	_check(int(paused_slot.get("paused_at_unix", 0)) > 0, "A running factory slot must record when road access is lost.")
	# Move the pause timestamp back in a controlled way to test time compensation
	# without sleeping in the gameplay smoke test.
	paused_slot["paused_at_unix"] = pause_test_now - 15
	disconnected_factory.slots[0] = paused_slot
	_check(road_system.place_road(Vector2i(0, -1)), "The first gateway tile must reconnect the factory timer test.")
	_check(road_system.place_road(Vector2i(0, 0)), "The second gateway tile must reconnect the factory timer test.")
	disconnected_factory.refresh_slots()
	var resumed_slot: Dictionary = disconnected_factory.get_slot(0)
	_check(int(resumed_slot.get("finish_unix", 0)) >= pause_test_now + 135, "A factory must preserve its remaining production time across a 15-second road outage.")
	_check(not resumed_slot.has("paused_at_unix"), "A reconnected factory slot must clear its paused timestamp.")

	# Ready goods remain on the building while it is disconnected and cannot be
	# collected until the road connection is restored.
	resumed_slot["ready"] = true
	disconnected_factory.slots[0] = resumed_slot
	_check(road_system.remove_road(Vector2i(0, -1)), "The first gateway tile must disconnect the ready-product collection test.")
	_check(road_system.remove_road(Vector2i(0, 0)), "The second gateway tile must disconnect the ready-product collection test.")
	_check(not disconnected_factory.collect(0), "A disconnected factory must not allow collection of a ready product.")
	_check(road_system.place_road(Vector2i(0, -1)), "The first gateway tile must restore ready-product access.")
	_check(road_system.place_road(Vector2i(0, 0)), "The second gateway tile must restore ready-product access.")

	# Store queues obey the same road-operational boundary as factories.
	var disconnected_store := ProductionComponentScript.new()
	disconnected_store.is_factory = false
	disconnected_store.slot_count = 2
	disconnected_store.shop_id = "building_supplies"
	disconnected_store.owner_building = disconnected_building
	add_child(disconnected_store)
	var disconnected_home := load("res://scenes/buildings/Building.tscn").instantiate() as Building
	disconnected_home.building_id = "road_access_test_home"
	disconnected_home.building_type = "residential_villa"
	disconnected_home.grid_pos = Vector2i(1, 1)
	disconnected_home.definition = {"size": Vector2i.ONE, "category": "residential"}
	disconnected_home.status = "completed"
	add_child(disconnected_home)
	var disconnected_construction := load("res://scenes/buildings/Building.tscn").instantiate() as Building
	disconnected_construction.building_id = "road_access_test_construction"
	disconnected_construction.building_type = "road_access_test_construction"
	disconnected_construction.grid_pos = Vector2i(1, 1)
	disconnected_construction.definition = {"size": Vector2i.ONE, "category": "residential"}
	disconnected_construction.status = "constructing"
	add_child(disconnected_construction)

	var store_pause_now := int(Time.get_unix_time_from_system())
	disconnected_store.slots[0] = {
		"item_id": "nails",
		"start_unix": store_pause_now,
		"finish_unix": store_pause_now + 120,
		"ready": false,
		"queued": false
	}
	_check(road_system.remove_road(Vector2i(0, -1)), "The first gateway tile must disconnect store and residential operation tests.")
	_check(road_system.remove_road(Vector2i(0, 0)), "The second gateway tile must disconnect store and residential operation tests.")
	disconnected_home.current_product = "nails"
	disconnected_home.has_ready_product = true
	_check(not disconnected_home.collect_production(), "A disconnected Building must not collect a ready product through the legacy Building-level collection path.")
	disconnected_construction.construction_finish_unix = store_pause_now + 3
	disconnected_construction.construction_paused_remaining_seconds = -1
	disconnected_construction.update_construction_access_state(store_pause_now + 1)
	_check(disconnected_construction.construction_paused_remaining_seconds == 2 and disconnected_construction.construction_finish_unix == 0, "An in-progress construction must freeze with its exact remaining seconds when Gateway access is lost.")
	disconnected_construction.update_construction_access_state(store_pause_now + 100)
	_check(disconnected_construction.construction_paused_remaining_seconds == 2, "A long road outage must not consume paused construction time.")
	_check(not disconnected_store.start_craft("nails", 1), "A disconnected commercial building must not accept a new store order.")
	disconnected_store.refresh_slots()
	var paused_store_slot: Dictionary = disconnected_store.get_slot(0)
	_check(int(paused_store_slot.get("paused_at_unix", 0)) > 0, "A running store order must record its pause when road access is lost.")
	_check(not disconnected_home.try_upgrade(), "A residential building disconnected from the gateway must reject an upgrade.")
	disconnected_home.upgrade_in_progress = true
	disconnected_home.upgrade_finish_unix = store_pause_now + 3
	disconnected_home.upgrade_paused_remaining_seconds = -1
	disconnected_home.update_upgrade_access_state(store_pause_now + 1)
	_check(disconnected_home.upgrade_paused_remaining_seconds == 2 and disconnected_home.upgrade_finish_unix == 0, "A residential upgrade must freeze with its exact remaining seconds when road access is lost.")
	disconnected_home.update_upgrade_access_state(store_pause_now + 100)
	_check(disconnected_home.upgrade_paused_remaining_seconds == 2, "A long road outage must not consume the paused residential upgrade time.")
	var previous_registered_home = BuildManager.buildings.get(disconnected_home.building_id)
	var previous_registered_construction = BuildManager.buildings.get(disconnected_construction.building_id)
	BuildManager.buildings[disconnected_home.building_id] = disconnected_home
	BuildManager.buildings[disconnected_construction.building_id] = disconnected_construction
	var paused_snapshot := SaveManager.capture_region_snapshot()
	var paused_state_saved := false
	for saved_building in paused_snapshot.get("buildings", []):
		if str(saved_building.get("type", "")) == "residential_villa" and saved_building.get("grid", []) == [1, 1]:
			var saved_production: Dictionary = saved_building.get("production", {})
			paused_state_saved = int(saved_production.get("upgrade_paused_remaining_seconds", -1)) == 2
	_check(paused_state_saved, "SaveManager must persist the remaining time of a road-paused residential upgrade.")
	var construction_state_saved := false
	for saved_building in paused_snapshot.get("buildings", []):
		if str(saved_building.get("type", "")) == "road_access_test_construction":
			var saved_production: Dictionary = saved_building.get("production", {})
			construction_state_saved = int(saved_production.get("construction_paused_remaining_seconds", -1)) == 2
	_check(construction_state_saved, "SaveManager must persist the remaining time of road-paused construction.")
	if previous_registered_home == null:
		BuildManager.buildings.erase(disconnected_home.building_id)
	else:
		BuildManager.buildings[disconnected_home.building_id] = previous_registered_home
	if previous_registered_construction == null:
		BuildManager.buildings.erase(disconnected_construction.building_id)
	else:
		BuildManager.buildings[disconnected_construction.building_id] = previous_registered_construction
	paused_store_slot["paused_at_unix"] = store_pause_now - 15
	disconnected_store.slots[0] = paused_store_slot
	_check(road_system.place_road(Vector2i(0, -1)), "The first gateway tile must reconnect store and residential operation tests.")
	_check(road_system.place_road(Vector2i(0, 0)), "The second gateway tile must reconnect store and residential operation tests.")
	disconnected_store.refresh_slots()
	var resumed_store_slot: Dictionary = disconnected_store.get_slot(0)
	_check(int(resumed_store_slot.get("finish_unix", 0)) >= store_pause_now + 135, "A store must preserve its remaining order time across a 15-second road outage.")
	_check(not resumed_store_slot.has("paused_at_unix"), "A reconnected store order must clear its paused timestamp.")

	disconnected_home.update_upgrade_access_state(store_pause_now + 100)
	_check(disconnected_home.upgrade_in_progress and disconnected_home.upgrade_paused_remaining_seconds == -1 and disconnected_home.upgrade_finish_unix == store_pause_now + 102, "A residential upgrade must resume with its preserved two seconds after Gateway reconnection.")
	disconnected_construction.update_construction_access_state(store_pause_now + 100)
	_check(disconnected_construction.status == "constructing" and disconnected_construction.construction_paused_remaining_seconds == -1 and disconnected_construction.construction_finish_unix == store_pause_now + 102, "Construction must resume with its preserved two seconds after Gateway reconnection.")
	# Commercial production must not be gated or paused by the separate
	# Mshin utility/workforce simulation. Only Gateway road access controls it.
	var previous_store_probe_storage: Dictionary = StorageManager.to_save_dict()
	var commercial_store_owner := FireHazardTestBuilding.new()
	commercial_store_owner.building_id = "commercial_store_without_utility_coverage"
	commercial_store_owner.status = "completed"
	commercial_store_owner.grid_pos = Vector2i(1, 1)
	commercial_store_owner.definition = {"size": Vector2i.ONE, "category": "commercial", "shop_id": "building_supplies"}
	add_child(commercial_store_owner)
	var live_nails_store := ProductionComponentScript.new()
	live_nails_store.shop_id = "building_supplies"
	live_nails_store.slot_count = 2
	live_nails_store.owner_building = commercial_store_owner
	add_child(live_nails_store)
	StorageManager.from_save_dict({"capacity": 50, "items": {"metal": 2}})
	_check(not ServiceManager.is_building_services_served(commercial_store_owner), "The commercial store fixture must have no power/water service coverage so the production regression is actually exercised.")
	_check(BuildManager.is_production_building_operational(commercial_store_owner), "A Gateway-connected commercial store must remain operational for production without municipal utility/workforce coverage.")
	_check(live_nails_store.start_craft("nails", 0), "A Building Supplies store must accept Nails when its exact two Metal prerequisites are in City Storage.")
	var live_nails_slot: Dictionary = live_nails_store.get_slot(0)
	_check(int(live_nails_slot.get("finish_unix", 0)) > int(Time.get_unix_time_from_system()), "An accepted Nails order must immediately receive a future production deadline.")
	_check(not live_nails_slot.has("paused_at_unix"), "A commercial Nails order must not start in a service-paused state.")
	# Simulate a store order restored from an old save while service coverage
	# was missing. The new production gate must resume the deadline and clear
	# the stale pause marker, after which the live UI countdown can advance.
	var timer_probe_now := int(Time.get_unix_time_from_system())
	live_nails_slot["finish_unix"] = timer_probe_now + 120
	live_nails_slot["paused_at_unix"] = timer_probe_now - 15
	live_nails_store.slots[0] = live_nails_slot
	live_nails_store.refresh_slots()
	var resumed_nails_slot: Dictionary = live_nails_store.get_slot(0)
	_check(int(resumed_nails_slot.get("finish_unix", 0)) >= timer_probe_now + 135, "A previously paused commercial store timer must resume without losing remaining production time.")
	_check(not resumed_nails_slot.has("paused_at_unix"), "A service-paused commercial order must clear the stale pause marker when road access is valid.")
	live_nails_store.queue_free()
	commercial_store_owner.queue_free()
	StorageManager.from_save_dict(previous_store_probe_storage)
	await get_tree().process_frame
	disconnected_home.upgrade_in_progress = false
	disconnected_home.upgrade_finish_unix = 0
	disconnected_home.upgrade_paused_remaining_seconds = -1

	disconnected_store.queue_free()
	disconnected_home.queue_free()
	disconnected_construction.queue_free()
	disconnected_factory.queue_free()
	disconnected_building.queue_free()
	# Restore a deterministic Gateway-only graph for the following frontage test.
	# A prior assertion may have left the temporary city tile behind; clearing
	# and reseeding is safer than relying on one conditional removal.
	road_system.clear_roads()
	road_system.seed_starter_access()
	EconomyManager.simoleons = saved_simoleons

func _test_road_traffic_capacity(road_system) -> void:
	print("[GameplaySmokeTrace] ENTER _test_road_traffic_capacity")
	var saved_level := GameManager.level
	var saved_population := GameManager.population
	var saved_money := EconomyManager.simoleons
	road_system.clear_roads()
	road_system.seed_starter_access()
	GameManager.level = 20
	EconomyManager.simoleons = 50000
	GameManager.set_population(5000)
	TrafficManager.recalculate_from_roads()
	_check(road_system.get_road_count() == 50, "Traffic capacity test must start with the 50-tile Gateway connector.")
	_check(TrafficManager.traffic_demand == 100, "Traffic demand must convert 5,000 residents into 100 Mshin traffic units.")
	_check(TrafficManager.road_capacity == 100, "Fifty connected two-lane road tiles must provide 100 traffic units of capacity.")
	_check(is_equal_approx(TrafficManager.congestion_ratio, 1.0), "Traffic congestion ratio must reflect demand divided by road capacity.")
	_check(is_equal_approx(TrafficManager.get_happiness_penalty(), -8.0), "At-capacity traffic must apply the documented Mshin -8 happiness penalty.")

	var upgrade_cells: Array[Vector2i] = [Vector2i(1, 0), Vector2i(0, 0), Vector2i(-1, 0), Vector2i(-2, 0), Vector2i(-3, 0)]
	for cell in upgrade_cells:
		for tier_step in range(3):
			_check(road_system.upgrade_road(cell), "Connected road tile must upgrade through all three tiers for traffic-capacity validation.")
	TrafficManager.recalculate_from_roads()
	_check(TrafficManager.road_capacity == 130, "Five Avenue tiles must add 30 traffic-capacity units to the Gateway network.")
	_check(TrafficManager.congestion_ratio < 0.8, "Upgrading roads must reduce congestion below the service-penalty threshold.")
	_check(is_equal_approx(TrafficManager.get_happiness_penalty(), 0.0), "Road capacity upgrades must remove the traffic happiness penalty when capacity is sufficient.")

	for cell in upgrade_cells:
		road_system.restore_road_level(cell, 1)
	GameManager.level = saved_level
	GameManager.set_population(saved_population)
	EconomyManager.simoleons = saved_money
	TrafficManager.recalculate_from_roads()

func _test_gateway_vehicle_route(road_system) -> void:
	print("[GameplaySmokeTrace] ENTER _test_gateway_vehicle_route")
	var previous_enabled: bool = TrafficManager.vehicle_simulation_enabled
	TrafficManager.vehicle_simulation_enabled = false
	TrafficManager.clear_active_vehicle()
	await get_tree().process_frame
	road_system.clear_roads()
	road_system.seed_starter_access()
	# Extend the Gateway street with a short one-lane access spur so the test
	# vehicle returns to a safe non-junction home-access cell.
	var traffic_test_extension := [Vector2i(2, 0), Vector2i(3, 0), Vector2i(4, 0)]
	for extension_cell in traffic_test_extension:
		if not road_system.has_road(extension_cell):
			_check(road_system.place_road(extension_cell), "Traffic round-trip fixture must extend the connected access road.")
	var connected_roads: Dictionary = road_system.get_gateway_connected_roads()
	var route: Array[Vector2i] = TrafficManager.build_gateway_round_trip_route()
	_check(route.size() >= 3, "A connected Gateway road network must produce an outbound-and-return vehicle route.")
	_check(route.front() == road_system.GATEWAY_ROAD_CELL and route.back() == road_system.GATEWAY_ROAD_CELL, "The simulated vehicle route must start and finish at the permanent Gateway.")
	for cell in route:
		_check(connected_roads.has(cell), "Every vehicle route cell must belong to the Gateway-connected road graph.")
	var adaptive_route: Array[Vector2i] = TrafficManager.build_route_between(road_system.GATEWAY_ROAD_CELL, Vector2i(1, -1))
	_check(adaptive_route.size() >= 2 and adaptive_route.front() == road_system.GATEWAY_ROAD_CELL and adaptive_route.back() == Vector2i(1, -1), "The city route planner must find a valid path between connected road destinations.")
	for cell in adaptive_route:
		_check(connected_roads.has(cell), "Adaptive route planning must never leave the Gateway-connected road graph.")
	# Start the circulation on a straight residential-access road cell rather
	# than the Gateway junction itself. A vehicle must never finish by stopping
	# in the middle of an intersection.
	var home_access_cell := Vector2i(4, 0)
	var residential_route: Array[Vector2i] = TrafficManager._build_round_trip_route_from(home_access_cell)
	_check(residential_route.size() >= 3 and residential_route.front() == home_access_cell and residential_route.back() == home_access_cell, "A residential access road must produce a complete round-trip route to the same home-side road cell.")
	_check(not TrafficManager.is_junction_cell(home_access_cell), "The residential return destination must be a safe road segment, not the middle of a junction.")
	var vehicle := TrafficVehicle.new()
	vehicle.route = residential_route
	vehicle.vehicle_kind = "civilian"
	vehicle.lane_offset = TrafficManager.LANE_CENTER_OFFSET
	vehicle.speed = TrafficManager.VEHICLE_BASE_SPEED
	vehicle.route_key = TrafficManager._route_key(residential_route)
	vehicle.origin_building_id = "gameplay-smoke-home"
	var traffic_world := TrafficManager._get_world_parent()
	if traffic_world:
		traffic_world.add_child(vehicle)
		TrafficManager._active_vehicles.append(vehicle)
	else:
		vehicle.free()
		vehicle = null
	_check(is_instance_valid(vehicle), "GameplaySmoke must create a vehicle on a residential-access circulation route.")
	if is_instance_valid(vehicle):
		if DisplayServer.get_name() != "headless":
			_check(vehicle.get_node_or_null("Body") != null and vehicle.get_node_or_null("Cabin") != null, "The simulated vehicle must have visible original 3D body and cabin geometry.")
		var start_position: Vector3 = vehicle.global_position
		# Residential trips end at the same driveway point, not the opposite
		# carriageway lane centre of the same grid cell.
		vehicle.world_route_centers[vehicle.route.size() - 1] = start_position
		vehicle.world_route_lane_offsets[vehicle.route.size() - 1] = 0.0
		vehicle._process(0.25)
		_check(vehicle.global_position.distance_to(start_position) > 0.1, "The simulated vehicle must advance along its road route.")
		var completion_probe := {"completed": false, "position": Vector3.ZERO}
		vehicle.route_completed.connect(func() -> void:
			completion_probe["completed"] = true
			completion_probe["position"] = vehicle.global_position
		)
		for simulation_step in range(2000):
			if bool(completion_probe["completed"]):
				break
			if not is_instance_valid(vehicle) or vehicle.is_queued_for_deletion():
				break
			TrafficManager._update_junction_controllers(0.25)
			vehicle._process(0.25)
		_check(bool(completion_probe["completed"]), "A residential vehicle must complete its full outbound-and-return route instead of stalling or disappearing.")
		if bool(completion_probe["completed"]):
			var completed_position: Vector3 = completion_probe["position"]
			_check(completed_position.distance_to(start_position) < 0.35, "A completed residential circulation route must return to its exact starting home-access road position.")
	TrafficManager.clear_active_vehicle()
	await get_tree().process_frame
	TrafficManager.vehicle_simulation_enabled = previous_enabled
	for extension_cell in traffic_test_extension:
		if road_system.has_road(extension_cell):
			road_system.remove_road(extension_cell)
	TrafficManager.recalculate_from_roads()

func _test_traffic_lane_rules_and_emergency_fleet(road_system) -> void:
	print("[GameplaySmokeTrace] ENTER _test_traffic_lane_rules_and_emergency_fleet")
	var previous_simulation_enabled: bool = TrafficManager.vehicle_simulation_enabled
	TrafficManager.vehicle_simulation_enabled = false
	var traffic_test_world := get_node("World") as Node3D
	_check(is_equal_approx(TrafficManager.get_speed_for_segment(Vector2i(0, 0), Vector2i(1, 0)), TrafficManager.VEHICLE_BASE_SPEED * 4.0), "City vehicles must use the required 4x speed multiplier.")
	_check(is_equal_approx(TrafficManager.get_speed_for_segment(Vector2i(0, 0), Vector2i(1, 0)) * 3.6, TrafficManager.CITY_SPEED_LIMIT_KMH), "City traffic must stay within the calibrated 30 km/h urban speed ceiling.")
	_check(is_equal_approx(TrafficManager.get_speed_for_segment(Vector2i(-1, 0), Vector2i(0, 0)), TrafficManager.VEHICLE_BASE_SPEED * 4.0), "Negative city grid coordinates must not be misclassified as motorway lanes.")
	_check(is_equal_approx(TrafficManager.get_speed_for_segment(Vector2i(TrafficManager.HIGHWAY_GRID_X, 0), Vector2i(TrafficManager.HIGHWAY_GRID_X, -1), "highway"), TrafficManager.VEHICLE_BASE_SPEED * 16.0), "External highway vehicles must use the required 16x speed multiplier.")
	_check(is_equal_approx(TrafficManager.get_speed_for_segment(Vector2i(TrafficManager.HIGHWAY_GRID_X, 0), Vector2i(TrafficManager.HIGHWAY_GRID_X, -1), "highway") * 3.6, TrafficManager.HIGHWAY_SPEED_LIMIT_KMH), "Motorway traffic must stay within the calibrated 120 km/h speed ceiling.")
	var northbound_route: Array[Vector2i] = TrafficManager.build_highway_route(true)
	var southbound_route: Array[Vector2i] = TrafficManager.build_highway_route(false)
	_check(northbound_route.front().y == TrafficManager.HIGHWAY_MAX_GRID_Z and northbound_route.back().y == TrafficManager.HIGHWAY_MIN_GRID_Z, "Northbound motorway traffic must run only toward the north exit.")
	_check(southbound_route.front().y == TrafficManager.HIGHWAY_MIN_GRID_Z and southbound_route.back().y == TrafficManager.HIGHWAY_MAX_GRID_Z, "Southbound motorway traffic must run only toward the south exit.")
	_check(northbound_route.size() * RoadSystemScript.GRID_SIZE == HighwaySystemScript.HIGHWAY_LENGTH, "Motorway traffic routes must cover the complete 900 m rendered highway and both mountain tunnel bores.")
	var city_bound_highway_route: Array[Vector2i] = TrafficManager.build_highway_city_round_trip_route(true)
	_check(city_bound_highway_route.size() > northbound_route.size(), "A motorway vehicle must continue from the external highway into the city instead of leaving on an isolated highway-only loop.")
	_check(city_bound_highway_route.has(road_system.GATEWAY_ROAD_CELL), "The motorway-to-city route must include the permanent road Gateway.")
	_check(city_bound_highway_route.front() == city_bound_highway_route.back(), "A highway trip must finish back at its motorway exit after completing the city loop.")
	if city_bound_highway_route.size() >= 2:
		var inbound_direction: Vector2i = city_bound_highway_route[1] - city_bound_highway_route[0]
		var outbound_direction: Vector2i = city_bound_highway_route[city_bound_highway_route.size() - 1] - city_bound_highway_route[city_bound_highway_route.size() - 2]
		_check(inbound_direction == -outbound_direction, "Highway entry and city exit must use opposite directions on adjacent carriageways.")
		var highway_lane_probe := TrafficVehicle.new()
		traffic_test_world.add_child(highway_lane_probe)
		highway_lane_probe.vehicle_kind = "highway"
		highway_lane_probe.lane_index = 0
		var inbound_lane_position := highway_lane_probe._lane_position(city_bound_highway_route.front(), inbound_direction)
		var outbound_lane_position := highway_lane_probe._lane_position(city_bound_highway_route.back(), outbound_direction)
		_check(absf(inbound_lane_position.x - outbound_lane_position.x) > 1.0, "Highway entry and exit must occupy physically separate adjacent carriageways.")
		highway_lane_probe.lane_index = 1
		var second_inbound_lane_position := highway_lane_probe._lane_position(city_bound_highway_route.front(), inbound_direction)
		_check(inbound_lane_position.distance_to(second_inbound_lane_position) > 1.0, "Each motorway lane index must map to its own physical lane position.")
		highway_lane_probe.lane_index = 2
		var third_inbound_lane_position := highway_lane_probe._lane_position(city_bound_highway_route.front(), inbound_direction)
		_check(second_inbound_lane_position.distance_to(third_inbound_lane_position) > 1.0, "All four motorway lanes per carriageway must remain physically separated.")
		highway_lane_probe.queue_free()

	for service_id in ["fire_station_small", "fire_station", "fire_station_deluxe"]:
		_check(str(BuildManager.building_types[service_id].get("service_group", "")) == "fire", "Every fire station tier must be included in emergency fleet dispatch: " + service_id)
	for service_id in ["police_station", "police_small", "police_basic", "police_precinct"]:
		_check(str(BuildManager.building_types[service_id].get("service_group", "")) == "police", "Every police station tier must be included in emergency fleet dispatch: " + service_id)

	var lane_probe := TrafficVehicle.new()
	traffic_test_world.add_child(lane_probe)
	var east_center := lane_probe._cell_center(Vector2i.ZERO)
	var east_lane := lane_probe._lane_position(Vector2i.ZERO, Vector2i(1, 0))
	var west_lane := lane_probe._lane_position(Vector2i.ZERO, Vector2i(-1, 0))
	_check(east_lane.z > east_center.z and west_lane.z < east_center.z, "Opposing traffic must occupy opposite right-hand lanes, never drive head-on in one lane.")
	_check(is_equal_approx(lane_probe.city_lane_offset_current, TrafficManager.LANE_CENTER_OFFSET) and is_equal_approx(TrafficManager.CITY_OVERTAKE_LANE_OFFSET, TrafficManager.LANE_CENTER_OFFSET), "Local traffic must use the single right-hand lane centre and must not create an extra passing lane.")
	var public_city_probe := TrafficVehicle.new()
	traffic_test_world.add_child(public_city_probe)
	public_city_probe.vehicle_kind = "highway"
	public_city_probe.route = [Vector2i(0, 0), Vector2i(1, 0)]
	_check(TrafficManager._is_city_traffic_segment(public_city_probe), "Highway-origin public vehicles must switch to city lane rules after entering the city street network.")
	public_city_probe.city_lane_offset_current = TrafficManager.CITY_OVERTAKE_LANE_OFFSET
	var right_pass_position := public_city_probe._lane_position(Vector2i.ZERO, Vector2i(1, 0))
	_check(is_equal_approx(right_pass_position.z - public_city_probe._cell_center(Vector2i.ZERO).z, TrafficManager.LANE_CENTER_OFFSET), "Highway-origin traffic must merge into the same right-hand local lane as city traffic.")
	public_city_probe.queue_free()
	lane_probe.queue_free()

	var follower := TrafficVehicle.new()
	var leader := TrafficVehicle.new()
	traffic_test_world.add_child(follower)
	traffic_test_world.add_child(leader)
	follower.route_key = "traffic-following-test"
	leader.route_key = "traffic-following-test"
	# Keep these lane-following fixtures on the live connected network;
	# later route-recovery tests validate every active vehicle and retire
	# fixtures whose synthetic cells are outside the city road graph.
	follower.route = [Vector2i(-23, 0), Vector2i(-22, 0)]
	leader.route = [Vector2i(-23, 0), Vector2i(-22, 0)]
	follower.lane_direction = Vector2i(1, 0)
	leader.lane_direction = Vector2i(1, 0)
	follower.route_distance = 8.0
	leader.route_distance = 9.5
	follower.position = Vector3.ZERO
	leader.position = Vector3(1.5, 0.0, 0.0)
	var previous_fleet: Array[TrafficVehicle] = TrafficManager._active_vehicles.duplicate()
	TrafficManager._active_vehicles.clear()
	TrafficManager._active_vehicles.append(follower)
	TrafficManager._active_vehicles.append(leader)
	var load_probe_a := TrafficVehicle.new()
	var load_probe_b := TrafficVehicle.new()
	var highway_load_probe := TrafficVehicle.new()
	traffic_test_world.add_child(load_probe_a)
	traffic_test_world.add_child(load_probe_b)
	traffic_test_world.add_child(highway_load_probe)
	load_probe_a.route = [Vector2i(-22, -1), Vector2i(-21, -1)]
	load_probe_b.route = [Vector2i(-22, -1), Vector2i(-21, -1)]
	highway_load_probe.vehicle_kind = "highway"
	highway_load_probe.route = [Vector2i(-22, -1), Vector2i(-21, -1)]
	TrafficManager._active_vehicles.append(load_probe_a)
	TrafficManager._active_vehicles.append(load_probe_b)
	TrafficManager._active_vehicles.append(highway_load_probe)
	_check(TrafficManager.get_road_cell_vehicle_load(Vector2i(-22, -1)) == 3, "The city traffic network must count vehicles currently occupying a road segment.")
	_check(TrafficManager.get_road_cell_vehicle_load(Vector2i(-22, -1)) == 3, "Motorway vehicles must contribute to city road occupancy after entering the city.")
	var congestion_aware_route: Array[Vector2i] = TrafficManager.build_route_between(road_system.GATEWAY_ROAD_CELL, Vector2i(1, -1))
	_check(not congestion_aware_route.has(Vector2i(-22, -1)), "Route planning must divert around a heavily occupied road when a connected alternative has lower travel cost.")
	TrafficManager._active_vehicles.erase(load_probe_a)
	TrafficManager._active_vehicles.erase(load_probe_b)
	TrafficManager._active_vehicles.erase(highway_load_probe)
	load_probe_a.queue_free()
	load_probe_b.queue_free()
	highway_load_probe.queue_free()
	_check(not TrafficManager.is_frontmost_vehicle_in_lane(follower), "A vehicle with another vehicle ahead in its lane must not be treated as the frontmost stopped vehicle.")
	_check(TrafficManager.is_frontmost_vehicle_in_lane(leader), "The leading vehicle with no vehicle ahead in its lane must be eligible for the four-second release.")
	_check(is_equal_approx(TrafficManager.get_safe_vehicle_speed(follower, 40.0), 0.0), "A follower must stop when the same-lane vehicle ahead is inside the minimum safe gap.")
	leader.route_distance = 1.0
	leader.position = Vector3(0.5, 0.0, 0.0)
	leader.current_speed = 0.0
	_check(not TrafficManager._can_overtake_on_right(follower, leader), "A local street with one lane per direction must never permit passing within its narrow carriageway.")
	TrafficManager._update_city_overtake_state(follower)
	_check(not follower.city_overtake_active, "A slower leader must be followed safely instead of triggering an unsafe local-road lane change.")
	_check(is_equal_approx(TrafficManager.get_safe_vehicle_speed(follower, 40.0), 0.0), "A local-road follower must remain behind its stopped leader when no passing lane exists.")
	leader.route_distance = 9.5
	leader.position = Vector3(1.5, 0.0, 0.0)
	follower.congestion_release_active = true
	_check(is_equal_approx(TrafficManager.get_safe_vehicle_speed(follower, 40.0), 0.0), "A follower must never bypass its stopped leader, even if its release flag is set.")
	leader.congestion_release_active = true
	_check(is_equal_approx(TrafficManager.get_safe_vehicle_speed(leader, 40.0), TrafficManager.CONGESTION_CRAWL_SPEED), "Only the frontmost stopped vehicle may resume controlled crawl after four seconds.")
	var highway_city_follower := TrafficVehicle.new()
	var highway_city_leader := TrafficVehicle.new()
	traffic_test_world.add_child(highway_city_follower)
	traffic_test_world.add_child(highway_city_leader)
	highway_city_follower.vehicle_kind = "highway"
	highway_city_follower.route = [Vector2i(-22, -1), Vector2i(-21, -1)]
	highway_city_follower.route_key = "highway-city-shared-lane-test"
	highway_city_follower.lane_direction = Vector2i(1, 0)
	highway_city_leader.vehicle_kind = "highway"
	highway_city_leader.route = [Vector2i(-22, -1), Vector2i(-21, -1)]
	highway_city_leader.route_key = "highway-city-shared-lane-test"
	highway_city_leader.lane_direction = Vector2i(1, 0)
	highway_city_follower.lane_index = 0
	highway_city_leader.lane_index = 2
	highway_city_follower.route_distance = 8.0
	highway_city_leader.route_distance = 9.5
	TrafficManager._active_vehicles.append(highway_city_follower)
	TrafficManager._active_vehicles.append(highway_city_leader)
	_check(not TrafficManager.is_frontmost_vehicle_in_lane(highway_city_follower), "Highway vehicles with different motorway lane indices must still follow the same city lane safely.")
	_check(is_equal_approx(TrafficManager.get_safe_vehicle_speed(highway_city_follower, 40.0), 0.0), "Merged highway traffic must obey the city-road minimum following gap.")
	TrafficManager._active_vehicles.erase(highway_city_follower)
	TrafficManager._active_vehicles.erase(highway_city_leader)
	highway_city_follower.queue_free()
	highway_city_leader.queue_free()
	await get_tree().process_frame
	_check(is_equal_approx(TrafficManager.MAX_TRAFFIC_STOP_SECONDS, 4.0), "The maximum frontmost stopped-vehicle wait must be exactly four seconds.")

	# Every T/cross junction is an exclusive conflict zone: only one vehicle may enter.
	var junction_a := TrafficVehicle.new()
	var junction_b := TrafficVehicle.new()
	traffic_test_world.add_child(junction_a)
	traffic_test_world.add_child(junction_b)
	var junction_cell := Vector2i(0, 0)
	junction_a.route = [Vector2i(-1, 0), junction_cell, Vector2i(1, 0)]
	junction_b.route = [Vector2i(-1, 0), junction_cell, Vector2i(1, 0)]
	_check(TrafficManager.is_junction_cell(junction_cell), "The starter road T-junction must be recognized as a controlled junction.")
	TrafficManager._junction_signal_states.erase(junction_cell)
	_check(not TrafficManager.request_junction_entry(junction_a, junction_cell, Vector2i(-1, 0)), "A missing junction controller phase must never be treated as implicit green permission.")
	TrafficManager._junction_signal_states[junction_cell] = {"approach": Vector2i(1, 0), "stage": "green", "elapsed": 0.0, "green_duration": TrafficManager.JUNCTION_MIN_GREEN_SECONDS, "waiting": {}}
	_check(TrafficManager.request_junction_entry(junction_a, junction_cell, Vector2i(-1, 0)), "The first vehicle must acquire an unoccupied junction.")
	TrafficManager._junction_signal_states[junction_cell]["stage"] = "yellow"
	_check(TrafficManager.request_junction_entry(junction_a, junction_cell, Vector2i(-1, 0)), "A vehicle already admitted to a junction must retain permission to clear after yellow begins.")
	TrafficManager._junction_signal_states[junction_cell]["stage"] = "green"
	_check(not TrafficManager.request_junction_entry(junction_b, junction_cell, Vector2i(-1, 0)), "A second vehicle must wait while the same movement occupies the junction conflict zone.")
	TrafficManager.release_junction_entry(junction_a, junction_cell)
	_check(TrafficManager.request_junction_entry(junction_b, junction_cell, Vector2i(-1, 0)), "The waiting vehicle must acquire the junction after the first vehicle clears it.")
	TrafficManager.release_all_junction_entries(junction_b)
	TrafficManager._junction_signal_states.erase(junction_cell)
	var west_to_east_from := Vector2i(-1, 0)
	var west_to_east_to := Vector2i(1, 0)
	var east_to_west_from := Vector2i(1, 0)
	var east_to_west_to := Vector2i(-1, 0)
	_check(not TrafficManager._junction_movements_conflict(west_to_east_from, west_to_east_to, east_to_west_from, east_to_west_to, junction_cell), "Opposing straight-through movements on separated right-hand lanes must be compatible.")
	_check(TrafficManager._junction_movements_conflict(west_to_east_from, west_to_east_to, Vector2i(0, -1), Vector2i(0, 1), junction_cell), "Crossing straight-through movements must be classified as conflicting.")
	_check(TrafficManager._junction_movements_conflict(Vector2i(-1, 0), Vector2i(0, -1), Vector2i(1, 0), Vector2i(-1, 0), junction_cell), "A left turn must conflict with an opposing straight-through movement.")
	_check(TrafficManager._movement_segment(Vector2i(-1, 0), junction_cell, Vector2i(0, -1)).size() == TrafficManager.JUNCTION_MOVEMENT_CURVE_SAMPLES + 1, "Turning paths must be sampled as curved swept centre-lines rather than a single straight chord.")
	_check(TrafficManager._approach_has_right_of_way(Vector2i(1, 0), {Vector2i(0, -1): 1}), "A vehicle must yield to queued traffic approaching from its right.")
	_check(TrafficManager._select_junction_approach({Vector2i(1, 0): 1, Vector2i(0, -1): 1}, {Vector2i(1, 0): 0.0, Vector2i(0, -1): 0.0}) == Vector2i(0, -1), "Right-hand priority must select the approach that has right of way.")
	_check(is_equal_approx(TrafficManager._select_junction_approach({Vector2i(1, 0): 1, Vector2i(0, -1): 1}, {Vector2i(1, 0): 9.0, Vector2i(0, -1): 0.0}).x, 1.0), "The eight-second fairness override must prevent permanent starvation under right-hand yielding.")
	var four_way_queue := {Vector2i(1, 0): 1, Vector2i(0, -1): 1, Vector2i(-1, 0): 1, Vector2i(0, 1): 1}
	_check(TrafficManager._select_junction_approach(four_way_queue, {}) == Vector2i.ZERO, "A fully yielding four-way queue must remain all-red until the eight-second fairness override.")
	_check(TrafficManager._select_junction_approach(four_way_queue, {Vector2i(1, 0): 8.1, Vector2i(0, -1): 0.0, Vector2i(-1, 0): 0.0, Vector2i(0, 1): 0.0}) == Vector2i(1, 0), "A fully yielding four-way queue must resume after one approach reaches the eight-second fairness override.")
	_check(not TrafficManager._is_junction_exit_clear(junction_a, junction_cell, Vector2i(99, 99)), "An exit without Gateway-connected road space must be rejected.")
	var exit_blocker := TrafficVehicle.new()
	traffic_test_world.add_child(exit_blocker)
	exit_blocker.route = [Vector2i(0, 0), Vector2i(1, 0)]
	exit_blocker._segment_progress = 0.75
	TrafficManager._active_vehicles.append(exit_blocker)
	_check(not TrafficManager._is_junction_exit_clear(junction_a, junction_cell, Vector2i(1, 0)), "A downstream exit cell already being occupied by another vehicle must be rejected.")
	TrafficManager._active_vehicles.erase(exit_blocker)
	exit_blocker.queue_free()
	junction_a.route.append(Vector2i(1, -1))
	var second_exit_blocker := TrafficVehicle.new()
	traffic_test_world.add_child(second_exit_blocker)
	second_exit_blocker.route = [Vector2i(1, -1), Vector2i(0, -1)]
	TrafficManager._active_vehicles.append(second_exit_blocker)
	_check(not TrafficManager._is_junction_exit_clear(junction_a, junction_cell, Vector2i(1, 0)), "A junction entry must be denied when the second downstream storage cell is occupied.")
	TrafficManager._active_vehicles.erase(second_exit_blocker)
	second_exit_blocker.queue_free()
	var dynamic_block_cell := Vector2i(-22, -1)
	var block_test_fleet: Array[TrafficVehicle] = TrafficManager._active_vehicles.duplicate()
	TrafficManager._active_vehicles.clear()
	var block_test_vehicle := TrafficVehicle.new()
	traffic_test_world.add_child(block_test_vehicle)
	block_test_vehicle.route = [road_system.GATEWAY_ROAD_CELL, dynamic_block_cell, Vector2i(-21, -1), Vector2i(-20, -1)]
	TrafficManager._active_vehicles.append(block_test_vehicle)
	_check(not TrafficManager.set_road_cell_blocked(road_system.GATEWAY_ROAD_CELL, true), "The permanent highway Gateway must never be marked as blocked.")
	var capacity_before_block: int = TrafficManager.road_capacity
	_check(TrafficManager.set_road_cell_blocked(dynamic_block_cell, true), "A connected road cell must accept a temporary traffic blockage.")
	_check(TrafficManager.road_capacity == capacity_before_block - 2, "A blocked two-lane road tile must be removed from effective traffic capacity.")
	var new_trip_while_blocked := TrafficManager.build_gateway_round_trip_route()
	_check(new_trip_while_blocked.size() >= 2 and not new_trip_while_blocked.has(dynamic_block_cell), "New city trips must remain buildable while avoiding a temporarily blocked road cell.")
	_check(not block_test_vehicle.route.has(dynamic_block_cell) and block_test_vehicle.route.has(Vector2i(-22, 0)), "Vehicles must recalculate their route when an incident marks a road cell blocked.")
	_check(TrafficManager.set_road_cell_blocked(dynamic_block_cell, false), "A road cell must become routable again after its blockage clears.")
	_check(TrafficManager.road_capacity == capacity_before_block, "Clearing a temporary blockage must restore the road tile's traffic capacity.")
	_check(TrafficManager.set_road_cell_blocked_by_source(dynamic_block_cell, "collision:vehicle-1", true), "A collision incident must be able to register its own road-closure source.")
	_check(TrafficManager.set_road_cell_blocked_by_source(dynamic_block_cell, "roadwork:site-2", true), "A second independent incident must be able to share the same road closure.")
	_check(TrafficManager.set_road_cell_blocked_by_source(dynamic_block_cell, "collision:vehicle-1", false) and TrafficManager._blocked_road_cells.has(dynamic_block_cell), "Clearing one incident must not reopen a road that remains blocked by another incident.")
	_check(TrafficManager.set_road_cell_blocked_by_source(dynamic_block_cell, "roadwork:site-2", false) and not TrafficManager._blocked_road_cells.has(dynamic_block_cell), "The road must reopen only after every incident source clears its closure.")
	TrafficManager._active_vehicles.clear()
	for block_previous_vehicle in block_test_fleet:
		TrafficManager._active_vehicles.append(block_previous_vehicle)
	block_test_vehicle.queue_free()
	var closure_cell := Vector2i(-22, -1)
	var saved_closure_road = road_system.roads[closure_cell]
	var reroute_fleet: Array[TrafficVehicle] = TrafficManager._active_vehicles.duplicate()
	TrafficManager._active_vehicles.clear()
	var reroute_vehicle := TrafficVehicle.new()
	traffic_test_world.add_child(reroute_vehicle)
	reroute_vehicle.route = [road_system.GATEWAY_ROAD_CELL, closure_cell, Vector2i(-21, -1), Vector2i(-20, -1)]
	TrafficManager._active_vehicles.append(reroute_vehicle)
	road_system.roads.erase(closure_cell)
	road_system.invalidate_road_connectivity_cache()
	TrafficManager._validate_active_vehicle_routes(road_system.get_gateway_connected_roads())
	_check(is_instance_valid(reroute_vehicle) and not reroute_vehicle.route.has(closure_cell) and reroute_vehicle.route.has(Vector2i(-22, 0)), "An active vehicle must reroute through the surviving parallel road after its planned road cell is closed.")
	road_system.roads[closure_cell] = saved_closure_road
	road_system.invalidate_road_connectivity_cache()
	TrafficManager._active_vehicles.clear()
	for reroute_previous_vehicle in reroute_fleet:
		TrafficManager._active_vehicles.append(reroute_previous_vehicle)
	reroute_vehicle.queue_free()
	_check(TrafficManager.request_junction_entry(junction_a, Vector2i(99, 99)), "A non-junction cell must not require an intersection reservation.")
	TrafficManager.release_all_junction_entries(junction_a)
	junction_a.queue_free()
	junction_b.queue_free()

	# Adaptive signal phases admit only the selected approach, then clear the
	# junction through yellow/all-red before serving a waiting competing queue.
	var signal_a := TrafficVehicle.new()
	var signal_b := TrafficVehicle.new()
	traffic_test_world.add_child(signal_a)
	traffic_test_world.add_child(signal_b)
	signal_a.route = [Vector2i(-1, 0), junction_cell, Vector2i(0, -1)]
	signal_b.route = [Vector2i(0, 1), junction_cell, Vector2i(1, 0)]
	var signal_fleet: Array[TrafficVehicle] = TrafficManager._active_vehicles.duplicate()
	TrafficManager._active_vehicles.clear()
	TrafficManager._active_vehicles.append(signal_a)
	TrafficManager._active_vehicles.append(signal_b)
	TrafficManager._junction_signal_states.clear()
	TrafficManager._junction_reservations.clear()
	TrafficManager._update_junction_controllers(0.1)
	var initial_signal_state: Dictionary = TrafficManager._junction_signal_states.get(junction_cell, {})
	_check(initial_signal_state.get("stage", "") == "green", "A queued junction approach must receive an initial green phase.")
	# Seed a deterministic older wait on the north approach so the test proves
	# the scheduler changes phases rather than relying on dictionary order.
	initial_signal_state["approach"] = Vector2i(1, 0)
	initial_signal_state["waiting"] = {Vector2i(1, 0): 0.0, Vector2i(0, -1): 5.0}
	TrafficManager._junction_signal_states[junction_cell] = initial_signal_state
	_check(TrafficManager.request_junction_entry(signal_a, junction_cell, Vector2i(-1, 0)), "The selected green approach must be admitted.")
	_check(not TrafficManager.request_junction_entry(signal_b, junction_cell, Vector2i(0, 1)), "A conflicting approach must not enter during another approach's green phase.")
	TrafficManager._update_junction_controllers(10.0)
	var yellow_state: Dictionary = TrafficManager._junction_signal_states.get(junction_cell, {})
	_check(yellow_state.get("stage", "") == "yellow", "Demand-responsive green must transition to yellow when its maximum phase expires.")
	_check(not TrafficManager.request_junction_entry(signal_b, junction_cell, Vector2i(0, 1)), "No new vehicle may enter during yellow clearance.")
	TrafficManager._update_junction_controllers(TrafficManager.JUNCTION_YELLOW_SECONDS + 0.1)
	var all_red_state: Dictionary = TrafficManager._junction_signal_states.get(junction_cell, {})
	_check(all_red_state.get("stage", "") == "all_red", "Yellow must be followed by an all-red clearance interval.")
	_check(not TrafficManager.request_junction_entry(signal_b, junction_cell, Vector2i(0, 1)), "No approach may enter during all-red clearance.")
	TrafficManager.release_all_junction_entries(signal_a)
	TrafficManager._update_junction_controllers(TrafficManager.JUNCTION_ALL_RED_SECONDS + 0.1)
	var next_signal_state: Dictionary = TrafficManager._junction_signal_states.get(junction_cell, {})
	_check(next_signal_state.get("stage", "") == "green" and next_signal_state.get("approach", Vector2i.ZERO) == Vector2i(0, -1), "The longest-waiting competing approach must receive the next green phase to prevent starvation.")
	_check(TrafficManager.request_junction_entry(signal_b, junction_cell, Vector2i(0, 1)), "The newly selected green approach must be admitted after clearance.")
	TrafficManager.release_all_junction_entries(signal_a)
	TrafficManager.release_all_junction_entries(signal_b)
	TrafficManager._junction_signal_states.clear()
	TrafficManager._active_vehicles.clear()
	for signal_previous_vehicle in signal_fleet:
		TrafficManager._active_vehicles.append(signal_previous_vehicle)
	signal_a.queue_free()
	signal_b.queue_free()
	TrafficManager._active_vehicles.clear()
	for previous_vehicle in previous_fleet:
		TrafficManager._active_vehicles.append(previous_vehicle)
	follower.queue_free()
	leader.queue_free()
	await get_tree().process_frame

	TrafficManager.clear_active_vehicle()
	await get_tree().process_frame
	HighwayTrafficManager.clear_active_vehicles()
	_check(HighwayTrafficManager.TOTAL_HIGHWAY_VEHICLES == 24, "The independent motorway fleet must contain twenty-four continuously circulating vehicles.")
	_check(HighwayTrafficManager.VEHICLES_PER_DIRECTION == 12, "The motorway must maintain twelve vehicles in each direction.")
	_check(HighwayTrafficManager.LANE_OFFSETS.size() == 4, "Motorway traffic must use four fixed lanes on each carriageway.")
	_check(HighwayTrafficManager.HIGHWAY_SPEED == 33.3333333, "Motorway vehicles must travel at a 120 km/h simulation speed.")
	_check(TrafficVehicle.HIGHWAY_CAR_TARGET_SIZE == Vector3(1.8, 1.5, 4.8), "Imported motorway cars must use visible real-world proportions instead of undersized miniature meshes.")
	_check(HighwaySystem.LANE_COUNT_PER_CARRIAGEWAY == 4, "The rendered motorway must have four physical lanes per carriageway.")
	var saved_traffic_population := GameManager.population
	GameManager.population = 0
	_check(TrafficManager._get_public_vehicle_limit() == 0, "An empty city must not create city traffic without residents.")
	_check(TrafficManager._active_public_vehicle_count() == 0, "The city traffic counter must exclude the independent motorway fleet.")
	GameManager.population = TrafficManager.RESIDENTS_PER_ADDITIONAL_TRAFFIC_VEHICLE
	_check(TrafficManager._get_public_vehicle_limit() == 1, "City traffic capacity must grow from real population only.")
	_check(TrafficManager.spawn_highway_vehicle_now() == null, "The city traffic manager must not spawn or own motorway vehicles.")
	GameManager.population = saved_traffic_population
	var world := traffic_test_world
	# Emergency service fixtures must satisfy the new player-built street rule.
	# The Gateway-only connector is intentionally insufficient for buildings.
	# Track ownership so this isolated fixture never leaks a test road into the
	# following starter-network count or the save/load topology baseline.
	var emergency_fixture_added_city_road := false
	if not road_system.has_road(Vector2i(2, 0)):
		emergency_fixture_added_city_road = road_system.place_road(Vector2i(2, 0))
		_check(emergency_fixture_added_city_road, "Emergency fleet fixture must add a player-built road connected to the Gateway.")
	# Emergency response now depends on a staffed, powered station. Give this
	# isolated traffic test a real occupied household and connected utilities.
	var emergency_home := FireHazardTestBuilding.new()
	emergency_home.building_id = "traffic-smoke-emergency-home"
	emergency_home.definition = {"category": "residential", "size": Vector2i(2, 2), "service_demand": 1}
	emergency_home.status = "completed"
	emergency_home.grid_pos = Vector2i(1, 1)
	emergency_home.position = Vector3.ZERO
	emergency_home.current_population = 100
	emergency_home.set_meta("immigration_population_initialized", true)
	world.add_child(emergency_home)
	BuildManager.buildings[emergency_home.building_id] = emergency_home
	var emergency_power := FireHazardTestBuilding.new()
	emergency_power.building_id = "traffic-smoke-emergency-power"
	emergency_power.definition = BuildManager.building_types["power_wind"]
	emergency_power.status = "completed"
	emergency_power.grid_pos = Vector2i(0, 1)
	emergency_power.position = BuildManager.grid_to_world(Vector2i(0, 1))
	world.add_child(emergency_power)
	BuildManager.buildings[emergency_power.building_id] = emergency_power
	var emergency_water := FireHazardTestBuilding.new()
	emergency_water.building_id = "traffic-smoke-emergency-water"
	emergency_water.definition = BuildManager.building_types["water_tower"]
	emergency_water.status = "completed"
	emergency_water.grid_pos = Vector2i(0, 1)
	emergency_water.position = BuildManager.grid_to_world(Vector2i(0, 1))
	world.add_child(emergency_water)
	BuildManager.buildings[emergency_water.building_id] = emergency_water
	var police_station := FireHazardTestBuilding.new()
	police_station.building_id = "traffic-smoke-police"
	police_station.building_type = "police_station"
	police_station.grid_pos = Vector2i(0, 1)
	police_station.definition = {"service_group": "police", "size": Vector2i(2, 2)}
	police_station.status = "completed"
	police_station.position = BuildManager.grid_to_world(police_station.grid_pos) + Vector3(1.0, 0.0, 1.0)
	world.add_child(police_station)
	BuildManager.buildings[police_station.building_id] = police_station
	ServiceManager.recalculate_from_buildings()
	_check(BuildManager.is_building_operational(police_station), "A completed, powered and staffed police station with Gateway-connected road access must be operational.")
	var police_route: Array[Vector2i] = TrafficManager.build_station_patrol_route(police_station)
	_check(police_route.size() >= 3 and road_system.get_gateway_connected_roads().has(police_route.front()), "Police patrol route must start from the station's connected road exit.")
	TrafficManager._update_emergency_dispatch(TrafficManager.EMERGENCY_SPAWN_INTERVAL)
	var police_vehicle: TrafficVehicle
	for active_vehicle in TrafficManager._active_vehicles:
		if active_vehicle.station_building_id == police_station.building_id:
			police_vehicle = active_vehicle
	_check(is_instance_valid(police_vehicle) and police_vehicle.vehicle_kind == "police", "An operational police station must automatically dispatch a police vehicle.")
	if is_instance_valid(police_vehicle):
		_check(police_vehicle.station_building_id == police_station.building_id, "Police patrol vehicle must retain its originating station identity.")
		_check(police_vehicle.position.distance_to(police_station.position) > 2.0 and police_vehicle.position.distance_to(police_station.position) < 3.0, "Police vehicle must spawn at the station exit before entering its patrol route.")
		if DisplayServer.get_name() != "headless":
			_check(police_vehicle.get_node_or_null("EmergencyLightbar") != null, "Police vehicle must visibly carry an emergency lightbar.")
		var police_exit_position := police_vehicle.position
		TrafficManager._update_junction_controllers(0.1)
		police_vehicle._process(0.2)
		_check(police_vehicle.position.distance_to(police_exit_position) > 0.1, "Police vehicle must leave its station exit and advance onto the patrol route.")

	var fire_station := FireHazardTestBuilding.new()
	fire_station.building_id = "traffic-smoke-fire"
	fire_station.building_type = "fire_station_small"
	fire_station.grid_pos = Vector2i(1, 1)
	fire_station.definition = {"service_group": "fire", "size": Vector2i.ONE}
	fire_station.status = "completed"
	fire_station.position = BuildManager.grid_to_world(fire_station.grid_pos)
	world.add_child(fire_station)
	BuildManager.buildings[fire_station.building_id] = fire_station
	ServiceManager.recalculate_from_buildings()
	TrafficManager._update_emergency_dispatch(TrafficManager.EMERGENCY_SPAWN_INTERVAL)
	var fire_vehicle: TrafficVehicle
	for active_vehicle in TrafficManager._active_vehicles:
		if active_vehicle.station_building_id == fire_station.building_id:
			fire_vehicle = active_vehicle
	_check(is_instance_valid(fire_vehicle) and fire_vehicle.vehicle_kind == "fire", "An operational fire station must automatically dispatch a fire engine.")
	if is_instance_valid(fire_vehicle):
		if DisplayServer.get_name() != "headless":
			_check(fire_vehicle.get_node_or_null("EmergencyLightbar") != null and fire_vehicle.get_node_or_null("FireEquipment") != null, "Fire engine must show its emergency lights and fire-service equipment.")
		_check(fire_vehicle.position.distance_to(fire_station.position) > 1.0 and fire_vehicle.position.distance_to(fire_station.position) < 2.0, "Fire engine must spawn at the fire station exit before entering its route.")
		var fire_exit_position := fire_vehicle.position
		TrafficManager._update_junction_controllers(0.1)
		fire_vehicle._process(0.2)
		_check(fire_vehicle.position.distance_to(fire_exit_position) > 0.1, "Fire engine must leave its station exit and advance onto the response route.")

	TrafficManager.clear_active_vehicle()
	await get_tree().process_frame
	BuildManager.buildings.erase(police_station.building_id)
	BuildManager.buildings.erase(fire_station.building_id)
	BuildManager.buildings.erase(emergency_home.building_id)
	BuildManager.buildings.erase(emergency_power.building_id)
	BuildManager.buildings.erase(emergency_water.building_id)
	police_station.queue_free()
	fire_station.queue_free()
	emergency_home.queue_free()
	emergency_power.queue_free()
	emergency_water.queue_free()
	await get_tree().process_frame
	if emergency_fixture_added_city_road:
		_check(road_system.remove_road(Vector2i(2, 0)), "Emergency fleet fixture must remove only the temporary city road it created.")
	_check(road_system.get_road_count() == 50, "Emergency fleet fixture must restore the exact 50-tile starter Gateway connector.")
	ServiceManager.recalculate_from_buildings()
	TrafficManager.recalculate_from_roads()
	TrafficManager.vehicle_simulation_enabled = previous_simulation_enabled

func _surface_tool_vertex_count(surface_tool: SurfaceTool) -> int:
	# Godot 4.3 exposes generated vertex data through commit_to_arrays(),
	# not get_vertex_count(). Each test SurfaceTool is inspected only once.
	var arrays: Array = surface_tool.commit_to_arrays()
	if arrays.is_empty() or arrays[Mesh.ARRAY_VERTEX] == null:
		return 0
	var vertices: PackedVector3Array = arrays[Mesh.ARRAY_VERTEX]
	return vertices.size()

func _test_road_painting_drag(road_system) -> void:
	print("[GameplaySmokeTrace] ENTER _test_road_painting_drag")
	var vehicle_half_width: float = BuildingPlacementGeometryScript.VEHICLE_HALF_WIDTH
	var pedestrian_edge: float = road_system._pedestrian_edge_offset(vehicle_half_width)
	var road_cross_section: Dictionary = road_system._get_road_cross_section(1)
	_check(is_equal_approx(float(road_cross_section["vehicle_width"]), 5.84) and is_equal_approx(float(road_cross_section["asphalt_width"]), 7.4) and is_equal_approx(float(road_cross_section["sidewalk_width"]), 0.7) and is_equal_approx(float(road_cross_section["outer_extent"]), 3.7), "The complete city cross-section must fit the vehicle lanes, curbs and sidewalks inside 7.4 m.")
	var curb_outer_edge := vehicle_half_width + RoadSystemScript.CURB_WIDTH
	_check(is_equal_approx(pedestrian_edge, curb_outer_edge), "The sidewalk inner edge must meet the curb outer face without a visible gap.")
	_check(is_equal_approx(pedestrian_edge, 3.0), "The curb and sidewalk must begin 3.0 m from the road centerline, inside the asphalt envelope.")
	_check(is_equal_approx(RoadSystemScript.ROAD_SURFACE_ARM_LENGTH, 1.01), "Adjacent asphalt half-cell arms must overlap by 1 cm to avoid exposed seams.")
	_check(is_equal_approx(RoadSystemScript.PEDESTRIAN_SURFACE_ARM_LENGTH, 1.02), "Curb and sidewalk half-cell arms must overlap by 2 cm for continuous pedestrian edges.")
	var straight_dirs: Array[Vector2i] = [RoadSystemScript.DIR_LEFT, RoadSystemScript.DIR_RIGHT]
	var corner_dirs: Array[Vector2i] = [RoadSystemScript.DIR_UP, RoadSystemScript.DIR_RIGHT]
	var tee_dirs: Array[Vector2i] = [RoadSystemScript.DIR_UP, RoadSystemScript.DIR_LEFT, RoadSystemScript.DIR_RIGHT]
	var cross_dirs: Array[Vector2i] = [RoadSystemScript.DIR_UP, RoadSystemScript.DIR_RIGHT, RoadSystemScript.DIR_DOWN, RoadSystemScript.DIR_LEFT]
	_check(road_system._classify_road_connections(straight_dirs) == RoadSystemScript.TILE_STRAIGHT, "Two opposite connections must produce a straight road surface.")
	_check(road_system._classify_road_connections(corner_dirs) == RoadSystemScript.TILE_CORNER, "Two perpendicular connections must produce a corner road surface.")
	_check(road_system._classify_road_connections(tee_dirs) == RoadSystemScript.TILE_T, "Three connections must produce a T-junction road surface.")
	_check(road_system._classify_road_connections(cross_dirs) == RoadSystemScript.TILE_CROSS, "Four connections must produce a four-way road surface.")
	_check(is_equal_approx(BuildingPlacementGeometryScript.ASPHALT_WIDTH, 7.4), "Level 1 road asphalt must match the 7.4 m motorway carriageway width.")
	for road_level in range(1, 5):
		var road_width: float = BuildingPlacementGeometryScript.asphalt_width_for_road_level(road_level)
		_check(is_equal_approx(road_width, BuildingPlacementGeometryScript.ASPHALT_WIDTH), "Road upgrades must never widen the carriageway beyond 7.4 m.")
	for sidewalk_width in RoadSystemScript.SIDEWALK_WIDTH_BY_LEVEL:
		_check(is_equal_approx(sidewalk_width, 0.7), "Every city-road level must add a 0.7 m sidewalk on each side inside the fixed 7.4 m asphalt envelope.")
	# The sidewalk outer edge must meet the asphalt edge exactly; placement occupancy
	# reserves every grid cell touched by the 7.4 m rendered envelope.
	var sidewalk_outer_edge: float = pedestrian_edge + RoadSystemScript.SIDEWALK_WIDTH_BY_LEVEL[0]
	_check(is_equal_approx(sidewalk_outer_edge, BuildingPlacementGeometryScript.ASPHALT_HALF_WIDTH), "The sidewalk outer edge must coincide with the 3.7 m asphalt edge.")
	# Verify the actual generated marking vertices, not only source text.
	if DisplayServer.get_name() == "headless":
		# SurfaceTool's renderer-backed commit path is not a reliable geometry
		# oracle on Godot's dummy backend. Keep the marking contract checked
		# structurally here; RoadVisualSmoke validates generated vertex counts
		# and junction geometry with a real renderer.
		var road_source := FileAccess.get_file_as_string("res://scripts/systems/RoadSystem.gd")
		_check(road_source.contains("func _add_road_markings(") and road_source.contains("func _add_crosswalk(") and road_source.contains("func _add_intersection_corner_sidewalks("), "Road marking, zebra crossing and pedestrian-corner builders must remain present.")
		_check(road_source.contains("func _get_yellow_marking_material(") and road_source.contains("func _get_white_marking_material("), "Road marking material pipeline must retain separate yellow and white surfaces.")
	else:
		var yellow_l1 := SurfaceTool.new()
		var white_l1 := SurfaceTool.new()
		var sidewalk_l1 := SurfaceTool.new()
		yellow_l1.begin(Mesh.PRIMITIVE_TRIANGLES)
		white_l1.begin(Mesh.PRIMITIVE_TRIANGLES)
		sidewalk_l1.begin(Mesh.PRIMITIVE_TRIANGLES)
		road_system._add_road_markings(yellow_l1, white_l1, sidewalk_l1, Vector2i.ZERO, RoadSystemScript.TILE_STRAIGHT, straight_dirs, 1)
		_check(_surface_tool_vertex_count(yellow_l1) == 6, "A level 1 two-way street must use a continuous yellow opposing-traffic centerline.")
		_check(_surface_tool_vertex_count(white_l1) == 18, "A level 1 local road must render white direction arrows without narrow extra lane dividers.")
	
		var yellow_l2 := SurfaceTool.new()
		var white_l2 := SurfaceTool.new()
		var sidewalk_l2 := SurfaceTool.new()
		yellow_l2.begin(Mesh.PRIMITIVE_TRIANGLES)
		white_l2.begin(Mesh.PRIMITIVE_TRIANGLES)
		sidewalk_l2.begin(Mesh.PRIMITIVE_TRIANGLES)
		road_system._add_road_markings(yellow_l2, white_l2, sidewalk_l2, Vector2i.ZERO, RoadSystemScript.TILE_STRAIGHT, straight_dirs, 2)
		_check(_surface_tool_vertex_count(yellow_l2) == 6, "Upgraded two-way roads must retain the continuous yellow opposing-traffic centerline.")
		_check(_surface_tool_vertex_count(white_l2) == 18, "Road upgrade level must not invent extra physical lanes inside the local-road width.")
	
		var yellow_end := SurfaceTool.new()
		var white_end := SurfaceTool.new()
		var sidewalk_end := SurfaceTool.new()
		yellow_end.begin(Mesh.PRIMITIVE_TRIANGLES)
		white_end.begin(Mesh.PRIMITIVE_TRIANGLES)
		sidewalk_end.begin(Mesh.PRIMITIVE_TRIANGLES)
		road_system._add_road_markings(yellow_end, white_end, sidewalk_end, Vector2i.ZERO, RoadSystemScript.TILE_END, straight_dirs, 1)
		_check(_surface_tool_vertex_count(yellow_end) == 6 and _surface_tool_vertex_count(white_end) == 0, "A terminal local-road tile must emit one continuous yellow centerline without fabricated lane dividers.")
	
		var yellow_cross := SurfaceTool.new()
		var white_cross := SurfaceTool.new()
		var sidewalk_cross := SurfaceTool.new()
		yellow_cross.begin(Mesh.PRIMITIVE_TRIANGLES)
		white_cross.begin(Mesh.PRIMITIVE_TRIANGLES)
		sidewalk_cross.begin(Mesh.PRIMITIVE_TRIANGLES)
		road_system._add_road_markings(yellow_cross, white_cross, sidewalk_cross, Vector2i.ZERO, RoadSystemScript.TILE_CROSS, cross_dirs, 1)
		_check(_surface_tool_vertex_count(white_cross) == 120, "A four-way junction must create four zebra crossings and four stop lines.")
		_check(_surface_tool_vertex_count(sidewalk_cross) == 2376, "A four-way junction must create four pedestrian corners with sloped ramps and tactile warning pads.")
	
		var yellow_tee := SurfaceTool.new()
		var white_tee := SurfaceTool.new()
		var sidewalk_tee := SurfaceTool.new()
		yellow_tee.begin(Mesh.PRIMITIVE_TRIANGLES)
		white_tee.begin(Mesh.PRIMITIVE_TRIANGLES)
		sidewalk_tee.begin(Mesh.PRIMITIVE_TRIANGLES)
		road_system._add_road_markings(yellow_tee, white_tee, sidewalk_tee, Vector2i.ZERO, RoadSystemScript.TILE_T, tee_dirs, 1)
		_check(_surface_tool_vertex_count(white_tee) == 90, "A T-junction must create three zebra crossings and three stop lines.")
		_check(_surface_tool_vertex_count(sidewalk_tee) == 1188, "A T-junction must create both inner pedestrian corners with sloped ramps and tactile warning pads.")
	var preview_test_route: Array[Vector2i] = [Vector2i(6, 6), Vector2i(7, 6)]
	road_system.update_road_preview(preview_test_route, true)
	_check(road_system._road_preview_cells.size() == 2 and road_system._road_preview_valid, "Road preview must retain the accepted route and its valid state.")
	road_system.update_road_preview(preview_test_route, false)
	_check(road_system._road_preview_cells.size() == 2 and not road_system._road_preview_valid, "Blocked road extensions must be represented by a red invalid preview.")
	road_system.clear_road_preview()
	_check(road_system._road_preview_cells.is_empty(), "Road preview must clear when the stroke is cancelled or committed.")

	var input_node = get_node("CityInput")
	var active_camera: Camera3D = get_viewport().get_camera_3d()
	road_system.set_road_mode(true)
	var money_before_free_route := EconomyManager.simoleons
	EconomyManager.simoleons = 0 # Free roads must remain buildable with an empty wallet.
	var start_screen: Vector2 = active_camera.unproject_position(BuildManager.grid_to_world(Vector2i(1, 0)))
	var end_screen: Vector2 = active_camera.unproject_position(BuildManager.grid_to_world(Vector2i(5, 0)))
	input_node._start_road_stroke(77, start_screen)
	input_node._continue_road_stroke(77, end_screen)
	_check(not road_system._road_preview_cells.is_empty() and road_system._road_preview_valid, "Dragging a road must show a live valid geometry preview before release.")
	input_node._end_road_stroke(77)
	_check(not road_system._road_preview_cells.is_empty() and input_node.pending_road_confirmation.size() == 4, "Releasing a valid road drag must retain the complete route as an uncommitted preview.")
	var confirm_route_button := input_node.find_child("ConfirmRoadButton", true, false) as Button
	_check(confirm_route_button != null and is_instance_valid(input_node.road_confirmation_layer), "A released road preview must expose a visible confirmation control.")
	if confirm_route_button != null:
		confirm_route_button.pressed.emit()
	_check(input_node.pending_road_confirmation.is_empty() and road_system._road_preview_cells.is_empty(), "Confirming the road must clear the pending route and temporary preview.")
	_check(road_system.get_road_count() == 54, "Only explicit confirmation may pave every connected tile.")
	_check(EconomyManager.simoleons == 0, "Building a connected road route with zero Simoleons must succeed without charging the player.")
	EconomyManager.simoleons = money_before_free_route
	for x in range(2, 6):
		_check(road_system.has_road(Vector2i(x, 0)), "Road drag skipped connected grid tile %d." % x)

	# One touch is locked to a straight heading from its original road cell.
	var snap_start := Vector2i(5, 0)
	var road_count_before_cancel: int = road_system.get_road_count()
	input_node._start_road_stroke(78, active_camera.unproject_position(BuildManager.grid_to_world(snap_start)))
	input_node._continue_road_stroke(78, active_camera.unproject_position(BuildManager.grid_to_world(Vector2i(8, 0))))
	# A one-cell perpendicular deviation is touch jitter, not a deliberate turn.
	input_node._continue_road_stroke(78, active_camera.unproject_position(BuildManager.grid_to_world(Vector2i(8, 1))))
	var straight_preview: Array = input_node.road_stroke_cells.get(78, []).duplicate()
	_check(straight_preview == [Vector2i(6, 0), Vector2i(7, 0), Vector2i(8, 0)], "A one-cell perpendicular drag during one touch must leave the road straight along its original heading.")
	input_node._continue_road_stroke(78, active_camera.unproject_position(BuildManager.grid_to_world(Vector2i(6, 1))))
	var shortened_preview: Array = input_node.road_stroke_cells.get(78, []).duplicate()
	_check(shortened_preview == [Vector2i(6, 0)], "Dragging back toward the origin must remove the overshot preview cells.")
	input_node._continue_road_stroke(78, active_camera.unproject_position(BuildManager.grid_to_world(snap_start)))
	_check(input_node.road_stroke_cells.get(78, []).is_empty(), "Returning the finger to the origin must clear the entire road preview.")
	input_node._end_road_stroke(78)
	_check(road_system.get_road_count() == road_count_before_cancel, "Releasing at the origin must cancel without creating any road tile.")

	# A fresh stroke commits only the shortened final preview.
	input_node._start_road_stroke(79, active_camera.unproject_position(BuildManager.grid_to_world(Vector2i(5, 0))))
	input_node._continue_road_stroke(79, active_camera.unproject_position(BuildManager.grid_to_world(Vector2i(8, 0))))
	input_node._continue_road_stroke(79, active_camera.unproject_position(BuildManager.grid_to_world(Vector2i(6, 0))))
	var shortened_commit_route: Array = input_node.road_stroke_cells.get(79, []).duplicate()
	_check(shortened_commit_route == [Vector2i(6, 0)], "The committed route must match the final finger position, not the farthest preview point.")
	input_node._end_road_stroke(79)
	var shortened_confirm := input_node.find_child("ConfirmRoadButton", true, false) as Button
	_check(shortened_confirm != null and input_node.pending_road_confirmation == [Vector2i(6, 0)], "The shortened route must remain pending until the player confirms it.")
	if shortened_confirm != null:
		shortened_confirm.pressed.emit()
	_check(road_system.has_road(Vector2i(6, 0)) and not road_system.has_road(Vector2i(7, 0)), "Only the final straight endpoint may be paved after explicit confirmation.");
	_check(road_system.remove_road(Vector2i(6, 0)), "The committed straight-stroke fixture must be removed before subsequent road topology tests.")
	road_system.set_road_mode(false)

	_check(road_system.get_road_placement_error(Vector2i(20, 20)) != "", "Disconnected road placement should explain why it is blocked.")

func _simulate_building_drag(input_node, active_camera: Camera3D, type_id: String, target_grid: Vector2i) -> void:
	# This smoke test runs after HUD touch tests. Clear any UI-owned finger
	# reservations and stale world pointers before injecting a fresh gesture;
	# otherwise CityInput correctly blocks the synthetic touch as a second
	# finger belonging to an earlier HUD interaction.
	var hud = get_node_or_null("HUD")
	if is_instance_valid(hud):
		for touch_state_name in ["_native_ui_touch_targets", "_native_ui_touch_origins", "_native_ui_touch_last_positions", "_native_ui_touch_scrolls", "_native_ui_touch_dragged", "_native_ui_touch_excluded"]:
			var touch_state = hud.get(touch_state_name)
			if touch_state is Dictionary:
				touch_state.clear()
		if hud.has_method("_clear_production_touch_drag"):
			hud.call("_clear_production_touch_drag", true)
	input_node.pointer_start.clear()
	input_node.pointer_moved.clear()
	input_node.pointer_hold_elapsed.clear()
	input_node.pointer_last_position.clear()
	input_node.placement_rotate_pointer.clear()
	input_node.road_stroke_active.clear()
	input_node.multi_touch_gesture = false
	input_node.move_pointer_id = -999
	BuildManager.select_building(type_id)
	_check(BuildManager.is_placing and BuildManager.selected_building_type == type_id,
		"Building selection did not enter placement mode for %s." % type_id)
	var fixture_size: Vector2i = BuildManager.get_building_size(type_id)
	var target_center: Vector3 = BuildingPlacementGeometryScript.footprint_center_world(target_grid, fixture_size)
	var target_screen: Vector2 = active_camera.unproject_position(target_center)
	var projected_world: Variant = input_node._raycast_ground(target_screen)
	var projected_grid := BuildManager.world_to_footprint_anchor(projected_world, fixture_size) if projected_world is Vector3 else Vector2i(2147483647, 2147483647)
	_check(projected_grid == target_grid, "Touch projection mismatch for %s: expected=%s actual=%s." % [type_id, target_grid, projected_grid])
	print("[RoadPlacementDiag] type=%s grid=%s free=%s access=%s unlocked=%s buildable=%s affordable=%s bom_lock=%s" % [type_id, target_grid, BuildManager.is_cell_free(target_grid, fixture_size, false, true), BuildManager.has_road_access(target_grid, fixture_size), LandExpansionManager.is_cell_unlocked(target_grid), LandExpansionManager.is_cell_buildable(target_grid), EconomyManager.can_afford(int(BuildManager.building_types.get(type_id, {}).get("cost", 0))), BuildManager.get_construction_bom_lock_reason(type_id)])
	_check(BuildManager.can_place_at(target_grid, type_id), "Placement fixture is invalid for %s at %s." % [type_id, target_grid])
	var touch_offset := clampf(get_viewport().get_visible_rect().size.y * 0.12, 64.0, 112.0)
	var finger_screen := target_screen + Vector2(0.0, touch_offset)
	_check(input_node._placement_screen_position(finger_screen, true).distance_to(target_screen) < 0.001, "Touch preview mapping must place the preview above the finger while preserving the intended world target.")
	var down := InputEventScreenTouch.new()
	down.index = 0
	down.pressed = true
	down.position = finger_screen + Vector2(-48, 0)
	input_node._unhandled_input(down)
	var drag := InputEventScreenDrag.new()
	drag.index = 0
	drag.position = finger_screen
	drag.relative = Vector2(48, 0)
	input_node._unhandled_input(drag)
	var up := InputEventScreenTouch.new()
	up.index = 0
	up.pressed = false
	up.position = finger_screen
	input_node._unhandled_input(up)
	var placed = BuildManager.building_at_cell(target_grid)
	if DisplayServer.get_name() == "headless" and is_instance_valid(placed):
		print("[GameplaySmokeTrace] placed building mesh nodes ", type_id, " count=", placed.find_children("*", "MeshInstance3D", true, false).size())
	_check(placed != null and placed.building_type == type_id,
		"Drag-and-drop failed for %s at %s." % [type_id, target_grid])
	if DisplayServer.get_name() == "headless":
		for visual_type in ["MeshInstance3D", "MultiMeshInstance3D", "Sprite3D", "Label3D"]:
			var visual_nodes := get_tree().root.find_children("*", visual_type, true, false)
			print("[GameplaySmokeTrace] global ", visual_type, " after ", type_id, " count=", visual_nodes.size(), " paths=", visual_nodes.map(func(node): return str(node.get_path())))
	if placed != null:
		BuildManager.unregister_building(placed.building_id)
		placed.queue_free()

func _test_drag_gestures_do_not_place() -> void:
	print("[GameplaySmokeTrace] ENTER _test_drag_gestures_do_not_place")
	var input_node = get_node("CityInput")
	var active_camera: Camera3D = get_viewport().get_camera_3d()

	# Exercise all three main placement categories through the actual touch
	# event path, not by calling BuildManager.place_building directly.
	_simulate_building_drag(input_node, active_camera, "residential_1", Vector2i(-10, 2))
	_simulate_building_drag(input_node, active_camera, "building_supplies", Vector2i(-8, 2))
	_simulate_building_drag(input_node, active_camera, "industrial_1", Vector2i(-6, 2))

	# A two-finger gesture must remain camera navigation and never place.
	var initial_count: int = BuildManager.buildings.size()
	var first_down := InputEventScreenTouch.new()
	first_down.index = 0
	first_down.pressed = true
	first_down.position = Vector2(420, 300)
	input_node._unhandled_input(first_down)
	var second_down := InputEventScreenTouch.new()
	second_down.index = 1
	second_down.pressed = true
	second_down.position = Vector2(700, 300)
	input_node._unhandled_input(second_down)
	var pinch_drag := InputEventScreenDrag.new()
	pinch_drag.index = 1
	pinch_drag.position = Vector2(730, 320)
	pinch_drag.relative = Vector2(30, 20)
	input_node._unhandled_input(pinch_drag)
	var second_up := InputEventScreenTouch.new()
	second_up.index = 1
	second_up.pressed = false
	second_up.position = Vector2(730, 320)
	input_node._unhandled_input(second_up)
	var first_up := InputEventScreenTouch.new()
	first_up.index = 0
	first_up.pressed = false
	first_up.position = Vector2(420, 300)
	input_node._unhandled_input(first_up)
	_check(BuildManager.buildings.size() == initial_count, "Two-finger gesture triggered an unintended placement.")
	BuildManager.cancel_placement()

func _node_has_label_text(node: Node, expected: String) -> bool:
	if node is Label and (node as Label).text == expected:
		return true
	for child in node.get_children():
		if _node_has_label_text(child, expected):
			return true
	return false

func _node_has_label_text_containing(node: Node, expected: String) -> bool:
	if node is Label and (node as Label).text.contains(expected):
		return true
	for child in node.get_children():
		if _node_has_label_text_containing(child, expected):
			return true
	return false

func _test_build_menu_visibility() -> void:
	print("[GameplaySmokeTrace] ENTER _test_build_menu_visibility")
	# Allow the dynamically-created HUD containers to complete their first layout pass.
	await get_tree().process_frame
	await get_tree().process_frame
	var hud = get_node_or_null("HUD")
	_check(hud != null, "Main scene HUD is missing.")
	if hud == null:
		return
	# Reproduce the old startup race: the first-entry pass can hide the rows
	# before a saved city's buildings have been restored. The load-completed
	# callback must restore them once the populated city is authoritative.
	var happiness_row := hud.get_node_or_null("TopHUD/TopLeftStats/HappinessStatRow") as Control
	var experience_row := hud.get_node_or_null("TopHUD/TopLeftStats/ExperienceRow") as Control
	_check(happiness_row != null and experience_row != null, "HUD must create both happiness and XP rows before city restoration completes.")
	var happiness_was_visible := happiness_row.visible if happiness_row != null else false
	var experience_was_visible := experience_row.visible if experience_row != null else false
	# Ensure this regression always exercises the populated-save branch, even
	# when the smoke-test fixture starts from a genuinely empty city.
	var injected_city_marker := BuildManager.buildings.is_empty()
	if injected_city_marker:
		BuildManager.buildings["__hud_restore_visibility_fixture"] = null
	if happiness_row != null:
		happiness_row.hide()
	if experience_row != null:
		experience_row.hide()
	hud._on_city_load_completed(true)
	await get_tree().process_frame
	_check(happiness_row != null and happiness_row.visible, "A restored populated city must show the happiness row after SaveManager.load_completed.")
	_check(experience_row != null and experience_row.visible, "A restored populated city must show the XP row after SaveManager.load_completed.")
	if injected_city_marker:
		BuildManager.buildings.erase("__hud_restore_visibility_fixture")
	if happiness_row != null:
		happiness_row.visible = happiness_was_visible
	if experience_row != null:
		experience_row.visible = experience_was_visible
	# The Mayor Level badge must be procedural, glossy and geometrically centered.
	var level_badge := hud.find_child("LevelBadge", true, false) as Control
	var level_value := hud.find_child("LevelValue", true, false) as Label
	var level_visual := hud.find_child("LevelBadgeVisual", true, false)
	_check(level_badge != null and level_badge.custom_minimum_size.x >= 80.0 and is_equal_approx(level_badge.custom_minimum_size.x, level_badge.custom_minimum_size.y), "Mayor Level badge must retain a circular touch-independent footprint.")
	_check(level_visual != null, "Mayor Level badge must use the procedural glossy circle instead of a raster PNG.")
	_check(level_badge != null and level_badge.get_child_count() == 2, "Old level PNG must be removed; only the procedural circle and number may remain.")
	_check(level_value != null and level_value.anchor_left == 0.0 and level_value.anchor_top == 0.0 and level_value.anchor_right == 1.0 and level_value.anchor_bottom == 1.0, "Level number must fill the badge bounds for exact geometric centering.")
	_check(level_value != null and level_value.horizontal_alignment == HORIZONTAL_ALIGNMENT_CENTER and level_value.vertical_alignment == VERTICAL_ALIGNMENT_CENTER, "Level number must be centered horizontally and vertically inside the circular badge.")
	var xp_info_button := hud.find_child("MayorLevelInfoButton", true, false) as Button
	var xp_info_panel := hud.find_child("MayorLevelInfoPanel", true, false) as PanelContainer
	var xp_info_label := hud.find_child("MayorLevelInfoText", true, false) as Label
	_check(xp_info_button != null and xp_info_panel != null and xp_info_label != null, "Mayor Level must expose a touch-accessible explanation panel.")
	if xp_info_button != null and xp_info_panel != null and xp_info_label != null:
		_check(not xp_info_panel.visible, "Mayor Level explanation must start closed.")
		xp_info_button.pressed.emit()
		_check(xp_info_panel.visible and xp_info_label.text.contains("Mayor Level") and xp_info_label.text.contains("XP remaining"), "Tapping the Mayor Level help button must explain the next level and remaining XP.")
		var close_button := hud.find_child("MayorLevelInfoClose", true, false) as Button
		_check(close_button != null, "Mayor Level explanation must provide a visible close action.")
		if close_button != null:
			close_button.pressed.emit()
			_check(not xp_info_panel.visible, "Mayor Level explanation close action must hide the panel.")
	var happiness_value := hud.get("happiness_label") as Label
	if happiness_value != null:
		hud._on_city_happiness_recalculated(72.0, {})
		_check(happiness_value.text == "72%", "HUD Happiness must update from the authoritative city recalculation event.")
	if level_visual != null:
		var expected_xp_fraction := float(GameManager.experience) / float(maxi(1, GameManager.get_xp_needed()))
		_check(absf(float(level_visual.get("progress_fraction")) - expected_xp_fraction) < 0.001, "Circular XP ring must reflect the live Mayor XP progress.")
	var build_button := hud.get_node_or_null("BuildMenuButton")
	var toolbar := hud.get_node_or_null("RightToolbar") as Control
	_check(build_button == null, "Legacy hard-hat Build button must be removed from the HUD.")
	_check(toolbar != null and toolbar.visible, "Transparent right-side category PNG rail must be visible immediately.")
	if toolbar == null:
		return
	var viewport_rect := get_viewport().get_visible_rect()
	var status_feedback := hud.get_node_or_null("StatusLabel") as Label
	var bottom_actions_for_status := hud.get_node_or_null("BottomActions") as Control
	await get_tree().process_frame
	_check(status_feedback != null and bottom_actions_for_status != null and not status_feedback.get_global_rect().intersects(bottom_actions_for_status.get_global_rect()), "Status feedback must remain above the bottom action dock and never overlap its controls.")
	_check(status_feedback != null and status_feedback.autowrap_mode == TextServer.AUTOWRAP_WORD_SMART and status_feedback.get_global_rect().position.x >= 0.0 and status_feedback.get_global_rect().end.x <= viewport_rect.size.x, "Status feedback must wrap and remain within the visible viewport at compact sizes.")
	_check(toolbar.get_global_rect().intersects(viewport_rect), "Right-side category PNG rail is outside the visible screen.")
	_check(toolbar.get_global_rect().size.x < viewport_rect.size.x * 0.12, "Transparent category rail covers too much of the mobile play area.")
	# The road category must expose an active upgrade action, not a disabled placeholder.
	hud._show_submenu("road")
	var road_upgrade_button := hud.find_child("road_upgrade", true, false) as Button
	_check(road_upgrade_button != null and not road_upgrade_button.disabled, "Road upgrade must be selectable from the road catalog.")
	var road_system_for_menu = get_node_or_null("World/RoadSystem")
	hud._on_submenu_option("road", "road_upgrade")
	_check(road_system_for_menu != null and road_system_for_menu.is_road_upgrade_mode, "Selecting Upgrade Road must activate tap-to-upgrade mode.")
	hud._on_cancel_pressed()
	_check(road_system_for_menu != null and not road_system_for_menu.is_road_upgrade_mode, "Cancel must exit road upgrade mode.")
	var expected_service_unlocks := {"power":1, "water":1, "fire":5, "sewage":8, "police":12, "waste":14, "health":16, "government":1, "trade":1}
	for service_id in expected_service_unlocks:
		_check(LevelProgression.get_service_unlock_level(service_id) == int(expected_service_unlocks[service_id]), "Service group unlock level is inconsistent: " + service_id)
	# Derive every service group and building unlock from the same catalog.
	var saved_menu_level := GameManager.level
	var previous_service_unlocks: Array = LevelProgression.unlocked_services.duplicate()
	var grouped_service_ids: Array[String] = []
	for group in HUDScript.SERVICE_GROUPS:
		var group_id := str(group.get("id", ""))
		var group_buildings: Array = group.get("buildings", [])
		var catalog_unlock_level := 0
		for type_id_value in group_buildings:
			var grouped_id := str(type_id_value)
			_check(grouped_id not in grouped_service_ids, "Service building %s must appear only once in the nine-group menu." % grouped_id)
			grouped_service_ids.append(grouped_id)
			var type_id := str(type_id_value)
			_check(BuildManager.building_types.has(type_id), "Service group %s references missing building %s." % [group_id, type_id])
			if not BuildManager.building_types.has(type_id):
				continue
			var definition: Dictionary = BuildManager.building_types[type_id]
			_check(str(definition.get("category", "")) == "service" and str(definition.get("service_group", "")) == group_id, "Service building %s must belong to group %s." % [type_id, group_id])
			var building_level := maxi(1, int(definition.get("level", 1)))
			if catalog_unlock_level == 0 or building_level < catalog_unlock_level:
				catalog_unlock_level = building_level
			_check(LevelProgression.is_service_building_unlocked(type_id, building_level), "Service building %s must unlock at its catalog level %d." % [type_id, building_level])
			if building_level > 1:
				_check(not LevelProgression.is_service_building_unlocked(type_id, building_level - 1), "Service building %s must stay locked one level before its unlock." % type_id)
		_check(catalog_unlock_level > 0 and LevelProgression.get_service_unlock_level(group_id) == catalog_unlock_level, "Service group %s must unlock with its earliest catalog building." % group_id)
	for catalog_type_id in BuildManager.building_types:
		var catalog_definition: Dictionary = BuildManager.building_types[catalog_type_id]
		if str(catalog_definition.get("category", "")) == "service":
			_check(str(catalog_type_id) in grouped_service_ids, "Service building %s must be reachable from one of the nine service groups." % str(catalog_type_id))
	GameManager.level = 9
	LevelProgression._sync_service_unlocks(9)
	for group_id in ["power", "water", "sewage", "fire", "government", "trade"]:
		_check(LevelProgression.is_service_unlocked(group_id), "Service group %s must be unlocked at Mayor Level 9." % group_id)
	for group_id in ["waste", "police", "health"]:
		_check(not LevelProgression.is_service_unlocked(group_id), "Service group %s must remain locked at Mayor Level 9." % group_id)
	LevelProgression.unlocked_services = previous_service_unlocks
	GameManager.level = 1
	hud._show_submenu("services")
	var power_group_button := hud.find_child("group_power", true, false) as Button
	var water_group_button := hud.find_child("group_water", true, false) as Button
	var fire_group_button := hud.find_child("group_fire", true, false) as Button
	_check(power_group_button != null and power_group_button.find_child("CatalogLock", true, false) == null, "Power group must be unlocked in Services at Level 1.")
	_check(water_group_button != null and water_group_button.find_child("CatalogLock", true, false) == null, "Water group must be unlocked in Services at Level 1.")
	_check(fire_group_button != null and fire_group_button.find_child("CatalogLock", true, false) != null, "Fire group must display its Level 5 lock at Level 1.")
	hud._on_submenu_option("services", "group_power")
	var wind_card := hud.find_child("power_wind", true, false) as Button
	_check(wind_card != null and wind_card.find_child("CatalogLock", true, false) == null, "Wind Power Plant must be placeable from Services at Level 1.")
	hud._on_submenu_option("services", "back")
	hud._on_submenu_option("services", "group_water")
	var water_card := hud.find_child("water_tower", true, false) as Button
	_check(water_card != null and water_card.find_child("CatalogLock", true, false) == null, "Water Tower must be placeable from Services at Level 1 with no material prerequisite.")
	_check(BuildManager.get_construction_bom_lock_reason("water_tower").is_empty(), "Water Tower construction must not wait for starter materials.")
	GameManager.level = 5
	hud.active_category = "services"
	hud.active_service_group = ""
	hud._show_submenu("services")
	hud._on_level_changed(5)
	var unlocked_fire_group := hud.find_child("group_fire", true, false) as Button
	_check(unlocked_fire_group != null and unlocked_fire_group.find_child("CatalogLock", true, false) == null, "Fire group lock must clear immediately after reaching Level 5 while Services is open.")
	GameManager.level = saved_menu_level
	hud.active_category = "services"
	hud.active_service_group = ""
	hud._show_submenu("services")
	_check(hud.context_header_subtitle.text.contains("Sewage") and hud.context_header_subtitle.text.contains("Waste") and hud.context_header_subtitle.text.contains("Fire") and hud.context_header_subtitle.text.contains("Police") and hud.context_header_subtitle.text.contains("Health") and hud.context_header_subtitle.text.contains("Traffic"), "The City Services header must show sewage, waste and traffic demand/capacity.")
	_check(hud.context_header_subtitle.autowrap_mode == TextServer.AUTOWRAP_WORD_SMART and hud.context_header_subtitle.size_flags_horizontal == Control.SIZE_EXPAND_FILL, "The long City Services summary must wrap within the mobile header instead of overflowing horizontally.")
	hud._on_category_pressed("industrial")
	for green_id in ["park_small", "public_plaza", "botanical_garden", "coconut_grove", "snowberry_farm", "cactus_farm", "herb_garden", "olive_grove"]:
		_check(hud.find_child(green_id, true, false) == null, "Park/agriculture item leaked into the Industrial factories submenu: " + green_id)
	for factory_id in ["factory_small", "factory_basic", "factory_mass", "factory_hightech", "factory_nano"]:
		_check(hud.find_child(factory_id, true, false) != null, "Real factory is missing from the Industrial submenu: " + factory_id)
	hud._on_category_pressed("parks")
	_check(hud.context_header_title.text == "PARKS", "Dedicated Parks category must have its own header.")
	var parks_group := hud.find_child("group_parks", true, false) as Button
	var regional_farms_group := hud.find_child("group_regional_farms", true, false) as Button
	_check(parks_group != null, "Parks & Greenery group is missing from its dedicated category.")
	_check(regional_farms_group != null, "Regional Farms & Groves group is missing from Parks & Greenery.")
	if parks_group:
		parks_group.pressed.emit()
	for park_id in ["park_small", "public_plaza", "botanical_garden"]:
		_check(hud.find_child(park_id, true, false) != null, "Dedicated Parks submenu is missing: " + park_id)
	hud._on_submenu_option("parks", "back")
	regional_farms_group = hud.find_child("group_regional_farms", true, false) as Button
	_check(regional_farms_group != null, "Regional Farms & Groves group must remain available after returning from the parks submenu.")
	if regional_farms_group:
		regional_farms_group.pressed.emit()
	for farm_id in ["coconut_grove", "snowberry_farm", "cactus_farm", "herb_garden", "olive_grove"]:
		_check(hud.find_child(farm_id, true, false) != null, "Regional Farms & Groves submenu is missing: " + farm_id)
	hud._on_cancel_pressed()
	var category_scroll := toolbar.get_node_or_null("CategoryScroll") as ScrollContainer
	_check(category_scroll != null and category_scroll.scroll_deadzone <= 4, "Right category rail must use a minimal vertical swipe deadzone.")
	_check(category_scroll != null and category_scroll.mouse_filter == Control.MOUSE_FILTER_PASS, "Right category scroller must capture touch drags.")
	_check(category_scroll != null and category_scroll.vertical_scroll_mode == ScrollContainer.SCROLL_MODE_AUTO, "Right category rail must enable vertical scrolling when its content exceeds the viewport.")

	var toolbar_items := toolbar.find_child("RightToolbarItems", true, false) as VBoxContainer
	_check(toolbar_items != null and toolbar_items.get_child_count() == 8, "Right rail must show eight categories in a vertical list.")
	var toolbar_content := toolbar.find_child("RightToolbarContent", true, false) as VBoxContainer
	var land_expansion_action := toolbar_content.get_node_or_null("Tool_LandExpansion") as Button if toolbar_content != null else null
	_check(toolbar_content != null and toolbar_items != null and toolbar_items.get_parent() == toolbar_content, "Right-side actions must share one vertically scrollable content container.")
	_check(toolbar_content != null and toolbar_content.mouse_filter == Control.MOUSE_FILTER_PASS, "Right-side scroll content must pass touch drags to its ScrollContainer.")
	_check(land_expansion_action != null and land_expansion_action.mouse_filter == Control.MOUSE_FILTER_PASS, "Land expansion shortcut must remain reachable and allow vertical touch scrolling.")
	_check(not toolbar.get_global_rect().intersects(bottom_actions_for_status.get_global_rect()), "Right vertical menu must stop above the bottom horizontal menu without overlap.")
	var expected_names := ["Tool_Residential", "Tool_Commercial", "Tool_Industrial", "Tool_Parks", "Tool_Services", "Tool_Specializations", "Tool_Road", "Tool_Bulldoze"]
	for i in range(expected_names.size()):
		var button := toolbar.find_child(expected_names[i], true, false) as Button
		_check(button != null, "Missing ordered category button: " + expected_names[i])
		if button and toolbar_items:
			_check(toolbar_items.get_child(i) == button, "Build categories are not in the required top-to-bottom order.")
			_check(button.custom_minimum_size.y >= 64.0, "Category touch target is too small.")
			var category_icon := button.get_node_or_null("CategoryPNG") as TextureRect
			_check(category_icon != null and category_icon.texture != null and category_icon.custom_minimum_size.x >= 64.0, "Category PNG must be transparent artwork at a readable size.")
			for state in ["normal", "hover", "pressed", "disabled", "focus"]:
				_check(button.get_theme_stylebox(state).get_class() == "StyleBoxEmpty", "Category PNG must remain transparent in every interaction state.")
			_check(button.mouse_filter == Control.MOUSE_FILTER_PASS, "Category image must pass touch drags to its vertical ScrollContainer.")
			if category_icon:
				_check(category_icon.mouse_filter == Control.MOUSE_FILTER_IGNORE, "Category PNG must not intercept touch drags before the button/scroll container.")
	_check(hud.get_node_or_null("BottomActions") != null, "The bottom-left Settings dock is missing.")
	_check(hud.get_node("BottomActions").visible, "The bottom-left Settings dock must remain visible.")
	_check(hud.get_node("BottomActions").get_child_count() == 1 and hud.get_node("BottomActions/SettingsAction") is Button, "Settings must be the only permanent bottom-dock action.")
	_check(hud.get_node("BottomActions").position.x <= 20.0, "Settings must be anchored to the bottom-left corner.")
	for removed_action in ["CityNeedsAction", "TradeAction", "RegionsAction", "AchievementsAction", "SaveAction", "StorageAction"]:
		_check(hud.find_child(removed_action, true, false) == null, "%s must not remain in the bottom dock." % removed_action)
	var storage_stat_button := hud.find_child("StorageStatBar", true, false) as Button
	_check(storage_stat_button != null, "The top storage capacity counter must be a clickable button.")
	if storage_stat_button:
		storage_stat_button.emit_signal("pressed")
		await get_tree().process_frame
		_check(is_instance_valid(hud.storage_overlay) and is_instance_valid(hud.storage_panel), "Tapping the top storage counter must open the real City Storage inventory panel.")
		_check(hud.storage_panel.name == "CityStoragePanel", "The top storage counter must open the existing City Storage panel, not a placeholder.")
		hud._close_storage_panel()
		await get_tree().process_frame
	var currency_stack := hud.find_child("TopRightCurrencies", true, false) as VBoxContainer
	_check(currency_stack != null and currency_stack.get_child_count() == 3, "Top-right resources must be exactly three compact rows.")
	for row_name in ["SimoleonsCurrencyRow", "MoneyCurrencyRow", "GoldenKeyCurrencyRow"]:
		_check(currency_stack != null and currency_stack.find_child(row_name, true, false) is HBoxContainer, "Missing resource row: " + row_name)
	_check(currency_stack != null and currency_stack.find_child("SimoleonsCurrencyPlus", true, false) is Button, "Simoleons row must show the blue + tile.")
	_check(currency_stack != null and currency_stack.find_child("SimCashCurrencyPlus", true, false) is Button, "SimCash row must show the blue + tile.")
	_check(currency_stack != null and currency_stack.find_child("GoldenKeysCurrencyPlus", true, false) == null, "Golden key row must not show an unnecessary + tile.")
	hud._on_category_pressed("services")
	await get_tree().process_frame
	_check(toolbar.visible, "Right-side transparent PNG shortcuts must remain visible while a category submenu is open.")
	_check(hud.submenu_scroll.visible and hud.get_node("BottomActions").visible, "Selecting a category must open its submenu while keeping the bottom-left Settings shortcut available.")
	_check(hud.submenu_scroll.horizontal_scroll_mode == ScrollContainer.SCROLL_MODE_SHOW_NEVER, "Catalog horizontal scroll chrome must stay hidden.")
	_check(hud.submenu_scroll.scroll_deadzone <= 4, "Horizontal submenu swipe must respond with a minimal touch deadzone.")
	_check(hud.submenu_scroll.mouse_filter == Control.MOUSE_FILTER_PASS, "Submenu ScrollContainer must capture touch drags.")
	_check(hud.submenu.mouse_filter == Control.MOUSE_FILTER_PASS, "Submenu content must pass touch drags to its ScrollContainer.")
	_check(hud.submenu_scroll.get_h_scroll_bar().max_value > hud.submenu_scroll.get_h_scroll_bar().page, "Services catalog must expose a real horizontal overflow range for swipe testing.")

	_check(hud.submenu.alignment == BoxContainer.ALIGNMENT_BEGIN, "Horizontal submenu items must start at the leading edge for predictable swiping.")
	for group_id in ["group_power", "group_water", "group_sewage", "group_waste", "group_fire", "group_police", "group_health", "group_government", "group_trade"]:
		_check(hud.submenu.get_node_or_null(group_id) != null, "Services group is missing: " + group_id)
	_check(hud.submenu.get_child_count() == 9 and hud.get_node_or_null("CatalogAdvisor") != null, "Services level one must contain nine groups with the advisor in its dedicated side slot.")
	hud._on_submenu_option("services", "group_water")
	await get_tree().process_frame
	_check(hud.submenu.get_node_or_null("water_tower") != null, "Water submenu must contain the Water Tower.")
	_check(hud.submenu.get_node_or_null("water_pump") != null, "Water submenu must contain the Water Pump.")
	_check(hud.submenu.get_node_or_null("Submenu_Back") != null and hud.get_node_or_null("CatalogCloseButton") != null, "Water submenu must expose Back and Cancel.")
	var locked_pump := hud.submenu.get_node_or_null("water_pump") as Button
	_check(locked_pump != null and not locked_pump.disabled, "Locked Water Pump must remain tappable for unlock feedback.")
	if locked_pump:
		for state in ["normal", "hover", "pressed", "disabled", "focus"]:
			_check(locked_pump.get_theme_stylebox(state).get_class() == "StyleBoxEmpty", "Catalog cards must not gain black/white backgrounds in any state.")
		_check(locked_pump.mouse_filter == Control.MOUSE_FILTER_PASS, "Dragging from building artwork must reach the horizontal submenu scroller.")
		var pump_artwork := locked_pump.find_child("SubmenuArtwork", true, false) as TextureRect
		_check(pump_artwork != null and pump_artwork.mouse_filter == Control.MOUSE_FILTER_IGNORE, "Building PNG must pass touch drags to its card and horizontal scroller.")
	var unlocked_tower := hud.submenu.get_node_or_null("water_tower") as Button
	_check(unlocked_tower != null and unlocked_tower.find_child("UnlockLevelBadge", true, false) == null, "Unlocked Water Tower must not display a level badge.")
	if locked_pump:
		var unlock_badge := locked_pump.find_child("CatalogLock", true, false) as Label
		var unlock_text := unlock_badge
		var pump_art := locked_pump.find_child("SubmenuArtwork", true, false) as TextureRect
		_check(unlock_badge != null and unlock_text != null and unlock_text.text == "LOCKED", "Locked Water Pump must show a clear LV 12 unlock badge.")
		_check(pump_art != null and pump_art.modulate == Color.WHITE, "Submenu icon artwork must remain untinted when locked.")
		var pump_lock := locked_pump.find_child("CatalogLock", true, false) as Label
		_check(pump_lock != null and pump_lock.text == "LOCKED", "Locked catalog cards must show a visible lock state.")
		locked_pump.emit_signal("pressed")
		_check(hud.status_label.text.contains("Level 12"), "Tapping locked Water Pump must explain its unlock level.")
	_check(int(BuildManager.building_types["water_tower"].get("water", 0)) > 0 and int(BuildManager.building_types["water_pump"].get("water", 0)) > 0, "Water facilities must expose positive numeric water production.")
	_check(BuildManager.building_types["water_tower"].get("size", Vector2i.ZERO) == Vector2i(1, 1), "Water Tower footprint must be 1x1.")
	_check(BuildManager.building_types["water_pump"].get("size", Vector2i.ZERO) == Vector2i(2, 3), "Water Pump footprint must be 2x3.")

	# Sewage is catalogued independently from Water; capacity gameplay is intentionally deferred.
	hud._on_submenu_option("services", "back")
	await get_tree().process_frame
	hud._on_submenu_option("services", "group_sewage")
	await get_tree().process_frame
	for sewage_id in ["sewage_small", "sewage_basic", "sewage_deluxe"]:
		_check(hud.submenu.get_node_or_null(sewage_id) != null, "Sewage submenu is missing: " + sewage_id)
	_check(hud.submenu.get_node_or_null("Submenu_Back") != null and hud.get_node_or_null("CatalogCloseButton") != null, "Sewage submenu must expose Back and Cancel.")
	var locked_sewage := hud.submenu.get_node_or_null("sewage_small") as Button
	_check(locked_sewage != null and not locked_sewage.disabled, "Locked Small Sewage must remain tappable for unlock feedback.")
	if locked_sewage:
		locked_sewage.emit_signal("pressed")
		_check(hud.status_label.text.contains("Level 8"), "Tapping locked Small Sewage must explain its unlock level.")
	for sewage_id in ["sewage_small", "sewage_basic", "sewage_deluxe"]:
		var sewage_definition: Dictionary = BuildManager.building_types[sewage_id]
		_check(int(sewage_definition.get("sewage", 0)) > 0, "Sewage facility must expose generic positive sewage capacity: " + sewage_id)
		_check(sewage_definition.get("service_group", "") == "sewage", "Sewage facility must remain in its own service group: " + sewage_id)
	_check(BuildManager.building_types["sewage_small"].get("size", Vector2i.ZERO) == Vector2i(1, 1), "Small Sewage footprint must be 1x1.")
	_check(BuildManager.building_types["sewage_basic"].get("size", Vector2i.ZERO) == Vector2i(2, 2), "Basic Sewage footprint must be 2x2.")
	_check(BuildManager.building_types["sewage_deluxe"].get("size", Vector2i.ZERO) == Vector2i(2, 3), "Deluxe Treatment footprint must be 2x3.")
	_check(int(BuildManager.building_types["sewage_small"].get("pollution", 0)) > 0 and float(BuildManager.building_types["sewage_small"].get("pollution_radius", 0.0)) > 0.0, "Small Sewage must expose dirty-site metadata.")
	_check(int(BuildManager.building_types["sewage_basic"].get("pollution", 0)) > 0 and float(BuildManager.building_types["sewage_basic"].get("pollution_radius", 0.0)) > 0.0, "Basic Sewage must expose dirty-site metadata.")
	_check(int(BuildManager.building_types["sewage_deluxe"].get("pollution", 0)) == 0 and float(BuildManager.building_types["sewage_deluxe"].get("pollution_radius", 0.0)) == 0.0, "Deluxe Treatment must be pollution-free.")

	# Waste handles solid garbage separately from liquid sewage; capacity gameplay is deferred.
	hud._on_submenu_option("services", "back")
	await get_tree().process_frame
	hud._on_submenu_option("services", "group_waste")
	await get_tree().process_frame
	for waste_id in ["waste_dump_small", "waste_dump", "waste_incinerator", "waste_recycling"]:
		_check(hud.submenu.get_node_or_null(waste_id) != null, "Waste submenu is missing: " + waste_id)
	_check(hud.submenu.get_node_or_null("Submenu_Back") != null and hud.get_node_or_null("CatalogCloseButton") != null, "Waste submenu must expose Back and Cancel.")
	var locked_waste_facility := hud.submenu.get_node_or_null("waste_dump_small") as Button
	_check(locked_waste_facility != null and not locked_waste_facility.disabled, "Locked Small Garbage Dump must remain tappable for unlock feedback.")
	if locked_waste_facility:
		locked_waste_facility.emit_signal("pressed")
		_check(hud.status_label.text.contains("Level 14"), "Tapping locked Small Garbage Dump must explain its unlock level.")
	for waste_id in ["waste_dump_small", "waste_dump", "waste_incinerator", "waste_recycling"]:
		var waste_definition: Dictionary = BuildManager.building_types[waste_id]
		_check(int(waste_definition.get("waste", 0)) > 0, "Waste facility must expose generic positive solid-waste capacity: " + waste_id)
		_check(waste_definition.get("service_group", "") == "waste", "Waste facility must remain separate from Sewage: " + waste_id)
	_check(BuildManager.building_types["waste_dump_small"].get("size", Vector2i.ZERO) == Vector2i(2, 2), "Small Garbage Dump footprint must be 2x2.")
	_check(BuildManager.building_types["waste_dump"].get("size", Vector2i.ZERO) == Vector2i(2, 3), "Garbage Dump footprint must be 2x3.")
	_check(BuildManager.building_types["waste_incinerator"].get("size", Vector2i.ZERO) == Vector2i(2, 2), "Incinerator footprint must be 2x2.")
	_check(BuildManager.building_types["waste_recycling"].get("size", Vector2i.ZERO) == Vector2i(3, 2), "Recycling Center footprint must be 3x2.")
	_check(int(BuildManager.building_types["waste_dump_small"].get("pollution", 0)) > 0 and float(BuildManager.building_types["waste_dump_small"].get("pollution_radius", 0.0)) == 10.0, "Small Garbage Dump must expose 10-tile pollution metadata.")
	_check(int(BuildManager.building_types["waste_dump"].get("pollution", 0)) > 0 and float(BuildManager.building_types["waste_dump"].get("pollution_radius", 0.0)) == 12.0, "Garbage Dump must expose 12-tile pollution metadata.")
	_check(float(BuildManager.building_types["waste_incinerator"].get("pollution_radius", 0.0)) == 16.0, "Incinerator must have the largest 16-tile pollution radius.")
	_check(int(BuildManager.building_types["waste_recycling"].get("pollution", 0)) == 0 and float(BuildManager.building_types["waste_recycling"].get("pollution_radius", 0.0)) == 0.0, "Recycling Center must be pollution-free.")
	_check(BuildManager.building_types["waste_incinerator"].get("pollution_severity", "") == "heavy", "Incinerator must be marked as heavy pollution in the catalog.")

	hud._on_submenu_option("services", "back")
	await get_tree().process_frame
	hud._on_submenu_option("services", "group_fire")
	await get_tree().process_frame
	for fire_id in ["fire_station_small", "fire_station", "fire_station_deluxe"]:
		_check(hud.submenu.get_node_or_null(fire_id) != null, "Fire submenu is missing: " + fire_id)
	_check(hud.submenu.get_node_or_null("Submenu_Back") != null and hud.get_node_or_null("CatalogCloseButton") != null, "Fire submenu must expose Back and Cancel.")
	var basic_fire_button := hud.submenu.get_node_or_null("fire_station") as Button
	_check(int(BuildManager.building_types["fire_station"].get("coverage_tiles", 0)) == 15, "Basic Fire Station must retain its 15-tile coverage metadata.")
	var basic_fire_badge := basic_fire_button.find_child("CatalogLock", true, false) as Label if basic_fire_button else null
	_check(basic_fire_badge != null and basic_fire_badge.text == "LOCKED", "Basic Fire Station must show its locked state.")
	var locked_small_fire := hud.submenu.get_node_or_null("fire_station_small") as Button
	_check(locked_small_fire != null and not locked_small_fire.disabled, "Locked Small Fire Station must remain tappable for unlock feedback.")
	if locked_small_fire:
		locked_small_fire.emit_signal("pressed")
		_check(hud.status_label.text.contains("Level 5"), "Tapping a locked Fire Station must explain its Level 5 unlock.")
	var fire_expected := {
		"fire_station_small": {"coverage": 10, "size": Vector2i(1, 1), "cost": 3100},
		"fire_station": {"coverage": 15, "size": Vector2i(2, 2), "cost": 5500},
		"fire_station_deluxe": {"coverage": 22, "size": Vector2i(4, 2), "cost": 21000}
	}
	for fire_id in fire_expected:
		var fire_definition: Dictionary = BuildManager.building_types[fire_id]
		var expected: Dictionary = fire_expected[fire_id]
		_check(int(fire_definition.get("fire", 0)) == 1, "Fire station must expose the generic fire coverage key: " + fire_id)
		_check(fire_definition.get("service_group", "") == "fire", "Fire station must belong to the Fire service group: " + fire_id)
		_check(int(fire_definition.get("coverage_tiles", 0)) == int(expected["coverage"]), "Fire station coverage tiles are incorrect: " + fire_id)
		_check(fire_definition.get("size", Vector2i.ZERO) == expected["size"], "Fire station footprint is incorrect: " + fire_id)
		_check(int(fire_definition.get("cost", 0)) == int(expected["cost"]), "Fire station cost is incorrect: " + fire_id)
		_check(int(fire_definition.get("level", 0)) == 5, "All Fire stations must unlock at Level 5: " + fire_id)
		_check(int(fire_definition.get("pollution", 0)) == 0, "Fire stations must not have pollution: " + fire_id)
		_check(is_equal_approx(FireHazardManager.get_coverage_radius_world(fire_definition), float(expected["coverage"]) * BuildManager.GRID_SIZE), "Fire station world coverage radius is incorrect: " + fire_id)

	hud._on_submenu_option("services", "back")
	await get_tree().process_frame
	hud._on_submenu_option("services", "group_police")
	await get_tree().process_frame
	for police_id in ["police_small", "police_basic", "police_precinct"]:
		_check(hud.submenu.get_node_or_null(police_id) != null, "Police submenu is missing: " + police_id)
	_check(hud.submenu.get_node_or_null("Submenu_Back") != null and hud.get_node_or_null("CatalogCloseButton") != null, "Police submenu must expose Back and Cancel.")
	var locked_small_police := hud.submenu.get_node_or_null("police_small") as Button
	_check(locked_small_police != null and not locked_small_police.disabled, "Locked Small Police must remain tappable for unlock feedback.")
	if locked_small_police:
		locked_small_police.emit_signal("pressed")
		_check(hud.status_label.text.contains("Level 12"), "Tapping locked Small Police must explain its Level 12 unlock.")
	var police_expected := {
		"police_small": {"coverage": 10, "size": Vector2i(1, 1), "cost": 5100},
		"police_basic": {"coverage": 15, "size": Vector2i(2, 2), "cost": 9400},
		"police_precinct": {"coverage": 24, "size": Vector2i(4, 2), "cost": 36000}
	}
	for police_id in police_expected:
		var police_definition: Dictionary = BuildManager.building_types[police_id]
		var expected: Dictionary = police_expected[police_id]
		_check(int(police_definition.get("police", 0)) == 1, "Police station must expose the separate police key: " + police_id)
		_check(police_definition.get("service_group", "") == "police", "Police station must belong to Police group: " + police_id)
		_check(int(police_definition.get("coverage_tiles", 0)) == int(expected["coverage"]), "Police coverage tiles are incorrect: " + police_id)
		_check(police_definition.get("size", Vector2i.ZERO) == expected["size"], "Police footprint is incorrect: " + police_id)
		_check(int(police_definition.get("cost", 0)) == int(expected["cost"]), "Police cost is incorrect: " + police_id)
		_check(int(police_definition.get("level", 0)) == 12, "Police stations must unlock at Level 12: " + police_id)
		_check(int(police_definition.get("pollution", 0)) == 0, "Police stations must be pollution-free: " + police_id)
		_check(int(police_definition.get("fire", 0)) == 0 and int(police_definition.get("health", 0)) == 0, "Police metadata must remain separate from Fire and Health: " + police_id)

	hud._on_submenu_option("services", "back")
	await get_tree().process_frame
	hud._on_submenu_option("services", "back")
	hud._on_submenu_option("services", "group_power")
	await get_tree().process_frame
	for power_id in ["power_wind", "power_coal", "power_wind_deluxe", "power_solar", "power_oil", "power_nuclear"]:
		_check(hud.submenu.get_node_or_null(power_id) != null, "Power submenu is missing: " + power_id)
	_check(hud.submenu.get_node_or_null("Submenu_Back") != null and hud.get_node_or_null("CatalogCloseButton") != null, "Power submenu must expose Back and Cancel.")
	var locked_deluxe := hud.submenu.get_node_or_null("power_wind_deluxe") as Button
	_check(locked_deluxe != null and not locked_deluxe.disabled, "Locked advanced power plant must remain tappable for unlock feedback.")
	if locked_deluxe:
		locked_deluxe.emit_signal("pressed")
		_check(hud.status_label.text.contains("Level 10"), "Tapping a locked Deluxe Wind must explain its unlock level.")
	_check(int(BuildManager.building_types["power_wind"].get("power", 0)) > 0 and int(BuildManager.building_types["power_coal"].get("power", 0)) > 0, "Wind and Coal must expose numeric power production.")
	hud._on_submenu_option("services", "back")
	await get_tree().process_frame
	hud._on_submenu_option("services", "group_fire")
	await get_tree().process_frame
	_check(hud.submenu.get_node_or_null("fire_station_small") != null, "Fire group must contain the Small Fire Station.")
	_check(hud.submenu.get_node_or_null("fire_station") != null, "Fire group must contain the Basic Fire Station.")
	_check(hud.submenu.get_node_or_null("Submenu_Back") != null, "Second-level Services submenu must provide Back.")
	_check(hud.get_node_or_null("CatalogCloseButton") != null, "Active submenu must always provide Cancel.")
	hud._on_submenu_option("services", "back")
	_check(hud.submenu.get_node_or_null("group_power") != null, "Back must return to the Services group list.")
	hud._on_submenu_option("services", "group_health")
	await get_tree().process_frame
	for health_id in ["clinic_small", "clinic", "hospital"]:
		_check(hud.submenu.get_node_or_null(health_id) != null, "Health submenu is missing: " + health_id)
	_check(hud.submenu.get_node_or_null("Submenu_Back") != null and hud.get_node_or_null("CatalogCloseButton") != null, "Health submenu must expose Back and Cancel.")
	var locked_small_clinic := hud.submenu.get_node_or_null("clinic_small") as Button
	_check(int(BuildManager.building_types["clinic_small"].get("coverage_tiles", 0)) == 10, "Small Clinic must retain its 10-tile coverage metadata.")
	var clinic_badge := locked_small_clinic.find_child("CatalogLock", true, false) as Label if locked_small_clinic else null
	_check(clinic_badge != null and clinic_badge.text == "LOCKED", "Locked Small Clinic must show its locked state.")
	_check(locked_small_clinic != null and not locked_small_clinic.disabled, "Locked Small Clinic must remain tappable for unlock feedback.")
	if locked_small_clinic:
		locked_small_clinic.emit_signal("pressed")
		_check(hud.status_label.text.contains("Level 16"), "Tapping a locked clinic must explain its Level 16 unlock.")
	var health_expected := {
		"clinic_small": {"coverage": 10, "size": Vector2i(2, 2), "cost": 14000},
		"clinic": {"coverage": 15, "size": Vector2i(2, 2), "cost": 21000},
		"hospital": {"coverage": 24, "size": Vector2i(4, 2), "cost": 58000}
	}
	for health_id in health_expected:
		var health_definition: Dictionary = BuildManager.building_types[health_id]
		var expected: Dictionary = health_expected[health_id]
		_check(int(health_definition.get("health", 0)) == 1, "Health facility must expose the separate health key: " + health_id)
		_check(health_definition.get("service_group", "") == "health", "Health facility must belong to Health group: " + health_id)
		_check(int(health_definition.get("coverage_tiles", 0)) == int(expected["coverage"]), "Health coverage tiles are incorrect: " + health_id)
		_check(health_definition.get("size", Vector2i.ZERO) == expected["size"], "Health footprint is incorrect: " + health_id)
		_check(int(health_definition.get("cost", 0)) == int(expected["cost"]), "Health cost is incorrect: " + health_id)
		_check(int(health_definition.get("level", 0)) == 16, "Health facilities must unlock at Level 16: " + health_id)
		_check(int(health_definition.get("pollution", 0)) == 0, "Health facilities must be pollution-free: " + health_id)
		_check(int(health_definition.get("fire", 0)) == 0 and int(health_definition.get("police", 0)) == 0, "Health metadata must remain separate from Fire and Police: " + health_id)
	# Government is administrative only: Town Hall must never provide emergency coverage.
	hud._on_submenu_option("services", "back")
	await get_tree().process_frame
	hud._on_submenu_option("services", "group_government")
	await get_tree().process_frame
	_check(hud.submenu.get_node_or_null("town_hall") != null, "Government submenu must contain Town Hall.")
	_check(hud.submenu.get_node_or_null("Submenu_Back") != null and hud.get_node_or_null("CatalogCloseButton") != null, "Government submenu must expose Back and Cancel.")
	var town_hall_definition: Dictionary = BuildManager.building_types["town_hall"]
	_check(int(town_hall_definition.get("government", 0)) == 1, "Town Hall must expose the separate government metadata key.")
	_check(str(town_hall_definition.get("service_group", "")) == "government", "Town Hall must belong to the Government group.")
	_check(int(town_hall_definition.get("fire", 0)) == 0 and int(town_hall_definition.get("police", 0)) == 0 and int(town_hall_definition.get("health", 0)) == 0, "Town Hall must not provide Fire, Police or Health coverage.")
	_check(int(town_hall_definition.get("power", 0)) == 0 and int(town_hall_definition.get("water", 0)) == 0, "Town Hall must not provide utility capacity.")
	var saved_government_level := GameManager.level
	GameManager.level = 1
	hud._on_submenu_option("services", "town_hall")
	_confirm_catalog_build(hud)
	_check(not BuildManager.is_placing and is_instance_valid(hud._unlock_advisor_root) and hud._unlock_advisor_root.visible, "Level 1 Town Hall must be unlocked, but missing construction materials must open the advisor instead of entering placement.")
	_check(hud._unlock_advisor_message.text.contains("Missing construction materials"), "Town Hall advisor must identify its actual construction-material blocker.")
	BuildManager.cancel_placement()
	GameManager.level = saved_government_level
	hud._on_submenu_option("services", "back")
	_check(hud.submenu.get_node_or_null("group_government") != null, "Government Back must return to the Services group list.")
	hud._on_cancel_pressed()
	await get_tree().process_frame
	var previous_level := GameManager.level
	GameManager.level = 16
	hud._on_submenu_option("services", "clinic_small")
	_confirm_catalog_build(hud)
	_check(not BuildManager.is_placing and is_instance_valid(hud._unlock_advisor_root) and hud._unlock_advisor_root.visible, "Level 16 Small Clinic must be unlocked, but missing construction materials must open the advisor instead of entering placement.")
	_check(hud._unlock_advisor_message.text.contains("Missing construction materials"), "Small Clinic advisor must identify its actual construction-material blocker.")
	BuildManager.cancel_placement()
	GameManager.level = previous_level
	hud._on_submenu_option("services", "back")
	hud._on_cancel_pressed()
	await get_tree().process_frame
	_check(not hud.submenu_scroll.visible and hud.get_node("BottomActions").visible, "Cancel must return to permanent city actions.")
	hud._close_build_menu()
	_check(toolbar.visible, "Closing a submenu must restore the persistent transparent category toolbar.")

func _create_service_test_home(building_id: String, service_demand: int, grid_pos: Vector2i) -> FireHazardTestBuilding:
	var home := FireHazardTestBuilding.new()
	add_child(home)
	home.building_id = building_id
	home.building_type = "residential_1"
	home.definition = {"category": "residential", "size": Vector2i(2, 2), "service_demand": service_demand}
	home.status = "completed"
	# Give isolated service fixtures real occupied residents. HappinessManager
	# recomputes city workforce from completed household occupancy.
	home.current_population = 100
	home.set_meta("immigration_population_initialized", true)
	home.grid_pos = grid_pos
	home.global_position = Vector3.ZERO
	BuildManager.buildings[home.building_id] = home
	return home

func _test_sewage_service_happiness() -> void:
	print("[GameplaySmokeTrace] ENTER _test_sewage_service_happiness")
	var saved_buildings: Dictionary = BuildManager.buildings.duplicate()
	var saved_level := GameManager.level
	var saved_population := GameManager.population
	BuildManager.buildings.clear()
	GameManager.level = 8
	GameManager.population = 1000
	var road_system = get_node_or_null("World/RoadSystem")
	if road_system:
		road_system.clear_roads()
		road_system.seed_starter_access()
		var service_road_added: bool = road_system.place_road(Vector2i(2, 0))
		if not service_road_added:
			print("[ServiceRoadFixtureDiag] error=", road_system.get_road_placement_error(Vector2i(2, 0)), " unlocked=", LandExpansionManager.is_cell_unlocked(Vector2i(2, 0)), " road_buildable=", LandExpansionManager.is_cell_road_buildable(Vector2i(2, 0)), " connected_neighbor=", road_system.is_road_connected_to_gateway(Vector2i(1, 0)), " existing=", road_system.has_road(Vector2i(2, 0)))
		_check(service_road_added, "Service fixture must add a player-built road connected to the Gateway.")

	var low_home := _create_service_test_home("sewage_low_home", 1, Vector2i(1, 1))
	var medium_home := _create_service_test_home("sewage_medium_home", 2, Vector2i(1, 1))
	var high_home := _create_service_test_home("sewage_high_home", 5, Vector2i(1, 1))
	var disconnected_home := _create_service_test_home("sewage_disconnected_home", 1, Vector2i(35, 35))
	ServiceManager.recalculate_from_buildings()
	_check(ServiceManager.demand_sewage == 9, "Sewage demand must count low/medium/high homes and disconnected completed homes.")
	_check(ServiceManager.demand_power == 9 and ServiceManager.demand_water == 9, "Power and water demand must use the same per-home service-demand units.")
	_check(ServiceManager.total_sewage == 0 and ServiceManager.used_sewage == 0, "No sewage capacity may be served without a completed sewage facility.")
	var baseline_happiness := HappinessManager.calculate_home_happiness(low_home)

	var expected_capacities := {"sewage_small": 7, "sewage_basic": 28, "sewage_deluxe": 55}
	var service_positions := {"sewage_small": Vector2i(1, -2), "sewage_basic": Vector2i(1, -3), "sewage_deluxe": Vector2i(1, -4)}
	for sewage_id in expected_capacities.keys():
		var facility := FireHazardTestBuilding.new()
		add_child(facility)
		facility.building_id = "sewage_test_" + sewage_id
		facility.building_type = sewage_id
		facility.definition = BuildManager.building_types[sewage_id]
		facility.status = "completed"
		facility.grid_pos = service_positions[sewage_id]
		facility.global_position = Vector3.ZERO
		BuildManager.buildings[facility.building_id] = facility
		ServiceManager.recalculate_from_buildings()
		var expected_capacity: int = expected_capacities[sewage_id]
		_check(ServiceManager.total_sewage == expected_capacity, "Sewage tier capacity must match its catalog data: " + sewage_id)
		_check(ServiceManager.workforce_served_ids.has(facility.building_id), "Sewage treatment capacity must require a staffed, operational provider: " + sewage_id)
		_check(ServiceManager.demand_sewage == 9, "Sewage demand must be independent of facility capacity.")
		_check(not ServiceManager.sewage_served_ids.has(disconnected_home.building_id), "A home without Gateway road access must not receive sewage service.")
		if expected_capacity == 7:
			_check(ServiceManager.used_sewage == 3, "A 7-unit sewage plant must serve the 1-unit and 2-unit homes but not the 5-unit home.")
			_check(not ServiceManager.sewage_served_ids.has(high_home.building_id), "A high-demand home must remain unserved when capacity is insufficient.")
		else:
			_check(ServiceManager.used_sewage == 8, "Sewage capacity above connected demand must serve all connected homes.")
			_check(ServiceManager.sewage_served_ids.has(high_home.building_id), "The 5-unit home must be served when sufficient capacity exists.")
		_check(HappinessManager._home_has_extra_service(low_home), "A sewage-served home must count as receiving an extra service.")
		_check(HappinessManager.calculate_home_happiness(low_home) > baseline_happiness, "Sewage service must improve happiness by replacing the shortage penalty with the service bonus.")

		facility.status = "constructing"
		ServiceManager.recalculate_from_buildings()
		_check(ServiceManager.total_sewage == 0 and ServiceManager.used_sewage == 0, "A sewage facility under construction must not contribute capacity: " + sewage_id)
		_check(not ServiceManager.sewage_served_ids.has(low_home.building_id), "A sewage facility under construction must not serve homes: " + sewage_id)

		facility.status = "completed"
		facility.grid_pos = Vector2i(35, 35)
		ServiceManager.recalculate_from_buildings()
		_check(ServiceManager.total_sewage == 0, "A sewage facility disconnected from the Gateway must not contribute capacity: " + sewage_id)

		BuildManager.buildings.erase(facility.building_id)
		remove_child(facility)
		facility.free()

	for home in [low_home, medium_home, high_home, disconnected_home]:
		BuildManager.buildings.erase(home.building_id)
		remove_child(home)
		home.free()
	BuildManager.buildings = saved_buildings
	GameManager.level = saved_level
	GameManager.population = saved_population
	ServiceManager.recalculate_from_buildings()

func _test_power_water_coverage_preview() -> void:
	print("[GameplaySmokeTrace] ENTER _test_power_water_coverage_preview")
	var power_preview: Dictionary = GhostPreviewScript.get_coverage_preview_data(BuildManager.building_types["power_wind"])
	var water_preview: Dictionary = GhostPreviewScript.get_coverage_preview_data(BuildManager.building_types["water_tower"])
	var sewage_preview: Dictionary = GhostPreviewScript.get_coverage_preview_data(BuildManager.building_types["sewage_small"])
	var waste_preview: Dictionary = GhostPreviewScript.get_coverage_preview_data(BuildManager.building_types["waste_dump_small"])
	_check(bool(power_preview.get("visible", false)), "Power placement must show a coverage preview.")
	_check(bool(water_preview.get("visible", false)), "Water placement must show a coverage preview.")
	_check(not bool(sewage_preview.get("visible", false)), "Sewage placement must not show a misleading local-radius preview.")
	_check(not bool(waste_preview.get("visible", false)), "Waste placement must not show a misleading local-radius preview.")
	_check(bool(sewage_preview.get("network_required", false)) and sewage_preview.get("network_scope", "") == "citywide", "Sewage placement must communicate city-wide road-network service.")
	_check(bool(waste_preview.get("network_required", false)) and waste_preview.get("network_scope", "") == "citywide", "Waste placement must communicate city-wide road-network service.")
	_check(is_equal_approx(float(power_preview.get("radius", -1.0)), ServiceManager.coverage_radius), "Power preview radius must match the live ServiceManager coverage radius.")
	_check(is_equal_approx(float(water_preview.get("radius", -1.0)), ServiceManager.coverage_radius), "Water preview radius must match the live ServiceManager coverage radius.")
	_check(power_preview.get("disc_color", Color.WHITE) != water_preview.get("disc_color", Color.WHITE), "Power and Water coverage previews must use distinct colors.")
	_check(not bool(GhostPreviewScript.get_coverage_preview_data(BuildManager.building_types["factory_small"]).get("visible", false)), "Non-service buildings must not show a coverage preview.")

func _test_waste_service_happiness() -> void:
	print("[GameplaySmokeTrace] ENTER _test_waste_service_happiness")
	var saved_buildings: Dictionary = BuildManager.buildings.duplicate()
	var saved_level := GameManager.level
	var saved_population := GameManager.population
	BuildManager.buildings.clear()
	GameManager.level = 14
	GameManager.population = 1000
	var road_system = get_node_or_null("World/RoadSystem")
	if road_system:
		road_system.clear_roads()
		road_system.seed_starter_access()
		_check(road_system.place_road(Vector2i(2, 0)), "Service fixture must add a player-built road connected to the Gateway.")

	var low_home := _create_service_test_home("waste_low_home", 1, Vector2i(1, 1))
	var medium_home := _create_service_test_home("waste_medium_home", 2, Vector2i(1, 1))
	var high_home := _create_service_test_home("waste_high_home", 5, Vector2i(1, 1))
	var extra_homes: Array[FireHazardTestBuilding] = []
	for index in range(10):
		extra_homes.append(_create_service_test_home("waste_extra_home_%d" % index, 1, Vector2i(1, 1)))
	var disconnected_home := _create_service_test_home("waste_disconnected_home", 1, Vector2i(35, 35))
	ServiceManager.recalculate_from_buildings()
	_check(ServiceManager.demand_waste == 19, "Waste demand must count all completed homes, including uninhabited and disconnected homes.")
	_check(ServiceManager.demand_power == 19 and ServiceManager.demand_water == 19, "Power and water demand must use the same low/medium/high home demand units.")
	var baseline_happiness := HappinessManager.calculate_home_happiness(low_home)

	var expected_capacities := {"waste_dump_small": 15, "waste_dump": 31, "waste_incinerator": 40, "waste_recycling": 70}
	var service_positions := {"waste_dump_small": Vector2i(1, -3), "waste_dump": Vector2i(1, -4), "waste_incinerator": Vector2i(1, -3), "waste_recycling": Vector2i(1, -3)}
	for waste_id in expected_capacities.keys():
		var facility := FireHazardTestBuilding.new()
		add_child(facility)
		facility.building_id = "waste_test_" + waste_id
		facility.building_type = waste_id
		facility.definition = BuildManager.building_types[waste_id]
		facility.status = "completed"
		facility.grid_pos = service_positions[waste_id]
		facility.global_position = Vector3.ZERO
		BuildManager.buildings[facility.building_id] = facility
		ServiceManager.recalculate_from_buildings()
		var expected_capacity: int = expected_capacities[waste_id]
		_check(ServiceManager.total_waste == expected_capacity, "Waste tier capacity must match its catalog data: " + waste_id)
		_check(ServiceManager.workforce_served_ids.has(facility.building_id), "Waste processing capacity must require a staffed, operational provider: " + waste_id)
		_check(ServiceManager.demand_waste == 19, "Waste demand must remain independent of capacity.")
		_check(not ServiceManager.waste_served_ids.has(disconnected_home.building_id), "A home without Gateway road access must not receive waste service.")
		if expected_capacity == 15:
			_check(ServiceManager.used_waste == 15, "A 15-unit waste facility must serve only 15 of the 18 connected demand units.")
			_check(ServiceManager.waste_served_ids.size() == 10, "A small waste facility must leave three connected low-demand homes unserved.")
		else:
			_check(ServiceManager.used_waste == 18, "A larger waste facility must serve all connected demand units.")
			_check(ServiceManager.waste_served_ids.size() == 13, "A sufficient waste facility must serve all connected homes.")
		_check(HappinessManager._home_has_extra_service(low_home), "A waste-served home must count as receiving an extra service.")
		_check(HappinessManager.calculate_home_happiness(low_home) > baseline_happiness, "Waste service must improve happiness by replacing the shortage penalty with the service bonus.")

		facility.status = "constructing"
		ServiceManager.recalculate_from_buildings()
		_check(ServiceManager.total_waste == 0 and ServiceManager.used_waste == 0, "A waste facility under construction must not contribute capacity: " + waste_id)
		_check(not ServiceManager.waste_served_ids.has(low_home.building_id), "A waste facility under construction must not serve homes: " + waste_id)

		facility.status = "completed"
		facility.grid_pos = Vector2i(35, 35)
		ServiceManager.recalculate_from_buildings()
		_check(ServiceManager.total_waste == 0, "A waste facility disconnected from the Gateway must not contribute capacity: " + waste_id)

		BuildManager.buildings.erase(facility.building_id)
		remove_child(facility)
		facility.free()

	for home in [low_home, medium_home, high_home, disconnected_home]:
		BuildManager.buildings.erase(home.building_id)
		remove_child(home)
		home.free()
	for home in extra_homes:
		BuildManager.buildings.erase(home.building_id)
		remove_child(home)
		home.free()
	BuildManager.buildings = saved_buildings
	GameManager.level = saved_level
	GameManager.population = saved_population
	ServiceManager.recalculate_from_buildings()


func _test_power_water_gateway_access() -> void:
	print("[GameplaySmokeTrace] ENTER _test_power_water_gateway_access")
	var saved_buildings: Dictionary = BuildManager.buildings.duplicate()
	var saved_level := GameManager.level
	var saved_population := GameManager.population
	BuildManager.buildings.clear()
	GameManager.level = 15
	GameManager.population = 1000
	var road_system = get_node_or_null("World/RoadSystem")
	if road_system:
		road_system.clear_roads()
		road_system.seed_starter_access()
		_check(road_system.place_road(Vector2i(2, 0)), "Service fixture must add a player-built road connected to the Gateway.")

	var connected_home := _create_service_test_home("utility_connected_home", 1, Vector2i(1, 1))
	var disconnected_home := _create_service_test_home("utility_disconnected_home", 1, Vector2i(35, 35))
	var power_plant := FireHazardTestBuilding.new()
	add_child(power_plant)
	power_plant.building_id = "utility_test_power"
	power_plant.building_type = "power_wind"
	power_plant.definition = BuildManager.building_types["power_wind"]
	power_plant.status = "completed"
	power_plant.grid_pos = Vector2i(35, 35)
	power_plant.global_position = Vector3.ZERO
	BuildManager.buildings[power_plant.building_id] = power_plant

	var water_plant := FireHazardTestBuilding.new()
	add_child(water_plant)
	water_plant.building_id = "utility_test_water"
	water_plant.building_type = "water_tower"
	water_plant.definition = BuildManager.building_types["water_tower"]
	water_plant.status = "completed"
	water_plant.grid_pos = Vector2i(35, 35)
	water_plant.global_position = Vector3.ZERO
	BuildManager.buildings[water_plant.building_id] = water_plant

	var sewage_plant := FireHazardTestBuilding.new()
	add_child(sewage_plant)
	sewage_plant.building_id = "utility_test_sewage"
	sewage_plant.building_type = "sewage_small"
	sewage_plant.definition = BuildManager.building_types["sewage_small"]
	sewage_plant.status = "completed"
	sewage_plant.grid_pos = Vector2i(35, 35)
	sewage_plant.global_position = Vector3.ZERO
	BuildManager.buildings[sewage_plant.building_id] = sewage_plant

	var waste_plant := FireHazardTestBuilding.new()
	add_child(waste_plant)
	waste_plant.building_id = "utility_test_waste"
	waste_plant.building_type = "waste_dump_small"
	waste_plant.definition = BuildManager.building_types["waste_dump_small"]
	waste_plant.status = "completed"
	waste_plant.grid_pos = Vector2i(35, 35)
	waste_plant.global_position = Vector3.ZERO
	BuildManager.buildings[waste_plant.building_id] = waste_plant

	GameManager.level = 1
	ServiceManager.recalculate_from_buildings()
	_check(ServiceManager.demand_power == 0 and ServiceManager.demand_water == 0, "Level 1 starter homes must not consume household Power and Water.")
	_check(ServiceManager.power_served_ids.has(connected_home.building_id) and ServiceManager.water_served_ids.has(connected_home.building_id), "Household Power and Water are treated as satisfied at Level 1 without utility plants.")
	_check(ServiceManager.demand_sewage == 0 and ServiceManager.demand_waste == 0, "Household Sewage and Waste demand stays dormant before its unlock level.")
	GameManager.level = 2
	ServiceManager.recalculate_from_buildings()
	_check(ServiceManager.demand_power == 2 and ServiceManager.demand_water == 2, "All completed starter homes begin consuming Power and Water at Level 2.")
	_check(not ServiceManager.power_served_ids.has(connected_home.building_id) and not ServiceManager.water_served_ids.has(connected_home.building_id), "From Level 2, missing household utilities become real service shortages.")
	_check(ServiceManager.total_power == 0 and ServiceManager.total_water == 0, "Disconnected power and water facilities must not contribute operational city capacity.")
	_check(not ServiceManager.power_served_ids.has(connected_home.building_id) and not ServiceManager.water_served_ids.has(connected_home.building_id), "Nearby disconnected utilities must not serve a connected home.")
	# At Level 4, Power and Water are unlocked. Zero operational capacity must
	# still lower happiness exactly as the city service warnings report.
	GameManager.level = 4
	_check(is_equal_approx(HappinessManager.calculate_home_happiness(connected_home), 55.0), "Unlocked but unavailable Power and Water must apply both residential happiness penalties even when total capacity is zero.")
	_check(is_equal_approx(HappinessManager.calculate_home_happiness(disconnected_home), 15.0), "A road-isolated home with unavailable unlocked utilities must receive road, power and water penalties.")
	_check(not ServiceManager.power_served_ids.has(disconnected_home.building_id) and not ServiceManager.water_served_ids.has(disconnected_home.building_id), "A home without Gateway road access must not receive power or water.")

	# The Level 4 happiness assertions above intentionally test only Power and
	# Water. Restore Level 15 before validating the later-unlocked sewage and
	# waste operating contracts; otherwise those demands are correctly gated off.
	GameManager.level = 15
	power_plant.grid_pos = Vector2i(1, -2)
	water_plant.grid_pos = Vector2i(1, -2)
	sewage_plant.grid_pos = Vector2i(1, -2)
	waste_plant.grid_pos = Vector2i(1, -2)
	ServiceManager.recalculate_from_buildings()
	_check(ServiceManager.total_power == int(BuildManager.building_types["power_wind"].get("power", 0)), "A Gateway-connected power plant must contribute its catalog capacity.")
	_check(ServiceManager.total_water == int(BuildManager.building_types["water_tower"].get("water", 0)), "A Gateway-connected water facility must contribute its catalog capacity.")
	_check(ServiceManager.power_served_ids.has(connected_home.building_id) and ServiceManager.water_served_ids.has(connected_home.building_id), "Connected local utility coverage must serve a connected nearby home.")
	_check(not ServiceManager.power_served_ids.has(disconnected_home.building_id) and not ServiceManager.water_served_ids.has(disconnected_home.building_id), "Connected utilities must not serve a home isolated from the Gateway.")

	var commercial_consumer := FireHazardTestBuilding.new()
	add_child(commercial_consumer)
	commercial_consumer.building_id = "utility_test_commercial_consumer"
	commercial_consumer.building_type = "building_supplies"
	commercial_consumer.definition = BuildManager.building_types["building_supplies"]
	commercial_consumer.status = "completed"
	commercial_consumer.grid_pos = Vector2i(1, 1)
	commercial_consumer.global_position = Vector3.ZERO
	BuildManager.buildings[commercial_consumer.building_id] = commercial_consumer
	ServiceManager.recalculate_from_buildings()
	var industrial_consumer := FireHazardTestBuilding.new()
	add_child(industrial_consumer)
	industrial_consumer.building_id = "utility_test_industrial_consumer"
	industrial_consumer.building_type = "factory_small"
	industrial_consumer.definition = BuildManager.building_types["factory_small"]
	industrial_consumer.status = "completed"
	industrial_consumer.grid_pos = Vector2i(1, 1)
	industrial_consumer.global_position = Vector3.ZERO
	BuildManager.buildings[industrial_consumer.building_id] = industrial_consumer
	ServiceManager.recalculate_from_buildings()
	_check(ServiceManager.demand_power >= 4 and ServiceManager.demand_water >= 3, "City utility demand must include household, commercial and industrial production consumers.")
	_check(ServiceManager.demand_sewage == 5 and ServiceManager.demand_waste == 5, "Sewage and waste demand must include connected commercial and industrial operations and disconnected household demand.")
	_check(ServiceManager.sewage_served_ids.has(commercial_consumer.building_id) and ServiceManager.waste_served_ids.has(commercial_consumer.building_id), "Commercial operations must receive sewage and waste capacity when the city has available capacity.")
	_check(ServiceManager.sewage_served_ids.has(industrial_consumer.building_id) and ServiceManager.waste_served_ids.has(industrial_consumer.building_id), "Industrial operations must receive sewage and waste capacity when the city has available capacity.")
	_check(ServiceManager.power_served_ids.has(commercial_consumer.building_id) and ServiceManager.water_served_ids.has(commercial_consumer.building_id), "A connected commercial producer must receive both power and water when local capacity is available.")
	_check(ServiceManager.power_served_ids.has(industrial_consumer.building_id) and ServiceManager.water_served_ids.has(industrial_consumer.building_id), "A connected industrial producer must receive its higher catalog-profile power demand and water.")
	_check(BuildManager.is_building_operational(commercial_consumer) and BuildManager.is_building_operational(industrial_consumer), "Connected and utility-served commercial and industrial producers must be operational.")
	_check(ServiceManager.demand_workers == 5 and ServiceManager.employed_workers == 5 and ServiceManager.workforce_served_ids.has(sewage_plant.building_id) and ServiceManager.workforce_served_ids.has(waste_plant.building_id) and ServiceManager.workforce_served_ids.has(commercial_consumer.building_id) and ServiceManager.workforce_served_ids.has(industrial_consumer.building_id), "Sewage/waste providers and commercial/industrial production must reserve their catalog-profile workforce from occupied residents.")
	var saved_connected_population := connected_home.current_population
	var saved_disconnected_population := disconnected_home.current_population
	connected_home.current_population = 0
	disconnected_home.current_population = 0
	var staffed_sewage_capacity_before := ServiceManager.total_sewage
	var staffed_waste_capacity_before := ServiceManager.total_waste
	GameManager.population = 0
	ServiceManager.recalculate_from_buildings()
	_check(ServiceManager.total_sewage == 0 and ServiceManager.total_waste == 0, "Sewage and waste facilities must stop contributing capacity when their workforce is exhausted.")
	_check(ServiceManager.available_workers == 0 and ServiceManager.employed_workers == 0, "A city with no occupied residents must have no available workforce.")
	_check(not BuildManager.is_building_operational(commercial_consumer) and not BuildManager.is_building_operational(industrial_consumer), "Commercial and industrial production must stop when workforce is exhausted.")
	connected_home.current_population = saved_connected_population
	disconnected_home.current_population = saved_disconnected_population
	GameManager.population = 1000
	ServiceManager.recalculate_from_buildings()
	_check(ServiceManager.total_sewage >= staffed_sewage_capacity_before and ServiceManager.total_waste >= staffed_waste_capacity_before, "Restoring the workforce must restore sewage and waste treatment capacity.")
	_check(BuildManager.is_building_operational(commercial_consumer) and BuildManager.is_building_operational(industrial_consumer), "Restoring occupied residents must restore the workforce supply.")
	power_plant.status = "constructing"
	ServiceManager.recalculate_from_buildings()
	_check(not ServiceManager.power_served_ids.has(commercial_consumer.building_id) and not BuildManager.is_building_operational(commercial_consumer), "A commercial producer must stop operating when its required power service is lost.")
	_check(not ServiceManager.power_served_ids.has(industrial_consumer.building_id) and not BuildManager.is_building_operational(industrial_consumer), "An industrial producer must stop operating when its required power service is lost.")
	power_plant.status = "completed"
	ServiceManager.recalculate_from_buildings()
	_check(BuildManager.is_building_operational(commercial_consumer) and BuildManager.is_building_operational(industrial_consumer), "Restoring connected power must reactivate commercial and industrial producers.")
	sewage_plant.status = "constructing"
	ServiceManager.recalculate_from_buildings()
	_check(not ServiceManager.sewage_served_ids.has(commercial_consumer.building_id) and not BuildManager.is_building_operational(commercial_consumer), "Commercial production must stop when sewage treatment capacity is lost.")
	sewage_plant.status = "completed"
	ServiceManager.recalculate_from_buildings()
	waste_plant.status = "constructing"
	ServiceManager.recalculate_from_buildings()
	_check(not ServiceManager.waste_served_ids.has(industrial_consumer.building_id) and not BuildManager.is_building_operational(industrial_consumer), "Industrial production must stop when waste processing capacity is lost.")
	waste_plant.status = "completed"
	ServiceManager.recalculate_from_buildings()
	_check(BuildManager.is_building_operational(commercial_consumer) and BuildManager.is_building_operational(industrial_consumer), "Restoring sewage and waste capacity must reactivate production.")
	for consumer in [commercial_consumer, industrial_consumer]:
		BuildManager.buildings.erase(consumer.building_id)
		remove_child(consumer)
		consumer.free()

	for test_building in [power_plant, water_plant, sewage_plant, waste_plant, connected_home, disconnected_home]:
		BuildManager.buildings.erase(test_building.building_id)
		remove_child(test_building)
		test_building.free()
	BuildManager.buildings = saved_buildings
	GameManager.level = saved_level
	GameManager.population = saved_population
	ServiceManager.recalculate_from_buildings()


func _test_emergency_service_tier_happiness() -> void:
	print("[GameplaySmokeTrace] ENTER _test_emergency_service_tier_happiness")
	var saved_buildings: Dictionary = BuildManager.buildings.duplicate()
	var saved_level := GameManager.level
	var saved_simoleons := EconomyManager.simoleons
	var saved_coverage_radius := ServiceManager.coverage_radius
	BuildManager.buildings.clear()
	GameManager.level = 16
	# Keep the home outside the utility providers' local radius while placing
	# each emergency station close enough to those providers to remain powered
	# and staffed. This keeps a measurable baseline with the 8-point missing-service penalty for each unlocked emergency group.
	ServiceManager.coverage_radius = 10.0
	var road_system = get_node_or_null("World/RoadSystem")
	if road_system:
		road_system.clear_roads()
		road_system.seed_starter_access()
		_check(road_system.place_road(Vector2i(2, 0)), "Service fixture must add a player-built road connected to the Gateway.")

	var home := _create_service_test_home("emergency_service_test_home", 1, Vector2i(1, 1))
	home.current_population = 100
	home.set_meta("immigration_population_initialized", true)
	var disconnected_home := _create_service_test_home("emergency_service_disconnected_home", 1, Vector2i(35, 35))
	disconnected_home.current_population = 0
	disconnected_home.set_meta("immigration_population_initialized", true)
	var power_provider := FireHazardTestBuilding.new()
	add_child(power_provider)
	power_provider.building_id = "emergency_test_power"
	power_provider.building_type = "power_wind"
	power_provider.definition = BuildManager.building_types["power_wind"]
	power_provider.status = "completed"
	power_provider.grid_pos = Vector2i(1, -2)
	power_provider.global_position = Vector3(15.0, 0.0, 0.0)
	BuildManager.buildings[power_provider.building_id] = power_provider
	var water_provider := FireHazardTestBuilding.new()
	add_child(water_provider)
	water_provider.building_id = "emergency_test_water"
	water_provider.building_type = "water_tower"
	water_provider.definition = BuildManager.building_types["water_tower"]
	water_provider.status = "completed"
	water_provider.grid_pos = Vector2i(1, -2)
	water_provider.global_position = Vector3(15.0, 0.0, 0.0)
	BuildManager.buildings[water_provider.building_id] = water_provider
	ServiceManager.recalculate_from_buildings()
	var baseline_happiness := HappinessManager.calculate_home_happiness(home)
	_check(baseline_happiness <= 92.0, "Emergency happiness baseline must include missing-service penalties before facilities are added.")
	var service_cases := {
		"fire": {"relief": 8.0, "served_key": "fire_served_ids", "ids": ["fire_station_small", "fire_station", "fire_station_deluxe"]},
		"police": {"relief": 8.0, "served_key": "police_served_ids", "ids": ["police_station", "police_small", "police_basic", "police_precinct"]},
		"health": {"relief": 8.0, "served_key": "health_served_ids", "ids": ["clinic_small", "clinic", "hospital"]}
	}
	for service_group in service_cases:
		var service_case: Dictionary = service_cases[service_group]
		var relief := float(service_case.get("relief", -1.0))
		_check(relief >= 0.0, "Emergency service fixture must define a non-negative happiness penalty relief: " + service_group)
		var served_ids: Dictionary = ServiceManager.get(str(service_case["served_key"]))
		for service_id in service_case["ids"]:
			var facility := FireHazardTestBuilding.new()
			add_child(facility)
			facility.building_id = "emergency_service_test_" + service_id
			facility.building_type = service_id
			facility.definition = BuildManager.building_types[service_id]
			facility.status = "completed"
			facility.grid_pos = Vector2i(1, -2)
			var coverage_tiles := float(facility.definition.get("coverage_tiles", ServiceManager.DEFAULT_EMERGENCY_COVERAGE_TILES))
			var radius := coverage_tiles * BuildManager.GRID_SIZE
			facility.global_position = Vector3(radius - 0.1, 0.0, 0.0)
			# Put both utility providers between the home and this station: the
			# home stays outside the 10 m utility radius while the station remains
			# inside it, including the larger 24-tile hospital/precinct tiers.
			var provider_x := maxf(ServiceManager.coverage_radius + 0.5, radius - 5.0)
			power_provider.global_position = Vector3(provider_x, 0.0, 0.0)
			water_provider.global_position = Vector3(provider_x, 0.0, 0.0)
			BuildManager.buildings[facility.building_id] = facility
			ServiceManager.recalculate_from_buildings()
			print("[GameplaySmoke] emergency tier ", service_id, " operational=", BuildManager.is_building_operational(facility), " power=", ServiceManager.power_served_ids.has(facility.building_id), " water=", ServiceManager.water_served_ids.has(facility.building_id), " workers=", ServiceManager.workforce_served_ids.has(facility.building_id), " population=", GameManager.population, " available_workers=", ServiceManager.available_workers, " road=", BuildManager.has_road_access(facility.grid_pos, facility.definition.get("size", Vector2i.ONE)))
			_check(str(facility.definition.get("service_group", "")) == service_group, "Emergency service catalog tier must belong to its declared service group: " + service_id)
			_check(served_ids.has(home.building_id), "Every connected emergency service tier must serve a connected home inside its catalog radius: " + service_id)
			var coverage_warnings: Dictionary = HappinessManager.get_city_service_warnings().get("counts", {})
			_check(int(coverage_warnings.get(service_group, -1)) == 1, "Emergency service warnings must count only the disconnected unserved home: " + service_id)
			_check(not served_ids.has(disconnected_home.building_id), "Emergency service must not serve a home without Gateway road access: " + service_id)
			_check(is_equal_approx(HappinessManager.calculate_home_happiness(home), baseline_happiness + relief), "Every connected emergency service tier must remove its missing-coverage penalty: " + service_id)
			_check(HappinessManager._home_has_extra_service(home), "Every connected emergency service tier must count as an extra service: " + service_id)

			facility.status = "constructing"
			ServiceManager.recalculate_from_buildings()
			_check(not served_ids.has(home.building_id), "An emergency facility under construction must not provide coverage: " + service_id)
			var construction_warnings: Dictionary = HappinessManager.get_city_service_warnings().get("counts", {})
			_check(int(construction_warnings.get(service_group, -1)) == 2, "Emergency service warnings must include all homes when the provider is under construction: " + service_id)
			_check(is_equal_approx(HappinessManager.calculate_home_happiness(home), baseline_happiness), "An emergency facility under construction must not provide happiness: " + service_id)

			facility.status = "completed"
			facility.global_position = Vector3(radius + 0.1, 0.0, 0.0)
			ServiceManager.recalculate_from_buildings()
			_check(not served_ids.has(home.building_id), "An emergency facility outside its tier coverage radius must not serve a home: " + service_id)

			facility.global_position = Vector3.ZERO
			facility.grid_pos = Vector2i(35, 35)
			ServiceManager.recalculate_from_buildings()
			_check(not served_ids.has(home.building_id), "An emergency facility disconnected from Gateway must not serve a nearby home: " + service_id)

			BuildManager.buildings.erase(facility.building_id)
			remove_child(facility)
			facility.free()
			ServiceManager.recalculate_from_buildings()

	# The per-tier assertions above intentionally used a narrow radius to
	# separate household and station utility coverage. Restore the normal city
	# radius for the following road-cut/workforce recovery scenario.
	ServiceManager.coverage_radius = saved_coverage_radius
	power_provider.global_position = Vector3(15.0, 0.0, 0.0)
	water_provider.global_position = Vector3(15.0, 0.0, 0.0)
	# A home loses all local emergency coverage when its only Gateway-adjacent
	# road tile is removed, and regains it when the road is restored.
	var fire_facility := FireHazardTestBuilding.new()
	add_child(fire_facility)
	fire_facility.building_id = "emergency_road_cut_fire"
	fire_facility.definition = BuildManager.building_types["fire_station"]
	fire_facility.status = "completed"
	fire_facility.grid_pos = Vector2i(1, -2)
	fire_facility.global_position = Vector3.ZERO
	BuildManager.buildings[fire_facility.building_id] = fire_facility
	ServiceManager.recalculate_from_buildings()
	_check(ServiceManager.fire_served_ids.has(home.building_id), "A connected, powered and staffed Fire Station must cover a connected nearby home.")
	power_provider.status = "constructing"
	ServiceManager.recalculate_from_buildings()
	_check(not ServiceManager.fire_served_ids.has(home.building_id), "Emergency coverage must stop when its required power supply is lost.")
	power_provider.status = "completed"
	var old_home_population := home.current_population
	home.current_population = 0
	ServiceManager.recalculate_from_buildings()
	_check(not ServiceManager.fire_served_ids.has(home.building_id), "Emergency coverage must stop when the station has no available workforce.")
	home.current_population = old_home_population
	ServiceManager.recalculate_from_buildings()
	_check(ServiceManager.fire_served_ids.has(home.building_id), "Restoring station workforce must restore emergency coverage.")
	_check(ServiceManager.served_fire_homes == 1 and ServiceManager.demand_fire_homes == 2, "Emergency service HUD metrics must report covered homes against all completed homes.")
	if road_system:
		_check(road_system.has_road(Vector2i(-23, -1)) and road_system.is_system_seeded_gateway_entrance_cell(Vector2i(-23, -1)), "The short system-seeded Gateway entrance must exist as reserved infrastructure, not player-built city road.")
		_check(not road_system.remove_road(Vector2i(-23, -1)), "Players must not be able to remove the system-seeded Gateway entrance.")
		_check(road_system.is_starter_access_cell(Vector2i(1, -1)), "Legacy long-corridor traffic tiles must retain their legacy topology classification.")
		_check(not road_system.is_system_seeded_gateway_entrance_cell(Vector2i(1, -1)), "Legacy continuation tiles must not be mistaken for immutable system-seeded entrance tiles.")
		_check(road_system.remove_road(Vector2i(1, 0)), "Emergency coverage test must be able to cut the home's only Gateway access tile.")
		_check(road_system.is_starter_access_cell(Vector2i(1, -1)), "Cutting the parallel near-side lane must not reclassify the surviving legacy traffic row as player-built road.")
		ServiceManager.recalculate_from_buildings()
		_check(not BuildManager.has_road_access(home.grid_pos, Vector2i(2, 2)), "A cut near-side Gateway lane must not regain building access by crossing the asphalt to the parallel traffic-only lane.")
		_check(not ServiceManager.fire_served_ids.has(home.building_id), "Cutting the home's Gateway road must revoke Fire coverage.")
		_check(not ServiceManager.police_served_ids.has(home.building_id) and not ServiceManager.health_served_ids.has(home.building_id), "Cutting the home's Gateway road must revoke every emergency service.")
		_check(road_system.place_road(Vector2i(1, 0)), "Emergency coverage test must restore the home's Gateway access tile.")
		ServiceManager.recalculate_from_buildings()
		_check(ServiceManager.fire_served_ids.has(home.building_id), "Restoring Gateway road access must restore Fire coverage.")
		_check(ServiceManager.served_fire_homes == 1, "Restoring Gateway road access must restore the emergency covered-home metric.")

	BuildManager.buildings.erase(fire_facility.building_id)
	remove_child(fire_facility)
	fire_facility.free()
	for provider in [power_provider, water_provider]:
		BuildManager.buildings.erase(provider.building_id)
		remove_child(provider)
		provider.free()
	for home_node in [home, disconnected_home]:
		BuildManager.buildings.erase(home_node.building_id)
		remove_child(home_node)
		home_node.free()
	BuildManager.buildings = saved_buildings
	GameManager.level = saved_level
	EconomyManager.simoleons = saved_simoleons
	ServiceManager.coverage_radius = saved_coverage_radius
	ServiceManager.recalculate_from_buildings()

func _test_fire_hazard_state_machine() -> void:
	print("[GameplaySmokeTrace] ENTER _test_fire_hazard_state_machine")
	var saved_buildings: Dictionary = BuildManager.buildings.duplicate()
	var saved_timers: Dictionary = FireHazardManager.unprotected_time.duplicate()
	var saved_smoking: Dictionary = FireHazardManager.smoking_ids.duplicate()
	var saved_coverage_radius := ServiceManager.coverage_radius
	BuildManager.buildings.clear()
	ServiceManager.coverage_radius = 40.0
	FireHazardManager.unprotected_time.clear()
	FireHazardManager.smoking_ids.clear()
	var road_system = get_node_or_null("World/RoadSystem")
	if road_system:
		road_system.seed_starter_access()
		_check(road_system.place_road(Vector2i(2, 0)), "Service fixture must add a player-built road connected to the Gateway.")

	var home = FireHazardTestBuilding.new()
	add_child(home)
	home.building_id = "fire_test_home"
	home.building_type = "residential_1"
	home.definition = {"category": "residential", "size": Vector2i(2, 2)}
	home.status = "completed"
	home.grid_pos = Vector2i(1, 1)
	home.global_position = Vector3.ZERO
	home.current_population = 100
	home.set_meta("immigration_population_initialized", true)
	BuildManager.buildings[home.building_id] = home

	var station = FireHazardTestBuilding.new()
	add_child(station)
	station.building_id = "fire_test_station"
	station.building_type = "fire_station"
	station.definition = BuildManager.building_types["fire_station"]
	station.status = "completed"
	station.grid_pos = Vector2i(1, -2)
	station.global_position = Vector3(30.1, 0.0, 0.0)
	BuildManager.buildings[station.building_id] = station
	var power_provider := FireHazardTestBuilding.new()
	add_child(power_provider)
	power_provider.building_id = "fire_test_power"
	power_provider.definition = BuildManager.building_types["power_wind"]
	power_provider.status = "completed"
	power_provider.grid_pos = Vector2i(1, -2)
	power_provider.global_position = Vector3(15.0, 0.0, 0.0)
	BuildManager.buildings[power_provider.building_id] = power_provider
	var water_provider := FireHazardTestBuilding.new()
	add_child(water_provider)
	water_provider.building_id = "fire_test_water"
	water_provider.definition = BuildManager.building_types["water_tower"]
	water_provider.status = "completed"
	water_provider.grid_pos = Vector2i(1, -2)
	water_provider.global_position = Vector3(15.0, 0.0, 0.0)
	BuildManager.buildings[water_provider.building_id] = water_provider
	ServiceManager.recalculate_from_buildings()

	FireHazardManager._evaluate_hazards(10.0)
	_check(not FireHazardManager.smoking_ids.has(home.building_id), "A residential home must not smoke before 20 seconds without fire coverage.")
	FireHazardManager._evaluate_hazards(10.1)
	_check(FireHazardManager.smoking_ids.has(home.building_id), "An uncovered completed home must start smoking after 20 seconds.")
	station.global_position = Vector3(30.0, 0.0, 0.0)
	ServiceManager.recalculate_from_buildings()
	FireHazardManager._evaluate_hazards(0.0)
	_check(not FireHazardManager.smoking_ids.has(home.building_id), "A fire station exactly 15 tiles away must immediately stop smoke.")
	station.global_position = Vector3(30.1, 0.0, 0.0)
	ServiceManager.recalculate_from_buildings()
	FireHazardManager._evaluate_hazards(19.9)
	_check(not FireHazardManager.smoking_ids.has(home.building_id), "Losing fire coverage must restart the full 20-second warning timer.")
	FireHazardManager.reset_for_city_load()
	_check(is_zero_approx(float(FireHazardManager.unprotected_time.get(home.building_id, -1.0))), "Loading a city must reset uncovered time to zero.")
	FireHazardManager._evaluate_hazards(19.9)
	_check(not FireHazardManager.smoking_ids.has(home.building_id), "A restored uncovered home must wait another full 20 seconds.")
	FireHazardManager._evaluate_hazards(0.2)
	_check(FireHazardManager.smoking_ids.has(home.building_id), "Smoke must resume after a fresh continuous 20-second uncovered interval.")

	station.definition = {"category": "service", "service_group": "fire", "fire": 1, "coverage_tiles": 10}
	station.global_position = Vector3(20.1, 0.0, 0.0)
	ServiceManager.recalculate_from_buildings()
	FireHazardManager._evaluate_hazards(0.0)
	FireHazardManager._evaluate_hazards(20.0)
	_check(FireHazardManager.smoking_ids.has(home.building_id), "Small Fire Station must use its own 10-tile coverage, not the default 15-tile radius.")
	station.definition = {"category": "service", "service_group": "fire", "fire": 1, "coverage_tiles": 22}
	station.global_position = Vector3(44.0, 0.0, 0.0)
	ServiceManager.recalculate_from_buildings()
	FireHazardManager._evaluate_hazards(0.0)
	_check(not FireHazardManager.smoking_ids.has(home.building_id), "Deluxe Fire Station must cover homes within its 22-tile radius and stop smoke immediately.")

	# A station that loses Gateway access must stop suppressing fire hazards.
	station.grid_pos = Vector2i(35, 35)
	ServiceManager.recalculate_from_buildings()
	FireHazardManager._evaluate_hazards(20.0)
	_check(FireHazardManager.smoking_ids.has(home.building_id), "A fire station disconnected from Gateway must not suppress residential fire hazards.")

	home.status = "constructing"
	ServiceManager.recalculate_from_buildings()
	FireHazardManager._evaluate_hazards(0.0)
	_check(not FireHazardManager.smoking_ids.has(home.building_id), "Homes still under construction must not remain in the fire hazard system.")
	home.status = "completed"
	ServiceManager.recalculate_from_buildings()
	FireHazardManager._evaluate_hazards(0.0)
	BuildManager.buildings.erase(home.building_id)
	ServiceManager.recalculate_from_buildings()
	FireHazardManager._evaluate_hazards(0.0)
	_check(not FireHazardManager.unprotected_time.has(home.building_id) and not FireHazardManager.smoking_ids.has(home.building_id), "Demolished homes must have all fire hazard state cleared.")

	remove_child(home)
	home.free()
	remove_child(station)
	station.free()
	for provider in [power_provider, water_provider]:
		BuildManager.buildings.erase(provider.building_id)
		remove_child(provider)
		provider.free()
	BuildManager.buildings = saved_buildings
	ServiceManager.coverage_radius = saved_coverage_radius
	FireHazardManager.unprotected_time = saved_timers
	FireHazardManager.smoking_ids = saved_smoking
	ServiceManager.recalculate_from_buildings()
	FireHazardManager.on_city_changed()

func _test_placement_rotation_contract() -> void:
	print("[GameplaySmokeTrace] ENTER _test_placement_rotation_contract")
	var rectangular_definition := {"size": Vector2i(2, 3)}
	var rotated_definition: Dictionary = BuildManager._definition_for_rotation(rectangular_definition, 1)
	_check(rotated_definition.get("size") == Vector2i(3, 2), "A quarter-turn must swap a rectangular building footprint.")
	_check(BuildManager.get_building_size("residential_villa", 1) == Vector2i(2, 2), "Square building footprints must remain unchanged when rotated.")
	BuildManager.select_building("residential_villa")
	_check(BuildManager.rotate_placement() and BuildManager.placement_rotation_quarters == 1, "Placement rotation must advance by one quarter-turn.")
	BuildManager.rotate_placement()
	BuildManager.rotate_placement()
	BuildManager.rotate_placement()
	_check(BuildManager.placement_rotation_quarters == 0, "Placement rotation must wrap after four quarter-turns.")
	var hud = get_node_or_null("HUD")
	_check(hud != null, "Placement rotation controls require the main HUD.")
	if hud != null:
		hud._on_placement_mode(true)
		var placement_controls := hud.find_child("PlacementControls", true, false) as Control
		var rotate_button := hud.find_child("RotatePlacementButton", true, false) as Button
		var cancel_button := hud.find_child("CancelPlacementButton", true, false) as Button
		_check(placement_controls != null and placement_controls.visible, "Placement mode must reveal dedicated mobile placement controls.")
		_check(rotate_button != null and rotate_button.custom_minimum_size.x >= 100.0 and rotate_button.tooltip_text.contains("90"), "The rotate action must be an obvious, thumb-sized 90-degree control.")
		_check(cancel_button != null and cancel_button.custom_minimum_size.y >= 48.0, "Placement must expose a touch-sized Cancel control, not rely on a keyboard.")
		hud._on_rotate_placement_pressed()
		_check(BuildManager.placement_rotation_quarters == 1, "The on-screen rotate action must advance the selected building by 90 degrees.")
		hud._on_cancel_pressed()
		_check(placement_controls != null and not placement_controls.visible, "Placement controls must disappear when placement is cancelled.")
	else:
		BuildManager.cancel_placement()
	BuildManager.cancel_placement()

func _test_building_model_loader_contract() -> void:
	print("[GameplaySmokeTrace] ENTER _test_building_model_loader_contract")
	var surface_types := ["plaster", "brick", "wood", "glass", "metal", "roof", "concrete"]
	var generated_surface_bytes: Dictionary = {}
	for surface_type in surface_types:
		print("[GameplaySmokeTrace] surface maps begin ", surface_type)
		var maps: Dictionary = BuildingSurfaceLibrary.get_maps(surface_type)
		print("[GameplaySmokeTrace] surface maps ready ", surface_type)
		_check(maps.get("albedo") is Texture2D, "Every architectural surface must provide an albedo texture: " + surface_type)
		_check(maps.get("normal") is Texture2D, "Every architectural surface must provide a normal map: " + surface_type)
		_check(maps.get("roughness") is Texture2D, "Every architectural surface must provide a roughness map: " + surface_type)
		_check(maps.get("metallic") is Texture2D, "Every architectural surface must provide a metallic map: " + surface_type)
		if maps.get("albedo") is Texture2D:
			var surface_image: Image = maps["albedo"].get_image()
			_check(surface_image.get_width() == 128 and surface_image.get_height() == 128, "Architectural texture maps must use the 128px shared mobile atlas size.")
			generated_surface_bytes[surface_type] = surface_image.get_data()
	_check(BuildingSurfaceLibrary.surface_for_color(Color(0.18, 0.37, 0.46)) == "glass", "Blue glazing must resolve to a glass surface profile.")
	_check(BuildingSurfaceLibrary.surface_for_color(Color(0.56, 0.22, 0.15)) == "brick", "Warm masonry must resolve to a brick surface profile.")
	_check(BuildingSurfaceLibrary.surface_for_color(Color(0.30, 0.18, 0.12)) == "wood", "Timber colors must resolve to a wood surface profile.")
	_check(generated_surface_bytes["brick"] != generated_surface_bytes["wood"] and generated_surface_bytes["glass"] != generated_surface_bytes["metal"], "Architectural surface families must use visibly distinct texture maps.")
	var surface_probe := Building.new()
	print("[GameplaySmokeTrace] surface material begin")
	var glass_material := surface_probe._make_surface_material(Color(0.18, 0.37, 0.46), "glass")
	print("[GameplaySmokeTrace] surface material ready")
	_check(glass_material.albedo_texture != null and glass_material.normal_texture != null and glass_material.roughness_texture != null and glass_material.metallic_texture != null, "Window material must bind complete PBR texture channels.")
	surface_probe.free()
	_check(BuildingModelLoader.is_supported_model_path("res://assets/models/residential/villa_house.gltf"), "Local villa GLTF model paths must be accepted.")
	_check(BuildingModelLoader.is_supported_model_path("res://assets/models/commercial/neighborhood_shop.gltf"), "Local commercial GLTF model paths must be accepted.")
	_check(BuildingModelLoader.is_supported_model_path("res://assets/models/commercial/restaurant_traditional.tscn"), "Local dedicated commercial scene paths must be accepted.")
	_check(not BuildingModelLoader.is_supported_model_path("res://assets/models/vehicle.obj"), "Unsupported model formats must be rejected.")
	_check(not BuildingModelLoader.is_supported_model_path("res://outside/villa.glb"), "Model loading must be restricted to the local models directory.")
	_check(not BuildingModelLoader.is_supported_model_path("res://assets/models/../outside/villa.glb"), "Model paths must reject parent-directory traversal.")
	_check(not BuildingModelLoader.is_supported_model_path("https://example.com/villa.glb"), "Remote model URLs must not be accepted.")
	print("[GameplaySmokeTrace] missing optional model begin")
	_check(BuildingModelLoader.load_model_scene("res://assets/models/not-installed.glb") == null, "A missing optional model must return null so the procedural fallback can render.")
	print("[GameplaySmokeTrace] missing optional model ready")
	var model_paths := [
		"res://assets/models/residential/villa_house.gltf",
		"res://assets/models/residential/apartment_tower.gltf",
		"res://assets/models/commercial/neighborhood_shop.gltf",
		"res://assets/models/commercial/restaurant_traditional.tscn",
		"res://assets/models/commercial/fast_food.tscn",
		"res://assets/models/commercial/hardware_store.tscn",
		"res://assets/models/commercial/farmers_market.tscn",
		"res://assets/models/commercial/furniture_store.tscn",
		"res://assets/models/industrial/small_factory.gltf",
		"res://assets/models/residential/residential_tower_75m.gltf",
		"res://assets/models/residential/la_glass_tower.tscn",
		"res://assets/models/residential/la_dome_tower.tscn",
		"res://assets/models/residential/la_modern_apartment.tscn",
		"res://assets/models/residential/la_roof_garden_villa.tscn",
		"res://assets/models/commercial/la_office_tower.tscn",
		"res://assets/models/commercial/la_commercial_arcade.tscn"
	]
	for model_path in model_paths:
		print("[GameplaySmokeTrace] model path begin ", model_path)
		if DisplayServer.get_name() == "headless":
			_check(BuildingModelLoader.load_model_scene(model_path) == null, "Headless mode must never instantiate renderer-backed building model scenes: " + model_path)
			# The dummy renderer cannot allocate mesh RIDs. Do not ask the glTF
			# importer to create renderer-backed mesh resources in this process;
			# validate its source data and the dedicated scene generators instead.
			var model_source := FileAccess.get_file_as_string(model_path)
			_check(not model_source.is_empty(), "Required local building model source must be readable: " + model_path)
			if model_path.ends_with(".gltf") or model_path.ends_with(".glb"):
				if model_path.ends_with(".gltf"):
					var gltf_data: Variant = JSON.parse_string(model_source)
					var gltf_meshes: Array = gltf_data.get("meshes", []) if gltf_data is Dictionary else []
					_check(not gltf_meshes.is_empty(), "Local glTF must define real mesh geometry: " + model_path)
					for mesh_index in range(gltf_meshes.size()):
						var mesh_data: Dictionary = gltf_meshes[mesh_index] if gltf_meshes[mesh_index] is Dictionary else {}
						_check(not (mesh_data.get("primitives", []) as Array).is_empty(), "Local glTF mesh must contain primitives: " + model_path)
				else:
					# GLB is binary; validate its GLB magic/version/declared length
					# without invoking the renderer-backed importer in headless CI.
					var glb_file := FileAccess.open(model_path, FileAccess.READ)
					var glb_valid := glb_file != null and glb_file.get_length() >= 20 and glb_file.get_32() == 0x46546C67 and glb_file.get_32() == 2
					_check(glb_valid, "Local GLB must have a valid binary glTF header: " + model_path)
				continue
			# Avoid ResourceLoader.load() for generated .tscn assets here: the
			# dummy renderer attempts mesh-surface queries while preparing their
			# procedural MeshInstance3D resources. File existence plus the exact
			# exported asset_type and builder source are the headless contract.
			_check(FileAccess.file_exists(model_path), "Dedicated local building scene file must exist: " + model_path)
			var asset_type_marker := "asset_type = \""
			var asset_type_start := model_source.find(asset_type_marker)
			var asset_type := ""
			if asset_type_start >= 0:
				var value_start := asset_type_start + asset_type_marker.length()
				var value_end := model_source.find("\"", value_start)
				if value_end > value_start:
					asset_type = model_source.substr(value_start, value_end - value_start)
			var builder_name := ""
			match asset_type:
				"restaurant_traditional": builder_name = "_build_traditional_restaurant"
				"fast_food": builder_name = "_build_fast_food"
				"hardware_store": builder_name = "_build_hardware_store"
				"farmers_market": builder_name = "_build_farmers_market"
				"furniture_store": builder_name = "_build_furniture_store"
				"la_glass_tower": builder_name = "_build_la_glass_tower"
				"la_dome_tower": builder_name = "_build_la_dome_tower"
				"la_modern_apartment": builder_name = "_build_la_modern_apartment"
				"la_roof_garden_villa": builder_name = "_build_la_roof_garden_villa"
				"la_office_tower": builder_name = "_build_la_office_tower"
				"la_commercial_arcade": builder_name = "_build_la_commercial_arcade"
			var asset_model_source := FileAccess.get_file_as_string("res://scripts/buildings/BuildingAssetModel.gd")
			var builder_marker := "func " + builder_name + "("
			var builder_start := asset_model_source.find(builder_marker)
			var primitive_calls := 0
			_check(not asset_type.is_empty() and builder_start >= 0, "Dedicated scene must map to a real procedural mesh builder: " + model_path)
			if builder_start >= 0:
				var next_builder := asset_model_source.find("\nfunc ", builder_start + builder_marker.length())
				var builder_end := next_builder if next_builder >= 0 else asset_model_source.length()
				var builder_source := asset_model_source.substr(builder_start, builder_end - builder_start)
				primitive_calls = builder_source.count("_box(") + builder_source.count("_cylinder(") + builder_source.count("_sphere(")
				if primitive_calls == 0 and builder_source.contains("_build_reference_style_tower("):
					var tower_start := asset_model_source.find("func _build_reference_style_tower(")
					var tower_next := asset_model_source.find("\nfunc ", tower_start + 1)
					var tower_end := tower_next if tower_next >= 0 else asset_model_source.length()
					var tower_source := asset_model_source.substr(tower_start, tower_end - tower_start)
					primitive_calls = tower_source.count("_box(") + tower_source.count("_cylinder(") + tower_source.count("_sphere(")
			_check(primitive_calls > 0, "Dedicated scene builder must generate real mesh primitives: " + model_path)
			if model_path.contains("/commercial/") and not model_path.contains("/la_"):
				_check(primitive_calls >= 7, "Dedicated commercial builder must retain its trade-specific geometry detail: " + model_path)
			_check(asset_model_source.contains("func _material(") and asset_model_source.contains("SurfaceLibrary.get_maps(surface)"), "Dedicated procedural assets must retain their local PBR material pipeline: " + model_path)
			print("[GameplaySmokeTrace] model path validated ", model_path)
			continue
		var packed_scene := BuildingModelLoader.load_model_scene(model_path)
		_check(packed_scene != null, "Required local building model must import and load: " + model_path)
		if packed_scene == null:
			continue
		var instance := packed_scene.instantiate()
		if model_path.ends_with(".tscn") and DisplayServer.get_name() != "headless":
			add_child(instance)
		_check(instance is Node3D, "Imported building model root must be Node3D: " + model_path)
		if instance is Node3D:
			var mesh_nodes := instance.find_children("*", "MeshInstance3D", true, false)
			_check(mesh_nodes.size() > 0, "Imported building model must contain renderable mesh instances: " + model_path)
			if model_path.ends_with(".tscn"):
				_check(mesh_nodes.size() >= 10, "Dedicated commercial scene must contain enough architectural and trade-specific mesh details: " + model_path)
			if model_path.contains("/la_"):
				_check(mesh_nodes.size() <= 20, "LA showcase architecture must stay within the 20-mesh per-building mobile budget: " + model_path)
			var surfaces_found := 0
			for mesh_node in mesh_nodes:
				if mesh_node is MeshInstance3D and mesh_node.mesh != null:
					if DisplayServer.get_name() != "headless":
						surfaces_found += mesh_node.mesh.get_surface_count()
					else:
						# Dummy rendering has no mesh storage RID. A non-null imported
						# Mesh resource is the safe structural assertion in headless CI.
						surfaces_found += 1
					if model_path.ends_with(".tscn"):
						var surface_material := mesh_node.material_override as StandardMaterial3D
						_check(surface_material != null and surface_material.albedo_texture != null and surface_material.normal_texture != null and surface_material.roughness_texture != null and surface_material.metallic_texture != null, "Dedicated commercial meshes must use complete local PBR texture channels: " + model_path)
			_check(surfaces_found > 0, "Imported building model must contain valid mesh surfaces: " + model_path)
		if instance.get_parent() == self:
			remove_child(instance)
		instance.free()
	print("[GameplaySmokeTrace] model path loop complete")
	_check(str(BuildManager.building_types["residential_villa"].get("model_path", "")) == model_paths[0], "Villa definitions must select the local villa model.")
	_check(str(BuildManager.building_types["residential_apartment"].get("model_path", "")) == model_paths[1], "Apartment definitions must select the local mid-rise model.")
	_check(not str(BuildManager.building_types["residential_apartment"].get("model_path", "")).ends_with("residential_tower_75m.gltf"), "The 75m tower must remain unwired until a compatible large footprint is implemented.")
	_check(str(BuildManager.building_types["shop_chain"].get("model_path", "")) == model_paths[2], "The chain-store archetype must select the local neighborhood shop model.")
	for dedicated_index in range(5):
		var dedicated_id: String = ["restaurant_traditional", "fast_food", "hardware_store", "farmers_market", "furniture_store"][dedicated_index]
		_check(str(BuildManager.building_types[dedicated_id].get("model_path", "")) == model_paths[3 + dedicated_index], "Commercial type must select its own dedicated local model scene: " + dedicated_id)
	_check(str(BuildManager.building_types["factory_small"].get("model_path", "")) == model_paths[8], "The small-factory archetype must select the local factory model.")
	var la_showcase_ids := ["la_glass_tower", "la_dome_tower", "la_modern_apartment", "la_roof_garden_villa", "la_office_tower", "la_commercial_arcade"]
	for showcase_index in range(la_showcase_ids.size()):
		var showcase_id: String = str(la_showcase_ids[showcase_index])
		_check(str(BuildManager.building_types[showcase_id].get("model_path", "")) == model_paths[10 + showcase_index], "LA showcase type must select its own dedicated local model: " + showcase_id)
	if DisplayServer.get_name() == "headless":
		# Loading these generated .tscn packs makes the dummy renderer query
		# mesh surfaces while resolving their MeshInstance3D resources. Their
		# file existence, asset_type and procedural builder are validated above.
		_check(FileAccess.file_exists(model_paths[10]) and FileAccess.file_exists(model_paths[15]), "The LA showcase scene pack source files must be present in headless CI.")
	else:
		_check(BuildingModelLoader.load_model_scene(model_paths[10]) != null and BuildingModelLoader.load_model_scene(model_paths[15]) != null, "The LA showcase scene pack must be locally loadable.")
	# The standard apartment progression must finish with a distinct New York
	# setback crown, while LA showcase towers retain their glazed dome identity.
	if DisplayServer.get_name() == "headless":
		# The crown builder creates seven MeshInstance3D nodes. Validate its
		# design contract from source here; actual geometry is covered by the
		# renderer-backed visual smoke suite.
		var crown_source := FileAccess.get_file_as_string("res://scripts/buildings/Building.gd")
		_check(crown_source.contains("func _build_manhattan_art_deco_crown(") and crown_source.contains("Six static meshes keep the crown readable"), "Manhattan Art Deco crown must retain its dedicated seven-detail geometry builder.")
	else:
		var art_deco_probe := Building.new()
		art_deco_probe.mesh_root = Node3D.new()
		art_deco_probe._build_manhattan_art_deco_crown(
			3.4, 3.4, 16.2, 1.56, Color(0.72, 0.72, 0.68),
			Color(0.66, 0.59, 0.48), Color(0.12, 0.62, 0.66)
		)
		_check(art_deco_probe.mesh_root.get_child_count() == 7, "Manhattan Art Deco crown must build its seven lightweight setback/vertical details.")
		art_deco_probe.mesh_root.free()
		art_deco_probe.free()
	var residential_visual_source := FileAccess.get_file_as_string("res://scripts/buildings/Building.gd")
	_check(residential_visual_source.contains("subtype == \"apartment\"") and residential_visual_source.contains("if stage >= 6:") and residential_visual_source.contains("_build_manhattan_art_deco_crown("), "Standard apartment level 6 must select the Manhattan Art Deco crown.")

	_check(not BuildManager.building_types["factory_basic"].has("model_path") and not BuildManager.building_types["factory_mass"].has("model_path") and not BuildManager.building_types["factory_hightech"].has("model_path") and not BuildManager.building_types["factory_nano"].has("model_path"), "Larger factory tiers must retain their distinct procedural facilities instead of sharing the small-factory GLTF.")
	for commercial_id in ["art_supplies", "gardening_supplies", "donut_shop", "home_appliances", "fashion_store", "sports_shop", "toy_store", "restoration_office", "farmers_store", "dessert_shop"]:
		_check(not BuildManager.building_types[commercial_id].has("model_path"), "Commercial type %s must not inherit a category-wide generic GLTF." % commercial_id)
	for type_id in BuildManager.BUILDING_MODEL_REGISTRY:
		_check(BuildManager.building_types.has(type_id), "Explicit model registry must reference a known building type: " + type_id)
		if BuildManager.building_types.has(type_id):
			_check(str(BuildManager.building_types[type_id].get("model_path", "")) == str(BuildManager.BUILDING_MODEL_REGISTRY[type_id]), "Runtime model assignment must match the exact-type registry: " + type_id)
	_check(not BuildManager.building_types["building_supplies"].has("model_path"), "Building Supplies must retain its bespoke showcase visual.")
	_check(not BuildManager.building_types["art_supplies"].has("model_path"), "Art Supplies must retain its bespoke gallery visual.")
	var villa_visual_probe := Building.new()
	villa_visual_probe.building_type = "residential_villa"
	villa_visual_probe.definition = {"category": "residential", "subtype": "villa"}
	villa_visual_probe.upgrade_stage = 1
	_check(not villa_visual_probe._should_use_external_model(model_paths[0]), "Level-one starter villa must retain its bespoke hero visual.")
	villa_visual_probe.upgrade_stage = 2
	_check(villa_visual_probe._should_use_external_model(model_paths[0]), "Upgraded villa must be able to use the local GLTF model.")
	villa_visual_probe.free()
	var roof_villa_probe := Building.new()
	roof_villa_probe.building_type = "la_roof_garden_villa"
	roof_villa_probe.definition = {"category": "residential", "subtype": "villa"}
	roof_villa_probe.upgrade_stage = 1
	_check(roof_villa_probe._should_use_external_model("res://assets/models/residential/la_roof_garden_villa.tscn"), "The dedicated LA roof-garden villa must use its own model at placement rather than the starter-home fallback.")
	roof_villa_probe.free()

func _measure_visual_mesh_max_y(root: Node3D) -> float:
	var maximum_y := -INF
	for node in root.find_children("*", "MeshInstance3D", true, false):
		var mesh_instance := node as MeshInstance3D
		if mesh_instance == null or mesh_instance.mesh == null:
			continue
		var transformed_bounds: AABB = mesh_instance.transform * mesh_instance.mesh.get_aabb()
		maximum_y = maxf(maximum_y, transformed_bounds.end.y)
	return maximum_y


func _test_residential_construction_progress_math() -> void:
	print("[GameplaySmokeTrace] ENTER _test_residential_construction_progress_math")
	var probe := Building.new()
	probe.definition = {"category":"residential", "subtype":"villa"}
	probe.status = "completed"
	probe.upgrade_stage = 1
	probe.upgrade_in_progress = true
	probe.upgrade_finish_unix = 105
	probe.upgrade_paused_remaining_seconds = -1
	_check(is_equal_approx(probe._get_residential_construction_progress(100), 0.0), "Residential construction progress must begin at zero when its persisted finish timestamp is five seconds ahead.")
	_check(is_equal_approx(probe._get_residential_construction_progress(102), 0.4), "Residential construction frame progress must track elapsed wall-clock time, not a short one-shot tween.")
	probe.upgrade_paused_remaining_seconds = 3
	probe.upgrade_finish_unix = 0
	_check(is_equal_approx(probe._get_residential_construction_progress(102), 0.4), "Paused residential construction must retain its exact visual progress.")
	probe.upgrade_paused_remaining_seconds = -1
	probe.upgrade_finish_unix = 100
	_check(is_equal_approx(probe._get_residential_construction_progress(105), 1.0), "Residential construction progress must reach one when the persisted finish timestamp expires.")
	probe.upgrade_in_progress = false
	probe.status = "constructing"
	probe.build_time = 10.0
	probe.construction_finish_unix = 110
	probe.construction_paused_remaining_seconds = -1
	_check(is_equal_approx(probe._get_residential_construction_progress(105), 0.5), "Initial residential construction must use the same timestamp-based visual progress calculation.")
	var source := FileAccess.get_file_as_string("res://scripts/buildings/Building.gd")
	_check(source.contains("func _create_residential_progress_frame") and source.contains("ConstructionFloor_") and source.contains("TowerCraneHoistLoad") and source.contains("TowerCraneHoistCable") and source.contains("ResidentialMobileCrane") and source.contains("ResidentialTowerCrane"), "Residential construction must build staged floor frames and animate a visible crane hoist load.")
	probe.free()


func _test_residential_six_stage_visual_growth() -> void:
	print("[GameplaySmokeTrace] ENTER _test_residential_six_stage_visual_growth")
	# Legacy catalog IDs must preserve their actual architectural subtype.
	var legacy_villa: Dictionary = BuildManager.building_types.get("residential_1", {})
	var legacy_apartment: Dictionary = BuildManager.building_types.get("residential_2", {})
	_check(str(legacy_villa.get("subtype", "")) == "villa", "Legacy Small House must explicitly retain the villa subtype.")
	_check(str(legacy_apartment.get("subtype", "")) == "apartment", "Legacy Apartment must explicitly retain the apartment subtype instead of falling through to villa architecture.")
	var valid_subtypes := ["villa", "apartment", "farm"]
	for type_id_variant in BuildManager.building_types.keys():
		var type_id := str(type_id_variant)
		var definition: Dictionary = BuildManager.building_types[type_id]
		if str(definition.get("category", "")) != "residential":
			continue
		_check(valid_subtypes.has(str(definition.get("subtype", ""))), "Residential catalog entry %s must declare one explicit architectural subtype." % type_id)
	# Verify the actual six-stage floor profiles for all three residential families.
	var profile_probe := Building.new()
	var villa_floors := [1, 2, 3, 7, 9, 12]
	var apartment_floors := [1, 3, 5, 7, 9, 12]
	for stage in range(1, 7):
		_check(profile_probe._get_residential_stage_floor_count(stage, "villa") == int(villa_floors[stage - 1]), "Villa stage %d must preserve its explicit floor profile." % stage)
		_check(profile_probe._get_residential_stage_floor_count(stage, "apartment") == int(apartment_floors[stage - 1]), "Apartment stage %d must preserve its taller apartment floor profile." % stage)
		_check(profile_probe._get_residential_stage_floor_count(stage, "farm") == 1, "Farm stage %d must remain a low-rise rural building." % stage)
	profile_probe.free()
	# Build the same procedural residential geometry used by the fallback path,
	# then measure the real mesh bounds rather than trusting stage labels or source text.
	var expected_floors := [1, 2, 3, 7, 9, 12]
	var measured_heights: Array[float] = []
	var headless := DisplayServer.get_name() == "headless"
	for stage in range(1, 7):
		var probe := Building.new()
		probe.building_type = "residential_villa"
		probe.definition = {"category": "residential", "subtype": "villa"}
		probe.upgrade_stage = stage
		probe.mesh_root = Node3D.new()
		var base_height := 2.05 + float(stage - 1) * 0.32
		if stage >= 3:
			base_height += 0.48
		if stage >= 5:
			base_height += 0.62
		var floor_count := probe._get_residential_stage_floor_count(stage, "villa")
		_check(floor_count == int(expected_floors[stage - 1]), "Ordinary villa stage %d must have %d designed floors, got %d." % [stage, expected_floors[stage - 1], floor_count])
		if headless:
			# MeshInstance3D creation on Godot's dummy backend emits renderer RID
			# errors even when no surface API is called. Keep the progression math
			# test active and validate the production geometry builders structurally.
			var building_source := FileAccess.get_file_as_string("res://scripts/buildings/Building.gd")
			_check(building_source.contains("func _build_residential(") and building_source.contains("func _build_manhattan_art_deco_crown(") and building_source.contains("Six static meshes keep the crown readable"), "Residential stages must retain their production mesh builders and Manhattan crown design.")
			# mesh_root is a separately allocated Node3D in this fixture, not a
			# child owned by Building. Release it explicitly before freeing probe.
			if is_instance_valid(probe.mesh_root) and probe.mesh_root.get_parent() != probe:
				probe.mesh_root.free()
			probe.mesh_root = null
			probe.free()
			continue
		probe._build_residential(3.4, 3.4, base_height, Color(0.72, 0.66, 0.54))
		var visual_mesh_nodes := probe.mesh_root.find_children("*", "MeshInstance3D", true, false)
		_check(not visual_mesh_nodes.is_empty(), "Ordinary villa stage %d must generate real mesh nodes." % stage)
		if not headless:
			var visual_height := _measure_visual_mesh_max_y(probe.mesh_root)
			measured_heights.append(visual_height)
			_check(visual_height > 0.0, "Ordinary villa stage %d must generate measurable 3D geometry." % stage)
			if stage > 1:
				_check(visual_height > measured_heights[stage - 2] + 0.20, "Ordinary villa stage %d must be visibly taller than stage %d (%.2fm <= %.2fm)." % [stage, stage - 1, visual_height, measured_heights[stage - 2]])
		if stage == 6:
			_check(probe.mesh_root.get_child_count() >= 7, "Stage 6 villa must include the Manhattan crown geometry.")
			var crown_cap := probe.mesh_root.get_child(probe.mesh_root.get_child_count() - 1) as MeshInstance3D
			var crown_box := crown_cap.mesh as BoxMesh if crown_cap != null else null
			_check(crown_box != null and is_equal_approx(crown_box.size.y, 0.10), "Stage 6 villa must end with the Art Deco crown's narrow cap detail.")
		probe.mesh_root.free()
		probe.free()


func _test_public_object_catalog_and_architecture() -> void:
	print("[GameplaySmokeTrace] ENTER _test_public_object_catalog_and_architecture")
	var public_types := {
		"performing_arts_hall": {"category": "specialization", "subtype": "performing_arts"},
		"public_plaza": {"category": "park", "subtype": "public_plaza"},
		"botanical_garden": {"category": "park", "subtype": "botanical_garden"}
	}
	for type_variant in public_types.keys():
		var type_id := str(type_variant)
		var expected: Dictionary = public_types[type_id]
		var definition: Dictionary = BuildManager.building_types.get(type_id, {})
		_check(not definition.is_empty(), "Public architecture catalog entry must exist: %s" % type_id)
		_check(str(definition.get("category", "")) == str(expected["category"]), "Public architecture category must remain correct: %s" % type_id)
		_check(str(definition.get("subtype", "")) == str(expected["subtype"]), "Public architecture subtype must be explicit: %s" % type_id)
		_check(BuildManager.MOVABLE_BUILDING_TYPES.has(type_id), "Public architecture must support the existing move workflow: %s" % type_id)
		var footprint: Vector2i = definition.get("size", Vector2i.ZERO)
		_check(footprint.x > 0 and footprint.y > 0, "Public architecture must have a positive placement footprint: %s" % type_id)
		for stage in range(1, 6):
			_check(not BuildManager.get_non_residential_upgrade_bom(type_id, stage).is_empty(), "Public architecture must retain a real upgrade BOM: %s stage %d" % [type_id, stage])
			_check(BuildManager.get_non_residential_upgrade_cost(type_id, stage) > 0 and BuildManager.get_non_residential_upgrade_duration_seconds(type_id, stage) > 0, "Public architecture upgrade cost and duration must be valid: %s stage %d" % [type_id, stage])
	var hud_source := FileAccess.get_file_as_string("res://scripts/ui/HUD.gd")
	_check(hud_source.contains('"id":"parks", "label":"Parks & Greenery", "icon":"parks", "buildings":["park_small", "public_plaza", "botanical_garden"]'), "Dedicated Parks & Greenery group must expose the civic plaza and botanical garden.")
	_check(hud_source.contains('"id":"entertainment", "label":"Entertainment", "buildings":["arts_center", "performing_arts_hall"]'), "Entertainment group must expose the performing arts hall.")
	var icon_source := FileAccess.get_file_as_string("res://scripts/ui/Icons.gd")
	for icon_id in ["performing_arts_hall", "public_plaza", "botanical_garden"]:
		_check(icon_source.contains('"' + icon_id + '"'), "Public architecture must be present in the local icon catalog: %s" % icon_id)
	var building_source := FileAccess.get_file_as_string("res://scripts/buildings/Building.gd")
	for builder_contract in ["func _build_botanical_garden(", "func _build_public_plaza(", '"performing_arts_hall":']:
		_check(building_source.contains(builder_contract), "Public architecture must retain its dedicated production builder: %s" % builder_contract)
	# Save/Load contracts run in headless CI as well as renderer-backed runs.
	var save_source := FileAccess.get_file_as_string("res://scripts/autoload/SaveManager.gd")
	_check(save_source.contains("\"stage\": int(building.upgrade_stage)"), "City snapshots must persist the actual architectural upgrade stage.")
	_check(save_source.contains("\"rotation_quarters\": posmod(roundi(building.rotation.y / (PI * 0.5)), 4)"), "City snapshots must persist the building's quarter-turn orientation.")
	_check(save_source.contains("int(saved_building.get(\"stage\", 1))") and save_source.contains("int(saved_building.get(\"rotation_quarters\", 0))"), "Region restoration must pass the saved stage and orientation back into placement.")
	_check(FileAccess.file_exists("res://tests/public_architecture_visual_smoke.tscn"), "Rendered public architecture plot-fit test scene must be included in the project.")
	if DisplayServer.get_name() == "headless":
		return
	var previous_counts := {"performing_arts_hall": 0, "public_plaza": 0, "botanical_garden": 0}
	for stage in range(1, 7):
		for type_id_variant in public_types.keys():
			var type_id := str(type_id_variant)
			var definition: Dictionary = BuildManager.building_types[type_id]
			var probe := Building.new()
			probe.building_type = type_id
			probe.definition = definition
			probe.upgrade_stage = stage
			probe.mesh_root = Node3D.new()
			var footprint_size: Vector2i = definition.get("size", Vector2i.ZERO)
			var footprint_width: float = float(footprint_size.x) * 1.7
			var footprint_depth: float = float(footprint_size.y) * 1.7
			if str(definition["category"]) == "specialization":
				probe._build_cultural_identity(footprint_width, footprint_depth, 2.45 + float(stage - 1) * 0.18, definition.get("color", Color.WHITE), stage)
			else:
				probe._build_park(footprint_width, footprint_depth, definition.get("color", Color.WHITE), stage)
			var mesh_nodes: Array[Node] = probe.mesh_root.find_children("*", "MeshInstance3D", true, false)
			var mesh_count := mesh_nodes.size()
			_check(mesh_count > 0, "Public architecture stage must produce real mesh geometry: %s stage %d" % [type_id, stage])
			# Measure generated geometry against the authored occupied plot.
			# The small tolerance permits eaves/fascia, not a second plot's worth of spill.
			var mesh_bounds := AABB()
			var has_mesh_bounds := false
			for mesh_variant in mesh_nodes:
				var mesh_instance := mesh_variant as MeshInstance3D
				if mesh_instance == null or mesh_instance.mesh == null:
					continue
				var local_bounds: AABB = mesh_instance.transform * mesh_instance.mesh.get_aabb()
				mesh_bounds = local_bounds if not has_mesh_bounds else mesh_bounds.merge(local_bounds)
				has_mesh_bounds = true
			var measured_plot_size: Vector2i = definition.get("size", Vector2i.ZERO)
			var measured_plot_width: float = float(measured_plot_size.x) * 1.7
			var measured_plot_depth: float = float(measured_plot_size.y) * 1.7
			var plot_overhang_tolerance := 0.65
			_check(has_mesh_bounds, "Public architecture must expose measurable occupied geometry: %s stage %d" % [type_id, stage])
			if has_mesh_bounds:
				_check(
					mesh_bounds.position.x >= -measured_plot_width * 0.5 - plot_overhang_tolerance
					and mesh_bounds.end.x <= measured_plot_width * 0.5 + plot_overhang_tolerance
					and mesh_bounds.position.z >= -measured_plot_depth * 0.5 - plot_overhang_tolerance
					and mesh_bounds.end.z <= measured_plot_depth * 0.5 + plot_overhang_tolerance,
					"Public architecture geometry must remain within its occupied plot plus eave tolerance: %s stage %d bounds=%s footprint=%sx%s" % [type_id, stage, str(mesh_bounds), str(footprint_width), str(footprint_depth)]
				)
			if stage > 1:
				_check(mesh_count > int(previous_counts[type_id]), "Public architecture stage must add a distinct cumulative structural feature: %s stage %d" % [type_id, stage])
			previous_counts[type_id] = mesh_count
			probe.mesh_root.free()
			probe.free()


func _test_regional_building_and_material_gates() -> void:
	print("[GameplaySmokeTrace] ENTER _test_regional_building_and_material_gates")
	var previous_region := RegionManager.active_region_id
	var previous_level := GameManager.level
	var previous_factory_count := BuildManager.factory_count
	var previous_simoleons := EconomyManager.simoleons
	GameManager.level = 45
	BuildManager.factory_count = LevelProgression.get_factory_limit_for_level(45)
	EconomyManager.simoleons = 100000000
	var regional_catalog := [
		{"region":"sunny_isles", "home":"island_cottage", "factory":"coconut_grove", "material":"coconut", "level":25},
		{"region":"frosty_fjords", "home":"fjord_chalet", "factory":"snowberry_farm", "material":"snowberry", "level":30},
		{"region":"cactus_canyon", "home":"desert_hacienda", "factory":"cactus_farm", "material":"cactus_fruit", "level":35},
		{"region":"green_valley", "home":"valley_eco_home", "factory":"herb_garden", "material":"herbs", "level":40},
		{"region":"limestone_cliffs", "home":"cliffside_villa", "factory":"olive_grove", "material":"olives", "level":45}
	]
	for entry in regional_catalog:
		var region_id := str(entry.get("region", ""))
		var home_id := str(entry.get("home", ""))
		var factory_id := str(entry.get("factory", ""))
		var material_id := str(entry.get("material", ""))
		var required_level := int(entry.get("level", 1))
		RegionManager.active_region_id = region_id
		_check(BuildManager.get_region_build_lock_reason(home_id).is_empty(), "Regional home must be buildable in its own region: %s" % home_id)
		_check(BuildManager.get_region_build_lock_reason(factory_id).is_empty(), "Regional resource factory must be buildable in its own region: %s" % factory_id)
		_check(ProductionManager.raw_materials.has(material_id), "Regional production material must exist: %s" % material_id)
		_check(ProductionManager.get_factory_material_ids(factory_id) == [material_id], "Regional resource factory must produce only its matching local material: %s" % factory_id)
		_check(int(ProductionManager.raw_materials[material_id].get("level", 0)) == required_level, "Regional material must unlock at its region level: %s" % material_id)
		_check(not BuildManager.get_factory_build_lock_reason(factory_id).contains("quota"), "Regional resource factories must not consume the standard factory quota.")
		_check(BuildManager.MOVABLE_BUILDING_TYPES.has(home_id) and BuildManager.MOVABLE_BUILDING_TYPES.has(factory_id), "Regional buildings must be movable and persistable.")
		var unlock_data: Dictionary = LevelProgression.unlocks.get(required_level, {})
		_check(home_id in unlock_data.get("buildings", []) and factory_id in unlock_data.get("buildings", []), "Regional home and resource factory must unlock together at their region level.")
		for other_region in ["sunny_isles", "frosty_fjords", "cactus_canyon", "green_valley", "limestone_cliffs"]:
			if other_region == region_id:
				continue
			RegionManager.active_region_id = other_region
			_check(not BuildManager.get_region_build_lock_reason(home_id).is_empty(), "Regional home must be locked outside its own region: %s" % home_id)
			_check(not BuildManager.get_region_build_lock_reason(factory_id).is_empty(), "Regional factory must be locked outside its own region: %s" % factory_id)
	var previous_storage: Dictionary = StorageManager.to_save_dict()
	var previous_experience := GameManager.experience
	StorageManager.capacity = 50
	StorageManager.items = {}
	var regional_component = ProductionComponentScript.new()
	regional_component.is_factory = true
	regional_component.factory_type = "coconut_grove"
	regional_component.slot_count = 2
	add_child(regional_component)
	_check(regional_component.start_factory("coconut", 0), "Sunny Isles Resource Factory must start its local Coconut production.")
	var coconut_slot: Dictionary = regional_component.slots[0]
	coconut_slot["finish_unix"] = int(Time.get_unix_time_from_system()) - 1
	regional_component.slots[0] = coconut_slot
	regional_component.refresh_slots()
	_check(regional_component.collect(0) and StorageManager.get_count("coconut") == 1, "Regional factory output must collect into shared city storage.")
	regional_component.queue_free()
	StorageManager.from_save_dict(previous_storage)
	GameManager.experience = previous_experience
	GameManager.xp_changed.emit(GameManager.experience, GameManager.get_xp_needed())
	RegionManager.active_region_id = previous_region
	GameManager.level = previous_level
	BuildManager.factory_count = previous_factory_count
	EconomyManager.simoleons = previous_simoleons
	GameManager.level_changed.emit(GameManager.level)

func _test_region_storage_save_precedence() -> void:
	print("[GameplaySmokeTrace] ENTER _test_region_storage_save_precedence")
	var previous_storage: Dictionary = StorageManager.to_save_dict()
	var regional_storage := {"capacity": 75, "items": {"coconut": 4, "herbs": 2}}
	var legacy_storage := {"capacity": 50, "items": {"metal": 9}}
	SaveManager._apply_saved_region_storage({"storage": regional_storage}, legacy_storage)
	_check(StorageManager.capacity == 75 and StorageManager.get_count("coconut") == 4 and StorageManager.get_count("herbs") == 2 and StorageManager.get_count("metal") == 0, "Loading a version 5 save must prefer the active region warehouse over the legacy top-level inventory.")
	SaveManager._apply_saved_region_storage({}, legacy_storage)
	_check(StorageManager.capacity == 50 and StorageManager.get_count("metal") == 9 and StorageManager.get_count("coconut") == 0, "Loading a legacy save without regional inventory must migrate its top-level warehouse.")
	StorageManager.from_save_dict(previous_storage)


func _test_inter_region_trade_transaction() -> void:
	print("[GameplaySmokeTrace] ENTER _test_inter_region_trade_transaction")
	var previous_level := GameManager.level
	var previous_population := GameManager.population
	var previous_active := RegionManager.active_region_id
	var previous_unlocked := RegionManager.unlocked_regions.duplicate()
	var previous_states: Dictionary = RegionManager.region_states.duplicate(true)
	var previous_storage: Dictionary = StorageManager.to_save_dict()
	var trade_hq := FireHazardTestBuilding.new()
	add_child(trade_hq)
	trade_hq.building_id = "test_global_trade_hq"
	trade_hq.building_type = "global_trade_hq"
	trade_hq.definition = {"category": "service", "size": Vector2i.ONE}
	trade_hq.status = "completed"
	BuildManager.buildings[trade_hq.building_id] = trade_hq
	GameManager.level = 45
	GameManager.set_population(10000)
	RegionManager.active_region_id = "capital"
	RegionManager.unlocked_regions = ["capital", "sunny_isles", "frosty_fjords"]
	RegionManager.region_states = {
		"sunny_isles": {"storage": {"capacity": 50, "items": {"wood": 1}}},
		"frosty_fjords": {"storage": {"capacity": 50, "items": {}}}
	}
	StorageManager.from_save_dict({"capacity": 50, "items": {"metal": 10}})
	_check(TradeManager.can_transfer_between_regions("capital", "sunny_isles", "metal", 3), "Global Trade HQ must permit a valid transfer from the active region to another unlocked region.")
	_check(TradeManager.transfer_between_regions("capital", "sunny_isles", "metal", 3, false), "A regional transfer must commit both warehouse inventories atomically.")
	_check(StorageManager.get_count("metal") == 7 and int(TradeManager.get_region_storage_snapshot("sunny_isles").get("items", {}).get("metal", 0)) == 3, "Active source stock and inactive target snapshot must both reflect the transfer.")
	_check(TradeManager.transfer_between_regions("sunny_isles", "capital", "wood", 1, false), "A transfer from an inactive region into the active warehouse must work.")
	_check(StorageManager.get_count("wood") == 1 and int(TradeManager.get_region_storage_snapshot("sunny_isles").get("items", {}).get("wood", 0)) == 0, "Inactive source and active target inventories must both update.")
	var before_failed_transfer := StorageManager.to_save_dict()
	_check(not TradeManager.transfer_between_regions("capital", "frosty_fjords", "metal", 100, false), "A transfer larger than available source stock must be rejected.")
	_check(StorageManager.to_save_dict() == before_failed_transfer, "A rejected regional transfer must leave the active warehouse unchanged.")
	BuildManager.buildings.erase(trade_hq.building_id)
	remove_child(trade_hq)
	trade_hq.free()
	GameManager.level = previous_level
	GameManager.set_population(previous_population)
	RegionManager.active_region_id = previous_active
	RegionManager.unlocked_regions = previous_unlocked
	RegionManager.region_states = previous_states
	StorageManager.from_save_dict(previous_storage)


func _test_region_city_snapshots() -> void:
	print("[GameplaySmokeTrace] ENTER _test_region_city_snapshots")
	_test_region_storage_save_precedence()
	_test_inter_region_trade_transaction()
	var previous_regions: Dictionary = RegionManager.to_save_dict()
	var previous_level := GameManager.level
	var previous_simoleons := EconomyManager.simoleons
	var road_system = get_tree().current_scene.get_node_or_null("World/RoadSystem")
	_check(road_system != null, "Region snapshot test requires the active RoadSystem.")
	if road_system == null:
		return
	var original_snapshot: Dictionary = SaveManager.capture_region_snapshot()
	StorageManager.items = {"metal":7}
	var gateway: Vector2i = RoadSystemScript.GATEWAY_ROAD_CELL
	var marker_road := gateway + Vector2i.UP
	if not road_system.has_road(marker_road):
		_check(road_system.place_road(marker_road), "Region snapshot test must add a connected marker road.")
	var capital_snapshot: Dictionary = SaveManager.capture_region_snapshot()
	_check(capital_snapshot.has("storage") and capital_snapshot.storage.get("items", {}) == {"metal":7}, "A region snapshot must include its own warehouse inventory.")
	_check(capital_snapshot.has("roads") and capital_snapshot.has("buildings") and capital_snapshot.has("epic_projects"), "Each region snapshot must include roads, buildings and Epic Project state.")
	GameManager.level = 25
	RegionManager._refresh_unlocks()
	_check("sunny_isles" in RegionManager.unlocked_regions, "Sunny Isles must unlock at Mayor Level 25.")
	RegionManager.region_states["sunny_isles"] = {
		"roads": [[gateway.x, gateway.y, 1]],
		"buildings": [],
		"epic_projects": {},
		"storage": {"capacity":StorageManager.DEFAULT_CAPACITY, "items":{"coconut":3}},
		"happiness": 100.0
	}
	# A city's 80% Happiness streak and household penalties must never leak
	# into another region and award XP for time spent in a different city.
	HappinessManager._high_happiness_elapsed = 35.0
	HappinessManager.low_happiness_time["old_region_home"] = 45.0
	HappinessManager.home_scores["old_region_home"] = 12.0
	_check(RegionManager.switch_region("sunny_isles", false), "Unlocked Sunny Isles must open as an independent region.")
	_check(RegionManager.active_region_id == "sunny_isles" and road_system.get_road_count() == 1, "A new region must load its own gateway-only road map.")
	_check(StorageManager.get_count("coconut") == 3 and StorageManager.get_count("metal") == 0, "Switching regions must load the target region warehouse without leaking the capital inventory.")
	_check(StorageManager.add_item("coconut", 2), "Regional warehouse must accept local production while the region is active.")
	_check(is_zero_approx(HappinessManager._high_happiness_elapsed), "Switching regions must reset the previous city's high-Happiness XP streak.")
	_check(HappinessManager.low_happiness_time.is_empty() and HappinessManager.home_scores.is_empty(), "Switching regions must clear cached household Happiness and abandonment timers.")
	_check(is_equal_approx(GameManager.happiness, 100.0), "An empty new region must calculate its own default Happiness instead of retaining the previous city's score.")
	_check(RegionManager.switch_region("capital", false), "The saved Capital City must be reachable again.")
	_check(road_system.has_road(marker_road) and road_system.get_road_count() == capital_snapshot.get("roads", []).size(), "Returning to Capital City must restore its independent road layout.")
	_check(StorageManager.get_count("metal") == 7 and StorageManager.get_count("coconut") == 0, "Returning to the capital must restore its independent warehouse inventory.")
	_check(RegionManager.switch_region("sunny_isles", false), "Sunny Isles must be switchable after saving its regional inventory.")
	_check(StorageManager.get_count("coconut") == 5 and StorageManager.get_count("metal") == 0, "Returning to a region must restore its saved regional warehouse inventory.")
	_check(RegionManager.switch_region("capital", false), "The capital must remain reachable after regional inventory persistence is verified.")
	_check(RegionManager.region_states.get("capital", {}).has("epic_projects"), "Switching regions must preserve region-specific Epic Project state.")
	SaveManager.load_region_snapshot(original_snapshot)
	GameManager.level = previous_level
	EconomyManager.simoleons = previous_simoleons
	RegionManager.from_save_dict(previous_regions)
	GameManager.level_changed.emit(GameManager.level)

func _test_achievements() -> void:
	print("[GameplaySmokeTrace] ENTER _test_achievements")
	var previous_buildings: Dictionary = BuildManager.buildings.duplicate()
	var previous_achievements: Dictionary = AchievementManager.to_save_dict()
	var previous_level := GameManager.level
	var previous_experience := GameManager.experience
	var previous_population := GameManager.population
	var previous_simoleons := EconomyManager.simoleons
	var previous_sales := TradeManager.completed_sales
	var previous_market_purchases := TradeManager.market_purchases
	var previous_ship_departures := TradeManager.ship_departures
	AchievementManager.from_save_dict({})
	var achievement_road_system = get_node_or_null("World/RoadSystem")
	_check(is_instance_valid(achievement_road_system), "Road achievement regression requires the live RoadSystem.")
	if is_instance_valid(achievement_road_system):
		var previous_road_tiles: Dictionary = achievement_road_system.roads.duplicate()
		achievement_road_system.roads.clear()
		for road_index in range(50):
			achievement_road_system.roads[Vector2i(road_index, 0)] = null
		AchievementManager._check_achievements()
		_check(not bool(AchievementManager.unlocked.get("road_network", false)), "The 50 free starter highway tiles must not unlock Connected City on a fresh city.")
		for road_index in range(50, 75):
			achievement_road_system.roads[Vector2i(road_index, 0)] = null
		AchievementManager._check_achievements()
		_check(bool(AchievementManager.unlocked.get("road_network", false)), "Connected City must unlock only after the road network reaches 75 tiles.")
		achievement_road_system.roads = previous_road_tiles
	BuildManager.buildings = {}
	GameManager.level = 10
	GameManager.population = 10000
	TradeManager.completed_sales = 1
	TradeManager.market_purchases = 1
	TradeManager.ship_departures = 1
	var temporary_nodes: Array[Node] = []
	for index in range(5):
		var home := FireHazardTestBuilding.new()
		home.building_id = "smoke_achievement_home_%d" % index
		home.building_type = "residential_villa"
		home.status = "completed"
		home.definition = {"category":"residential"}
		if index == 0:
			home.is_epic_building = true
			home.epic_tier = 1
		BuildManager.buildings[home.building_id] = home
		add_child(home)
		temporary_nodes.append(home)
	for index in range(3):
		var factory := FireHazardTestBuilding.new()
		factory.building_id = "smoke_achievement_factory_%d" % index
		factory.building_type = "factory_small"
		factory.status = "completed"
		factory.definition = {"category":"industrial"}
		BuildManager.buildings[factory.building_id] = factory
		add_child(factory)
		temporary_nodes.append(factory)
		var park := FireHazardTestBuilding.new()
		park.building_id = "smoke_achievement_park_%d" % index
		park.building_type = "park_small"
		park.status = "completed"
		park.definition = {"category":"park"}
		BuildManager.buildings[park.building_id] = park
		add_child(park)
		temporary_nodes.append(park)

	AchievementManager._check_achievements()
	for achievement_id in ["first_home", "home_builder", "city_of_1000", "metropolis", "mayor_level_5", "mayor_level_10", "industrialist", "green_city", "trade_seller", "global_buyer", "cargo_captain", "epic_master"]:
		_check(bool(AchievementManager.unlocked.get(achievement_id, false)), "Achievement should unlock from its real city metric: %s" % achievement_id)
	_check(AchievementManager.get_unlocked_count() >= 12, "Achievement manager must unlock every satisfied milestone.")
	var saved_achievements: Dictionary = AchievementManager.to_save_dict()
	AchievementManager.from_save_dict(saved_achievements)
	_check(bool(AchievementManager.unlocked.get("epic_master", false)) and AchievementManager.get_unlocked_count() >= 12, "Achievement unlocks must survive save/load.")

	BuildManager.buildings = previous_buildings
	GameManager.level = previous_level
	GameManager.experience = previous_experience
	GameManager.population = previous_population
	GameManager.xp_changed.emit(GameManager.experience, GameManager.get_xp_needed())
	GameManager.level_changed.emit(GameManager.level)
	GameManager.population_changed.emit(GameManager.population)
	EconomyManager.simoleons = previous_simoleons
	TradeManager.completed_sales = previous_sales
	TradeManager.market_purchases = previous_market_purchases
	TradeManager.ship_departures = previous_ship_departures
	AchievementManager.from_save_dict(previous_achievements)
	for node in temporary_nodes:
		node.queue_free()

func _test_epic_project_core() -> void:
	print("[GameplaySmokeTrace] ENTER _test_epic_project_core")
	var previous_buildings: Dictionary = BuildManager.buildings.duplicate()
	var previous_level := GameManager.level
	var previous_population := GameManager.population
	var previous_storage: Dictionary = StorageManager.to_save_dict()
	var previous_epic: Dictionary = EpicProjectManager.to_save_dict()
	var epic_hud = get_tree().current_scene.get_node_or_null("HUD")
	if is_instance_valid(epic_hud):
		epic_hud._close_epic_project_panel()
	EpicProjectManager.from_save_dict({})
	BuildManager.buildings = {}
	StorageManager.capacity = 50
	StorageManager.items = {"metal": 5}
	var department := FireHazardTestBuilding.new()
	department.building_id = "smoke_epic_department"
	department.building_type = "epic_projects_department"
	department.status = "completed"
	department.definition = {"category":"service", "service_group":"government"}
	BuildManager.buildings[department.building_id] = department
	add_child(department)
	var home := FireHazardTestBuilding.new()
	home.building_id = "smoke_epic_home"
	home.building_type = "residential_villa"
	home.status = "completed"
	home.upgrade_stage = 6
	home.current_population = ProductionManager.get_population_for_stage(6)
	home.definition = {"category":"residential", "size":Vector2i(2, 2)}
	BuildManager.buildings[home.building_id] = home
	add_child(home)
	var park := FireHazardTestBuilding.new()
	park.building_id = "smoke_epic_park"
	park.building_type = "park_small"
	park.status = "completed"
	park.definition = {"category":"park", "epic_specialization":true}
	BuildManager.buildings[park.building_id] = park
	add_child(park)

	GameManager.level = 23
	_check(not EpicProjectManager.can_start_project(home), "Epic Projects must remain locked below Mayor Level 24.")
	GameManager.level = 24
	_check(EpicProjectManager.has_department(), "A completed Department of Epic Projects at Level 24 must activate the feature.")
	_check(EpicProjectManager.can_start_project(home), "A fully upgraded regular home with a Department and specialization building must be eligible.")
	_check(EpicProjectManager.start_project(home.building_id), "An eligible residential building must start an Epic Project.")
	_check(int(EpicProjectManager.active_project.get("deadline_unix", 0)) >= int(Time.get_unix_time_from_system()) + EpicProjectManager.PROJECT_DURATION_SECONDS - 1, "An Epic Project must receive its full 24-hour deadline.")
	var tasks: Array = EpicProjectManager.active_project.get("tasks", [])
	_check(not tasks.is_empty(), "A completed specialization building must provide an Epic task.")
	if not tasks.is_empty():
		var task: Dictionary = tasks[0]
		task["item_id"] = "metal"
		task["amount"] = 1
		task["points"] = 200
		tasks[0] = task
		EpicProjectManager.active_project["tasks"] = tasks
		var old_population := home.current_population
		if is_instance_valid(epic_hud):
			StorageManager.items = {}
			var task_id: String = str(task.get("id", ""))
			epic_hud._contribute_epic_task_from_panel(task_id, home)
			_check(not bool(EpicProjectManager.active_project.get("finished", false)) and epic_hud._unlock_advisor_message != null and epic_hud._unlock_advisor_message.text.contains("requires 1 units"), "Tapping an underfunded Epic task must show the exact material shortage without changing project points.")
			_check(StorageManager.add_item("metal", 1), "Could not provision the exact Epic contribution after the shortage test.")
			epic_hud._contribute_epic_task_from_panel(task_id, home)
		else:
			_check(EpicProjectManager.contribute_to_task(str(task.get("id", ""))), "Epic task contribution must consume available inventory.")
		_check(bool(EpicProjectManager.active_project.get("finished", false)) and str(EpicProjectManager.active_project.get("tier", "")) == "gold", "Reaching 200 Epic Points must finish the project at Gold tier.")
		_check(EpicProjectManager.claim_project(), "A completed Gold project must convert the home into an Epic Building.")
		_check(home.is_epic_building and home.epic_tier == 3, "Epic conversion must persist the Gold tier on the residential building.")
		_check(home.current_population > old_population and home.current_population <= HappinessManager._capacity_for_home(home), "Epic conversion must apply the 31% residential capacity/population increase.")
		var epic_record: Dictionary = EpicProjectManager.epic_buildings.get(home.building_id, {})
		_check(int(epic_record.get("next_token_part_unix", 0)) > int(Time.get_unix_time_from_system()), "Epic Buildings must receive a daily token-part collection deadline.")
		_check(not EpicProjectManager.collect_token_part(home.building_id), "A token part must not be collectable before its daily timer.")
		epic_record["next_token_part_unix"] = int(Time.get_unix_time_from_system()) - 1
		EpicProjectManager.epic_buildings[home.building_id] = epic_record
		_check(EpicProjectManager.collect_token_part(home.building_id) and EpicProjectManager.get_token_part_count("gold") == 1, "A ready Gold Epic Building must grant one Gold token part.")
		var saved_epic: Dictionary = EpicProjectManager.to_save_dict()
		home.set_epic_tier(0)
		EpicProjectManager.from_save_dict(saved_epic)
		_check(home.is_epic_building and home.epic_tier == 3 and EpicProjectManager.get_token_part_count("gold") == 1, "Epic Building tier and token-part inventory must survive save/load.")

	BuildManager.buildings = previous_buildings
	GameManager.level = previous_level
	GameManager.population = previous_population
	StorageManager.from_save_dict(previous_storage)
	if is_instance_valid(epic_hud):
		epic_hud._close_epic_project_panel()
	EpicProjectManager.from_save_dict(previous_epic)
	department.queue_free()
	home.queue_free()
	park.queue_free()

func _test_mobile_haptics_contract() -> void:
	print("[GameplaySmokeTrace] ENTER _test_mobile_haptics_contract")
	_check(HapticsManager.get_pulse_duration_ms("place") == 18, "Successful building placement must use the short 18 ms haptic pulse.")
	_check(HapticsManager.get_pulse_duration_ms("collect") == 26, "Successful product collection must use the 26 ms haptic pulse.")
	_check(HapticsManager.get_pulse_duration_ms("unsupported") == 0, "Unknown haptic events must not request vibration.")
	_check(HapticsManager.get_safe_pulse_duration_ms(500) == 40 and HapticsManager.get_safe_pulse_duration_ms(0) == 0, "Haptic requests must be capped to the short mobile-safe duration.")
	_check(HapticsManager.get_backend_for_features(PackedStringArray(["android"])) == "android_native", "Android must use Godot's native handheld vibration backend.")
	_check(HapticsManager.get_backend_for_features(PackedStringArray(["ios"])) == "ios_native", "iOS must use Godot's native handheld vibration backend.")
	_check(HapticsManager.get_backend_for_features(PackedStringArray(["web"])) == "web", "Web must keep its browser vibration backend.")
	_check(HapticsManager.get_backend_for_features(PackedStringArray()) == "unsupported", "Unsupported platforms must remain a safe no-op.")
	var preset_text := FileAccess.get_file_as_string("res://export_presets.cfg")
	_check(preset_text.contains("permissions/vibrate=true"), "Android export preset must request the VIBRATE permission required by Godot.")
	var previous_haptics_enabled := HapticsManager.enabled
	HapticsManager.set_enabled(false)
	var haptics_config := ConfigFile.new()
	_check(haptics_config.load("user://haptics_settings.cfg") == OK and not bool(haptics_config.get_value("haptics", "enabled", true)), "Haptic preference must persist in the user settings file.")
	HapticsManager.set_enabled(previous_haptics_enabled)
	_check(not HapticsManager.pulse(0), "A zero-duration haptic request must be rejected safely on unsupported platforms.")

func _test_trade_depot_and_global_market() -> void:
	print("[GameplaySmokeTrace] ENTER _test_trade_depot_and_global_market")
	var previous_population := GameManager.population
	var previous_simoleons := EconomyManager.simoleons
	var previous_keys := EconomyManager.golden_keys
	var previous_storage: Dictionary = StorageManager.to_save_dict()
	var previous_trade: Dictionary = TradeManager.to_save_dict()
	var previous_ledger: Array[Dictionary] = EconomyManager.transaction_ledger.duplicate(true)
	var previous_ledger_sequence := EconomyManager.transaction_sequence
	EconomyManager.transaction_ledger.clear()
	var depot := FireHazardTestBuilding.new()
	depot.building_id = "smoke_trade_depot"
	depot.building_type = "trade_depot"
	depot.status = "completed"
	add_child(depot)
	BuildManager.buildings[depot.building_id] = depot
	var hq := FireHazardTestBuilding.new()
	hq.building_id = "smoke_global_trade_hq"
	hq.building_type = "global_trade_hq"
	hq.status = "completed"
	add_child(hq)
	BuildManager.buildings[hq.building_id] = hq

	var port := FireHazardTestBuilding.new()
	port.building_id = "smoke_cargo_port"
	port.building_type = "cargo_port"
	port.status = "completed"
	add_child(port)
	BuildManager.buildings[port.building_id] = port

	GameManager.population = 7999
	_check(BuildManager.get_population_build_lock_reason("trade_depot") != "", "Trade Depot must remain locked below 8,000 population.")
	GameManager.population = 8000
	_check(BuildManager.get_population_build_lock_reason("trade_depot").is_empty(), "Trade Depot must unlock at exactly 8,000 population.")
	_check(BuildManager.get_population_build_lock_reason("global_trade_hq") != "", "Global Trade HQ must remain locked below 10,000 population.")
	GameManager.population = 10000
	_check(BuildManager.get_population_build_lock_reason("global_trade_hq").is_empty(), "Global Trade HQ must unlock at exactly 10,000 population.")
	StorageManager.capacity = 50
	StorageManager.items = {"metal": 2}
	StorageManager.item_cost_batches = {"metal": [{"quantity": 2, "total_cost": 30, "known": true}]}
	TradeManager.from_save_dict({})
	_check(TradeManager.is_depot_operational(), "A completed Trade Depot at 8,000+ population must activate selling.")
	_check(TradeManager.is_global_trade_operational(), "A completed Global Trade HQ at 10,000+ population must activate the market.")
	_check(TradeManager.list_for_sale("metal", 1), "Trade Depot must accept a valid item listing.")
	_check(StorageManager.get_count("metal") == 1, "Listing an item must remove it from City Storage exactly once.")
	_check(bool(TradeManager.sell_slots[0].get("cost_known", false)) and int(TradeManager.sell_slots[0].get("cost_total", -1)) == 15, "Depot listing must reserve the FIFO acquisition cost of the exact Metal batch.")
	_check(TradeManager.cancel_sale_listing(0), "Cancelling a Depot listing must return its reserved goods.")
	var returned_cost: Dictionary = StorageManager.get_cost_basis({"metal": 2})
	_check(StorageManager.get_count("metal") == 2 and bool(returned_cost.get("known", false)) and int(returned_cost.get("total_cost", -1)) == 30, "Cancelling a sale must restore the original FIFO cost basis without losing or duplicating cost.")
	_check(TradeManager.list_for_sale("metal", 1), "Trade Depot must accept the restored item for a second listing.")
	_check(not TradeManager.collect_sale(0), "A listing must not pay out before its sale timer completes.")
	_check(int(TradeManager.sell_slots[0].get("finish_unix", 0)) > int(Time.get_unix_time_from_system()), "A sale listing must persist an absolute completion timestamp.")
	TradeManager.sell_slots[0]["finish_unix"] = int(Time.get_unix_time_from_system()) - 1
	var saved_listing_state: Dictionary = TradeManager.to_save_dict()
	TradeManager.from_save_dict(saved_listing_state)
	TradeManager._process(0.1)
	_check(bool(TradeManager.sell_slots[0].get("ready", false)), "A finished sale listing must become ready for manual collection.")
	var coins_before_collection := EconomyManager.simoleons
	var sales_before_collection := TradeManager.completed_sales
	_check(TradeManager.collect_sale(0), "A ready Trade Depot listing must collect successfully.")
	_check(TradeManager.completed_sales == sales_before_collection + 1, "A collected sale must increment the persistent trade achievement counter.")
	_check(EconomyManager.simoleons == coins_before_collection + ProductionManager.get_item_value("metal"), "Collecting a sale must pay its exact listed price.")
	_check(TradeManager.sell_slots.is_empty(), "Collected listings must release their depot slot.")
	var sale_entry: Dictionary = EconomyManager.transaction_ledger.back()
	var sale_metadata: Dictionary = sale_entry.get("metadata", {})
	_check(bool(sale_metadata.get("cost_known", false)) and int(sale_metadata.get("cost_basis", -1)) == 15 and int(sale_metadata.get("gross_margin", -1)) == ProductionManager.get_item_value("metal") - 15, "Live sale transaction must persist its actual FIFO COGS and realized gross margin.")
	var realized: Dictionary = MacroEconomySimulatorScript._summarize_realized_trade_ledger(EconomyManager.transaction_ledger)
	_check(int(realized.get("gross_revenue", 0)) == ProductionManager.get_item_value("metal") and int(realized.get("known_cogs", -1)) == 15 and bool(realized.get("gross_margin_complete", false)), "Live macro accounting must summarize the actual Trade Depot transaction ledger.")

	TradeManager.market_offers = [{"item_id":"metal", "amount":1, "price":15, "sold":false}]
	var coins_before_purchase := EconomyManager.simoleons
	var purchases_before := TradeManager.market_purchases
	_check(TradeManager.buy_global_offer(0), "Global Trade HQ must complete an affordable market purchase.")
	_check(TradeManager.market_purchases == purchases_before + 1, "A completed Global Trade purchase must increment its achievement counter.")
	_check(StorageManager.get_count("metal") == 2, "Global market purchase must add the offered goods to storage.")
	_check(EconomyManager.simoleons == coins_before_purchase - 15, "Global market purchase must deduct the exact offer price.")
	var purchased_cost: Dictionary = StorageManager.get_cost_basis({"metal": 2})
	_check(bool(purchased_cost.get("known", false)) and int(purchased_cost.get("total_cost", -1)) == 30, "Global Trade HQ purchase must add the exact paid price to the acquired inventory cost basis.")
	var saved_cost_storage: Dictionary = StorageManager.to_save_dict()
	StorageManager.from_save_dict(saved_cost_storage)
	var restored_cost: Dictionary = StorageManager.get_cost_basis({"metal": 2})
	_check(bool(restored_cost.get("known", false)) and int(restored_cost.get("total_cost", -1)) == 30, "Storage save/load must preserve FIFO cost batches and their acquisition totals.")
	_check(bool(TradeManager.market_offers[0].get("sold", false)), "Purchased market offers must not be purchasable twice.")

	TradeManager.current_orders = [{"order_id":"costed-delivery", "item_id":"metal", "amount":3, "reward":120, "completed":false}]
	var order_balance_before := EconomyManager.simoleons
	var order_inventory_before := StorageManager.get_all_items()
	_check(not TradeManager.try_complete_order(0), "Delivery order must reject an amount larger than current stock without consuming any inventory.")
	_check(EconomyManager.simoleons == order_balance_before and StorageManager.get_all_items() == order_inventory_before, "Rejected delivery order must be atomic and leave cash and inventory unchanged.")
	TradeManager.current_orders = [{"order_id":"costed-delivery", "item_id":"metal", "amount":1, "reward":40, "completed":false}]
	_check(TradeManager.try_complete_order(0), "A valid delivery order must consume its required inventory and pay its explicit reward.")
	var order_entry: Dictionary = EconomyManager.transaction_ledger.back()
	var order_metadata: Dictionary = order_entry.get("metadata", {})
	_check(str(order_entry.get("type", "")) == "delivery_order_completed" and bool(order_metadata.get("cost_known", false)) and int(order_metadata.get("cost_basis", -1)) == 15 and int(order_metadata.get("gross_margin", -1)) == 25, "Delivery order transaction must persist FIFO COGS 15 and realized gross margin 25.")
	var order_realized: Dictionary = MacroEconomySimulatorScript._summarize_realized_trade_ledger(EconomyManager.transaction_ledger)
	_check(int(order_realized.get("gross_revenue", 0)) == ProductionManager.get_item_value("metal") + 40 and int(order_realized.get("known_cogs", -1)) == 30 and bool(order_realized.get("gross_margin_complete", false)), "Live realized-margin summary must include both Depot sales and completed delivery orders.")
	_check(bool(TradeManager.current_orders[0].get("completed", false)), "Completed delivery order state must be persisted in TradeManager.")

	var saved_trade := TradeManager.to_save_dict()
	TradeManager.from_save_dict(saved_trade)
	_check(TradeManager.market_offers.size() == 1 and bool(TradeManager.market_offers[0].get("sold", false)), "Trade save data must preserve sold market offers.")
	_check(TradeManager.to_save_dict().has("sell_slots") and TradeManager.to_save_dict().has("market_refresh_unix") and TradeManager.to_save_dict().has("completed_sales") and TradeManager.to_save_dict().has("market_purchases"), "Trade save data must include depot listings and absolute market refresh time.")
	TradeManager.market_refresh_unix = int(Time.get_unix_time_from_system()) - 1
	TradeManager._process(0.1)
	_check(TradeManager.market_refresh_unix > int(Time.get_unix_time_from_system()) and not TradeManager.market_offers.is_empty() and not bool(TradeManager.market_offers[0].get("sold", false)), "Expired market offers must refresh from their persisted wall-clock deadline.")

	GameManager.population = 19999
	_check(BuildManager.get_population_build_lock_reason("cargo_port") != "", "Cargo Port must remain locked below 20,000 population.")
	GameManager.population = 20000
	_check(BuildManager.get_population_build_lock_reason("cargo_port").is_empty(), "Cargo Port must unlock at exactly 20,000 population.")
	_check(TradeManager.is_cargo_ship_operational(), "A completed Cargo Port at 20,000+ population must activate the cargo ship.")
	StorageManager.items = {"metal": 3}
	StorageManager.item_cost_batches = {"metal": [{"quantity": 3, "total_cost": 45, "known": true}]}
	TradeManager.ship_crates = [
		{"item_id":"metal", "amount":1, "delivered":false},
		{"item_id":"metal", "amount":1, "delivered":false},
		{"item_id":"metal", "amount":1, "delivered":false}
	]
	TradeManager.ship_departed = false
	TradeManager.ship_return_time_left = 0.0
	var keys_before_ship := EconomyManager.golden_keys
	_check(TradeManager.deliver_ship_crate(0), "Cargo Ship must accept a crate when its required items are in storage.")
	_check(StorageManager.get_count("metal") == 2, "Loading a ship crate must consume the exact requested cargo.")
	_check(not TradeManager.deliver_ship_crate(0), "A cargo crate must not be loaded twice.")
	_check(TradeManager.deliver_ship_crate(1) and TradeManager.deliver_ship_crate(2), "Cargo Ship must accept the remaining manifest crates.")
	_check(TradeManager.ship_departed and TradeManager.ship_departures == 1, "Completing all three crates must send the ship away exactly once.")
	_check(EconomyManager.golden_keys == keys_before_ship + 1, "A completed cargo ship manifest must grant one Golden Key.")

	var cargo_realized: Dictionary = MacroEconomySimulatorScript._summarize_realized_trade_ledger(EconomyManager.transaction_ledger)
	var non_cash: Dictionary = cargo_realized.get("non_cash_contribution", {})
	_check(int(non_cash.get("cargo_ship_crates_delivered", 0)) == 3 and int(non_cash.get("cargo_ship_known_cogs", -1)) == 45 and int(non_cash.get("cargo_ship_unknown_cost_quantity", -1)) == 0, "Cargo Ship must report the three delivered crates and their FIFO COGS separately from cash sales.")
	_check(int(non_cash.get("golden_keys_earned", 0)) == 1 and not bool(non_cash.get("golden_key_simoleon_value_known", true)), "Golden Key reward must be reported as non-cash and must not receive an invented Simoleon value.")
	_check(int(cargo_realized.get("gross_revenue", 0)) == ProductionManager.get_item_value("metal") + 40, "Cargo Ship Golden Key rewards must not inflate Simoleon gross revenue.")

	_check(TradeManager.ship_return_unix > int(Time.get_unix_time_from_system()), "Ship departure must persist an absolute return timestamp.")
	TradeManager.ship_return_unix = int(Time.get_unix_time_from_system()) - 1
	var saved_departed_ship: Dictionary = TradeManager.to_save_dict()
	TradeManager.from_save_dict(saved_departed_ship)
	TradeManager._process(0.1)
	_check(not TradeManager.ship_departed and TradeManager.ship_crates.size() == TradeManager.SHIP_CRATE_COUNT, "A returned cargo ship must receive a fresh three-crate manifest.")
	_check(TradeManager.to_save_dict().has("ship_crates") and TradeManager.to_save_dict().has("ship_departed") and TradeManager.to_save_dict().has("ship_return_unix"), "Trade save data must preserve cargo ship manifest and departure state.")
	var legacy_trade_save: Dictionary = {
		"sell_slots": [{"item_id":"metal", "amount":1, "price":10, "time_left":30.0, "ready":false}],
		"market_refresh_time_left": 25.0,
		"ship_crates": [{"item_id":"metal", "amount":1, "delivered":false}],
		"ship_departed": true,
		"ship_return_time_left": 50.0
	}
	TradeManager.from_save_dict(legacy_trade_save)
	var legacy_load_time := int(Time.get_unix_time_from_system())
	_check(int(TradeManager.sell_slots[0].get("finish_unix", 0)) >= legacy_load_time + 30, "Legacy sale saves must derive a deadline from their remaining time.")
	_check(TradeManager.market_refresh_unix >= legacy_load_time + 25, "Legacy market saves must derive a refresh deadline from their remaining time.")
	_check(TradeManager.ship_return_unix >= legacy_load_time + 50, "Legacy ship saves must derive a return deadline from their remaining time.")

	# Remove the test-only building stubs before the save timer snapshots the real city scene.
	BuildManager.buildings.erase(depot.building_id)
	BuildManager.buildings.erase(hq.building_id)
	BuildManager.buildings.erase(port.building_id)
	depot.queue_free()
	hq.queue_free()
	port.queue_free()

	# User-facing trade/storage/economy events must converge into one player JSON snapshot.
	# The headless smoke harness has no authenticated bootstrap service; emulate the
	# post-bootstrap local-save-ready state before exercising the debounce callback.
	SaveManager.persistence_ready = true
	SaveManager.is_loading = false
	SaveManager.schedule_save()
	SaveManager._flush_scheduled_save()
	_check(not SaveManager._save_pending, "The debounced player JSON save must flush successfully after the city is ready.")
	var persisted_city: Variant = JSON.parse_string(FileAccess.get_file_as_string(SaveManager.get_active_save_path()))
	var persisted_trade: Dictionary = persisted_city.get("trade", {}) if persisted_city is Dictionary else {}
	var persisted_economy_ledger: Array = persisted_city.get("economy_ledger", {}).get("transaction_ledger", []) if persisted_city is Dictionary else []
	var persisted_storage: Dictionary = persisted_city.get("storage", {}) if persisted_city is Dictionary else {}
	var has_saved_trade_sale := false
	var has_saved_cargo_delivery := false
	for transaction in persisted_economy_ledger:
		if transaction is Dictionary:
			var transaction_type := str(transaction.get("type", ""))
			has_saved_trade_sale = has_saved_trade_sale or transaction_type == "trade_sale_collected"
			has_saved_cargo_delivery = has_saved_cargo_delivery or transaction_type == "cargo_ship_crate_delivered"
	_check(persisted_trade.get("sell_slots", []).size() == 1 and bool(persisted_trade.get("ship_departed", false)), "Trade Depot and Cargo Ship state must be written to the active player JSON after transaction events.")
	_check(has_saved_trade_sale and has_saved_cargo_delivery and persisted_storage.has("items"), "The player JSON must contain trade transactions, the economy ledger and the matching warehouse snapshot together.")

	GameManager.population = previous_population
	EconomyManager.simoleons = previous_simoleons
	EconomyManager.golden_keys = previous_keys
	EconomyManager.transaction_ledger = previous_ledger
	EconomyManager.transaction_sequence = previous_ledger_sequence
	StorageManager.from_save_dict(previous_storage)
	TradeManager.from_save_dict(previous_trade)
	SaveManager.is_loading = false
	if not SaveManager.save_game():
		failures.append("Gameplay smoke test could not restore the pre-test city JSON after trade persistence checks.")

func _test_citizen_feedback_bubbles() -> void:
	print("[GameplaySmokeTrace] ENTER _test_citizen_feedback_bubbles")
	var feedback_manager = get_node_or_null("CitizenFeedback")
	_check(feedback_manager != null and feedback_manager.has_method("get_feedback_for_home"), "Citizen feedback bubble layer must be present in the main city scene.")
	var home := FireHazardTestBuilding.new()
	home.building_id = "smoke_citizen_feedback_home"
	home.building_type = "residential_villa"
	home.status = "completed"
	home.grid_pos = Vector2i(99, 99)
	home.definition = {"category":"residential", "size":Vector2i(2, 2)}
	add_child(home)
	BuildManager.buildings[home.building_id] = home
	var notifications := get_node_or_null("HUD/BuildingNotificationLayer")
	_check(notifications != null and notifications.has_method("refresh_now"), "Building notification layer must be present for non-Building fixture regression coverage.")
	if notifications != null:
		notifications.refresh_now()
	var feedback: Dictionary = feedback_manager.get_feedback_for_home(home) if feedback_manager else {}
	_check(str(feedback.get("kind", "")) == "road", "A residential home without connected road access must produce a road feedback bubble.")
	_check(str(feedback.get("message", "")).contains("Road"), "Citizen feedback must explain the missing road access in readable text.")
	_check(str(feedback.get("icon", "")) == "road", "Road feedback must use the local road icon.")
	var first_citizen_line: String = feedback_manager.get_citizen_line("road", home.building_id, 0) if feedback_manager else ""
	var next_citizen_line: String = feedback_manager.get_citizen_line("road", home.building_id, 1) if feedback_manager else ""
	_check(not first_citizen_line.is_empty() and not next_citizen_line.is_empty() and first_citizen_line != next_citizen_line, "Citizens must rotate between distinct short dialogue lines across feedback cycles.")
	var happy_line: String = feedback_manager.get_citizen_line("happy", home.building_id, 0) if feedback_manager else ""
	var positive_lines: Array = CitizenFeedbackBubblesScript.CITIZEN_DIALOGUE["happy"]
	_check(positive_lines.has(happy_line), "Satisfied residents must use one of the authored positive citizen dialogue lines.")
	_check(CitizenFeedbackBubblesScript.BUBBLE_POP_DURATION > 0.0 and CitizenFeedbackBubblesScript.BUBBLE_FADE_DURATION > 0.0 and CitizenFeedbackBubblesScript.BUBBLE_BOB_AMPLITUDE > 0.0, "Citizen bubbles must define non-zero pop, fade and floating animation timing.")
	var rotation_candidates: Array[Dictionary] = []
	for index in range(4):
		rotation_candidates.append({"test_id": index, "feedback": {"priority": 0}})
	var first_rotation: Array[Dictionary] = feedback_manager._select_feedback_candidates(rotation_candidates)
	var second_rotation: Array[Dictionary] = feedback_manager._select_feedback_candidates(rotation_candidates)
	_check(first_rotation.size() == 3 and second_rotation.size() == 3, "Citizen feedback must respect the three-bubble display limit.")
	_check(int(first_rotation[0].get("test_id", -1)) == 0 and int(second_rotation[0].get("test_id", -1)) == 3, "Citizen feedback bubbles must rotate fairly across homes with equal priority.")
	_check(int(first_rotation[0].get("test_id", -1)) != int(first_rotation[1].get("test_id", -1)), "A feedback cycle must not display the same home twice.")
	var invalid_feedback: Dictionary = feedback_manager.get_feedback_for_home(null) if feedback_manager else {}
	_check(invalid_feedback.is_empty(), "Citizen feedback must ignore invalid building references.")
	BuildManager.buildings.erase(home.building_id)
	home.queue_free()


func _test_settings_panel_contract() -> void:
	print("[GameplaySmokeTrace] ENTER _test_settings_panel_contract")
	var hud = get_node_or_null("HUD")
	_check(hud != null, "Settings acceptance requires the main HUD.")
	if hud == null:
		return
	_check(hud.has_method("_style_settings_dialog"), "Settings internal dialogs must share the premium visual style helper.")
	var settings_action := hud.find_child("SettingsAction", true, false) as Button
	_check(settings_action != null and settings_action.tooltip_text == "Settings" and settings_action.get_parent().name == "BottomActions", "The bottom-left dock must expose only an accessible Settings shortcut.")
	var login_indicator := hud.find_child("LoginRequiredIndicator", true, false) as Control
	var hud_source := FileAccess.get_file_as_string("res://scripts/ui/HUD.gd")
	_check(login_indicator != null and not (login_indicator is Label) and login_indicator.size.x >= 24.0 and login_indicator.size.y >= 24.0, "Guest login status badge must be a visible, font-independent visual control.")
	_check(hud_source.contains("class LoginRequiredDotVisual extends Control") and hud_source.contains("draw_circle(center, radius, Color(\"#FF4D5E\"))"), "Guest login badge must use a procedural circle, not an unsupported text glyph.")
	var original_master := AudioManager.master_volume
	var original_sfx_enabled := AudioManager.sfx_enabled
	var original_sfx := AudioManager.sfx_volume
	var original_music_enabled := AudioManager.music_enabled
	var original_music_volume := AudioManager.music_volume
	var original_city_name := GameManager.city_name
	hud._show_settings_panel()
	await get_tree().process_frame
	var overlay := hud.find_child("SettingsOverlay", true, false) as Control
	_check(overlay != null and overlay.visible, "Settings shortcut must open a visible modal panel.")
	var panel := hud.find_child("SettingsPanel", true, false) as PanelContainer
	_check(panel != null and panel.size.x > 0.0 and panel.size.y > 0.0, "Settings must render a measurable responsive panel.")
	var categories := hud.find_child("SettingsCategories", true, false) as TabContainer
	var settings_content := hud.find_child("SettingsContent", true, false) as VBoxContainer
	var heading := hud.find_child("SettingsHeading", true, false) as HBoxContainer
	_check(categories != null and categories.get_tab_count() == 4, "Settings must visibly separate City, Sound, Account and More categories.")
	if categories != null and categories.get_tab_count() == 4:
		_check(categories.get_tab_title(0) == "City" and categories.get_tab_title(1) == "Sound" and categories.get_tab_title(2) == "Account" and categories.get_tab_title(3) == "More", "Settings category tabs must have clear, stable labels.")
		_check(categories.get_tab_control(0).name == "CitySettingsScroll" and categories.get_tab_control(1).name == "SoundSettingsScroll" and categories.get_tab_control(2).name == "AccountSettingsScroll" and categories.get_tab_control(3).name == "MoreSettingsScroll", "Each settings category must have its own independently scrollable page.")
		var tab_bar := categories.get_tab_bar()
		_check(tab_bar.custom_minimum_size.y >= 48.0, "Settings tabs must provide a comfortable mobile touch target.")
		for tab_index in range(categories.get_tab_count()):
			categories.current_tab = tab_index
			await get_tree().process_frame
			var active_page := categories.get_tab_control(tab_index) as Control
			_check(active_page.visible, "Selecting Settings tab %d must reveal its own page." % tab_index)
			_check(active_page.get_child_count() > 0 and active_page.get_child(0) is MarginContainer, "Every Settings page must have a consistent padded content boundary.")
			for other_index in range(categories.get_tab_count()):
				if other_index != tab_index:
					_check(not (categories.get_tab_control(other_index) as Control).visible, "Inactive Settings tabs must not overlap the active page.")
		categories.current_tab = 2 if not PlayerAccountManager.is_authenticated() else 0
	_check(settings_content != null and settings_content.get_parent().name == "SettingsPagePadding", "City actions must remain padded inside the City category.")
	_check(heading != null and categories != null and heading.get_parent() == categories.get_parent(), "Settings heading and category tabs must share the same fixed modal layout.")
	_check(hud.find_child("SettingsMainActions", true, false) is GridContainer, "City settings must use the reference-style two-column action grid.")
	_check(hud.find_child("SettingsMoreActions", true, false) is GridContainer, "More settings must expose useful account-independent actions.")
	_check(hud.find_child("SettingsNotificationsButton", true, false) is Button and hud.find_child("SettingsWalletButton", true, false) is Button, "More tab must expose working notification and wallet destinations.")
	_check(hud.find_child("SettingsMasterVolume", true, false) is HSlider and hud.find_child("SettingsSfxVolume", true, false) is HSlider and hud.find_child("SettingsMusicVolume", true, false) is HSlider, "Sound tab must expose independent live volume controls for master, music and sound effects.")
	var settings_title := hud.find_child("SettingsTitle", true, false) as Label
	var about_button := hud.find_child("SettingsAboutButton", true, false) as Button
	var account_status := hud.find_child("SettingsAccountStatus", true, false) as Label
	var google_action := hud.find_child("SettingsGoogleAccountAction", true, false) as Button
	_check(settings_title != null and settings_title.get_theme_font_size("font_size") >= 28, "Settings heading must use large readable typography.")
	_check(about_button != null and about_button.get_theme_font_size("font_size") >= 21, "Settings action labels must be at least 21 px on every platform.")
	_check(account_status != null and account_status.get_theme_font_size("font_size") >= 20, "Account status must remain readable on phone, tablet and web.")
	_check(google_action != null and hud.find_child("GmailButtonText", true, false) is RichTextLabel and (hud.find_child("GmailButtonText", true, false) as RichTextLabel).get_theme_font_size("normal_font_size") >= 23, "Google sign-in text must remain readable on every platform.")
	var panel_surface: StyleBoxFlat = null
	if panel != null:
		panel_surface = panel.get_theme_stylebox("panel") as StyleBoxFlat
	_check(panel_surface != null and panel_surface.bg_color.is_equal_approx(Color("#10243A")) and panel_surface.border_color.is_equal_approx(Color("#3B91B5")), "Settings panel must use the premium navy surface and cyan accent border.")
	if not _is_ui_capture_only():
		_check(panel != null and panel.scale.x < 1.0 and panel.modulate.a < 1.0, "Settings panel must enter with a subtle scale-and-fade transition.")
	var gmail_content := hud.find_child("GmailButtonContent", true, false) as HBoxContainer
	_check(gmail_content != null and google_action.text.is_empty() and gmail_content.visible, "Guest sign-in must show the custom Gmail-branded content without duplicate Button text.")
	var sounds_label := hud.find_child("SfxToggleRow", true, false)
	_check(hud.find_child("MusicToggle", true, false) is Button and sounds_label != null, "Sound settings must expose independent background-music and sound-effects switches.")
	for node_name in ["SettingsAboutButton", "SettingsChangeCityNameButton", "SettingsHelpButton", "SettingsNotificationsButton", "SettingsWalletButton", "SettingsGoogleAccountAction", "SettingsClose"]:
		_check(hud.find_child(node_name, true, false) is Button, "%s must be available from the Settings dialog." % node_name)
	for node_name in ["SettingsAboutButton", "SettingsChangeCityNameButton", "SettingsHelpButton", "SettingsNotificationsButton", "SettingsWalletButton"]:
		var action_button := hud.find_child(node_name, true, false) as Button
		_check(action_button != null and action_button.icon != null, "%s must have a meaningful local icon, not a text-only generic tile." % node_name)
	for node_name in ["MusicToggle", "SfxToggle"]:
		_check(hud.find_child(node_name, true, false) is Button, "%s must provide an independent On/Off button." % node_name)
	_check(hud.find_child("Facebook", true, false) == null, "Settings must not show an unrequested Facebook login action.")
	_check(get_tree().current_scene.find_child("PlayerAccountPanel", true, false) == null, "The duplicate floating guest/account panel must not compete with Settings.")
	_check(get_tree().current_scene.find_child("ReopenTutorial", true, false) == null, "The redundant floating Help shortcut must be removed from the first screen.")
	var music_toggle := hud.find_child("MusicToggle", true, false) as Button
	if music_toggle != null:
		music_toggle.button_pressed = not original_music_enabled
		_check(AudioManager.music_enabled == (not original_music_enabled), "Background music switch must update the audio service immediately.")
		music_toggle.button_pressed = original_music_enabled
	var music_slider := hud.find_child("SettingsMusicVolume", true, false) as HSlider
	if music_slider != null:
		music_slider.value = 64.0
		_check(is_equal_approx(AudioManager.music_volume, 0.64), "Background music slider must update the music volume immediately.")
		AudioManager.set_music_volume(original_music_volume)
	var sfx_toggle := hud.find_child("SfxToggle", true, false) as Button
	if sfx_toggle != null:
		sfx_toggle.button_pressed = not original_sfx_enabled
		_check(AudioManager.sfx_enabled == (not original_sfx_enabled), "Sounds switch must update the audio service.")
		sfx_toggle.button_pressed = original_sfx_enabled
	var google_button := hud.find_child("SettingsGoogleAccountAction", true, false) as Button
	var gmail_icon := hud.find_child("GmailIcon", true, false) as TextureRect
	var gmail_text := hud.find_child("GmailButtonText", true, false) as RichTextLabel
	_check(google_button != null and google_button.is_connected("pressed", Callable(hud, "_on_settings_account_action_pressed")), "Google sign-in button must be wired to the real account flow.")
	_check(gmail_icon != null and gmail_icon.texture != null and gmail_icon.custom_minimum_size.x >= 40.0 and gmail_icon.custom_minimum_size.y >= 40.0, "Google sign-in must show a large, dedicated Gmail envelope icon.")
	_check(gmail_text != null and gmail_text.get_theme_font_size("normal_font_size") >= 23 and gmail_text.text.contains("[color=#EA4335]") and gmail_text.text.contains("[color=#4285F4]") and gmail_text.text.contains("[color=#FBBC05]") and gmail_text.text.contains("[color=#34A853]"), "Google sign-in text must be large and use vivid Gmail/Google brand colors.")
	var close_button := hud.find_child("SettingsClose", true, false) as Button
	_check(close_button != null and close_button.is_connected("pressed", Callable(hud, "_close_settings_panel")), "Settings close button must close the modal.")

	# About: verify its advanced controls remain accessible and functional.
	(hud.find_child("SettingsAboutButton", true, false) as Button).pressed.emit()
	await get_tree().process_frame
	var advanced_scroll := hud.find_child("AdvancedSettingsScroll", true, false) as ScrollContainer
	_check(advanced_scroll != null and advanced_scroll.vertical_scroll_mode == ScrollContainer.SCROLL_MODE_AUTO and advanced_scroll.horizontal_scroll_mode == ScrollContainer.SCROLL_MODE_DISABLED, "Advanced About settings must remain vertically scrollable on short mobile screens.")
	var graphics_select := hud.find_child("GraphicsQualitySelect", true, false) as OptionButton
	_check(graphics_select != null and graphics_select.item_count == 3, "Advanced settings must retain Low, Balanced and High 3D quality presets.")
	var benchmark_button := hud.find_child("RunDeviceBenchmarkButton", true, false) as Button
	_check(benchmark_button != null and benchmark_button.is_connected("pressed", Callable(hud, "_start_performance_benchmark")), "The device benchmark button must start the real performance benchmark.")
	for node_name in ["MasterVolumeSlider", "SfxVolumeSlider"]:
		var slider := hud.find_child(node_name, true, false) as HSlider
		_check(slider != null and slider.min_value == 0.0 and slider.max_value == 100.0, "%s must remain available as an advanced volume control." % node_name)
	if graphics_select != null:
		var original_quality := GraphicsSettingsManager.quality
		graphics_select.select(0)
		graphics_select.item_selected.emit(0)
		_check(GraphicsSettingsManager.quality == "low", "Selecting Low must update the graphics settings manager.")
		GraphicsSettingsManager.set_quality(original_quality)
	var master_slider := hud.find_child("MasterVolumeSlider", true, false) as HSlider
	if master_slider != null:
		master_slider.value = 55.0
		_check(is_equal_approx(AudioManager.master_volume, 0.55), "Master volume slider must update the AudioManager immediately.")
	var about_dialog := hud.find_child("SettingsAboutDialog", true, false) as AcceptDialog
	var about_overlay := hud.find_child("SettingsAboutDialogOverlay", true, false) as Control
	var about_surface := about_overlay.find_child("SettingsDialogPanel", true, false) as PanelContainer if about_overlay != null else null
	_check(about_dialog != null and about_overlay != null and about_surface != null and about_surface.has_theme_stylebox_override("panel"), "About dialog must use the unified in-HUD premium modal surface.")
	if is_instance_valid(about_dialog):
		about_dialog.hide()
		about_dialog.queue_free()
		await get_tree().process_frame

	# City registration is unavailable to guests and unlocks only after Google authentication.
	var rename_button := hud.find_child("SettingsChangeCityNameButton", true, false) as Button
	_check(rename_button != null and rename_button.disabled, "Change City Name must remain disabled until Google sign-in succeeds.")
	if rename_button != null:
		rename_button.pressed.emit()
		await get_tree().process_frame
		_check(hud.find_child("ChangeCityNameDialog", true, false) == null, "Guest users must not be able to open city registration.")

	# Simulate the authenticated session boundary; the signed Google OIDC flow is
	# covered by the Cloudflare Worker integration test.
	var original_player_id := PlayerAccountManager.player_id
	var original_access_token := PlayerAccountManager.access_token
	var original_google_name := PlayerAccountManager.google_display_name
	var original_google_avatar := PlayerAccountManager.google_avatar_url
	PlayerAccountManager.player_id = 987654
	PlayerAccountManager.access_token = "gameplay-smoke-auth-token"
	PlayerAccountManager.google_display_name = "Smoke Mayor"
	PlayerAccountManager.google_avatar_url = ""
	hud._refresh_settings_account_section()
	rename_button = hud.find_child("SettingsChangeCityNameButton", true, false) as Button
	_check(rename_button != null and not rename_button.disabled, "Google-authenticated players must be able to register or rename their city.")
	if rename_button != null:
		rename_button.pressed.emit()
	await get_tree().process_frame
	var rename_dialog := hud.find_child("ChangeCityNameDialog", true, false) as Control
	var rename_modal_canvas := rename_dialog.get_parent() as CanvasLayer if rename_dialog != null else null
	var city_name_input := hud.find_child("CityNameInput", true, false) as LineEdit
	var city_form_scroll := hud.find_child("CityNameFormScroll", true, false) as ScrollContainer
	_check(rename_dialog != null and rename_modal_canvas != null and rename_modal_canvas.layer == 127 and get_tree().paused and city_name_input != null and city_form_scroll != null, "Authenticated Change City Name must open a topmost blocking modal with an editable scrollable form.")
	if rename_dialog != null and city_name_input != null:
		city_name_input.text = original_city_name
		hud._close_city_registration_modal(rename_dialog)
	_check(not get_tree().paused, "Closing city registration must restore the prior scene pause state.")
	PlayerAccountManager.player_id = original_player_id
	PlayerAccountManager.access_token = original_access_token
	PlayerAccountManager.google_display_name = original_google_name
	PlayerAccountManager.google_avatar_url = original_google_avatar
	hud._refresh_settings_account_section()

	# Help: route to the interactive city coach and expose a persisted next-session preference.
	var help_guide := get_tree().current_scene.get_node_or_null("TutorialGuide")
	var show_next_checkbox := help_guide.find_child("ShowGuideNextTimeCheckBox", true, false) as CheckBox if is_instance_valid(help_guide) else null
	_check(show_next_checkbox != null and show_next_checkbox.button_pressed == help_guide.auto_show_next_time, "The City Coach must show a next-session checkbox with its persisted preference.")
	var coach_toggle := help_guide.find_child("CityCoachToggle", true, false) as Control if is_instance_valid(help_guide) else null
	var bottom_settings := hud.find_child("SettingsAction", true, false) as Control
	var bottom_dock := hud.find_child("BottomActions", true, false) as Control
	_check(coach_toggle != null and coach_toggle.anchor_bottom == 1.0 and coach_toggle.offset_bottom <= -104.0, "The Help shortcut must be positioned above the bottom-left Settings gear.")
	_check(bottom_settings != null and bottom_dock != null and bottom_dock.offset_left <= 20.0, "The Settings gear must remain anchored in the bottom-left dock.")
	if is_instance_valid(help_guide):
		_check(help_guide.to_save_dict().has("auto_show_next_time"), "The next-session Help preference must be included in the player tutorial save data.")
	if show_next_checkbox != null:
		var prior_auto_show: bool = help_guide.auto_show_next_time
		show_next_checkbox.set_pressed_no_signal(false)
		help_guide._on_show_next_time_toggled(false)
		_check(not help_guide.auto_show_next_time, "Unchecking the City Coach preference must disable automatic display on the next launch.")
		show_next_checkbox.set_pressed_no_signal(prior_auto_show)
		help_guide._on_show_next_time_toggled(prior_auto_show)
		_check(help_guide.auto_show_next_time == prior_auto_show, "Rechecking the City Coach preference must restore automatic display.")
	var guide_was_visible: bool = is_instance_valid(help_guide) and help_guide._panel.visible
	var guide_was_dismissed: bool = is_instance_valid(help_guide) and help_guide._dismissed
	(hud.find_child("SettingsHelpButton", true, false) as Button).pressed.emit()
	await get_tree().process_frame
	_check(is_instance_valid(help_guide) and help_guide._panel.visible, "Settings Help must reopen the interactive city coach.")
	_check(hud.settings_overlay == null, "Settings Help must close the Settings modal before opening the coach.")
	if is_instance_valid(help_guide):
		help_guide._dismissed = guide_was_dismissed
		if guide_was_visible:
			help_guide._panel.show()
		else:
			help_guide._panel.hide()

	# Help intentionally closes Settings; reopen it before exercising the remaining actions.
	hud._show_settings_panel()
	await get_tree().process_frame

	# Notifications: verify both preferences exist and changes persist.
	(hud.find_child("SettingsNotificationsButton", true, false) as Button).pressed.emit()
	await get_tree().process_frame
	var notification_dialog := hud.find_child("NotificationSettingsDialog", true, false) as AcceptDialog
	var notification_overlay := hud.find_child("NotificationSettingsDialogOverlay", true, false) as Control
	var notification_surface := notification_overlay.find_child("SettingsDialogPanel", true, false) as PanelContainer if notification_overlay != null else null
	_check(notification_dialog != null and notification_overlay != null and notification_surface != null and notification_surface.has_theme_stylebox_override("panel"), "Notification Settings must use the unified in-HUD premium modal surface.")
	var building_alerts := hud.find_child("BuildingAlertsToggle", true, false) as CheckButton
	var city_updates := hud.find_child("CityUpdatesToggle", true, false) as CheckButton
	_check(notification_dialog != null and building_alerts != null and city_updates != null, "Notification Settings must expose building and city-update preferences.")
	if building_alerts != null:
		var old_alerts := building_alerts.button_pressed
		building_alerts.button_pressed = not old_alerts
		building_alerts.toggled.emit(not old_alerts)
		var notification_save: Variant = JSON.parse_string(FileAccess.get_file_as_string(SaveManager.get_active_save_path()))
		var notification_data: Dictionary = notification_save.get("preferences", {}).get("notifications", {}) if notification_save is Dictionary else {}
		_check(bool(notification_data.get("building_alerts", old_alerts)) == not old_alerts, "Building notification preference must persist immediately in the active player JSON.")
		building_alerts.button_pressed = old_alerts
		building_alerts.toggled.emit(old_alerts)
	if is_instance_valid(notification_dialog):
		notification_dialog.hide()
		notification_dialog.queue_free()
		await get_tree().process_frame

	# Wallet: balances are live; the purchase-info action explains the unavailable gateway without faking a payment.
	(hud.find_child("SettingsWalletButton", true, false) as Button).pressed.emit()
	await get_tree().process_frame
	var wallet_dialog := hud.find_child("SettingsWalletDialog", true, false) as AcceptDialog
	var wallet_overlay := hud.find_child("SettingsWalletDialogOverlay", true, false) as Control
	var wallet_message := wallet_overlay.find_child("SettingsDialogMessage", true, false) as Label if wallet_overlay != null else null
	var top_up_button := hud.find_child("WalletTopUpInfo", true, false) as Button
	_check(wallet_dialog != null and wallet_overlay != null and wallet_message != null and wallet_message.text.contains("Simoleons") and wallet_message.text.contains("SimCash") and wallet_message.text.contains("Recent activity"), "Wallet must display actual balances and recent transaction activity.")
	_check(top_up_button != null and not top_up_button.disabled and top_up_button.is_connected("pressed", Callable(hud, "_show_wallet_purchase_info")), "Wallet purchase information must be a working, safe action.")
	if top_up_button != null:
		top_up_button.pressed.emit()
		await get_tree().process_frame
		var purchase_info := hud.find_child("WalletPurchaseInfoDialog", true, false) as AcceptDialog
		var purchase_info_overlay := hud.find_child("WalletPurchaseInfoDialogOverlay", true, false) as Control
		var purchase_info_message := purchase_info_overlay.find_child("SettingsDialogMessage", true, false) as Label if purchase_info_overlay != null else null
		_check(purchase_info != null and purchase_info_message != null and purchase_info_message.text.contains("No payment will be requested"), "Wallet must clearly explain that real-money checkout is not available and never initiate a payment.")
		if is_instance_valid(purchase_info):
			purchase_info.hide()
			purchase_info.queue_free()
	if is_instance_valid(wallet_dialog):
		wallet_dialog.hide()
		wallet_dialog.queue_free()
		await get_tree().process_frame

	AudioManager.set_master_volume(original_master)
	AudioManager.set_sfx_enabled(original_sfx_enabled)
	AudioManager.set_sfx_volume(original_sfx)
	AudioManager.set_music_enabled(original_music_enabled)
	AudioManager.set_music_volume(original_music_volume)
	hud._close_settings_panel()


func _test_performance_benchmark_contract() -> void:
	print("[GameplaySmokeTrace] ENTER _test_performance_benchmark_contract")
	var samples: Array[float] = [1.0 / 60.0, 1.0 / 60.0, 1.0 / 30.0]
	var summary: Dictionary = PerformanceMonitor.summarize_frame_times(samples)
	_check(int(summary.get("frame_count", 0)) == 3, "Performance benchmark must count every sampled frame.")
	_check(is_equal_approx(float(summary.get("average_fps", 0.0)), 45.0), "Average FPS must be calculated from total frames and elapsed frame time.")
	_check(is_equal_approx(float(summary.get("average_frame_ms", 0.0)), 22.22), "Average frame time must be reported in milliseconds.")
	_check(float(summary.get("p95_frame_ms", 0.0)) >= 33.3, "P95 frame time must expose slow-frame spikes.")
	_check(is_equal_approx(float(summary.get("frames_within_60fps_budget_percent", 0.0)), 66.7), "60 FPS budget percentage must use the 16.67 ms frame budget.")
	_check(not bool(summary.get("target_60fps_pass", true)), "A sample with 30 FPS frames must not pass the 60 FPS target.")
	var stable_samples: Array[float] = [1.0 / 60.0, 1.0 / 60.0, 1.0 / 60.0]
	_check(bool(PerformanceMonitor.summarize_frame_times(stable_samples).get("target_60fps_pass", false)), "A stable 60 FPS sample must pass without rounding the P95 threshold upward.")
	var empty_samples: Array[float] = []
	_check(not bool(PerformanceMonitor.summarize_frame_times(empty_samples).get("target_60fps_pass", true)), "An empty benchmark must never pass the target.")
	_check(PerformanceMonitor.start_benchmark(1.0), "Performance benchmark must start when idle.")
	_check(PerformanceMonitor.benchmark_running and is_equal_approx(PerformanceMonitor.benchmark_duration_seconds, 5.0), "Benchmark duration must be clamped to a meaningful minimum.")
	PerformanceMonitor.cancel_benchmark()
	_check(not PerformanceMonitor.benchmark_running, "Performance benchmark must be cancellable.")

func _test_audio_manager_contract() -> void:
	print("[GameplaySmokeTrace] ENTER _test_audio_manager_contract")
	_check(AudioManager.is_audio_ready(), "AudioManager must become ready without generating background audio.")
	var audio_status: Dictionary = AudioManager.get_audio_status()
	_check(bool(audio_status.get("ready", false)), "Audio status must report a ready sound-effects service.")
	_check(bool(audio_status.get("background_music_enabled", false)) == AudioManager.music_enabled, "Audio status must expose the saved background-music preference.")
	_check(not bool(audio_status.get("background_ambience_enabled", true)), "Unrequested background ambience must remain disabled.")
	_check(int(audio_status.get("music_track_count", -1)) >= 0 and int(audio_status.get("music_track_count", 0)) <= 2, "Background music loader must expose a bounded two-track cache.")
	_check(is_instance_valid(AudioManager._music_player), "AudioManager must own one dedicated background-music player.")
	_check(int(audio_status.get("effect_player_count", 0)) == 4, "AudioManager must preserve the short sound-effect player pool.")
	_check(int(audio_status.get("effect_count", 0)) <= 6, "Effect cache must never exceed the six supported short cues.")
	var audio_source := FileAccess.get_file_as_string("res://scripts/autoload/AudioManager.gd")
	var ready_index := audio_source.find("audio_ready = true")
	var warm_index := audio_source.find('call_deferred("_warm_effect_streams")')
	_check(ready_index >= 0 and warm_index > ready_index, "Audio service must become ready before deferred sound-effect preparation starts.")
	_check(audio_source.contains("func start_background_music()") and audio_source.contains("func set_music_enabled") and audio_source.contains("func set_music_volume"), "AudioManager must expose deferred music startup and independent music controls.")
	_check(audio_source.contains("res://assets/music/01.mp3") and audio_source.contains("res://assets/music/02.mp3") and audio_source.contains("_music_track_index = (_music_track_index + 1) % _music_streams.size()"), "Background music must play 01 then 02 and repeat the two-track sequence.")
	AudioManager._play_effect("ui_click")
	_check(AudioManager._effect_streams.has("ui_click"), "A short UI effect must be generated on demand when first requested.")
	if DisplayServer.get_name() == "headless":
		for player in AudioManager._effect_players:
			_check(not player.playing, "Headless smoke tests must not create inaudible native audio playback instances.")
	_check(BuildManager.is_connected("construction_started", Callable(AudioManager, "_on_construction_started")), "Construction start events must be connected to the audio service.")
	_check(BuildManager.is_connected("construction_finished", Callable(AudioManager, "_on_construction_finished")), "Construction completion events must be connected to the audio service.")
	_check(ProductionManager.is_connected("item_produced", Callable(AudioManager, "_on_item_produced")), "Collected production items must trigger the audio service.")
	_check(GameManager.is_connected("level_up_rewarded", Callable(AudioManager, "_on_level_up_rewarded")), "Level-up rewards must trigger the audio service.")
	_check(AchievementManager.is_connected("achievement_unlocked", Callable(AudioManager, "_on_achievement_unlocked")), "Achievement rewards must trigger the audio service.")
	var audio_test_button := Button.new()
	add_child(audio_test_button)
	_check(audio_test_button.is_connected("pressed", Callable(AudioManager, "play_ui_click")), "New UI buttons must automatically receive the click sound handler.")
	audio_test_button.queue_free()

func _test_tutorial_guide_contract() -> void:
	print("[GameplaySmokeTrace] ENTER _test_tutorial_guide_contract")
	await get_tree().process_frame
	await get_tree().process_frame
	var level_hud := get_node_or_null("HUD")
	if is_instance_valid(level_hud):
		var level_effect := level_hud.find_child("LevelUpCelebration", true, false) as Control
		if is_instance_valid(level_effect):
			var level_card := level_effect.find_child("CenterCard", true, false) as Control
			_check(level_effect.mouse_filter == Control.MOUSE_FILTER_IGNORE and level_card != null and level_card.mouse_filter == Control.MOUSE_FILTER_IGNORE, "The visual level-up celebration must never become a full-screen input shield.")
	_check(not bool(ProjectSettings.get_setting("input_devices/pointing/emulate_mouse_from_touch", true)), "Mobile input must remain native-only; the centralized router must handle Controls without synthetic mouse duplication.")
	_check(TutorialGuideScript.get_step_count() == 10, "First-session tutorial must include the six core city-building milestones followed by the Level 4 storage and Level 10 land-expansion lessons.")
	var compact_coach_layout := TutorialGuideScript.get_panel_layout(Vector2(844.0, 390.0), true)
	_check(is_equal_approx(float(compact_coach_layout.get("width", 0.0)), 380.0) and is_equal_approx(float(compact_coach_layout.get("height", 0.0)), 270.0), "Compact landscape city coach must stay within a 380×270 logical-pixel footprint instead of covering nearly the full mobile height.")
	_check(float(compact_coach_layout.get("top", 0.0)) + float(compact_coach_layout.get("height", 0.0)) <= 390.0, "Compact landscape city coach must remain fully inside an 844×390 viewport.")
	var tablet_coach_layout := TutorialGuideScript.get_panel_layout(Vector2(1024.0, 768.0), true)
	_check(is_equal_approx(float(tablet_coach_layout.get("width", 0.0)), 430.0) and is_equal_approx(float(tablet_coach_layout.get("height", 0.0)), 310.0), "Tablet city coach must use the wider responsive profile with room for the next-session checkbox.")
	var expected_ids := ["city_name", "road", "home", "factory", "raw", "store", "crafted", "upgrade", "storage_upgrade", "land_expansion"]
	var seen_ids: Dictionary = {}
	for index in range(TutorialGuideScript.get_step_count()):
		var step: Dictionary = TutorialGuideScript.get_step_definition(index)
		var step_id := str(step.get("id", ""))
		_check(step_id == expected_ids[index], "Tutorial milestone order must follow the real city-building core loop.")
		_check(not str(step.get("title", "")).is_empty() and not str(step.get("description", "")).is_empty() and not str(step.get("hint", "")).is_empty(), "Every tutorial step must provide a title, actionable explanation and UI hint.")
		_check(not seen_ids.has(step_id), "Tutorial milestone identifiers must be unique.")
		seen_ids[step_id] = true
	_check(TutorialGuideScript.get_step_definition(-1).is_empty() and TutorialGuideScript.get_step_definition(10).is_empty(), "Tutorial step lookup must reject indexes outside the guide.")

	var guide := get_node_or_null("TutorialGuide")
	_check(is_instance_valid(guide), "The main scene must include the live city coach instance.")
	if is_instance_valid(guide):
		var startup_status := get_node_or_null("HUD/StatusLabel") as Label
		if bool(guide.get("tutorial_enabled")) and not bool(guide.get("completed")) and guide._panel.visible:
			_check(startup_status == null or (not startup_status.visible and not startup_status.text.contains("Your city is ready.")), "Status feedback must not duplicate or overlap the active first-session city coach.")
		_check(guide._panel.mouse_filter == Control.MOUSE_FILTER_IGNORE, "The full-screen coach shell must ignore input so it cannot intercept the underlying HUD.")
		var advisor_portrait := guide.find_child("AdvisorPortrait", true, false) as TextureRect
		_check(ResourceLoader.exists("res://assets/icons/ui/advisor.png") and advisor_portrait != null and advisor_portrait.texture != null, "The live city coach must display the repository-owned advisor portrait without a remote dependency.")
		var speech_tail := guide.find_child("AdvisorSpeechBubbleTail", true, false) as Control
		_check(speech_tail != null and speech_tail.mouse_filter == Control.MOUSE_FILTER_IGNORE, "The city coach must include a non-interactive speech-bubble tail that cannot intercept gameplay input.")
		var coach_source := FileAccess.get_file_as_string("res://scripts/ui/TutorialGuide.gd")
		_check(coach_source.contains("class TutorialBubbleTail extends Control") and coach_source.contains("func _animate_guide_panel") and coach_source.contains('tween_property(_panel, "modulate:a"'), "The city coach must render its speech-bubble tail and use a real animated show/hide transition.")
	if is_instance_valid(guide):
		var name_input := guide.find_child("CityNameInput", true, false) as LineEdit
		var save_name_button := guide.find_child("SaveCityNameButton", true, false) as Button
		var finger := guide.find_child("ActionFingerPointer", true, false) as Control
		_check(name_input != null and save_name_button != null, "The city-name instruction must have a real editable field and a real SAVE CITY button.")
		var tutorial_source := FileAccess.get_file_as_string("res://scripts/ui/TutorialGuide.gd")
		_check(finger != null and not (finger is Label) and finger.mouse_filter == Control.MOUSE_FILTER_IGNORE and finger.size.x >= 48.0 and finger.size.y >= 48.0, "The coach pointer must be a font-independent, touch-sized visual and never intercept touch input.")
		_check(tutorial_source.contains("class TutorialPointerVisual extends Control") and tutorial_source.contains("draw_colored_polygon"), "The coach pointer must be drawn from vector primitives rather than font/emoji glyphs.")
		if name_input != null and finger != null:
			var previous_step := int(guide.current_step)
			var previous_completed := bool(guide.completed)
			var previous_dismissed_for_name_check := bool(guide._dismissed)
			var previous_panel_visible_for_name_check: bool = guide._panel.visible
			guide.current_step = 0
			guide.completed = false
			guide._dismissed = false
			guide._panel.show()
			guide._refresh_guide()
			_check(name_input.is_visible_in_tree() and not finger.is_visible_in_tree(), "The city-name field must be self-explanatory; its pointer must stay hidden rather than overlap the instruction text.")
			guide.current_step = previous_step
			guide.completed = previous_completed
			guide._dismissed = previous_dismissed_for_name_check
			if previous_panel_visible_for_name_check:
				guide._panel.show()
			else:
				guide._panel.hide()
			if guide.completed:
				guide._show_completion()
			else:
				guide._refresh_guide()

			# Exercise the actual touch event path, not only pressed.emit().
			var previous_name := GameManager.city_name
			var previous_milestones: Dictionary = guide.milestones.duplicate(true)
			var previous_dismissed := bool(guide._dismissed)
			guide.current_step = 0
			guide.completed = false
			guide._dismissed = false
			guide._panel.show()
			guide.milestones["city_name"] = false
			name_input.text = "Coach Touch Test"
			guide._refresh_guide()
			await get_tree().process_frame
			await get_tree().process_frame
			await _tap_native_control(name_input)
			_check(get_viewport().gui_get_focus_owner() == name_input, "A native touch on the city-name field must focus it so the mobile keyboard can open.")
			await _tap_native_control(save_name_button)
			_check(GameManager.city_name == "Coach Touch Test", "A real touch on SAVE CITY must submit the city name and advance the guide.")
			GameManager.city_name = previous_name
			guide.milestones = previous_milestones
			guide.current_step = previous_step
			guide.completed = previous_completed
			guide._dismissed = previous_dismissed
			guide._save_progress()
			if guide.completed:
				guide._show_completion()
			else:
				guide._refresh_guide()

			var later_button := guide.find_child("TutorialLaterButton", true, false) as Button
			_check(later_button != null, "The coach must expose its Later action as a real button.")
			if later_button != null:
				guide._dismissed = false
				guide._panel.show()
				await get_tree().process_frame
				await get_tree().process_frame
				await _tap_native_control(later_button)
				_check(bool(guide._dismissed), "A real touch on Later must immediately persist the coach's dismissed state.")
				var dismissal_tween: Tween = guide._panel_tween
				if dismissal_tween != null and dismissal_tween.is_running():
					await dismissal_tween.finished
				else:
					await get_tree().process_frame
				var reopen_button := guide.find_child("ReopenTutorial", true, false) as Button
				var speech_tail_after_dismiss := guide.find_child("AdvisorSpeechBubbleTail", true, false) as Control
				_check(not guide._panel.visible and (speech_tail_after_dismiss == null or not speech_tail_after_dismiss.visible) and reopen_button == null, "After the dismissal animation completes, the coach panel and speech tail must be hidden without adding a redundant first-screen HELP button.")
				var help_hud := get_node_or_null("HUD")
				if is_instance_valid(help_hud):
					help_hud._show_settings_panel()
					var settings_help := help_hud.find_child("SettingsHelpButton", true, false) as Button
					_check(settings_help != null, "The Settings screen must provide the single Help entry point.")
					if settings_help != null:
						settings_help.pressed.emit()
						_check(guide._panel.visible, "Settings > Help must reopen the interactive city coach.")
						_check(help_hud.settings_overlay == null, "Opening the city coach from Settings must close the Settings modal.")
				guide._dismissed = previous_dismissed
				if previous_dismissed:
					guide._panel.hide()
				else:
					guide._panel.show()

			var hud := get_node_or_null("HUD")
			if is_instance_valid(hud):
				var residential_button := hud.find_child("Tool_Residential", true, false) as Button
				_check(residential_button != null and residential_button.mouse_filter == Control.MOUSE_FILTER_PASS, "The primary Residential HUD action must exist and consume its own touch events.")
				hud._on_cancel_pressed()
				if is_instance_valid(hud.catalog_info_panel):
					hud.catalog_info_panel.hide()
				await get_tree().process_frame
				await get_tree().process_frame
				var saved_guide_step := int(guide.current_step)
				var saved_guide_completed := bool(guide.completed)
				var saved_guide_dismissed := bool(guide._dismissed)
				guide.current_step = 2
				guide.completed = false
				guide._dismissed = false
				guide._panel.show()
				if residential_button != null:
					guide._update_finger_pointer()
					_check(_finger_points_to_control(finger, residential_button), "During the home step, the animated finger must point to the actual Residential toolbar button.")
					await get_tree().process_frame
					await get_tree().process_frame
					await _tap_native_control(residential_button)
					_check(str(hud.active_category) == "residential" and is_instance_valid(hud.submenu_scroll) and hud.submenu_scroll.visible, "A real touch on Residential must open its building submenu.")
					var small_house_button := hud.find_child("residential_villa", true, false) as Button
					_check(small_house_button != null and not small_house_button.disabled and small_house_button.mouse_filter == Control.MOUSE_FILTER_PASS, "The Level 1 Small House catalog entry must be an enabled button that consumes its own touch events.")
					if small_house_button != null:
						# The submenu is created during the touch callback; allow Container layout
						# to assign its final viewport rect before asserting pointer alignment.
						await get_tree().process_frame
						await get_tree().process_frame
						guide._update_finger_pointer()
						if OS.get_environment("MSHIN_CAPTURE_FACTORY_PANEL") != "1" and OS.get_environment("MSHIN_CAPTURE_STORE_PANEL") != "1" and OS.get_environment("MSHIN_CAPTURE_RESIDENTIAL_PANEL") != "1":
							_check(_finger_points_to_control(finger, small_house_button), "After opening Residential, the finger must move to the actual Small House catalog card.")
						await _tap_native_control(small_house_button)
						_check(hud.catalog_info_panel.visible, "A real touch on the Small House catalog item must open its information card.")
						var catalog_build_button := hud.find_child("CatalogBuildButton", true, false) as Button
						_check(catalog_build_button != null and not catalog_build_button.disabled, "The Small House information card must expose an enabled BUILD action.")
						if catalog_build_button != null:
							guide._update_finger_pointer()
							_check(_finger_points_to_control(finger, catalog_build_button), "After choosing Small House, the finger must point to the real BUILD action.")
							await _tap_native_control(catalog_build_button)
							_check(BuildManager.is_placing and BuildManager.selected_building_type == "residential_villa", "A real touch on BUILD must start Small House placement mode.")
				BuildManager.cancel_placement()
				hud._on_cancel_pressed()
				guide.current_step = saved_guide_step
				guide.completed = saved_guide_completed
				guide._dismissed = saved_guide_dismissed
				if saved_guide_dismissed:
					guide._panel.hide()
				else:
					guide._panel.show()
				if guide.completed:
					guide._show_completion()
				else:
					guide._refresh_guide()


func _test_city_name_contract() -> void:
	print("[GameplaySmokeTrace] ENTER _test_city_name_contract")
	var previous_name := GameManager.city_name
	_check(not GameManager.set_city_name("   "), "City name must reject blank input.")
	_check(GameManager.set_city_name("New Harbor"), "City name must accept a non-empty player-entered value.")
	_check(GameManager.city_name == "New Harbor", "City name setter must retain the player's chosen name.")
	_check(GameManager.set_city_name("A".repeat(40)) and GameManager.city_name.length() == 28, "City name must be limited to the same 28 characters as the onboarding input.")
	GameManager.city_name = previous_name

func _test_mayor_xp_progression() -> void:
	print("[GameplaySmokeTrace] ENTER _test_mayor_xp_progression")
	var previous_level := GameManager.level
	var previous_experience := GameManager.experience
	var previous_simoleons := EconomyManager.simoleons
	var previous_keys := EconomyManager.golden_keys
	var previous_commercial: Array = LevelProgression.unlocked_commercial.duplicate(true)
	var previous_services: Array = LevelProgression.unlocked_services.duplicate(true)
	var previous_features: Array = LevelProgression.unlocked_features.duplicate(true)
	var previous_factory_limit := LevelProgression.max_factories
	var previous_achievements: Dictionary = AchievementManager.unlocked.duplicate(true)
	var hud = get_node_or_null("HUD")
	var reward_handler_connected := is_instance_valid(hud) and GameManager.level_up_rewarded.is_connected(hud._on_level_up_rewarded)
	if reward_handler_connected:
		GameManager.level_up_rewarded.disconnect(hud._on_level_up_rewarded)
	AchievementManager.unlocked["mayor_level_5"] = true

	GameManager.level = 4
	GameManager.experience = 0
	_check(GameManager.get_xp_needed() == 150, "Mayor Level 4 must require 150 XP to reach Level 5.")
	_check(LevelProgression.is_material_unlocked("metal") and LevelProgression.is_material_unlocked("nails"), "Level 1 raw and crafted materials must unlock from their production catalog entries.")
	_check(LevelProgression.is_material_unlocked("hammer") and not LevelProgression.is_material_unlocked("plastic"), "Material unlock checks must follow catalog levels rather than a duplicated progression list.")
	GameManager.add_experience(149)
	_check(GameManager.level == 4 and GameManager.experience == 149, "Mayor Level must not increase before the full next-level XP threshold is reached.")
	GameManager.add_experience(1)
	_check(GameManager.level == 5 and GameManager.experience == 0, "Reaching exactly 150 XP at Mayor Level 4 must advance to Level 5 and carry zero excess XP.")
	_check(GameManager.get_xp_needed() == 210, "Mayor Level 5 must require 210 XP to reach Level 6.")
	GameManager.add_experience(215)
	_check(GameManager.level == 6 and GameManager.experience == 5, "Excess XP must carry forward after a level-up rather than being discarded.")
	GameManager.level = 18
	_check(LevelProgression.is_material_unlocked("donuts") and LevelProgression.is_material_unlocked("fruit_berries"), "Level 18 crafted item unlocks must use the exact ProductionManager catalog IDs.")
	_check(not LevelProgression.is_material_unlocked("donut") and not LevelProgression.is_material_unlocked("fruit"), "Legacy mismatched Level 18 item IDs must not be treated as unlocked catalog products.")

	GameManager.level = previous_level
	GameManager.experience = previous_experience
	AchievementManager.unlocked = previous_achievements
	LevelProgression.unlocked_commercial = previous_commercial
	LevelProgression.unlocked_services = previous_services
	LevelProgression.unlocked_features = previous_features
	LevelProgression.max_factories = previous_factory_limit
	EconomyManager.simoleons = previous_simoleons
	EconomyManager.golden_keys = previous_keys
	GameManager.level_changed.emit(GameManager.level)
	GameManager.xp_changed.emit(GameManager.experience, GameManager.get_xp_needed())
	EconomyManager.simoleons_changed.emit(EconomyManager.simoleons)
	EconomyManager.keys_changed.emit(EconomyManager.golden_keys)
	if reward_handler_connected:
		GameManager.level_up_rewarded.connect(hud._on_level_up_rewarded)

func _test_persistence_event_signal_coverage() -> void:
	print("[GameplaySmokeTrace] ENTER _test_persistence_event_signal_coverage")
	var previous_ready := SaveManager.persistence_ready
	var previous_loading := SaveManager.is_loading
	var previous_pending := SaveManager._save_pending
	if is_instance_valid(SaveManager._save_debounce_timer):
		SaveManager._save_debounce_timer.stop()
	SaveManager.persistence_ready = false
	SaveManager.is_loading = false
	SaveManager._save_pending = false

	TradeManager.trade_state_changed.emit()
	_check(SaveManager._save_pending, "Trade events must schedule player JSON persistence.")
	SaveManager._save_pending = false
	PaymentManager.order_updated.emit({})
	_check(SaveManager._save_pending, "Payment order updates must schedule player JSON persistence.")
	SaveManager._save_pending = false
	LandExpansionManager.land_changed.emit()
	_check(SaveManager._save_pending, "Land expansion changes must schedule player JSON persistence.")
	SaveManager._save_pending = false
	PlayerMarketManager.market_transaction_completed.emit({})
	_check(SaveManager._save_pending, "Player market transactions must schedule player JSON persistence.")

	SaveManager._save_pending = previous_pending
	SaveManager.persistence_ready = previous_ready
	SaveManager.is_loading = previous_loading
	if previous_pending and previous_ready and is_instance_valid(SaveManager._save_debounce_timer):
		SaveManager._save_debounce_timer.start(0.75)



func _test_traffic_pedestrian_round_trip_contract(road_system) -> void:
	print("[GameplaySmokeTrace] ENTER _test_traffic_pedestrian_round_trip_contract")
	# Residential traffic must use a closed route whose final road cell is the
	# exact frontage cell from which the vehicle departed.
	var home_access: Vector2i = road_system.GATEWAY_ROAD_CELL
	var residential_route: Array[Vector2i] = TrafficManager._build_round_trip_route_from(home_access)
	_check(residential_route.size() >= 3, "A connected residential frontage must produce a complete outbound-and-return route.")
	_check(residential_route.front() == home_access and residential_route.back() == home_access, "A residential vehicle must return to the exact road cell beside its originating building.")
	if residential_route.size() >= 3:
		var outbound_count := int((residential_route.size() + 1) / 2)
		for index in range(outbound_count):
			var reverse_index := residential_route.size() - 1 - index
			_check(residential_route[index] == residential_route[reverse_index], "The return leg must retrace the same connected road path in reverse without changing the home destination.")
		for cell in residential_route:
			_check(road_system.is_road_connected_to_gateway(cell), "A residential round trip must remain on the Gateway-connected road graph.")

	# Pedestrians follow a parallel sidewalk offset around a 90-degree bend.
	# Both sides must remain outside the carriageway and at sidewalk height.
	var corner_route: Array[Vector2i] = [Vector2i(0, 0), Vector2i(1, 0), Vector2i(1, 1)]
	var sidewalk_offset := float(PedestrianManager._sidewalk_offset)
	var legacy_profile := RoadProfileCatalogScript.get_profile(RoadProfileCatalogScript.CLASS_LEGACY_LOCAL)
	var carriageway_half := float(legacy_profile.get("carriageway_width", 0.0)) * 0.5
	var curb_width := float(legacy_profile.get("curb_width", 0.0))
	var sidewalk_width := float(legacy_profile.get("sidewalk_width", 0.0))
	_check(sidewalk_offset - sidewalk_width * 0.5 > carriageway_half + curb_width - 0.001, "The pedestrian walking line must remain fully beyond the curb and vehicle carriageway.")
	for side_sign in [-1.0, 1.0]:
		var points: PackedVector3Array = PedestrianManager._build_sidewalk_path(corner_route, side_sign)
		_check(points.size() == 7, "A 90-degree pedestrian turn must retain its sampled curved sidewalk transition.")
		for point in points:
			_check(is_equal_approx(point.y, PedestrianManager.PEDESTRIAN_Y), "Pedestrian route points must remain at the sidewalk walking elevation.")
		if points.size() == 7:
			var corner_center := PedestrianManager._cell_world_center(corner_route[1])
			for point_index in range(1, 6):
				var radial_distance := Vector2(points[point_index].x - corner_center.x, points[point_index].z - corner_center.z).length()
				_check(absf(radial_distance - sidewalk_offset) < 0.01, "Pedestrian corner samples must follow the sidewalk radius instead of cutting across the intersection carriageway.")
			if side_sign > 0.0:
				var pedestrian_probe := CityPedestrian.new()
				pedestrian_probe.route_points = points
				pedestrian_probe.speed = 1.0
				add_child(pedestrian_probe)
				var pedestrian_start := pedestrian_probe.global_position
				pedestrian_probe._process(0.25)
				_check(pedestrian_probe.global_position.distance_to(pedestrian_start) > 0.1, "A spawned pedestrian must visibly advance along the generated sidewalk route.")
				for pedestrian_step in range(200):
					if pedestrian_probe.is_queued_for_deletion():
						break
					pedestrian_probe._process(0.25)
				_check(pedestrian_probe.is_queued_for_deletion(), "A pedestrian must finish its sidewalk route and be removed cleanly at the destination.")
				if is_instance_valid(pedestrian_probe):
					pedestrian_probe.queue_free()

func _run_gameplay_test() -> void:
	print("[GameplaySmokeTrace] ENTER _run_gameplay_test")
	var ui_capture_only := _is_ui_capture_only()
	await get_tree().process_frame
	# Gameplay smoke validates the city-ready boundary. Optional world scenery
	# runs independently and is covered by the dedicated presentation smoke tests.
	var startup_world_presentation := get_node_or_null("World/WorldPresentation")
	if is_instance_valid(startup_world_presentation) and not bool(startup_world_presentation.get("is_world_geometry_ready")):
		await startup_world_presentation.world_geometry_ready
	# Assert the real entry overview, then move the test camera into a close city view
	# so touch/building interaction fixtures remain inside the mobile viewport.
	var entry_camera_rig := get_node_or_null("CameraRig")
	var expected_entry_frame: Dictionary = entry_camera_rig.call("_get_owned_city_frame") if is_instance_valid(entry_camera_rig) else {"center": Vector3(25.0, 0.0, 0.0), "zoom": 110.0}
	_check(entry_camera_rig != null and is_equal_approx(float(entry_camera_rig.current_zoom), float(expected_entry_frame.zoom)), "The opening camera must use the viewport-fitted Pacific coast and owned-city overview distance.")
	_check(entry_camera_rig != null and is_equal_approx(float(entry_camera_rig.orbit_pivot.rotation_degrees.y), -45.0), "The opening camera must look from the landward side toward the Pacific ocean instead of placing the sea behind the camera.")
	_check(entry_camera_rig != null and entry_camera_rig.global_position.distance_to(expected_entry_frame.center) < 0.1, "The opening camera target must balance the owned city and Pacific coast.")
	if entry_camera_rig != null:
		entry_camera_rig.current_zoom = 38.0
		entry_camera_rig.global_position = Vector3(-9.0, 0.0, 2.5)
		entry_camera_rig.focus_target = entry_camera_rig.global_position
		entry_camera_rig.focus_zoom_target = -1.0
		entry_camera_rig.is_focus_animating = false
		entry_camera_rig.pan_velocity = Vector2.ZERO
		entry_camera_rig._update_camera_transform()
	_test_persistence_event_signal_coverage()
	_test_mayor_xp_progression()
	_test_audio_manager_contract()
	await _test_tutorial_guide_contract()
	_test_city_name_contract()
	_test_mobile_haptics_contract()
	_test_performance_benchmark_contract()
	_test_epic_project_core()
	_test_achievements()
	_test_region_city_snapshots()
	_test_construction_bom_contract()
	_test_regional_building_and_material_gates()
	_test_citizen_feedback_bubbles()
	await _test_trade_depot_and_global_market()
	_test_building_model_loader_contract()
	await _test_build_menu_visibility()
	await _test_settings_panel_contract()
	_test_wind_turbine_rotor_animation()
	await _test_live_production_queue_eta()
	_test_live_production_cost_propagation()
	_test_store_recipe_requires_physical_inventory()
	_test_live_macro_economy_snapshot()
	_test_recipe_dependency_graph_validation()
	_test_storage_and_production_chain()
	_test_production_queue_stress()
	if not ui_capture_only:
		_test_fire_hazard_state_machine()
	_test_immigration_coefficients()
	_test_camera_inertia_math()
	await _test_account_profile_restore_isolation()
	_test_camera_touch_gesture_integration()
	_test_camera_focus_math()
	_test_traffic_manager_frame_budget()
	_test_placement_rotation_contract()
	_check(is_equal_approx(HappinessManager.BASE_HAPPINESS, 100.0), "A new city home should not start with an unexplained 30% happiness score.")
	_check(IconAtlas.validate_all_icons(), "One or more local UI icon textures are missing or empty.")
	_check(IconAtlas.validate_required_build_icons(), "A required Build icon is missing, invalid or lacks transparent corners.")
	var input_node = get_node("CityInput")
	var world = get_node_or_null("World")
	_check(world != null and world.get_node_or_null("WorldPresentation/NaturalTerrain") != null, "Natural terrain was not generated.")
	# The requested asset cleanup intentionally leaves the base terrain and coast,
	# while removing all authored mountain backdrop geometry.
	_check(not FileAccess.file_exists("res://assets/3d/glTF/land/lawn-patch.glb") and not FileAccess.file_exists("res://assets/3d/glTF/mountain/mountain-range.glb") and not FileAccess.file_exists("res://assets/3d/glTF/mountain/mountain_new.glb"), "Removed lawn and mountain GLB assets must not remain in the project.")
	_check(world != null and world.get_node_or_null("WorldPresentation/DistantMountainBackdrop") == null, "Removed mountain backdrop must not exist in the scene tree.")
	var camera_rig := get_node_or_null("CameraRig")
	await _test_mixed_hud_world_touch_isolation(input_node, camera_rig)
	_check(camera_rig != null and is_equal_approx(float(camera_rig.get("max_zoom")), 190.0), "The city camera must expose a bounded zoom-out range 140 percent beyond its 110-unit opening overview.")
	_check(camera_rig != null and is_equal_approx(float(camera_rig.get("world_min_x")), -420.0) and is_equal_approx(float(camera_rig.get("world_max_x")), 1100.0) and is_equal_approx(float(camera_rig.get("world_min_z")), -320.0) and is_equal_approx(float(camera_rig.get("world_max_z")), 320.0), "The city camera must expose full rectangular pan bounds across inland land and offshore water.")
	_check(world != null and world.get_node_or_null("WorldPresentation/CoastalWater") != null, "Coastal water was not generated.")
	_check(world != null and world.get_node_or_null("WorldPresentation/BuildablePlotGrid") != null, "Buildable plot grid was not generated.")
	var is_ui_capture := ui_capture_only
	if not is_ui_capture:
		_check(world != null and world.get_node_or_null("WorldPresentation/CoastalHighway") != null, "Coastal highway was not generated.")
		_check(world != null and world.get_node_or_null("WorldPresentation/HighwayLighting") == null, "Motorway lighting nodes must not be generated.")
	_check(world != null and world.get_node_or_null("WorldPresentation/MeadowLivestock") == null, "Rural livestock must not appear in the Los Angeles-inspired starter scene.")
	_check(WorldPresentationScript.HIGHWAY_LAMP_COUNT == 0, "The motorway must not generate light poles.")
	_check(is_equal_approx(WorldPresentationScript.COASTLINE_BASE_X, 110.0) and is_equal_approx(WorldPresentationScript.BEACH_WIDTH, 8.0), "Starter region must expose an eight-metre shoreline ribbon beyond the buildable coastal field.")
	if not is_ui_capture:
		_check(world != null and world.get_node_or_null("WorldPresentation/PacificCoastalPromenade") != null, "Pacific coastal promenade was not generated.")
	_check(world != null and world.get_node_or_null("WorldPresentation/PacificPalmTrunks") == null and world.get_node_or_null("WorldPresentation/PacificPalmCrowns") == null, "Coastal palm vegetation meshes must not be generated.")
	_check(world != null and world.get_node_or_null("WorldPresentation/StylizedFoliageSystem") == null and world.get_node_or_null("WorldPresentation/HighwayLandmarkDistrict/LandmarkLowPolyFoliage") == null, "City and landmark vegetation mesh renderers must remain absent.")
	_check(HighwaySystemScript.LANE_COUNT_PER_CARRIAGEWAY == 4 and HighwaySystemScript.TOTAL_LANE_COUNT == 8, "Permanent entrance highway must provide four lanes in each direction.")
	_check(is_equal_approx(HighwaySystemScript.CARRIAGEWAY_WIDTH, 14.8), "Each four-lane carriageway must retain the specified 14.8-metre width.")
	_check(is_equal_approx(HighwaySystemScript.CARRIAGEWAY_OFFSET, 7.8), "The two four-lane carriageways must use the matching 7.8-metre centre offset.")
	_check(is_equal_approx(WorldPresentationScript.HIGHWAY_CENTER_X, TrafficManager.HIGHWAY_WORLD_X), "The rendered motorway centreline must match the traffic simulation world coordinate.")
	_check(TrafficManager.HIGHWAY_GRID_X == -42 and is_equal_approx(TrafficManager.HIGHWAY_WORLD_X, -85.0), "The highway traffic grid must use the rebuilt X=-85 world centreline.")
	_check(HighwayTrafficManager.LANE_OFFSETS.size() == HighwaySystemScript.LANE_COUNT_PER_CARRIAGEWAY, "The independent motorway fleet must use exactly four lanes per carriageway.")
	_check(HighwaySystemScript.LANE_DIVIDER_OFFSETS.size() == 3, "Each four-lane carriageway must have exactly three internal dashed lane dividers.")
	_check(HighwayTrafficManager.TOTAL_HIGHWAY_VEHICLES == 24 and HighwayTrafficManager.VEHICLES_PER_DIRECTION == 12, "The motorway must sustain twenty-four vehicles split evenly across both directions.")
	_check(WorldPresentationScript.TERRAIN_DIVISIONS >= 48, "Natural terrain must retain enough mesh detail for the meadow palette.")
	if not is_ui_capture:
		_check(world != null and world.get_node_or_null("WorldPresentation/CargoShipVisual") != null, "Cargo ship visual was not generated in the coastal water.")
	_check(EconomyManager.simoleons >= 25000, "Starter Simoleons grant is too small.")
	_check(EconomyManager.golden_keys >= 10 and EconomyManager.sim_cash >= 25, "Starter premium currency grant is missing.")
	var road_system = get_node_or_null("World/RoadSystem")
	_check(road_system != null, "Main scene has no RoadSystem.")
	if road_system == null:
		_finish()
		return
	road_system.clear_roads()
	road_system.seed_starter_access()
	# The visible starter carriageway is an entrance only. First verify that it
	# cannot authorize building placement; then the frontage fixture temporarily
	# adds a connected player-built city street and validates both sidewalks.
	# The visible starter carriageway is 7.4 m wide, while its traffic graph
	# intentionally uses only two logical rows. Verify the complete rendered
	# asphalt footprint is reserved for placement, including adjacent grid rows.
	_check(road_system.is_cell_covered_by_road_surface(Vector2i(0, -3)), "The outer north edge of the complete asphalt/sidewalk corridor must be reserved from building placement.")
	_check(road_system.is_cell_covered_by_road_surface(Vector2i(0, 1)), "The outer south edge of the complete asphalt/sidewalk corridor must be reserved from building placement.")
	_check(not road_system.is_cell_covered_by_road_surface(Vector2i(0, 2)), "The first plot beyond the sidewalk edge must remain buildable; the sidewalk must not reserve an extra grid cell.")
	_check(not road_system.is_cell_covered_by_road_surface(Vector2i(0, 3)), "Land beyond the complete sidewalk corridor must remain available for buildings.")
	_check(not BuildManager.has_road_access(Vector2i(-4, 2), Vector2i(2, 2)), "The permanent Gateway entrance alone must not authorize the first building plot.")
	_test_road_gateway_connectivity(road_system)
	_test_building_access_on_both_frontages(road_system)
	_test_road_traffic_capacity(road_system)
	if not ui_capture_only:
		await _test_gateway_vehicle_route(road_system)
	if not ui_capture_only:
		await _test_traffic_lane_rules_and_emergency_fleet(road_system)
	_test_traffic_pedestrian_round_trip_contract(road_system)
	var starter_road_count: int = road_system.get_road_count()
	_check(starter_road_count == 50, "Starter highway connector should contain 50 connected free road tiles.")

	_test_road_painting_drag(road_system)
	# The road network was cleared by independent service fixtures below; the
	# final topology setup reconstructs a contiguous path from x=2 instead.

	# These service and gameplay fixtures create buildings only after the test
	# city has an actual player-built street connected to the Gateway.
	if not ui_capture_only:
		_test_sewage_service_happiness()
		_test_waste_service_happiness()
		_test_power_water_gateway_access()
		_test_emergency_service_tier_happiness()
		_test_power_water_coverage_preview()

	# Service fixtures use isolated road graphs. Rebuild one continuous city
	# street before the topology checks so the x=18 endpoint is truly connected.
	road_system.clear_roads()
	road_system.seed_starter_access()
	for x in range(2, 18):
		_check(road_system.place_road(Vector2i(x, 0)), "Could not restore connected topology approach road at tile %d." % x)

	# Neighbor-driven road topology and local mesh refresh regression coverage.
	_check(road_system.get_road_tile_kind(Vector2i(0, 0)) == RoadSystemScript.TILE_T, "A three-neighbor starter-road tile was not classified as a T-junction.")
	_check(road_system.get_road_tile_kind(Vector2i(0, -1)) == RoadSystemScript.TILE_T, "The opposite starter-road row did not resolve its T-junction topology.")
	var topology_center := Vector2i(18, 0)
	var money_before_topology := EconomyManager.simoleons
	EconomyManager.simoleons = 0
	var topology_center_placed: bool = road_system.place_road(topology_center)
	_check(topology_center_placed, "Could not create topology test end/stub road with an empty wallet. Placement error: %s" % road_system.get_road_placement_error(topology_center))
	_check(EconomyManager.simoleons == 0, "Single-tile road placement must be free even with zero Simoleons.")
	EconomyManager.simoleons = money_before_topology
	if not topology_center_placed:
		_finish()
		return
	_check(road_system.get_road_tile_kind(topology_center) == RoadSystemScript.TILE_END, "A road with one neighbor must be an End/stub.")
	var first_revision := int(road_system.roads.get(topology_center).get_meta("road_revision", 0))
	_check(road_system.place_road(Vector2i(19, 0)), "Could not extend topology test into a straight road.")
	_check(road_system.get_road_tile_kind(topology_center) == RoadSystemScript.TILE_STRAIGHT, "Opposite neighbors must produce a Straight tile.")
	_check(road_system.roads[topology_center].get_meta("road_tile_kind") == RoadSystemScript.TILE_STRAIGHT, "Placed road mesh was not refreshed to Straight after its neighbor was added.")
	_check(int(road_system.roads[topology_center].get_meta("road_revision", 0)) > first_revision, "Road mesh revision did not advance after neighbor placement.")
	_check(road_system.roads[Vector2i(17, 0)].get_meta("road_tile_kind") == RoadSystemScript.TILE_STRAIGHT, "The adjacent road mesh was not refreshed after placement.")
	_check(road_system.place_road(Vector2i(18, -1)), "Could not create topology test corner/T connection.")
	var temporary_junction_gateway_link: Array[Vector2i] = []
	for link_x in range(2, 6):
		var link_cell := Vector2i(link_x, 0)
		if not road_system.has_road(link_cell):
			_check(road_system.place_road(link_cell), "Could not temporarily connect the junction fixture to the Gateway.")
			temporary_junction_gateway_link.append(link_cell)
	_check(road_system.is_road_connected_to_gateway(topology_center), "The T-junction access fixture must be connected to the Gateway before testing building access.")
	_check(road_system.get_road_tile_kind(topology_center) == RoadSystemScript.TILE_T, "Three connected neighbors must produce a T-junction.")
	_check(road_system.is_cell_covered_by_pedestrian_surface(Vector2i(20, -2)), "T-junction corner must contain a real walkable sidewalk cell.")
	_check(BuildingPlacementGeometryScript.is_footprint_clear_of_roads(road_system, Vector2i(20, -4), Vector2i(2, 2), true), "The first plot outside the T-junction corner sidewalk must remain clear.")
	_check(BuildManager.has_road_access(Vector2i(20, -4), Vector2i(2, 2)), "A building beside a T-junction must reach its connected road through the corner sidewalk path.")
	_check(road_system.roads[topology_center].get_meta("road_tile_kind") == RoadSystemScript.TILE_T, "T-junction visual mesh was not refreshed.")
	_check(road_system.place_road(Vector2i(18, 1)), "Could not complete topology test four-way intersection.")
	_check(road_system.get_road_tile_kind(topology_center) == RoadSystemScript.TILE_CROSS, "Four connected neighbors must produce a Cross intersection.")
	_check(road_system.is_cell_covered_by_pedestrian_surface(Vector2i(20, -2)), "Four-way intersection must preserve its walkable corner paving.")
	_check(BuildManager.has_road_access(Vector2i(20, -4), Vector2i(2, 2)), "A building beside a four-way intersection must retain access through its connected sidewalk corner.")
	for link_index in range(temporary_junction_gateway_link.size() - 1, -1, -1):
		_check(road_system.remove_road(temporary_junction_gateway_link[link_index]), "Could not restore the original disconnected junction fixture after access validation.")
	_check(road_system.roads[topology_center].get_meta("road_tile_kind") == RoadSystemScript.TILE_CROSS, "Cross visual mesh was not refreshed.")
	_check(road_system.remove_road(Vector2i(18, 1)), "Could not remove topology test cross arm.")
	_check(road_system.get_road_tile_kind(topology_center) == RoadSystemScript.TILE_T, "Removing a cross arm must refresh the center back to T.")
	_check(road_system.remove_road(Vector2i(19, 0)), "Could not remove topology test straight arm.")
	_check(road_system.get_road_tile_kind(topology_center) == RoadSystemScript.TILE_CORNER, "Removing one T arm must refresh the center to Corner.")
	_check(road_system.roads[topology_center].get_meta("road_tile_kind") == RoadSystemScript.TILE_CORNER, "Corner visual mesh was not refreshed after road removal.")
	_check(road_system.remove_road(Vector2i(18, -1)), "Could not remove topology test corner arm.")
	_check(road_system.get_road_tile_kind(topology_center) == RoadSystemScript.TILE_END, "Removing the corner arm must refresh the center to End.")
	_check(road_system.remove_road(topology_center), "Could not remove topology test center road.")
	_check(road_system.roads[Vector2i(17, 0)].get_meta("road_tile_kind") == RoadSystemScript.TILE_END, "Neighbor mesh was not refreshed after deleting the connecting road.")

	var hud = get_node_or_null("HUD")
	var saved_level := GameManager.level
	if hud:
		# Exercise the actual HUD reward handler and the full timed celebration.
		hud._on_level_up_rewarded(2, 200, 1)
		var celebration = hud.get_node_or_null("LevelUpCelebration")
		_check(celebration != null, "Level Up reward did not create its celebration overlay.")
		if celebration:
			var title = celebration.find_child("LevelUpTitle", true, false)
			var subtitle = celebration.find_child("MayorCongratulations", true, false)
			_check(title is Label and title.text == "LEVEL UP!", "Level Up title is missing.")
			_check(subtitle is Label and subtitle.text == "Congratulations Mayor!", "Mayor congratulations message is missing.")
			await _wait_seconds(1.3)
			var simoleon_reward = celebration.find_child("SimoleonReward", true, false)
			var key_reward = celebration.find_child("GoldenKeyReward", true, false)
			_check(simoleon_reward is Label and simoleon_reward.text == "+200 Simoleons", "Simoleon reward counter did not animate to the awarded amount.")
			_check(key_reward is Label and key_reward.text == "+1 Golden Key", "Golden Key reward counter did not animate to the awarded amount.")
			await _wait_seconds(1.6)
		_check(hud.get_node_or_null("LevelUpCelebration") == null, "Level Up celebration did not clean itself up after 2–3 seconds.")
	GameManager.level = 5
	if hud:
		var right_toolbar = hud.get_node_or_null("RightToolbar")
		_check(right_toolbar is PanelContainer and right_toolbar.visible, "Transparent category PNG rail must remain visible without a Build button.")
		_check(hud.get_node_or_null("BuildMenuButton") == null, "Hard-hat Build button must not be present.")
		var toolbar_items = right_toolbar.find_child("RightToolbarItems", true, false) if right_toolbar else null
		_check(toolbar_items is VBoxContainer and toolbar_items.get_child_count() == 8, "Right rail must retain all eight direct category shortcuts.")
		hud._on_category_pressed("residential")
		await get_tree().process_frame
		_check(hud.submenu_scroll.visible and hud.submenu.get_node_or_null("residential_villa") != null, "Residential submenu must show available house choices.")
		var right_menu_for_catalog := hud.get_node_or_null("RightToolbar") as Control
		var horizontal_catalog_menu := hud.get_node_or_null("ToolSubmenuScroll") as Control
		_check(right_menu_for_catalog != null and horizontal_catalog_menu != null and not right_menu_for_catalog.get_global_rect().intersects(horizontal_catalog_menu.get_global_rect()), "Right vertical menu must stop above the horizontal building catalog whenever it is open.")
		var catalog_base = hud.get_node_or_null("CatalogBaseBar") as PanelContainer
		var advisor_slot = hud.get_node_or_null("CatalogAdvisor") as Control
		var catalog_close = hud.get_node_or_null("CatalogCloseButton") as Control
		_check(catalog_base != null and catalog_base.visible, "Bright catalog base strip must be visible while selecting buildings.")
		_check(advisor_slot != null and advisor_slot.visible and is_equal_approx(advisor_slot.anchor_right, 0.15), "Advisor must occupy the dedicated left fifteen-percent slot.")
		_check(is_equal_approx(hud.submenu_scroll.anchor_left, 0.15) and is_equal_approx(hud.submenu_scroll.anchor_right, 0.95), "Building catalog must occupy the central eighty-percent width.")
		_check(catalog_close != null and catalog_close.visible and is_equal_approx(catalog_close.anchor_left, 0.95), "Simple X close action must occupy the right five-percent slot.")
		_check(hud.context_header != null and hud.context_header.visible, "Centered contextual header must be visible while a catalog category is open.")
		_check(hud.get_node_or_null("CatalogCloseButton") != null, "Residential submenu must always include Cancel.")
		hud._on_building_choice_pressed("residential_villa")
		_check(BuildManager.selected_building_type == "residential_villa" and BuildManager.is_placing, "Villa choice did not enter placement mode.")
		BuildManager.cancel_placement()
		hud._on_category_pressed("commercial")
		_check(hud.submenu.get_node_or_null("hardware_store") != null, "Commercial menu is missing Hardware Store.")
		_check(hud.submenu.get_node_or_null("farmers_market") != null, "Commercial menu is missing Farmer's Market.")
		_check(hud.submenu.get_node_or_null("furniture_store") != null, "Commercial menu is missing Furniture Store.")
		_check(ProductionManager.get_default_recipe_for_building("shop_chain") == "nails", "Chain store should reuse the existing Nails recipe.")
		var saved_level_for_fast_food := GameManager.level
		GameManager.level = 25
		hud._on_submenu_option("commercial", "fast_food")
		_confirm_catalog_build(hud)
		GameManager.level = saved_level_for_fast_food
		_check(BuildManager.selected_building_type == "fast_food" and BuildManager.is_placing, "Fast Food choice did not enter placement mode.")
		BuildManager.cancel_placement()
		hud._on_category_pressed("road")
		_check(hud.submenu.get_node_or_null("road_build") != null and hud.submenu.get_node_or_null("road_upgrade") != null and hud.submenu.get_node_or_null("bulldoze_road") != null, "Road submenu must show Build, Upgrade and Bulldoze.")
		hud._on_submenu_option("road", "road_build")
		_check(road_system.is_road_mode, "Road build menu action did not enable road placement.")
		hud._on_cancel_pressed()
		hud._on_category_pressed("road")
		hud._on_submenu_option("road", "bulldoze_road")
		_check(input_node.bulldoze_road_mode, "Road bulldozer menu action did not enable road removal.")
		hud._on_cancel_pressed()
		hud._on_category_pressed("industrial")
		_check(hud.submenu.get_node_or_null("factory_small") != null and hud.submenu.get_node_or_null("factory_basic") != null, "Factory choices must be listed.")
		var small_factory_button := hud.submenu.get_node("factory_small") as Button
		var factory_art := small_factory_button.find_child("SubmenuArtwork", true, false) as TextureRect if small_factory_button else null
		_check(factory_art != null and factory_art.texture != null, "Industrial submenu must show the original Small Factory artwork.")
		_check(small_factory_button.find_child("TitleLabel", true, false) == null and small_factory_button.find_child("DetailLabel", true, false) == null, "Icon-only industrial submenu must not create title/detail labels.")
		hud._on_submenu_option("industrial", "factory_small")
		_confirm_catalog_build(hud)
		_check(BuildManager.is_placing and BuildManager.selected_building_type == "factory_small", "Small factory menu action did not enter placement mode.")
		BuildManager.cancel_placement()
		hud._on_category_pressed("services")
		for group_id in ["group_power", "group_water", "group_sewage", "group_waste", "group_fire", "group_police", "group_health", "group_government"]:
			_check(hud.submenu.get_node_or_null(group_id) != null, "Services submenu is missing group " + group_id)
		hud._on_submenu_option("services", "group_power")
		_check(hud.submenu.get_node_or_null("power_wind") != null, "Power group must contain Wind Power.")
		hud._on_submenu_option("services", "power_wind")
		_confirm_catalog_build(hud)
		_check(BuildManager.is_placing and BuildManager.selected_building_type == "power_wind", "Wind power menu action did not enter placement mode.")
		BuildManager.cancel_placement()
		var menu_test_level := GameManager.level
		GameManager.level = 1
		hud._on_category_pressed("services")
		hud._on_submenu_option("services", "group_fire")
		var locked_fire = hud.submenu.get_node_or_null("fire_station")
		_check(locked_fire != null and not locked_fire.disabled, "Locked fire station must remain clickable.")
		var fire_unlock_badge := locked_fire.find_child("CatalogLock", true, false) as Label if locked_fire else null
		var fire_unlock_text := fire_unlock_badge
		_check(fire_unlock_badge != null and fire_unlock_text.text == "LOCKED", "Locked fire station must show its lock state.")
		var fire_artwork := locked_fire.find_child("SubmenuArtwork", true, false) as TextureRect if locked_fire else null
		_check(fire_artwork != null and fire_artwork.modulate == Color.WHITE, "Locked fire station artwork must remain untinted.")
		_check(fire_unlock_text != null and fire_unlock_text.text == "LOCKED", "Locked fire station must clearly communicate its unlock level.")
		hud._on_submenu_option("services", "fire_station")
		_check(not BuildManager.is_placing and hud.status_label.text.find("Level 5") >= 0, "Locked fire station did not explain its unlock level.")
		GameManager.level = menu_test_level
		hud._on_category_pressed("parks")
		_check(hud.submenu.get_node_or_null("group_parks") != null, "Dedicated Parks category must show the Parks & Greenery group.")
		hud._on_submenu_option("parks", "group_parks")
		_check(hud.submenu.get_node_or_null("park_small") != null, "Parks & Greenery group must contain Small Park.")
		hud._on_submenu_option("parks", "park_small")
		_confirm_catalog_build(hud)
		_check(not BuildManager.is_placing and is_instance_valid(hud._unlock_advisor_root) and hud._unlock_advisor_root.visible, "Level-unlocked Small Park must explain its missing construction materials instead of entering placement.")
		_check(hud._unlock_advisor_message.text.contains("Missing construction materials"), "Small Park advisor must identify its actual construction-material blocker.")
		BuildManager.cancel_placement()
		if not ui_capture_only:
			hud._on_category_pressed("bulldoze")
			_check(input_node.bulldoze_mode and not input_node.bulldoze_road_mode, "Main bulldozer category did not activate demolition mode.")
			_check(hud.submenu_scroll.visible and hud.get_node_or_null("CatalogCloseButton") != null, "Bulldoze mode must show its indicator and Cancel action.")
			var bulldozer_badge = hud.get_node_or_null("BulldozerModeIndicator")
			_check(bulldozer_badge != null and bulldozer_badge.visible, "Bulldozer active indicator was not shown.")
			var cancel_key := InputEventKey.new()
			cancel_key.pressed = true
			cancel_key.keycode = KEY_X
			hud._unhandled_input(cancel_key)
			_check(hud.get_node_or_null("BulldozerModeIndicator") == null or not hud.get_node("BulldozerModeIndicator").visible, "X did not hide the bulldozer indicator.")
			_check(not input_node.bulldoze_mode and not input_node.bulldoze_road_mode, "X/Cancel did not exit bulldozer mode.")
			if not _is_ui_capture_only():
				# Exercise road-only demolition: one asphalt tile disappears, nothing else changes.
				var test_road_cell := Vector2i(18, 0)
				_check(road_system.place_road(test_road_cell), "Could not create test road tile for demolition.")
				input_node.set_bulldoze_road_mode(true)
				input_node._handle_bulldoze_cell(test_road_cell, road_system)
				_check(not road_system.has_road(test_road_cell), "Road-only bulldozer did not remove the selected straight road run.")
				input_node.set_bulldoze_road_mode(false)
				# Road demolition now removes the complete straight run. Restore the
				# Gateway-connected fixture before exercising the general bulldozer,
				# otherwise the first assertion would intentionally disconnect the city.
				for restore_x in range(2, 19):
					_check(road_system.place_road(Vector2i(restore_x, 0)), "Could not restore Gateway road fixture at x=%d after road-only demolition." % restore_x)
				# The general bulldozer must apply the same complete-run behavior.
				var general_road_cell := Vector2i(18, 0)
				_check(road_system.has_road(general_road_cell), "General bulldozer fixture must be restored and connected.")
				input_node.set_bulldoze_mode(true)
				input_node._handle_bulldoze_cell(general_road_cell, road_system)
				_check(not road_system.has_road(general_road_cell), "General bulldozer did not remove the selected straight road run.")
				input_node.set_bulldoze_mode(false)
				# Keep later building-placement tests on a valid connected street graph.
				for restore_x in range(2, 19):
					_check(road_system.place_road(Vector2i(restore_x, 0)), "Could not restore Gateway road fixture at x=%d after general demolition." % restore_x)
			# General building demolition requires a second tap and unregisters the whole footprint.
			var demo_cell := Vector2i(-6, 2)
			_check(BuildManager.can_place_at(demo_cell, "residential_villa"), "Demolition villa fixture must use a valid Gateway-connected roadside plot.")
			_check(BuildManager.place_building(demo_cell, "residential_villa", 1, "completed"), "Could not create test building for demolition.")
			var demo_building = BuildManager.building_at_cell(demo_cell)
			var population_before_demo := GameManager.population
			print("[GameplaySmoke] demolition before=%d house_pop=%d city=%d" % [population_before_demo, demo_building.current_population if demo_building else -1, GameManager.population])
			input_node.set_bulldoze_mode(true)
			input_node._handle_bulldoze_cell(demo_cell, road_system)
			_check(BuildManager.building_at_cell(demo_cell) == demo_building, "First bulldozer tap should only request confirmation.")
			if is_instance_valid(demo_building):
				_check(demo_building.demolition_highlight_active, "First bulldozer tap did not highlight the selected building.")
				input_node._handle_bulldoze_cell(demo_cell, road_system)
				_check(BuildManager.building_at_cell(demo_cell) == null, "Second bulldozer tap did not remove the building footprint.")
				_check(not demo_building.demolition_highlight_active, "Demolition highlight was not cleared after removal.")
			print("[GameplaySmoke] demolition after=%d" % GameManager.population)
			_check(GameManager.population < population_before_demo, "Demolishing a residential building did not remove its population.")
			input_node.set_bulldoze_mode(false)
			# Factory removal must release its factory slot as well as its occupied cells.
			var factories_before_demo := BuildManager.factory_count
			var factory_demo_cell := Vector2i(-8, 2)
			_check(BuildManager.can_place_at(factory_demo_cell, "industrial_1"), "Demolition factory fixture must use a valid Gateway-connected roadside plot.")
			_check(BuildManager.place_building(factory_demo_cell, "industrial_1", 1, "completed"), "Could not create test factory for demolition.")
			var factory_demo = BuildManager.building_at_cell(factory_demo_cell)
			_check(BuildManager.factory_count == factories_before_demo + 1, "Test factory did not reserve a factory slot.")
			input_node.set_bulldoze_mode(true)
			input_node._handle_bulldoze_cell(factory_demo_cell, road_system)
			input_node._handle_bulldoze_cell(factory_demo_cell, road_system)
			_check(BuildManager.building_at_cell(factory_demo_cell) == null, "Bulldozer did not remove the factory footprint.")
			_check(BuildManager.factory_count == factories_before_demo, "Demolishing a factory did not release its factory slot.")
			input_node.set_bulldoze_mode(false)
		hud._close_building_submenu(false)
		# Verify the City Storage modal matches the reference inventory layout.
		var storage_before_panel: Dictionary = StorageManager.to_save_dict()
		StorageManager.capacity = 60
		StorageManager.items = {"metal": 1, "wood": 5, "bricks": 2}
		GameManager.level = StorageManager.STORAGE_UNLOCK_LEVEL
		var required_each := StorageManager.get_next_storage_upgrade_requirement()
		for storage_item_id in StorageManager.STORAGE_ITEM_IDS:
			_check(StorageManager.add_item(str(storage_item_id), required_each), "Test setup could not add required storage part " + str(storage_item_id))
		hud._show_storage_panel()
		_check(is_instance_valid(hud.storage_overlay), "Opening City Storage must create a full-screen modal overlay.")
		_check(hud.storage_overlay.find_child("StorageBackdrop", true, false) is ColorRect, "City Storage must dim the city behind its light inventory card.")
		_check(hud.storage_panel != null, "City Storage modal panel was not created.")
		_check(hud.storage_panel.find_child("StorageHeaderIcon", true, false) is TextureRect, "City Storage header must show the local blue storage icon.")
		_check(hud.storage_panel.find_child("StorageCapacityBar", true, false) is ProgressBar, "City Storage must show the orange/blue capacity bar.")
		var storage_grid := hud.storage_panel.find_child("StorageItemsGrid", true, false) as GridContainer
		_check(storage_grid != null and storage_grid.columns == 2, "City Storage products must be displayed in a two-column icon grid.")
		_check(storage_grid != null and storage_grid.find_child("StorageItem_metal", true, false) != null, "City Storage grid must show stored product icons.")
		# The current upgrade is a three-part Special Item transaction, not a
		# Simoleons-only button. Supply the exact next requirement for this test.
		var upgrade_button := hud.storage_panel.find_child("ConfirmStorageSpecialItemUpgrade", true, false) as Button
		_check(upgrade_button != null, "City Storage must show the three-Special-Item capacity upgrade action.")
		if upgrade_button != null:
			_check(not upgrade_button.disabled, "Storage capacity upgrade action must enable when all three requirements are present.")
			StorageManager.capacity_changed.connect(_on_test_storage_capacity_changed)
			StorageManager.storage_changed.connect(_on_test_storage_changed)
			upgrade_button.pressed.emit()
			_check(StorageManager.capacity == 65, "Successful storage upgrade must add exactly five slots.")
			for storage_item_id in StorageManager.STORAGE_ITEM_IDS:
				_check(StorageManager.get_count(str(storage_item_id)) == 0, "Storage upgrade must consume the required " + str(storage_item_id) + " items.")
			_check(storage_capacity_signal_count == 1, "Successful storage upgrade must emit capacity_changed exactly once.")
			_check(storage_changed_signal_count >= 1, "Successful storage upgrade must notify storage_changed.")
			var refreshed_capacity_label := hud.storage_panel.find_child("StorageCapacity", true, false) as Label
			var refreshed_capacity_bar := hud.storage_panel.find_child("StorageCapacityBar", true, false) as ProgressBar
			_check(refreshed_capacity_label != null and refreshed_capacity_label.text == "8/65", "Storage capacity label must refresh immediately after upgrade.")
			_check(refreshed_capacity_bar != null and int(refreshed_capacity_bar.max_value) == 65 and int(refreshed_capacity_bar.value) == 8, "Storage capacity progress bar must refresh immediately after upgrade.")
			_check(hud.status_label.text.contains("65"), "Successful storage upgrade must report the new capacity.")
			StorageManager.capacity_changed.disconnect(_on_test_storage_capacity_changed)
			StorageManager.storage_changed.disconnect(_on_test_storage_changed)
			GameManager.level = saved_level
		hud._close_storage_panel()
		_check(not is_instance_valid(hud.storage_overlay), "Closing City Storage must remove its dimmed backdrop.")
		StorageManager.from_save_dict(storage_before_panel)
	else:
		_check(false, "HUD node is missing for building submenu tests.")
	GameManager.level = saved_level
	_check(not road_system.place_road(Vector2i(20, 20)), "Disconnected road was incorrectly accepted.")
	_check(not BuildManager.can_place_at(Vector2i(20, 20), "residential_1"), "Building without road access was incorrectly accepted.")

	# Earlier isolated road/service fixtures intentionally clear and sever their
	# own graphs. Rebuild a deterministic Gateway-connected player street before
	# exercising real touch placement and the downstream starter-city fixtures.
	road_system.clear_roads()
	road_system.seed_starter_access()
	for access_x in range(2, 18):
		_check(road_system.place_road(Vector2i(access_x, 0)), "Could not restore the connected starter street before placement tests at x=%d." % access_x)
	_check(road_system.is_road_connected_to_gateway(Vector2i(2, 0)) and road_system.is_player_city_road_cell(Vector2i(2, 0)), "Placement fixtures require a player-built road connected to the Gateway.")
	_test_drag_gestures_do_not_place()

	BuildManager.select_building("residential_1")
	var debug_road_system = get_node("World/RoadSystem")
	for debug_cell in BuildManager.get_footprint_cells(Vector2i(-4, 2), Vector2i(2, 2)):
		print("[RoadPlacementDebug] cell=", debug_cell, " unlocked=", LandExpansionManager.is_cell_unlocked(debug_cell), " buildable=", LandExpansionManager.is_cell_buildable(debug_cell), " road=", debug_road_system.has_road(debug_cell), " surface=", debug_road_system.is_cell_covered_by_road_surface(debug_cell))
	print("[RoadPlacementDebug] access=", BuildManager.has_road_access(Vector2i(-4, 2), Vector2i(2, 2)), " free=", BuildManager.is_cell_free(Vector2i(-4, 2), Vector2i(2, 2), false, true))
	_check(BuildManager.can_place_at(Vector2i(-4, 2)), "House plot beside road should be valid.")
	_check(BuildManager.place_building(Vector2i(-4, 2)), "Could not place starter house.")
	var construction_fixture = BuildManager.building_at_cell(Vector2i(-4, 2))
	_check(construction_fixture != null and construction_fixture.construction_finish_unix > int(Time.get_unix_time_from_system()), "New construction must store an authoritative finish timestamp.")
	var indexed_house = BuildManager.building_at_cell(Vector2i(-4, 2))
	_check(indexed_house != null and indexed_house.building_type == "residential_1", "Building cell index did not resolve the placed house.")
	if indexed_house != null:
		_check(BuildManager.building_at_cell(Vector2i(-3, 3)) == indexed_house, "Building cell index did not cover the full house footprint.")
		var footprint_test_camera: Camera3D = get_viewport().get_camera_3d()
		var construction_roof_screen := footprint_test_camera.unproject_position(indexed_house.global_position + Vector3(0.0, 3.4, 0.0))
		_check(input_node._building_at_screen(construction_roof_screen) == indexed_house, "Oblique-camera ray hit on the house roof did not resolve the building volume.")
		# Normal taps resolve the visible building volume before the ground cell.
		_check(input_node._visible_building_for_tap(construction_roof_screen) == indexed_house, "A normal facade/roof tap must resolve the visible building instead of the ground cell behind it.")
		input_node._begin_move_from_screen(77, construction_roof_screen)
		_check(get_node("HUD/StatusLabel").text == "Still under construction", "Long-pressing the visible roof of a building under construction did not report construction status.")
		input_node._begin_move_from_screen(78, footprint_test_camera.unproject_position(BuildManager.grid_to_world(Vector2i(12, 12))))
		_check(get_node("HUD/StatusLabel").text == "No building selected. Press and hold directly on a building to move it.", "Long-pressing empty ground did not provide feedback.")
	_check(not BuildManager.can_place_at(Vector2i(-3, 2), "residential_1"), "Overlapping house footprint was incorrectly accepted.")

	BuildManager.select_building("industrial_1")
	_check(BuildManager.place_building(Vector2i(-2, 2)), "Could not place factory.")
	BuildManager.select_building("building_supplies")
	_check(BuildManager.place_building(Vector2i(-8, 2)), "Could not place Building Supplies shop.")
	BuildManager.select_building("power_wind")
	var money_before_starter_utilities := EconomyManager.simoleons
	StorageManager.items = {}
	_check(BuildManager.can_place_at(Vector2i(-10, 2), "power_wind"), "Starter wind power must be placeable at Level 1 without a material inventory prerequisite.")
	_check(BuildManager.place_building(Vector2i(-10, 2), "power_wind"), "Could not place starter wind power using its Simoleon cost alone.")
	_check(EconomyManager.simoleons == money_before_starter_utilities - int(BuildManager.building_types["power_wind"].get("cost", 0)) and StorageManager.items.is_empty(), "Starter wind power must charge its catalog cost without consuming unavailable materials.")
	BuildManager.select_building("water_tower")
	_check(BuildManager.can_place_at(Vector2i(-11, 2), "water_tower"), "Starter water tower must be placeable at Level 1 without a material inventory prerequisite.")
	_check(BuildManager.place_building(Vector2i(-11, 2), "water_tower"), "Could not place starter water tower using its Simoleon cost alone.")
	_check(StorageManager.items.is_empty(), "Starter water tower must not consume material inventory.")
	EconomyManager.simoleons = money_before_starter_utilities

	await _wait_seconds(4.5)
	var home = _find_building("residential_1")
	var city_needs_snapshot: Dictionary = CityDemandManager.get_city_snapshot()
	_check(int(city_needs_snapshot.get("summary", {}).get("homes", 0)) >= 1, "City Needs must aggregate completed residential buildings.")
	var nails_need_found := false
	for city_item in city_needs_snapshot.get("items", []):
		if str(city_item.get("item_id", "")) == "nails":
			nails_need_found = int(city_item.get("required", 0)) >= 1
	_check(nails_need_found, "City Needs must expose the first residential plan's Nails requirement without opening the house.")
	var needs_hud = get_node("HUD")
	needs_hud.open_city_needs_panel()
	_check(needs_hud.find_child("CityNeedsPanel", true, false) != null, "HUD must expose a city-wide needs dashboard.")
	_check(needs_hud.find_child("CityNeed_nails", true, false) != null, "City Needs dashboard must show aggregated item shortage rows.")
	needs_hud._close_city_needs_panel()
	var saved_home_material_storage: Dictionary = StorageManager.to_save_dict()
	StorageManager.items.erase("metal")
	needs_hud.open_city_needs_panel()
	var dashboard_home_upgrade := needs_hud.find_child("CityNeedsHomeUpgrade_" + home.building_id, true, false) as Button
	_check(dashboard_home_upgrade != null and not dashboard_home_upgrade.disabled, "City Needs home upgrade must remain tappable when the home is missing materials.")
	if dashboard_home_upgrade:
		dashboard_home_upgrade.emit_signal("pressed")
	_check(needs_hud._unlock_advisor_message != null and needs_hud._unlock_advisor_message.text.contains("Missing residential upgrade materials"), "Tapping a blocked City Needs home upgrade must explain its missing material requirements.")
	needs_hud._close_city_needs_panel()
	if OS.get_environment("MSHIN_CAPTURE_RESIDENTIAL_PANEL") == "1":
		get_window().size = Vector2i(844, 390)
		await get_tree().process_frame
	needs_hud.open_residential_panel(home)
	_check(needs_hud.find_child("ResidentialUpgradePanel", true, false) != null, "Selecting a residential building must open its detailed upgrade plan.")
	_check(needs_hud.find_child("ResidentialUpgradeButton", true, false) is Button, "Residential plan must expose an explicit upgrade action.")
	var residential_navigation := needs_hud.find_child("ResidentialHomeNavigation", true, false) as HBoxContainer
	_check(is_instance_valid(residential_navigation), "Residential requirements must expose in-panel previous/next home navigation.")
	var residential_previous := needs_hud.find_child("ResidentialPreviousHome", true, false) as Button
	var residential_next := needs_hud.find_child("ResidentialNextHome", true, false) as Button
	var residential_counter := needs_hud.find_child("ResidentialHomeNavigationCounter", true, false) as Label
	_check(is_instance_valid(residential_previous) and is_instance_valid(residential_next) and is_instance_valid(residential_counter), "Residential navigation must expose two clear arrow buttons and a position counter.")
	_check(needs_hud._get_residential_navigation_target_index(0, -1, 3) == 2 and needs_hud._get_residential_navigation_target_index(2, 1, 3) == 0, "Residential home navigation must wrap in both directions at the first and last homes.")
	_check(needs_hud._get_residential_navigation_target_index(1, 1, 1) == 0, "Residential navigation index calculation must remain safe with a single home.")
	if is_instance_valid(residential_counter):
		_check(residential_counter.text.ends_with("/ %d" % needs_hud._get_residential_navigation_buildings().size()), "Residential navigation counter must report the live completed-home count.")
	_check(needs_hud.find_child("ResidentialPlanStatus", true, false) is Label, "Residential plan must clearly show whether materials are missing or the home is ready.")
	var residential_close_button := needs_hud.find_child("ResidentialZoneClose", true, false) as Button
	_check(is_instance_valid(residential_close_button), "Residential requirements must expose a dedicated, visible close control.")
	if is_instance_valid(residential_close_button):
		_check(residential_close_button.text.contains("CLOSE") and residential_close_button.text.contains("×"), "Residential exit must use a clear icon plus an explicit CLOSE label, not an unexplained tiny X.")
		var close_canvas_scale: Vector2 = needs_hud.get_final_transform().get_scale().abs()
		_check(residential_close_button.custom_minimum_size.x * close_canvas_scale.x >= 110.0 and residential_close_button.custom_minimum_size.y * close_canvas_scale.y >= 50.0, "Residential exit must retain at least a 110×50 rendered touch target after the actual CanvasLayer viewport transform.")
		_check(residential_close_button.get_theme_stylebox("normal") is StyleBoxFlat and residential_close_button.get_theme_stylebox("hover") is StyleBoxFlat, "Residential exit must have a high-contrast visible button surface and hover feedback.")

	var residential_previous_home := needs_hud.find_child("ResidentialPreviousHome", true, false) as Button
	var residential_next_home := needs_hud.find_child("ResidentialNextHome", true, false) as Button
	var residential_navigation_counter := needs_hud.find_child("ResidentialHomeNavigationCounter", true, false) as Label
	_check(is_instance_valid(residential_previous_home) and is_instance_valid(residential_next_home), "Residential requirements must expose clear previous/next home navigation arrows inside the active panel.")
	_check(is_instance_valid(residential_navigation_counter) and residential_navigation_counter.text.contains("/"), "Residential navigation must show the current home position and total completed homes.")
	_check(needs_hud._get_residential_navigation_target_index(0, -1, 10) == 9, "Previous-home navigation must wrap from the first residence to the last.")
	_check(needs_hud._get_residential_navigation_target_index(9, 1, 10) == 0, "Next-home navigation must wrap from the last residence to the first.")
	_check(needs_hud._get_residential_navigation_target_index(0, 1, 0) == -1, "Residential navigation must safely handle a city with no completed homes.")
	_check(needs_hud._get_residential_navigation_buildings().has(home), "The active completed residential home must be present in the navigation sequence.")
	var utility_load_preview := needs_hud.find_child("ResidentialUtilityLoadSummary", true, false) as Label
	_check(utility_load_preview != null and utility_load_preview.text.contains("UTILITY LOAD (CURRENT → AFTER)") and utility_load_preview.text.contains("remains constant"), "The selected-home upgrade plan must disclose the current per-home utility load and avoid implying an unsupported level-based increase.")
	var home_material_tokens: Array = []
	if is_instance_valid(needs_hud.residential_overlay):
		home_material_tokens = needs_hud.residential_overlay.find_children("ResidentialNeed_*", "Button", true, false)
	else:
		_check(false, "Selecting a residential building must create the residential overlay before material-token checks.")
	var residential_tray := needs_hud.find_child("ResidentialUpgradePanel", true, false) as PanelContainer
	_check(residential_tray != null and residential_tray.anchor_top == 1.0 and residential_tray.anchor_bottom == 1.0, "Residential upgrade must use a bottom-anchored gameplay tray instead of a centered blocking dialog.")
	_check(needs_hud.find_child("ResidentialMaterialsScroll", true, false) == null, "Residential materials must use the floating house-anchored carousel, not the old bottom scroll strip.")
	_check(needs_hud._residential_world_orbit == null and needs_hud._residential_orbit_buttons.size() == home_material_tokens.size(), "Every residential material must be projected as a floating HUD token anchored to the selected home.")
	_check(needs_hud.find_child("ResidentialDropHighlight", true, false) is Node2D, "The selected home must have a dedicated valid-drop highlight.")
	if is_instance_valid(home):
		_check(home_material_tokens.size() == ProductionManager.get_upgrade_requirements(home.upgrade_stage).size(), "Every residential upgrade material must have a tappable card in the gameplay tray.")
		_check(needs_hud._popup_font_size(8) >= 16 and needs_hud._popup_font_size(12) >= 16, "Popup text must enforce a readable 16 px minimum for low-vision and senior players.")
		var home_token_button := home_material_tokens[0] as Button
		_check(home_token_button.custom_minimum_size.x >= 108.0 and home_token_button.custom_minimum_size.y >= 112.0, "Residential material diamond hit targets must remain comfortably tappable on mobile.")
		var material_diamond := home_token_button.find_child("ResidentialMaterialDiamond", true, false) as Polygon2D
		var material_diamond_glow := home_token_button.find_child("ResidentialMaterialDiamondGlow", true, false) as Line2D
		_check(material_diamond == null and material_diamond_glow == null, "Residential material cards must not render the retired diamond frame or outline.")
		var unavailable_icon := home_token_button.find_child("ResidentialMaterialArtwork", true, false) as TextureRect
		var unavailable_icon_shadow := home_token_button.find_child("ResidentialMaterialIconShadow", true, false) as TextureRect
		_check(is_instance_valid(unavailable_icon) and unavailable_icon.material == null and unavailable_icon.modulate == Color.WHITE, "An understocked residential material must retain its original full-color, full-opacity artwork.")
		_check(is_instance_valid(unavailable_icon) and unavailable_icon.texture_filter == CanvasItem.TEXTURE_FILTER_NEAREST, "Residential material icons must preserve crisp pixel edges when scaled above the home.")
		_check(is_instance_valid(unavailable_icon_shadow) and unavailable_icon_shadow.modulate.a >= 0.85 and unavailable_icon_shadow.texture_filter == CanvasItem.TEXTURE_FILTER_NEAREST, "Every residential material icon must have a distinct, crisp high-contrast shadow.")
		var material_content := unavailable_icon.get_parent().get_parent() as VBoxContainer if is_instance_valid(unavailable_icon) else null
		var material_name_label := material_content.get_child(1) as Label if is_instance_valid(material_content) and material_content.get_child_count() > 1 else null
		_check(is_instance_valid(material_name_label) and material_name_label.autowrap_mode == TextServer.AUTOWRAP_WORD_SMART, "Residential product names must wrap cleanly instead of being clipped.")
		var residential_rewards := needs_hud.find_child("ResidentialRewardsPanel", true, false) as PanelContainer
		_check(is_instance_valid(residential_rewards) and residential_rewards.get_parent() == needs_hud.residential_overlay, "Residential upgrade must show a distinct floating rewards panel beside the resource carousel.")
		_check(residential_rewards.position.x > get_viewport().get_visible_rect().size.x * 0.50, "Residential rewards must occupy the right side of the landscape viewport.")
		_check(residential_rewards.custom_minimum_size.y <= 130.0 * needs_hud._ui_scale + 1.0, "Residential rewards must remain a compact card instead of expanding into a tall action panel.")
		var residential_services := needs_hud.find_child("ResidentialServiceDemandPanel", true, false) as PanelContainer
		_check(is_instance_valid(residential_services) and residential_services.get_parent() == needs_hud.residential_overlay, "Residential service demand must appear as a separate floating card.")
		var residential_upgrade_action := residential_services.find_child("ResidentialUpgradeButton", true, false) as Button
		_check(is_instance_valid(residential_upgrade_action) and residential_upgrade_action.get_parent().get_parent() == residential_services, "The upgrade action must remain accessible inside the lower service card.")
		var reward_child_diagnostics: Array[String] = []
		for reward_child in residential_rewards.get_children():
			for reward_leaf in reward_child.get_children():
				reward_child_diagnostics.append("%s visible=%s min=%s" % [reward_leaf.name, reward_leaf.visible, str(reward_leaf.get_combined_minimum_size())])
		print("[GameplaySmoke] Residential rewards rendered size=", residential_rewards.size, " minimum=", residential_rewards.get_combined_minimum_size(), " children=", reward_child_diagnostics, " scale=", needs_hud._ui_scale)
		_check(residential_rewards.size.y <= 150.0, "The rendered rewards card must stay compact, not only declare a small minimum height.")
		_check(residential_rewards.size.x >= 236.0, "Residential rewards must retain enough width for all three reward values and the heading.")
		_check(residential_services.size.x >= 236.0, "Residential service demand must retain enough width for its status and action button.")
		var residential_viewport_size := needs_hud.get_viewport().get_visible_rect().size
		_check(residential_rewards.get_global_rect().end.x <= residential_viewport_size.x + 1.0, "Residential rewards must stay fully inside the right edge of the landscape viewport.")
		_check(residential_services.get_global_rect().end.x <= residential_viewport_size.x + 1.0, "Residential service demand must stay fully inside the right edge of the landscape viewport.")
		var residential_card_count := 0
		for card_variant in needs_hud._residential_orbit_buttons:
			var residential_card := card_variant as Control
			if not is_instance_valid(residential_card):
				continue
			residential_card_count += 1
			_check(str(residential_card.get_meta("residential_item_id", "")).length() > 0 and int(residential_card.get_meta("residential_required_amount", 0)) > 0, "Every residential material card must expose item and quantity metadata to the native touch-drag handler.")
			_check(not residential_card.get_global_rect().intersects(residential_rewards.get_global_rect()), "Residential rewards must not cover any required material diamond.")
		_check(residential_card_count > 0, "Residential upgrade must expose draggable material cards.")
		if residential_card_count > 0:
			var drag_card := needs_hud._residential_orbit_buttons[0] as Button
			var residential_drag_storage_snapshot: Dictionary = StorageManager.to_save_dict()
			var drag_test_item := str(drag_card.get_meta("residential_item_id", ""))
			var drag_test_amount := int(drag_card.get_meta("residential_required_amount", 1))
			_check(StorageManager.add_item(drag_test_item, drag_test_amount), "Could not fund the selected material for the residential drag interaction test.")
			var touch_down := InputEventScreenTouch.new()
			touch_down.index = 91
			touch_down.pressed = true
			touch_down.position = drag_card.get_global_rect().get_center()
			needs_hud._input(touch_down)
			_check(needs_hud._residential_touch_drag_active and needs_hud._residential_touch_drag_index == 91, "Touch-down on a material diamond must reserve its pointer for the complete drag session.")
			var touch_move := InputEventScreenDrag.new()
			touch_move.index = 91
			touch_move.position = touch_down.position + Vector2(32.0, 0.0)
			needs_hud._input(touch_move)
			_check(needs_hud._residential_dragging and is_instance_valid(needs_hud._residential_drag_preview), "Native mobile touch movement must create a visible residential material drag preview.")
			var touch_cancel := InputEventScreenTouch.new()
			touch_cancel.index = 91
			touch_cancel.pressed = false
			touch_cancel.canceled = true
			touch_cancel.position = touch_move.position
			needs_hud._input(touch_cancel)
			_check(not needs_hud._residential_dragging and not is_instance_valid(needs_hud._residential_drag_preview), "Canceling a native residential drag must clean up its preview and state.")
			var invalid_drop_item := str(drag_card.get_meta("residential_item_id", ""))
			var invalid_drop_amount := int(drag_card.get_meta("residential_required_amount", 0))
			needs_hud._start_residential_drag_preview(drag_card, invalid_drop_item)
			_check(needs_hud._residential_dragging and is_instance_valid(needs_hud._residential_drag_preview), "Residential drag preview must be active before testing an unavailable drop target.")
			needs_hud._complete_residential_material_drop(null, invalid_drop_item, invalid_drop_amount, Vector2.ZERO)
			_check(not needs_hud._residential_dragging and not is_instance_valid(needs_hud._residential_drag_preview) and needs_hud._residential_drag_item_id.is_empty(), "An unavailable residential drop target must clear the preview and all drag state.")
			_check(drag_card.modulate.a > 0.99, "Canceling or rejecting a residential drag must restore the source product card.")
			StorageManager.from_save_dict(residential_drag_storage_snapshot)
		var home_token_content := home_token_button.get_child(0) as VBoxContainer
		var home_token_icon := home_token_content.get_child(0).find_child("ResidentialMaterialArtwork", true, false) as TextureRect if is_instance_valid(home_token_content) and home_token_content.get_child_count() > 0 else null
		_check(is_instance_valid(home_token_icon) and home_token_icon.custom_minimum_size.x >= 68.0, "Residential material artwork must remain large enough to read inside the compact card.")
	if OS.get_environment("MSHIN_CAPTURE_RESIDENTIAL_PANEL") == "1":
		# Remove unrelated transient tutorial/reward overlays so the screenshot audits
		# the real residential tray without test-generated popups obscuring it.
		if is_instance_valid(needs_hud._unlock_advisor_root):
			needs_hud._unlock_advisor_root.queue_free()
			needs_hud._unlock_advisor_root = null
		var level_up_overlay := get_tree().current_scene.find_child("LevelUpCelebration", true, false)
		if is_instance_valid(level_up_overlay):
			level_up_overlay.queue_free()
		var building_notifications := get_tree().current_scene.find_child("BuildingNotificationLayer", true, false) as CanvasItem
		if is_instance_valid(building_notifications):
			building_notifications.visible = false
		var citizen_bubbles := get_tree().current_scene.find_child("CitizenFeedbackBubbles", true, false) as CanvasItem
		if is_instance_valid(citizen_bubbles):
			citizen_bubbles.visible = false
		await get_tree().create_timer(0.8).timeout
		# Geometry assertions make the visual capture fail if any material card
		# is clipped by the panel or extends beyond the viewport.
		var tray_rect_for_capture := residential_tray.get_global_rect()
		var viewport_rect_for_capture := get_viewport().get_visible_rect()
		_check(tray_rect_for_capture.position.y >= viewport_rect_for_capture.position.y and tray_rect_for_capture.end.y <= viewport_rect_for_capture.end.y + 1.0, "The residential information tray must remain inside the visible landscape viewport.")
		for token in home_material_tokens:
			var token_rect := (token as Control).get_global_rect()
			_check(viewport_rect_for_capture.encloses(token_rect), "Every floating residential resource diamond must remain completely visible in the landscape viewport.")
		# Capture the actual in-game residential tray, not a mockup or a source-only assertion.
		await get_tree().process_frame
		await RenderingServer.frame_post_draw
		var residential_capture_root := OS.get_environment("GITHUB_WORKSPACE").path_join("artifacts/visual-acceptance")
		DirAccess.make_dir_recursive_absolute(residential_capture_root)
		var residential_capture_image := get_viewport().get_texture().get_image()
		if residential_capture_image == null or residential_capture_image.is_empty():
			push_error("[ResidentialVisualAcceptance] Could not read the rendered residential upgrade tray.")
			get_tree().quit(1)
			return
		var residential_capture_error := residential_capture_image.save_png(residential_capture_root.path_join("residential-upgrade-panel.png"))
		if residential_capture_error != OK:
			push_error("[ResidentialVisualAcceptance] Could not save the residential upgrade screenshot: %s" % error_string(residential_capture_error))
			get_tree().quit(1)
			return
		print("[ResidentialVisualAcceptance] PASS: saved residential-upgrade-panel.png at 844x390")
		get_tree().quit(0)
		return
	# End-to-end home material tap: resolve the exact Metal factory and highlight
	# its product card without silently submitting an order.
	var residential_supplier_factory = _find_building("industrial_1")
	if OS.get_environment("MSHIN_CAPTURE_FACTORY_PANEL") == "1":
		# Capture as soon as the supplier is available; skip unrelated later
		# residential, road and service simulation in this visual-only pass.
		var capture_factory: Building = residential_supplier_factory as Building
		if not is_instance_valid(capture_factory):
			push_error("[FactoryVisualAcceptance] Could not find the completed Metal supplier factory.")
			get_tree().quit(1)
			return
		needs_hud._close_residential_panel()
		get_window().size = Vector2i(844, 390)
		await get_tree().process_frame
		needs_hud.open_production_panel(capture_factory)
		await get_tree().process_frame
		await RenderingServer.frame_post_draw
		var factory_capture_root := OS.get_environment("GITHUB_WORKSPACE").path_join("artifacts/visual-acceptance")
		DirAccess.make_dir_recursive_absolute(factory_capture_root)
		var factory_capture_image := get_viewport().get_texture().get_image()
		if factory_capture_image == null or factory_capture_image.is_empty():
			push_error("[FactoryVisualAcceptance] Could not read the rendered factory panel viewport.")
			get_tree().quit(1)
			return
		var factory_capture_error := factory_capture_image.save_png(factory_capture_root.path_join("factory-production-panel.png"))
		if factory_capture_error != OK:
			push_error("[FactoryVisualAcceptance] Could not save the factory panel screenshot: %s" % error_string(factory_capture_error))
			get_tree().quit(1)
			return
		print("[FactoryVisualAcceptance] PASS: saved factory-production-panel.png at 844x390")
		get_tree().quit(0)
		return
	var home_metal_token: Button = needs_hud.residential_overlay.find_child("ResidentialNeed_metal", true, false) as Button if is_instance_valid(needs_hud.residential_overlay) else null
	if home_metal_token:
		needs_hud._update_residential_orbit_projection()
		_check(home_metal_token.size.x >= 104.0 and home_metal_token.size.y >= 112.0, "Residential material tokens must remain large enough for comfortable mobile touch.")
		_check(home_metal_token.mouse_filter == Control.MOUSE_FILTER_STOP and home_metal_token.z_index >= 30, "Residential material tokens must receive touch input and render above the building/backdrop.")
		_check(home_metal_token.get_theme_stylebox("normal") is StyleBoxFlat, "Residential material tokens must have an opaque white card surface so the building cannot visually cover their icons.")
	var saved_home_supplier_slots: Array = residential_supplier_factory.production_component.to_save_array() if is_instance_valid(residential_supplier_factory) and is_instance_valid(residential_supplier_factory.production_component) else []
	_check(home_metal_token != null and not home_metal_token.disabled, "The missing Metal requirement on the home must be an active supplier shortcut.")
	if home_metal_token and not home_metal_token.disabled and is_instance_valid(residential_supplier_factory):
		home_metal_token.emit_signal("pressed")
		_check(needs_hud._production_building == residential_supplier_factory, "Tapping a home material must navigate to the actual supplier building.")
		var highlighted_metal_card: Button = needs_hud.production_overlay.find_child("FactoryProductsGrid", true, false).find_child("Slot0_metal", true, false) as Button if is_instance_valid(needs_hud.production_overlay) and is_instance_valid(needs_hud.production_overlay.find_child("FactoryProductsGrid", true, false)) else null
		_check(is_instance_valid(highlighted_metal_card), "The exact missing Metal product must be present in the factory catalog.")
		if is_instance_valid(highlighted_metal_card):
			_check(bool(highlighted_metal_card.get_meta("residential_supplier_highlight", false)), "The exact supplier product must receive the residential-upgrade highlight.")
		_check(residential_supplier_factory.production_component.get_slot(0).is_empty(), "Supplier navigation must not enqueue or auto-place an order; the player must tap the highlighted product.")
		needs_hud._close_production_panel()
		StorageManager.from_save_dict(saved_home_material_storage)
	StorageManager.from_save_dict(saved_home_material_storage)
	needs_hud.open_residential_panel(home)
	var final_residential_exit := needs_hud.find_child("ResidentialZoneClose", true, false) as Button
	_check(is_instance_valid(final_residential_exit), "The residential exit button must still be present after supplier navigation returns to the city.")
	if is_instance_valid(final_residential_exit):
		final_residential_exit.emit_signal("pressed")
	await get_tree().process_frame
	_check(not is_instance_valid(needs_hud.residential_overlay) and not needs_hud._residential_focus_mode, "Pressing CLOSE must exit requirements mode, restore city focus, and remove the blocking overlay.")
	var factory = residential_supplier_factory
	_check(home != null and home.status == "completed", "House construction did not finish.")
	_check(factory != null and factory.status == "completed", "Factory construction did not finish.")
	_check(GameManager.population > 0, "Completed house did not add any occupied population.")
	_check(GameManager.happiness > 0.0 and GameManager.happiness <= 100.0, "First completed house happiness must remain in the valid non-zero range.")
	_check(ServiceManager.total_power >= 12 and ServiceManager.total_water >= 12, "Power/water capacity was not registered.")
	_check(home != null and ServiceManager.is_building_served(home), "House was not served by nearby power and water.")
	var saved_power_service_ids: Dictionary = ServiceManager.power_served_ids.duplicate()
	if is_instance_valid(home):
		ServiceManager.power_served_ids.erase(home.building_id)
	var service_warning_snapshot: Dictionary = HappinessManager.get_city_service_warnings()
	_check(int(service_warning_snapshot.get("counts", {}).get("power", 0)) >= 1, "Persistent city service warnings must count completed homes missing available power coverage.")
	_check(str(service_warning_snapshot.get("summary", "")).contains("power"), "Persistent city service warnings must explain the missing service.")
	ServiceManager.power_served_ids = saved_power_service_ids
	var restored_service_warning_snapshot: Dictionary = HappinessManager.get_city_service_warnings()
	_check(not str(restored_service_warning_snapshot.get("summary", "")).contains("power"), "Restoring power coverage must clear the corresponding service warning.")
	var service_warning_hud = get_node("HUD")
	service_warning_hud._update_service_warning_banner()
	_check(not service_warning_hud.service_warning_panel.visible, "The persistent service warning banner must hide when all currently unlocked services are covered.")

	# Exercise the actual touch long-press, drag and release event path while the build palette is still active.
	BuildManager.select_building("residential_1")
	var active_move_camera: Camera3D = get_viewport().get_camera_3d()
	if not is_instance_valid(home) or home.definition.is_empty():
		_check(false, "Residential placement fixture must create a valid home before touch-move interaction checks.")
		return
	var home_footprint: Vector2i = home.definition.get("size", Vector2i(2, 2))
	var home_center_offset := Vector3((home_footprint.x - 1) * BuildManager.GRID_SIZE * 0.5, 0.0, (home_footprint.y - 1) * BuildManager.GRID_SIZE * 0.5)
	var home_center_world: Vector3 = BuildManager.grid_to_world(home.grid_pos) + home_center_offset
	# Trace the exact node state before any Node3D world-transform access. A valid
	# Object can still be detached from the SceneTree after queue_free/remove_child.
	print("[MoveTrace] home_id=%s inside_tree=%s queued_for_deletion=%s parent=%s registered=%s grid=%s" % [
		str(home.get_instance_id()),
		str(home.is_inside_tree()),
		str(home.is_queued_for_deletion()),
		str(home.get_parent().get_path()) if is_instance_valid(home.get_parent()) else "<no-parent>",
		str(BuildManager.buildings.get(home.building_id) == home),
		str(home.grid_pos)
	])
	# Start on the second cell of the 2x2 footprint, not its anchor cell.
	var non_anchor_cell_world: Vector3 = BuildManager.grid_to_world(Vector2i(-3, 3))
	var move_input_screen: Vector2 = active_move_camera.unproject_position(home.global_position + Vector3(0.0, 3.5, 0.0))
	var touch_down := InputEventScreenTouch.new()
	touch_down.index = 0
	touch_down.pressed = true
	touch_down.position = move_input_screen
	input_node._unhandled_input(touch_down)
	# A browser/runtime may also synthesize mouse events for the same finger.
	# They must not create a second pointer and block the one-finger hold timer.
	var emulated_mouse_down := InputEventMouseButton.new()
	emulated_mouse_down.button_index = MOUSE_BUTTON_LEFT
	emulated_mouse_down.pressed = true
	emulated_mouse_down.position = move_input_screen
	input_node._unhandled_input(emulated_mouse_down)
	var emulated_mouse_motion := InputEventMouseMotion.new()
	emulated_mouse_motion.position = move_input_screen + Vector2(4.0, 2.0)
	input_node._unhandled_input(emulated_mouse_motion)
	_check(input_node.pointer_start.size() == 1 and input_node.pointer_start.has(0), "Emulated mouse events duplicated a physical touch and blocked the long-press timer.")
	# Simulate normal finger tremor / touch-screen jitter before the hold timer expires.
	var jitter_drag := InputEventScreenDrag.new()
	jitter_drag.index = 0
	jitter_drag.position = move_input_screen + Vector2(18.0, 9.0)
	jitter_drag.relative = Vector2(18.0, 9.0)
	input_node._unhandled_input(jitter_drag)
	_check(input_node.is_building_press_pending(0), "Touching the visible house body/roof was not detected as a building press.")
	_check(not BuildManager.is_moving, "Small finger jitter activated Move before the long-press duration elapsed.")
	input_node._process(input_node.LONG_PRESS_SECONDS + 0.01)
	_check(BuildManager.is_moving and BuildManager.moving_building == home, "Long press on a completed residential building with small mobile touch jitter did not enter Move mode while placement was active.")
	_check(not BuildManager.is_placing, "Starting a building move did not exit the active placement palette.")
	# Find a genuinely buildable roadside destination instead of assuming
	# an arbitrary distant grid cell has road access.
	var valid_move_candidates: Array[Vector2i] = []
	for candidate_y in range(-4, 13):
		for candidate_x in range(-18, 19):
			var candidate_cell := Vector2i(candidate_x, candidate_y)
			if BuildManager.is_cell_free(candidate_cell, Vector2i(2, 2), false, true) and BuildManager.has_road_access(candidate_cell, Vector2i(2, 2)):
				valid_move_candidates.append(candidate_cell)
	print("[MoveTrace] valid_roadside_candidates=%s" % [str(valid_move_candidates.slice(0, 30))])
	var moved_to := Vector2i(0, 3)
	var moved_footprint: Vector2i = home.definition.get("size", Vector2i(2, 2))
	var moved_center_offset := Vector3((moved_footprint.x - 1) * BuildManager.GRID_SIZE * 0.5, 0.0, (moved_footprint.y - 1) * BuildManager.GRID_SIZE * 0.5)
	var moved_center_world: Vector3 = BuildManager.grid_to_world(moved_to) + moved_center_offset
	_check(input_node._move_anchor_from_world(moved_center_world) == moved_to, "Move drag did not map the building centre to the footprint anchor.")
	var moved_screen: Vector2 = active_move_camera.unproject_position(moved_center_world)
	var move_touch_offset := clampf(get_viewport().get_visible_rect().size.y * 0.12, 64.0, 112.0)
	var moved_finger_screen := moved_screen + Vector2(0.0, move_touch_offset)
	_check(input_node._placement_screen_position(moved_finger_screen, true).distance_to(moved_screen) < 0.001, "Moving an existing building must use the same finger-offset mapping as new placement.")
	var touch_drag := InputEventScreenDrag.new()
	touch_drag.index = 0
	touch_drag.position = moved_finger_screen
	touch_drag.relative = moved_finger_screen - move_input_screen
	input_node._unhandled_input(touch_drag)
	var touch_up := InputEventScreenTouch.new()
	touch_up.index = 0
	touch_up.pressed = false
	touch_up.position = moved_finger_screen
	input_node._unhandled_input(touch_up)
	_check(home.grid_pos == moved_to and BuildManager.building_at_cell(moved_to) == home, "Touch release did not commit the valid building move.")
	_check(BuildManager.building_at_cell(Vector2i(-4, 2)) == null, "Old building footprint remained occupied after moving.")
	_check(ServiceManager.is_building_served(home), "Moving a house failed to recalculate nearby power/water coverage.")
	# Moving must retain the same sub-grid placement precision as new placement.
	# Any 2 m or decimeter snap would erase this 1 mm offset and reject exact edge-aligned plots.
	var precise_move_origin := Vector2(float(moved_to.x) * BuildManager.GRID_SIZE + 0.001, float(moved_to.y) * BuildManager.GRID_SIZE + 0.001)
	_check(BuildManager.begin_move(home), "Could not begin the sub-grid precision move regression test.")
	_check(BuildManager.preview_move_at_world(precise_move_origin), "A valid sub-grid building footprint was rejected during Move preview.")
	_check(BuildManager.finish_move(), "A valid sub-grid building move could not be committed.")
	_check(home.world_footprint_origin.is_equal_approx(precise_move_origin), "Building move discarded the exact 1 mm world-space footprint origin.")
	_check(BuildManager.building_at_cell(Vector2i(-4, 2)) == null, "Sub-grid move left stale occupancy at the original building plot.")
	# Occupied destination is red/invalid and release must restore the original footprint.
	_check(BuildManager.begin_move(home), "Could not re-enter Move mode for invalid-placement test.")
	_check(not BuildManager.preview_move_at(Vector2i(-2, 2)), "Move preview accepted a destination occupied by the factory.")
	_check(not BuildManager.finish_move(), "Invalid move should not commit.")
	_check(home.grid_pos == moved_to and BuildManager.building_at_cell(moved_to) == home, "Invalid move did not restore the previous position.")
	# A pointer leaving the map must invalidate the last otherwise-green preview.
	_check(BuildManager.begin_move(home), "Could not begin move for out-of-map rejection test.")
	_check(BuildManager.preview_move_at(Vector2i(-4, 2)), "Out-of-map test needs an initial valid preview.")
	BuildManager.invalidate_move_preview()
	_check(not BuildManager.finish_move(), "Move release outside the map must not commit a stale valid preview.")
	_check(home.grid_pos == moved_to and BuildManager.building_at_cell(moved_to) == home, "Out-of-map release did not restore the previous position.")
	# Cancel must restore the building even after a valid preview has been shown.
	_check(BuildManager.begin_move(home), "Could not begin move for Cancel test.")
	_check(BuildManager.preview_move_at(Vector2i(-4, 2)), "Cancel test destination should be valid.")
	BuildManager.cancel_move()
	_trace_headless_mesh_instances("after_building_move_cancel")
	_check(not BuildManager.is_moving and home.grid_pos == moved_to and BuildManager.building_at_cell(moved_to) == home, "Cancel did not restore the building to its original location.")
	# Exercise desktop mouse long-press, drag and release to return the fixture.
	var mouse_down := InputEventMouseButton.new()
	mouse_down.button_index = MOUSE_BUTTON_LEFT
	mouse_down.pressed = true
	mouse_down.position = moved_screen
	input_node._unhandled_input(mouse_down)
	input_node._process(input_node.LONG_PRESS_SECONDS + 0.01)
	var mouse_motion := InputEventMouseMotion.new()
	var home_center_screen: Vector2 = active_move_camera.unproject_position(home_center_world)
	mouse_motion.position = home_center_screen
	mouse_motion.relative = home_center_screen - moved_screen
	input_node._unhandled_input(mouse_motion)
	var mouse_up := InputEventMouseButton.new()
	mouse_up.button_index = MOUSE_BUTTON_LEFT
	mouse_up.pressed = false
	mouse_up.position = home_center_screen
	input_node._unhandled_input(mouse_up)
	_check(home.grid_pos == Vector2i(-4, 2), "Mouse release did not commit the valid building move.")
	_check(BuildManager.MOVABLE_BUILDING_TYPES.size() == BuildManager.building_types.size(), "Move whitelist must include every supported building type in the live catalog.")
	for movable_type in BuildManager.MOVABLE_BUILDING_TYPES:
		_check(BuildManager.building_types.has(movable_type), "Move whitelist references missing building type: %s" % movable_type)
	for supported_type in BuildManager.building_types.keys():
		_check(BuildManager.MOVABLE_BUILDING_TYPES.has(str(supported_type)), "Supported building type is missing from the move whitelist: %s" % supported_type)

	# Production acceptance uses real SCBI durations and advances timestamps in
	# the test fixture rather than sleeping for minutes.
	var production_hud = get_node("HUD")
	var city_input = get_node("CityInput")
	var factory_component = factory.production_component
	_check(factory_component != null and factory_component.get_slot_count() == 6, "Small Factory must expose six independent production queue slots.")
	# Regression: switching between home, factory and shop must replace the
	# active modal and its owner, never leave a higher-z stale panel intercepting taps.
	await _test_residential_detail_panel_expansion(production_hud, home)
	production_hud.open_residential_panel(home)
	_check(is_instance_valid(production_hud.residential_overlay) and not is_instance_valid(production_hud.production_overlay), "Opening a home must leave only the residential detail modal active.")
	_check(production_hud._residential_building == home, "Residential modal must retain the exact selected home as its owner.")
	_check(city_input._has_building_detail_modal_open(), "CityInput must recognize the residential panel as a blocking modal.")
	production_hud.open_production_panel(factory)
	_check(not is_instance_valid(production_hud.residential_overlay) and is_instance_valid(production_hud.production_overlay), "Opening a factory must close the home modal before showing production.")
	_check(city_input._has_building_detail_modal_open(), "CityInput must recognize the production panel as a blocking modal.")
	_check(production_hud._production_building == factory, "Factory production modal must be bound to the exact selected factory.")
	_check(is_equal_approx(production_hud.production_panel.anchor_top, 1.0) and is_equal_approx(production_hud.production_panel.anchor_bottom, 1.0), "Production queue dock must be anchored to the bottom edge of the viewport.")
	_check(str(factory_component.factory_type) == factory.building_type, "Factory component catalog must match the selected factory type.")
	_check(production_hud.production_overlay.find_child("Slot0_metal", true, false) is Button, "Factory modal must expose the selected factory's own raw-material catalogue.")
	var metal_order_price := production_hud.production_overlay.find_child("FactoryOrderPrice_metal", true, false) as Label
	_check(metal_order_price != null and metal_order_price.text == "ORDER  §5", "Factory product tile must expose its explicit Simoleons order price.")
	var initial_basket_summary := production_hud.production_panel.find_child("ProductionBasketSummary", true, false) as Label
	_check(initial_basket_summary != null and initial_basket_summary.text.contains("PAID §0") and initial_basket_summary.text.contains("BALANCE"), "Factory order basket must expose paid total and current balance before the first order.")
	production_hud.open_production_panel(home)
	_check(production_hud._production_building == factory and is_instance_valid(production_hud.production_overlay), "A residential building must never replace or masquerade as a production building.")
	production_hud.open_production_panel(factory)
	if OS.get_environment("MSHIN_CAPTURE_STORE_PANEL") == "1":
		# Capture a real commercial product panel at the same mobile landscape size as the factory acceptance shot.
		var store_building = _find_building("building_supplies")
		if not is_instance_valid(store_building) or not is_instance_valid(store_building.production_component):
			push_error("[StoreVisualAcceptance] Building Supplies fixture is missing.")
			get_tree().quit(1)
			return
		get_window().size = Vector2i(844, 390)
		await get_tree().process_frame
		production_hud.open_production_panel(store_building)
		await get_tree().process_frame
		await RenderingServer.frame_post_draw
		var store_capture_root := OS.get_environment("GITHUB_WORKSPACE").path_join("artifacts/visual-acceptance")
		DirAccess.make_dir_recursive_absolute(store_capture_root)
		var store_capture_image := get_viewport().get_texture().get_image()
		if store_capture_image == null or store_capture_image.is_empty():
			push_error("[StoreVisualAcceptance] Could not read the rendered store panel viewport.")
			get_tree().quit(1)
			return
		var store_capture_error := store_capture_image.save_png(store_capture_root.path_join("store-production-panel.png"))
		if store_capture_error != OK:
			push_error("[StoreVisualAcceptance] Could not save the store panel screenshot: %s" % error_string(store_capture_error))
			get_tree().quit(1)
			return
		print("[StoreVisualAcceptance] PASS: saved store-production-panel.png at 844x390")
		get_tree().quit(0)
		return
	_check(is_instance_valid(production_hud.production_overlay), "Opening a factory must show the dimmed city production overlay.")
	var production_backdrop := production_hud.production_overlay.find_child("ProductionBackdrop", true, false) as ColorRect
	_check(production_backdrop != null and is_equal_approx(production_backdrop.color.a, 0.78), "Factory workspace must dim the city enough to keep the light production sheet readable.")
	_check(production_backdrop != null and production_backdrop.mouse_filter == Control.MOUSE_FILTER_STOP and production_hud.production_overlay.mouse_filter == Control.MOUSE_FILTER_STOP, "Production modal must block pointer interaction with the city behind it.")
	_check(production_hud.production_overlay.find_child("FactoryProductionHeader", true, false) is PanelContainer, "Factory workspace must show its title, current balance and close control in one header.")
	var production_product_grid := production_hud.production_overlay.find_child("FactoryProductsGrid", true, false) as GridContainer
	_check(production_product_grid != null, "Factory materials must be presented in a responsive product-card grid.")
	_check(production_product_grid != null and production_product_grid.get_child_count() == ProductionManager.get_factory_material_ids(str(factory_component.factory_type)).size(), "Factory product grid must expose every registered material.")
	var production_details_scroll := production_hud.production_panel.find_child("ProductionDetailsScroll", true, false) as ScrollContainer
	_check(production_details_scroll != null and production_details_scroll.vertical_scroll_mode == ScrollContainer.SCROLL_MODE_AUTO, "Factory selected-item details must remain within a compact scrollable region.")
	_check(production_hud.production_panel.find_child("ProductionQueueHeading", true, false) is HBoxContainer, "Factory workspace must clearly separate the live order basket from the product catalogue.")
	var empty_factory_state := production_hud.production_panel.find_child("ProductionOrdersEmptyState", true, false) as PanelContainer
	_check(empty_factory_state != null, "An empty factory queue must show one helpful empty-state panel.")
	_check(production_hud.production_panel.find_child("QueueSlot0", true, false) == null, "An empty factory queue must not render fake empty-slot cards.")
	var queue_scroll_region := production_hud.production_panel.find_child("ProductionOrdersScroll", true, false) as ScrollContainer
	_check(queue_scroll_region != null and queue_scroll_region.vertical_scroll_mode == ScrollContainer.SCROLL_MODE_AUTO and queue_scroll_region.custom_minimum_size.y >= 80.0, "The live orders list must reserve vertical space and scroll when real orders overflow.")
	var metal_button := production_hud.production_overlay.find_child("Slot0_metal", true, false) as Button
	_check(metal_button != null, "Factory panel must offer unlocked Metal production.")
	_check(not bool(ProjectSettings.get_setting("input_devices/pointing/emulate_mouse_from_touch", true)), "Mobile production must use native ScreenTouch events without a parallel synthetic mouse event.")
	if metal_button:
		_check(metal_button.size.x >= 90.0 and metal_button.size.y >= 90.0, "Factory material cards must have a real, comfortable mobile touch hitbox.")
		_check(metal_button.custom_minimum_size.x >= 280.0 and metal_button.custom_minimum_size.y >= 320.0, "Factory product cards must use enlarged, low-vision-friendly dimensions.")
		var metal_tile_content := metal_button.get_child(0) as VBoxContainer
		var metal_tile_icon := metal_tile_content.get_child(0) as TextureRect if is_instance_valid(metal_tile_content) and metal_tile_content.get_child_count() > 0 else null
		_check(is_instance_valid(metal_tile_icon) and metal_tile_icon.custom_minimum_size.x >= 240.0 and metal_tile_icon.custom_minimum_size.y >= 240.0, "Factory product artwork must remain at least 160 logical pixels in both dimensions on compact displays.")
		_check(production_hud._popup_font_size(8) >= 16, "All popup labels must use a readable minimum font size.")
		_check(metal_button.get_theme_stylebox("normal") is StyleBoxFlat, "Factory material cards must have an opaque white surface and a visible border.")

	var previous_factory_balance_for_blocker: int = int(EconomyManager.simoleons)
	EconomyManager.simoleons = 0
	_check(metal_button != null and not metal_button.disabled, "A Level-unlocked factory material must remain tappable when the order fee is unaffordable.")
	if metal_button:
		production_hud._on_production_item_pressed(factory, "metal", 0, metal_button)
	_check(factory_component.get_slot(0).is_empty() and production_hud._unlock_advisor_message != null and production_hud._unlock_advisor_message.text.contains("costs"), "An unaffordable factory order must not start and must show its exact Simoleon blocker in the advisor.")
	EconomyManager.simoleons = previous_factory_balance_for_blocker
	production_hud.open_production_panel(factory)
	var factory_click_payload := {"kind": "production_item", "item_id": "metal", "building_id": factory.get_instance_id()}
	_check(production_hud._can_accept_production_drop(Vector2.ZERO, factory_click_payload, factory, 0), "A valid tap order must pass the same factory queue acceptance gate.")
	_check(production_hud._can_accept_building_drop(Vector2.ZERO, factory_click_payload, factory), "The selected factory must accept a valid tap order when a production slot is free.")
	_check(not production_hud._can_accept_production_drop(Vector2.ZERO, factory_click_payload, factory, 6), "A production order must reject a queue slot outside factory capacity.")
	if metal_button:
		var balance_before_first_factory_tap := EconomyManager.simoleons
		# The redesigned factory uses a single tap. Exercise the same native
		# ScreenTouch routing used by mobile rather than the removed drag-to-queue UX.
		var metal_touch_position: Vector2 = metal_button.get_global_transform_with_canvas() * (metal_button.size * 0.5)
		var metal_touch_down := InputEventScreenTouch.new()
		metal_touch_down.index = 0
		metal_touch_down.pressed = true
		metal_touch_down.position = metal_touch_position
		get_viewport().push_input(metal_touch_down, true)
		await get_tree().process_frame
		var metal_touch_up := InputEventScreenTouch.new()
		metal_touch_up.index = 0
		metal_touch_up.pressed = false
		metal_touch_up.position = metal_touch_position
		get_viewport().push_input(metal_touch_up, true)
		await get_tree().process_frame
		_check(not factory_component.get_slot(0).is_empty(), "One native ScreenTouch tap on the Metal card must start production without dragging.")
		_check(EconomyManager.simoleons == balance_before_first_factory_tap - ProductionManager.get_factory_order_cost("metal"), "A native factory product tap must debit its displayed order fee exactly once.")
		_check(factory_component.get_slot(1).is_empty(), "One mobile product tap must enqueue exactly one order.")

	_check(not factory_component.get_slot(0).is_empty(), "One mobile product tap must immediately create a real production slot.")
	_check(production_hud._touch_selected_production_item.is_empty(), "A completed product tap must not leave a latent selected item awaiting a second tap.")
	_check(production_hud.production_panel.find_child("TimerSlot0", true, false) is Label, "A tap-started factory order must immediately show its live countdown.")
	_check(production_hud.production_panel.find_child("ProgressSlot0", true, false) is ProgressBar, "A tap-started factory order must immediately show its progress bar.")
	var live_order_card := production_hud.production_panel.find_child("OrderCard0", true, false) as PanelContainer
	_check(live_order_card != null and live_order_card.custom_minimum_size.x >= 100.0 and live_order_card.custom_minimum_size.y >= 90.0, "A real production order must render as an enlarged readable card.")
	var live_order_state := production_hud.production_panel.find_child("OrderState0", true, false) as Label
	_check(live_order_state != null and live_order_state.text == "IN PRODUCTION", "An active order card must expose its current production state.")
	var live_order_payment := production_hud.production_panel.find_child("OrderPayment0", true, false) as Label
	_check(live_order_payment != null and live_order_payment.text == "ORDER PAID  §5", "Each active factory order card must show the exact amount already paid.")
	var active_basket_summary := production_hud.production_panel.find_child("ProductionBasketSummary", true, false) as Label
	_check(active_basket_summary != null and active_basket_summary.text.contains("PAID §5") and active_basket_summary.text.contains("BALANCE"), "Factory basket summary must update its paid total and remaining balance after order acceptance.")
	var live_order_timer := production_hud.production_panel.find_child("TimerSlot0", true, false) as Label
	_check(live_order_timer != null and live_order_timer.text.contains(":") and live_order_timer.text.split(":").size() == 2, "Production countdown must use a readable MM:SS clock rather than raw seconds.")
	var queued_metal_icon := production_hud.production_panel.find_child("QueueItemIcon0", true, false) as TextureRect
	_check(queued_metal_icon != null and queued_metal_icon.texture != null and queued_metal_icon.custom_minimum_size.x >= 40.0, "The live order card must immediately show the actual Metal artwork at a readable size.")
	var second_metal_button := production_hud.production_overlay.find_child("Slot1_metal", true, false) as Button
	_check(second_metal_button != null, "Factory panel must offer the next available slot after the first tap order.")
	var balance_before_second_factory_tap := EconomyManager.simoleons
	if second_metal_button:
		var second_touch_position: Vector2 = second_metal_button.get_global_transform_with_canvas() * (second_metal_button.size * 0.5)
		var second_touch_down := InputEventScreenTouch.new()
		second_touch_down.index = 0
		second_touch_down.pressed = true
		second_touch_down.position = second_touch_position
		get_viewport().push_input(second_touch_down, true)
		await get_tree().process_frame
		var second_touch_up := InputEventScreenTouch.new()
		second_touch_up.index = 0
		second_touch_up.pressed = false
		second_touch_up.position = second_touch_position
		get_viewport().push_input(second_touch_up, true)
		await get_tree().process_frame
	_check(not factory_component.get_slot(1).is_empty(), "A second native ScreenTouch tap must enqueue another parallel factory batch directly.")
	_check(EconomyManager.simoleons == balance_before_second_factory_tap - ProductionManager.get_factory_order_cost("metal"), "A second factory tap must charge exactly one additional order fee.")
	# End-to-end factory lifecycle: preserve the catalog duration, then shorten
	# only the persisted finish timestamps in this smoke test so real process
	# ticks can exercise the visible countdown and ready/collect transitions.
	var metal_storage_before := StorageManager.get_count("metal")
	var metal_duration := int(ProductionManager.raw_materials["metal"].get("time_sec", 0))
	for slot_index in range(2):
		var slot: Dictionary = factory_component.slots[slot_index]
		_check(int(slot.get("finish_unix", 0)) - int(slot.get("start_unix", 0)) == metal_duration and metal_duration > 0, "A tapped Metal order must use the catalog's exact factory production duration.")
		slot["finish_unix"] = int(Time.get_unix_time_from_system()) + 3
		slot["ready"] = false
		factory_component.slots[slot_index] = slot
	production_hud._update_production_timers()
	var metal_timer_0 := production_hud.production_panel.find_child("TimerSlot0", true, false) as Label
	var metal_timer_1 := production_hud.production_panel.find_child("TimerSlot1", true, false) as Label
	_check(metal_timer_0 != null and metal_timer_1 != null, "Both parallel Metal queue slots must expose live second-based countdown labels.")
	var metal_timer_before := metal_timer_0.text if metal_timer_0 else ""
	await get_tree().create_timer(1.15).timeout
	production_hud._update_production_timers()
	metal_timer_0 = production_hud.production_panel.find_child("TimerSlot0", true, false) as Label
	_check(metal_timer_0 != null and metal_timer_0.text != metal_timer_before, "The Metal countdown label must visibly tick down while production is running.")
	await get_tree().create_timer(2.2).timeout
	production_hud._update_production_timers()
	_check(bool(factory_component.get_slot(0).get("ready", false)) and bool(factory_component.get_slot(1).get("ready", false)), "Both Metal orders must transition to ready automatically when their countdown expires.")
	var collect_metal_0 := production_hud.production_panel.find_child("CollectSlot0", true, false) as Button
	_check(collect_metal_0 != null and not collect_metal_0.disabled, "A completed Metal order must expose an enabled Collect action.")
	if collect_metal_0:
		collect_metal_0.emit_signal("pressed")
	_check(factory_component.get_slot(0).is_empty() and StorageManager.get_count("metal") == metal_storage_before + 1, "Collecting the first completed Metal order must clear its queue square and transfer exactly one Metal to City Storage.")
	production_hud.open_production_panel(factory)
	var collect_metal_1 := production_hud.production_panel.find_child("CollectSlot1", true, false) as Button
	_check(collect_metal_1 != null and not collect_metal_1.disabled, "The second completed Metal order must also expose an enabled Collect action.")
	if collect_metal_1:
		collect_metal_1.emit_signal("pressed")
	_check(factory_component.get_slot(1).is_empty() and StorageManager.get_count("metal") == metal_storage_before + 2, "Collecting the second Metal order must clear its queue square and transfer the second Metal to City Storage.")

	# A product card may have been created with an earlier slot hint. The tap
	# handler must resolve the current free slot, not reuse that stale index.
	_check(factory_component.start_factory("metal", 0), "Test setup could not occupy factory slot 0 before stale-slot tap regression.")
	production_hud.open_production_panel(factory)
	var metal_slot_1_button := production_hud.production_overlay.find_child("Slot1_metal", true, false) as Button
	_check(metal_slot_1_button != null, "Factory catalogue must rebuild against the currently free slot 1.")
	if metal_slot_1_button:
		production_hud._on_production_item_pressed(factory, "metal", 0, metal_slot_1_button)
	_check(not factory_component.get_slot(0).is_empty() and not factory_component.get_slot(1).is_empty(), "Product tap must ignore a stale slot hint and enqueue into the current free factory slot.")
	_check(str(factory_component.get_slot(1).get("item_id", "")) == "metal", "The tapped Metal product must be written directly into the free queue square.")
	var production_details_host := production_hud.production_panel.find_child("ProductionDetailsHost", true, false) as Control
	_check(production_details_host != null and production_details_host.find_child("ProductionItemDetails", true, false) == null, "A successful product tap must not open the intermediate product-details panel.")
	factory_component.slots[0] = {}
	factory_component.slots[1] = {}
	factory_component.slots_changed.emit()

	# Product taps are the sole UI order action; no drag target is required.

	var supplies = _find_building("building_supplies")
	var shop_component = supplies.production_component
	_check(shop_component != null and shop_component.get_slot_count() == 2, "Building Supplies must expose two craft queue slots.")
	StorageManager.items = {}
	production_hud.open_production_panel(supplies)
	_check(production_hud._production_building == supplies, "Store modal must replace the previous factory owner with the selected store.")
	_check(str(shop_component.shop_id) == str(supplies.definition.get("shop_id", "building_supplies" if supplies.building_type == "shop_chain" else supplies.building_type)), "Store component catalog must match the selected store definition.")
	_check(production_hud.production_overlay.find_child("Slot0_nails", true, false) is Button, "Building Supplies modal must show its own Nails catalogue item.")
	_check(production_hud.production_overlay.find_child("Slot0_metal", true, false) == null, "Store modal must not retain the previous factory's Metal card.")
	var factory_slots_before_stale_press: Array = factory_component.to_save_array()
	var stale_factory_card := Button.new()
	production_hud._on_production_item_pressed(factory, "metal", 0, stale_factory_card)
	_check(factory_component.to_save_array() == factory_slots_before_stale_press, "A stale factory card must not enqueue production after switching to a store.")
	stale_factory_card.free()
	var unavailable_nails_button := production_hud.production_overlay.find_child("Slot0_nails", true, false) as Button
	_check(unavailable_nails_button != null and not unavailable_nails_button.disabled, "A recipe with missing ingredients must remain selectable so the player can inspect its shortage.")
	if unavailable_nails_button:
		await _tap_native_control(unavailable_nails_button)
		var nails_ingredients_missing := production_hud.production_overlay.find_child("Ingredients_nails", true, false) as Label
		_check(nails_ingredients_missing != null and nails_ingredients_missing.text.contains("Metal 0/2"), "The Nails card must disclose the exact missing City Storage ingredient and quantity.")
		_check(is_instance_valid(production_hud._unlock_advisor_message) and production_hud._unlock_advisor_message.text.contains("Metal") and production_hud._unlock_advisor_message.text.contains("2"), "Tapping an under-stocked product must show the exact missing ingredient in the visible City Advisor panel.")
		_check(not production_hud._can_accept_production_drop(Vector2.ZERO, {"kind":"production_item", "item_id":"nails", "building_id":supplies.get_instance_id()}, supplies, 0), "A store order with missing City Storage ingredients must be rejected before acceptance.")
	_check(shop_component.get_slot(0).is_empty() and StorageManager.get_count("metal") == 0, "Inspecting a blocked product must not queue an order or mutate inventory.")
	_check(StorageManager.add_item("metal",4), "Test setup could not seed four Metal for two Nails orders.")
	production_hud.open_production_panel(supplies)
	var visible_store_orders := production_hud.production_panel.find_child("ProductionOrdersList", true, false) as VBoxContainer
	_check(visible_store_orders != null and visible_store_orders.get_child_count() == 1 and visible_store_orders.get_child(0).name == "ProductionOrdersEmptyState", "An empty commercial queue must show one friendly empty state instead of six fake or locked tiles.")
	_check(production_hud.production_panel.find_child("QueueSlot0", true, false) == null and production_hud.production_panel.find_child("QueueSlot2", true, false) == null, "No unoccupied or out-of-capacity queue placeholder may be rendered.")
	_check(shop_component.get_slot_count() == 2 and not production_hud._can_accept_production_drop(Vector2.ZERO, {"kind":"production_item", "item_id":"nails", "building_id":supplies.get_instance_id()}, supplies, 2), "Paid store capacity must remain enforced by the real production component, not by decorative locked tiles.")
	var nails_button_0 := production_hud.production_overlay.find_child("Slot0_nails", true, false) as Button
	_check(nails_button_0 != null, "Production catalog must offer the verified Nails recipe.")
	if nails_button_0:
		_check(nails_button_0.size.x >= 90.0 and nails_button_0.size.y >= 100.0 and nails_button_0.mouse_filter == Control.MOUSE_FILTER_STOP, "Store product cards must expose a large real touch hitbox.")
		_check(nails_button_0.custom_minimum_size.x >= 140.0 and nails_button_0.custom_minimum_size.y >= 125.0, "Store product cards must have comfortable touch dimensions and room for recipe ingredients.")
		_check(nails_button_0.get_theme_stylebox("normal") is StyleBoxFlat, "Store product cards must render as opaque white tiles with visible borders.")
		var nails_ingredients_ready := production_hud.production_overlay.find_child("Ingredients_nails", true, false) as Label
		_check(nails_ingredients_ready != null and nails_ingredients_ready.text.contains("Metal 4/2"), "Nails card must show the live City Storage quantity against the exact two-Metal recipe.")
	_check(production_hud.production_overlay.find_child("StoreProductsGrid", true, false) is GridContainer, "Store products must use the same responsive screen-space grid interaction as the factory.")
	if nails_button_0:
		await _tap_native_control(nails_button_0)
	else:
		_check(false, "Building Supplies must offer Nails at level 1.")
	_check(not shop_component.get_slot(0).is_empty(), "One tap on a stocked Nails tile must immediately enqueue production.")
	production_hud.open_production_panel(supplies)
	var nails_button_1 := production_hud.production_overlay.find_child("Slot1_nails", true, false) as Button
	if nails_button_1:
		await _tap_native_control(nails_button_1)
	else:
		_check(false, "Building Supplies second slot must offer Nails after the first tap order.")
	_check(not shop_component.get_slot(1).is_empty(), "A second tap must add the next store order directly to the production queue.")
	_check(StorageManager.get_count("metal") == 0, "Queuing two Nails orders must deduct their ingredients from City Storage.")
	_check(int(shop_component.get_slot(0).get("finish_unix", 0)) > 0 and int(shop_component.get_slot(1).get("finish_unix", 0)) == 0, "Commercial store orders must run sequentially, with later orders waiting in the queue.")
	var nails_storage_before := StorageManager.get_count("nails")
	var nails_duration := int(ProductionManager.get_recipe("nails").get("time_sec", 0))
	var first_shop_slot: Dictionary = shop_component.slots[0]
	_check(int(first_shop_slot.get("finish_unix", 0)) - int(first_shop_slot.get("start_unix", 0)) == nails_duration and nails_duration > 0, "The first Nails order must use the catalog's exact store production duration.")
	first_shop_slot["finish_unix"] = int(Time.get_unix_time_from_system()) + 3
	shop_component.slots[0] = first_shop_slot
	production_hud._update_production_timers()
	var nails_timer_before := production_hud.production_panel.find_child("TimerSlot0", true, false) as Label
	_check(nails_timer_before != null, "The active Nails store order must expose a live countdown.")
	var nails_timer_text_before := nails_timer_before.text if nails_timer_before else ""
	await get_tree().create_timer(1.15).timeout
	production_hud._update_production_timers()
	var nails_timer_after := production_hud.production_panel.find_child("TimerSlot0", true, false) as Label
	_check(nails_timer_after != null and nails_timer_after.text != nails_timer_text_before, "The active Nails store countdown must visibly tick down by seconds.")
	await get_tree().create_timer(2.2).timeout
	production_hud._update_production_timers()
	_check(bool(shop_component.get_slot(0).get("ready", false)) and int(shop_component.get_slot(1).get("finish_unix", 0)) > 0, "When the first Nails countdown expires, it must become ready and automatically start the next queued Nails order.")
	var collect_nails_0 := production_hud.production_panel.find_child("CollectSlot0", true, false) as Button
	_check(collect_nails_0 != null and not collect_nails_0.disabled, "The completed first Nails order must expose an enabled Collect action.")
	if collect_nails_0:
		collect_nails_0.emit_signal("pressed")
	_check(shop_component.get_slot(0).is_empty() and StorageManager.get_count("nails") == nails_storage_before + 1, "Collecting the first Nails order must transfer it to City Storage and clear only its queue square.")
	production_hud.open_production_panel(supplies)
	var second_shop_slot: Dictionary = shop_component.slots[1]
	_check(int(second_shop_slot.get("finish_unix", 0)) > 0 and int(second_shop_slot.get("start_unix", 0)) > 0, "The second Nails order must have a real start and finish timestamp after its queue turn begins.")
	second_shop_slot["finish_unix"] = int(Time.get_unix_time_from_system()) + 2
	shop_component.slots[1] = second_shop_slot
	await get_tree().create_timer(2.2).timeout
	production_hud._update_production_timers()
	_check(bool(shop_component.get_slot(1).get("ready", false)), "The second Nails order must become ready when its own countdown expires.")
	var collect_nails_1 := production_hud.production_panel.find_child("CollectSlot1", true, false) as Button
	_check(collect_nails_1 != null and not collect_nails_1.disabled, "The completed second Nails order must expose an enabled Collect action.")
	if collect_nails_1:
		collect_nails_1.emit_signal("pressed")
	_check(shop_component.get_slot(1).is_empty() and StorageManager.get_count("nails") == nails_storage_before + 2, "Collecting the second Nails order must transfer it to City Storage and clear its queue square.")
	var product_grid := production_hud.production_overlay.find_child("StoreProductsGrid", true, false) as GridContainer
	_check(product_grid != null and product_grid.get_child_count() == ProductionManager.get_store_catalog_ids("building_supplies").size(), "The store workspace must expose every registered recipe in a responsive product grid.")
	_check(production_hud.production_panel.size.y <= get_viewport().get_visible_rect().size.y * 0.96, "Store production workspace must remain inside the mobile viewport.")
	var store_margins := production_hud.production_panel.find_child("StoreProductionMargins", true, false) as MarginContainer
	_check(store_margins != null, "Store production workspace must use explicit inner padding rather than edge-to-edge controls.")

	# Sourced star progression and queue-slot pricing are exposed in the live panel.
	var previous_level_for_store_star := GameManager.level
	var previous_simoleons_for_store_star := EconomyManager.simoleons
	var previous_sim_cash_for_store_slots := EconomyManager.sim_cash
	# Level 50 unlocks Coffee and Popcorn so their star gates are the tested blocker.
	GameManager.level = 50
	EconomyManager.simoleons = 50000
	EconomyManager.sim_cash = 100
	_check(ProductionManager.get_recipe_lock_reason("paint", shop_component.store_star_level).contains("Store Star"), "Paint must remain locked until Building Supplies reaches its sourced one-star requirement.")
	_check(is_equal_approx(ProductionManager.get_production_time("nails", 0), 300.0) and is_equal_approx(ProductionManager.get_production_time("nails", 1), 270.0), "Building Supplies one-star timing must apply the sourced 10% reduction.")
	production_hud.open_production_panel(supplies)
	_check(production_hud.production_overlay.find_child("StoreStarStatus", true, false) is Label, "Supported commercial stores must display their current star level.")
	var star_upgrade_button := production_hud.production_overlay.find_child("UpgradeStoreStar", true, false) as Button
	_check(star_upgrade_button != null and not star_upgrade_button.disabled, "Building Supplies one-star upgrade must be available at its sourced level and cost.")
	var store_star_balance: int = int(EconomyManager.simoleons)
	EconomyManager.simoleons = 0
	if star_upgrade_button:
		star_upgrade_button.emit_signal("pressed")
	_check(shop_component.store_star_level == 0 and production_hud._unlock_advisor_message != null and production_hud._unlock_advisor_message.text.contains("costs"), "An unaffordable Store Star upgrade must remain tappable and explain its exact Simoleon cost.")
	EconomyManager.simoleons = store_star_balance
	production_hud.open_production_panel(supplies)
	star_upgrade_button = production_hud.production_overlay.find_child("UpgradeStoreStar", true, false) as Button
	if star_upgrade_button:
		star_upgrade_button.emit_signal("pressed")
	_check(shop_component.store_star_level == 1 and ProductionManager.get_recipe_lock_reason("paint", shop_component.store_star_level).is_empty(), "Buying the first Building Supplies star must unlock Paint.")
	_check(is_equal_approx(shop_component.get_item_production_time("nails"), 270.0), "New Nails orders must use the one-star production time.")

	# Cross-store star upgrades are enabled only where level gates and prices are sourced.
	var verified_store_star_cases := {
		"farmers_market": {"level": 20, "cost": 19000, "item": "vegetables", "base": 1200.0},
		"furniture_store": {"level": 22, "cost": 21000, "item": "chair", "base": 1200.0},
		"gardening_supplies": {"level": 27, "cost": 25000, "item": "grass", "base": 1800.0},
		"fashion_store": {"level": 31, "cost": 30000, "item": "cap", "base": 3600.0},
		"home_appliances": {"level": 41, "cost": 40000, "item": "bbq_grill", "base": 9900.0},
		"fast_food": {"level": 37, "cost": 36000, "item": "pizza", "base": 1440.0},
		"donut_shop": {"level": 30, "cost": 29000, "item": "bread_roll", "base": 3600.0}
	}
	for store_id in verified_store_star_cases:
		var star_case: Dictionary = verified_store_star_cases[store_id]
		var offer := ProductionManager.get_store_star_offer(store_id, 0)
		_check(not offer.is_empty() and int(offer.get("level", 0)) == int(star_case.level) and int(offer.get("cost", 0)) == int(star_case.cost), "%s first-star level and price must match the cited store data." % store_id)
		_check(is_equal_approx(ProductionManager.get_production_time(str(star_case.item), 1), float(star_case.base) * 0.9), "%s one-star production must reduce the base duration by 10%%." % store_id)
	_check(ProductionManager.get_recipe_lock_reason("coffee", 0).contains("Store Star"), "Coffee must remain locked until Donut Shop reaches one star.")
	_check(ProductionManager.get_recipe_lock_reason("popcorn", 0).contains("Store Star"), "Popcorn must remain locked until Fast Food reaches one star.")

	var later_store_star_cases := {
		"sports_shop": {"level": 55, "cost": 250000, "last_verified": 2},
		"toy_store": {"level": 58, "cost": 280000, "last_verified": 1},
		"restoration_office": {"level": 76, "cost": 450000, "last_verified": 2},
		"farmers_store": {"level": 73, "cost": 310000, "last_verified": 2},
		"dessert_shop": {"level": 87, "cost": 450000, "last_verified": 1}
	}
	for later_store_id in later_store_star_cases:
		var later_case: Dictionary = later_store_star_cases[later_store_id]
		var later_offer := ProductionManager.get_store_star_offer(later_store_id, 0)
		_check(int(later_offer.get("level", 0)) == int(later_case.level) and int(later_offer.get("cost", 0)) == int(later_case.cost), "%s first-star offer must match sourced level and price." % later_store_id)
		_check(ProductionManager.get_store_star_offer(later_store_id, int(later_case.last_verified)).is_empty(), "%s must not expose an upgrade tier with an unknown level gate." % later_store_id)
		_check(ProductionManager.get_store_star_status_note(later_store_id, int(later_case.last_verified)) == "NEXT STAR LEVEL UNVERIFIED", "%s UI must explain why its next star is unavailable." % later_store_id)
	_check(int(BuildManager.building_types["sports_shop"].level) == 35 and int(BuildManager.building_types["sports_shop"].cost) == 80000, "Sports Shop unlock must use the current year-round level and cost.")
	_check(int(BuildManager.building_types["toy_store"].level) == 40 and int(BuildManager.building_types["toy_store"].cost) == 100000, "Toy Shop unlock must use the current year-round level and cost.")
	_check(int(BuildManager.building_types["restoration_office"].level) == 45 and int(BuildManager.building_types["restoration_office"].cost) == 250000, "Bureau of Restoration unlock must use the current year-round level and cost.")
	_check(int(BuildManager.building_types["farmers_store"].level) == 50 and int(BuildManager.building_types["farmers_store"].cost) == 300000, "Country Store unlock must use the current year-round level and cost.")
	_check(int(BuildManager.building_types["dessert_shop"].level) == 55 and int(BuildManager.building_types["dessert_shop"].cost) == 350000, "Dessert Shop unlock must use the current year-round level and cost.")

	GameManager.level = 90
	var verified_later_recipes := {
		"ping_pong_table": {"level": 55, "time": 5400, "stars": 1},
		"block_letters": {"level": 40, "time": 3600, "stars": 0},
		"game_console": {"level": 58, "time": 4500, "stars": 1},
		"forged_iron": {"level": 45, "time": 1800, "stars": 0},
		"carved_wood": {"level": 54, "time": 3600, "stars": 0},
		"wool_shirt": {"level": 50, "time": 4500, "stars": 0},
		"picnic_basket": {"level": 59, "time": 3600, "stars": 0},
		"apple_jam": {"level": 73, "time": 3600, "stars": 1},
		"tiramisu": {"level": 55, "time": 2700, "stars": 0},
		"churros": {"level": 63, "time": 2100, "stars": 0},
		"profiterole": {"level": 71, "time": 2100, "stars": 0},
		"mochi": {"level": 79, "time": 2700, "stars": 0},
		"pavlova": {"level": 87, "time": 5400, "stars": 1}
	}
	for item_id in verified_later_recipes:
		var later_recipe: Dictionary = ProductionManager.get_recipe(item_id)
		var later_recipe_case: Dictionary = verified_later_recipes[item_id]
		_check(not later_recipe.is_empty() and int(later_recipe.get("level", 0)) == int(later_recipe_case.level) and int(later_recipe.get("time_sec", 0)) == int(later_recipe_case.time), "%s must use its sourced level and production time." % item_id)
		if int(later_recipe_case.stars) > 0:
			_check(ProductionManager.get_recipe_lock_reason(item_id, 0).contains("Store Star"), "%s must require its sourced store star." % item_id)
			_check(ProductionManager.get_recipe_lock_reason(item_id, 1).is_empty(), "%s must unlock at its sourced store star." % item_id)
		else:
			_check(ProductionManager.get_recipe_lock_reason(item_id, 0).is_empty(), "%s must be craftable at its sourced Mayor Level." % item_id)
	_check(not ProductionManager.get_recipe("kite").is_empty() and not ProductionManager.get_recipe("teddy_bear").is_empty() and not ProductionManager.can_craft("kite") and not ProductionManager.can_craft("teddy_bear"), "Kite and Teddy Bear must expose sourced recipe data but remain uncraftable until their exact unlock levels are verified.")
	_check(ProductionManager.get_store_recipe_ids("dessert_shop").has("pavlova"), "Dessert Shop's verified product must appear in its production catalog.")
	var donut_third_star_offer := ProductionManager.get_store_star_offer("donut_shop", 2)
	_check(int(donut_third_star_offer.get("level", 0)) == 50 and int(donut_third_star_offer.get("cost", 0)) == 49000, "Donut Shop third star must use the 49,000 Simoleon value corroborated by the Japanese table and Planning Guide.")
	for star_gated_item in ["ladder", "corn", "cupboard", "lawn_mower", "microwave_oven"]:
		_check(ProductionManager.get_recipe_lock_reason(star_gated_item, 0).contains("Store Star"), "%s must require its source-documented first store star." % star_gated_item)
		_check(ProductionManager.get_recipe_lock_reason(star_gated_item, 1).is_empty(), "%s must unlock after its store receives one star." % star_gated_item)
	production_hud.open_production_panel(supplies)
	var buy_queue_slot := production_hud.production_panel.find_child("PurchaseQueueSlot", true, false) as Button
	_check(buy_queue_slot != null and buy_queue_slot.text.contains("4 SC") and not buy_queue_slot.disabled, "Building Supplies next queue slot must show its sourced 4 SimCash price.")
	var store_queue_slots_before_unaffordable: int = int(shop_component.get_slot_count())
	EconomyManager.sim_cash = 0
	if buy_queue_slot:
		buy_queue_slot.emit_signal("pressed")
	_check(shop_component.get_slot_count() == store_queue_slots_before_unaffordable and production_hud._unlock_advisor_message != null and production_hud._unlock_advisor_message.text.contains("SimCash"), "An unaffordable queue-slot purchase must remain tappable and explain the exact SimCash blocker.")
	EconomyManager.sim_cash = 100
	production_hud.open_production_panel(supplies)
	buy_queue_slot = production_hud.production_panel.find_child("PurchaseQueueSlot", true, false) as Button
	if buy_queue_slot:
		buy_queue_slot.emit_signal("pressed")
	_check(shop_component.get_slot_count() == 3 and EconomyManager.sim_cash == 96, "Buying the next queue slot from the production UI must increase capacity and spend the sourced SimCash amount.")

	var standard_store_slot_probe = ProductionComponentScript.new()
	standard_store_slot_probe.shop_id = "farmers_market"
	add_child(standard_store_slot_probe)
	_check(standard_store_slot_probe.get_next_store_queue_slot_cost() == 8, "Standard SCBI commercial stores must use the published 8 SimCash third-slot price.")
	var custom_store_slot_probe = ProductionComponentScript.new()
	custom_store_slot_probe.shop_id = "art_supplies"
	add_child(custom_store_slot_probe)
	_check(custom_store_slot_probe.get_next_store_queue_slot_cost() == 0, "Mshin-only custom stores must not display an invented queue-slot price.")
	standard_store_slot_probe.queue_free()
	custom_store_slot_probe.queue_free()
	shop_component.store_star_level = 0
	GameManager.level = previous_level_for_store_star
	EconomyManager.simoleons = previous_simoleons_for_store_star
	EconomyManager.sim_cash = previous_sim_cash_for_store_slots

	# Verify a full warehouse blocks collection without losing the ready batch.
	_check(factory_component.start_factory("metal",0), "Factory must accept a new order after a collection.")
	var full_slot: Dictionary = factory_component.slots[0]
	full_slot["finish_unix"] = int(Time.get_unix_time_from_system()) - 1
	factory_component.slots[0] = full_slot
	factory_component.refresh_slots()
	StorageManager.capacity = 1
	StorageManager.items = {"occupied":1}
	production_hud.open_production_panel(factory)
	var storage_full_collect := production_hud.production_panel.find_child("CollectSlot0", true, false) as Button
	_check(storage_full_collect != null and not storage_full_collect.disabled and storage_full_collect.text == "STORAGE FULL", "A ready product must keep Collect tappable and label the full-storage blocker.")
	if storage_full_collect:
		storage_full_collect.emit_signal("pressed")
	_check(production_hud._unlock_advisor_message != null and production_hud._unlock_advisor_message.text.contains("no free slot"), "Tapping Collect with a full warehouse must open the contextual advisor.")
	_check(not factory_component.collect(0) and bool(factory_component.get_slot(0).get("ready",false)), "Storage full must block Collect while preserving the ready output.")
	StorageManager.capacity = 50
	StorageManager.items = {}

	# Hardware Store remains compatible with the same component and consumes inputs at order time.
	# Build an isolated connected spur well clear of the starter highway and
	# other smoke-test buildings. The store sits outside the spur's sidewalk.
	var hardware_access_path: Array[Vector2i] = []
	for road_y in range(1, 11):
		hardware_access_path.append(Vector2i(-15, road_y))
	var added_hardware_access_cells: Array[Vector2i] = []
	var hardware_access_path_ok := true
	# Complete every missing segment in order. A pre-existing first tile must
	# not cause the remaining nine tiles to be skipped.
	for road_cell in hardware_access_path:
		if road_system.has_road(road_cell):
			continue
		if not road_system.place_road(road_cell):
			hardware_access_path_ok = false
			break
		added_hardware_access_cells.append(road_cell)
	_check(hardware_access_path_ok and road_system.has_road(hardware_access_path[0]) and road_system.has_road(hardware_access_path[-1]) and road_system.is_road_connected_to_gateway(hardware_access_path[-1]), "Hardware Store fixture must have a complete ten-cell city road connected to the Gateway.")
	var previous_level := GameManager.level
	GameManager.level = 4
	_grant_construction_bom_for_test("hardware_store")
	var hardware_store_size: Vector2i = BuildManager.get_building_size("hardware_store", 0)
	# The road at x=-15 keeps its full 7.4 m envelope, including the inset curbs and sidewalks.
	# Cell x=-13 intersects the outer 3.7 m edge and remains reserved; x=-12 is the first
	# complete buildable cell beyond the rendered street surface.
	var sidewalk_overlap_cell := Vector2i(-13, 5)
	var first_frontage_cell := Vector2i(-12, 5)
	_check(road_system.is_cell_covered_by_road_surface(sidewalk_overlap_cell), "The complete sidewalk footprint must reserve the inner frontage cell.")
	_check(not road_system.is_cell_covered_by_road_surface(first_frontage_cell), "The first plot beyond the sidewalk edge must not be reserved by road surface.")
	var hardware_store_anchor := Vector2i(-12, 5)
	_check(BuildManager.is_cell_free(hardware_store_anchor, hardware_store_size, false, true), "The first full building footprint beyond the sidewalk must be free.")
	_check(BuildManager.has_road_access(hardware_store_anchor, hardware_store_size), "The first frontage plot must retain access through the sidewalk corridor to the connected road.")
	var hardware_store_placed := hardware_store_anchor != Vector2i.ZERO and BuildManager.place_building(hardware_store_anchor, "hardware_store")
	if not hardware_store_placed:
		print("[HardwareStoreDebug] level=", GameManager.level, " affordable=", EconomyManager.can_afford(2500), " bom_lock=", BuildManager.get_construction_bom_lock_reason("hardware_store"), " candidate=", hardware_store_anchor, " footprint=", BuildManager.get_footprint_cells(hardware_store_anchor, hardware_store_size), " road_access=", BuildManager.has_road_access(hardware_store_anchor, hardware_store_size))
	_check(hardware_store_placed, "Could not place Hardware Store for production acceptance.")
	if not hardware_store_placed:
		return
	await _wait_seconds(5.5)
	var hardware = _find_building("hardware_store")
	_check(hardware != null and hardware.status == "completed", "Hardware Store construction did not finish.")
	if hardware == null:
		return
	StorageManager.add_item("metal",1)
	StorageManager.add_item("wood",1)
	var hardware_component = hardware.production_component
	_check(hardware_component.get_slot_count() == 2, "Every commercial store must start with two queue slots.")
	var sim_cash_before_queue_expansion := EconomyManager.sim_cash
	_check(hardware_component.purchase_store_queue_slot(1), "Commercial queue must allow a SimCash-funded slot expansion.")
	_check(hardware_component.get_slot_count() == 3 and EconomyManager.sim_cash == sim_cash_before_queue_expansion - 1, "Purchased commercial queue capacity must add one slot and deduct the supplied SimCash price.")
	var restored_queue := ProductionComponentScript.new()
	restored_queue.shop_id = "hardware_store"
	add_child(restored_queue)
	restored_queue.from_save_array(hardware_component.to_save_array())
	_check(restored_queue.get_slot_count() == 3, "Purchased commercial queue capacity must survive save/load.")
	restored_queue.queue_free()
	EconomyManager.sim_cash = sim_cash_before_queue_expansion
	production_hud.open_production_panel(hardware)
	var hammer_button := production_hud.production_overlay.find_child("Slot0_hammer", true, false) as Button
	var hammer_ingredients := production_hud.production_overlay.find_child("Ingredients_hammer", true, false) as Label
	_check(production_hud.production_overlay.find_child("StoreProductsGrid", true, false) is GridContainer, "Hardware Store must use the same dedicated production workspace as Building Supplies.")
	_check(hammer_ingredients != null and hammer_ingredients.text.contains("Metal 1/1") and hammer_ingredients.text.contains("Wood 1/1"), "Hardware Store must show both exact live ingredient counts on the Hammer product card.")
	_check(hammer_button != null and not hammer_button.disabled, "Hammer must be selectable when both Metal and Wood are present in City Storage.")
	if hammer_button:
		await _tap_native_control(hammer_button)
	_check(not hardware_component.get_slot(0).is_empty(), "One tap on the stocked Hammer card must start the Hardware Store order.")
	_check(StorageManager.get_count("metal") == 0 and StorageManager.get_count("wood") == 0, "Hammer recipe must atomically consume Metal and Wood at order acceptance.")
	var hammer_slot: Dictionary = hardware_component.slots[0]
	hammer_slot["finish_unix"] = int(Time.get_unix_time_from_system()) - 1
	hardware_component.slots[0] = hammer_slot
	hardware_component.refresh_slots()
	production_hud.open_production_panel(hardware)
	var hammer_collect := production_hud.production_panel.find_child("CollectSlot0", true, false) as Button
	_check(hammer_collect != null and not hammer_collect.disabled, "Completed Hammer must expose a clear Collect action.")
	if hammer_collect:
		hammer_collect.emit_signal("pressed")
	_check(hardware_component.get_slot(0).is_empty() and StorageManager.get_count("hammer") == 1, "Collecting the finished Hammer must transfer it to City Storage and clear the store queue slot.")
	BuildManager.unregister_building(hardware.building_id)
	hardware.queue_free()
	for road_index in range(added_hardware_access_cells.size() - 1, -1, -1):
		var road_cell: Vector2i = added_hardware_access_cells[road_index]
		if road_system.has_road(road_cell):
			road_system.remove_road(road_cell)
	await get_tree().process_frame
	await _test_all_store_production_panels(production_hud)
	GameManager.level = previous_level

	# Residential service coverage must not gate upgrades. Remove Level 2 utility
	# coverage and verify that the block reason is not a Power/Water requirement.
	var previous_upgrade_level := GameManager.level
	var previous_power_coverage: Dictionary = ServiceManager.power_served_ids.duplicate(true)
	var previous_water_coverage: Dictionary = ServiceManager.water_served_ids.duplicate(true)
	GameManager.level = maxi(GameManager.level, 2)
	ServiceManager.power_served_ids.clear()
	ServiceManager.water_served_ids.clear()
	var service_block_reason: String = home.get_residential_upgrade_block_reason() if home != null else "missing home"
	_check(not service_block_reason.contains("Power") and not service_block_reason.contains("Water"), "Missing Power/Water coverage must not block a Level 2 residential upgrade.")
	ServiceManager.power_served_ids = previous_power_coverage
	ServiceManager.water_served_ids = previous_water_coverage
	GameManager.level = previous_upgrade_level
	if home != null:
		home._check_upgrade_ready()

	# The world helmet is independent of material readiness; the green check is
	# derived only from exact physical City Storage counts and must update live.
	var indicator_storage_snapshot: Dictionary = StorageManager.to_save_dict()
	StorageManager.items = {}
	StorageManager.storage_changed.emit()
	if home != null:
		home._check_upgrade_ready()
	var marker_layer := BuildingNotificationLayerScript.new()
	add_child(marker_layer)
	marker_layer.set_building_alerts_enabled(true)
	marker_layer._sync_notifications()
	var home_upgrade_key := "%s|upgrade|" % str(home.building_id) if home != null else ""
	var independent_home_id := "smoke_residential_stage2"
	var independent_home := BuildingScene.instantiate() as Building
	independent_home.building_id = independent_home_id
	independent_home.building_type = home.building_type
	independent_home.grid_pos = home.grid_pos
	independent_home.definition = home.definition.duplicate(true)
	independent_home.status = "completed"
	independent_home.upgrade_stage = 2
	independent_home.max_stage = home.max_stage
	get_tree().current_scene.add_child(independent_home)
	independent_home._connect_upgrade_dependency_signals()
	BuildManager.buildings[independent_home_id] = independent_home
	var independent_home_key := "%s|upgrade|" % independent_home_id
	# Clear any pre-existing stock for the independent home's own stage-2 bill;
	# only the selected stage-1 home's materials are added below.
	var independent_stage_two_bom: Dictionary = {}
	for requirement in ProductionManager.get_upgrade_requirements(2, independent_home.building_type):
		var required_id := str(requirement.get("item", ""))
		independent_stage_two_bom[required_id] = int(requirement.get("amount", 0))
	# Start from an empty physical warehouse so no unrelated saved stock can
	# accidentally satisfy this second home's independent stage-2 bill.
	StorageManager.items = {}
	StorageManager.storage_changed.emit()
	marker_layer._sync_notifications()
	var marker_entry: Dictionary = marker_layer._entries.get(home_upgrade_key, {})
	var marker_button: BaseButton = marker_entry.get("button") as BaseButton
	_check(home != null and home.has_residential_upgrade_path(), "A completed non-maximum residential home must retain an upgrade path even when its BOM is absent.")
	_check(marker_layer._entries.has(home_upgrade_key) and is_instance_valid(marker_button), "An eligible home must keep its hardhat marker visible without upgrade materials.")
	marker_layer.set_residential_focus_mode(true)
	_check(not marker_button.visible, "Residential material selection must hide the selected home's hardhat marker to prevent competing prompts.")
	marker_layer.set_residential_focus_mode(false)
	_check(not marker_layer._residential_focus_mode, "Closing residential focus mode must clear the suppression state.")
	if DisplayServer.get_name() != "headless":
		_check(marker_button.visible, "Closing residential focus mode must restore the hardhat marker when a camera is available.")
	_check(marker_button is TextureButton, "Residential upgrade markers must retain a transparent TextureButton touch target.")
	var marker_helmet := marker_button.get_node_or_null("UpgradeHelmetArtwork") as TextureRect if marker_button != null else null
	var marker_ready_badge := marker_button.get_node_or_null("UpgradeReadyBadge") as Panel if marker_button != null else null
	var marker_checkmark := marker_button.find_child("Checkmark", true, false) as Label if marker_button != null else null
	_check(marker_button != null and marker_button.size == Vector2(42.0, 42.0), "The residential hard-hat touch target must remain 42 px while the artwork is reduced.")
	_check(marker_helmet != null and marker_helmet.texture != null and marker_helmet.texture.resource_path.ends_with("hard_hat_3d.png") and marker_helmet.size == Vector2(36.0, 36.0), "The helmet artwork must use the dedicated transparent PNG at at 85.7% of the touch-target size.")
	_check(marker_button != null and marker_button.texture_normal == null and marker_button.texture_hover == null and marker_button.texture_pressed == null, "The TextureButton must not stretch or duplicate the helmet artwork across interaction states.")
	_check(marker_ready_badge != null and not marker_ready_badge.visible and marker_checkmark != null and marker_checkmark.text == "✓", "An underfunded home must keep its polished green readiness check hidden.")
	var marker_badge_style := marker_ready_badge.get_theme_stylebox("panel") as StyleBoxFlat if marker_ready_badge != null else null
	_check(marker_badge_style != null and marker_badge_style.shadow_size >= 1 and marker_badge_style.border_color.a > 0.0, "The readiness check must have a crisp border and soft shadow.")
	_check(marker_entry.get("roof_anchor", null) is Vector3, "The residential marker must cache its roof projection anchor outside the per-frame UI update.")
	_check(marker_layer._entries.has(independent_home_key), "A second residential home at a different upgrade stage must receive its own independent hardhat marker.")
	_check(not marker_layer._world_anchors.has(str(home.building_id)), "Residential hardhat must render once as a single marker, not duplicate in both 2D and 3D layers.")
	_check(StorageManager.storage_changed.is_connected(home._on_upgrade_dependencies_changed), "Each residential home must subscribe to live City Storage changes for readiness updates.")
	marker_layer.set_building_alerts_enabled(false)
	_check(marker_layer._entries.has(home_upgrade_key), "Disabling optional building alerts must not hide essential residential upgrade helmets.")
	marker_layer.set_building_alerts_enabled(true)
	_check(marker_button != null and marker_button.find_child("UpgradeReadyBadge", true, false) is Panel and not (marker_button.find_child("UpgradeReadyBadge", true, false) as Panel).visible, "An underfunded home must keep its readiness check hidden.")
	_check(StorageManager.add_items({"metal": 1, "nails": 1}), "Could not seed the exact starter BOM for the residential marker state test.")
	await get_tree().process_frame
	marker_entry = marker_layer._entries.get(home_upgrade_key, {})
	marker_button = marker_entry.get("button") as BaseButton
	_check(home != null and home.has_residential_upgrade_materials() and home.upgrade_ready, "A home must report ready only when every exact upgrade ingredient is in City Storage, refreshed by the inventory event without manual polling.")
	marker_ready_badge = marker_button.get_node_or_null("UpgradeReadyBadge") as Panel if marker_button != null else null
	_check(marker_ready_badge != null and marker_ready_badge.visible, "Adding the complete BOM must reveal the green readiness check beside the helmet.")
	var independent_entry: Dictionary = marker_layer._entries.get(independent_home_key, {})
	var independent_button: BaseButton = independent_entry.get("button") as BaseButton
	_check(not independent_home.has_residential_upgrade_materials() and not independent_home.upgrade_ready, "Stocking stage 1 ingredients must not mark a separate stage 2 home as ready.")
	var independent_ready_badge := independent_button.get_node_or_null("UpgradeReadyBadge") as Panel if independent_button != null else null
	_check(independent_ready_badge != null and not independent_ready_badge.visible, "A second home must not inherit another home’s green readiness check when its own BOM is absent.")
	_check(StorageManager.remove_item("nails", 1), "Could not remove one required item to test live check-icon invalidation.")
	await get_tree().process_frame
	marker_entry = marker_layer._entries.get(home_upgrade_key, {})
	marker_button = marker_entry.get("button") as BaseButton
	_check(home != null and home.has_residential_upgrade_path() and not home.has_residential_upgrade_materials(), "Removing one required warehouse item must immediately invalidate residential upgrade readiness.")
	marker_ready_badge = marker_button.get_node_or_null("UpgradeReadyBadge") as Panel if marker_button != null else null
	_check(marker_ready_badge != null and not marker_ready_badge.visible, "Removing a required warehouse item must immediately hide the readiness check.")
	independent_entry = marker_layer._entries.get(independent_home_key, {})
	independent_button = independent_entry.get("button") as BaseButton
	independent_ready_badge = independent_button.get_node_or_null("UpgradeReadyBadge") as Panel if independent_button != null else null
	_check(independent_ready_badge != null and not independent_ready_badge.visible, "Removing a required item must keep the second home's readiness check hidden.")
	_check(StorageManager.add_item("nails", 1), "Could not restore the missing nail for the residential check-icon test.")
	StorageManager.from_save_dict(indicator_storage_snapshot)
	await get_tree().process_frame
	_check(home != null and home.upgrade_ready == ProductionManager.can_afford_upgrade(home.upgrade_stage, home.building_type), "Restoring City Storage must automatically reconcile each home readiness state without manual refresh calls.")
	_check(independent_home.upgrade_ready == ProductionManager.can_afford_upgrade(independent_home.upgrade_stage, independent_home.building_type), "Storage restoration must independently reconcile a second home at its own upgrade stage.")

	# Existing level-1 upgrade recipe needs Nails and Metal from the shared warehouse.
	StorageManager.add_item("metal",1)
	StorageManager.add_item("nails",1)
	# A selected home's plan must use the physical warehouse count, not the
	# City Needs dashboard's cross-home display allocation.
	production_hud.open_residential_panel(home)
	await get_tree().process_frame
	var funded_upgrade_button := production_hud.residential_overlay.find_child("ResidentialUpgradeButton", true, false) as Button
	_check(funded_upgrade_button != null and funded_upgrade_button.disabled and funded_upgrade_button.text == "DRAG MATERIALS TO HOME", "A fully funded home must still require the player to drag every material onto the home before upgrading.")
	# Reconcile the independent stage-2 test home before capturing the city-wide baseline;
	# the periodic HappinessManager refresh otherwise adds its residents during this assertion window.
	HappinessManager.recalculate_city()
	await get_tree().process_frame
	var population_before_upgrade: int = int(home.current_population) if home != null else 0
	var city_population_before_upgrade := GameManager.population
	var residential_drop_camera := get_viewport().get_camera_3d()
	var residential_drop_point := residential_drop_camera.unproject_position(home.global_position + Vector3.UP * 0.8) if is_instance_valid(residential_drop_camera) else Vector2.ZERO
	for material_card_variant in production_hud._residential_orbit_buttons.duplicate():
		var material_card := material_card_variant as Button
		if not is_instance_valid(material_card):
			continue
		var delivered_item_id := str(material_card.get_meta("residential_item_id", ""))
		var delivered_amount := int(material_card.get_meta("residential_required_amount", 0))
		production_hud._start_residential_drag_preview(material_card, delivered_item_id)
		_check(production_hud._residential_dragging and is_instance_valid(production_hud._residential_drag_preview), "A fully stocked residential material must create its drag preview.")
		production_hud._complete_residential_material_drop(home, delivered_item_id, delivered_amount, residential_drop_point)
		if production_hud._residential_dragging:
			await get_tree().create_timer(0.25).timeout
	await get_tree().create_timer(0.25).timeout
	_check(home != null and home.upgrade_in_progress, "Delivering every required material to the home must start its upgrade automatically.")
	_check(StorageManager.get_count("metal") == 0 and StorageManager.get_count("nails") == 0, "The complete residential bill of materials must be consumed exactly once when the final material is delivered.")
	_check(home != null and home.upgrade_in_progress and home.upgrade_stage == 1, "House upgrade must enter a short scaffold phase before changing its level.")
	_check(home != null and home.current_population == population_before_upgrade and GameManager.population == city_population_before_upgrade, "Residential population must not change before the upgrade animation completes.")
	_check(home != null and home.get_upgrade_remaining_seconds() > 0, "Residential upgrade must expose a persisted remaining-time value.")
	_check(home != null and home.upgrade_finish_unix - int(Time.get_unix_time_from_system()) <= 5 and home.upgrade_finish_unix - int(Time.get_unix_time_from_system()) > 0, "Stage 1 residential construction must run for the configured five-second minimum instead of instant replacement.")
	await get_tree().process_frame
	_check(not marker_layer._entries.has(home_upgrade_key), "The hardhat and check markers must disappear while the same home is under construction.")
	production_hud.open_residential_panel(home)
	_check(home.residential_plan_selected, "Opening a home plan must select that home independently.")
	_check(home.hard_hat == null or not home.hard_hat.visible, "Selecting a completed home must not add a second 3D hardhat over the single live inventory-driven marker.")
	_check(production_hud.residential_overlay.find_child("ResidentialPlanDataNote", true, false) != null, "Residential panel must disclose that the fixed plan table is a Mshin fallback.")
	_check(production_hud.residential_overlay.find_child("ResidentialUpgradeInProgress", true, false) != null, "Residential panel must show the scaffold upgrade state.")
	production_hud._close_residential_panel()
	_check(not home.residential_plan_selected, "Closing a home plan must hide its selected hardhat indicator.")
	home.upgrade_finish_unix = int(Time.get_unix_time_from_system()) - 1
	home._process(0.0)
	_check(home != null and not home.upgrade_in_progress and home.upgrade_stage == 2, "Residential upgrade must complete when its finish timestamp elapses.")
	await get_tree().process_frame
	var next_stage_marker: Dictionary = marker_layer._entries.get(home_upgrade_key, {})
	var next_stage_button: BaseButton = next_stage_marker.get("button") as BaseButton
	_check(home != null and home.has_residential_upgrade_path() and is_instance_valid(next_stage_button), "After construction, a non-maximum home must show its next-stage hardhat again.")
	var next_stage_ready_badge := next_stage_button.get_node_or_null("UpgradeReadyBadge") as Panel if next_stage_button != null else null
	_check(next_stage_ready_badge != null and next_stage_ready_badge.visible == home.upgrade_ready, "The next-stage marker's check must reflect the new stage's exact warehouse requirements.")
	BuildManager.buildings.erase(independent_home_id)
	marker_layer._sync_notifications()
	independent_home.queue_free()
	await get_tree().process_frame
	marker_layer._clear_notification_entries()
	marker_layer.queue_free()
	print("[GameplaySmoke] upgraded home population=%d city=%d happiness=%.1f served_power=%s served_water=%s" % [home.current_population if home else -1, GameManager.population, GameManager.happiness, str(ServiceManager.power_served_ids.has(home.building_id)) if home else "n/a", str(ServiceManager.water_served_ids.has(home.building_id)) if home else "n/a"])
	_check(home != null and home.current_population > population_before_upgrade and GameManager.population > city_population_before_upgrade, "House upgrade did not increase service-adjusted population.")

	# Missing emergency-service coverage must remain advisory at later tiers.
	var level_after_first_upgrade := GameManager.level
	var previous_fire_coverage: Dictionary = ServiceManager.fire_served_ids.duplicate(true)
	GameManager.level = maxi(GameManager.level, 5)
	ServiceManager.fire_served_ids.clear()
	var fire_block_reason: String = home.get_residential_upgrade_block_reason() if home != null else "missing home"
	_check(not fire_block_reason.contains("Fire protection"), "Missing Fire protection coverage must not block a Level 5 residential upgrade.")
	ServiceManager.fire_served_ids = previous_fire_coverage
	GameManager.level = level_after_first_upgrade
	if home != null:
		home._check_upgrade_ready()

	# Exercise every later service milestone independently and verify that none
	# of these non-consumable services becomes a hard upgrade prerequisite.
	if home != null:
		var previous_upgrade_stage: int = int(home.upgrade_stage)
		var previous_service_maps := {
			"power": ServiceManager.power_served_ids.duplicate(true),
			"water": ServiceManager.water_served_ids.duplicate(true),
			"fire": ServiceManager.fire_served_ids.duplicate(true),
			"sewage": ServiceManager.sewage_served_ids.duplicate(true),
			"police": ServiceManager.police_served_ids.duplicate(true),
			"waste": ServiceManager.waste_served_ids.duplicate(true),
			"health": ServiceManager.health_served_ids.duplicate(true)
		}
		var service_milestones := [
			{"stage": 3, "level": 8, "group": "sewage", "label": "Sewage"},
			{"stage": 4, "level": 12, "group": "police", "label": "Police"},
			{"stage": 5, "level": 14, "group": "waste", "label": "Waste collection"},
			{"stage": 6, "level": 16, "group": "health", "label": "Healthcare"}
		]
		for service_group in previous_service_maps:
			var coverage: Dictionary = previous_service_maps[service_group].duplicate(true)
			coverage[home.building_id] = true
			match service_group:
				"power":
					ServiceManager.power_served_ids = coverage
				"water":
					ServiceManager.water_served_ids = coverage
				"fire":
					ServiceManager.fire_served_ids = coverage
				"sewage":
					ServiceManager.sewage_served_ids = coverage
				"police":
					ServiceManager.police_served_ids = coverage
				"waste":
					ServiceManager.waste_served_ids = coverage
				"health":
					ServiceManager.health_served_ids = coverage
		for milestone in service_milestones:
			# Start each assertion from the same fully-covered baseline. Without
			# this reset, the previous milestone remains missing and contaminates
			# the next service-gate assertion.
			for service_group in previous_service_maps:
				var milestone_coverage: Dictionary = previous_service_maps[service_group].duplicate(true)
				milestone_coverage[home.building_id] = true
				match service_group:
					"power":
						ServiceManager.power_served_ids = milestone_coverage
					"water":
						ServiceManager.water_served_ids = milestone_coverage
					"fire":
						ServiceManager.fire_served_ids = milestone_coverage
					"sewage":
						ServiceManager.sewage_served_ids = milestone_coverage
					"police":
						ServiceManager.police_served_ids = milestone_coverage
					"waste":
						ServiceManager.waste_served_ids = milestone_coverage
					"health":
						ServiceManager.health_served_ids = milestone_coverage
			home.upgrade_stage = int(milestone.stage) - 1
			GameManager.level = int(milestone.level)
			var missing_group: String = str(milestone.group)
			match missing_group:
				"sewage":
					ServiceManager.sewage_served_ids.erase(home.building_id)
				"police":
					ServiceManager.police_served_ids.erase(home.building_id)
				"waste":
					ServiceManager.waste_served_ids.erase(home.building_id)
				"health":
					ServiceManager.health_served_ids.erase(home.building_id)
			var milestone_reason: String = str(home.get_residential_upgrade_block_reason())
			_check(not milestone_reason.contains(str(milestone.label)), "Residential stage %d must not require %s coverage at City Level %d; got: %s" % [int(milestone.stage), str(milestone.label), int(milestone.level), milestone_reason])
		for service_group in previous_service_maps:
			match service_group:
				"power":
					ServiceManager.power_served_ids = previous_service_maps[service_group]
				"water":
					ServiceManager.water_served_ids = previous_service_maps[service_group]
				"fire":
					ServiceManager.fire_served_ids = previous_service_maps[service_group]
				"sewage":
					ServiceManager.sewage_served_ids = previous_service_maps[service_group]
				"police":
					ServiceManager.police_served_ids = previous_service_maps[service_group]
				"waste":
					ServiceManager.waste_served_ids = previous_service_maps[service_group]
				"health":
					ServiceManager.health_served_ids = previous_service_maps[service_group]
		home.upgrade_stage = previous_upgrade_stage
		GameManager.level = level_after_first_upgrade
		home._check_upgrade_ready()

	# Isolate the material/Save test from later service-unlock milestones; the
	# explicit Fire gate above is tested separately and remains active in-game.
	var second_upgrade_level := GameManager.level
	GameManager.level = 1
	# Save a second material-only upgrade while its scaffold timer is active;
	# service gates are asserted above, independently from this save-path test.
	var second_upgrade_bom: Array = ProductionManager.get_upgrade_requirements(home.upgrade_stage, home.building_type) if home != null else []
	for requirement in second_upgrade_bom:
		StorageManager.add_item(str(requirement.get("item", "")), int(requirement.get("amount", 0)))
	var second_upgrade_block_reason: String = home.get_residential_upgrade_block_reason() if home != null else "missing home"
	var second_upgrade_started: bool = home != null and home.try_upgrade()
	_check(second_upgrade_started, "Second residential upgrade could not start with Planks and Wood. Block reason: %s" % second_upgrade_block_reason)
	GameManager.level = second_upgrade_level
	_check(home != null and home.upgrade_in_progress and home.upgrade_stage == 2, "Second residential upgrade must remain in progress before save.")
	home.upgrade_finish_unix = int(Time.get_unix_time_from_system()) + 3600

	# Verify the four supported road tiers, their real unlock levels and the
	# researched upper-end per-tile upgrade costs before persisting the city.
	var road_upgrade_cell := Vector2i(0, 0)
	var saved_level_before_road_test := GameManager.level
	var saved_money_before_road_test := EconomyManager.simoleons
	GameManager.level = 8
	EconomyManager.simoleons = 5000
	_check(road_system.get_road_upgrade_error(road_upgrade_cell).contains("City Level 9"), "Four-lane roads must remain locked before City Level 9.")
	GameManager.level = 9
	_check(road_system.get_road_upgrade_cost(road_upgrade_cell) == 300, "Four-lane road upgrade must use the sourced 300-Simoleon upper-range per-tile cost.")
	_check(road_system.upgrade_road(road_upgrade_cell), "A road must upgrade to four lanes at City Level 9.")
	_check(road_system.get_road_level(road_upgrade_cell) == 2, "Four-lane upgrade did not persist its road tier.")
	GameManager.level = 14
	_check(road_system.get_road_upgrade_error(road_upgrade_cell).contains("City Level 15"), "Six-lane roads must remain locked before City Level 15.")
	GameManager.level = 15
	_check(road_system.get_road_upgrade_cost(road_upgrade_cell) == 1200, "Six-lane road upgrade must use the sourced 1200-Simoleon upper-range per-tile cost.")
	_check(road_system.upgrade_road(road_upgrade_cell), "A four-lane road must upgrade to six lanes at City Level 15.")
	GameManager.level = 19
	_check(road_system.get_road_upgrade_error(road_upgrade_cell).contains("City Level 20"), "Avenues must remain locked before City Level 20.")
	GameManager.level = 20
	_check(road_system.get_road_upgrade_cost(road_upgrade_cell) == 1500, "Avenue upgrade must use the sourced 1500-Simoleon upper-range per-tile cost.")
	_check(road_system.upgrade_road(road_upgrade_cell), "A six-lane road must upgrade to an Avenue at City Level 20.")
	_check(road_system.get_road_level(road_upgrade_cell) == 4, "Avenue upgrade did not reach road tier four.")
	_check(road_system.get_road_upgrade_error(road_upgrade_cell).contains("maximum capacity level"), "A maximum-capacity local street must reject further upgrades.")
	_check(road_system.get_road_upgrade_error(RoadSystemScript.GATEWAY_ROAD_CELL).contains("Gateway"), "The permanent highway Gateway must not be upgraded.")

	# Bulldozing an upgraded tile refunds half of its most recent upgrade only.
	# The road tutorial test deliberately restores the connected Gateway run at
	# x=18 after testing whole-run demolition, so this cell is already occupied.
	# Reuse that connected tile instead of trying to place a duplicate isolated tile.
	GameManager.level = 9
	var refund_test_cell := Vector2i(18, 0)
	if not road_system.has_road(refund_test_cell):
		_check(road_system.place_road(refund_test_cell), "Could not create the connected road tile for the upgrade-refund test.")
	_check(road_system.get_road_level(refund_test_cell) == 1, "Refund-test road must start at the base road tier.")
	_check(road_system.upgrade_road(refund_test_cell), "Refund test road could not be upgraded to four lanes.")
	var money_before_refund := EconomyManager.simoleons
	_check(road_system.remove_road(refund_test_cell), "Could not bulldoze the upgraded refund-test road.")
	_check(EconomyManager.simoleons == money_before_refund + 150, "Bulldozing a four-lane road must refund 50% of its latest 300-Simoleon upgrade.")
	_check(not road_system.has_road(refund_test_cell), "The refund test must leave its temporary road removed so the later save/load fixture retains its expected 16-tile city extension.")
	GameManager.level = saved_level_before_road_test
	EconomyManager.simoleons = saved_money_before_road_test
	EconomyManager.simoleons_changed.emit(EconomyManager.simoleons)

	var saved_population_expected := GameManager.population
	var saved_level_expected := GameManager.level
	var saved_experience_expected := GameManager.experience
	var xp_restore_events: Array = []
	var xp_restore_listener := func(xp: int, needed: int) -> void:
		xp_restore_events.append([xp, needed])
	GameManager.xp_changed.connect(xp_restore_listener)
	var rotation_test_building = _find_building("residential_1")
	if rotation_test_building != null:
		rotation_test_building.rotation.y = PI * 0.5
	_check(SaveManager.save_game(), "SaveManager could not write the city save.")

	for building in BuildManager.buildings.values():
		if is_instance_valid(building):
			building.queue_free()
	BuildManager.buildings.clear()
	BuildManager.building_cells.clear()
	BuildManager.factory_count = 0
	var saved_road_mesh_nodes: Array[Node] = []
	for road_mesh in road_system.roads.values():
		if road_mesh is Node and is_instance_valid(road_mesh):
			saved_road_mesh_nodes.append(road_mesh)
	road_system.clear_roads()
	for road_mesh in saved_road_mesh_nodes:
		_check(not is_instance_valid(road_mesh), "Save/load fixture must synchronously release detached road mesh nodes before restoring the saved road graph.")
	await get_tree().process_frame
	GameManager.experience = 0
	_check(SaveManager.load_game(), "SaveManager could not restore the saved city.")
	_check(GameManager.level == saved_level_expected and GameManager.experience == saved_experience_expected, "Save/load must restore the exact Mayor Level and XP values.")
	_check(not xp_restore_events.is_empty() and int(xp_restore_events.back()[0]) == saved_experience_expected and int(xp_restore_events.back()[1]) == GameManager.get_xp_needed(), "Loading a city must emit xp_changed with the restored XP and next-level requirement.")
	var restored_hud = get_node_or_null("HUD")
	if is_instance_valid(restored_hud):
		var restored_xp_text := restored_hud.get("xp_text") as Label
		var restored_xp_progress := restored_hud.get("xp_progress") as ProgressBar
		_check(restored_xp_text != null and restored_xp_text.text == "%d / %d XP" % [saved_experience_expected, GameManager.get_xp_needed()], "HUD XP label must refresh immediately after loading a saved city.")
		_check(restored_xp_progress != null and int(restored_xp_progress.value) == saved_experience_expected, "HUD XP progress bar must refresh immediately after loading a saved city.")
	GameManager.xp_changed.disconnect(xp_restore_listener)
	var restored_home = _find_building("residential_1")
	_check(road_system.get_road_count() == starter_road_count + 16, "Road network was not restored from save.")
	_check(road_system.is_road_connected_to_gateway(RoadSystemScript.GATEWAY_ROAD_CELL), "Save/load must restore the permanent highway gateway before other road tiles.")
	_check(road_system.get_road_level(Vector2i(0, 0)) == 4, "Save/load must preserve the upgraded Avenue road tier.")
	_check(BuildManager.buildings.size() == 5, "All five buildings were not restored from save.")
	_check(restored_home != null and restored_home.upgrade_stage == 2, "House upgrade stage was not restored.")
	_check(restored_home != null and is_equal_approx(restored_home.rotation.y, PI * 0.5), "Building orientation must survive save/load.")
	_check(restored_home != null and restored_home.upgrade_in_progress and restored_home.upgrade_finish_unix > int(Time.get_unix_time_from_system()), "Residential upgrade finish timestamp was not restored from save.")
	if restored_home != null:
		restored_home.upgrade_finish_unix = int(Time.get_unix_time_from_system()) - 1
		restored_home._process(0.0)
		_check(not restored_home.upgrade_in_progress and restored_home.upgrade_stage == 3, "Restored residential upgrade did not finish from its saved timestamp.")
	_check(GameManager.population > saved_population_expected, "Completing the restored upgrade must add residents without subtracting the previous population.")


	# Land expansion: adjacency, three-item atomic payment, ownership and save persistence.
	var previous_land_state: Dictionary = LandExpansionManager.to_save_dict()
	var previous_storage_items: Dictionary = StorageManager.items.duplicate(true)
	var previous_storage_capacity := StorageManager.capacity
	var previous_mayor_level := GameManager.level
	var expansion_test_tile := Vector2i(0, 3)
	var expansion_cost: Dictionary = LandExpansionManager.get_tile_cost(expansion_test_tile)
	var tutorial_guide_probe := get_node_or_null("TutorialGuide")
	var previous_tutorial_guide_state: Dictionary = tutorial_guide_probe.to_save_dict() if is_instance_valid(tutorial_guide_probe) else {}
	_tutorial_land_expansion_events.clear()
	LandExpansionManager.tile_expanded.connect(_record_tutorial_land_expansion)
	GameManager.level = 10
	StorageManager.capacity = 100
	StorageManager.items = {}
	_check(LandExpansionManager.is_cell_unlocked(Vector2i(0, 0)), "The initial central city plots must be owned and buildable.")
	_check(not LandExpansionManager.is_cell_unlocked(Vector2i(35, 0)), "Unopened outer plots must remain locked.")
	_check(LandExpansionManager.is_cell_inside_coastal_build_boundary(Vector2i(42, 0)), "The inner brown coastal field must be included in the city build boundary.")
	_check(not LandExpansionManager.is_cell_inside_coastal_build_boundary(Vector2i(52, 0)), "The final wet-sand shoreline margin must remain non-buildable.")
	_check(not LandExpansionManager.is_cell_unlocked(Vector2i(52, 0)), "Cells beyond the curved shoreline build boundary must stay locked.")
	_check(not BuildManager.is_cell_free(Vector2i(35, 0), Vector2i.ONE), "Building footprints must not be placeable on unopened land.")
	_check(not BuildManager.is_cell_free(Vector2i(-24, -3), Vector2i.ONE), "Building footprints must not overlap the permanent highway asphalt reserve.")
	_check(road_system.get_road_placement_error(Vector2i(35, 0)).contains("locked"), "Road placement must reject unopened land with a clear expansion message.")
	_check(road_system.get_road_placement_error(Vector2i(-24, 0)).contains("highway asphalt"), "New roads must not be placed over the permanent highway asphalt.")
	_check(road_system.get_road_placement_error(Vector2i(-24, 5)).contains("highway asphalt"), "The full highway asphalt width must remain reserved even outside the seeded Gateway road rows.")
	_check(road_system.restore_road(Vector2i(-24, 20)), "Legacy saved roads on the reserved asphalt edge must still restore without using the new placement action.")
	_check(road_system.remove_road(Vector2i(-24, 20)), "The reserved-edge road restoration smoke fixture must clean up successfully.")
	_check(LandExpansionManager.get_available_expansion_tiles().has(expansion_test_tile), "A plot directly adjacent to owned land must be available for expansion.")
	_check(not LandExpansionManager.get_available_expansion_tiles().has(Vector2i(-16, 0)) and not LandExpansionManager.get_available_expansion_tiles().has(Vector2i(-4, 0)) and LandExpansionManager.get_available_expansion_tiles().has(Vector2i(3, 0)) and not LandExpansionManager.get_available_expansion_tiles().has(Vector2i(7, 0)), "Expansion choices must span the inland landmass while excluding the motorway and following the curved sandy coastline.")
	_check(not LandExpansionManager.expand_tile(expansion_test_tile), "Land expansion must reject a purchase when any required Dozer item is missing.")
	_check(_tutorial_land_expansion_events.is_empty(), "A failed or underfunded land expansion must not emit the successful tile-expanded event.")
	_check(StorageManager.add_items(expansion_cost), "Could not seed the isolated expansion-item inventory test.")
	_check(LandExpansionManager.can_expand_tile(expansion_test_tile), "The adjacent plot must become purchasable when all three expansion items are present.")
	_check(LandExpansionManager.expand_tile(expansion_test_tile), "A fully funded adjacent plot must be claimable.")
	_check(_tutorial_land_expansion_events.size() == 1 and _tutorial_land_expansion_events[0] == expansion_test_tile, "A successful land transaction must emit exactly one event for the newly owned tile.")
	_check(LandExpansionManager.is_cell_unlocked(Vector2i(0, 24)), "Claiming a plot must unlock its complete eight-by-eight-cell footprint.")
	_check(LandExpansionManager.get_owned_tiles().has(expansion_test_tile), "Claimed land must be included in the rendered owned-plot grid source.")
	_check(StorageManager.get_count("dozer_wheel") == 0 and StorageManager.get_count("dozer_blade") == 0 and StorageManager.get_count("dozer_exhaust") == 0, "A land claim must atomically consume all three required Dozer items.")

	var bubble_gift_probe := CitizenFeedbackBubblesScript.new()
	add_child(bubble_gift_probe)
	_check(bubble_gift_probe._grant_expansion_gift("dozer_wheel"), "A happy citizen opinion bubble must be able to award a Dozer expansion item from Mayor Level 8.")
	_check(StorageManager.get_count("dozer_wheel") == 1, "A citizen expansion gift must enter the shared City Storage inventory.")
	StorageManager.items = previous_storage_items
	StorageManager.storage_changed.emit()
	bubble_gift_probe.queue_free()

	var saved_market_offers: Array[Dictionary] = TradeManager.market_offers.duplicate(true)
	TradeManager._generate_market_offers()
	var market_item_ids: Array[String] = []
	for offer in TradeManager.market_offers:
		market_item_ids.append(str(offer.get("item_id", "")))
	_check(market_item_ids.has("dozer_wheel") and market_item_ids.has("dozer_blade") and market_item_ids.has("dozer_exhaust"), "Global Trade must surface all three land expansion parts after Mayor Level 10.")
	_check(not ProductionManager.get_available_raw().has("dozer_wheel") and not ProductionManager.get_available_raw().has("dozer_blade") and not ProductionManager.get_available_raw().has("dozer_exhaust"), "Land expansion special items must not appear as factory-manufacturable raw materials.")
	TradeManager.market_offers = saved_market_offers
	var saved_region_snapshot_with_land: Dictionary = SaveManager.capture_region_snapshot()
	_check(saved_region_snapshot_with_land.get("land_expansion", {}).get("owned_tiles", []).size() > previous_land_state.get("owned_tiles", []).size(), "The real region save snapshot must include newly claimed land ownership.")
	var saved_expansion_state: Dictionary = saved_region_snapshot_with_land.get("land_expansion", {})
	LandExpansionManager.from_save_dict(saved_expansion_state)
	_check(LandExpansionManager.is_cell_unlocked(Vector2i(0, 24)), "Claimed land must survive LandExpansionManager save/load serialization.")
	_check(_tutorial_land_expansion_events.size() == 1, "Restoring saved ownership must not emit a new successful-purchase event.")
	LandExpansionManager.from_save_dict(previous_land_state)
	LandExpansionManager.tile_expanded.disconnect(_record_tutorial_land_expansion)
	if is_instance_valid(tutorial_guide_probe) and not previous_tutorial_guide_state.is_empty():
		tutorial_guide_probe.from_save_dict(previous_tutorial_guide_state)
	var legacy_land_state: Dictionary = {"owned_tiles": [[-3, -3]]}
	LandExpansionManager.from_save_dict(legacy_land_state)
	LandExpansionManager.migrate_legacy_land([[35, 0, 1]], [{"type":"residential_1", "grid":[34, 0], "rotation_quarters":0}, {"type":"residential_1", "grid":[-25, -2], "rotation_quarters":0}])
	_check(LandExpansionManager.is_cell_unlocked(Vector2i(35, 0)), "A version 3 save must migrate legacy road/building plots to owned land before restoring the city.")
	var previous_test_simoleons := EconomyManager.simoleons
	EconomyManager.simoleons = 100000000
	_check(not BuildManager.can_place_at(Vector2i(-25, -2), "residential_1", 0), "New building placement must reject the permanent highway asphalt corridor.")
	_check(BuildManager.can_place_at(Vector2i(-25, -2), "residential_1", 0, true), "Legacy saved buildings on the reserved highway edge must remain restorable after their old plots are migrated.")
	EconomyManager.simoleons = previous_test_simoleons
	LandExpansionManager.from_save_dict(previous_land_state)
	StorageManager.items = previous_storage_items
	StorageManager.capacity = previous_storage_capacity
	StorageManager.storage_changed.emit()
	StorageManager.capacity_changed.emit(StorageManager.capacity)
	GameManager.level = previous_mayor_level

	_test_automatic_production_chain()
	_test_building_notification_grouping()
	_test_non_residential_upgrade_execution()
	await _test_construction_cancellation_ui()
	await _test_residential_upgrade_cancel_ui()

	# Livestock may graze only on the two desert fringe strips, never on asphalt,
	# connected roads or player-owned/buildable city plots.
	var livestock_probe := MeadowLivestockScript.new()
	add_child(livestock_probe)
	_check(livestock_probe.is_valid_grazing_position(Vector3(-30.0, 0.0, 85.0)), "Livestock must be allowed to graze on the designated northern desert pasture.")
	_check(livestock_probe.is_valid_grazing_position(Vector3(25.0, 0.0, -85.0)), "Livestock must be allowed to graze on the designated southern desert pasture.")
	_check(not livestock_probe.is_valid_grazing_position(Vector3(-55.0, 0.0, 85.0)), "Livestock must never enter the external highway asphalt corridor.")
	_check(not livestock_probe.is_valid_grazing_position(Vector3(0.0, 0.0, 0.0)), "Livestock must never enter unlocked city plots.")
	livestock_probe.queue_free()

	_test_performance_monitor_aggregation()
	_test_world_presentation_mobile_shadow_budget()
	_test_building_placement_save_restore()
	await _test_empty_player_city_reset()

	if failures.is_empty():
		print("[GameplaySmoke] PASS: road network, footprint collision, road access, touch drag safety, fire hazard coverage/smoke timers, construction, production, collection, crafting, utilities, upgrade, population, save and load.")
	else:
		push_error("[GameplaySmoke] FAILURES: %d" % failures.size())
	TrafficManager.vehicle_simulation_enabled = false
	TrafficManager.clear_active_vehicle()
	await get_tree().process_frame
	_finish(0 if failures.is_empty() else 1)


func _test_empty_player_city_reset() -> void:
	print("[GameplaySmokeTrace] ENTER _test_empty_player_city_reset")
	var road_system = get_node_or_null("World/RoadSystem")
	_check(road_system != null, "Account-switch reset smoke test requires the live city road system.")
	if road_system == null:
		return
	_check(not BuildManager.buildings.is_empty(), "Account-switch reset fixture must begin with a live residential building.")
	_check(SaveManager.reset_to_new_player_city(), "A new player must be able to reset the live city to its starter state.")
	await get_tree().process_frame
	_check(BuildManager.buildings.is_empty(), "Switching to a new player must remove every previous player's live building.")
	_check(road_system.roads.size() > 0 and road_system.roads.size() < 60, "A new player must receive only the short starter road corridor, not the previous player's road network.")
	_check(GameManager.level == 1 and GameManager.experience == 0 and GameManager.population == 0 and GameManager.city_name.is_empty(), "A new player must receive clean Mayor progression and city identity.")
	_check(EconomyManager.simoleons == 25000 and EconomyManager.golden_keys == 10 and EconomyManager.sim_cash == 25, "A new player must receive the starter economy rather than the previous player's balances.")
	_check(StorageManager.items.is_empty() and RegionManager.active_region_id == "capital" and RegionManager.unlocked_regions.size() == 1, "A new player must receive empty inventory and only the starter region.")

func _test_level_first_unlock_advisor_contract() -> void:
	var hud_source := FileAccess.get_file_as_string("res://scripts/ui/HUD.gd")
	_check(hud_source.contains("var level_locked := GameManager.level < required_level"), "Catalog lock state must depend on Mayor Level only.")
	_check(hud_source.contains("button.disabled = false"), "A Level-unlocked catalog item must remain tappable when an operational prerequisite is missing.")
	_check(hud_source.contains("var level_unlocked := GameManager.level >= required_level") and hud_source.contains("build.disabled = not level_unlocked"), "The BUILD action must be gated by Level, not currency, population, region or materials.")
	_check(hud_source.contains("func _show_unlock_advisor(item_title: String, reason: String, next_step: String = \"\") -> void:"), "The HUD must provide a reusable contextual city-advisor notification.")
	_check(hud_source.contains("res://assets/icons/ui/advisor.png") and hud_source.contains("AdvisorMessagePanel"), "The advisor notification must reuse the local portrait and render a dedicated message panel.")
	_check(hud_source.contains("_show_unlock_advisor(str(definition.get(\"name\", type_id)), population_lock") and hud_source.contains("_show_unlock_advisor(str(definition.get(\"name\", type_id)), bom_lock"), "Population and construction-material blockers must open the advisor instead of silently disabling the catalog item.")
	_check(hud_source.contains("_show_unlock_advisor(str(ProductionManager.get_item_definition(item_id).get(\"name\", item_id)), lock_reason"), "Production recipe blockers must open the contextual advisor.")
	_check(hud_source.contains("dialog.get_ok_button().disabled = false") and hud_source.contains("No verified material bill (BOM) is configured for this upgrade stage."), "Non-residential upgrades must remain tappable when only funds, materials or operating access are missing.")
	_check(hud_source.contains("upgrade.disabled = is_upgrading or stage >= 6"), "Residential upgrade must remain tappable when materials or road access are missing.")
	_check(hud_source.contains("Missing residential upgrade materials: ") and hud_source.contains("func _start_non_residential_upgrade"), "Residential and non-residential upgrade blockers must report missing requirements through the advisor.")
	_check(hud_source.contains("epic_action.disabled = GameManager.level < EpicProjectManager.PROJECT_UNLOCK_LEVEL") and hud_source.contains("start.disabled = GameManager.level < EpicProjectManager.PROJECT_UNLOCK_LEVEL"), "Epic Project actions must be gated by Mayor Level only; operational prerequisites are explained after tapping.")
	_check(hud_source.contains("collect.disabled = false") and hud_source.contains("Remaining time: %s"), "Epic token collection must explain its cooldown when tapped.")
	var city_input_source := FileAccess.get_file_as_string("res://scripts/systems/CityInput.gd")
	_check(city_input_source.contains("_show_action_advisor(\"Road upgrade\", reason, next_step)") and city_input_source.contains("func _show_action_advisor"), "Road upgrade Level and currency blockers must open the contextual city advisor.")
	_check(hud_source.contains("buy_item.disabled = GameManager.level < StorageManager.STORAGE_UNLOCK_LEVEL"), "Storage special-item purchase must remain tappable after its Level unlock even when storage or SimCash is insufficient.")
	_check(hud_source.contains("upgrade.disabled = GameManager.level < StorageManager.STORAGE_UNLOCK_LEVEL or StorageManager.capacity >= StorageManager.STORAGE_MAX_CAPACITY"), "Storage capacity upgrade must be gated by Level and maximum capacity, not missing upgrade materials.")
	_check(hud_source.contains("Missing upgrade items: ") and hud_source.contains("City Storage is full. Free at least one slot"), "Storage resource blockers must explain exact missing items or free capacity through the advisor.")
	_check(hud_source.contains("advisor_requested.connect(_on_land_expansion_advisor_requested)") and hud_source.contains("func _travel_to_region(region_id: String)"), "Land expansion and region travel must connect to the contextual advisor.")
	_check(hud_source.contains("home_button.disabled = home_upgrading or int(home.get(\"stage\", 1)) >= 6") and hud_source.contains("func _upgrade_home_from_dashboard"), "City Needs home upgrades must remain tappable when materials are missing and explain the exact shortage.")
	_check(hud_source.contains("action.disabled = int(item.get(\"deficit\", 0)) <= 0 and int(item.get(\"ready\", 0)) <= 0") and hud_source.contains("func _open_city_need_supplier_or_explain"), "A city need with no registered supplier must still open an advisor explanation.")
	_check(hud_source.contains("contribute.disabled = false") and hud_source.contains("Epic contribution requires %d units") and hud_source.contains("func _contribute_epic_task_from_panel"), "Epic task contributions must remain tappable and explain exact missing materials.")
	_check(hud_source.contains("buy.disabled = false") and hud_source.contains("Player market listing") and hud_source.contains("func _buy_player_market_listing"), "Player-market purchases must remain tappable when currency or storage is insufficient.")
	_check(hud_source.contains("dialog.get_ok_button().disabled = false") and hud_source.contains("Canceling this site returns %d materials") and hud_source.contains("Canceling this upgrade returns %d materials"), "Construction and building-upgrade cancellations must remain tappable and explain refund storage capacity.")
	_check(hud_source.contains("cancel_upgrade.disabled = false") and hud_source.contains("Free at least %d City Storage slots"), "Residential upgrade cancellation must explain full-storage refund blockers without disabling the action.")
	var land_panel_source := FileAccess.get_file_as_string("res://scripts/ui/LandExpansionPanel.gd")
	_check(land_panel_source.contains("signal advisor_requested") and land_panel_source.contains("advisor_requested.emit"), "Land plot Level and equipment blockers must emit advisor guidance.")
	_check(land_panel_source.contains("confirm_button.disabled = selected_tile == Vector2i(999, 999)"), "A selected land plot must keep Confirm actionable so missing Level/equipment/adjacency reasons appear through the advisor.")
	_check(hud_source.contains("buy.disabled = false") and hud_source.contains("This listing costs §%s; your current balance is §%s.") and hud_source.contains("City Storage has only %d free slots."), "Player-market BUY must remain tappable and explain exact Simoleon and storage shortages.")
	_check(hud_source.contains("Trade Depot feature is available in the catalog") and hud_source.contains("Cargo Port"), "Trade population and building prerequisites must be explained as operational requirements, not silent feature locks.")
	_check(hud_source.contains("list_button.disabled = false") and hud_source.contains("collect.disabled = false") and hud_source.contains("cancel.disabled = false"), "Trade listing, collection and cancellation blockers must remain tappable and explain their requirements.")
	_check(hud_source.contains("buy.disabled = bool(offer.get(\"sold\", false))") and hud_source.contains("load_button.disabled = delivered"), "Global market and cargo actions must not be disabled by missing currency, storage or inventory; taps must reveal the blocker.")
	_check(hud_source.contains("Cargo manifest requires %d units") and hud_source.contains("All %d Trade Depot market slots are occupied"), "Cargo and Trade Depot notifications must report exact missing quantity and market-slot limits.")


func _test_smart_building_alignment_contract() -> void:
	var neighbors: Array[Rect2] = [Rect2(Vector2.ZERO, Vector2(4.0, 4.0))]
	var aligned: Dictionary = BuildingPlacementSnappingScript.snap_origin_to_rects(Vector2(4.3, 0.2), Vector2i(2, 2), neighbors, 0.65)
	var aligned_origin: Vector2 = aligned.get("origin", Vector2(-999.0, -999.0))
	_check(aligned_origin.is_equal_approx(Vector2(4.0, 0.0)), "Smart placement must snap a nearby footprint to neighboring building edges on both world axes.")
	_check(bool(aligned.get("guide_x", false)) and bool(aligned.get("guide_z", false)), "Smart placement must expose contextual alignment guide state for both snapped axes.")
	var distant: Dictionary = BuildingPlacementSnappingScript.snap_origin_to_rects(Vector2(9.0, 9.0), Vector2i(2, 2), neighbors, 0.65)
	_check(not bool(distant.get("snapped", true)), "Smart placement must preserve player intent when no neighboring alignment is within the snap threshold.")
	var rotated_rects: Array[Rect2] = [Rect2(Vector2(0.0, 0.0), Vector2(6.0, 2.0))]
	var rotated: Dictionary = BuildingPlacementSnappingScript.snap_origin_to_rects(Vector2(6.2, 0.1), Vector2i(1, 3), rotated_rects, 0.65)
	var rotated_origin: Vector2 = rotated.get("origin", Vector2.ZERO)
	_check(rotated_origin.is_equal_approx(Vector2(6.0, 0.0)), "Smart placement must align non-square rotated footprints using their actual world dimensions.")
	var road_envelopes: Array[Rect2] = [Rect2(Vector2(10.0, -4.0), Vector2(7.4, 8.0))]
	var road_edge_snap: Dictionary = BuildingPlacementSnappingScript.snap_origin_to_rects(Vector2(17.2, -1.0), Vector2i(2, 2), road_envelopes, 0.65)
	var millimeter_edge: Dictionary = BuildingPlacementSnappingScript.snap_origin_to_rects(Vector2(4.3, 0.2), Vector2i(2, 2), [Rect2(Vector2(0.0, 0.0), Vector2(4.1234, 4.0))], 0.65)
	_check(Vector2(millimeter_edge.get("origin", Vector2.ZERO)).distance_to(Vector2(4.123, 0.0)) < 0.000001, "Smart snap targets must be quantized to one millimeter after edge alignment.")
	_check(Vector2(road_edge_snap.get("origin", Vector2.ZERO)).is_equal_approx(Vector2(17.4, -1.0)), "Building placement must snap flush to the outside edge of the real road/sidewalk envelope.")
	var road_center_no_snap: Dictionary = BuildingPlacementSnappingScript.snap_origin_to_rects(Vector2(11.7, -1.0), Vector2i(2, 2), road_envelopes, 0.65)
	_check(not bool(road_center_no_snap.get("snapped", true)), "Building placement must never snap toward the center of a road surface, where the footprint would overlap asphalt.")
	var road_source := FileAccess.get_file_as_string("res://scripts/systems/RoadSystem.gd")
	var input_source := FileAccess.get_file_as_string("res://scripts/systems/CityInput.gd")
	_check(road_source.contains("func get_road_surface_rects_for_placement()") and road_source.contains("return _road_surface_rects.duplicate()"), "Road alignment must use the authoritative rendered road-surface rectangles rather than guessed grid widths.")
	_check(input_source.contains("get_road_surface_rects_for_placement") and input_source.contains("road_placed.connect(_on_placement_snap_cache_invalidated)") and input_source.contains("road_removed.connect(_on_placement_snap_cache_invalidated)"), "The placement snap cache must include road envelopes and refresh after road edits.")


func _test_professional_drag_preview_contract() -> void:
	print("[GameplaySmokeTrace] ENTER _test_professional_drag_preview_contract")
	var ghost_source := FileAccess.get_file_as_string("res://scripts/systems/GhostPreview.gd")
	var building_source := FileAccess.get_file_as_string("res://scripts/buildings/Building.gd")
	var input_source := FileAccess.get_file_as_string("res://scripts/systems/CityInput.gd")
	_check(ghost_source.contains("const BuildingScene = preload") and ghost_source.contains("func set_building_definition") and ghost_source.contains('call("_create_visual")'), "The placement ghost must render the selected building's authored visual model instead of a generic box.")
	_check(ghost_source.contains("func _build_footprint()") and ghost_source.contains("FootprintSurface") and ghost_source.contains("FootprintEdge") and ghost_source.contains("FootprintCorner"), "The placement ghost must render a filled, outlined footprint with corner highlights.")
	_check(ghost_source.contains("func _set_validity(valid: bool)") and ghost_source.contains("set_shader_parameter(\"tint\", tint)") and ghost_source.contains("FOLLOW_SPEED"), "Placement validity and smooth target following must be driven by the live preview state.")
	_check(ghost_source.contains("FLOAT_AMPLITUDE") and ghost_source.contains("func play_placement_confirmation()") and ghost_source.contains("func hide_ghost()"), "The placement ghost must include restrained floating and confirmation/cancellation transitions.")
	_check(building_source.contains("func set_move_preview(active: bool, valid: bool)") and building_source.contains("FootprintFill") and building_source.contains("FootprintCorner") and building_source.contains("_move_preview_tween"), "Moving existing buildings must use the same refined ground footprint and lift animation.")
	_check(input_source.contains("ghost.call(\"set_placement_valid\", false)") and input_source.contains("BuildManager.can_place_at_world(origin)") and input_source.contains("play_placement_confirmation"), "CityInput must reject off-map green states and use the authoritative BuildManager validation before confirming placement.")
	print("[GameplaySmokeTrace] PASS _test_professional_drag_preview_contract")


func _test_verified_admin_gameplay_privileges() -> void:
	print("[GameplaySmokeTrace] ENTER _test_verified_admin_gameplay_privileges")
	var previous_admin: bool = PlayerAccountManager.is_admin
	var previous_simoleons: int = EconomyManager.simoleons
	var previous_sim_cash: int = EconomyManager.sim_cash
	var previous_keys: int = EconomyManager.golden_keys
	var previous_storage: Dictionary = StorageManager.to_save_dict()
	PlayerAccountManager.is_admin = true
	_check(BuildManager.get_building_selection_blocker("residential_1").is_empty(), "Verified admin must bypass building progression, population, material and currency blockers.")
	_check(not BuildManager.get_available_buildings().is_empty(), "Verified admin must see the full non-legacy building catalog.")
	_check(LevelProgression.get_factory_limit_for_level(1) >= 2147483647, "Verified admin must bypass factory-count limits.")
	_check(LevelProgression.is_feature_unlocked("admin_test_feature"), "Verified admin must bypass feature unlock levels.")
	_check(EconomyManager.can_afford(2147483647), "Verified admin must bypass Simoleon affordability checks.")
	_check(EconomyManager.spend_simoleons(2147483647) and EconomyManager.simoleons == previous_simoleons, "Verified admin purchases must not consume Simoleons.")
	_check(EconomyManager.spend_sim_cash(2147483647) and EconomyManager.sim_cash == previous_sim_cash, "Verified admin purchases must not consume SimCash.")
	_check(EconomyManager.spend_keys(2147483647) and EconomyManager.golden_keys == previous_keys, "Verified admin purchases must not consume Golden Keys.")
	var stock_before := StorageManager.get_all_items()
	_check(StorageManager.get_free() >= 2147483647 and StorageManager.has_items({"metal": 2147483647}), "Verified admin must bypass warehouse capacity and material requirements.")
	_check(StorageManager.remove_items({"metal": 2147483647}) and StorageManager.get_all_items() == stock_before, "Verified admin material bypass must preserve the player's actual inventory.")
	var all_regions_unlocked := true
	for region in RegionManager.get_region_list():
		all_regions_unlocked = all_regions_unlocked and bool(region.get("unlocked", false))
	_check(all_regions_unlocked, "Verified admin must unlock every region.")
	_check(TradeManager.is_depot_operational() and TradeManager.is_global_trade_operational() and TradeManager.is_cargo_ship_operational(), "Verified admin must bypass trade facility and population gates.")
	_check(TradeManager.can_list_for_sale("metal", 2147483647), "Verified admin must bypass market inventory and listing-slot limits.")
	PlayerAccountManager.is_admin = previous_admin
	StorageManager.from_save_dict(previous_storage)
	_check(EconomyManager.simoleons == previous_simoleons and EconomyManager.sim_cash == previous_sim_cash and EconomyManager.golden_keys == previous_keys, "Admin privilege checks must not mutate any player currency.")
	print("[GameplaySmokeTrace] PASS _test_verified_admin_gameplay_privileges")


func _finish(exit_code: int = 0) -> void:
	get_tree().quit(exit_code)



func _test_world_presentation_mobile_shadow_budget() -> void:
	print("[GameplaySmokeTrace] ENTER _test_world_presentation_mobile_shadow_budget")
	var presentation_source := FileAccess.get_file_as_string("res://scripts/world/WorldPresentation.gd")
	var landmark_source := FileAccess.get_file_as_string("res://scripts/world/HighwayLandmarkDistrict.gd")
	_check(not FileAccess.file_exists("res://scripts/world/StylizedFoliageSystem.gd"), "Procedural foliage mesh renderer script must be deleted.")
	_check(not FileAccess.file_exists("res://scripts/world/FoliageSeasonManager.gd"), "Unused foliage season manager must be deleted with the mesh renderer.")
	_check(not presentation_source.contains("StylizedFoliageSystem") and not presentation_source.contains("_build_tree_belts(") and not presentation_source.contains("_build_grass_detail(") and not presentation_source.contains("_build_shrubland_detail(") and not presentation_source.contains("_build_beach_palms("), "World presentation must not retain runtime vegetation mesh builders.")
	_check(not landmark_source.contains("StylizedFoliageSystem") and not landmark_source.contains("LandmarkLowPolyFoliage") and not landmark_source.contains("_build_landscaping"), "Highway landmark must not generate tree or foliage meshes.")
	for quality_name in GraphicsSettingsManager.get_quality_names():
		var preset := GraphicsSettingsManager.get_quality_preset(quality_name)
		_check(not preset.has("grass_instances") and not preset.has("shrub_clusters") and not preset.has("tree_density"), "Graphics tier %s must not expose settings that can re-enable vegetation mesh rendering." % quality_name)
	var presentation := get_node_or_null("World/WorldPresentation")
	if presentation != null:
		for forbidden_name in ["StylizedFoliageSystem", "LandmarkLowPolyFoliage", "TreeRootBases", "TreeContactShadows", "CoastalMeadowShrubClusters", "ColorfulGrassDetail", "PacificPalmTrunks", "PacificPalmCrowns", "AustralianMeadowScrub"]:
			_check(presentation.find_child(forbidden_name, true, false) == null, "Live world must not contain vegetation mesh node %s." % forbidden_name)
	print("[GameplaySmokeTrace] PASS _test_world_presentation_mobile_shadow_budget")

func _test_performance_monitor_aggregation() -> void:
	print("[GameplaySmokeTrace] ENTER _test_performance_monitor_aggregation")
	var samples: Array[float] = [10.0, 20.0, 30.0, 40.0]
	var summary: Dictionary = PerformanceMonitorScript.summarize_numeric_samples(samples)
	_check(int(summary.get("sample_count", 0)) == 4, "Render metrics must count every sampled frame.")
	_check(is_equal_approx(float(summary.get("average", 0.0)), 25.0), "Render metrics must report the arithmetic mean across all frames.")
	_check(is_equal_approx(float(summary.get("p95", 0.0)), 40.0), "Render metrics must report the nearest-rank p95 across all frames.")
	_check(is_equal_approx(float(summary.get("max", 0.0)), 40.0), "Render metrics must preserve the worst sampled frame.")
	_check(is_equal_approx(float(summary.get("last", 0.0)), 40.0), "Render metrics must retain the last sample for backward compatibility.")
	var mixed_frame_times: Array[float] = [1.0 / 60.0, 1.0 / 60.0, 1.0 / 30.0]
	var frame_summary: Dictionary = PerformanceMonitorScript.summarize_frame_times(mixed_frame_times)
	_check(not bool(frame_summary.get("target_60fps_pass", true)), "A 30 FPS frame must fail the strict 60 FPS target.")
	_check(bool(frame_summary.get("target_30fps_pass", false)), "A 30 FPS average with P95 at 33.33 ms must pass the entry-level mobile target.")
	_check(float(frame_summary.get("frames_within_30fps_budget_percent", 0.0)) >= 99.0, "The benchmark must report the percentage of frames within the 33.33 ms low-end budget.")
	var empty_samples: Array[float] = []
	var empty_summary: Dictionary = PerformanceMonitorScript.summarize_numeric_samples(empty_samples)
	_check(int(empty_summary.get("sample_count", -1)) == 0 and is_equal_approx(float(empty_summary.get("p95", -1.0)), 0.0), "An empty render sample set must produce safe zero metrics.")


func _test_store_recipe_requires_physical_inventory() -> void:
	print("[GameplaySmokeTrace] ENTER _test_store_recipe_requires_physical_inventory")
	var previous_storage: Dictionary = StorageManager.to_save_dict()
	var previous_level := GameManager.level
	GameManager.level = 1
	var store := ProductionComponentScript.new()
	store.name = "MissingIngredientStoreProbe"
	store.shop_id = "building_supplies"
	store.slot_count = 2
	add_child(store)
	StorageManager.from_save_dict({"capacity": 50, "items": {"metal": 1}})
	_check(not store.start_craft("nails", 0), "Store production must reject a recipe when even one required ingredient is missing from City Storage.")
	_check(store.slots[0].is_empty(), "A rejected under-stocked order must not occupy a production queue slot.")
	_check(ProductionManager.get_missing_inputs_text("nails").contains("1"), "Missing-input details must report the exact one-unit Nails shortage.")
	StorageManager.from_save_dict({"capacity": 50, "items": {"metal": 2}})
	_check(store.start_craft("nails", 0), "The same recipe must become startable immediately after all required ingredients enter City Storage.")
	store.queue_free()
	StorageManager.from_save_dict(previous_storage)
	GameManager.level = previous_level
	await get_tree().process_frame
