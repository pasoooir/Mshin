extends RefCounted
class_name HighwayRamp

const RoadGeometryScript = preload("res://scripts/world/roads/RoadGeometry.gd")
const RoadContainerScript = preload("res://scripts/world/roads/RoadContainer.gd")

const RAMP_START_WIDTH := 3.7
const CARRIAGEWAY_WIDTH := 25.9
const CARRIAGEWAY_OFFSET := 13.35
const GATEWAY_WIDTH := 1.32
const ROAD_Y := 0.08
const RAMP_START_Y := 0.16
const ENTRY_RAMP_DECK_HEIGHT := 5.8
const ENTRY_RAMP_START_Z := -112.0


static func get_centerline(highway_center_x: float, gateway_approach: Vector3) -> PackedVector3Array:
	# The ramp touches the outer edge of the east-side carriageway, never its centre.
	var outer_edge_x := highway_center_x + CARRIAGEWAY_OFFSET + CARRIAGEWAY_WIDTH * 0.5
	# Put the ramp's inner edge exactly on the carriageway's outer edge.
	# This creates a shared boundary instead of coplanar overlapping asphalt.
	var start_center_x := outer_edge_x + RAMP_START_WIDTH * 0.5
	var start := Vector3(start_center_x, RAMP_START_Y, -112.0)
	var finish := Vector3(gateway_approach.x, ROAD_Y, gateway_approach.z)
	var control_a := Vector3(start_center_x, RAMP_START_Y, -72.0)
	var control_b := Vector3(gateway_approach.x - 12.0, 0.105, gateway_approach.z - 18.0)
	return RoadGeometryScript.sample_cubic(start, control_a, control_b, finish, 32)


# Independent city-to-westbound entry ramp. It loops around the west side of
# the interchange and crosses the existing exit ramp/highway on a raised deck.
# The final approach is shared with the Gateway throat; the two ramps remain
# physically separated until their merge point.
static func get_entry_centerline(highway_center_x: float, gateway_approach: Vector3) -> PackedVector3Array:
	var outer_edge_x := highway_center_x - CARRIAGEWAY_OFFSET - CARRIAGEWAY_WIDTH * 0.5
	var start_center_x := outer_edge_x - RAMP_START_WIDTH * 0.5
	var start := Vector3(start_center_x, RAMP_START_Y, ENTRY_RAMP_START_Z)
	var finish := gateway_approach
	# Keep the first cross-section perpendicular to the motorway edge. Turning
	# away from the highway in the first Bezier handle rotates the ramp mouth
	# and leaves a wedge-shaped gap even when the centre points touch.
	var control_a := Vector3(start_center_x, RAMP_START_Y, -78.0)
	var control_b := Vector3(highway_center_x - 31.0, RAMP_START_Y, -34.0)
	var points := RoadGeometryScript.sample_cubic(start, control_a, control_b, finish, 48)
	# Shape the vertical profile independently from the horizontal Bezier:
	# climb onto the overpass, hold a level 5.8 m deck over the carriageways,
	# then descend to the shared Gateway approach.
	for index in range(points.size()):
		var progress := float(index) / float(points.size() - 1)
		if progress < 0.38:
			points[index].y = lerpf(RAMP_START_Y, ENTRY_RAMP_DECK_HEIGHT, smoothstep(0.0, 0.38, progress))
		elif progress <= 0.68:
			points[index].y = ENTRY_RAMP_DECK_HEIGHT
		else:
			points[index].y = lerpf(ENTRY_RAMP_DECK_HEIGHT, gateway_approach.y, smoothstep(0.68, 1.0, progress))
	return points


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


static func build_entry(
	parent: Node3D,
	asphalt: Material,
	highway_center_x: float,
	gateway_approach: Vector3
) -> PackedVector3Array:
	var points := get_entry_centerline(highway_center_x, gateway_approach)
	var widths := get_width_profile(points)
	var ramp := RoadContainerScript.create_segment("CityToHighwayEntryRampSurface", points, widths, asphalt, 7.0)
	if ramp != null:
		parent.add_child(ramp)
	return points
