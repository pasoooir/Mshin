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
# A 144 m navigable opening through the eastern perimeter ridge, aligned with
# the existing cargo-ship lane at world Z = -22 m.
const STRAIT_CENTER_LOCAL_X := 22.0
const STRAIT_HALF_WIDTH := 72.0
const STRAIT_FLOOR_HEIGHT := -0.35
const STRAIT_SHOULDER_WIDTH := 18.0
const STRAIT_SUBDIVISIONS := 160

var _world_presentation: Node3D


func build(world_presentation: Node3D) -> void:
	_world_presentation = world_presentation
	_configure_environment()
	_create_grass_base_plane()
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
	# Headless validation does not render terrain; avoid allocating Mesh RIDs
	# that Godot 4.3's dummy backend cannot safely release.
	if DisplayServer.get_name() == "headless":
		return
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


# Coastal palms were previously placed 20 m inland, inside locked but expandable city parcels.
# No palm canopy is allowed to overhang buildable land; the narrow beach is kept clear.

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
		var wall_position: Vector3 = wall.position
		var ridge_position := Vector3(
			wall_position.x,
			_terrain_height_at(wall_position.x, wall_position.z),
			wall_position.z
		)
		if DisplayServer.get_name() == "headless":
			# Keep the real ridge transform hierarchy for placement validation,
			# but do not allocate procedural MeshInstance3D/ArrayMesh resources.
			var ridge_record := Node3D.new()
			ridge_record.name = "MountainRange%sLayer1" % wall.name
			ridge_record.position = ridge_position
			ridge_record.rotation.y = float(wall.yaw)
			add_child(ridge_record)
			_create_mountain_slope_trees(ridge_record, wall, int(wall.width) + int(wall.depth))
			continue
		var ridge := MeshInstance3D.new()
		ridge.name = "MountainRange%sLayer1" % wall.name
		ridge.position = ridge_position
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

func _create_mountain_slope_trees(ridge: Node3D, wall: Dictionary, seed_value: int) -> void:
	# One compact low-poly tree batch per ridge; instances are baked into the
	# existing mountain slope and cast no shadows to keep mobile rendering cheap.
	const TREE_COUNT := 12
	var width := float(wall.width)
	var depth := float(wall.depth)
	var height := float(wall.height)
	var inward_sign := 1.0
	if str(wall.name) in ["SouthPerimeter", "EastPerimeter"]:
		inward_sign = -1.0
	var trunk_transforms: Array[Transform3D] = []
	var crown_transforms: Array[Transform3D] = []
	var crown_colors: Array[Color] = []
	for index in range(TREE_COUNT):
		var ratio := (float(index) + 0.5) / float(TREE_COUNT)
		var u := clampf(0.10 + ratio * 0.80 + sin(float(index + seed_value) * 0.31) * 0.025, 0.06, 0.94)
		var depth_ratio := 0.5 + inward_sign * 0.25
		var ridge_height := height * _mountain_height_ratio(u, depth_ratio, seed_value)
		var local_x := (u - 0.5) * width
		var local_z := (depth_ratio - 0.5) * depth
		# Keep the existing slope-tree batch clear of both highway tunnel bores.
		if str(wall.name) in ["NorthPerimeter", "SouthPerimeter"] and absf(local_x + 425.0) < 28.0:
			local_x = -425.0 + (28.0 if local_x >= -425.0 else -28.0)
		elif str(wall.name) == "EastPerimeter":
			# Keep every tree outside the complete inlet plus a crown-width margin.
			var inlet_clearance := STRAIT_HALF_WIDTH + STRAIT_SHOULDER_WIDTH + 2.0
			if absf(local_x - STRAIT_CENTER_LOCAL_X) <= inlet_clearance:
				var safe_side := -1.0 if local_x < STRAIT_CENTER_LOCAL_X else 1.0
				local_x = STRAIT_CENTER_LOCAL_X + safe_side * (inlet_clearance + 18.0)
		# Clearance can move a sample along the ridge. Re-sample its exact height.
		var final_u := clampf(local_x / width + 0.5, 0.0, 1.0)
		ridge_height = height * _mountain_height_ratio(final_u, depth_ratio, seed_value)
		var scale := 0.72 + float((index * 7 + seed_value) % 6) * 0.075
		var trunk_basis := Basis().scaled(Vector3(scale, scale, scale))
		var trunk_origin := Vector3(local_x, ridge_height + 0.9 * scale, local_z)
		trunk_transforms.append(Transform3D(trunk_basis, trunk_origin))
		var crown_basis := Basis().scaled(Vector3(scale, scale, scale))
		var crown_origin := Vector3(local_x, ridge_height + 3.15 * scale, local_z)
		crown_transforms.append(Transform3D(crown_basis, crown_origin))
		crown_colors.append(Color("#315B3D").lerp(Color("#55764A"), float(index % 4) / 5.0))

	# Godot 4.3's dummy renderer cannot safely own these procedural MultiMesh
	# RIDs. Headless validation uses the exact authored transforms/counts in
	# lightweight Node3D records; rendered builds still create real MultiMeshes.
	if DisplayServer.get_name() == "headless":
		_add_headless_vegetation_batch(ridge, "MountainSlopeTreeTrunks", trunk_transforms)
		_add_headless_vegetation_batch(ridge, "MountainSlopeTreeCrowns", crown_transforms)
		_create_natural_slope_groundcover(ridge, wall, seed_value, inward_sign)
		return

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
	var trunk_multimesh := MultiMesh.new()
	trunk_multimesh.transform_format = MultiMesh.TRANSFORM_3D
	trunk_multimesh.mesh = trunk_mesh
	trunk_multimesh.instance_count = TREE_COUNT
	trunks.multimesh = trunk_multimesh
	trunks.material_override = trunk_material
	var crowns := MultiMeshInstance3D.new()
	crowns.name = "MountainSlopeTreeCrowns"
	var crown_multimesh := MultiMesh.new()
	crown_multimesh.transform_format = MultiMesh.TRANSFORM_3D
	crown_multimesh.use_colors = true
	crown_multimesh.mesh = crown_mesh
	crown_multimesh.instance_count = TREE_COUNT
	crowns.multimesh = crown_multimesh
	crowns.material_override = crown_material
	for index in range(TREE_COUNT):
		trunk_multimesh.set_instance_transform(index, trunk_transforms[index])
		crown_multimesh.set_instance_transform(index, crown_transforms[index])
		crown_multimesh.set_instance_color(index, crown_colors[index])
	trunks.set_meta("vegetation_transforms", trunk_transforms)
	crowns.set_meta("vegetation_transforms", crown_transforms)
	trunks.set_meta("vegetation_instance_count", TREE_COUNT)
	crowns.set_meta("vegetation_instance_count", TREE_COUNT)
	trunks.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	crowns.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	ridge.add_child(trunks)
	ridge.add_child(crowns)
	_create_natural_slope_groundcover(ridge, wall, seed_value, inward_sign)


func _create_natural_slope_groundcover(ridge: Node3D, wall: Dictionary, seed_value: int, inward_sign: float) -> void:
	# Small, precomputed batches add natural understory to the same permanent
	# perimeter slopes as the existing trees. All transforms use the exact
	# ridge height function; no vegetation is sampled over the expandable city.
	const SHRUB_CANDIDATES := 18
	const GRASS_CANDIDATES := 46
	var wall_name := str(wall.name)
	var width := float(wall.width)
	var depth := float(wall.depth)
	var height := float(wall.height)
	var shrub_transforms: Array[Transform3D] = []
	var shrub_colors: Array[Color] = []
	var grass_transforms: Array[Transform3D] = []
	var grass_colors: Array[Color] = []

	for index in range(SHRUB_CANDIDATES):
		var jitter := _natural_variation(index + 17, seed_value)
		var u := 0.055 + fposmod(float(index) * 0.61803398875 + jitter * 0.19, 0.89)
		var depth_ratio := 0.5 + inward_sign * lerpf(0.285, 0.405, _natural_variation(index + 61, seed_value))
		var local_x := (u - 0.5) * width
		if not _is_mountain_vegetation_sample_allowed(wall_name, local_x):
			continue
		var steepness := _mountain_slope_steepness(u, depth_ratio, seed_value, height, depth)
		if steepness > 2.1 and jitter < 0.34:
			continue
		var local_z := (depth_ratio - 0.5) * depth
		var ground_y := height * _mountain_height_ratio(u, depth_ratio, seed_value)
		var scale := 0.72 + _natural_variation(index + 103, seed_value) * 0.58
		var yaw := _natural_variation(index + 149, seed_value) * TAU
		var basis := Basis(Vector3.UP, yaw).scaled(Vector3(scale * 1.22, scale * 0.72, scale))
		shrub_transforms.append(Transform3D(basis, Vector3(local_x, ground_y + scale * 0.46, local_z)))
		var palette_index := index % 4
		var shrub_palette: Array[Color] = [Color("#355B3C"), Color("#416A43"), Color("#4C7548"), Color("#5B7C4B")]
		shrub_colors.append(shrub_palette[palette_index])

	for index in range(GRASS_CANDIDATES):
		var jitter := _natural_variation(index + 211, seed_value)
		var u := 0.035 + fposmod(float(index) * 0.7548776662 + jitter * 0.23, 0.93)
		var depth_ratio := 0.5 + inward_sign * lerpf(0.405, 0.49, _natural_variation(index + 263, seed_value))
		var local_x := (u - 0.5) * width
		if not _is_mountain_vegetation_sample_allowed(wall_name, local_x):
			continue
		var steepness := _mountain_slope_steepness(u, depth_ratio, seed_value, height, depth)
		if steepness > 2.6 and jitter < 0.42:
			continue
		var local_z := (depth_ratio - 0.5) * depth
		var ground_y := height * _mountain_height_ratio(u, depth_ratio, seed_value)
		var scale := 0.62 + _natural_variation(index + 307, seed_value) * 0.72
		var yaw := _natural_variation(index + 353, seed_value) * TAU
		grass_transforms.append(Transform3D(
			Basis(Vector3.UP, yaw).scaled(Vector3(scale, scale, scale)),
			Vector3(local_x, ground_y + 0.018, local_z)
		))
		var grass_color := Color("#477747").lerp(Color("#73934F"), _natural_variation(index + 401, seed_value) * 0.72)
		grass_colors.append(grass_color)

	if DisplayServer.get_name() == "headless":
		if not shrub_transforms.is_empty():
			_add_headless_vegetation_batch(ridge, "MountainSlopeWildShrubBatch", shrub_transforms)
		if not grass_transforms.is_empty():
			_add_headless_vegetation_batch(ridge, "MountainSlopeWildGrassBatch", grass_transforms)
		return

	if not shrub_transforms.is_empty():
		var shrub_mesh := SphereMesh.new()
		shrub_mesh.radius = 0.78
		shrub_mesh.height = 1.05
		shrub_mesh.radial_segments = 7
		shrub_mesh.rings = 3
		var shrub_batch := MultiMeshInstance3D.new()
		shrub_batch.name = "MountainSlopeWildShrubBatch"
		shrub_batch.set_meta("vegetation_transforms", shrub_transforms)
		shrub_batch.set_meta("vegetation_instance_count", shrub_transforms.size())
		var shrub_multimesh := MultiMesh.new()
		shrub_multimesh.transform_format = MultiMesh.TRANSFORM_3D
		shrub_multimesh.use_colors = true
		shrub_multimesh.mesh = shrub_mesh
		shrub_multimesh.instance_count = shrub_transforms.size()
		shrub_batch.multimesh = shrub_multimesh
		for index in range(shrub_transforms.size()):
			shrub_multimesh.set_instance_transform(index, shrub_transforms[index])
			shrub_multimesh.set_instance_color(index, shrub_colors[index])
		var shrub_material := StandardMaterial3D.new()
		shrub_material.shading_mode = BaseMaterial3D.SHADING_MODE_PER_PIXEL
		shrub_material.vertex_color_use_as_albedo = true
		shrub_material.roughness = 1.0
		shrub_material.metallic = 0.0
		shrub_batch.material_override = shrub_material
		shrub_batch.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		ridge.add_child(shrub_batch)

	if not grass_transforms.is_empty():
		var grass_batch := MultiMeshInstance3D.new()
		grass_batch.name = "MountainSlopeWildGrassBatch"
		grass_batch.set_meta("vegetation_transforms", grass_transforms)
		grass_batch.set_meta("vegetation_instance_count", grass_transforms.size())
		var grass_multimesh := MultiMesh.new()
		grass_multimesh.transform_format = MultiMesh.TRANSFORM_3D
		grass_multimesh.use_colors = true
		grass_multimesh.mesh = _build_wild_grass_tuft_mesh()
		grass_multimesh.instance_count = grass_transforms.size()
		grass_batch.multimesh = grass_multimesh
		for index in range(grass_transforms.size()):
			grass_multimesh.set_instance_transform(index, grass_transforms[index])
			grass_multimesh.set_instance_color(index, grass_colors[index])
		var grass_material := StandardMaterial3D.new()
		grass_material.shading_mode = BaseMaterial3D.SHADING_MODE_PER_PIXEL
		grass_material.vertex_color_use_as_albedo = true
		grass_material.roughness = 1.0
		grass_material.metallic = 0.0
		grass_material.cull_mode = BaseMaterial3D.CULL_DISABLED
		grass_batch.material_override = grass_material
		grass_batch.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		ridge.add_child(grass_batch)


func _add_headless_vegetation_batch(parent: Node3D, batch_name: String, transforms: Array[Transform3D]) -> void:
	# This data-only record preserves production placement contracts without
	# allocating renderer RIDs in Godot 4.3's dummy backend.
	var batch_record := Node3D.new()
	batch_record.name = batch_name
	batch_record.set_meta("headless_vegetation_batch", true)
	batch_record.set_meta("vegetation_transforms", transforms)
	batch_record.set_meta("vegetation_instance_count", transforms.size())
	batch_record.set_meta("vegetation_cast_shadow", false)
	parent.add_child(batch_record)


func _build_wild_grass_tuft_mesh() -> ArrayMesh:
	# Four tapered blades share one tiny mesh and are instanced across each slope.
	var surface := SurfaceTool.new()
	surface.begin(Mesh.PRIMITIVE_TRIANGLES)
	for blade_index in range(4):
		var angle := TAU * float(blade_index) / 4.0 + 0.19
		var outward := Vector3(cos(angle), 0.0, sin(angle))
		var side := Vector3(-outward.z, 0.0, outward.x) * 0.105
		var height := 0.58 + float(blade_index % 2) * 0.16
		var tip := outward * (0.13 + float(blade_index % 2) * 0.08) + Vector3(0.0, height, 0.0)
		var color := Color("#4B7D43").lerp(Color("#83A654"), float(blade_index) / 5.0)
		surface.set_color(color)
		surface.add_vertex(-side)
		surface.set_color(color)
		surface.add_vertex(side)
		surface.set_color(color)
		surface.add_vertex(tip)
	surface.generate_normals()
	return surface.commit()


func _is_mountain_vegetation_sample_allowed(wall_name: String, local_x: float) -> bool:
	# The north/south portals and the east navigable strait remain completely clear.
	if wall_name in ["NorthPerimeter", "SouthPerimeter"] and absf(local_x + 425.0) < 28.0:
		return false
	if wall_name == "EastPerimeter" and absf(local_x - STRAIT_CENTER_LOCAL_X) < STRAIT_HALF_WIDTH + STRAIT_SHOULDER_WIDTH + 2.0:
		return false
	return true


func _mountain_slope_steepness(u: float, depth_ratio: float, seed_value: int, height: float, depth: float) -> float:
	var low_ratio := clampf(depth_ratio - 0.025, 0.0, 1.0)
	var high_ratio := clampf(depth_ratio + 0.025, 0.0, 1.0)
	var rise := absf(_mountain_height_ratio(u, high_ratio, seed_value) - _mountain_height_ratio(u, low_ratio, seed_value)) * height
	return rise / maxf((high_ratio - low_ratio) * depth, 0.001)


func _natural_variation(index: int, seed_value: int) -> float:
	return fposmod(sin(float(index * 127 + seed_value) * 12.9898) * 43758.5453, 1.0)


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
	# portals and the east-west sea cut. The strait is an open-air notch:
	# lower the complete ridge heightfield to below the waterline across its
	# full width and depth. An arch-shaped triangle deletion only punched the
	# visible surface and left the mountain crest occluding ships.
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
			if not _triangle_inside_tunnel_aperture(
				vertices[a], vertices[c], vertices[b],
				tunnel_center_x, tunnel_half_width, tunnel_spring_height, tunnel_crown_height
			):
				for vertex_index in [a, c, b]:
					surface.set_color(colors[vertex_index] * first_facet_tint)
					surface.add_vertex(vertices[vertex_index])
			var second_facet_tint := 0.94 + 0.12 * absf(cos(float(segment * 31 - row * 13 + seed_value) * 0.137))
			if not _triangle_inside_tunnel_aperture(
				vertices[b], vertices[c], vertices[d],
				tunnel_center_x, tunnel_half_width, tunnel_spring_height, tunnel_crown_height
			):
				for vertex_index in [b, c, d]:
					surface.set_color(colors[vertex_index] * second_facet_tint)
					surface.add_vertex(vertices[vertex_index])
	surface.generate_normals()
	return surface.commit()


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



func build_natural_land_cover(world_presentation: Node3D) -> void:
	# Populate only permanent natural ground outside the full city expansion
	# boundary. All categories share four MultiMesh draw calls; no per-instance
	# scene nodes, runtime textures, or shadow casters are created.
	_world_presentation = world_presentation
	for batch_name in ["NaturalLandGrassBatch", "NaturalLandShrubBatch", "NaturalLandTreeTrunks", "NaturalLandTreeCrowns"]:
		var old_batch := get_node_or_null(batch_name)
		if is_instance_valid(old_batch):
			old_batch.free()

	var grass_transforms: Array[Transform3D] = []
	var grass_colors: Array[Color] = []
	var shrub_transforms: Array[Transform3D] = []
	var shrub_colors: Array[Color] = []
	var trunk_transforms: Array[Transform3D] = []
	var trunk_colors: Array[Color] = []
	var crown_transforms: Array[Transform3D] = []
	var crown_colors: Array[Color] = []

	const SAMPLE_STEP := 7.0
	const MIN_X := -414.0
	const MAX_X := 92.0
	const MIN_Z := -312.0
	const MAX_Z := 312.0
	var column_count := int(floor((MAX_X - MIN_X) / SAMPLE_STEP))
	var row_count := int(floor((MAX_Z - MIN_Z) / SAMPLE_STEP))
	for row in range(row_count + 1):
		for column in range(column_count + 1):
			var jitter_x := _natural_cover_hash(column, row, 11)
			var jitter_z := _natural_cover_hash(column, row, 23)
			var x := MIN_X + float(column) * SAMPLE_STEP + (jitter_x - 0.5) * 3.2
			var z := MIN_Z + float(row) * SAMPLE_STEP + (jitter_z - 0.5) * 3.2
			if not _natural_land_cover_sample_allowed(x, z):
				continue

			var ground_y := float(_world_presentation.call("_terrain_height", x, z))
			var slope_x := absf(float(_world_presentation.call("_terrain_height", x + 1.8, z)) - ground_y) / 1.8
			var slope_z := absf(float(_world_presentation.call("_terrain_height", x, z + 1.8)) - ground_y) / 1.8
			var slope := Vector2(slope_x, slope_z).length()
			if slope > 0.82:
				continue

			# Low-frequency density fields form irregular groves and open
			# clearings. Independent hash streams prevent visible grid repetition.
			var grove_wave := sin(x * 0.014 + sin(z * 0.019) * 1.3) * cos(z * 0.016 - x * 0.009)
			var grove_density := clampf(0.5 + grove_wave * 0.5, 0.0, 1.0)
			var tree_roll := _natural_cover_hash(column, row, 37)
			var shrub_roll := _natural_cover_hash(column, row, 53)
			var grass_roll := _natural_cover_hash(column, row, 71)
			var has_tree := tree_roll < 0.012 + grove_density * 0.052
			if has_tree:
				var tree_scale := 0.76 + _natural_cover_hash(column, row, 89) * 0.48
				var yaw := _natural_cover_hash(column, row, 101) * TAU
				var trunk_basis := Basis(Vector3.UP, yaw).scaled(Vector3(tree_scale, tree_scale, tree_scale))
				var crown_basis := Basis(Vector3.UP, yaw).scaled(Vector3(tree_scale * 1.45, tree_scale * 1.25, tree_scale * 1.45))
				trunk_transforms.append(Transform3D(trunk_basis, Vector3(x, ground_y + 1.25 * tree_scale, z)))
				crown_transforms.append(Transform3D(crown_basis, Vector3(x, ground_y + 3.0 * tree_scale, z)))
				trunk_colors.append(Color("#60452F"))
				var crown_palette: Array[Color] = [Color("#315B3D"), Color("#416B45"), Color("#55764A"), Color("#66804D")]
				crown_colors.append(crown_palette[int(_natural_cover_hash(column, row, 113) * float(crown_palette.size())) % crown_palette.size()])
			elif shrub_roll < 0.10 + grove_density * 0.29:
				var shrub_scale := 0.78 + _natural_cover_hash(column, row, 127) * 0.82
				var shrub_yaw := _natural_cover_hash(column, row, 139) * TAU
				var shrub_basis := Basis(Vector3.UP, shrub_yaw).scaled(Vector3(shrub_scale * 1.25, shrub_scale * 0.76, shrub_scale))
				shrub_transforms.append(Transform3D(shrub_basis, Vector3(x, ground_y + shrub_scale * 0.42, z)))
				var shrub_palette: Array[Color] = [Color("#355B3C"), Color("#416A43"), Color("#4C7548"), Color("#5B7C4B")]
				shrub_colors.append(shrub_palette[int(_natural_cover_hash(column, row, 151) * float(shrub_palette.size())) % shrub_palette.size()])

			if grass_roll < 0.36 + grove_density * 0.46:
				var grass_scale := 0.68 + _natural_cover_hash(column, row, 167) * 0.92
				var grass_yaw := _natural_cover_hash(column, row, 179) * TAU
				var grass_basis := Basis(Vector3.UP, grass_yaw).scaled(Vector3(grass_scale, grass_scale, grass_scale))
				grass_transforms.append(Transform3D(grass_basis, Vector3(x, ground_y + 0.018, z)))
				grass_colors.append(Color("#477747").lerp(Color("#91A65C"), _natural_cover_hash(column, row, 191) * 0.72))

	var grass_mesh := _build_wild_grass_tuft_mesh()
	var shrub_mesh := SphereMesh.new()
	shrub_mesh.radius = 0.92
	shrub_mesh.height = 1.20
	shrub_mesh.radial_segments = 7
	shrub_mesh.rings = 3
	var trunk_mesh := CylinderMesh.new()
	trunk_mesh.top_radius = 0.12
	trunk_mesh.bottom_radius = 0.19
	trunk_mesh.height = 2.5
	trunk_mesh.radial_segments = 5
	var crown_mesh := SphereMesh.new()
	crown_mesh.radius = 1.0
	crown_mesh.height = 2.0
	crown_mesh.radial_segments = 8
	crown_mesh.rings = 4

	_add_natural_land_cover_batch("NaturalLandGrassBatch", grass_mesh, grass_transforms, grass_colors, Color.WHITE)
	_add_natural_land_cover_batch("NaturalLandShrubBatch", shrub_mesh, shrub_transforms, shrub_colors, Color.WHITE)
	_add_natural_land_cover_batch("NaturalLandTreeTrunks", trunk_mesh, trunk_transforms, trunk_colors, Color("#60452F"))
	_add_natural_land_cover_batch("NaturalLandTreeCrowns", crown_mesh, crown_transforms, crown_colors, Color.WHITE)
	print("[CoastalBiome] Natural perimeter cover: grass=%d shrubs=%d trees=%d" % [grass_transforms.size(), shrub_transforms.size(), trunk_transforms.size()])


func _natural_land_cover_sample_allowed(x: float, z: float) -> bool:
	if _world_presentation == null:
		return false
	if z < -312.0 or z > 312.0 or x < -414.0:
		return false
	var coastline_x := float(_world_presentation.call("_coastline", z))
	# Keep the entire beach, promenade, surf and harbor approach unobstructed.
	if x >= coastline_x - 26.0:
		return false
	var cell := Vector2i(floori(x / 2.0), floori(z / 2.0))
	if LandExpansionManager.is_cell_inside_coastal_build_boundary(cell):
		return false
	if LandExpansionManager.is_world_position_unlocked(Vector3(x, 0.0, z)):
		return false
	if _world_presentation.has_method("_owned_plot_edge_distance"):
		if float(_world_presentation.call("_owned_plot_edge_distance", x, z)) >= 0.0:
			return false
	if _world_presentation.has_method("_is_permanent_highway_footprint"):
		if bool(_world_presentation.call("_is_permanent_highway_footprint", x, z)):
			return false
	# Keep the western landmark campus and its paved forecourt entirely clear.
	if absf(x - -164.0) < 56.0 and absf(z - 4.0) < 74.0:
		return false
	# The creek has a narrow wet bed and exposed eroded banks that must remain readable.
	if absf(z) < 90.0:
		var creek_center_x := 36.0 + sin(z * 0.045) * 2.0
		if absf(x - creek_center_x) < 9.0:
			return false
	return true


func _natural_cover_hash(column: int, row: int, salt: int) -> float:
	var signal_value := sin(float(column * 127 + row * 311 + salt * 719) * 12.9898) * 43758.5453
	return fposmod(signal_value, 1.0)


func _add_natural_land_cover_batch(
	batch_name: String,
	mesh: Mesh,
	transforms: Array[Transform3D],
	colors: Array[Color],
	fallback_color: Color
) -> void:
	if transforms.is_empty():
		return
	if DisplayServer.get_name() == "headless":
		_add_headless_vegetation_batch(self, batch_name, transforms)
		return
	var multimesh := MultiMesh.new()
	multimesh.transform_format = MultiMesh.TRANSFORM_3D
	multimesh.use_colors = true
	multimesh.mesh = mesh
	multimesh.instance_count = transforms.size()
	for index in range(transforms.size()):
		multimesh.set_instance_transform(index, transforms[index])
		multimesh.set_instance_color(index, colors[index] if index < colors.size() else fallback_color)
	var batch := MultiMeshInstance3D.new()
	batch.name = batch_name
	batch.multimesh = multimesh
	batch.set_meta("vegetation_transforms", transforms)
	batch.set_meta("vegetation_instance_count", transforms.size())
	batch.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	var material := StandardMaterial3D.new()
	material.shading_mode = BaseMaterial3D.SHADING_MODE_PER_PIXEL
	material.vertex_color_use_as_albedo = true
	material.roughness = 1.0
	material.metallic = 0.0
	material.cull_mode = BaseMaterial3D.CULL_DISABLED
	material.albedo_color = fallback_color
	batch.material_override = material
	add_child(batch)
