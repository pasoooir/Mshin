extends SceneTree

const RoadSystem = preload("res://scripts/roads_v3/RoadSystemV3.gd")

func _initialize() -> void:
	var roads := RoadSystem.new()
	roads.set_render_scene_nodes_enabled(false)
	if not _require(roads.initialize_gateway(), "canonical highway graph did not initialize"):
		return

	var east: Dictionary = roads.graph.get_path(RoadSystem.HIGHWAY_EASTBOUND_PATH_ID)
	var west: Dictionary = roads.graph.get_path(RoadSystem.HIGHWAY_WESTBOUND_PATH_ID)
	if not _require(not east.is_empty() and not west.is_empty(), "both motorway carriageways must exist"):
		return
	var east_widths: PackedFloat32Array = east.get("widths", PackedFloat32Array())
	var west_widths: PackedFloat32Array = west.get("widths", PackedFloat32Array())
	if not _require(east_widths.size() >= 2 and is_equal_approx(east_widths[0], 14.0), "eastbound four-lane carriageway must be 14m wide"):
		return
	if not _require(west_widths.size() >= 2 and is_equal_approx(west_widths[0], 11.2), "westbound three-lane carriageway must be 11.2m wide"):
		return

	if not _require(is_equal_approx(roads.get_path_shoulder_width(RoadSystem.HIGHWAY_EASTBOUND_PATH_ID), 1.8) and is_equal_approx(roads.get_path_shoulder_width(RoadSystem.HIGHWAY_WESTBOUND_PATH_ID), 1.8), "both carriageways must retain continuous 1.8m shoulders"):
		return
	var routes := roads.get_directional_traffic_routes()
	var east_route: Dictionary = routes.get("eastbound_through", {})
	var west_route: Dictionary = routes.get("westbound_through", {})
	if not _require(int(east_route.get("lane_count", 0)) == 4, "eastbound traffic route must expose four lanes"):
		return
	if not _require(int(west_route.get("lane_count", 0)) == 3, "westbound traffic route must expose three lanes"):
		return
	var east_offsets: Array = east_route.get("lane_offsets", [])
	var west_offsets: Array = west_route.get("lane_offsets", [])
	if not _require(east_offsets.size() == 4 and west_offsets.size() == 3, "traffic lane offsets must total seven"):
		return
	if not _require(int(east_route.get("passing_lane_index", -1)) == 3 and int(west_route.get("passing_lane_index", -1)) == 2, "passing lanes must be valid in both directions"):
		return
	if not _require(is_equal_approx(float(east_route["points"][0].x), -48.3), "eastbound traffic centerline is misaligned"):
		return
	if not _require(is_equal_approx(float(west_route["points"][0].x), -61.7), "westbound traffic centerline is misaligned"):
		return

	var gateway: Dictionary = roads.graph.get_path(RoadSystem.GATEWAY_PATH_ID)
	var gateway_points: PackedVector3Array = gateway.get("points", PackedVector3Array())
	if not _require(gateway_points.size() >= 2 and is_equal_approx(gateway_points[0].x, -41.48), "single city connector must meet the expanded eastbound road edge"):
		return
	var required_ramp_ids := [
		RoadSystem.EASTBOUND_ENTRY_RAMP_ID,
		RoadSystem.EASTBOUND_EXIT_RAMP_ID,
		RoadSystem.WESTBOUND_ENTRY_RAMP_ID,
		RoadSystem.WESTBOUND_EXIT_RAMP_ID
	]
	for ramp_id in required_ramp_ids:
		if not _require(not roads.graph.get_path(ramp_id).is_empty(), "a directional ramp is missing: " + ramp_id):
			return
	var expected_highway_roots: Array[String] = [
		RoadSystem.HIGHWAY_EASTBOUND_PATH_ID,
		RoadSystem.HIGHWAY_WESTBOUND_PATH_ID,
		RoadSystem.GATEWAY_PATH_ID,
		RoadSystem.STARTER_ACCESS_PATH_ID
	]
	expected_highway_roots.append_array(required_ramp_ids)
	for path_id in roads.graph.get_path_ids():
		var id := str(path_id)
		if id.begins_with("__highway_") and not id.contains("#") and not expected_highway_roots.has(id):
			if not _require(false, "unexpected duplicate/experimental highway route remains: " + id):
				return
	if not _require(roads.graph.get_path(RoadSystem.HIGHWAY_CONNECTOR_STUB_PATH_ID).is_empty(), "obsolete highway connector stub must not remain"):
		return

	var gateway_roots := 0
	for path_id in roads.graph.get_path_ids():
		if str(path_id).begins_with(RoadSystem.GATEWAY_PATH_ID) and not str(path_id).contains("#"):
			gateway_roots += 1
	if not _require(gateway_roots == 1, "there must be exactly one canonical urban gateway route"):
		return

	var world_source := FileAccess.get_file_as_string("res://scripts/world/WorldPresentation.gd")
	var traffic_source := FileAccess.get_file_as_string("res://scripts/world/HighwayTrafficVisual.gd")
	if not _require(world_source.contains("HIGHWAY_LANE_COUNT := 7"), "world presentation must declare seven total lanes"):
		return
	if not _require(world_source.contains("HIGHWAY_LANE_DIVIDER_X"), "all lane divider markings must be explicitly generated"):
		return
	if not _require(world_source.contains("range(-58, 59)"), "lane markings must continue through both tunnel portals"):
		return
	if not _require(traffic_source.contains("_get_route_lane_offsets(route)"), "traffic must consume route-specific lane offsets"):
		return
	if not _require(not traffic_source.contains("HIGHWAY_LANE_OFFSETS"), "obsolete fixed three-lane traffic offsets remain"):
		return

	roads.free()
	print("[SevenLaneHighwayAcceptanceSmoke] PASS: 4+3 lane topology, road widths, traffic offsets, connector alignment")
	quit(0)


func _require(condition: bool, message: String) -> bool:
	if condition:
		return true
	push_error("[SevenLaneHighwayAcceptanceSmoke] FAIL: " + message)
	quit(1)
	return false
