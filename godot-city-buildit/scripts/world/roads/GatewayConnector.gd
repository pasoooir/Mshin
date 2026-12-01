extends RefCounted
class_name GatewayConnector

const RoadGeometryScript = preload("res://scripts/world/roads/RoadGeometry.gd")
const RoadContainerScript = preload("res://scripts/world/roads/RoadContainer.gd")

const GATEWAY_ROAD_CELL := Vector2i(-23, -1)
const GRID_SIZE := 2.0
const APPROACH_WIDTH := 7.4
const ROAD_WIDTH := 7.4
const ROAD_SURFACE_Y := 0.08


static func get_gateway_center() -> Vector3:
	return Vector3(
		float(GATEWAY_ROAD_CELL.x) * GRID_SIZE + GRID_SIZE * 0.5,
		ROAD_SURFACE_Y,
		float(GATEWAY_ROAD_CELL.y) * GRID_SIZE + GRID_SIZE * 0.5
	)


static func get_gateway_west_edge() -> Vector3:
	var center := get_gateway_center()
	center.x -= GRID_SIZE * 0.5
	return center


static func get_gateway_approach() -> Vector3:
	var edge := get_gateway_west_edge()
	return Vector3(edge.x - 6.0, ROAD_SURFACE_Y, edge.z)


# Each one-way ramp meets its own lane of the two-way city gateway.
# The gateway runs east-west, so the lanes are offset along world Z.
static func get_exit_approach() -> Vector3:
	return get_gateway_approach() + Vector3(0.0, 0.0, -1.85)


static func get_entry_approach() -> Vector3:
	return get_gateway_approach() + Vector3(0.0, 0.0, 1.85)


static func get_width_profile() -> PackedFloat32Array:
	return PackedFloat32Array([APPROACH_WIDTH, ROAD_WIDTH])


static func build(parent: Node3D, road_system: Node, asphalt: Material) -> Vector3:
	if not is_instance_valid(road_system) or not road_system.has_method("has_road"):
		push_error("[GatewayConnector] RoadSystem reference is missing.")
		return Vector3.ZERO
	if not road_system.has_road(GATEWAY_ROAD_CELL):
		# WorldPresentation can become ready before GameBootstrap seeds starter
		# roads. Build the external connector regardless; RoadSystem will own
		# and render the Gateway tile as soon as the starter graph is seeded.
		push_warning("[GatewayConnector] Gateway cell is not seeded yet; connector will meet its reserved boundary.")

	var edge := get_gateway_west_edge()
	# Join the ramp at one shared cross-section; stop exactly at the western
	# boundary of the seeded Gateway tile. RoadSystem owns the tile itself.
	var approach := get_gateway_approach()
	var points := PackedVector3Array([approach, edge])
	var widths := get_width_profile()
	var connector := RoadContainerScript.create_segment(
		"GatewayConnectorSurface", points, widths, asphalt, 6.0
	)
	if connector == null:
		return Vector3.ZERO
	parent.add_child(connector)
	# Two clearly marked 3.7 m lanes on the city gateway approach.
	var markings := StandardMaterial3D.new()
	markings.albedo_color = Color("#F4F1E8")
	markings.roughness = 0.9
	markings.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	for marking in [
		{"name": "GatewayLaneDivider", "z": 0.0, "width": 0.10},
		{"name": "GatewayLeftEdgeLine", "z": -3.58, "width": 0.12},
		{"name": "GatewayRightEdgeLine", "z": 3.58, "width": 0.12}
	]:
		var line_mesh := BoxMesh.new()
		line_mesh.size = Vector3(6.0, 0.025, float(marking["width"]))
		var line := MeshInstance3D.new()
		line.name = str(marking["name"])
		line.mesh = line_mesh
		line.position = Vector3((approach.x + edge.x) * 0.5, ROAD_SURFACE_Y + 0.025, approach.z + float(marking["z"]))
		line.material_override = markings
		line.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		parent.add_child(line)
	return approach
