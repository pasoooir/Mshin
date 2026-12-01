extends RefCounted
class_name HighwayRamp

const RoadGeometryScript = preload("res://scripts/world/roads/RoadGeometry.gd")
const RoadMaterialsScript = preload("res://scripts/world/roads/RoadMaterials.gd")

const RAMP_START_WIDTH := 3.7
const CARRIAGEWAY_WIDTH := 25.9
const CARRIAGEWAY_OFFSET := 13.35
const ROAD_Y := 0.08
const RAMP_START_Y := 0.16
const ENTRY_RAMP_DECK_HEIGHT := 5.8
const ENTRY_RAMP_START_Z := -112.0
const DECK_THICKNESS := 0.34
const DECK_SEGMENT_OVERLAP := 0.16
const SUPPORT_SPACING := 8.0


static func get_centerline(highway_center_x: float, gateway_approach: Vector3) -> PackedVector3Array:
	# Highway-to-city exit leaves the outside edge of the south-to-north carriageway.
	var outer_edge_x := highway_center_x + CARRIAGEWAY_OFFSET + CARRIAGEWAY_WIDTH * 0.5
	var start_center_x := outer_edge_x + RAMP_START_WIDTH * 0.5
	var start := Vector3(start_center_x, RAMP_START_Y, -112.0)
	var finish := Vector3(gateway_approach.x, ROAD_Y, gateway_approach.z)
	var control_a := Vector3(start_center_x, RAMP_START_Y, -72.0)
	var control_b := Vector3(gateway_approach.x - 12.0, 0.105, gateway_approach.z - 18.0)
	return RoadGeometryScript.sample_cubic(start, control_a, control_b, finish, 32)


# City-to-highway entry uses the opposite carriageway and passes above the exit
# connection. Its deck is built from ordinary Godot BoxMesh segments and piers.
static func get_entry_centerline(highway_center_x: float, gateway_approach: Vector3) -> PackedVector3Array:
	var outer_edge_x := highway_center_x - CARRIAGEWAY_OFFSET - CARRIAGEWAY_WIDTH * 0.5
	var start_center_x := outer_edge_x - RAMP_START_WIDTH * 0.5
	var start := Vector3(start_center_x, RAMP_START_Y, ENTRY_RAMP_START_Z)
	var finish := gateway_approach
	# A direct diagonal bridge: leave the westbound carriageway at a
	# right angle, cross the median and opposite carriageway once, then
	# arrive tangent to the eastbound city approach. No loop or U-turn.
	var control_a := start + Vector3(0.0, 0.0, 30.0)
	var control_b := finish - Vector3(30.0, 0.0, 0.0)
	var points := RoadGeometryScript.sample_cubic(start, control_a, control_b, finish, 48)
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
	return RoadGeometryScript.constant_widths(points, RAMP_START_WIDTH)


static func _make_box_segment(
	parent: Node3D,
	node_name: String,
	start: Vector3,
	finish: Vector3,
	width: float,
	height: float,
	material: Material,
	y_offset: float = 0.0
) -> void:
	var tangent := finish - start
	var length := tangent.length()
	if length < 0.05:
		return
	tangent /= length
	var side := Vector3.UP.cross(tangent).normalized()
	if side.length_squared() < 0.001:
		side = Vector3.RIGHT
	var up := tangent.cross(side).normalized()
	var mesh := BoxMesh.new()
	mesh.size = Vector3(width, height, length + DECK_SEGMENT_OVERLAP)
	var instance := MeshInstance3D.new()
	instance.name = node_name
	instance.mesh = mesh
	instance.transform = Transform3D(
		Basis(side, up, tangent),
		(start + finish) * 0.5 + up * y_offset
	)
	instance.material_override = material
	instance.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	instance.gi_mode = GeometryInstance3D.GI_MODE_DISABLED
	parent.add_child(instance)


static func _build_box_road(parent: Node3D, points: PackedVector3Array, asphalt: Material, raised: bool) -> void:
	# A single continuous ribbon keeps asphalt UVs metre-scaled around the curve.
	# The previous per-sample BoxMesh deck stretched the full texture over every
	# short segment, making the ramp visibly grey and segmented in WebGL.
	var deck := RoadGeometryScript.create_road_instance(
		"ContinuousAsphaltDeck",
		points,
		get_width_profile(points),
		asphalt,
		8.0
	)
	if deck == null:
		push_error("[HighwayRamp] Continuous asphalt deck could not be generated.")
		return
	parent.add_child(deck)

	var concrete := StandardMaterial3D.new()
	concrete.albedo_color = Color("#AEB5B2")
	concrete.roughness = 0.94
	concrete.cull_mode = BaseMaterial3D.CULL_DISABLED

	var travelled := 0.0
	var next_support_at := SUPPORT_SPACING
	for index in range(points.size() - 1):
		var start := points[index]
		var finish := points[index + 1]
		var segment_length := start.distance_to(finish)

		if raised and minf(start.y, finish.y) > 1.2:
			# Continuous concrete barriers follow the same centreline as asphalt.
			for edge_side in [-1.0, 1.0]:
				var barrier_tangent := finish - start
				barrier_tangent.y = 0.0
				var barrier_side := Vector3.UP.cross(barrier_tangent.normalized()).normalized()
				var edge_offset: Vector3 = barrier_side * edge_side * (RAMP_START_WIDTH * 0.5 - 0.12)
				_make_box_segment(
					parent,
					"BridgeBarrier_%02d_%s" % [index, "L" if edge_side < 0.0 else "R"],
					start + edge_offset,
					finish + edge_offset,
					0.16,
					0.52,
					concrete,
					0.24
				)

		travelled += segment_length
		if raised and travelled >= next_support_at and points[index + 1].y > 1.4:
			var support_point := points[index + 1]
			var support_height := maxf(support_point.y - DECK_THICKNESS, 0.35)
			for pier_side in [-1.0, 1.0]:
				var pier := MeshInstance3D.new()
				pier.name = "BridgePier_%02d_%s" % [index, "L" if pier_side < 0.0 else "R"]
				var pier_mesh := BoxMesh.new()
				pier_mesh.size = Vector3(0.42, support_height, 0.42)
				pier.mesh = pier_mesh
				var pier_tangent := finish - start
				pier_tangent.y = 0.0
				var pier_side_vector := Vector3.UP.cross(pier_tangent.normalized()).normalized()
				pier.position = support_point + pier_side_vector * pier_side * 1.0
				pier.position.y = support_height * 0.5 + 0.04
				pier.material_override = concrete
				pier.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
				pier.gi_mode = GeometryInstance3D.GI_MODE_DISABLED
				parent.add_child(pier)
			next_support_at += SUPPORT_SPACING

	_build_ramp_lane_markings(parent, points)


static func _build_ramp_lane_markings(parent: Node3D, points: PackedVector3Array) -> void:
	# The ramps are two-lane one-way roads: a broken centre divider and
	# continuous white edge lines make their usable width legible.
	var dash := BoxMesh.new()
	var surface := SurfaceTool.new()
	surface.begin(Mesh.PRIMITIVE_TRIANGLES)
	for index in range(0, points.size() - 1, 2):
		var start := points[index]
		var finish := points[index + 1]
		var tangent := finish - start
		tangent.y = 0.0
		if tangent.length_squared() < 0.0001:
			continue
		tangent = tangent.normalized()
		var side := Vector3.UP.cross(tangent).normalized()
		var up := tangent.cross(side).normalized()
		var midpoint := (start + finish) * 0.5 + up * 0.055
		dash.size = Vector3(0.12, 0.018, start.distance_to(finish) * 0.72)
		surface.append_from(dash, 0, Transform3D(Basis(side, up, tangent), midpoint))
	var divider := MeshInstance3D.new()
	divider.name = "RampLaneDividerDashes"
	divider.mesh = surface.commit()
	divider.material_override = RoadMaterialsScript.make_marking()
	divider.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	parent.add_child(divider)

	var edge_material := RoadMaterialsScript.make_marking()
	for edge_side in [-1.0, 1.0]:
		var edge_points := PackedVector3Array()
		for index in range(points.size()):
			var previous := points[maxi(index - 1, 0)]
			var following := points[mini(index + 1, points.size() - 1)]
			var tangent := following - previous
			tangent.y = 0.0
			if tangent.length_squared() < 0.0001:
				tangent = Vector3.FORWARD
			var side := Vector3.UP.cross(tangent.normalized()).normalized()
			edge_points.append(points[index] + side * edge_side * (RAMP_START_WIDTH * 0.5 - 0.22))
		var edge_line := RoadGeometryScript.create_road_instance(
			"RampOuterEdgeLine_%s" % ("L" if edge_side < 0.0 else "R"),
			edge_points,
			RoadGeometryScript.constant_widths(edge_points, 0.12),
			edge_material,
			8.0
		)
		if edge_line != null:
			edge_line.position.y += 0.07
			parent.add_child(edge_line)


static func build(
	parent: Node3D,
	asphalt: Material,
	highway_center_x: float,
	gateway_approach: Vector3
) -> PackedVector3Array:
	var points := get_centerline(highway_center_x, GatewayConnectorScript.get_exit_approach())
	var ramp := Node3D.new()
	ramp.name = "GatewayRampSurface"
	parent.add_child(ramp)
	_build_box_road(ramp, points, asphalt, false)
	return points


static func build_entry(
	parent: Node3D,
	asphalt: Material,
	highway_center_x: float,
	gateway_approach: Vector3
) -> PackedVector3Array:
	var points := get_entry_centerline(highway_center_x, GatewayConnectorScript.get_entry_approach())
	var ramp := Node3D.new()
	ramp.name = "CityToHighwayEntryRampSurface"
	parent.add_child(ramp)
	_build_box_road(ramp, points, asphalt, true)
	return points
