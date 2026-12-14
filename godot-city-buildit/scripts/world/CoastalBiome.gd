extends Node3D
## Compatibility-renderer coastal biome built entirely from Godot primitives.

const GRASS := Color("#4A7C59")
const GRASS_LIGHT := Color("#5B8C6A")
const GRASS_DARK := Color("#3E6B4A")
const MOUNTAIN_DARK := Color("#2F4A38")
const MOUNTAIN_MID := Color("#3A4F42")
const MOUNTAIN_BODY := Color("#4A5A55")
const MOUNTAIN_BODY_LIGHT := Color("#5C6B66")
const MOUNTAIN_PEAK := Color("#7A8A85")
const PALM_TRUNK := Color("#6B4E31")
const PALM_LEAF := Color("#2E5A3C")
const PALM_LEAF_HIGHLIGHT := Color("#3D6B4A")

const PALM_COUNT := 27
const PALM_COAST_OFFSET := 20.0
const PALM_CROWN_FRONDS := 11

var _world_presentation: Node3D


func build(world_presentation: Node3D) -> void:
	_world_presentation = world_presentation
	_configure_environment()
	_create_grass_base_plane()
	_create_palm_batches()
	_create_mountain_backdrop()


func _configure_environment() -> void:
	var world_environment := _world_presentation.get_node_or_null("WorldEnvironment") as WorldEnvironment
	if world_environment == null or world_environment.environment == null:
		return
	var environment := world_environment.environment
	environment.background_mode = Environment.BG_COLOR
	environment.background_color = Color("#B8C9C0")
	environment.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	environment.ambient_light_color = Color("#A8C5B0")
	environment.ambient_light_energy = 0.4
	environment.ambient_light_sky_contribution = 0.0

	# Godot 4.3 does not expose AgX. Use AgX only on engine versions that
	# publish its contrast property; otherwise retain the requested Filmic curve.
	if _has_property(environment, "tonemap_agx_contrast"):
		environment.tonemap_mode = 4
		environment.set("tonemap_agx_contrast", 1.05)
	else:
		environment.tonemap_mode = Environment.TONE_MAPPER_FILMIC
	environment.tonemap_exposure = 0.92
	environment.tonemap_white = 2.2

	environment.glow_enabled = true
	environment.glow_intensity = 0.28
	environment.glow_strength = 0.85
	environment.glow_bloom = 0.08
	environment.glow_hdr_threshold = 1.05
	environment.glow_blend_mode = Environment.GLOW_BLEND_MODE_ADDITIVE
	_set_if_supported(environment, "glow_hdr_scale", 1.6)
	_set_if_supported(environment, "glow_hdr_luminance_cap", 12.0)

	# Keep requested post-processing values configured for renderer portability.
	# Godot 4.3 GL Compatibility does not render glow, SSAO or SSIL; additive
	# glow blending and glow-strength controls are also ignored by this renderer.
	environment.ssao_enabled = true
	environment.ssao_radius = 1.2
	environment.ssao_intensity = 1.5
	environment.ssil_enabled = true
	environment.ssil_intensity = 0.8
	environment.adjustment_enabled = true
	environment.adjustment_saturation = 1.05
	environment.adjustment_contrast = 1.08
	environment.fog_light_color = Color("#B8C9C0")
	var key_light := _world_presentation.get_parent().get_node_or_null("DirectionalLight3D") as DirectionalLight3D
	if key_light != null:
		key_light.rotation_degrees = Vector3(-45.0, -30.0, 0.0)
		key_light.light_color = Color("#FFF4E0")
		key_light.light_energy = 1.1
		key_light.shadow_enabled = true
		key_light.shadow_blur = 1.5


func _has_property(target: Object, property_name: String) -> bool:
	for property_info in target.get_property_list():
		if str(property_info.name) == property_name:
			return true
	return false


func _set_if_supported(target: Object, property_name: String, value: Variant) -> void:
	if _has_property(target, property_name):
		target.set(property_name, value)


func _create_grass_base_plane() -> void:
	var ground := MeshInstance3D.new()
	ground.name = "EmeraldGrassBasePlane"
	var plane := PlaneMesh.new()
	plane.size = Vector2(530.0, 640.0)
	plane.subdivide_width = 1
	plane.subdivide_depth = 1
	ground.mesh = plane
	ground.position = Vector3(-155.0, -0.055, 0.0)
	ground.material_override = _create_grass_material()
	ground.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(ground)


func _create_grass_material() -> StandardMaterial3D:
	# Keep the perimeter ground flat and untextured, matching the city terrain.
	# This avoids a second runtime-generated 512x512 noise texture during boot.
	var material := StandardMaterial3D.new()
	material.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	material.albedo_color = GRASS
	material.roughness = 1.0
	material.metallic = 0.0
	material.cull_mode = BaseMaterial3D.CULL_DISABLED
	return material


func _create_palm_batches() -> void:
	var coast_positions: Array[Vector3] = []
	for index in range(PALM_COUNT):
		var z := lerpf(-270.0, 270.0, float(index) / float(PALM_COUNT - 1))
		var coast_x := 110.0 + sin(z * 0.032) * 7.0 + sin(z * 0.071) * 3.2 + sin(z * 0.013) * 4.0
		var x := coast_x - PALM_COAST_OFFSET + sin(float(index) * 2.17) * 2.2
		if absf(z) < 38.0:
			continue
		if _world_presentation.has_method("_is_permanent_highway_footprint") and bool(_world_presentation.call("_is_permanent_highway_footprint", x, z)):
			continue
		coast_positions.append(Vector3(x, _terrain_height_at(x, z), z))
	# A few distant perimeter palms frame the land without occupying the build grid.
	for perimeter_position in [Vector2(-260.0, -190.0), Vector2(-275.0, 165.0), Vector2(-220.0, 245.0)]:
		coast_positions.append(Vector3(perimeter_position.x, _terrain_height_at(perimeter_position.x, perimeter_position.y), perimeter_position.y))
	if coast_positions.is_empty():
		return

	var trunk_mesh := CylinderMesh.new()
	trunk_mesh.top_radius = 0.20
	trunk_mesh.bottom_radius = 0.30
	trunk_mesh.height = 8.8
	trunk_mesh.radial_segments = 7
	var trunk_batch := MultiMeshInstance3D.new()
	trunk_batch.name = "CoconutPalmTrunkBatch"
	trunk_batch.multimesh = MultiMesh.new()
	trunk_batch.multimesh.transform_format = MultiMesh.TRANSFORM_3D
	trunk_batch.multimesh.use_colors = true
	trunk_batch.multimesh.mesh = trunk_mesh
	trunk_batch.multimesh.instance_count = coast_positions.size()
	var trunk_material := StandardMaterial3D.new()
	trunk_material.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	trunk_material.albedo_color = PALM_TRUNK
	trunk_material.vertex_color_use_as_albedo = true
	trunk_material.roughness = 0.96
	trunk_batch.material_override = trunk_material

	var leaf_mesh := _build_palm_frond_mesh()
	var leaf_batch := MultiMeshInstance3D.new()
	leaf_batch.name = "CoconutPalmCrownBatch"
	leaf_batch.multimesh = MultiMesh.new()
	leaf_batch.multimesh.transform_format = MultiMesh.TRANSFORM_3D
	leaf_batch.multimesh.use_colors = true
	leaf_batch.multimesh.mesh = leaf_mesh
	leaf_batch.multimesh.instance_count = coast_positions.size() * PALM_CROWN_FRONDS
	var leaf_material := StandardMaterial3D.new()
	leaf_material.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	leaf_material.vertex_color_use_as_albedo = true
	leaf_material.roughness = 0.94
	leaf_batch.material_override = leaf_material

	var leaf_index := 0
	for tree_index in range(coast_positions.size()):
		var position := coast_positions[tree_index]
		var scale := 1.45 + float((tree_index * 7) % 9) * 0.06
		var yaw := float((tree_index * 47) % 360) * PI / 180.0
		var trunk_basis := Basis(Vector3.UP, yaw).scaled(Vector3(scale, scale, scale))
		trunk_batch.multimesh.set_instance_transform(
			tree_index,
			Transform3D(trunk_basis, position + Vector3(0.0, 4.4 * scale, 0.0))
		)
		trunk_batch.multimesh.set_instance_color(tree_index, PALM_TRUNK.lerp(Color("#8B6B4A"), float(tree_index % 4) / 8.0))
		for frond in range(PALM_CROWN_FRONDS):
			var angle := yaw + TAU * float(frond) / float(PALM_CROWN_FRONDS)
			var leaf_scale := scale * (0.9 + float((tree_index + frond) % 3) * 0.08)
			var leaf_basis := Basis(Vector3.UP, angle).scaled(Vector3(leaf_scale, leaf_scale, leaf_scale))
			var leaf_origin := position + Vector3(0.0, 8.5 * scale, 0.0)
			leaf_batch.multimesh.set_instance_transform(leaf_index, Transform3D(leaf_basis, leaf_origin))
			leaf_batch.multimesh.set_instance_color(leaf_index, PALM_LEAF if frond % 2 == 0 else PALM_LEAF_HIGHLIGHT)
			leaf_index += 1

	trunk_batch.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	leaf_batch.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(trunk_batch)
	add_child(leaf_batch)

func _build_palm_frond_mesh() -> ArrayMesh:
	# Build a feathered coconut frond: a curved central rachis with paired,
	# individually tapered leaflets. This remains legible from mobile camera
	# angles instead of collapsing into thin straight bars.
	const SEGMENTS := 14
	const LENGTH := 5.8
	const RACHIS_HALF_WIDTH := 0.055
	const LEAFLET_PAIRS := 10
	var surface := SurfaceTool.new()
	surface.begin(Mesh.PRIMITIVE_TRIANGLES)
	for segment in range(SEGMENTS):
		var t0 := float(segment) / float(SEGMENTS)
		var t1 := float(segment + 1) / float(SEGMENTS)
		var z0 := t0 * LENGTH
		var z1 := t1 * LENGTH
		var y0 := -2.05 * pow(t0, 1.38)
		var y1 := -2.05 * pow(t1, 1.38)
		var half_width0 := RACHIS_HALF_WIDTH * (1.0 - t0 * 0.72)
		var half_width1 := RACHIS_HALF_WIDTH * (1.0 - t1 * 0.72)
		var rachis_color := PALM_LEAF_HIGHLIGHT
		_add_frond_triangle(surface, Vector3(-half_width0, y0 + 0.035, z0), Vector3(half_width0, y0 + 0.035, z0), Vector3(-half_width1, y1 + 0.035, z1), rachis_color)
		_add_frond_triangle(surface, Vector3(half_width0, y0 + 0.035, z0), Vector3(half_width1, y1 + 0.035, z1), Vector3(-half_width1, y1 + 0.035, z1), rachis_color)

	for pair_index in range(LEAFLET_PAIRS):
		var t := 0.12 + float(pair_index) / float(LEAFLET_PAIRS - 1) * 0.76
		var z := t * LENGTH
		var spine_y := -2.05 * pow(t, 1.38)
		var taper := pow(maxf(0.0, sin(PI * (0.12 + t * 0.76))), 0.72)
		var leaflet_length := 0.48 + taper * 1.05
		for side in [-1.0, 1.0]:
			var base := Vector3(0.0, spine_y + 0.02, z)
			var inner_edge := Vector3(side * leaflet_length * 0.58, spine_y - 0.03, z + 0.12)
			var outer_edge := Vector3(side * leaflet_length, spine_y - 0.38 - taper * 0.12, z + 0.34)
			var tip := Vector3(side * leaflet_length * 0.82, spine_y - 0.55 - taper * 0.18, z + 0.56)
			var leaflet_color := PALM_LEAF if (pair_index + int(side)) % 3 != 0 else PALM_LEAF_HIGHLIGHT
			_add_frond_triangle(surface, base, inner_edge, tip, leaflet_color)
			_add_frond_triangle(surface, base, tip, outer_edge, leaflet_color)
	surface.generate_normals()
	return surface.commit()


func _add_frond_triangle(surface: SurfaceTool, a: Vector3, b: Vector3, c: Vector3, color: Color) -> void:
	surface.set_color(color)
	surface.add_vertex(a)
	surface.set_color(color)
	surface.add_vertex(b)
	surface.set_color(color)
	surface.add_vertex(c)


func _terrain_height_at(x: float, z: float) -> float:
	if _world_presentation != null and _world_presentation.has_method("_terrain_height"):
		return float(_world_presentation.call("_terrain_height", x, z))
	return 0.0


func _create_mountain_backdrop() -> void:
	# Remove every previously generated ridge first. This makes rebuilds
	# deterministic and prevents the former interior/corner mountains surviving.
	for child in get_children():
		if str(child.name).begins_with("MountainRange") or str(child.name) == "PerimeterMountains":
			child.free()

	# The complete playable rectangle includes the offshore sea:
	# X = -420..1100, Z = -320..320. The coast at X ~= 110 is internal.
	const WORLD_WEST_X := -420.0
	const WORLD_EAST_X := 1100.0
	const WORLD_NORTH_Z := -320.0
	const WORLD_SOUTH_Z := 320.0
	const RIDGE_DEPTH := 130.0
	const RIDGE_HALF_DEPTH := RIDGE_DEPTH * 0.5
	const TUNNEL_RIDGE_DEPTH := 30.0
	const RIDGE_HEIGHT := 122.0
	const WORLD_CENTER_X := (WORLD_WEST_X + WORLD_EAST_X) * 0.5
	const WORLD_CENTER_Z := (WORLD_NORTH_Z + WORLD_SOUTH_Z) * 0.5

	# Each ridge's inner foot is exactly on one rectangle edge. Its full mesh
	# extends outward only; no ridge footprint occupies the playable rectangle.\n\t# Each wall extends a full ridge depth beyond both adjacent corners so the\n\t# four perimeter walls overlap in silhouette from diagonal camera views.
	var perimeter_walls: Array[Dictionary] = [
		{
			"name": "WestPerimeter",
			"position": Vector3(WORLD_WEST_X - RIDGE_HALF_DEPTH, 0.0, WORLD_CENTER_Z),
			"yaw": PI * 0.5,
			"width": WORLD_SOUTH_Z - WORLD_NORTH_Z + RIDGE_DEPTH * 2.0,
			"depth": RIDGE_DEPTH,
			"height": RIDGE_HEIGHT
		},
		{
			"name": "NorthPerimeter",
			"position": Vector3(WORLD_CENTER_X, 0.0, WORLD_NORTH_Z - TUNNEL_RIDGE_DEPTH * 0.5),
			"yaw": 0.0,
			"width": WORLD_EAST_X - WORLD_WEST_X + RIDGE_DEPTH * 2.0,
			"depth": TUNNEL_RIDGE_DEPTH,
			"height": RIDGE_HEIGHT
		},
		{
			"name": "SouthPerimeter",
			"position": Vector3(WORLD_CENTER_X, 0.0, WORLD_SOUTH_Z + TUNNEL_RIDGE_DEPTH * 0.5),
			"yaw": 0.0,
			"width": WORLD_EAST_X - WORLD_WEST_X + RIDGE_DEPTH * 2.0,
			"depth": TUNNEL_RIDGE_DEPTH,
			"height": RIDGE_HEIGHT
		},
		{
			"name": "EastPerimeter",
			"position": Vector3(WORLD_EAST_X + RIDGE_HALF_DEPTH, 0.0, WORLD_CENTER_Z),
			"yaw": PI * 0.5,
			"width": WORLD_SOUTH_Z - WORLD_NORTH_Z + RIDGE_DEPTH * 2.0,
			"depth": RIDGE_DEPTH,
			"height": RIDGE_HEIGHT
		}
]

	for wall in perimeter_walls:
		var ridge := MeshInstance3D.new()
		ridge.name = "MountainRange%sLayer1" % wall.name
		var wall_position: Vector3 = wall.position
		ridge.position = Vector3(
			wall_position.x,
			_terrain_height_at(wall_position.x, wall_position.z),
			wall_position.z
		)
		ridge.rotation.y = float(wall.yaw)
		var opens_highway_tunnel := str(wall.name) in ["NorthPerimeter", "SouthPerimeter"]
		var tunnel_center_local_x := -85.0 - WORLD_CENTER_X
		ridge.mesh = _build_ridge_mesh(
			float(wall.width), float(wall.depth), float(wall.height),
			int(wall.width) + int(wall.depth),
			tunnel_center_local_x if opens_highway_tunnel else 0.0,
			31.5 if opens_highway_tunnel else 0.0,
			30.0 if opens_highway_tunnel else 0.0,
			13.0 if opens_highway_tunnel else 0.0,
			str(wall.name) == "NorthPerimeter"
		)
		var material := StandardMaterial3D.new()
		material.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
		material.vertex_color_use_as_albedo = true
		material.roughness = 1.0
		material.cull_mode = BaseMaterial3D.CULL_DISABLED
		ridge.material_override = material
		ridge.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		add_child(ridge)


func _build_ridge_mesh(
	width: float, depth: float, height: float, seed_value: int,
	tunnel_center_x: float = 0.0, tunnel_half_width: float = 0.0,
	tunnel_depth: float = 0.0, tunnel_arch_height: float = 0.0,
	tunnel_enters_from_positive_z: bool = false
) -> ArrayMesh:
	const BASE_SEGMENTS := 80
	const ROWS := 24
	var x_samples := PackedFloat32Array()
	for segment in range(BASE_SEGMENTS + 1):
		x_samples.append((float(segment) / float(BASE_SEGMENTS) - 0.5) * width)
	if tunnel_half_width > 0.0:
		for sample in range(61):
			var ratio := float(sample) / 60.0
			x_samples.append(tunnel_center_x - tunnel_half_width + ratio * tunnel_half_width * 2.0)
	x_samples.sort()
	var vertices := PackedVector3Array()
	var colors := PackedColorArray()
	for row in range(ROWS + 1):
		var depth_ratio := float(row) / float(ROWS)
		var depth_shape := sin(depth_ratio * PI)
		for x in x_samples:
			var u := (x / width) + 0.5
			var peak_noise := sin(u * 17.0 + float(seed_value) * 0.11) * 0.19 + cos(u * 31.0 + float(seed_value) * 0.07) * 0.09
			var peak_envelope := 0.62 + 0.38 * pow(maxf(0.0, sin(u * PI)), 0.82)
			var secondary_peaks := 0.72 + 0.28 * absf(sin(u * PI * 3.2 + float(seed_value) * 0.17))
			var peak_shape := peak_envelope * secondary_peaks * (0.88 + peak_noise)
			var y := height * peak_shape * depth_shape
			vertices.append(Vector3(x, y, (depth_ratio - 0.5) * depth))
			colors.append(_mountain_color(clampf(y / maxf(height, 0.001), 0.0, 1.0)))
	var surface := SurfaceTool.new()
	surface.begin(Mesh.PRIMITIVE_TRIANGLES)
	for row in range(ROWS):
		var depth_ratio := (float(row) + 0.5) / float(ROWS)
		var distance_from_inner_face := (1.0 - depth_ratio) * depth if tunnel_enters_from_positive_z else depth_ratio * depth
		for segment in range(x_samples.size() - 1):
			var x0 := x_samples[segment]
			var x1 := x_samples[segment + 1]
			var center_x := (x0 + x1) * 0.5
			# Keep the mountain shell above the tunnel arch. The north/south
			# ridges are exactly the 30 m lined tunnel depth, so the arch-shaped
			# aperture opens at both the inner and outer ridge faces without
			# creating a full-height slot that exposes sky around the portal.
			var normalized_x := clampf(absf(center_x - tunnel_center_x) / maxf(tunnel_half_width, 0.001), 0.0, 1.0)
			var arch_ceiling := 0.7 + tunnel_arch_height * sqrt(maxf(0.0, 1.0 - normalized_x * normalized_x))
			var u := (center_x / width) + 0.5
			var peak_noise := sin(u * 17.0 + float(seed_value) * 0.11) * 0.19 + cos(u * 31.0 + float(seed_value) * 0.07) * 0.09
			var peak_envelope := 0.62 + 0.38 * pow(maxf(0.0, sin(u * PI)), 0.82)
			var secondary_peaks := 0.72 + 0.28 * absf(sin(u * PI * 3.2 + float(seed_value) * 0.17))
			var surface_height := height * peak_envelope * secondary_peaks * (0.88 + peak_noise) * sin(depth_ratio * PI)
			var tunnel_opening := (
				tunnel_half_width > 0.0
				and distance_from_inner_face <= tunnel_depth
				and absf(center_x - tunnel_center_x) < tunnel_half_width
				and surface_height <= arch_ceiling
			)
			if tunnel_opening:
				continue
			var a := row * x_samples.size() + segment
			var b := a + 1
			var c := a + x_samples.size()
			var d := c + 1
			for vertex_index in [a, c, b, b, c, d]:
				surface.set_color(colors[vertex_index])
				surface.add_vertex(vertices[vertex_index])
	surface.generate_normals()
	return surface.commit()

func _mountain_color(height_ratio: float) -> Color:
	if height_ratio < 0.22:
		return GRASS.lerp(MOUNTAIN_DARK, height_ratio / 0.22)
	if height_ratio < 0.42:
		return MOUNTAIN_DARK.lerp(MOUNTAIN_MID, (height_ratio - 0.22) / 0.20)
	if height_ratio < 0.72:
		return MOUNTAIN_MID.lerp(MOUNTAIN_BODY, (height_ratio - 0.42) / 0.30)
	if height_ratio < 0.91:
		return MOUNTAIN_BODY.lerp(MOUNTAIN_BODY_LIGHT, (height_ratio - 0.72) / 0.19)
	return MOUNTAIN_BODY_LIGHT.lerp(MOUNTAIN_PEAK, (height_ratio - 0.91) / 0.09)
