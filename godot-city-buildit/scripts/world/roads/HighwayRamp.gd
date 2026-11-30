extends RefCounted
class_name HighwayRamp

const RoadGeometryScript = preload("res://scripts/world/roads/RoadGeometry.gd")
const RoadContainerScript = preload("res://scripts/world/roads/RoadContainer.gd")

const RAMP_START_WIDTH := 3.7
const GATEWAY_WIDTH := 1.32
const ROAD_Y := 0.08
const RAMP_START_Y := 0.16
const RAMP_SAMPLE_COUNT := 32


static func get_centerline(highway_center_x: float, gateway_approach: Vector3) -> PackedVector3Array:
	var outer_edge_x := highway_center_x + 6.0 + 11.2 * 0.5
	var start_center_x := outer_edge_x + RAMP_START_WIDTH * 0.5
	var start := Vector3(start_center_x, RAMP_START_Y, -112.0)
	var finish := Vector3(gateway_approach.x, ROAD_Y, gateway_approach.z)
	var control_a := Vector3(start_center_x, RAMP_START_Y, -72.0)
	var control_b := Vector3(gateway_approach.x - 12.0, 0.105, gateway_approach.z - 18.0)
	return RoadGeometryScript.sample_cubic(start, control_a, control_b, finish, RAMP_SAMPLE_COUNT)


static func get_width_profile(points: PackedVector3Array) -> PackedFloat32Array:
	return RoadGeometryScript.constant_widths(points, RAMP_START_WIDTH)


static func get_continuous_gateway_centerline(
	highway_center_x: float,
	gateway_approach: Vector3,
	gateway_edge: Vector3
) -> PackedVector3Array:
	var points := get_centerline(highway_center_x, gateway_approach)
	if points.is_empty() or points[points.size() - 1].distance_to(gateway_edge) < 0.025:
		return PackedVector3Array()
	points.append(gateway_edge)
	return points


static func get_continuous_gateway_widths(points: PackedVector3Array) -> PackedFloat32Array:
	if points.size() != RAMP_SAMPLE_COUNT + 2:
		return PackedFloat32Array()
	var widths := PackedFloat32Array()
	for _index in range(points.size() - 1):
		widths.append(RAMP_START_WIDTH)
	widths.append(GATEWAY_WIDTH)
	return widths


static func build_continuous_gateway(
	parent: Node3D,
	asphalt: Material,
	highway_center_x: float,
	gateway_approach: Vector3,
	gateway_edge: Vector3
) -> PackedVector3Array:
	var points := get_continuous_gateway_centerline(highway_center_x, gateway_approach, gateway_edge)
	var widths := get_continuous_gateway_widths(points)
	if not RoadGeometryScript.validate_path(points, widths):
		push_error("[HighwayRamp] Continuous ramp/Gateway profile is invalid.")
		return PackedVector3Array()
	var surface := RoadContainerScript.create_segment(
		"ContinuousRampGatewaySurface", points, widths, asphalt, 7.0
	)
	if surface == null:
		push_error("[HighwayRamp] Failed to create the continuous ramp/Gateway mesh.")
		return PackedVector3Array()
	parent.add_child(surface)
	return points


static func build(
	parent: Node3D,
	asphalt: Material,
	highway_center_x: float,
	gateway_approach: Vector3
) -> PackedVector3Array:
	var points := get_centerline(highway_center_x, gateway_approach)
	var widths := get_width_profile(points)
	var ramp := RoadContainerScript.create_segment("GatewayRampSurface", points, widths, asphalt, 7.0)
	if ramp != null:
		parent.add_child(ramp)
	return points
