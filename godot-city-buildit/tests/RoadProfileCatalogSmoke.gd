extends SceneTree

const RoadProfiles = preload("res://scripts/systems/RoadProfileCatalog.gd")
const PlacementGeometry = preload("res://scripts/systems/BuildingPlacementGeometry.gd")
const RoadSystemScript = preload("res://scripts/systems/RoadSystem.gd")

func _initialize() -> void:
	var failed := false
	if not RoadProfiles.validate_all_profiles():
		push_error("[RoadProfileCatalogSmoke] One or more road profiles have inconsistent widths.")
		failed = true
	if not is_equal_approx(PlacementGeometry.ASPHALT_WIDTH, 7.4):
		push_error("[RoadProfileCatalogSmoke] Legacy city/Gateway envelope changed unexpectedly.")
		failed = true
	if not is_equal_approx(PlacementGeometry.VEHICLE_CARRIAGEWAY_WIDTH, 5.84):
		push_error("[RoadProfileCatalogSmoke] Legacy carriageway width changed unexpectedly.")
		failed = true
	var local_offsets := RoadProfiles.get_lane_center_offsets(RoadProfiles.CLASS_LOCAL)
	if local_offsets.size() != 2 or not is_equal_approx(local_offsets[0], -1.46) or not is_equal_approx(local_offsets[1], 1.46):
		push_error("[RoadProfileCatalogSmoke] Local-road lane centre offsets are invalid.")
		failed = true
	if not is_equal_approx(RoadProfiles.get_driver_lane_offset(RoadProfiles.CLASS_LEGACY_LOCAL), 1.46):
		push_error("[RoadProfileCatalogSmoke] Legacy right-hand driver lane offset must match the rendered carriageway.")
		failed = true
	if not is_equal_approx(RoadProfiles.get_sidewalk_center_offset(RoadProfiles.CLASS_LEGACY_LOCAL), 3.35):
		push_error("[RoadProfileCatalogSmoke] Legacy pedestrian route must follow the rendered sidewalk centre.")
		failed = true
	var legacy_offsets := RoadProfiles.get_lane_center_offsets(RoadProfiles.CLASS_LEGACY_LOCAL)
	if legacy_offsets.size() != 2 or not is_equal_approx(legacy_offsets[0], -1.46) or not is_equal_approx(legacy_offsets[1], 1.46):
		push_error("[RoadProfileCatalogSmoke] Active legacy street must use one centred lane per direction.")
		failed = true
	if RoadProfiles.LEGACY_SUPPORTS_OVERTAKING:
		push_error("[RoadProfileCatalogSmoke] Narrow local streets must not expose a passing lane.")
		failed = true
	var road_system = RoadSystemScript.new()
	var legacy_cross_section: Dictionary = road_system._get_road_cross_section(4, true)
	if not is_equal_approx(float(legacy_cross_section.get("asphalt_width", 0.0)), 7.4):
		push_error("[RoadProfileCatalogSmoke] Road rendering must consume the shared legacy envelope even for upgraded/Gateway tiles.")
		failed = true
	if not is_equal_approx(float(legacy_cross_section.get("vehicle_half_width", 0.0)), 2.92):
		push_error("[RoadProfileCatalogSmoke] Road rendering vehicle half-width diverged from the shared profile.")
		failed = true
	if not is_equal_approx(float(legacy_cross_section.get("driver_lane_offset", 0.0)), 1.46):
		push_error("[RoadProfileCatalogSmoke] Road rendering lane centre diverged from the shared traffic profile.")
		failed = true
	road_system.free()
	var arterial := RoadProfiles.get_profile(RoadProfiles.CLASS_ARTERIAL)
	if int(arterial.get("lane_count", 0)) != 6 or str(arterial.get("centerline", "")) != "double_yellow":
		push_error("[RoadProfileCatalogSmoke] Arterial profile does not describe six lanes and a double-yellow separator.")
		failed = true
	if failed:
		quit(1)
		return
	print("[RoadProfileCatalogSmoke] PASS: class profiles, dimensional sums and legacy compatibility verified.")
	quit(0)
