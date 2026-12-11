extends RefCounted
class_name GatewayConnector

const RoadGeometryScript = preload("res://scripts/world/roads/RoadGeometry.gd")
const PlacementGeometryScript = preload("res://scripts/systems/BuildingPlacementGeometry.gd")
const RoadContainerScript = preload("res://scripts/world/roads/RoadContainer.gd")

const GATEWAY_ROAD_CELL := Vector2i(-23, -1)
const GRID_SIZE := 2.0
const APPROACH_WIDTH: float = PlacementGeometryScript.ASPHALT_WIDTH
const ROAD_WIDTH: float = PlacementGeometryScript.ASPHALT_WIDTH
const ROAD_SURFACE_Y := 0.08
const HIGHWAY_SURFACE_Y := 0.16
const CROSSING_START_X := -120.0
const HIGHWAY_WEST_EDGE_X := -113.0
const HIGHWAY_EAST_EDGE_X := -57.0
const HIGHWAY_APPROACH_X := -85.0
const VEHICLE_HALF_WIDTH: float = PlacementGeometryScript.VEHICLE_HALF_WIDTH
const SIDEWALK_WIDTH: float = PlacementGeometryScript.SIDEWALK_WIDTH
const CURB_WIDTH: float = PlacementGeometryScript.CURB_WIDTH
const CURB_CENTER_OFFSET: float = VEHICLE_HALF_WIDTH + CURB_WIDTH * 0.5
const SIDEWALK_CENTER_OFFSET: float = VEHICLE_HALF_WIDTH + CURB_WIDTH + SIDEWALK_WIDTH * 0.5
const EDGE_OFFSET := VEHICLE_HALF_WIDTH - 0.12
const EDGE_LINE_WIDTH := 0.12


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


static func _offset_path(source: PackedVector3Array, z_offset: float, y_offset: float) -> PackedVector3Array:
	var result := PackedVector3Array()
	for point in source:
		result.append(Vector3(point.x, point.y + y_offset, point.z + z_offset))
	return result


static func _add_strip(parent: Node3D, name: String, points: PackedVector3Array, z_offset: float, width: float, y_offset: float, material: Material) -> void:
	var strip_points := _offset_path(points, z_offset, y_offset)
	var widths := PackedFloat32Array()
	for _point in strip_points:
		widths.append(width)
	var strip := RoadContainerScript.create_segment(name, strip_points, widths, material, 8.0)
	if strip != null:
		parent.add_child(strip)


static func _add_marking(parent: Node3D, name: String, points: PackedVector3Array, z_offset: float, width: float, material: Material) -> void:
	var line_points := _offset_path(points, z_offset, 0.028)
	var widths := PackedFloat32Array()
	for _point in line_points:
		widths.append(width)
	var line := RoadContainerScript.create_segment(name, line_points, widths, material, 8.0)
	if line != null:
		parent.add_child(line)


static func build(parent: Node3D, road_system: Node, asphalt: Material) -> Vector3:
	if not is_instance_valid(road_system) or not road_system.has_method("has_road"):
		push_error("[GatewayConnector] RoadSystem reference is missing.")
		return Vector3.ZERO
	# WorldPresentation builds the fixed highway landmark before GameBootstrap
	# restores/creates the starter road graph. The connector deliberately ends
	# at the reserved Gateway cell boundary, so an unseeded graph at this point
	# is an expected startup ordering state, not a geometry failure.

	var gateway_edge := get_gateway_west_edge()
	# A single straight, at-grade, two-way asphalt surface crosses the motorway.
	# The motorway carriageways and their 14 lanes are not modified.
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

	# Keep the same pedestrian cross-section from the Gateway throat into the city:
	# 5.84 m vehicle carriageway, 0.08 m curbs and 0.7 m light stone sidewalks.
	var kerb_material: Material = road_system.call("get_shared_curb_material")
	var sidewalk_material: Material = road_system.call("get_shared_sidewalk_material")
	_add_strip(parent, "CrossingKerbLeft", points, -CURB_CENTER_OFFSET, CURB_WIDTH, 0.018, kerb_material)
	_add_strip(parent, "CrossingKerbRight", points, CURB_CENTER_OFFSET, CURB_WIDTH, 0.018, kerb_material)
	_add_strip(parent, "CrossingSidewalkLeft", points, -SIDEWALK_CENTER_OFFSET, SIDEWALK_WIDTH, 0.012, sidewalk_material)
	_add_strip(parent, "CrossingSidewalkRight", points, SIDEWALK_CENTER_OFFSET, SIDEWALK_WIDTH, 0.012, sidewalk_material)

	# Crisp white edge lines follow the inner curb boundary.
	var white_material := StandardMaterial3D.new()
	white_material.albedo_color = Color("#F4F1E8")
	white_material.roughness = 0.9
	white_material.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	_add_marking(parent, "CrossingEdgeLineLeft", points, -EDGE_OFFSET, EDGE_LINE_WIDTH, white_material)
	_add_marking(parent, "CrossingEdgeLineRight", points, EDGE_OFFSET, EDGE_LINE_WIDTH, white_material)

	# Double yellow center line separates opposing traffic along the full connector.
	var yellow_material := StandardMaterial3D.new()
	yellow_material.albedo_color = Color("#F2C84B")
	yellow_material.roughness = 0.9
	yellow_material.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	_add_marking(parent, "CrossingCenterLineLeft", points, -0.09, 0.075, yellow_material)
	_add_marking(parent, "CrossingCenterLineRight", points, 0.09, 0.075, yellow_material)

	return Vector3(HIGHWAY_APPROACH_X, HIGHWAY_SURFACE_Y, gateway_edge.z)
