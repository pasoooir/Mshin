extends SceneTree

const HighwaySystemScript = preload("res://scripts/world/roads/HighwaySystem.gd")
const GatewayConnectorScript = preload("res://scripts/world/roads/GatewayConnector.gd")
const PlacementGeometryScript = preload("res://scripts/systems/BuildingPlacementGeometry.gd")
const HighwayTunnelPortalsScript = preload("res://scripts/world/roads/HighwayTunnelPortals.gd")
const RoadGeometryScript = preload("res://scripts/world/roads/RoadGeometry.gd")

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

	var short_path := PackedVector3Array([Vector3.ZERO, Vector3(1.0, 0.0, 0.0)])
	_expect(RoadGeometryScript.validate_path(short_path, PackedFloat32Array([0.075, 0.075])), "Road ribbon validation must accept 7.5 cm markings such as Gateway center lines.")
	_expect(RoadGeometryScript.validate_path(short_path, PackedFloat32Array([0.08, 0.08])), "Road ribbon validation must accept 8 cm curb strips.")
	_expect(not RoadGeometryScript.validate_path(short_path, PackedFloat32Array([0.005, 0.005])), "Road ribbon validation must reject near-zero widths.")
	_expect(is_equal_approx(PlacementGeometryScript.ASPHALT_WIDTH, 7.4), "The shared city asphalt profile must remain exactly two 3.7 m lanes.")
	_expect(is_equal_approx(GatewayConnectorScript.ROAD_WIDTH, PlacementGeometryScript.ASPHALT_WIDTH), "The highway-to-city crossing must use the shared 7.4 m total road envelope.")
	_expect(is_equal_approx(GatewayConnectorScript.APPROACH_WIDTH, PlacementGeometryScript.ASPHALT_WIDTH), "The approach section must not widen beyond the shared 7.4 m road envelope.")
	var gateway_width_profile := GatewayConnectorScript.get_width_profile()
	_expect(gateway_width_profile.size() == 2, "The Gateway width profile must include its approach and crossing sections.")
	for section_width in gateway_width_profile:
		_expect(is_equal_approx(section_width, PlacementGeometryScript.ASPHALT_WIDTH), "Every Gateway section must remain exactly two-car width.")
	for road_level in range(1, 5):
		_expect(is_equal_approx(PlacementGeometryScript.asphalt_width_for_road_level(road_level), PlacementGeometryScript.ASPHALT_WIDTH), "Player-built road level %d must remain exactly two-car asphalt width." % road_level)

	# Continuous placement geometry: exact sidewalk-edge contact is valid,
	# while any measurable positive-area penetration is a collision.
	var house_rect := PlacementGeometryScript.footprint_world_rect_at(Vector2(0.0, 0.0), Vector2i(2, 2))
	var sidewalk_flush := Rect2(Vector2(4.0, 0.0), Vector2(0.7, 4.0))
	var sidewalk_penetrated := Rect2(Vector2(3.99, 0.0), Vector2(0.7, 4.0))
	_expect(not PlacementGeometryScript.rects_overlap_physical_area(house_rect, sidewalk_flush), "A house may touch the outer sidewalk edge with zero gap and no collision.")
	_expect(PlacementGeometryScript.rects_overlap_physical_area(house_rect, sidewalk_penetrated), "Any positive-area intrusion into the sidewalk must be rejected.")
	var exact_origin := PlacementGeometryScript.world_to_footprint_origin(Vector3(5.25, 0.0, 3.5), Vector2i(2, 2))
	_expect(exact_origin.is_equal_approx(Vector2(3.25, 1.5)), "Sub-grid placement must preserve the exact world-space footprint origin.")

	_expect(is_equal_approx(GatewayConnectorScript.CROSSING_START_X, -120.0), "The crossing must begin west of both carriageways.")
	_expect(is_equal_approx(GatewayConnectorScript.HIGHWAY_SURFACE_Y, 0.16), "The crossing must meet the unchanged motorway surface level.")
	_expect(GatewayConnectorScript.get_gateway_west_edge().is_equal_approx(Vector3(-46.0, 0.08, -1.0)), "The crossing must meet the city Gateway boundary.")
	var road_source := FileAccess.get_file_as_string("res://scripts/systems/RoadSystem.gd")
	var gateway_source := FileAccess.get_file_as_string("res://scripts/world/roads/GatewayConnector.gd")
	var placement_geometry_source := FileAccess.get_file_as_string("res://scripts/systems/BuildingPlacementGeometry.gd")
	_expect(road_source.contains("const MOTORWAY_CARRIAGEWAY_WIDTH: float = PlacementGeometry.ASPHALT_WIDTH") and road_source.contains("var asphalt_width := PlacementGeometry.asphalt_width_for_road_level(level)") and placement_geometry_source.contains("static func asphalt_width_for_road_level(_road_level: int) -> float:") and placement_geometry_source.contains("const ASPHALT_WIDTH: float = 7.4"), "Every city road level must use the shared 7.4 m asphalt width.")
	_expect(road_source.contains("const SIDEWALK_CLEAR_WIDTH: float = PlacementGeometry.SIDEWALK_WIDTH") and placement_geometry_source.contains("const SIDEWALK_WIDTH: float = 0.7") and road_source.contains("func _get_road_cross_section(") and road_source.contains("\"outer_extent\": asphalt_half_width") and road_source.contains("_pedestrian_edge_offset(vehicle_half_width) - CURB_WIDTH * 0.5") and road_source.contains("_pedestrian_edge_offset(vehicle_half_width) + sidewalk_width * 0.5") and road_source.contains("var corner_offset := outer_extent - sidewalk_width * 0.5") and road_source.contains("func _add_intersection_corner_sidewalks(") and road_source.contains("var vehicle_half_width := float(cross_section[\"vehicle_half_width\"])"), "City roads must keep 0.7 m sidewalks and 0.08 m curbs inside the 7.4 m asphalt envelope, including junction corners.")
	_expect(road_source.contains("maxf(GRID_HALF, road_half_width)"), "Road width must not pinch at perpendicular junctions.")
	_expect(road_source.contains("func _is_starter_access_shadow_cell(") and road_source.contains("hidden_lane.mesh = ArrayMesh.new()"), "The paired starter lane graph must render as one physical asphalt carriageway.")
	_expect(road_source.contains("func _get_render_road_connections("), "Starter lane-pair adjacency must not create visible perpendicular asphalt spurs.")
	_expect(gateway_source.contains("CrossingSidewalkLeft") and gateway_source.contains("CrossingSidewalkRight") and gateway_source.contains("get_shared_sidewalk_material") and gateway_source.contains("get_shared_curb_material"), "Gateway approach must render the same inset sidewalks and curbs as city roads.")
	var traffic_source := FileAccess.get_file_as_string("res://scripts/autoload/TrafficManager.gd")
	_expect(not traffic_source.contains("ramp_start_z") and not traffic_source.contains("transition_start_z"), "Highway traffic must not use the obsolete auxiliary ramp route.")

	var portal_source := FileAccess.get_file_as_string("res://scripts/world/roads/HighwayTunnelPortals.gd")
	for required in [
		"const HIGHWAY_END_Z := 350.0",
		"const PORTAL_OFFSET_Z := 338.0",
		"func _add_arch_ring(",
		"func _add_dark_arch(",
		"func _add_tunnel_interior(",
		"MountainCrown_",
		"TunnelPortalStone_"
	]:
		_expect(portal_source.contains(required), "Natural tunnel portal implementation is incomplete: " + required)

	var highway_source := FileAccess.get_file_as_string("res://scripts/world/roads/HighwaySystem.gd")
	_expect(not highway_source.contains("HighwayRampScript"), "The highway builder must not instantiate ramps.")
	_expect(not highway_source.contains("BridgePier") and not highway_source.contains("BridgeBarrier"), "No bridge piers or barriers may remain in the highway builder.")
	_expect(highway_source.contains("HighwayTunnelPortalsScript.build(root)"), "The highway builder must install the two natural tunnel portals.")
	var ramp_path := "res://scripts/world/roads/HighwayRamp.gd"
	_expect(not FileAccess.file_exists(ramp_path), "The obsolete ramp implementation must be removed.")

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
