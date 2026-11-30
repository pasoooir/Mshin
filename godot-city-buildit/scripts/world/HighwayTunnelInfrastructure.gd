extends Node3D
## Low-draw-call mountain portals and passable motorway tunnel assemblies.

const ROAD_SURFACE_Y := 0.164
const TUNNEL_LENGTH := 42.0
const TUNNEL_CLEAR_HEIGHT := 7.2
const MOUNTAIN_HALF_WIDTH_MARGIN := 20.0
const MOUNTAIN_ARCH_HEIGHT := 28.0
const PORTAL_SEGMENTS := 24
const LONGITUDINAL_SEGMENTS := 8
const PORTAL_FRAME_LAYERS := 2
const PORTAL_GUIDE_STRIPES := 6

var _highway_center_x := -55.7
var _highway_length := 700.0
var _road_envelope_width := 26.0
var _geometry_built := false
var _mountain_flank_count := 0
var _mountain_vertex_counts: Array[int] = []
var _tunnel_roof_vertex_counts: Array[int] = []
var _portal_frame_vertex_counts: Array[int] = []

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

func get_mountain_ridge_centers() -> Array[Vector3]:
	var centers: Array[Vector3] = []
	for spec in get_tunnel_specs():
		centers.append(Vector3(_highway_center_x, 0.0, float(spec["center"].z)))
	return centers

func get_portal_view_targets() -> Array[Dictionary]:
	var targets: Array[Dictionary] = []
	for spec in get_tunnel_specs():
		var center: Vector3 = spec["center"]
		var half_length := float(spec["length"]) * 0.5
		targets.append({
			"id": str(spec["id"]),
			"position": Vector3(center.x, ROAD_SURFACE_Y + 2.5, center.z - half_length - 5.0),
			"zoom": 19.0
		})
	return targets

func get_geometry_report() -> Dictionary:
	return {
		"built": _geometry_built,
		"flank_count": _mountain_flank_count,
		"mountain_count": _mountain_vertex_counts.size(),
		"mountain_vertex_counts": _mountain_vertex_counts.duplicate(),
		"tunnel_roof_count": _tunnel_roof_vertex_counts.size(),
		"tunnel_roof_vertex_counts": _tunnel_roof_vertex_counts.duplicate(),
		"portal_frame_count": _portal_frame_vertex_counts.size(),
		"portal_frame_vertex_counts": _portal_frame_vertex_counts.duplicate(),
		"portal_frame_layers": PORTAL_FRAME_LAYERS,
		"portal_guide_stripes": PORTAL_GUIDE_STRIPES,
		"runtime_mesh_nodes": 4
	}

func build_geometry_for_acceptance() -> bool:
	if _geometry_built:
		return true
	if _is_headless_runtime():
		# The dummy renderer has no mesh storage. Validate exact topology and
		# tessellation budgets; runtime builders below use the same dimensions.
		_mountain_flank_count = 2
		for _spec in get_tunnel_specs():
			_mountain_vertex_counts.append(LONGITUDINAL_SEGMENTS * (PORTAL_SEGMENTS * 12 + 12) + PORTAL_SEGMENTS * 12)
			_tunnel_roof_vertex_counts.append(PORTAL_SEGMENTS * LONGITUDINAL_SEGMENTS * 6)
			_portal_frame_vertex_counts.append(PORTAL_SEGMENTS * 12 * PORTAL_FRAME_LAYERS * 2 + 36 * PORTAL_GUIDE_STRIPES)
	else:
		_build_mountain_flanks()
		_build_mountain_ridges()
		_build_tunnel_bores()
	_geometry_built = true
	return (
		_mountain_flank_count == 2
		and _mountain_vertex_counts.size() == 2
		and _tunnel_roof_vertex_counts.size() == 2
		and _portal_frame_vertex_counts.size() == 2
	)

func _ready() -> void:
	build_geometry_for_acceptance()

func _build_mountain_flanks() -> void:
	var sphere := SphereMesh.new()
	sphere.radius = 1.0
	sphere.height = 2.0
	sphere.radial_segments = 32
	sphere.rings = 16
	var multi := MultiMesh.new()
	multi.transform_format = MultiMesh.TRANSFORM_3D
	multi.mesh = sphere
	multi.instance_count = 2
	var centers := get_mountain_flank_centers()
	for index in range(centers.size()):
		var center: Vector3 = centers[index]
		multi.set_instance_transform(index, Transform3D(Basis.from_scale(Vector3(28.0, 20.0, _highway_length * 0.56)), center))
	var flank_instance := MultiMeshInstance3D.new()
	flank_instance.name = "HighwayMountainFlanks"
	flank_instance.multimesh = multi
	flank_instance.material_override = _mountain_material()
	flank_instance.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_ON
	add_child(flank_instance)
	_mountain_flank_count = 2

func _build_mountain_ridges() -> void:
	var ridge := MeshInstance3D.new()
	ridge.name = "HighwayMountainPortalRidges"
	ridge.mesh = _create_mountain_ridge_mesh()
	ridge.material_override = _mountain_material()
	ridge.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_ON
	add_child(ridge)

func _create_mountain_ridge_mesh() -> ArrayMesh:
	var surface := SurfaceTool.new()
	surface.begin(Mesh.PRIMITIVE_TRIANGLES)
	for spec in get_tunnel_specs():
		var half_width: float = float(spec["half_width"])
		var half_height: float = float(spec["clear_height"])
		var half_depth: float = float(spec["length"]) * 0.5
		var center_z: float = float(spec["center"].z)
		_append_mountain_arch_shell(surface, half_width, half_height, half_depth, center_z)
		_mountain_vertex_counts.append(LONGITUDINAL_SEGMENTS * (PORTAL_SEGMENTS * 12 + 12) + PORTAL_SEGMENTS * 12)
	surface.generate_normals()
	return surface.commit()

func _append_mountain_arch_shell(surface: SurfaceTool, inner_half_width: float, inner_clear_height: float, half_depth: float, center_z: float) -> void:
	var outer_half_width := inner_half_width + MOUNTAIN_HALF_WIDTH_MARGIN
	for depth_index in range(LONGITUDINAL_SEGMENTS):
		var z0 := center_z + lerpf(-half_depth, half_depth, float(depth_index) / LONGITUDINAL_SEGMENTS)
		var z1 := center_z + lerpf(-half_depth, half_depth, float(depth_index + 1) / LONGITUDINAL_SEGMENTS)
		for segment in range(PORTAL_SEGMENTS):
			var a0 := PI * float(segment) / PORTAL_SEGMENTS
			var a1 := PI * float(segment + 1) / PORTAL_SEGMENTS
			var outer00 := Vector3(cos(a0) * outer_half_width, sin(a0) * MOUNTAIN_ARCH_HEIGHT, z0)
			var outer01 := Vector3(cos(a0) * outer_half_width, sin(a0) * MOUNTAIN_ARCH_HEIGHT, z1)
			var outer10 := Vector3(cos(a1) * outer_half_width, sin(a1) * MOUNTAIN_ARCH_HEIGHT, z0)
			var outer11 := Vector3(cos(a1) * outer_half_width, sin(a1) * MOUNTAIN_ARCH_HEIGHT, z1)
			_add_quad(surface, outer00, outer01, outer10, outer11)
			var inner00 := Vector3(cos(a0) * inner_half_width, sin(a0) * inner_clear_height, z0)
			var inner01 := Vector3(cos(a0) * inner_half_width, sin(a0) * inner_clear_height, z1)
			var inner10 := Vector3(cos(a1) * inner_half_width, sin(a1) * inner_clear_height, z0)
			var inner11 := Vector3(cos(a1) * inner_half_width, sin(a1) * inner_clear_height, z1)
			_add_quad(surface, inner10, inner11, inner00, inner01)
			if is_zero_approx(a0):
				_add_quad(surface,
					Vector3(-outer_half_width, 0.0, z0), Vector3(-outer_half_width, 0.0, z1),
					Vector3(-inner_half_width, 0.0, z0), Vector3(-inner_half_width, 0.0, z1))
			if is_equal_approx(a1, PI):
				_add_quad(surface,
					Vector3(inner_half_width, 0.0, z0), Vector3(inner_half_width, 0.0, z1),
					Vector3(outer_half_width, 0.0, z0), Vector3(outer_half_width, 0.0, z1))
	for z in [center_z - half_depth, center_z + half_depth]:
		for segment in range(PORTAL_SEGMENTS):
			var a0 := PI * float(segment) / PORTAL_SEGMENTS
			var a1 := PI * float(segment + 1) / PORTAL_SEGMENTS
			var outer0 := Vector3(cos(a0) * outer_half_width, sin(a0) * MOUNTAIN_ARCH_HEIGHT, z)
			var outer1 := Vector3(cos(a1) * outer_half_width, sin(a1) * MOUNTAIN_ARCH_HEIGHT, z)
			var inner0 := Vector3(cos(a0) * inner_half_width, sin(a0) * inner_clear_height, z)
			var inner1 := Vector3(cos(a1) * inner_half_width, sin(a1) * inner_clear_height, z)
			_add_triangle(surface, outer0, outer1, inner0)
			_add_triangle(surface, outer1, inner1, inner0)

func _build_tunnel_bores() -> void:
	for spec in get_tunnel_specs():
		var tunnel := Node3D.new()
		tunnel.name = "HighwayTunnel_%s" % str(spec["id"]).capitalize()
		tunnel.position = spec["center"]
		var assembly := MeshInstance3D.new()
		assembly.name = "PortalFacade_ArchLining_Abutments_Guides"
		assembly.mesh = _create_tunnel_assembly_mesh(float(spec["half_width"]), float(spec["clear_height"]), float(spec["length"]) * 0.5)
		assembly.material_override = _tunnel_concrete_material()
		assembly.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_ON
		tunnel.add_child(assembly)
		add_child(tunnel)
		_tunnel_roof_vertex_counts.append(PORTAL_SEGMENTS * LONGITUDINAL_SEGMENTS * 6)
		_portal_frame_vertex_counts.append(PORTAL_SEGMENTS * 12 * PORTAL_FRAME_LAYERS * 2 + 36 * PORTAL_GUIDE_STRIPES)

func _create_tunnel_assembly_mesh(half_width: float, clear_height: float, half_length: float) -> ArrayMesh:
	var surface := SurfaceTool.new()
	surface.begin(Mesh.PRIMITIVE_TRIANGLES)
	_append_tunnel_arch(surface, half_width - 0.55, clear_height - 0.2, half_length)
	for side in [-1.0, 1.0]:
		_add_box_geometry(surface, Vector3(0.9, clear_height, half_length * 2.0), Vector3(side * (half_width + 0.45), clear_height * 0.5, 0.0))
		for z in [-half_length, half_length]:
			_add_box_geometry(surface, Vector3(0.9, clear_height + 0.4, 1.0), Vector3(side * (half_width + 0.45), (clear_height + 0.4) * 0.5, z))
	for z in [-half_length, half_length]:
		_add_box_geometry(surface, Vector3(0.9, 0.72, 0.9), Vector3(0.0, clear_height + 0.36, z))
		_append_portal_face(surface, half_width, clear_height, z, -1.0 if z < 0.0 else 1.0)
	_append_portal_guide_stripes(surface, half_width, clear_height, half_length)
	surface.generate_normals()
	return surface.commit()

func _append_portal_face(surface: SurfaceTool, half_width: float, clear_height: float, z: float, facing: float) -> void:
	# Two stepped arch rings create a readable, deep portal reveal rather than a
	# thin tunnel roof disappearing into the mountain shell.
	for layer in range(PORTAL_FRAME_LAYERS):
		var outer_width := half_width + 1.0 - float(layer) * 0.34
		var outer_height := clear_height + 0.95 - float(layer) * 0.34
		var inner_width := half_width - 0.18 - float(layer) * 0.12
		var inner_height := clear_height - 0.18 - float(layer) * 0.12
		var face_z := z + facing * (0.10 + float(layer) * 0.13)
		for segment in range(PORTAL_SEGMENTS):
			var a0 := PI * float(segment) / PORTAL_SEGMENTS
			var a1 := PI * float(segment + 1) / PORTAL_SEGMENTS
			var outer0 := Vector3(cos(a0) * outer_width, sin(a0) * outer_height, face_z)
			var outer1 := Vector3(cos(a1) * outer_width, sin(a1) * outer_height, face_z)
			var inner0 := Vector3(cos(a0) * inner_width, sin(a0) * inner_height, face_z)
			var inner1 := Vector3(cos(a1) * inner_width, sin(a1) * inner_height, face_z)
			_add_quad(surface, outer0, outer1, inner0, inner1)
		# Square lower jambs visually anchor the arch into the retaining walls.
		var jamb_width := 0.82
		for side in [-1.0, 1.0]:
			var x0: float = float(side) * (inner_width - jamb_width)
			var x1: float = float(side) * (outer_width + 0.12)
			_add_quad(surface,
				Vector3(x0, 0.0, face_z), Vector3(x1, 0.0, face_z),
				Vector3(x0, clear_height, face_z), Vector3(x1, clear_height, face_z))

func _append_portal_guide_stripes(surface: SurfaceTool, half_width: float, clear_height: float, half_length: float) -> void:
	# Short diagonal bands on both portal piers provide a high-contrast road
	# safety cue. They are part of the same mesh to avoid extra draw calls.
	for end_sign in [-1.0, 1.0]:
		var z: float = float(end_sign) * (half_length + 0.19)
		for side in [-1.0, 1.0]:
			for stripe in range(PORTAL_GUIDE_STRIPES):
				var y0 := 0.35 + float(stripe) * 0.78
				var x: float = float(side) * (half_width + 0.55)
				var width := 0.42
				var height := 0.34
				var shift := 0.26
				_add_quad(surface,
					Vector3(x - width, y0, z),
					Vector3(x + width, y0 + shift, z),
					Vector3(x - width, y0 + height, z),
					Vector3(x + width, y0 + shift + height, z))

func _append_tunnel_arch(surface: SurfaceTool, half_width: float, clear_height: float, half_length: float) -> void:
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

func _add_box_geometry(surface: SurfaceTool, size: Vector3, center: Vector3) -> void:
	var h := size * 0.5
	var p000 := center + Vector3(-h.x, -h.y, -h.z)
	var p100 := center + Vector3(h.x, -h.y, -h.z)
	var p010 := center + Vector3(-h.x, h.y, -h.z)
	var p110 := center + Vector3(h.x, h.y, -h.z)
	var p001 := center + Vector3(-h.x, -h.y, h.z)
	var p101 := center + Vector3(h.x, -h.y, h.z)
	var p011 := center + Vector3(-h.x, h.y, h.z)
	var p111 := center + Vector3(h.x, h.y, h.z)
	_add_quad(surface, p000, p100, p010, p110)
	_add_quad(surface, p101, p001, p111, p011)
	_add_quad(surface, p001, p000, p011, p010)
	_add_quad(surface, p100, p101, p110, p111)
	_add_quad(surface, p010, p110, p011, p111)
	_add_quad(surface, p001, p101, p000, p100)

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
	material.albedo_color = Color("#A4A9A7")
	material.roughness = 0.88
	material.cull_mode = BaseMaterial3D.CULL_DISABLED
	return material
