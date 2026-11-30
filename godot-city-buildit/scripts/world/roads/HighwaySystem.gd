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
const SHOULDER_Y := 0.105
const ASPHALT_Y := 0.16
const MEDIAN_WIDTH := 0.8
const LANE_COUNT_PER_CARRIAGEWAY := 3
const TOTAL_LANE_COUNT := LANE_COUNT_PER_CARRIAGEWAY * 2
const ASPHALT_TOTAL_WIDTH := CARRIAGEWAY_WIDTH * 2.0 + MEDIAN_WIDTH
const LANE_WIDTH := CARRIAGEWAY_WIDTH / float(LANE_COUNT_PER_CARRIAGEWAY)
const OUTER_LINE_OFFSET := CARRIAGEWAY_OFFSET + 5.25
const DASH_LENGTH := 3.0
const DASH_GAP := 3.0
const RAMP_OPENING_CENTER_Z := -112.0
const RAMP_OPENING_HALF_LENGTH := 20.0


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

	_build_shoulders(root)
	_build_carriageways(root, asphalt)
	_build_median(root)
	_build_lane_markings(root)
	_build_guardrails(root)

	var gateway_edge := GatewayConnectorScript.get_gateway_west_edge()
	var approach := Vector3(gateway_edge.x - 6.0, GatewayConnectorScript.ROAD_SURFACE_Y, gateway_edge.z - 9.0)
	HighwayRampScript.build_continuous_gateway(root, asphalt, HIGHWAY_CENTER_X, approach, gateway_edge)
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


static func _build_shoulders(parent: Node3D) -> void:
	var material := StandardMaterial3D.new()
	material.albedo_color = Color("#777D79")
	material.roughness = 1.0
	material.cull_mode = BaseMaterial3D.CULL_DISABLED
	var z_min := -HIGHWAY_LENGTH * 0.5
	var z_max := HIGHWAY_LENGTH * 0.5
	var west_outer_edge := HIGHWAY_CENTER_X - CARRIAGEWAY_OFFSET - CARRIAGEWAY_WIDTH * 0.5
	var east_outer_edge := HIGHWAY_CENTER_X + CARRIAGEWAY_OFFSET + CARRIAGEWAY_WIDTH * 0.5
	var west_shoulder_x := west_outer_edge - SHOULDER_WIDTH * 0.5
	var east_shoulder_x := east_outer_edge + SHOULDER_WIDTH * 0.5
	_add_ribbon(parent, "HighwayShoulder_West", Vector3(west_shoulder_x, SHOULDER_Y, z_min), Vector3(west_shoulder_x, SHOULDER_Y, z_max), SHOULDER_WIDTH, material)
	var opening_start := RAMP_OPENING_CENTER_Z - RAMP_OPENING_HALF_LENGTH
	var opening_end := RAMP_OPENING_CENTER_Z + RAMP_OPENING_HALF_LENGTH
	_add_ribbon(parent, "HighwayShoulder_East_North", Vector3(east_shoulder_x, SHOULDER_Y, z_min), Vector3(east_shoulder_x, SHOULDER_Y, opening_start), SHOULDER_WIDTH, material)
	_add_ribbon(parent, "HighwayShoulder_East_South", Vector3(east_shoulder_x, SHOULDER_Y, opening_end), Vector3(east_shoulder_x, SHOULDER_Y, z_max), SHOULDER_WIDTH, material)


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

	var line := BoxMesh.new()
	line.size = Vector3(0.10, 0.012, HIGHWAY_LENGTH - 2.0)
	var line_surface := SurfaceTool.new()
	line_surface.begin(Mesh.PRIMITIVE_TRIANGLES)
	for direction_index in range(2):
		var side := -1.0 if direction_index == 0 else 1.0
		var center_x := HIGHWAY_CENTER_X + side * CARRIAGEWAY_OFFSET
		for offset in [-5.25, 5.25]:
			line_surface.append_from(line, 0, Transform3D(Basis.IDENTITY, Vector3(center_x + offset, ASPHALT_Y + 0.012, 0.0)))
	var edge_lines := MeshInstance3D.new()
	edge_lines.name = "HighwayEdgeLines"
	edge_lines.mesh = line_surface.commit()
	edge_lines.material_override = RoadMaterialsScript.make_marking()
	edge_lines.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	parent.add_child(edge_lines)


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
	_add_guardrail_segment(parent, "HighwayOuterGuardrail_West", west_x, z_min, z_max, material)
	var opening_start := RAMP_OPENING_CENTER_Z - RAMP_OPENING_HALF_LENGTH
	var opening_end := RAMP_OPENING_CENTER_Z + RAMP_OPENING_HALF_LENGTH
	_add_guardrail_segment(parent, "HighwayOuterGuardrail_East_North", east_x, z_min, opening_start, material)
	_add_guardrail_segment(parent, "HighwayOuterGuardrail_East_South", east_x, opening_end, z_max, material)
