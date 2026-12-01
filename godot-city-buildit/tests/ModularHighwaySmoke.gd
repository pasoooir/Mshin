extends SceneTree

const RoadGeometryScript = preload("res://scripts/world/roads/RoadGeometry.gd")
const HighwayRampScript = preload("res://scripts/world/roads/HighwayRamp.gd")
const GatewayConnectorScript = preload("res://scripts/world/roads/GatewayConnector.gd")
const HighwaySystemScript = preload("res://scripts/world/roads/HighwaySystem.gd")

var failures: Array[String] = []


func _initialize() -> void:
	var points := PackedVector3Array([
		Vector3(HighwaySystemScript.HIGHWAY_CENTER_X, 0.16, -12.0),
		Vector3(HighwaySystemScript.HIGHWAY_CENTER_X, 0.12, -6.0),
		Vector3(HighwaySystemScript.HIGHWAY_CENTER_X, 0.085, 0.0)
	])
	var widths := PackedFloat32Array([3.7, 2.4, 1.32])
	var mesh := RoadGeometryScript.build_ribbon_mesh(points, widths)
	_expect(mesh != null, "A variable-width modular road must produce an ArrayMesh.")
	if mesh != null:
		_expect(mesh.get_surface_count() == 1, "Each road segment must use one batched mesh surface.")
		var arrays := mesh.surface_get_arrays(0)
		var normals: PackedVector3Array = arrays[Mesh.ARRAY_NORMAL]
		var uvs: PackedVector2Array = arrays[Mesh.ARRAY_TEX_UV]
		_expect(not normals.is_empty(), "Road meshes must include explicit normals.")
		_expect(not uvs.is_empty(), "Road meshes must include UV coordinates.")

	var duplicate_points := PackedVector3Array([Vector3.ZERO, Vector3.ZERO])
	var duplicate_widths := PackedFloat32Array([3.7, 1.32])
	_expect(
		not RoadGeometryScript.validate_path(duplicate_points, duplicate_widths),
		"Degenerate centreline segments must be rejected."
	)

	var gateway_edge := GatewayConnectorScript.get_gateway_west_edge()
	var gateway_approach := GatewayConnectorScript.get_gateway_approach()
	_expect(is_equal_approx(gateway_approach.z, gateway_edge.z), "The highway approach must align with the city road centreline without a dogleg.")
	_expect(
		gateway_edge.is_equal_approx(Vector3(-46.0, 0.08, -1.0)),
		"Gateway connector must stop at the west boundary of cell (-23,-1)."
	)
	_expect(
		is_equal_approx(GatewayConnectorScript.ROAD_SURFACE_Y, 0.08),
		"Gateway asphalt top must match the rendered city-road chunk surface at 0.08 m."
	)
	_expect(
		is_equal_approx(GatewayConnectorScript.ROAD_WIDTH, 7.4),
		"Gateway entrance must provide two full 3.7 m lanes."
	)

	var exit_approach := GatewayConnectorScript.get_exit_approach()
	var entry_approach := GatewayConnectorScript.get_entry_approach()
	_expect(is_equal_approx(exit_approach.distance_to(entry_approach), 3.7), "The independent ramps must meet separate one-way lanes, not overlap at the same Gateway point.")
	_expect(is_equal_approx(HighwayRampScript.RAMP_START_WIDTH, 3.7), "Each motorway connector must be a single 3.7 m lane.")
	var ramp_points := HighwayRampScript.get_centerline(HighwaySystemScript.HIGHWAY_CENTER_X, exit_approach)
	_expect(ramp_points.size() == 33, "The Gateway ramp must use a stable sampled centreline.")
	if ramp_points.size() == 33:
		_expect(
			is_equal_approx(ramp_points[0].x - 3.7 * 0.5, -58.7),
			"The highway-to-city ramp must begin exactly at the outer edge of the east carriageway."
		)
		_expect(
			is_equal_approx(ramp_points[0].z, HighwayRampScript.EXIT_RAMP_START_Z),
			"The highway exit must branch beside the Gateway, not 110 m down the motorway."
		)
		var exit_length := 0.0
		for index in range(ramp_points.size() - 1):
			exit_length += ramp_points[index].distance_to(ramp_points[index + 1])
		_expect(exit_length < 20.0, "The exit slip road must be a short direct connection, not a long parallel strip.")
		_expect(
			ramp_points[ramp_points.size() - 1].is_equal_approx(exit_approach),
			"The ramp must terminate at the Gateway approach cross-section."
		)

	var entry_points := HighwayRampScript.get_entry_centerline(HighwaySystemScript.HIGHWAY_CENTER_X, entry_approach)
	_expect(entry_points.size() == 49, "The independent entry ramp must use a stable sampled centreline.")
	if entry_points.size() == 49:
		_expect(
			is_equal_approx(entry_points[0].x + 3.7 * 0.5, -111.3)
			and is_equal_approx(entry_points[0].z, -12.0),
			"The city-to-highway entry ramp must meet the westbound carriageway outer edge without a lateral gap."
		)
		var entry_departure := entry_points[1] - entry_points[0]
		_expect(
			entry_departure.x > 0.0 and absf(entry_departure.z / entry_departure.x) < 0.25,
			"The entry ramp must cross the motorway directly, without a long parallel leg."
		)
		var entry_length := 0.0
		for index in range(entry_points.size() - 1):
			entry_length += entry_points[index].distance_to(entry_points[index + 1])
		_expect(entry_length < 80.0, "The elevated entry must use a direct diagonal connection, not a long loop.")
		_expect(entry_points[entry_points.size() - 2].x < entry_points[entry_points.size() - 1].x, "The entry ramp must arrive at the Gateway heading toward the city.")
		_expect(
			entry_points[entry_points.size() - 1].is_equal_approx(entry_approach),
			"The independent entry ramp must terminate at the Gateway approach."
		)
		var peak_height := 0.0
		for point in entry_points:
			peak_height = maxf(peak_height, point.y)
		_expect(peak_height >= 5.0, "The independent entry ramp must pass over the existing interchange on a raised deck.")
		# The headless dummy renderer cannot allocate RenderingServer mesh resources.
		# Verify the primitive construction contract here; WebGL capture tests the rendered result.
		var ramp_source := FileAccess.get_file_as_string("res://scripts/world/roads/HighwayRamp.gd")
		_expect(ramp_source.contains("ContinuousAsphaltDeck"), "Both ramps must use one continuous, metre-textured asphalt ribbon.")
		_expect(ramp_source.contains("RampOuterEdgeLine_"), "Both one-way ramps must render continuous outer edge lines.")
		_expect(ramp_source.contains("BoxMesh.new()"), "The ramps must use standard Godot BoxMesh segments.")
		_expect(ramp_source.contains("BridgeBarrier_") and ramp_source.contains("BridgePier_"), "The elevated entry ramp must define concrete barriers and support piers.")
		_expect(ramp_source.contains("CityToHighwayEntryRampSurface"), "The entry ramp must have a separate scene root.")

	var ramp_widths := HighwayRampScript.get_width_profile(ramp_points)
	_expect(
		ramp_widths.size() == 33 and is_equal_approx(ramp_widths[0], 3.7),
		"Each ramp must remain a single 3.7 m lane from motorway to its own Gateway lane."
	)
	if ramp_widths.size() == 33:
		_expect(
			is_equal_approx(ramp_widths[ramp_widths.size() - 1], 3.7),
			"The ramp and Gateway connector must share the same 3.7 m seam width."
		)
	var connector_widths := GatewayConnectorScript.get_width_profile()
	_expect(
		is_equal_approx(connector_widths[0], 7.4) and is_equal_approx(connector_widths[1], 7.4),
		"Gateway connector must retain a full two-lane 7.4 m asphalt width."
	)

	_expect(is_equal_approx(HighwaySystemScript.HIGHWAY_CENTER_X, -85.0), "The complete motorway datum must be shifted five metres inland from the coastline.")
	_expect(
		HighwaySystemScript.LANE_COUNT_PER_CARRIAGEWAY == 7 and HighwaySystemScript.TOTAL_LANE_COUNT == 14,
		"The motorway must render seven lanes in each direction, fourteen lanes total."
	)
	_expect(
		is_equal_approx(HighwaySystemScript.CARRIAGEWAY_WIDTH, 25.9) and is_equal_approx(HighwaySystemScript.LANE_WIDTH, 3.7),
		"Seven motorway lanes must retain a standard 3.7 m lane width."
	)
	_expect(
		HighwaySystemScript.LANE_CENTER_OFFSETS.size() == 7 and HighwaySystemScript.LANE_DIVIDER_OFFSETS.size() == 6,
		"Each carriageway must have seven lane centre positions and six dashed dividers."
	)
	_expect(
		is_equal_approx(HighwaySystemScript.SHOULDER_WIDTH, 1.5),
		"Highway outer shoulder must remain a 1.5 m gravel strip."
	)
	var east_outer_ranges := HighwaySystemScript.get_edge_line_ranges(1, 12.95)
	_expect(
		east_outer_ranges.size() == 2
		and is_equal_approx(east_outer_ranges[0].x, -350.0)
		and is_equal_approx(east_outer_ranges[0].y, -20.0)
		and is_equal_approx(east_outer_ranges[1].x, -4.0)
		and is_equal_approx(east_outer_ranges[1].y, 350.0),
		"Eastbound outer edge line must open exactly across the ramp departure corridor."
	)
	var west_outer_ranges := HighwaySystemScript.get_edge_line_ranges(0, -12.95)
	_expect(
		west_outer_ranges.size() == 2
		and is_equal_approx(west_outer_ranges[0].x, -350.0)
		and is_equal_approx(west_outer_ranges[0].y, -20.0)
		and is_equal_approx(west_outer_ranges[1].x, -4.0)
		and is_equal_approx(west_outer_ranges[1].y, 350.0),
		"Westbound outer edge line must open exactly across the independent entry ramp corridor."
	)
	var inner_edge_ranges := HighwaySystemScript.get_edge_line_ranges(1, -12.95)
	_expect(
		inner_edge_ranges.size() == 1
		and is_equal_approx(inner_edge_ranges[0].x, -350.0)
		and is_equal_approx(inner_edge_ranges[0].y, 350.0),
		"Inner motorway edge lines must remain continuous."
	)
	_expect(
		is_equal_approx(HighwaySystemScript.RAMP_EXIT_STATION_Z, -12.0)
		and is_equal_approx(HighwaySystemScript.RAMP_ENTRY_STATION_Z, -12.0)
		and is_equal_approx(HighwaySystemScript.EXIT_OPENING_HALF_LENGTH, 8.0)
		and is_equal_approx(HighwaySystemScript.ENTRY_OPENING_HALF_LENGTH, 8.0),
		"Exit and entry shoulders must open at their own physical ramp stations."
	)
	_expect(
		not FileAccess.get_file_as_string("res://scripts/world/roads/HighwaySystem.gd").contains("_build_guardrails(root)"),
		"Detached guardrail geometry must not generate isolated dark strips on the terrain."
	)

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
