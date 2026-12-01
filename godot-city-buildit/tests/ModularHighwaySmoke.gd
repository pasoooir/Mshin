extends SceneTree

const HighwaySystemScript = preload("res://scripts/world/roads/HighwaySystem.gd")
const GatewayConnectorScript = preload("res://scripts/world/roads/GatewayConnector.gd")
const HighwayTunnelPortalsScript = preload("res://scripts/world/roads/HighwayTunnelPortals.gd")

var failures: Array[String] = []


func _initialize() -> void:
	_expect(HighwaySystemScript.LANE_COUNT_PER_CARRIAGEWAY == 7, "The existing motorway must retain seven lanes per direction.")
	_expect(HighwaySystemScript.TOTAL_LANE_COUNT == 14, "The existing motorway must retain all fourteen lanes.")
	_expect(is_equal_approx(HighwaySystemScript.CARRIAGEWAY_WIDTH, 25.9), "Motorway carriageway width must not change.")
	_expect(is_equal_approx(HighwaySystemScript.HIGHWAY_CENTER_X, -85.0), "Motorway position must not change.")
	_expect(is_equal_approx(HighwaySystemScript.SHOULDER_WIDTH, 1.5), "Motorway shoulder width must not change.")

	var full_edge := HighwaySystemScript.get_edge_line_ranges(1, 12.95)
	_expect(full_edge.size() == 1, "Motorway edge lines must remain continuous; the crossing must not cut ramp openings.")
	if full_edge.size() == 1:
		_expect(is_equal_approx(full_edge[0].x, -350.0) and is_equal_approx(full_edge[0].y, 350.0), "Motorway edge lines must cover the full existing length.")

	_expect(is_equal_approx(GatewayConnectorScript.ROAD_WIDTH, 7.4), "The crossing must provide two 3.7 m lanes.")
	_expect(is_equal_approx(GatewayConnectorScript.CROSSING_START_X, -120.0), "The crossing must begin west of both carriageways.")
	_expect(is_equal_approx(GatewayConnectorScript.HIGHWAY_SURFACE_Y, 0.16), "The crossing must meet the unchanged motorway surface level.")
	_expect(GatewayConnectorScript.get_gateway_west_edge().is_equal_approx(Vector3(-46.0, 0.08, -1.0)), "The crossing must meet the city Gateway boundary.")
	var road_source := FileAccess.get_file_as_string("res://scripts/systems/RoadSystem.gd")
	_expect(road_source.contains("const ROAD_HALF_WIDTH_BY_LEVEL: Array[float] = [3.7, 3.7, 3.7, 3.7]"), "Every city road level must retain the same 7.4 m asphalt width.")
	_expect(road_source.contains("const SIDEWALK_WIDTH_BY_LEVEL: Array[float] = [0.12, 0.12, 0.12, 0.12]"), "Every city road level must retain the same sidewalk width.")
	_expect(road_source.contains("maxf(GRID_HALF, road_half_width)"), "Road width must not pinch at perpendicular junctions.")
	_expect(road_source.contains("func _is_starter_access_shadow_cell(") and road_source.contains("hidden_lane.mesh = ArrayMesh.new()"), "The paired starter lane graph must render as one physical asphalt carriageway.")
	_expect(road_source.contains("func _get_render_road_connections("), "Starter lane-pair adjacency must not create visible perpendicular asphalt spurs.")
	var traffic_source := FileAccess.get_file_as_string("res://scripts/autoload/TrafficManager.gd")
	_expect(not traffic_source.contains("ramp_start_z") and not traffic_source.contains("transition_start_z"), "Highway traffic must not use the obsolete auxiliary ramp route.")

	var portal_parent := Node3D.new()
	root.add_child(portal_parent)
	var portal_root := HighwayTunnelPortalsScript.build(portal_parent)
	_expect(portal_root.get_node_or_null("MountainCrown_North") != null, "The north motorway end must be framed by a natural mountain crown.")
	_expect(portal_root.get_node_or_null("MountainCrown_South") != null, "The south motorway end must be framed by a natural mountain crown.")
	_expect(portal_root.get_node_or_null("TunnelPortalStone_North_LeftPier") != null, "The north tunnel must have a visible stone portal.")
	_expect(portal_root.get_node_or_null("TunnelPortalStone_South_LeftPier") != null, "The south tunnel must have a visible stone portal.")
	_expect(portal_root.get_node_or_null("TunnelDarkOpening_North") != null and portal_root.get_node_or_null("TunnelDarkOpening_South") != null, "Both tunnel mouths must have arch-shaped dark openings.")
	_expect(portal_root.get_child_count() >= 90, "Both tunnel mouths must include mountain framing and interior ribs.")

	var highway_source := FileAccess.get_file_as_string("res://scripts/world/roads/HighwaySystem.gd")
	_expect(not highway_source.contains("HighwayRampScript"), "The highway builder must not instantiate ramps.")
	_expect(not highway_source.contains("BridgePier") and not highway_source.contains("BridgeBarrier"), "No bridge piers or barriers may remain in the highway builder.")
	_expect(highway_source.contains("HighwayTunnelPortalsScript.build(root)"), "The highway builder must install the two natural tunnel portals.")
	var ramp_path := "res://scripts/world/roads/HighwayRamp.gd"
	_expect(not FileAccess.file_exists(ramp_path), "The obsolete ramp implementation must be removed.")

	portal_parent.free()
	if failures.is_empty():
		print("[ModularHighwaySmoke] PASS")
		quit(0)
	else:
		for failure in failures:
			push_error("[ModularHighwaySmoke] " + failure)
		quit(1)


func _expect(condition: bool, message: String) -> void:
	if not condition:
		failures.append(message)
