extends SceneTree

const RoadGeometryScript = preload("res://scripts/world/roads/RoadGeometry.gd")
const HighwayRampScript = preload("res://scripts/world/roads/HighwayRamp.gd")
const GatewayConnectorScript = preload("res://scripts/world/roads/GatewayConnector.gd")
const HighwaySystemScript = preload("res://scripts/world/roads/HighwaySystem.gd")
const RoadSystemScript = preload("res://scripts/systems/RoadSystem.gd")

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
		is_equal_approx(GatewayConnectorScript.ROAD_SURFACE_Y, RoadSystemScript.ROAD_SURFACE_Y + RoadSystemScript.ROAD_SURFACE_HEIGHT * 0.5),
		"Gateway asphalt must align with the top face of the player-built city road mesh."
	)
	_expect(
		is_equal_approx(GatewayConnectorScript.ROAD_WIDTH, 1.32),
		"Gateway connector width must exactly match the player road width."
	)

	var ramp_points := HighwayRampScript.get_centerline(-80.0, Vector3(-52.0, 0.08, -10.0))
	_expect(ramp_points.size() == 33, "The Gateway ramp must use a stable sampled centreline.")
	if ramp_points.size() == 33:
		_expect(
			is_equal_approx(ramp_points[0].x - 3.7 * 0.5, -68.4),
			"The Gateway ramp's inner asphalt edge must begin exactly at the outer edge of the east carriageway."
		)
		_expect(
			ramp_points[ramp_points.size() - 1].is_equal_approx(Vector3(-52.0, 0.08, -10.0)),
			"The ramp must terminate at the Gateway approach cross-section."
		)

	var entry_points := HighwayRampScript.get_entry_centerline(-80.0, Vector3(-52.0, 0.08, -10.0))
	_expect(entry_points.size() == 49, "The independent entry ramp must use a stable sampled centreline.")
	if entry_points.size() == 49:
		_expect(
			is_equal_approx(entry_points[0].x + 3.7 * 0.5, -91.6),
			"The independent entry ramp must meet the westbound carriageway outer edge without a lateral gap."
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
		is_equal_approx(HighwaySystemScript.SHOULDER_WIDTH, 1.5),
		"Highway outer shoulder must be a narrow 1.5 m strip, not a wide slab."
	)
	_expect(
		is_equal_approx(HighwaySystemScript.RAMP_SHOULDER_OPENING_HALF_LENGTH, 22.0),
		"Eastbound shoulder and guardrail must leave a 44 m clear ramp exit corridor."
	)

	var east_outer_ranges := HighwaySystemScript.get_edge_line_ranges(1, 5.25)
	_expect(
		east_outer_ranges.size() == 2,
		"Eastbound outer edge markings must be split into two segments at the ramp mouth."
	)
	if east_outer_ranges.size() == 2:
		_expect(
			is_equal_approx(east_outer_ranges[0].y, -134.0) and is_equal_approx(east_outer_ranges[1].x, -90.0),
			"Eastbound outer edge marking must leave the complete 44 m opening from Z=-134 to Z=-90."
		)
	var west_outer_ranges := HighwaySystemScript.get_edge_line_ranges(0, -5.25)
	_expect(
		west_outer_ranges.size() == 2 and is_equal_approx(west_outer_ranges[0].y, -134.0) and is_equal_approx(west_outer_ranges[1].x, -90.0),
		"Westbound outer edge markings must leave a matching 44 m entry-ramp opening."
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
