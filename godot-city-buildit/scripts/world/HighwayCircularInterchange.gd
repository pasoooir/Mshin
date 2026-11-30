extends RefCounted
class_name HighwayCircularInterchange

## Trumpet-style T interchange for the existing six-lane motorway.
## The motorway remains the continuous through-road. The city approach passes
## below it; one major-left-turn loop replaces the former four-cloverleaf layout.

const HighwaySweptSurface = preload("res://scripts/world/HighwaySweptSurface.gd")

const RAMP_WIDTH := 12.0
const ROAD_WIDTH := 8.5
const CITY_ROAD_WIDTH := 1.32
const LOOP_RADIUS := 22.0
const LOOP_SAMPLES := 96
const APPROACH_SAMPLES := 32
const UNDERPASS_Y := -4.5
const HIGHWAY_WESTBOUND_X := -61.0
const HIGHWAY_EASTBOUND_X := -49.0
const HIGHWAY_HALF_LENGTH := 350.0
const GATEWAY := Vector3(-45.0, 0.16, -1.0)
const LOOP_CENTER := Vector3(-110.0, 0.16, 62.0)
const ROAD_MATERIAL_COLOR := Color("#555C59")

static func build(parent: Node3D, center_x: float, asphalt: Material) -> void:
	_build_underpass(parent, center_x, asphalt)
	_build_direct_ramps(parent, center_x, asphalt)
	_build_major_left_loop(parent, center_x, asphalt)
	_build_supports(parent, center_x)


static func get_ramp_path(ramp_id: String) -> PackedVector3Array:
	match ramp_id:
		"EastboundDirectExit":
			return _sample_beziers([
				[Vector3(HIGHWAY_EASTBOUND_X, 0.16, -220.0), Vector3(-49.0, 0.16, -150.0), Vector3(-34.0, 0.16, -82.0), Vector3(-18.0, 0.16, -35.0)],
				[Vector3(-18.0, 0.16, -35.0), Vector3(-7.0, 0.16, -8.0), Vector3(-18.0, 0.16, 2.0), GATEWAY]
			])
		"WestboundDirectExit":
			return _sample_beziers([
				[Vector3(HIGHWAY_WESTBOUND_X, 0.16, 220.0), Vector3(-76.0, 0.16, 150.0), Vector3(-94.0, 0.16, 105.0), Vector3(-104.0, 0.16, 76.0)],
				[Vector3(-104.0, 0.16, 76.0), Vector3(-111.0, 0.16, 45.0), Vector3(-135.0, 0.16, 22.0), Vector3(-167.0, 0.16, 0.0)]
			])
		"VillageToEastbound":
			return get_major_left_loop_path()
		_:
			return PackedVector3Array()


static func get_major_left_loop_path() -> PackedVector3Array:
	var points := PackedVector3Array()
	var entry := HighwaySweptSurface.sample_cubic_bezier(
		Vector3(-167.0, 0.16, 0.0),
		Vector3(-148.0, 0.16, 12.0),
		Vector3(-133.0, 0.16, 29.0),
		Vector3(-110.0, 0.16, 40.0),
		APPROACH_SAMPLES
	)
	for point in entry:
		points.append(point)
	var start_angle := -PI * 0.5
	var sweep := TAU * 0.75
	for index in range(1, LOOP_SAMPLES + 1):
		var t := float(index) / float(LOOP_SAMPLES)
		var angle := start_angle + sweep * t
		points.append(Vector3(
			LOOP_CENTER.x + cos(angle) * LOOP_RADIUS,
			0.16,
			LOOP_CENTER.z + sin(angle) * LOOP_RADIUS
		))
	var exit_path := HighwaySweptSurface.sample_cubic_bezier(
		Vector3(-132.0, 0.16, 62.0),
		Vector3(-118.0, 0.16, 92.0),
		Vector3(-66.0, 0.16, 175.0),
		Vector3(HIGHWAY_WESTBOUND_X, 0.16, HIGHWAY_HALF_LENGTH),
		APPROACH_SAMPLES
	)
	for index in range(1, exit_path.size()):
		points.append(exit_path[index])
	return points

static func _sample_beziers(segments: Array) -> PackedVector3Array:
	var points := PackedVector3Array()
	for segment_index in range(segments.size()):
		var segment: Array = segments[segment_index]
		var sampled := HighwaySweptSurface.sample_cubic_bezier(
			segment[0], segment[1], segment[2], segment[3], APPROACH_SAMPLES
		)
		for point_index in range(sampled.size()):
			if segment_index > 0 and point_index == 0:
				continue
			points.append(sampled[point_index])
	return points


static func _build_underpass(parent: Node3D, center_x: float, asphalt: Material) -> void:
	# The road crosses below the uninterrupted motorway with 4.5 m clear height.
	# Long approach slopes are deliberately separate from the level tunnel floor.
	# Keep the long city approach at the exact player-road width. Widen only
	# over the final 18 m into the interchange approach, avoiding a long wedge
	# of motorway-width asphalt across the starter-city terrain.
	# The seeded starter road grid spans tile centres x=-45 m through x=3 m.
	# Keep the permanent gateway road aligned with that grid, then widen only
	# after the last starter tile so no narrow strip runs across empty terrain.
	var gateway_link := PackedVector3Array([GATEWAY, Vector3(3.0, 0.16, -1.0)])
	_add_ribbon(parent, "TrumpetGatewayConnector", gateway_link, CITY_ROAD_WIDTH, asphalt)
	var gateway_flare := PackedVector3Array([Vector3(3.0, 0.16, -1.0), Vector3(21.0, 0.16, 0.0)])
	_add_tapered_ribbon(parent, "TrumpetGatewayFlare", gateway_flare, CITY_ROAD_WIDTH, ROAD_WIDTH, asphalt)
	var gateway_wide_link := PackedVector3Array([Vector3(21.0, 0.16, 0.0), Vector3(57.0, 0.16, 0.0)])
	_add_ribbon(parent, "TrumpetGatewayWideLink", gateway_wide_link, ROAD_WIDTH, asphalt)
	var approach_east := HighwaySweptSurface.sample_cubic_bezier(
		Vector3(57.0, 0.16, 0.0),
		Vector3(35.0, -1.39, 0.0),
		Vector3(14.0, -2.95, 0.0),
		Vector3(-7.0, UNDERPASS_Y, 0.0),
		APPROACH_SAMPLES
	)
	var tunnel := PackedVector3Array([
		Vector3(-7.0, UNDERPASS_Y, 0.0),
		Vector3(-103.0, UNDERPASS_Y, 0.0)
	])
	var approach_west := HighwaySweptSurface.sample_cubic_bezier(
		Vector3(-103.0, UNDERPASS_Y, 0.0),
		Vector3(-124.0, -2.95, 0.0),
		Vector3(-145.0, -1.39, 0.0),
		Vector3(-167.0, 0.16, 0.0),
		APPROACH_SAMPLES
	)
	var road_points := PackedVector3Array()
	for point in approach_east:
		road_points.append(point)
	for index in range(1, tunnel.size()):
		road_points.append(tunnel[index])
	for index in range(1, approach_west.size()):
		road_points.append(approach_west[index])
	_add_ribbon(parent, "TrumpetVillageUnderpassRoad", road_points, ROAD_WIDTH, asphalt)

	# Keep the underpass open-cut. A full-width surface-level concrete lid
	# covered the live motorway in WebGL and appeared as a detached white slab.
	# The retaining walls below define the trench without hiding either road.

	for side in [-1.0, 1.0]:
		var wall := MeshInstance3D.new()
		wall.name = "TrumpetUnderpassRetainingWall"
		var wall_mesh := BoxMesh.new()
		wall_mesh.size = Vector3(96.0, 4.5, 0.48)
		wall.mesh = wall_mesh
		wall.position = Vector3(-55.0, -2.25, side * (ROAD_WIDTH * 0.5 + 0.24))
		wall.material_override = _concrete_material()
		wall.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		parent.add_child(wall)


static func _build_direct_ramps(parent: Node3D, _center_x: float, asphalt: Material) -> void:
	for ramp_id in ["EastboundDirectExit", "WestboundDirectExit"]:
		var points := get_ramp_path(ramp_id)
		var node_name: String = "Trumpet_" + str(ramp_id)
		if ramp_id == "EastboundDirectExit":
			# Keep the motorway ramp at full width along its full length. Only
			# the final 18 m transitions to the player-road gateway width.
			var split := _split_terminal_taper(points, 18.0)
			var main_path: PackedVector3Array = split.get("main", PackedVector3Array())
			var taper_path: PackedVector3Array = split.get("taper", PackedVector3Array())
			_add_ribbon(parent, node_name, main_path, RAMP_WIDTH, asphalt)
			_add_ramp_edge(parent, main_path, RAMP_WIDTH + 0.24, node_name + "_Edge")
			_add_tapered_ribbon(parent, node_name + "_GatewayTaper", taper_path, RAMP_WIDTH, CITY_ROAD_WIDTH, asphalt)
			_add_ramp_edge(parent, taper_path, RAMP_WIDTH + 0.24, node_name + "_GatewayTaper_Edge", CITY_ROAD_WIDTH + 0.24)
		else:
			# The westbound ramp joins the full-width underpass portal; it must
			# never taper to the narrow player-road width at that portal.
			_add_ribbon(parent, node_name, points, RAMP_WIDTH, asphalt)
			_add_ramp_edge(parent, points, RAMP_WIDTH + 0.24, node_name + "_Edge")
		_add_ramp_lane_markings(parent, points, node_name + "_LaneMarkings")


static func _split_terminal_taper(points: PackedVector3Array, taper_length: float) -> Dictionary:
	if points.size() < 2:
		return {"main": PackedVector3Array(), "taper": PackedVector3Array()}
	var travelled_from_end := 0.0
	for index in range(points.size() - 1, 0, -1):
		var start := points[index - 1]
		var finish := points[index]
		var segment_length := start.distance_to(finish)
		if travelled_from_end + segment_length >= taper_length:
			var remaining := taper_length - travelled_from_end
			var fraction_from_finish := remaining / segment_length
			var split_point := finish.lerp(start, fraction_from_finish)
			var main_path := PackedVector3Array()
			for main_index in range(index):
				main_path.append(points[main_index])
			main_path.append(split_point)
			var taper_path := PackedVector3Array([split_point, finish])
			for taper_index in range(index + 1, points.size()):
				taper_path.append(points[taper_index])
			return {"main": main_path, "taper": taper_path}
		travelled_from_end += segment_length
	return {"main": PackedVector3Array(), "taper": points}


static func _build_major_left_loop(parent: Node3D, _center_x: float, asphalt: Material) -> void:
	var points := get_major_left_loop_path()
	_add_ribbon(parent, "TrumpetMajorLeftTurnLoop", points, RAMP_WIDTH, asphalt)
	_add_ramp_edge(parent, points, RAMP_WIDTH + 0.24, "TrumpetMajorLeftTurnLoop_Edge")
	_add_ramp_lane_markings(parent, points, "TrumpetMajorLeftTurnLoop_LaneMarkings")


static func _add_ramp_lane_markings(parent: Node3D, points: PackedVector3Array, node_name: String) -> void:
	# A broken centre line makes the swept asphalt read as a drivable ramp at
	# mobile zoom levels. One MultiMesh keeps the markings inexpensive.
	if points.size() < 2:
		return
	var dash_mesh := BoxMesh.new()
	dash_mesh.size = Vector3(0.14, 0.025, 3.0)
	var transforms: Array[Transform3D] = []
	var distance_since_dash := 0.0
	for index in range(1, points.size()):
		var start := points[index - 1]
		var finish := points[index]
		var segment := finish - start
		var segment_length := Vector2(segment.x, segment.z).length()
		if segment_length < 0.05:
			continue
		distance_since_dash += segment_length
		if distance_since_dash >= 12.0:
			var midpoint := (start + finish) * 0.5
			var yaw := atan2(segment.x, segment.z)
			transforms.append(Transform3D(Basis(Vector3.UP, yaw), Vector3(midpoint.x, midpoint.y + 0.045, midpoint.z)))
			distance_since_dash = 0.0
	var multimesh := MultiMesh.new()
	multimesh.transform_format = MultiMesh.TRANSFORM_3D
	multimesh.mesh = dash_mesh
	multimesh.instance_count = transforms.size()
	for index in range(transforms.size()):
		multimesh.set_instance_transform(index, transforms[index])
	var markings := MultiMeshInstance3D.new()
	markings.name = node_name
	markings.multimesh = multimesh
	var material := StandardMaterial3D.new()
	material.albedo_color = Color("#E9ECE8")
	material.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	markings.material_override = material
	markings.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	parent.add_child(markings)


static func _add_ribbon(parent: Node3D, node_name: String, points: PackedVector3Array, width: float, asphalt: Material) -> void:
	var instance := MeshInstance3D.new()
	instance.name = node_name
	instance.mesh = HighwaySweptSurface.build_ribbon_mesh(points, width, 0.0)
	instance.material_override = asphalt
	instance.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	parent.add_child(instance)


static func _add_tapered_ribbon(parent: Node3D, node_name: String, points: PackedVector3Array, start_width: float, end_width: float, asphalt: Material) -> void:
	var instance := MeshInstance3D.new()
	instance.name = node_name
	instance.mesh = HighwaySweptSurface.build_ribbon_mesh(points, start_width, 0.0, 8.0, end_width)
	instance.material_override = asphalt
	instance.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	parent.add_child(instance)


static func _add_ramp_edge(parent: Node3D, points: PackedVector3Array, width: float, node_name: String, end_width: float = -1.0) -> void:
	var edge := MeshInstance3D.new()
	edge.name = node_name
	edge.mesh = HighwaySweptSurface.build_ribbon_mesh(points, width, -0.035, 8.0, end_width)
	edge.material_override = _concrete_material()
	edge.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	parent.add_child(edge)


static func _build_supports(parent: Node3D, center_x: float) -> void:
	var support_mesh := CylinderMesh.new()
	support_mesh.top_radius = 0.38
	support_mesh.bottom_radius = 0.58
	support_mesh.height = 4.8
	for x_offset in [-44.0, 44.0]:
		var pier := MeshInstance3D.new()
		pier.name = "TrumpetUnderpassPortalPier"
		pier.mesh = support_mesh
		pier.position = Vector3(center_x + x_offset, -2.1, 0.0)
		pier.material_override = _concrete_material()
		pier.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		parent.add_child(pier)


static func _concrete_material() -> StandardMaterial3D:
	var material := StandardMaterial3D.new()
	material.albedo_color = Color("#AEB5B5")
	material.roughness = 0.92
	return material
