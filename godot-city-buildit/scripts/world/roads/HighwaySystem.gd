extends RefCounted
class_name HighwaySystem

const RoadGeometryScript = preload("res://scripts/world/roads/RoadGeometry.gd")
const RoadContainerScript = preload("res://scripts/world/roads/RoadContainer.gd")
const RoadMaterialsScript = preload("res://scripts/world/roads/RoadMaterials.gd")
const GatewayConnectorScript = preload("res://scripts/world/roads/GatewayConnector.gd")
const HighwayTunnelPortalsScript = preload("res://scripts/world/roads/HighwayTunnelPortals.gd")

const HIGHWAY_CENTER_X := -85.0
const HIGHWAY_LENGTH := 700.0
const CARRIAGEWAY_WIDTH := 14.8
const CARRIAGEWAY_OFFSET := 7.8
const SHOULDER_WIDTH := 1.5
const SHOULDER_EDGE_OVERLAP := 0.04
const SHOULDER_CENTER_OFFSET := CARRIAGEWAY_OFFSET + CARRIAGEWAY_WIDTH * 0.5 + SHOULDER_WIDTH * 0.5 - SHOULDER_EDGE_OVERLAP
const SHOULDER_Y := 0.055
const ASPHALT_Y := 0.16
const MEDIAN_WIDTH := 0.8
const LANE_COUNT_PER_CARRIAGEWAY := 4
const TOTAL_LANE_COUNT := LANE_COUNT_PER_CARRIAGEWAY * 2
const ASPHALT_TOTAL_WIDTH := CARRIAGEWAY_WIDTH * 2.0 + MEDIAN_WIDTH
const LANE_WIDTH := CARRIAGEWAY_WIDTH / float(LANE_COUNT_PER_CARRIAGEWAY)
const LANE_CENTER_OFFSETS: Array[float] = [
	CARRIAGEWAY_OFFSET + LANE_WIDTH * 1.5,
	CARRIAGEWAY_OFFSET + LANE_WIDTH * 0.5,
	CARRIAGEWAY_OFFSET - LANE_WIDTH * 0.5,
	CARRIAGEWAY_OFFSET - LANE_WIDTH * 1.5
]
const LANE_DIVIDER_OFFSETS: Array[float] = [
	-LANE_WIDTH,
	0.0,
	LANE_WIDTH
]
const EDGE_LINE_OFFSET := CARRIAGEWAY_WIDTH * 0.5 - 0.35
const DASH_LENGTH := 3.0
const DASH_GAP := 3.0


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
	HighwayTunnelPortalsScript.build(root)
	# Detached guardrail rails caused dark, broken strips on the surrounding soil.
	# The continuous gravel shoulders and edge stripes define the road boundary.
	_build_continuous_ramp_gateway(root, asphalt, road_system)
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


static func _add_shoulder_segment(parent: Node3D, side: float, z_start: float, z_end: float, material: Material) -> void:
	if z_end - z_start < 0.5:
		return
	var center_x := HIGHWAY_CENTER_X + side * SHOULDER_CENTER_OFFSET
	var mesh := BoxMesh.new()
	mesh.size = Vector3(SHOULDER_WIDTH, 0.15, z_end - z_start)
	var strip := MeshInstance3D.new()
	strip.name = "HighwayGravelShoulder_%s_%d" % ["Westbound" if side < 0.0 else "Eastbound", int(round((z_start + z_end) * 0.5))]
	strip.mesh = mesh
	strip.position = Vector3(center_x, SHOULDER_Y, (z_start + z_end) * 0.5)
	strip.material_override = material
	strip.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	parent.add_child(strip)


static func _build_shoulder(parent: Node3D) -> void:
	# Keep both motorway shoulders continuous; the city road crosses at grade.
	var material := StandardMaterial3D.new()
	material.albedo_color = Color("#928875")
	material.roughness = 1.0
	material.metallic = 0.0
	var z_min := -HIGHWAY_LENGTH * 0.5
	var z_max := HIGHWAY_LENGTH * 0.5
	for side in [-1.0, 1.0]:
		_add_shoulder_segment(parent, float(side), z_min, z_max, material)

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
	# One ordinary two-way city road crosses the existing motorway at grade.
	# No ramps, bridge deck, piers, barriers, or changes to the eight highway lanes.
	var crossing := GatewayConnectorScript.build(parent, road_system, asphalt)
	if crossing == Vector3.ZERO:
		push_error("[HighwaySystem] City/highway crossing could not be created.")


static func _build_median(parent: Node3D) -> void:
	# Leave a full-width, at-grade opening where the city connector crosses.
	# The concrete base and attached steel guardrail form a no-drive median.
	# The carriageways and all 8 traffic lanes remain unchanged.
	var gateway_center_z: float = GatewayConnectorScript.get_gateway_center().z
	var opening_half_length: float = (GatewayConnectorScript.ROAD_WIDTH + 1.0) * 0.5
	var highway_start := -HIGHWAY_LENGTH * 0.5
	var highway_end := HIGHWAY_LENGTH * 0.5
	var median_ranges := [
		Vector2(highway_start, gateway_center_z - opening_half_length),
		Vector2(gateway_center_z + opening_half_length, highway_end)
	]
	var material := RoadMaterialsScript.make_concrete()
	var guardrail_material := StandardMaterial3D.new()
	guardrail_material.albedo_color = Color("#AAB4BA")
	guardrail_material.roughness = 0.42
	guardrail_material.metallic = 0.72
	for index in range(median_ranges.size()):
		var segment: Vector2 = median_ranges[index]
		var segment_length := segment.y - segment.x
		if segment_length <= 0.0:
			continue
		var mesh := BoxMesh.new()
		mesh.size = Vector3(MEDIAN_WIDTH, 0.56, segment_length)
		var instance := MeshInstance3D.new()
		instance.name = "HighwayConcreteMedian_%d" % index
		instance.mesh = mesh
		instance.position = Vector3(HIGHWAY_CENTER_X, 0.435, (segment.x + segment.y) * 0.5)
		instance.material_override = material
		instance.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		parent.add_child(instance)
		_build_median_guardrail(parent, segment, index, guardrail_material)


static func _build_median_guardrail(parent: Node3D, segment: Vector2, segment_index: int, material: Material) -> void:
	var span_length := segment.y - segment.x
	if span_length <= 1.0:
		return
	var center_z := (segment.x + segment.y) * 0.5
	for rail_level in range(2):
		var rail := MeshInstance3D.new()
		rail.name = "HighwayGuardrail_Beam_%d_%d" % [segment_index, rail_level]
		var rail_mesh := BoxMesh.new()
		rail_mesh.size = Vector3(0.18, 0.14, span_length)
		rail.mesh = rail_mesh
		rail.position = Vector3(HIGHWAY_CENTER_X, 0.86 + float(rail_level) * 0.28, center_z)
		rail.material_override = material
		rail.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		parent.add_child(rail)

	# One MultiMesh keeps the regularly spaced steel posts inexpensive on mobile.
	var post_mesh := BoxMesh.new()
	post_mesh.size = Vector3(0.14, 0.72, 0.18)
	var post_spacing := 4.0
	var post_count := int(floor(span_length / post_spacing)) + 1
	var posts := MultiMesh.new()
	posts.transform_format = MultiMesh.TRANSFORM_3D
	posts.mesh = post_mesh
	posts.instance_count = post_count
	for post_index in range(post_count):
		var post_z := minf(segment.x + float(post_index) * post_spacing, segment.y)
		posts.set_instance_transform(
			post_index,
			Transform3D(Basis.IDENTITY, Vector3(HIGHWAY_CENTER_X, 0.96, post_z))
		)
	var post_instance := MultiMeshInstance3D.new()
	post_instance.name = "HighwayGuardrail_Posts_%d" % segment_index
	post_instance.multimesh = posts
	post_instance.material_override = material
	post_instance.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	parent.add_child(post_instance)


static func _build_lane_markings(parent: Node3D) -> void:
	# Three dashed dividers create four clearly separated lanes per carriageway.
	var dash := BoxMesh.new()
	dash.size = Vector3(0.09, 0.012, DASH_LENGTH)
	var surface := SurfaceTool.new()
	surface.begin(Mesh.PRIMITIVE_TRIANGLES)
	for direction_index in range(2):
		var side := -1.0 if direction_index == 0 else 1.0
		var center_x := HIGHWAY_CENTER_X + side * CARRIAGEWAY_OFFSET
		for divider in LANE_DIVIDER_OFFSETS:
			var x: float = center_x + float(divider)
			for segment in range(0, int(HIGHWAY_LENGTH / (DASH_LENGTH + DASH_GAP))):
				var z := -HIGHWAY_LENGTH * 0.5 + 3.0 + float(segment) * (DASH_LENGTH + DASH_GAP)
				surface.append_from(dash, 0, Transform3D(Basis.IDENTITY, Vector3(x, ASPHALT_Y + 0.014, z)))
	var markings := MeshInstance3D.new()
	markings.name = "HighwayLaneDashes"
	markings.mesh = surface.commit()
	markings.material_override = RoadMaterialsScript.make_marking()
	markings.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	parent.add_child(markings)

	# Continuous outer and inner edge lines: the motorway geometry is unchanged.
	var line := BoxMesh.new()
	var line_surface := SurfaceTool.new()
	line_surface.begin(Mesh.PRIMITIVE_TRIANGLES)
	var z_min := -HIGHWAY_LENGTH * 0.5
	var z_max := HIGHWAY_LENGTH * 0.5
	for direction_index in range(2):
		var side := -1.0 if direction_index == 0 else 1.0
		var center_x := HIGHWAY_CENTER_X + side * CARRIAGEWAY_OFFSET
		for edge_offset in [-side * EDGE_LINE_OFFSET, side * EDGE_LINE_OFFSET]:
			line.size = Vector3(0.14, 0.018, HIGHWAY_LENGTH)
			line_surface.append_from(
				line, 0,
				Transform3D(Basis.IDENTITY, Vector3(center_x + edge_offset, ASPHALT_Y + 0.035, (z_min + z_max) * 0.5))
			)
	var edge_lines := MeshInstance3D.new()
	edge_lines.name = "HighwayEdgeLines"
	edge_lines.mesh = line_surface.commit()
	var edge_material := RoadMaterialsScript.make_marking()
	edge_material.render_priority = 1
	edge_lines.material_override = edge_material
	edge_lines.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	parent.add_child(edge_lines)

static func get_edge_line_ranges(_direction_index: int, _offset: float) -> Array[Vector2]:
	return [Vector2(-HIGHWAY_LENGTH * 0.5, HIGHWAY_LENGTH * 0.5)]
