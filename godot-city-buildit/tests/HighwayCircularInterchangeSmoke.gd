extends SceneTree

const CircularInterchange = preload("res://scripts/world/HighwayCircularInterchange.gd")

var failures: Array[String] = []

func _initialize() -> void:
	var root := Node3D.new()
	var asphalt := StandardMaterial3D.new()
	asphalt.albedo_color = Color("#555C59")
	CircularInterchange.build(root, -55.0, asphalt)

	_expect(root.get_node_or_null("TrumpetVillageUnderpassRoad") != null, "The village road must pass below the existing motorway.")
	_expect(root.get_node_or_null("TrumpetUnderpassRoof") == null, "The open-cut underpass must not render a surface-level slab over the motorway.")
	_expect(root.get_node_or_null("TrumpetMajorLeftTurnLoop") != null, "Exactly one major-left-turn loop must be rendered.")
	_expect(root.get_node_or_null("TrumpetMajorLeftTurnLoop_Edge") != null, "The loop edge must be rendered.")
	_expect(root.get_node_or_null("TrumpetUnderpassPortalJunction") is MeshInstance3D, "The underpass portal must have a triangulated paved junction connecting the three road arms.")
	_expect(root.get_node_or_null("TrumpetCityGatewayJunction") is MeshInstance3D, "The city gateway must have a paved transition joining the ramp to the starter road.")
	_expect(root.get_node_or_null("TrumpetEastboundLoopMerge") is MeshInstance3D
	_expect(root.get_node_or_null("TrumpetEastboundExitDiverge") is MeshInstance3D, "The eastbound exit must share a paved diverge throat with the motorway outer lane.")
	_expect(root.get_node_or_null("TrumpetWestboundExitDiverge") is MeshInstance3D, "The westbound exit must share a paved diverge throat with the motorway outer lane."), "The loop must merge into the eastbound carriageway through a paved junction surface.")
	_expect(root.get_node_or_null("Trumpet_LoopRamp_NE") == null, "The former four-loop cloverleaf must not remain.")
	_expect(root.get_node_or_null("InterchangeCityOverpass") == null, "The former elevated city overpass must be removed.")

	var east_exit := CircularInterchange.get_ramp_path("EastboundDirectExit")
	var west_exit := CircularInterchange.get_ramp_path("WestboundDirectExit")
	var loop_route := CircularInterchange.get_major_left_turn_loop_path()
	_expect(east_exit.size() > 20, "Eastbound direct exit path must be sampled.")
	# Ramp terminals must meet the outer edges of their respective carriageways,
	# not start in the middle of live traffic lanes or overlap the concrete median.
	var east_ramp_start := east_exit[0]
	var west_ramp_start := west_exit[0]
	_expect(is_equal_approx(east_ramp_start.x, -45.3), "Eastbound exit must start outside the eastbound carriageway edge.")
	_expect(is_equal_approx(west_ramp_start.x, -64.7), "Westbound exit must start outside the westbound carriageway edge.")
	_expect(absf(east_ramp_start.x - CircularInterchange.HIGHWAY_EASTBOUND_X) < 3.8, "Eastbound ramp must not overlap the live carriageway surface.")
	_expect(absf(west_ramp_start.x - CircularInterchange.HIGHWAY_WESTBOUND_X) < 3.8, "Westbound ramp must not overlap the live carriageway surface.")

	_expect(west_exit.size() > 20, "Westbound direct exit path must be sampled.")
	_expect(loop_route.size() > 100, "The single major-left-turn loop must be a continuous sampled route.")
	var loop_min_y := 1000.0
	var loop_max_y := -1000.0
	for point in loop_route:
		loop_min_y = minf(loop_min_y, point.y)
		loop_max_y = maxf(loop_max_y, point.y)
	_expect(loop_max_y >= 5.45, "The major loop must cross the motorway on an elevated bridge with 5.5 m deck level.")
	_expect(loop_min_y <= 0.17, "The elevated loop must descend back to the eastbound carriageway.")
	_expect(root.get_node_or_null("TrumpetLoopBridgeConcreteDeck") is MeshInstance3D, "The elevated loop must have a concrete bridge deck.")
	_expect(root.get_node_or_null("TrumpetLoopBridgePier_00") is MeshInstance3D, "The elevated loop must have structural piers.")
	if east_exit.size() > 0:
		_expect(east_exit[east_exit.size() - 1].distance_to(CircularInterchange.GATEWAY) < 0.01, "Eastbound exit must terminate at the permanent city gateway.")
	if west_exit.size() > 0 and loop_route.size() > 0:
		_expect(west_exit[west_exit.size() - 1].distance_to(loop_route[0]) < 0.01, "Westbound direct exit must join the underpass village-road portal.")
		_expect(loop_route[loop_route.size() - 1].distance_to(Vector3(-45.3, 0.16, 220.0)) < 0.01, "The major-left-turn loop must return to the opposite motorway carriageway.")

	_expect(is_equal_approx(CircularInterchange.UNDERPASS_Y, -4.5), "The underpass road level must provide the specified 4.5 m vertical separation from the motorway surface.")
	var gateway_connector := root.get_node_or_null("TrumpetGatewayConnector") as MeshInstance3D
	_expect(gateway_connector != null, "The city approach must connect to the permanent buildable city gateway.")
	if gateway_connector != null and gateway_connector.mesh != null:
		_expect(is_equal_approx(_mesh_start_width(gateway_connector.mesh), CircularInterchange.CITY_ROAD_WIDTH), "Gateway width at the buildable city edge must match a level-one player road.")
		_expect(is_equal_approx(_mesh_end_width(gateway_connector.mesh), CircularInterchange.CITY_ROAD_WIDTH), "The long city approach must remain at player-road width.")
	var gateway_flare := root.get_node_or_null("TrumpetGatewayFlare") as MeshInstance3D
	_expect(gateway_flare != null, "A short, explicit width transition must join the city road to the interchange.")
	if gateway_flare != null and gateway_flare.mesh != null:
		_expect(is_equal_approx(_mesh_start_width(gateway_flare.mesh), CircularInterchange.CITY_ROAD_WIDTH), "The short gateway flare must start at player-road width.")
		_expect(is_equal_approx(_mesh_end_width(gateway_flare.mesh), CircularInterchange.ROAD_WIDTH), "The short gateway flare must finish at full interchange width.")
	var gateway_wide_link := root.get_node_or_null("TrumpetGatewayWideLink") as MeshInstance3D
	_expect(gateway_wide_link != null, "A full-width underpass approach link must continue beyond the seeded starter-road grid.")
	if gateway_wide_link != null and gateway_wide_link.mesh != null:
		_expect(is_equal_approx(_mesh_start_width(gateway_wide_link.mesh), CircularInterchange.ROAD_WIDTH), "The post-grid gateway link must start at full interchange width.")
		_expect(is_equal_approx(_mesh_end_width(gateway_wide_link.mesh), CircularInterchange.ROAD_WIDTH), "The post-grid gateway link must remain full width up to the underpass ramp.")

	var east_ramp := root.get_node_or_null("Trumpet_EastboundDirectExit") as MeshInstance3D
	if east_ramp != null and east_ramp.mesh != null:
		_expect(is_equal_approx(_mesh_start_width(east_ramp.mesh), CircularInterchange.RAMP_WIDTH), "Eastbound ramp must retain full width along the motorway approach.")
		_expect(is_equal_approx(_mesh_end_width(east_ramp.mesh), CircularInterchange.RAMP_WIDTH), "Eastbound ramp must stay full width until the short gateway taper.")
	var east_taper := root.get_node_or_null("Trumpet_EastboundDirectExit_GatewayTaper") as MeshInstance3D
	_expect(east_taper != null, "Eastbound ramp must use a separate short gateway taper.")
	if east_taper != null and east_taper.mesh != null:
		_expect(is_equal_approx(_mesh_start_width(east_taper.mesh), CircularInterchange.RAMP_WIDTH), "Gateway taper must begin at full interchange ramp width.")
		_expect(is_equal_approx(_mesh_end_width(east_taper.mesh), CircularInterchange.CITY_ROAD_WIDTH), "Only the terminal gateway taper may narrow to player-road width.")
	var west_ramp := root.get_node_or_null("Trumpet_WestboundDirectExit") as MeshInstance3D
	if west_ramp != null and west_ramp.mesh != null:
		_expect(is_equal_approx(_mesh_start_width(west_ramp.mesh), CircularInterchange.RAMP_WIDTH), "Westbound ramp must begin at full interchange width.")
		_expect(is_equal_approx(_mesh_end_width(west_ramp.mesh), CircularInterchange.RAMP_WIDTH), "Westbound ramp must remain full width at the underpass portal.")
	var left_loop := root.get_node_or_null("TrumpetMajorLeftTurnLoop") as MeshInstance3D
	if left_loop != null and left_loop.mesh != null:
		_expect(is_equal_approx(_mesh_start_width(left_loop.mesh), CircularInterchange.RAMP_WIDTH), "The circular left-turn loop must use the full ramp width.")
	var loop_merge := root.get_node_or_null("TrumpetMajorLeftTurnLoop_MotorwayMerge") as MeshInstance3D
	_expect(loop_merge != null, "The loop must narrow into the eastbound outer lane instead of running parallel beside the wrong carriageway.")
	if loop_merge != null and loop_merge.mesh != null:
		_expect(is_equal_approx(_mesh_end_width(loop_merge.mesh), CircularInterchange.RAMP_MERGE_WIDTH), "The loop merge throat must match the outer-lane width.")
	_expect(root.get_node_or_null("Trumpet_EastboundDirectExit_LaneMarkings") is MultiMeshInstance3D, "The eastbound ramp must have visible centre-lane markings.")
	_expect(root.get_node_or_null("TrumpetMajorLeftTurnLoop_LaneMarkings") is MultiMeshInstance3D, "The circular loop must have visible centre-lane markings.")
	_expect(is_equal_approx(
		CircularInterchange.CITY_ROAD_WIDTH,
		0.66 * 2.0
	), "The interchange city-edge width must be sourced from the actual level-one RoadSystem width.")
	var road_system_source := FileAccess.get_file_as_string("res://scripts/systems/RoadSystem.gd")
	_expect(road_system_source.contains("const ROAD_HALF_WIDTH_BY_LEVEL: Array[float] = [0.66"), "Player-road base width must remain 0.66 m half-width in RoadSystem.")
	_expect(road_system_source.contains("const GATEWAY_ROAD_CELL := Vector2i(-23, -1)"), "The starter gateway road cell must remain stable.")
	var gateway_cell_center := Vector3(-23.0 * 2.0 + 1.0, 0.16, -1.0 * 2.0 + 1.0)
	_expect(CircularInterchange.GATEWAY.distance_to(gateway_cell_center) < 0.001, "Gateway centerline must align exactly with the seeded player-road tile.")
	root.free()

	if failures.is_empty():
		print("[HighwayCircularInterchangeSmoke] PASS")
		quit(0)
	else:
		for failure in failures:
			push_error("[HighwayCircularInterchangeSmoke] " + failure)
		quit(1)


func _expect(condition: bool, message: String) -> void:
	if not condition:
		failures.append(message)



func _mesh_start_width(mesh: Mesh) -> float:
	var arrays := mesh.surface_get_arrays(0)
	var vertices: PackedVector3Array = arrays[Mesh.ARRAY_VERTEX]
	if vertices.size() < 4:
		return -1.0
	return vertices[0].distance_to(vertices[1])


func _mesh_end_width(mesh: Mesh) -> float:
	var arrays := mesh.surface_get_arrays(0)
	var vertices: PackedVector3Array = arrays[Mesh.ARRAY_VERTEX]
	if vertices.size() < 4:
		return -1.0
	return vertices[vertices.size() - 2].distance_to(vertices[vertices.size() - 1])
