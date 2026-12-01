extends RefCounted
class_name GatewayConnector

const RoadGeometryScript = preload("res://scripts/world/roads/RoadGeometry.gd")
const RoadContainerScript = preload("res://scripts/world/roads/RoadContainer.gd")

const GATEWAY_ROAD_CELL := Vector2i(-23, -1)
const GRID_SIZE := 2.0
const APPROACH_WIDTH := 7.4
const ROAD_WIDTH := 7.4
const ROAD_SURFACE_Y := 0.08
const HIGHWAY_SURFACE_Y := 0.16
const CROSSING_START_X := -120.0
const HIGHWAY_WEST_EDGE_X := -113.0
const HIGHWAY_EAST_EDGE_X := -57.0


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


static func get_width_profile() -> PackedFloat32Array:
	return PackedFloat32Array([APPROACH_WIDTH, ROAD_WIDTH])


static func build(parent: Node3D, road_system: Node, asphalt: Material) -> Vector3:
	if not is_instance_valid(road_system) or not road_system.has_method("has_road"):
		push_error("[GatewayConnector] RoadSystem reference is missing.")
		return Vector3.ZERO
	if not road_system.has_road(GATEWAY_ROAD_CELL):
		push_warning("[GatewayConnector] Gateway cell is not seeded yet; crossing will meet its reserved boundary.")

	var gateway_edge := get_gateway_west_edge()
	# Keep the crossing at the exact motorway asphalt height across both
	# carriageways. Grade changes happen only outside the motorway shoulders,
	# so the highway mesh cannot cover the connector in the intersection.
	var points := PackedVector3Array([
		Vector3(CROSSING_START_X, ROAD_SURFACE_Y, gateway_edge.z),
		Vector3(HIGHWAY_WEST_EDGE_X, HIGHWAY_SURFACE_Y, gateway_edge.z),
		Vector3(HIGHWAY_EAST_EDGE_X, HIGHWAY_SURFACE_Y, gateway_edge.z),
		gateway_edge
	])
	var widths := PackedFloat32Array([ROAD_WIDTH, ROAD_WIDTH, ROAD_WIDTH, ROAD_WIDTH])
	var crossing := RoadContainerScript.create_segment("CityHighwayAtGradeCrossing", points, widths, asphalt, 8.0)
	if crossing == null:
		push_error("[GatewayConnector] Could not create the at-grade crossing surface.")
		return Vector3.ZERO
	parent.add_child(crossing)

	var marking_material := StandardMaterial3D.new()
	marking_material.albedo_color = Color("#F4F1E8")
	marking_material.roughness = 0.9
	marking_material.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	var length := gateway_edge.x - CROSSING_START_X
	for item in [
		{"name": "CrossingCenterDivider", "z": 0.0, "width": 0.10},
		{"name": "CrossingNorthEdge", "z": -3.58, "width": 0.12},
		{"name": "CrossingSouthEdge", "z": 3.58, "width": 0.12}
	]:
		var mesh := BoxMesh.new()
		mesh.size = Vector3(length, 0.025, float(item["width"]))
		var line := MeshInstance3D.new()
		line.name = str(item["name"])
		line.mesh = mesh
		# Markings stay visible over the motorway surface; their slight
		# clearance prevents z-fighting with the highway asphalt.
		line.position = Vector3((CROSSING_START_X + gateway_edge.x) * 0.5, HIGHWAY_SURFACE_Y + 0.035, gateway_edge.z + float(item["z"]))
		line.material_override = marking_material
		line.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		parent.add_child(line)
	return Vector3(HIGHWAY_APPROACH_X, HIGHWAY_SURFACE_Y, gateway_edge.z)


const HIGHWAY_APPROACH_X := -85.0
