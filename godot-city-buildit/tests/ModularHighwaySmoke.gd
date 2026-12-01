extends SceneTree

const RoadGeometryScript = preload("res://scripts/world/roads/RoadGeometry.gd")
const HighwayRampScript = preload("res://scripts/world/roads/HighwayRamp.gd")
const GatewayConnectorScript = preload("res://scripts/world/roads/GatewayConnector.gd")
const HighwaySystemScript = preload("res://scripts/world/roads/HighwaySystem.gd")

var failures: Array[String] = []


func _initialize() -> void:
	var points := PackedVector3Array([
		Vector3(-80.0, 0.16, -12.0),
		Vector3(-80.0, 0.12, -6.0),
		Vector3(-80.0, 0.085, 0.0)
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
	_expect(
		gateway_edge.is_equal_approx(Vector3(-46.0, 0.08, -1.0)),
		"Gateway connector must stop at the west boundary of cell (-23,-1)."
	)
	_expect(
		is_equal_approx(GatewayConnectorScript.ROAD_SURFACE_Y, 0.08),
		"Gateway asphalt top must match the rendered city-road chunk surface at 0.08 m."
	)
	_expect(
		is_equal_approx(GatewayConnectorScript.ROAD_WIDTH, 1.32),
		"Gateway connector width must exactly match the player road width."
	)

	var ramp_points := HighwayRampScript.get_centerline(-80.0, Vector3(-52.0, 0.08, -10.0))
	_expect(ramp_points.size() == 33, "The Gateway ramp must use a stable sampled centreline.")
	if ramp_points.size() == 33:
		_expect(
			is_equal_approx(ramp_points[0].x - 3.7 * 0.5, -53.7),
			"The highway-to-city ramp must begin exactly at the outer edge of the east carriageway."
		)
		_expect(
			ramp_points[ramp_points.size() - 1].is_equal_approx(Vector3(-52.0, 0.08, -10.0)),
			"The ramp must terminate at the Gateway approach cross-section."
		)

	var entry_points := HighwayRampScript.get_entry_centerline(-80.0, Vector3(-52.0, 0.08, -10.0))
	_expect(entry_points.size() == 49, "The independent entry ramp must use a stable sampled centreline.")
	if entry_points.size() == 49:
		_expect(
			is_equal_approx(entry_points[0].x + 3.7 * 0.5, -106.3),
			"The city-to-highway entry ramp must meet the westbound carriageway outer edge without a lateral gap."
		)
		var entry_departure := entry_points[1] - entry_points[0]
		_expect(
			absf(entry_departure.x) < 0.1 and entry_departure.z > 0.0,
			"The entry ramp mouth must leave the westbound motorway perpendicular to its edge before beginning the west-side loop."
		)
		_expect(
			entry_points[entry_points.size() - 1].is_equal_approx(Vector3(-52.0, 0.08, -10.0)),
			"The independent entry ramp must terminate at the Gateway approach."
		)
		var peak_height := 0.0
		for point in entry_points:
			peak_height = maxf(peak_height, point.y)
		_expect(peak_height >= 5.0, "The independent entry ramp must pass over the existing interchange on a raised deck.")
		# Exercise the actual Godot primitive-mesh construction, not only its path math.
		var ramp_parent := Node3D.new()
		root.add_child(ramp_parent)
		var asphalt := StandardMaterial3D.new()
		HighwayRampScript.build_entry(ramp_parent, asphalt, -80.0, Vector3(-52.0, 0.08, -10.0))
		var entry_root := ramp_parent.get_node_or_null("CityToHighwayEntryRampSurface")
		_expect(entry_root != null, "The raised entry ramp must create its named scene node.")
		var deck_count := 0
		var barrier_count := 0
		var pier_count := 0
		if entry_root != null:
			for child in entry_root.get_children():
				if child.name.begins_with("RoadDeck_"):
					deck_count += 1
				elif child.name.begins_with("BridgeBarrier_"):
					barrier_count += 1
				elif child.name.begins_with("BridgePier_"):
					pier_count += 1
			_expect(deck_count == 48, "The raised ramp deck must be assembled from standard BoxMesh segments.")
		_expect(barrier_count > 0, "The elevated ramp must include visible concrete edge barriers.")
		_expect(pier_count > 0, "The elevated ramp must include concrete support piers down to ground level.")
		ramp_parent.free()
	var ramp_widths := HighwayRampScript.get_width_profile(ramp_points)
	_expect(
		ramp_widths.size() == 33 and is_equal_approx(ramp_widths[0], 3.7),
		"The ramp must start with the one-lane throat width."
	)
	if ramp_widths.size() == 33:
		_expect(
			is_equal_approx(ramp_widths[ramp_widths.size() - 1], GatewayConnectorScript.APPROACH_WIDTH),
			"The ramp and Gateway connector must share the same 3.7 m seam width."
		)
	var connector_widths := GatewayConnectorScript.get_width_profile()
	_expect(
		is_equal_approx(connector_widths[0], 3.7) and is_equal_approx(connector_widths[1], 1.32),
		"Gateway connector must taper from 3.7 m to the exact 1.32 m city-road width."
	)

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
		east_outer_ranges.size() == 1 and is_equal_approx(east_outer_ranges[0].x, -350.0) and is_equal_approx(east_outer_ranges[0].y, 350.0),
		"Eastbound white edge line must remain uninterrupted for the full highway length."
	)
	var west_outer_ranges := HighwaySystemScript.get_edge_line_ranges(0, -12.95)
	_expect(
		west_outer_ranges.size() == 1 and is_equal_approx(west_outer_ranges[0].x, -350.0) and is_equal_approx(west_outer_ranges[0].y, 350.0),
		"Westbound white edge line must remain uninterrupted for the full highway length."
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
