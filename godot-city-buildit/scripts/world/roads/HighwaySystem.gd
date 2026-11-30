extends RefCounted
class_name HighwaySystem

const RoadGeometryScript = preload("res://scripts/world/roads/RoadGeometry.gd")
const RoadContainerScript = preload("res://scripts/world/roads/RoadContainer.gd")
const RoadMaterialsScript = preload("res://scripts/world/roads/RoadMaterials.gd")
const HighwayRampScript = preload("res://scripts/world/roads/HighwayRamp.gd")
const GatewayConnectorScript = preload("res://scripts/world/roads/GatewayConnector.gd")

const HIGHWAY_CENTER_X := -80.0
const HIGHWAY_LENGTH := 700.0
const CARRIAGEWAY_WIDTH := 11.2
const CARRIAGEWAY_OFFSET := 6.0
const SHOULDER_WIDTH := 1.5
const SHOULDER_CENTER_OFFSET := 12.5
const SHOULDER_Y := 0.105
const ASPHALT_Y := 0.16
const MEDIAN_WIDTH := 0.8
const LANE_COUNT_PER_CARRIAGEWAY := 3
const TOTAL_LANE_COUNT := LANE_COUNT_PER_CARRIAGEWAY * 2
const ASPHALT_TOTAL_WIDTH := CARRIAGEWAY_WIDTH * 2.0 + MEDIAN_WIDTH
const LANE_WIDTH := CARRIAGEWAY_WIDTH / float(LANE_COUNT_PER_CARRIAGEWAY)
const LANE_CENTER_OFFSETS: Array[float] = [
	CARRIAGEWAY_OFFSET + LANE_WIDTH,
	CARRIAGEWAY_OFFSET,
	CARRIAGEWAY_OFFSET - LANE_WIDTH
]
const LANE_DIVIDER_OFFSETS: Array[float] = [
	CARRIAGEWAY_OFFSET - LANE_WIDTH * 0.5,
	CARRIAGEWAY_OFFSET + LANE_WIDTH * 0.5
]
const OUTER_LINE_OFFSET := CARRIAGEWAY_OFFSET + 5.25
const DASH_LENGTH := 3.0
const DASH_GAP := 3.0
const RAMP_SHOULDER_OPENING_HALF_LENGTH := 22.0
const RAMP_EXIT_STATION_Z := -112.0


static func build(parent: Node3D, source_asphalt: Material, road_system: Node) -> Node3D:
	var root := Node3D.new()
	root.name = "CoastalHighway"
	parent.add_child(root)
	var asphalt: StandardMaterial3D
	if is_instance_valid(road_system) and road_system.has_method("get_shared_asphalt_material"):
		var shared_asphalt := road_system.call("get_shared_asphalt_material") as StandardMaterial3D
		asphalt = RoadMaterialsScript.configure_asphalt(shared_asphalt)
	else:
		asphalt = RoadMaterialsScript.make_asphalt(source_asphalt)
	_build_shoulder(root)
	_build_carriageways(root, asphalt)
	_build_median(root)
	_build_lane_markings(root)
	_build_guardrails(root)
	_build_continuous_ramp_gateway(root, asphalt, road_system)
	_build_independent_entry_ramp(root, asphalt)
	return root


static func _add_ribbon(
	parent: Node3D,
	node_name: String,
	start: Vector3,
	finish: Vector3,
	width: float,
	material: Material
) -> void:
	var points := PackedVector3Array([start, finish])
	var widths := RoadGeometryScript.constant_widths(points, width)
	var instance := RoadContainerScript.create_segment(node_name, points, widths, material, 12.0)
	if instance != null:
		parent.add_child(instance)


static func _build_shoulder(parent: Node3D) -> void:
	var material := StandardMaterial3D.new()
	material.albedo_color = Color("#777D79")
	material.roughness = 1.0
	material.cull_mode = BaseMaterial3D.CULL_DISABLED
	var half_length := HIGHWAY_LENGTH * 0.5
	var ramp_z := RAMP_EXIT_STATION_Z
	for side in [-1.0, 1.0]:
		var center_x := HIGHWAY_CENTER_X + float(side) * SHOULDER_CENTER_OFFSET
		if side > 0.0:
			# Leave a real opening where the ramp leaves the eastbound carriageway.
			_add_ribbon(parent, "HighwayShoulder_Eastbound_North", Vector3(center_x, SHOULDER_Y, -half_length), Vector3(center_x, SHOULDER_Y, ramp_z - RAMP_SHOULDER_OPENING_HALF_LENGTH), SHOULDER_WIDTH, material)
			_add_ribbon(parent, "HighwayShoulder_Eastbound_South", Vector3(center_x, SHOULDER_Y, ramp_z + RAMP_SHOULDER_OPENING_HALF_LENGTH), Vector3(center_x, SHOULDER_Y, half_length), SHOULDER_WIDTH, material)
		else:
			_add_ribbon(parent, "HighwayShoulder_Westbound_North", Vector3(center_x, SHOULDER_Y, -half_length), Vector3(center_x, SHOULDER_Y, ramp_z - RAMP_SHOULDER_OPENING_HALF_LENGTH), SHOULDER_WIDTH, material)
			_add_ribbon(parent, "HighwayShoulder_Westbound_South", Vector3(center_x, SHOULDER_Y, ramp_z + RAMP_SHOULDER_OPENING_HALF_LENGTH), Vector3(center_x, SHOULDER_Y, half_length), SHOULDER_WIDTH, material)


static func _build_carriageways(parent: Node3D, asphalt: Material) -> void:
	for direction_index in range(2):
		var side := -1.0 if direction_index == 0 else 1.0
		var center_x := HIGHWAY_CENTER_X + side * CARRIAGEWAY_OFFSET
		_add_ribbon(
			parent,
			"HighwayCarriageway_Westbound" if direction_index == 0 else "HighwayCarriageway_Eastbound",
			Vector3(center_x, ASPHALT_Y, -HIGHWAY_LENGTH * 0.5),
			Vector3(center_x, ASPHALT_Y, HIGHWAY_LENGTH * 0.5),
			CARRIAGEWAY_WIDTH,
			asphalt
		)


static func _build_continuous_ramp_gateway(parent: Node3D, asphalt: Material, road_system: Node) -> void:
	if not is_instance_valid(road_system) or not road_system.has_method("has_road"):
		push_error("[HighwaySystem] RoadSystem is missing; cannot validate the Gateway surface.")
		return
	if not road_system.has_road(GatewayConnectorScript.GATEWAY_ROAD_CELL):
		push_warning("[HighwaySystem] Gateway tile is not seeded yet; the continuous connector will terminate at its reserved west edge.")

	var gateway_edge := GatewayConnectorScript.get_gateway_west_edge()
	var approach := Vector3(gateway_edge.x - 6.0, GatewayConnectorScript.ROAD_SURFACE_Y, gateway_edge.z - 9.0)
	var ramp_points := HighwayRampScript.get_centerline(HIGHWAY_CENTER_X, approach)
	if ramp_points.size() < 2:
		push_error("[HighwaySystem] Ramp centreline is invalid.")
		return

	# The ramp and connector are one mesh, not two coplanar meshes that merely
	# touch at an endpoint. This removes the visible seam and any depth-buffer
	# disagreement at their shared cross-section.
	var points := ramp_points.duplicate()
	points.append(gateway_edge)
	var widths := PackedFloat32Array()
	for _index in range(ramp_points.size()):
		widths.append(HighwayRampScript.RAMP_START_WIDTH)
	# Taper only on the final connector leg, reaching the exact Gateway width
	# at the tile boundary. The first connector cross-section remains 3.7 m.
	widths.append(GatewayConnectorScript.ROAD_WIDTH)

	if points[points.size() - 2].distance_to(gateway_edge) < 0.025:
		push_error("[HighwaySystem] Ramp-to-Gateway connector contains a degenerate final segment.")
		return

	var surface := RoadContainerScript.create_segment(
		"ContinuousRampGatewaySurface", points, widths, asphalt, 7.0
	)
	if surface == null:
		push_error("[HighwaySystem] Failed to create the continuous ramp/Gateway surface.")
		return
	parent.add_child(surface)
	_build_ramp_surface_details(parent, ramp_points, HighwayRampScript.RAMP_START_WIDTH, "ExitRamp")


static func _build_independent_entry_ramp(parent: Node3D, asphalt: Material) -> void:
	var gateway_edge := GatewayConnectorScript.get_gateway_west_edge()
	var approach := Vector3(gateway_edge.x - 6.0, GatewayConnectorScript.ROAD_SURFACE_Y, gateway_edge.z - 9.0)
	var points := HighwayRampScript.get_entry_centerline(HIGHWAY_CENTER_X, approach)
	if points.size() < 2:
		push_error("[HighwaySystem] Independent entry-ramp centreline is invalid.")
		return
	var widths := RoadGeometryScript.constant_widths(points, HighwayRampScript.RAMP_START_WIDTH)
	var surface := RoadContainerScript.create_segment("IndependentWestboundEntryRamp", points, widths, asphalt, 7.0)
	if surface == null:
		push_error("[HighwaySystem] Failed to create the independent westbound entry ramp.")
		return
	parent.add_child(surface)
	_build_ramp_surface_details(parent, points, HighwayRampScript.RAMP_START_WIDTH, "EntryRamp")



static func _build_ramp_surface_details(parent: Node3D, points: PackedVector3Array, road_width: float, prefix: String) -> void:
	if points.size() < 3:
		return
	var shoulder_material := StandardMaterial3D.new()
	shoulder_material.albedo_color = Color("#777D79")
	shoulder_material.roughness = 1.0
	shoulder_material.cull_mode = BaseMaterial3D.CULL_DISABLED
	var marking_material := RoadMaterialsScript.make_marking()
	var left_shoulder := PackedVector3Array()
	var right_shoulder := PackedVector3Array()
	var left_edge := PackedVector3Array()
	var right_edge := PackedVector3Array()
	for index in range(points.size()):
		var tangent := points[mini(index + 1, points.size() - 1)] - points[maxi(index - 1, 0)]
		tangent.y = 0.0
		if tangent.length_squared() < 0.0001:
			tangent = points[mini(index + 1, points.size() - 1)] - points[index]
			tangent.y = 0.0
		if tangent.length_squared() < 0.0001:
			tangent = points[index] - points[maxi(index - 1, 0)]
			tangent.y = 0.0
		if tangent.length_squared() < 0.0001:
			push_error("[HighwaySystem] Ramp detail tangent is degenerate.")
			return
		var side := Vector3.UP.cross(tangent.normalized()).normalized()
		var center := points[index]
		center.y += 0.008
		left_shoulder.append(center - side * (road_width * 0.5 + 0.42))
		right_shoulder.append(center + side * (road_width * 0.5 + 0.42))
		var edge_center := center - side * (road_width * 0.5 - 0.10)
		left_edge.append(edge_center)
		edge_center = center + side * (road_width * 0.5 - 0.10)
		right_edge.append(edge_center)
	var shoulder_widths := RoadGeometryScript.constant_widths(points, 0.84)
	var left_shoulder_surface := RoadContainerScript.create_segment(prefix + "LeftShoulder", left_shoulder, shoulder_widths, shoulder_material, 9.0)
	var right_shoulder_surface := RoadContainerScript.create_segment(prefix + "RightShoulder", right_shoulder, shoulder_widths, shoulder_material, 9.0)
	if left_shoulder_surface != null:
		parent.add_child(left_shoulder_surface)
	if right_shoulder_surface != null:
		parent.add_child(right_shoulder_surface)
	var edge_widths := RoadGeometryScript.constant_widths(points, 0.10)
	var left_line := RoadContainerScript.create_segment(prefix + "LeftEdgeLine", left_edge, edge_widths, marking_material, 9.0)
	var right_line := RoadContainerScript.create_segment(prefix + "RightEdgeLine", right_edge, edge_widths, marking_material, 9.0)
	if left_line != null:
		parent.add_child(left_line)
	if right_line != null:
		parent.add_child(right_line)


static func _build_median(parent: Node3D) -> void:
	var mesh := BoxMesh.new()
	mesh.size = Vector3(MEDIAN_WIDTH, 0.56, HIGHWAY_LENGTH)
	var instance := MeshInstance3D.new()
	instance.name = "HighwayConcreteMedian"
	instance.mesh = mesh
	instance.position = Vector3(HIGHWAY_CENTER_X, 0.435, 0.0)
	instance.material_override = RoadMaterialsScript.make_concrete()
	instance.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	parent.add_child(instance)


static func _build_lane_markings(parent: Node3D) -> void:
	# All dashed markings are merged into one ArrayMesh; no per-dash nodes or MultiMesh.
	var dash := BoxMesh.new()
	dash.size = Vector3(0.09, 0.012, DASH_LENGTH)
	var surface := SurfaceTool.new()
	surface.begin(Mesh.PRIMITIVE_TRIANGLES)
	for direction_index in range(2):
		var side := -1.0 if direction_index == 0 else 1.0
		var center_x := HIGHWAY_CENTER_X + side * CARRIAGEWAY_OFFSET
		for divider in [-LANE_WIDTH * 0.5, LANE_WIDTH * 0.5]:
			var x: float = center_x + float(divider)
			for segment in range(0, int(HIGHWAY_LENGTH / (DASH_LENGTH + DASH_GAP))):
				var z := -HIGHWAY_LENGTH * 0.5 + 3.0 + float(segment) * (DASH_LENGTH + DASH_GAP)
				surface.append_from(dash, 0, Transform3D(Basis.IDENTITY, Vector3(x, ASPHALT_Y + 0.012, z)))
	var markings := MeshInstance3D.new()
	markings.name = "HighwayLaneDashes"
	markings.mesh = surface.commit()
	markings.material_override = RoadMaterialsScript.make_marking()
	markings.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	parent.add_child(markings)

	# Batch all edge markings, but keep the eastbound outer edge open at the
	# exact ramp mouth. A continuous stripe here visually and physically reads
	# as a closed carriageway boundary across the exit.
	var line := BoxMesh.new()
	var line_surface := SurfaceTool.new()
	line_surface.begin(Mesh.PRIMITIVE_TRIANGLES)
	for direction_index in range(2):
		var side := -1.0 if direction_index == 0 else 1.0
		var center_x := HIGHWAY_CENTER_X + side * CARRIAGEWAY_OFFSET
		for offset in [-5.25, 5.25]:
			for z_range in get_edge_line_ranges(direction_index, float(offset)):
				line.size = Vector3(0.10, 0.012, z_range.y - z_range.x)
				var center_z := (z_range.x + z_range.y) * 0.5
				line_surface.append_from(line, 0, Transform3D(Basis.IDENTITY, Vector3(center_x + float(offset), ASPHALT_Y + 0.012, center_z)))
	var edge_lines := MeshInstance3D.new()
	edge_lines.name = "HighwayEdgeLines"
	edge_lines.mesh = line_surface.commit()
	edge_lines.material_override = RoadMaterialsScript.make_marking()
	edge_lines.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	parent.add_child(edge_lines)


static func get_edge_line_ranges(direction_index: int, offset: float) -> Array[Vector2]:
	var z_min := -HIGHWAY_LENGTH * 0.5 + 1.0
	var z_max := HIGHWAY_LENGTH * 0.5 - 1.0
	# direction_index 1 is the eastbound carriageway; +5.25 m is its outer edge.
	if (direction_index == 1 and is_equal_approx(offset, 5.25)) or (direction_index == 0 and is_equal_approx(offset, -5.25)):
		var opening_start := RAMP_EXIT_STATION_Z - RAMP_SHOULDER_OPENING_HALF_LENGTH
		var opening_end := RAMP_EXIT_STATION_Z + RAMP_SHOULDER_OPENING_HALF_LENGTH
		return [Vector2(z_min, opening_start), Vector2(opening_end, z_max)]
	return [Vector2(z_min, z_max)]


static func _add_guardrail_segment(parent: Node3D, node_name: String, x: float, z_start: float, z_end: float, material: Material) -> void:
	if z_end - z_start < 0.5:
		return
	var mesh := BoxMesh.new()
	mesh.size = Vector3(0.14, 0.58, z_end - z_start)
	var rail := MeshInstance3D.new()
	rail.name = node_name
	rail.mesh = mesh
	rail.position = Vector3(x, 0.46, (z_start + z_end) * 0.5)
	rail.material_override = material
	rail.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	parent.add_child(rail)


static func _build_guardrails(parent: Node3D) -> void:
	var material := RoadMaterialsScript.make_concrete()
	var z_min := -HIGHWAY_LENGTH * 0.5
	var z_max := HIGHWAY_LENGTH * 0.5
	var west_x := HIGHWAY_CENTER_X - 13.35
	var east_x := HIGHWAY_CENTER_X + 13.35
	var opening_start := RAMP_EXIT_STATION_Z - RAMP_SHOULDER_OPENING_HALF_LENGTH
	var opening_end := RAMP_EXIT_STATION_Z + RAMP_SHOULDER_OPENING_HALF_LENGTH
	_add_guardrail_segment(parent, "HighwayOuterGuardrail_Westbound_North", west_x, z_min, opening_start, material)
	_add_guardrail_segment(parent, "HighwayOuterGuardrail_Westbound_South", west_x, opening_end, z_max, material)
	# The eastbound outer barrier must have a physical gap for the exit ramp.
	# Its opening shares the same station and clear length as the shoulder gap.
	_add_guardrail_segment(parent, "HighwayOuterGuardrail_Eastbound_North", east_x, z_min, opening_start, material)
	_add_guardrail_segment(parent, "HighwayOuterGuardrail_Eastbound_South", east_x, opening_end, z_max, material)
