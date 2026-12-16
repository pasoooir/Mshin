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

# A broad, unobstructed ocean inlet aligned with the cargo-ship lane at
# world Z = -22 m. The two flanking ridge shoulders taper to the waterline
# over a long coastal transition instead of ending as vertical mountain walls.
const STRAIT_CENTER_LOCAL_X := 22.0
const STRAIT_HALF_WIDTH := 210.0
const STRAIT_FLOOR_HEIGHT := -0.35
const STRAIT_SHOULDER_WIDTH := 190.0
const STRAIT_SUBDIVISIONS := 160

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
	# CoastalBiome must never replace or disable the production day/night sky.
	if environment.sky == null:
		var fallback_sky := Sky.new()
		var fallback_material := ProceduralSkyMaterial.new()
		fallback_material.sky_top_color = Color("#287BB0")
		fallback_material.sky_horizon_color = Color("#91C6E5")
		fallback_material.ground_horizon_color = Color("#719AB5")
		fallback_material.ground_bottom_color = Color("#15283A")
		fallback_material.sky_cover = null
		fallback_sky.sky_material = fallback_material
		environment.sky = fallback_sky
	if not (environment.sky.sky_material is ProceduralSkyMaterial):
		var replacement_material := ProceduralSkyMaterial.new()
		replacement_material.sky_top_color = Color("#287BB0")
		replacement_material.sky_horizon_color = Color("#91C6E5")
		replacement_material.ground_horizon_color = Color("#719AB5")
		replacement_material.ground_bottom_color = Color("#15283A")
		replacement_material.sky_cover = null
		environment.sky.sky_material = replacement_material
	environment.background_mode = Environment.BG_SKY
	environment.ambient_light_source = Environment.AMBIENT_SOURCE_SKY
	environment.ambient_light_sky_contribution = 1.0
	environment.ambient_light_energy = 0.4
	# Preserve the production sky's generated cloud-cover texture.

	# Godot 4.3 does not expose AgX. Use AgX only on engine versions that
	# publish its contrast property; otherwise retain the requested Filmic curve.
	if _has_property(environment, "tonemap_agx_contrast"):
		environment.tonemap_mode = 4
		environment.set("tonemap_agx_contrast", 1.05)
	else:
		environment.tonemap_mode = Environment.TONE_MAPPER_FILMIC
	environment.tonemap_exposure = 0.92
	environment.tonemap_white = 2.2

	# Godot 4.3 Compatibility does not implement environment glow, SSAO or
	# SSIL. Do not enable unsupported flags: they only emit startup warnings
	# and have no visual effect. CelestialVisuals supplies its own lightweight
	# sun/moon halo meshes for this renderer.
	environment.adjustment_enabled = true
	environment.adjustment_saturation = 1.05
	environment.adjustment_contrast = 1.08
	environment.fog_light_color = (environment.sky.sky_material as ProceduralSkyMaterial).sky_horizon_color.darkened(0.10)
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
			"position": Vector3(WORLD_CENTER_X, 0.0, WORLD_NORTH_Z - RIDGE_HALF_DEPTH),
			"yaw": 0.0,
			"width": WORLD_EAST_X - WORLD_WEST_X + RIDGE_DEPTH * 2.0,
			"depth": RIDGE_DEPTH,
			"height": RIDGE_HEIGHT
		},
		{
			"name": "SouthPerimeter",
			"position": Vector3(WORLD_CENTER_X, 0.0, WORLD_SOUTH_Z + RIDGE_HALF_DEPTH),
			"yaw": 0.0,
			"width": WORLD_EAST_X - WORLD_WEST_X + RIDGE_DEPTH * 2.0,
			"depth": RIDGE_DEPTH,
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
		var wall_name := str(wall.name)
		var has_tunnel_aperture := wall_name in ["NorthPerimeter", "SouthPerimeter"]
		var has_strait_channel := wall_name == "EastPerimeter"
		var tunnel_center_local_x := -85.0 - WORLD_CENTER_X if has_tunnel_aperture else 0.0
		var tunnel_half_width := 18.5 if has_tunnel_aperture else 0.0
		var strait_center_local_x := STRAIT_CENTER_LOCAL_X if has_strait_channel else 0.0
		var strait_half_width := STRAIT_HALF_WIDTH if has_strait_channel else 0.0
		ridge.mesh = _build_ridge_mesh(
			float(wall.width),
			float(wall.depth),
			float(wall.height),
			int(wall.width) + int(wall.depth),
			tunnel_center_local_x,
			tunnel_half_width,
			3.12,
			13.0,
			strait_center_local_x,
			strait_half_width,
			STRAIT_FLOOR_HEIGHT,
			STRAIT_SHOULDER_WIDTH
		)
		var material := StandardMaterial3D.new()
		material.shading_mode = BaseMaterial3D.SHADING_MODE_PER_PIXEL
		material.vertex_color_use_as_albedo = true
		material.roughness = 1.0
		material.metallic = 0.0
		material.cull_mode = BaseMaterial3D.CULL_DISABLED
		ridge.material_override = material
		ridge.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		add_child(ridge)
		if has_tunnel_aperture:
			_create_tunnel_crown_backfill(ridge, wall, int(wall.width) + int(wall.depth), tunnel_center_local_x, 18.5, 3.12, 13.0)
		_create_mountain_slope_trees(ridge, wall, int(wall.width) + int(wall.depth))


func _create_tunnel_crown_backfill(
	ridge: Node3D,
	wall: Dictionary,
	seed_value: int,
	center_x: float,
	half_width: float,
	spring_height: float,
	crown_height: float
) -> void:
	# Build the exposed end-cap of the ridge, not a small floating patch.
	# Its silhouette is sampled from the real mountain cross-section just
	# behind the edge; shallow deterministic relief breaks the planar look.
	const FACE_COLUMNS := 144
	const FACE_ROWS := 56
	const APERTURE_COLUMNS := 160
	const PROFILE_INSET := 18.0
	var inward_sign := 1.0 if str(wall.name) == "NorthPerimeter" else -1.0
	var depth := float(wall.depth)
	var width := float(wall.width)
	var height := float(wall.height)
	var profile_z := inward_sign * (depth * 0.5 - PROFILE_INSET)
	var profile_depth_ratio := profile_z / depth + 0.5
	# The end-cap must occupy the exact cross-section used to sample its top edge.
	# Offsetting it toward the ridge edge creates a 17 m heightfield mismatch.
	var face_z := profile_z
	var x_samples: Array[float] = []
	for column in range(FACE_COLUMNS + 1):
		x_samples.append(lerpf(-width * 0.5, width * 0.5, float(column) / float(FACE_COLUMNS)))
	for column in range(APERTURE_COLUMNS + 1):
		x_samples.append(lerpf(center_x - half_width - 1.5, center_x + half_width + 1.5, float(column) / float(APERTURE_COLUMNS)))
	x_samples.sort()
	var unique_x: Array[float] = []
	for sample_x in x_samples:
		if unique_x.is_empty() or absf(sample_x - unique_x.back()) > 0.001:
			unique_x.append(sample_x)
	var vertices := PackedVector3Array()
	var colors := PackedColorArray()
	for sample_x in unique_x:
		var u := clampf(sample_x / width + 0.5, 0.0, 1.0)
		var local_top := height * _mountain_height_ratio(u, profile_depth_ratio, seed_value)
		for row in range(FACE_ROWS + 1):
			var vertical_ratio := float(row) / float(FACE_ROWS)
			var y := vertical_ratio * local_top
			var relief_envelope := sin(vertical_ratio * PI) * sin(u * PI)
			var rock_relief := relief_envelope * (
				sin(u * 91.0 + vertical_ratio * 37.0 + float(seed_value) * 0.13) * 0.72
				+ cos(u * 47.0 - vertical_ratio * 63.0 + float(seed_value) * 0.07) * 0.38
			)
			var z := face_z + inward_sign * rock_relief
			vertices.append(Vector3(sample_x, y, z))
			colors.append(_mountain_color(vertical_ratio * (local_top / height), u, profile_depth_ratio, seed_value))
	var surface := SurfaceTool.new()
	surface.begin(Mesh.PRIMITIVE_TRIANGLES)
	for column in range(unique_x.size() - 1):
		for row in range(FACE_ROWS):
			var a := column * (FACE_ROWS + 1) + row
			var b := a + FACE_ROWS + 1
			var c := a + 1
			var d := b + 1
			var triangles := [[a, c, b], [b, c, d]] if inward_sign > 0.0 else [[a, b, c], [c, b, d]]
			for triangle in triangles:
				var p0: Vector3 = vertices[triangle[0]]
				var p1: Vector3 = vertices[triangle[1]]
				var p2: Vector3 = vertices[triangle[2]]
				if _triangle_centroid_inside_tunnel_aperture(p0, p1, p2, center_x, half_width, spring_height, crown_height):
					continue
				var facet_tint := 0.94 + 0.12 * absf(sin(float(column * 17 + row * 29 + seed_value) * 0.173))
				for vertex_index in triangle:
					surface.set_color(colors[vertex_index] * facet_tint)
					surface.add_vertex(vertices[vertex_index])
	surface.generate_normals()
	var end_cap := MeshInstance3D.new()
	end_cap.name = "TunnelCrownMountainEndCap_%s" % ("North" if inward_sign > 0.0 else "South")
	end_cap.mesh = surface.commit()
	var material := StandardMaterial3D.new()
	material.shading_mode = BaseMaterial3D.SHADING_MODE_PER_PIXEL
	material.vertex_color_use_as_albedo = true
	material.roughness = 1.0
	material.metallic = 0.0
	material.cull_mode = BaseMaterial3D.CULL_DISABLED
	end_cap.material_override = material
	end_cap.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	ridge.add_child(end_cap)

func _create_mountain_slope_trees(ridge: MeshInstance3D, wall: Dictionary, seed_value: int) -> void:
	# One compact low-poly tree batch per ridge; instances are baked into the
	# existing mountain slope and cast no shadows to keep mobile rendering cheap.
	const TREE_COUNT := 12
	var width := float(wall.width)
	var depth := float(wall.depth)
	var height := float(wall.height)
	var inward_sign := 1.0
	if str(wall.name) in ["SouthPerimeter", "EastPerimeter"]:
		inward_sign = -1.0
	var trunk_mesh := CylinderMesh.new()
	trunk_mesh.top_radius = 0.11
	trunk_mesh.bottom_radius = 0.17
	trunk_mesh.height = 1.8
	trunk_mesh.radial_segments = 5
	var crown_mesh := CylinderMesh.new()
	crown_mesh.top_radius = 0.0
	crown_mesh.bottom_radius = 1.25
	crown_mesh.height = 4.2
	crown_mesh.radial_segments = 6
	var trunk_material := StandardMaterial3D.new()
	trunk_material.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	trunk_material.albedo_color = Color("#60452F")
	var crown_material := StandardMaterial3D.new()
	crown_material.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	crown_material.vertex_color_use_as_albedo = true
	var trunks := MultiMeshInstance3D.new()
	trunks.name = "MountainSlopeTreeTrunks"
	trunks.multimesh = MultiMesh.new()
	trunks.multimesh.transform_format = MultiMesh.TRANSFORM_3D
	trunks.multimesh.mesh = trunk_mesh
	trunks.multimesh.instance_count = TREE_COUNT
	trunks.material_override = trunk_material
	var crowns := MultiMeshInstance3D.new()
	crowns.name = "MountainSlopeTreeCrowns"
	crowns.multimesh = MultiMesh.new()
	crowns.multimesh.transform_format = MultiMesh.TRANSFORM_3D
	crowns.multimesh.use_colors = true
	crowns.multimesh.mesh = crown_mesh
	crowns.multimesh.instance_count = TREE_COUNT
	crowns.material_override = crown_material
	for index in range(TREE_COUNT):
		var ratio := (float(index) + 0.5) / float(TREE_COUNT)
		var u := clampf(0.10 + ratio * 0.80 + sin(float(index + seed_value) * 0.31) * 0.025, 0.06, 0.94)
		var depth_ratio := 0.5 + inward_sign * 0.25
		var ridge_height := height * _mountain_height_ratio(u, depth_ratio, seed_value)
		var local_x := (u - 0.5) * width
		var local_z := (depth_ratio - 0.5) * depth
		# Keep the existing slope-tree batch clear of both highway tunnel bores.
		if str(wall.name) in ["NorthPerimeter", "SouthPerimeter"] and absf(local_x + 425.0) < 22.0:
			local_x = -425.0 + (22.0 if local_x >= -425.0 else -22.0)
		elif str(wall.name) == "EastPerimeter" and absf(local_x - STRAIT_CENTER_LOCAL_X) < STRAIT_HALF_WIDTH + STRAIT_SHOULDER_WIDTH + 8.0:
			# Keep trees outside the full tapered shoreline transition so no
			# vegetation appears to float over the submerged ridge shoulder.
			var clear_distance := STRAIT_HALF_WIDTH + STRAIT_SHOULDER_WIDTH + 12.0
			local_x = STRAIT_CENTER_LOCAL_X + (clear_distance if local_x >= STRAIT_CENTER_LOCAL_X else -clear_distance)
		var scale := 0.72 + float((index * 7 + seed_value) % 6) * 0.075
		var trunk_basis := Basis().scaled(Vector3(scale, scale, scale))
		var trunk_origin := Vector3(local_x, ridge_height + 0.9 * scale, local_z)
		trunks.multimesh.set_instance_transform(index, Transform3D(trunk_basis, trunk_origin))
		var crown_basis := Basis().scaled(Vector3(scale, scale, scale))
		var crown_origin := Vector3(local_x, ridge_height + 3.15 * scale, local_z)
		crowns.multimesh.set_instance_transform(index, Transform3D(crown_basis, crown_origin))
		var green := Color("#315B3D").lerp(Color("#55764A"), float(index % 4) / 5.0)
		crowns.multimesh.set_instance_color(index, green)
	trunks.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	crowns.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	ridge.add_child(trunks)
	ridge.add_child(crowns)


func _mountain_height_ratio(u: float, depth_ratio: float, seed_value: int) -> float:
	# Layered ridge variation creates broad mountain masses, offset shoulders,
	# and smaller secondary peaks without changing the perimeter footprint.
	var broad_variation := sin(u * 11.3 + float(seed_value) * 0.071) * 0.12
	var medium_variation := cos(u * 23.7 + float(seed_value) * 0.113) * 0.07
	var fine_variation := sin(u * 47.1 + float(seed_value) * 0.037) * 0.03
	var peak_envelope := 0.70 + 0.30 * pow(maxf(0.0, sin(u * PI)), 0.82)
	var peak_shape := clampf(peak_envelope * (0.94 + broad_variation + medium_variation + fine_variation), 0.62, 1.0)
	# Unequal slope curvature avoids the mirrored, artificial tent profile.
	var center_profile := maxf(0.0, sin(depth_ratio * PI))
	var slope_exponent := 0.82 + 0.24 * sin(u * 8.7 + float(seed_value) * 0.09)
	var cross_profile := pow(center_profile, slope_exponent)
	var cross_noise := sin(depth_ratio * 18.0 + u * 13.0 + float(seed_value) * 0.03) * 0.026
	cross_noise += cos(depth_ratio * 31.0 - u * 21.0 + float(seed_value) * 0.07) * 0.012
	# Narrow, irregular drainage cuts break up the continuous smooth slopes.
	var drainage_phase := sin(u * 39.0 + depth_ratio * 13.0 + float(seed_value) * 0.19)
	var drainage_cut := pow(absf(drainage_phase), 10.0) * 0.055 * center_profile
	var fine_relief := sin(u * 73.0 + depth_ratio * 41.0 + float(seed_value) * 0.13) * 0.009
	fine_relief += cos(u * 59.0 - depth_ratio * 53.0 + float(seed_value) * 0.23) * 0.006
	return clampf(peak_shape * cross_profile * (1.0 + cross_noise + fine_relief - drainage_cut), 0.0, 1.0)


func _build_ridge_mesh(
	width: float,
	depth: float,
	height: float,
	seed_value: int,
	tunnel_center_x: float = 0.0,
	tunnel_half_width: float = 0.0,
	tunnel_spring_height: float = 3.12,
	tunnel_crown_height: float = 13.0,
	strait_center_x: float = 0.0,
	strait_half_width: float = 0.0,
	strait_floor_height: float = -0.35,
	strait_shoulder_width: float = 18.0
) -> ArrayMesh:
	# Keep the original ridge grid, adding dense samples around highway
	# portals and the broad east-west sea inlet. The inlet is a true geometry
	# opening: triangles inside its core are omitted, while both flanking
	# mountain shoulders fade smoothly down to the waterline.
	const BASE_SEGMENTS := 96
	const TUNNEL_EDGE_SUBDIVISIONS := 160
	const ROWS := 24
	var x_samples: Array[float] = []
	for segment in range(BASE_SEGMENTS + 1):
		x_samples.append((float(segment) / float(BASE_SEGMENTS) - 0.5) * width)
	if tunnel_half_width > 0.0:
		var dense_min_x := tunnel_center_x - tunnel_half_width - 1.5
		var dense_max_x := tunnel_center_x + tunnel_half_width + 1.5
		for segment in range(TUNNEL_EDGE_SUBDIVISIONS + 1):
			x_samples.append(lerpf(dense_min_x, dense_max_x, float(segment) / float(TUNNEL_EDGE_SUBDIVISIONS)))
	if strait_half_width > 0.0:
		var strait_min_x := strait_center_x - strait_half_width - strait_shoulder_width
		var strait_max_x := strait_center_x + strait_half_width + strait_shoulder_width
		for segment in range(STRAIT_SUBDIVISIONS + 1):
			x_samples.append(lerpf(strait_min_x, strait_max_x, float(segment) / float(STRAIT_SUBDIVISIONS)))
	x_samples.sort()
	var unique_x_samples: Array[float] = []
	for sample_x in x_samples:
		if unique_x_samples.is_empty() or absf(sample_x - unique_x_samples[unique_x_samples.size() - 1]) > 0.001:
			unique_x_samples.append(sample_x)
	var segment_count := unique_x_samples.size() - 1
	var vertices := PackedVector3Array()
	var colors := PackedColorArray()
	for row in range(ROWS + 1):
		var depth_ratio := float(row) / float(ROWS)
		for segment in range(segment_count + 1):
			var x := unique_x_samples[segment]
			var u := clampf(x / width + 0.5, 0.0, 1.0)
			# Shared deterministic height sampling keeps vegetation seated on the
			# same sculpted surface as the mountain mesh.
			var normalized_height := _mountain_height_ratio(u, depth_ratio, seed_value)
			var y := height * normalized_height
			if strait_half_width > 0.0:
				var lateral_distance := absf(x - strait_center_x)
				if lateral_distance <= strait_half_width:
					y = strait_floor_height
					normalized_height = 0.0
				elif lateral_distance < strait_half_width + strait_shoulder_width:
					var shoulder_t := (lateral_distance - strait_half_width) / strait_shoulder_width
					var shoulder_blend := smoothstep(0.0, 1.0, shoulder_t)
					y = lerpf(strait_floor_height, y, shoulder_blend)
					normalized_height = lerpf(0.0, normalized_height, shoulder_blend)
			var z := (depth_ratio - 0.5) * depth
			vertices.append(Vector3(x, y, z))
			colors.append(_mountain_color(normalized_height, u, depth_ratio, seed_value))
	var surface := SurfaceTool.new()
	surface.begin(Mesh.PRIMITIVE_TRIANGLES)
	for row in range(ROWS):
		for segment in range(segment_count):
			var a := row * (segment_count + 1) + segment
			var b := a + 1
			var c := a + segment_count + 1
			var d := c + 1
			var first_facet_tint := 0.94 + 0.12 * absf(sin(float(segment * 17 + row * 29 + seed_value) * 0.173))
			if not _triangle_inside_strait_aperture(vertices[a], vertices[c], vertices[b], strait_center_x, strait_half_width) and not _triangle_inside_tunnel_aperture(
				vertices[a], vertices[c], vertices[b],
				tunnel_center_x, tunnel_half_width, tunnel_spring_height, tunnel_crown_height
			):
				for vertex_index in [a, c, b]:
					surface.set_color(colors[vertex_index] * first_facet_tint)
					surface.add_vertex(vertices[vertex_index])
			var second_facet_tint := 0.94 + 0.12 * absf(cos(float(segment * 31 - row * 13 + seed_value) * 0.137))
			if not _triangle_inside_strait_aperture(vertices[b], vertices[c], vertices[d], strait_center_x, strait_half_width) and not _triangle_inside_tunnel_aperture(
				vertices[b], vertices[c], vertices[d],
				tunnel_center_x, tunnel_half_width, tunnel_spring_height, tunnel_crown_height
			):
				for vertex_index in [b, c, d]:
					surface.set_color(colors[vertex_index] * second_facet_tint)
					surface.add_vertex(vertices[vertex_index])
	surface.generate_normals()
	return surface.commit()


func _triangle_inside_strait_aperture(a: Vector3, b: Vector3, c: Vector3, center_x: float, half_width: float) -> bool:
	if half_width <= 0.0:
		return false
	# Remove complete triangles only when all their vertices lie inside the
	# core opening. Boundary triangles remain to form the natural tapered rock
	# shoulders, but no submerged flat mountain sheet spans the open channel.
	return (
		absf(a.x - center_x) < half_width - 0.001
		and absf(b.x - center_x) < half_width - 0.001
		and absf(c.x - center_x) < half_width - 0.001
	)


func _triangle_inside_tunnel_aperture(
	a: Vector3,
	b: Vector3,
	c: Vector3,
	center_x: float,
	half_width: float,
	spring_height: float,
	crown_height: float
) -> bool:
	if half_width <= 0.0:
		return false
	# Test vertices, edge midpoints and centroid. Removing a triangle whenever
	# any sample intrudes into the clearance prevents the old centroid-only
	# test from leaving thin mountain shards across the curved opening.
	var samples: Array[Vector3] = [
		a, b, c,
		(a + b) * 0.5,
		(b + c) * 0.5,
		(c + a) * 0.5,
		(a + b + c) / 3.0
	]
	for sample in samples:
		var normalized_x := absf(sample.x - center_x) / half_width
		if normalized_x >= 1.0:
			continue
		var arch_height := spring_height + (crown_height - spring_height) * sqrt(maxf(0.0, 1.0 - normalized_x * normalized_x))
		if sample.y < arch_height:
			return true
	return false


func _triangle_centroid_inside_tunnel_aperture(
	a: Vector3,
	b: Vector3,
	c: Vector3,
	center_x: float,
	half_width: float,
	spring_height: float,
	crown_height: float
) -> bool:
	if half_width <= 0.0:
		return false
	var centroid := (a + b + c) / 3.0
	var normalized_x := absf(centroid.x - center_x) / half_width
	if normalized_x >= 1.0:
		return false
	var arch_height := spring_height + (crown_height - spring_height) * sqrt(maxf(0.0, 1.0 - normalized_x * normalized_x))
	return centroid.y < arch_height


func _mountain_color(height_ratio: float, u: float, depth_ratio: float, seed_value: int) -> Color:
	var base: Color
	if height_ratio < 0.18:
		base = Color("#405D3C").lerp(Color("#4B6343"), height_ratio / 0.18)
	elif height_ratio < 0.40:
		base = Color("#4B6343").lerp(Color("#59664B"), (height_ratio - 0.18) / 0.22)
	elif height_ratio < 0.70:
		base = Color("#59664B").lerp(Color("#68715A"), (height_ratio - 0.40) / 0.30)
	else:
		base = Color("#68715A").lerp(Color("#777966"), (height_ratio - 0.70) / 0.30)
	# Fine mineral variation is subdued; broad green-brown transitions carry
	# the mountain palette without the former pale grey/white cast.
	var mineral_variation := sin(u * 37.0 + depth_ratio * 19.0 + float(seed_value) * 0.17) * 0.022
	var warm_cool_variation := cos(u * 17.0 - depth_ratio * 29.0 + float(seed_value) * 0.11) * 0.012
	var strata := sin(u * 21.0 + depth_ratio * 7.0 + height_ratio * 34.0 + float(seed_value) * 0.05) * 0.010
	return Color(
		clampf(base.r + mineral_variation + warm_cool_variation + strata, 0.0, 1.0),
		clampf(base.g + mineral_variation * 0.90 + strata * 0.80, 0.0, 1.0),
		clampf(base.b + mineral_variation * 0.42 - warm_cool_variation * 0.25 + strata * 0.40, 0.0, 1.0),
		1.0
	)
