extends RefCounted
class_name HighwaySystem

const RoadGeometryScript = preload("res://scripts/world/roads/RoadGeometry.gd")
const RoadContainerScript = preload("res://scripts/world/roads/RoadContainer.gd")
const RoadMaterialsScript = preload("res://scripts/world/roads/RoadMaterials.gd")
const GatewayConnectorScript = preload("res://scripts/world/roads/GatewayConnector.gd")
const HighwayRampScript = preload("res://scripts/world/roads/HighwayRamp.gd")

const HIGHWAY_CENTER_X := -85.0
const HIGHWAY_LENGTH := 700.0
const CARRIAGEWAY_WIDTH := 25.9
const CARRIAGEWAY_OFFSET := 13.35
const SHOULDER_WIDTH := 1.5
const SHOULDER_EDGE_OVERLAP := 0.04
const SHOULDER_CENTER_OFFSET := CARRIAGEWAY_OFFSET + CARRIAGEWAY_WIDTH * 0.5 + SHOULDER_WIDTH * 0.5 - SHOULDER_EDGE_OVERLAP
const SHOULDER_Y := 0.055
const ASPHALT_Y := 0.16
const MEDIAN_WIDTH := 0.8
const LANE_COUNT_PER_CARRIAGEWAY := 7
const TOTAL_LANE_COUNT := LANE_COUNT_PER_CARRIAGEWAY * 2
const ASPHALT_TOTAL_WIDTH := CARRIAGEWAY_WIDTH * 2.0 + MEDIAN_WIDTH
const LANE_WIDTH := CARRIAGEWAY_WIDTH / float(LANE_COUNT_PER_CARRIAGEWAY)
const LANE_CENTER_OFFSETS: Array[float] = [
	CARRIAGEWAY_OFFSET + LANE_WIDTH * 3.0,
	CARRIAGEWAY_OFFSET + LANE_WIDTH * 2.0,
	CARRIAGEWAY_OFFSET + LANE_WIDTH,
	CARRIAGEWAY_OFFSET,
	CARRIAGEWAY_OFFSET - LANE_WIDTH,
	CARRIAGEWAY_OFFSET - LANE_WIDTH * 2.0,
	CARRIAGEWAY_OFFSET - LANE_WIDTH * 3.0
]
const LANE_DIVIDER_OFFSETS: Array[float] = [
	-LANE_WIDTH * 2.5,
	-LANE_WIDTH * 1.5,
	-LANE_WIDTH * 0.5,
	LANE_WIDTH * 0.5,
	LANE_WIDTH * 1.5,
	LANE_WIDTH * 2.5
]
const EDGE_LINE_OFFSET := CARRIAGEWAY_WIDTH * 0.5 - 0.35
const DASH_LENGTH := 3.0
const DASH_GAP := 3.0
const RAMP_EXIT_STATION_Z := -12.0
const RAMP_ENTRY_STATION_Z := -112.0
const EXIT_OPENING_HALF_LENGTH := 8.0
const ENTRY_OPENING_HALF_LENGTH := 20.0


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
	# Both motorway directions have a clear shoulder opening where their
	# independent ramps leave the carriageways. The asphalt and ramp geometry
	# share the same station and opening length.
	var material := StandardMaterial3D.new()
	material.albedo_color = Color("#928875")
	material.roughness = 1.0
	material.metallic = 0.0
	var z_min := -HIGHWAY_LENGTH * 0.5
	var z_max := HIGHWAY_LENGTH * 0.5
	for side in [-1.0, 1.0]:
		# Entry leaves the westbound side far south; exit branches beside the Gateway.
		var station := RAMP_ENTRY_STATION_Z if side < 0.0 else RAMP_EXIT_STATION_Z
		var half_length := ENTRY_OPENING_HALF_LENGTH if side < 0.0 else EXIT_OPENING_HALF_LENGTH
		var opening_start := station - half_length
		var opening_end := station + half_length
		_add_shoulder_segment(parent, float(side), z_min, opening_start, material)
		_add_shoulder_segment(parent, float(side), opening_end, z_max, material)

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
	# Two independent one-way ramps connect opposite motorway carriageways to
	# one city gateway throat. The city-to-highway ramp crosses on a raised deck.
	var gateway_approach := GatewayConnectorScript.build(parent, road_system, asphalt)
	if gateway_approach == Vector3.ZERO:
		push_error("[HighwaySystem] Gateway connector could not be created.")
		return
	# Each one-way ramp meets a different lane of the two-way city gateway.
	var highway_to_city := HighwayRampScript.build(parent, asphalt, HIGHWAY_CENTER_X, GatewayConnectorScript.get_exit_approach())
	var city_to_highway := HighwayRampScript.build_entry(parent, asphalt, HIGHWAY_CENTER_X, GatewayConnectorScript.get_entry_approach())
	if highway_to_city.size() < 2 or city_to_highway.size() < 2:
		push_error("[HighwaySystem] One of the independent motorway ramps could not be created.")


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
	# Six dashed dividers create seven clearly separated lanes per carriageway.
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

	# Outer white edge lines are interrupted only at the two ramp mouths;
	# inner edge lines and all six lane dividers remain continuous.
	var line := BoxMesh.new()
	var line_surface := SurfaceTool.new()
	line_surface.begin(Mesh.PRIMITIVE_TRIANGLES)
	var z_min := -HIGHWAY_LENGTH * 0.5
	var z_max := HIGHWAY_LENGTH * 0.5
	for direction_index in range(2):
		var side := -1.0 if direction_index == 0 else 1.0
		var center_x := HIGHWAY_CENTER_X + side * CARRIAGEWAY_OFFSET
		var station := RAMP_ENTRY_STATION_Z if side < 0.0 else RAMP_EXIT_STATION_Z
		var half_length := ENTRY_OPENING_HALF_LENGTH if side < 0.0 else EXIT_OPENING_HALF_LENGTH
		var opening_start := station - half_length
		var opening_end := station + half_length
		for edge_offset in [-side * EDGE_LINE_OFFSET, side * EDGE_LINE_OFFSET]:
			line.size = Vector3(0.14, 0.018, HIGHWAY_LENGTH)
			if edge_offset * side > 0.0:
				for interval in [Vector2(z_min, opening_start), Vector2(opening_end, z_max)]:
					var segment_length: float = interval.y - interval.x
					line.size = Vector3(0.14, 0.018, segment_length)
					line_surface.append_from(
						line, 0,
						Transform3D(Basis.IDENTITY, Vector3(center_x + edge_offset, ASPHALT_Y + 0.035, (interval.x + interval.y) * 0.5))
					)
			else:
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

static func get_edge_line_ranges(direction_index: int, offset: float) -> Array[Vector2]:
	var full_range := Vector2(-HIGHWAY_LENGTH * 0.5, HIGHWAY_LENGTH * 0.5)
	var is_outer_edge := (direction_index == 0 and offset < 0.0) or (direction_index == 1 and offset > 0.0)
	if not is_outer_edge:
		return [full_range]
	var side := -1.0 if direction_index == 0 else 1.0
	var station := RAMP_ENTRY_STATION_Z if side < 0.0 else RAMP_EXIT_STATION_Z
	var half_length := ENTRY_OPENING_HALF_LENGTH if side < 0.0 else EXIT_OPENING_HALF_LENGTH
	var opening_start := station - half_length
	var opening_end := station + half_length
	return [Vector2(full_range.x, opening_start), Vector2(opening_end, full_range.y)]

