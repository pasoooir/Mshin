extends RefCounted
class_name HighwayRamp

const RoadGeometryScript = preload("res://scripts/world/roads/RoadGeometry.gd")
const RoadContainerScript = preload("res://scripts/world/roads/RoadContainer.gd")

const RAMP_START_WIDTH := 3.7
const GATEWAY_WIDTH := 1.32
const ROAD_Y := 0.08
const RAMP_START_Y := 0.16


static func get_centerline(highway_center_x: float, gateway_approach: Vector3) -> PackedVector3Array:
	# The ramp touches the outer edge of the east-side carriageway, never its centre.
	var outer_edge_x := highway_center_x + 6.0 + 11.2 * 0.5
	# Put the ramp's inner edge exactly on the carriageway's outer edge.
	# This creates a shared boundary instead of coplanar overlapping asphalt.
	var start_center_x := outer_edge_x + RAMP_START_WIDTH * 0.5
	var start := Vector3(start_center_x, RAMP_START_Y, -112.0)
	var finish := Vector3(gateway_approach.x, ROAD_Y, gateway_approach.z)
	var control_a := Vector3(start_center_x, RAMP_START_Y, -72.0)
	var control_b := Vector3(gateway_approach.x - 12.0, 0.105, gateway_approach.z - 18.0)
	return RoadGeometryScript.sample_cubic(start, control_a, control_b, finish, 32)


static func get_width_profile(points: PackedVector3Array) -> PackedFloat32Array:
	# Keep the ramp throat constant-width. GatewayConnector owns the final
	# taper to the 1.32 m player-road profile, so both meshes meet at 3.7 m.
	return RoadGeometryScript.constant_widths(points, RAMP_START_WIDTH)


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
