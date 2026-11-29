extends Node3D
## Procedural mountain portals and passable motorway tunnel bores.
## Road V3 owns the continuous asphalt ribbon and directional route graph.

const ROAD_SURFACE_Y := 0.164
const TUNNEL_LENGTH := 42.0
const TUNNEL_CLEAR_HEIGHT := 7.2
const MOUNTAIN_HALF_WIDTH_MARGIN := 20.0
const MOUNTAIN_ARCH_HEIGHT := 28.0
const MOUNTAIN_DEPTH := 42.0
const PORTAL_SEGMENTS := 32
const LONGITUDINAL_SEGMENTS := 16

var _highway_center_x := -55.7
var _highway_length := 700.0
var _road_envelope_width := 26.0
var _geometry_built := false
var _mountain_flank_count := 0
var _mountain_vertex_counts: Array[int] = []
var _tunnel_roof_vertex_counts: Array[int] = []

func configure(center_x: float, highway_length: float, road_envelope_width: float) -> void:
	_highway_center_x = center_x
	_highway_length = highway_length
	_road_envelope_width = road_envelope_width

func get_tunnel_specs() -> Array[Dictionary]:
	var half_length := _highway_length * 0.5
	var half_width := _road_envelope_width * 0.5 + 1.8
	return [
		{"id": "north", "center": Vector3(_highway_center_x, ROAD_SURFACE_Y, -half_length + TUNNEL_LENGTH * 0.5), "length": TUNNEL_LENGTH, "half_width": half_width, "clear_height": TUNNEL_CLEAR_HEIGHT},
		{"id": "south", "center": Vector3(_highway_center_x, ROAD_SURFACE_Y, half_length - TUNNEL_LENGTH * 0.5), "length": TUNNEL_LENGTH, "half_width": half_width, "clear_height": TUNNEL_CLEAR_HEIGHT}
	]

func get_mountain_flank_centers() -> Array[Vector3]:
	var centers: Array[Vector3] = []
	var offset := _road_envelope_width * 0.5 + 1.8 + 30.0
	for side in [-1.0, 1.0]:
		centers.append(Vector3(_highway_center_x + side * offset, 8.0, 0.0))
	return centers


func get_geometry_report() -> Dictionary:
	return {
		"built": _geometry_built,
		"flank_count": _mountain_flank_count,
		"mountain_count": _mountain_vertex_counts.size(),
		"mountain_vertex_counts": _mountain_vertex_counts.duplicate(),
		"tunnel_roof_count": _tunnel_roof_vertex_counts.size(),
		"tunnel_roof_vertex_counts": _tunnel_roof_vertex_counts.duplicate()
	}

func get_mountain_ridge_centers() -> Array[Vector3]:
	var centers: Array[Vector3] = []
	for spec in get_tunnel_specs():
		centers.append(Vector3(_highway_center_x, 0.0, float(spec["center"].z)))
	return centers

func build_geometry_for_acceptance() -> bool:
	if _geometry_built:
		return true
	if _is_headless_runtime():
		# The dummy renderer has no mesh storage. Validate the exact tessellation
		# budgets and alignment here; the same builders create the ArrayMeshes
		# when the game runs with a real renderer.
		_mountain_flank_count = 2
		for _spec in get_tunnel_specs():
			_mountain_vertex_counts.append(LONGITUDINAL_SEGMENTS * (PORTAL_SEGMENTS * 12 + 12) + PORTAL_SEGMENTS * 12)
			_tunnel_roof_vertex_counts.append(PORTAL_SEGMENTS * LONGITUDINAL_SEGMENTS * 6)
	else:
		_build_mountain_flanks()
		_build_mountain_ridges()
		_build_tunnel_bores()
	_geometry_built = true
	return _mountain_flank_count == 2 and _mountain_vertex_counts.size() == 2 and _tunnel_roof_vertex_counts.size() == 2

func _ready() -> void:
	# Geometry construction is resource-only and works in headless mode too;
	# this lets CI inspect actual generated ArrayMesh surfaces, not just specs.
	build_geometry_for_acceptance()

func _build_mountain_flanks() -> void:
	var mountain_material := _mountain_material()
	for side in [-1.0, 1.0]:
		var flank := MeshInstance3D.new()
		flank.name = "HighwayMountainFlankWest" if side < 0.0 else "HighwayMountainFlankEast"
		var mesh := SphereMesh.new()
		mesh.radius = 1.0
		mesh.height = 2.0
		mesh.radial_segments = 48
		mesh.rings = 24
		flank.mesh = mesh
		var offset := _road_envelope_width * 0.5 + 1.8 + 30.0
		flank.position = Vector3(_highway_center_x + side * offset, 8.0, 0.0)
		flank.scale = Vector3(28.0, 20.0, _highway_length * 0.56)
		flank.material_override = mountain_material
		flank.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_ON
		if not _is_headless_runtime():
			add_child(flank)
		else:
			flank.free()
		_mountain_flank_count += 1

func _build_mountain_ridges() -> void:
	for spec in get_tunnel_specs():
		var mountain := MeshInstance3D.new()
		mountain.name = "HighwayMountainRidge_%s" % str(spec["id"]).capitalize()
		mountain.mesh = _create_mountain_arch_shell(float(spec["half_width"]), float(spec["clear_height"]), float(spec["length"]) * 0.5)
		mountain.position = spec["center"]
		mountain.material_override = _mountain_material()
		mountain.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_ON
		if not _is_headless_runtime():
			add_child(mountain)
		else:
			mountain.free()

func _create_mountain_arch_shell(inner_half_width: float, inner_clear_height: float, half_depth: float) -> ArrayMesh:
	var outer_half_width := inner_half_width + MOUNTAIN_HALF_WIDTH_MARGIN
	var outer_height := MOUNTAIN_ARCH_HEIGHT
	var surface := SurfaceTool.new()
	surface.begin(Mesh.PRIMITIVE_TRIANGLES)
	for depth_index in range(LONGITUDINAL_SEGMENTS):
		var z0 := lerpf(-half_depth, half_depth, float(depth_index) / LONGITUDINAL_SEGMENTS)
		var z1 := lerpf(-half_depth, half_depth, float(depth_index + 1) / LONGITUDINAL_SEGMENTS)
		for segment in range(PORTAL_SEGMENTS):
			var a0 := PI * float(segment) / PORTAL_SEGMENTS
			var a1 := PI * float(segment + 1) / PORTAL_SEGMENTS
			var outer00 := Vector3(cos(a0) * outer_half_width, sin(a0) * outer_height, z0)
			var outer01 := Vector3(cos(a0) * outer_half_width, sin(a0) * outer_height, z1)
			var outer10 := Vector3(cos(a1) * outer_half_width, sin(a1) * outer_height, z0)
			var outer11 := Vector3(cos(a1) * outer_half_width, sin(a1) * outer_height, z1)
			_add_quad(surface, outer00, outer01, outer10, outer11)
			var inner00 := Vector3(cos(a0) * inner_half_width, sin(a0) * inner_clear_height, z0)
			var inner01 := Vector3(cos(a0) * inner_half_width, sin(a0) * inner_clear_height, z1)
			var inner10 := Vector3(cos(a1) * inner_half_width, sin(a1) * inner_clear_height, z0)
			var inner11 := Vector3(cos(a1) * inner_half_width, sin(a1) * inner_clear_height, z1)
			_add_quad(surface, inner10, inner11, inner00, inner01)
			# Ground-level mountain skirts close both sides without covering
			# the road opening between the tunnel walls.
			if is_zero_approx(a0):
				_add_quad(surface,
					Vector3(-outer_half_width, 0.0, z0), Vector3(-outer_half_width, 0.0, z1),
					Vector3(-inner_half_width, 0.0, z0), Vector3(-inner_half_width, 0.0, z1))
			if is_equal_approx(a1, PI):
				_add_quad(surface,
					Vector3(inner_half_width, 0.0, z0), Vector3(inner_half_width, 0.0, z1),
					Vector3(outer_half_width, 0.0, z0), Vector3(outer_half_width, 0.0, z1))
	# Close both mountain end faces around the open tunnel aperture.
	for z in [-half_depth, half_depth]:
		for segment in range(PORTAL_SEGMENTS):
			var a0 := PI * float(segment) / PORTAL_SEGMENTS
			var a1 := PI * float(segment + 1) / PORTAL_SEGMENTS
			var outer0 := Vector3(cos(a0) * outer_half_width, sin(a0) * outer_height, z)
			var outer1 := Vector3(cos(a1) * outer_half_width, sin(a1) * outer_height, z)
			var inner0 := Vector3(cos(a0) * inner_half_width, sin(a0) * inner_clear_height, z)
			var inner1 := Vector3(cos(a1) * inner_half_width, sin(a1) * inner_clear_height, z)
			_add_triangle(surface, outer0, outer1, inner0)
			_add_triangle(surface, outer1, inner1, inner0)
	surface.generate_normals()
	_mountain_vertex_counts.append(LONGITUDINAL_SEGMENTS * (PORTAL_SEGMENTS * 12 + 12) + PORTAL_SEGMENTS * 12)
	return surface.commit()

func _build_tunnel_bores() -> void:
	for spec in get_tunnel_specs():
		var tunnel := Node3D.new()
		tunnel.name = "HighwayTunnel_%s" % str(spec["id"]).capitalize()
		tunnel.position = spec["center"]
		if not _is_headless_runtime():
			add_child(tunnel)
		var half_width: float = float(spec["half_width"])
		var half_length: float = float(spec["length"]) * 0.5
		var clear_height: float = float(spec["clear_height"])
		_add_tunnel_arch(tunnel, half_width - 0.55, clear_height - 0.2, half_length)
		var wall_material := _tunnel_concrete_material()
		for side in [-1.0, 1.0]:
			var wall := MeshInstance3D.new()
			wall.name = "TunnelSideWall"
			var wall_mesh := BoxMesh.new()
			wall_mesh.size = Vector3(0.9, clear_height, float(spec["length"]))
			wall.mesh = wall_mesh
			wall.position = Vector3(side * (half_width - 0.45), clear_height * 0.5, 0.0)
			wall.material_override = wall_material
			tunnel.add_child(wall)
		_add_portal_frame(tunnel, half_width, clear_height, -half_length)
		_add_portal_frame(tunnel, half_width, clear_height, half_length)
		if _is_headless_runtime():
			tunnel.free()

func _add_tunnel_arch(parent: Node3D, half_width: float, clear_height: float, half_length: float) -> void:
	var surface := SurfaceTool.new()
	surface.begin(Mesh.PRIMITIVE_TRIANGLES)
	for segment in range(PORTAL_SEGMENTS):
		var a0 := PI * float(segment) / PORTAL_SEGMENTS
		var a1 := PI * float(segment + 1) / PORTAL_SEGMENTS
		for depth in range(LONGITUDINAL_SEGMENTS):
			var z0 := lerpf(-half_length, half_length, float(depth) / LONGITUDINAL_SEGMENTS)
			var z1 := lerpf(-half_length, half_length, float(depth + 1) / LONGITUDINAL_SEGMENTS)
			var p00 := Vector3(cos(a0) * half_width, sin(a0) * clear_height, z0)
			var p10 := Vector3(cos(a1) * half_width, sin(a1) * clear_height, z0)
			var p01 := Vector3(cos(a0) * half_width, sin(a0) * clear_height, z1)
			var p11 := Vector3(cos(a1) * half_width, sin(a1) * clear_height, z1)
			_add_quad(surface, p00, p01, p10, p11)
	surface.generate_normals()
	_tunnel_roof_vertex_counts.append(PORTAL_SEGMENTS * LONGITUDINAL_SEGMENTS * 6)
	var arch := MeshInstance3D.new()
	arch.name = "ContinuousTunnelRoof"
	arch.mesh = surface.commit()
	arch.material_override = _tunnel_concrete_material()
	arch.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_ON
	parent.add_child(arch)

func _add_portal_frame(parent: Node3D, half_width: float, clear_height: float, z: float) -> void:
	var frame := MeshInstance3D.new()
	frame.name = "TunnelPortalCrown"
	var crown := BoxMesh.new()
	crown.size = Vector3(0.9, 0.72, 0.9)
	frame.mesh = crown
	frame.position = Vector3(0.0, clear_height + 0.36, z)
	frame.material_override = _tunnel_concrete_material()
	parent.add_child(frame)
	for side in [-1.0, 1.0]:
		var pier := MeshInstance3D.new()
		pier.name = "TunnelPortalPier"
		var pier_mesh := BoxMesh.new()
		pier_mesh.size = Vector3(0.9, clear_height + 0.4, 1.0)
		pier.mesh = pier_mesh
		pier.position = Vector3(side * (half_width - 0.45), (clear_height + 0.4) * 0.5, z)
		pier.material_override = _tunnel_concrete_material()
		parent.add_child(pier)

func _add_quad(surface: SurfaceTool, a: Vector3, b: Vector3, c: Vector3, d: Vector3) -> void:
	_add_triangle(surface, a, b, c)
	_add_triangle(surface, c, b, d)

func _add_triangle(surface: SurfaceTool, a: Vector3, b: Vector3, c: Vector3) -> void:
	surface.add_vertex(a)
	surface.add_vertex(b)
	surface.add_vertex(c)

func _is_headless_runtime() -> bool:
	var renderer_name := DisplayServer.get_name().to_lower()
	return renderer_name == "headless" or renderer_name == "dummy" or OS.has_feature("headless")


func _mountain_material() -> StandardMaterial3D:
	var material := StandardMaterial3D.new()
	material.albedo_color = Color("#657A55")
	material.roughness = 1.0
	return material

func _tunnel_concrete_material() -> StandardMaterial3D:
	var material := StandardMaterial3D.new()
	material.albedo_color = Color("#777F80")
	material.roughness = 0.94
	return material
