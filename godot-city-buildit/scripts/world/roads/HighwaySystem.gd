extends RefCounted
class_name HighwaySystem

const RoadGeometryScript = preload("res://scripts/world/roads/RoadGeometry.gd")
const RoadContainerScript = preload("res://scripts/world/roads/RoadContainer.gd")
const RoadMaterialsScript = preload("res://scripts/world/roads/RoadMaterials.gd")
const GatewayConnectorScript = preload("res://scripts/world/roads/GatewayConnector.gd")

const HIGHWAY_CENTER_X := -80.0
const HIGHWAY_LENGTH := 700.0
const CARRIAGEWAY_WIDTH := 14.8
const CARRIAGEWAY_OFFSET := 7.8
const SHOULDER_WIDTH := 1.5
const SHOULDER_EDGE_OVERLAP := 0.04
const SHOULDER_CENTER_OFFSET := CARRIAGEWAY_OFFSET + CARRIAGEWAY_WIDTH * 0.5 + SHOULDER_WIDTH * 0.5 - SHOULDER_EDGE_OVERLAP
const SHOULDER_Y := 0.055
const GUARDRAIL_X_OFFSET := SHOULDER_CENTER_OFFSET + SHOULDER_WIDTH * 0.5 - 0.10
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
	# Plain rectangular gravel strips; no ribbon geometry or curve sampling.
	var material := StandardMaterial3D.new()
	material.albedo_color = Color("#928875")
	material.roughness = 1.0
	material.metallic = 0.0
	var half_length := HIGHWAY_LENGTH * 0.5
	var opening_start := RAMP_EXIT_STATION_Z - RAMP_SHOULDER_OPENING_HALF_LENGTH
	var opening_end := RAMP_EXIT_STATION_Z + RAMP_SHOULDER_OPENING_HALF_LENGTH
	for side in [-1.0, 1.0]:
		var center_x := HIGHWAY_CENTER_X + float(side) * SHOULDER_CENTER_OFFSET
		var direction_name := "Westbound" if side < 0.0 else "Eastbound"
		for segment in [
			Vector2(-half_length, opening_start),
			Vector2(opening_end, half_length)
		]:
			var length: float = segment.y - segment.x
			if length <= 0.1:
				continue
			var mesh := BoxMesh.new()
			mesh.size = Vector3(SHOULDER_WIDTH, 0.15, length)
			var strip := MeshInstance3D.new()
			strip.name = "HighwayGravelShoulder_%s_%s" % [direction_name, "North" if segment.x < opening_start else "South"]
			strip.mesh = mesh
			strip.position = Vector3(center_x, SHOULDER_Y, (segment.x + segment.y) * 0.5)
			strip.material_override = material
			strip.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
			parent.add_child(strip)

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
	# One straight two-point ribbon: no Bezier sampling, no separate detail meshes.
	var gateway_edge := GatewayConnectorScript.get_gateway_west_edge()
	var highway_outer_edge_x := HIGHWAY_CENTER_X + CARRIAGEWAY_OFFSET + CARRIAGEWAY_WIDTH * 0.5
	var ramp_start := Vector3(highway_outer_edge_x + 1.85, ASPHALT_Y + 0.006, RAMP_EXIT_STATION_Z)
	var ramp_finish := Vector3(gateway_edge.x, GatewayConnectorScript.ROAD_SURFACE_Y, gateway_edge.z)
	var points := PackedVector3Array([ramp_start, ramp_finish])
	var widths := PackedFloat32Array([3.7, GatewayConnectorScript.ROAD_WIDTH])
	var surface := RoadContainerScript.create_segment("StraightGatewayAsphalt", points, widths, asphalt, 7.0)
	if surface == null:
		push_error("[HighwaySystem] Failed to create the single straight Gateway asphalt ribbon.")
		return
	parent.add_child(surface)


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
		for divider in [-LANE_WIDTH, 0.0, LANE_WIDTH]:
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
		# Keep the inner boundary marking beside the median. Remove the outer
		# white edge stripe so asphalt meets the gravel shoulder cleanly.
		var inner_offset := EDGE_LINE_OFFSET if direction_index == 0 else -EDGE_LINE_OFFSET
		for z_range in get_edge_line_ranges(direction_index, inner_offset):
			line.size = Vector3(0.10, 0.012, z_range.y - z_range.x)
			var center_z := (z_range.x + z_range.y) * 0.5
			line_surface.append_from(line, 0, Transform3D(Basis.IDENTITY, Vector3(center_x + inner_offset, ASPHALT_Y + 0.012, center_z)))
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
	var length := z_end - z_start
	if length < 1.0:
		return
	var center_z := (z_start + z_end) * 0.5
	# Two ordinary straight box rails.
	for rail_data in [
		{"name": "UpperRail", "y": 0.66, "height": 0.14},
		{"name": "LowerRail", "y": 0.36, "height": 0.08}
	]:
		var rail_mesh := BoxMesh.new()
		rail_mesh.size = Vector3(0.10, float(rail_data.height), length)
		var rail := MeshInstance3D.new()
		rail.name = node_name + "_" + str(rail_data.name)
		rail.mesh = rail_mesh
		rail.position = Vector3(x, float(rail_data.y), center_z)
		rail.material_override = material
		rail.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		parent.add_child(rail)
	# Posts are identical boxes placed at regular four-metre intervals.
	var post_mesh := BoxMesh.new()
	post_mesh.size = Vector3(0.12, 0.80, 0.12)
	var post_count := maxi(2, ceili(length / 4.0) + 1)
	var posts := MultiMesh.new()
	posts.transform_format = MultiMesh.TRANSFORM_3D
	posts.mesh = post_mesh
	posts.instance_count = post_count
	for index in range(post_count):
		var t := float(index) / float(post_count - 1)
		var z := lerpf(z_start + 0.15, z_end - 0.15, t)
		posts.set_instance_transform(index, Transform3D(Basis.IDENTITY, Vector3(x, 0.40, z)))
	var post_instance := MultiMeshInstance3D.new()
	post_instance.name = node_name + "_Posts"
	post_instance.multimesh = posts
	post_instance.material_override = material
	post_instance.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	parent.add_child(post_instance)

static func _build_guardrails(parent: Node3D) -> void:
	var material := StandardMaterial3D.new()
	material.albedo_color = Color("#AEB6B8")
	material.metallic = 0.72
	material.roughness = 0.38
	material.cull_mode = BaseMaterial3D.CULL_DISABLED
	var z_min := -HIGHWAY_LENGTH * 0.5
	var z_max := HIGHWAY_LENGTH * 0.5
	var west_x := HIGHWAY_CENTER_X - GUARDRAIL_X_OFFSET
	var east_x := HIGHWAY_CENTER_X + GUARDRAIL_X_OFFSET
	var opening_start := RAMP_EXIT_STATION_Z - RAMP_SHOULDER_OPENING_HALF_LENGTH
	var opening_end := RAMP_EXIT_STATION_Z + RAMP_SHOULDER_OPENING_HALF_LENGTH
	_add_guardrail_segment(parent, "HighwayOuterGuardrail_Westbound_North", west_x, z_min, opening_start, material)
	_add_guardrail_segment(parent, "HighwayOuterGuardrail_Westbound_South", west_x, opening_end, z_max, material)
	_add_guardrail_segment(parent, "HighwayOuterGuardrail_Eastbound_North", east_x, z_min, opening_start, material)
	_add_guardrail_segment(parent, "HighwayOuterGuardrail_Eastbound_South", east_x, opening_end, z_max, material)
