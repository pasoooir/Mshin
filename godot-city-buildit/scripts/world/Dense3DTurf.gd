extends Node3D
## Dense, low-profile 3D turf for the visible city core.
## One shared blade mesh + one MultiMesh keeps the entire lawn to one draw call.

const TILE_SIZE := 4.0
const CITY_TURF_HALF_EXTENT := 80.0
const LOW_TUFTS_PER_TILE := 88
const BALANCED_TUFTS_PER_TILE := 144
const TURF_Y := 0.018

var _world: Node3D
var _turf_batch: MultiMeshInstance3D
var _material: StandardMaterial3D


func build(world: Node3D) -> void:
	_world = world
	_material = _create_material()
	var low := GraphicsSettingsManager.quality == "low"
	var tuft_count := LOW_TUFTS_PER_TILE if low else BALANCED_TUFTS_PER_TILE
	var multimesh := MultiMesh.new()
	multimesh.transform_format = MultiMesh.TRANSFORM_3D
	multimesh.use_colors = true
	multimesh.mesh = _create_tuft_mesh(tuft_count)
	_turf_batch = MultiMeshInstance3D.new()
	_turf_batch.name = "Dense3DTurf"
	_turf_batch.multimesh = multimesh
	_turf_batch.material_override = _material
	_turf_batch.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	_turf_batch.gi_mode = GeometryInstance3D.GI_MODE_DISABLED
	add_child(_turf_batch)
	_refresh_placements()
	var roads := _world.get_parent().get_node_or_null("RoadSystem") if is_instance_valid(_world.get_parent()) else null
	if is_instance_valid(roads):
		if roads.has_signal("road_placed"):
			roads.road_placed.connect(_on_road_changed)
		if roads.has_signal("road_removed"):
			roads.road_removed.connect(_on_road_changed)
		if roads.has_signal("road_network_reset"):
			roads.road_network_reset.connect(_on_road_network_reset)


func _on_road_changed(_grid_pos: Vector2i) -> void:
	_refresh_placements()


func _on_road_network_reset() -> void:
	_refresh_placements()


func _refresh_placements() -> void:
	if not is_instance_valid(_world) or not is_instance_valid(_turf_batch):
		return
	var placements: Array[Vector3] = []
	var x := -CITY_TURF_HALF_EXTENT + TILE_SIZE * 0.5
	while x < CITY_TURF_HALF_EXTENT:
		var z := -CITY_TURF_HALF_EXTENT + TILE_SIZE * 0.5
		while z < CITY_TURF_HALF_EXTENT:
			if _world.has_method("_is_lawn_ground_position_allowed") and bool(_world.call("_is_lawn_ground_position_allowed", x, z)):
				placements.append(Vector3(x, TURF_Y, z))
			z += TILE_SIZE
		x += TILE_SIZE
	var multimesh := _turf_batch.multimesh
	multimesh.instance_count = placements.size()
	var rng := RandomNumberGenerator.new()
	rng.seed = 48151623
	for index in range(placements.size()):
		var origin := placements[index]
		var yaw := rng.randf_range(0.0, TAU)
		var scale := rng.randf_range(0.88, 1.12)
		var basis := Basis(Vector3.UP, yaw).scaled(Vector3(scale, scale, scale))
		multimesh.set_instance_transform(index, Transform3D(basis, origin))
		var green := rng.randf_range(0.88, 1.12)
		multimesh.set_instance_color(index, Color(green, rng.randf_range(0.94, 1.08), rng.randf_range(0.82, 1.0), 1.0))
	print("[Dense3DTurf] tiles=%d tile_size=%.1fm quality=%s" % [placements.size(), TILE_SIZE, GraphicsSettingsManager.quality])


func _create_material() -> StandardMaterial3D:
	var material := StandardMaterial3D.new()
	material.albedo_color = Color("#6F9B45")
	material.vertex_color_use_as_albedo = true
	material.roughness = 1.0
	material.cull_mode = BaseMaterial3D.CULL_DISABLED
	material.shading_mode = BaseMaterial3D.SHADING_MODE_PER_PIXEL
	material.metallic = 0.0
	return material


func _create_tuft_mesh(tuft_count: int) -> ArrayMesh:
	var mesh := ArrayMesh.new()
	var surface := SurfaceTool.new()
	surface.begin(Mesh.PRIMITIVE_TRIANGLES)
	var rng := RandomNumberGenerator.new()
	rng.seed = 97531864
	var colors := [
		Color("#477A35"), Color("#56883A"), Color("#659642"),
		Color("#78A84A"), Color("#3F7132"), Color("#86AD50")
	]
	# Each tuft has three fine, tapered blades in different directions.
	# Triangle silhouettes are intentionally low-poly; the dense overlap
	# creates a continuous golf-green surface without a large texture.
	for tuft_index in range(tuft_count):
		var px := rng.randf_range(-TILE_SIZE * 0.49, TILE_SIZE * 0.49)
		var pz := rng.randf_range(-TILE_SIZE * 0.49, TILE_SIZE * 0.49)
		var height := rng.randf_range(0.075, 0.145)
		var width := rng.randf_range(0.025, 0.050)
		var tint: Color = colors[rng.randi_range(0, colors.size() - 1)]
		for blade_index in range(3):
			var angle := float(blade_index) * TAU / 3.0 + rng.randf_range(-0.34, 0.34)
			var direction := Vector3(cos(angle), 0.0, sin(angle))
			var side := Vector3(-direction.z, 0.0, direction.x)
			var lean := direction * rng.randf_range(0.025, 0.065)
			var base := Vector3(px, 0.0, pz)
			var left := base - side * width * 0.5
			var right := base + side * width * 0.5
			var tip := base + lean + Vector3(0.0, height, 0.0)
			surface.set_color(tint.darkened(rng.randf_range(0.02, 0.12)))
			surface.add_vertex(left)
			surface.set_color(tint)
			surface.add_vertex(right)
			surface.set_color(tint.lightened(rng.randf_range(0.02, 0.10)))
			surface.add_vertex(tip)
	surface.generate_normals()
	mesh = surface.commit()
	return mesh
