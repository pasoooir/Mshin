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
	_expect(not RoadGeometryScript.validate_path(duplicate_points, duplicate_widths), "Degenerate centreline segments must be rejected.")

	var gateway_edge := GatewayConnectorScript.get_gateway_west_edge()
	_expect(gateway_edge.is_equal_approx(Vector3(-46.0, 0.08, -1.0)), "Gateway connector must stop at the west boundary of cell (-23,-1).")
	_expect(is_equal_approx(GatewayConnectorScript.ROAD_WIDTH, 1.32), "Gateway connector width must exactly match the player road width.")

	var gateway_approach := Vector3(-52.0, 0.08, -10.0)
	var ramp_points := HighwayRampScript.get_centerline(-80.0, gateway_approach)
	_expect(ramp_points.size() == 33, "The Gateway ramp must use a stable sampled centreline.")
	if ramp_points.size() == 33:
		_expect(is_equal_approx(ramp_points[0].x - 3.7 * 0.5, -68.4), "The Gateway ramp's inner asphalt edge must begin exactly at the outer edge of the east carriageway.")
		_expect(ramp_points[32].is_equal_approx(gateway_approach), "The ramp must terminate at the Gateway approach cross-section.")

	var ramp_widths := HighwayRampScript.get_width_profile(ramp_points)
	_expect(ramp_widths.size() == 33 and is_equal_approx(ramp_widths[0], 3.7), "The ramp must start with the one-lane throat width.")
	_expect(ramp_widths.size() == 33 and is_equal_approx(ramp_widths[32], 3.7), "The ramp must retain its throat width up to the single-mesh taper.")

	var combined_points := HighwayRampScript.get_continuous_gateway_centerline(-80.0, gateway_approach, gateway_edge)
	var combined_widths := HighwayRampScript.get_continuous_gateway_widths(combined_points)
	_expect(combined_points.size() == 34, "Ramp and Gateway must share one continuous 34-point centreline.")
	_expect(combined_widths.size() == 34, "Continuous surface must have one width per centreline point.")
	if combined_points.size() == 34 and combined_widths.size() == 34:
		_expect(combined_points[32].is_equal_approx(gateway_approach), "Combined surface must retain the exact ramp throat endpoint.")
		_expect(combined_points[33].is_equal_approx(gateway_edge), "Combined surface must end at the exact Gateway west boundary.")
		_expect(is_equal_approx(combined_widths[32], 3.7) and is_equal_approx(combined_widths[33], 1.32), "The single mesh must taper from 3.7 m to 1.32 m at the Gateway boundary.")
		_expect(RoadGeometryScript.validate_path(combined_points, combined_widths), "Combined ramp/Gateway profile must be geometrically valid.")

	_expect(is_equal_approx(HighwaySystemScript.SHOULDER_WIDTH, 1.5), "Highway shoulders must be narrow strips, not a wide slab beneath both carriageways.")
	_expect(is_equal_approx(HighwaySystemScript.RAMP_OPENING_CENTER_Z, -112.0), "Shoulder and guardrail opening must align with the ramp departure point.")
	_expect(is_equal_approx(HighwaySystemScript.RAMP_OPENING_HALF_LENGTH, 20.0), "Ramp departure opening must provide a 40 m clear corridor.")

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
