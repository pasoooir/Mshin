extends Node3D
class_name AuthoredNatureAssetSystem

# All 68 authored glTF models are catalogued here. Godot imports each glTF
# together with its adjacent .bin and image dependencies; source files remain
# untouched in assets/3d/glTF.
const GLTF_ROOT := "res://assets/3d/glTF/"
const TREE_MODELS: Array[String] = [
	"CommonTree_1", "CommonTree_2", "CommonTree_3", "CommonTree_4", "CommonTree_5",
	"Pine_1", "Pine_2", "Pine_3", "Pine_4", "Pine_5",
	"TwistedTree_1", "TwistedTree_2", "TwistedTree_3", "TwistedTree_4", "TwistedTree_5"
]
const DEAD_TREE_MODELS: Array[String] = [
	"DeadTree_1", "DeadTree_2", "DeadTree_3", "DeadTree_4", "DeadTree_5"
]
const SHRUB_MODELS: Array[String] = ["Bush_Common", "Bush_Common_Flowers"]
const GROUND_MODELS: Array[String] = [
	"Clover_1", "Clover_2", "Fern_1",
	"Flower_3_Group", "Flower_3_Single", "Flower_4_Group", "Flower_4_Single",
	"Grass_Common_Short", "Grass_Common_Tall", "Grass_Wispy_Short", "Grass_Wispy_Tall",
	"Mushroom_Common", "Mushroom_Laetiporus",
	"Petal_1", "Petal_2", "Petal_3", "Petal_4", "Petal_5",
	"Plant_1", "Plant_1_Big", "Plant_7", "Plant_7_Big"
]
const ROCK_MODELS: Array[String] = [
	"Pebble_Round_1", "Pebble_Round_2", "Pebble_Round_3", "Pebble_Round_4", "Pebble_Round_5",
	"Pebble_Square_1", "Pebble_Square_2", "Pebble_Square_3", "Pebble_Square_4", "Pebble_Square_5", "Pebble_Square_6",
	"RockPath_Round_Small_1", "RockPath_Round_Small_2", "RockPath_Round_Small_3",
	"RockPath_Round_Thin", "RockPath_Round_Wide",
	"RockPath_Square_Small_1", "RockPath_Square_Small_2", "RockPath_Square_Small_3",
	"RockPath_Square_Thin", "RockPath_Square_Wide",
	"Rock_Medium_1", "Rock_Medium_2", "Rock_Medium_3"
]
const CREEK_CENTER_X := 36.0
const CREEK_CLEARANCE := 7.0

var _world: Node3D
var _rng := RandomNumberGenerator.new()
var _batches_by_model: Dictionary = {}


static func get_model_catalog_paths() -> Array[String]:
	var paths: Array[String] = []
	for model_name in TREE_MODELS + DEAD_TREE_MODELS + SHRUB_MODELS + GROUND_MODELS + ROCK_MODELS:
		paths.append(GLTF_ROOT + model_name + ".gltf")
	return paths


func build(world: Node3D, quality_preset: Dictionary) -> void:
	_world = world
	_rng.seed = 20261209
	var quality := str(GraphicsSettingsManager.quality)
	var grass_count := 40000 if quality == "low" else (80000 if quality == "balanced" else 120000)
	_scatter_plot_grass(grass_count)
	_flush_model_batches()
	print("[AuthoredNature] Built %d imported 3D grass instances across active and inactive land (%s quality)" % [grass_count, quality])


func _scatter_plot_grass(target_count: int) -> void:
	# Grass is the only natural detail in this pass. It spans both owned
	# (active) and unowned (inactive) build parcels, while occupied footprints,
	# roads, sidewalks, creek and beach remain clear.
	var model_names: Array[String] = [
		"Grass_Common_Short",
		"Grass_Wispy_Short",
		"Grass_Common_Tall",
		"Grass_Wispy_Tall"
	]
	var x_min := LandExpansionManager.TERRAIN_LEFT + 2.0
	var x_max := LandExpansionManager.COASTLINE_BASE_X - 16.0
	var z_min := -LandExpansionManager.TERRAIN_HALF_DEPTH + 2.0
	var z_max := LandExpansionManager.TERRAIN_HALF_DEPTH - 2.0
	var x_span := x_max - x_min
	var z_span := z_max - z_min
	var candidate_budget := target_count * 3
	var columns := maxi(1, ceili(sqrt(float(candidate_budget) * x_span / z_span)))
	var rows := maxi(1, ceili(float(candidate_budget) / float(columns)))
	var eligible: Array[Vector2] = []
	for row in range(rows):
		for column in range(columns):
			var x := lerpf(x_min, x_max, (float(column) + _rng.randf_range(0.18, 0.82)) / float(columns))
			var z := lerpf(z_min, z_max, (float(row) + _rng.randf_range(0.18, 0.82)) / float(rows))
			if _is_plot_grass_position_allowed(x, z):
				eligible.append(Vector2(x, z))
	if eligible.is_empty():
		push_warning("[AuthoredNature] No eligible plot-grass positions were found")
		return
	var placed := mini(target_count, eligible.size())
	for index in range(placed):
		var sample_index := mini(int(floor((float(index) + 0.5) * float(eligible.size()) / float(placed))), eligible.size() - 1)
		var point: Vector2 = eligible[sample_index]
		var roll := _rng.randf()
		var model_name := "Grass_Common_Short"
		if roll >= 0.60 and roll < 0.88:
			model_name = "Grass_Wispy_Short"
		elif roll >= 0.88 and roll < 0.96:
			model_name = "Grass_Common_Tall"
		elif roll >= 0.96:
			model_name = "Grass_Wispy_Tall"
		var path := GLTF_ROOT + model_name + ".gltf"
		if not _batches_by_model.has(path):
			_batches_by_model[path] = []
			var terrain_y := float(_world.call("_terrain_height", point.x, point.y))
			var scale_value := _rng.randf_range(0.82, 1.24)
			var yaw := _rng.randf_range(0.0, TAU)
			var base := Transform3D(Basis(Vector3.UP, yaw).scaled(Vector3.ONE * scale_value), Vector3(point.x, terrain_y + 0.018, point.y))
			(_batches_by_model[path] as Array).append(base)


func _is_plot_grass_position_allowed(x: float, z: float) -> bool:
	var cell := Vector2i(floori(x / BuildManager.GRID_SIZE), floori(z / BuildManager.GRID_SIZE))
	if not LandExpansionManager.is_cell_inside_coastal_build_boundary(cell):
		return false
	if LandExpansionManager._is_reserved_highway_tile(LandExpansionManager.get_tile_for_cell(cell)):
		return false
	# Never place grass through a building footprint; a one-cell safety ring
	# keeps blades away from foundations and narrow service clearances.
	for offset_z in range(-1, 2):
		for offset_x in range(-1, 2):
			if is_instance_valid(BuildManager.building_at_cell(cell + Vector2i(offset_x, offset_z))):
				return false
	if _world.has_method("_is_permanent_highway_footprint") and bool(_world.call("_is_permanent_highway_footprint", x, z)):
		return false
	if _world.has_method("_is_city_road_footprint") and bool(_world.call("_is_city_road_footprint", x, z)):
		return false
	var creek_x := 36.0 + sin(z * 0.045) * 2.0
	if absf(x - creek_x) < 8.0:
		return false
	if x > float(_world.call("_coastline", z)) - 16.0:
		return false
	return true


func _is_position_allowed(x: float, z: float, coast_clearance: float) -> bool:
	if not _world.has_method("_is_natural_detail_position_allowed"):
		return false
	if not bool(_world.call("_is_natural_detail_position_allowed", x, z, coast_clearance)):
		return false
	# Keep the starter-city footprint visually open even before adjacent parcels
	# are purchased. Creek banks remain clear for the dedicated water/stone pass.
	if absf(x) < 29.0 and absf(z) < 29.0:
		return false
	var creek_x := CREEK_CENTER_X + sin(z * 0.045) * 2.0
	if absf(x - creek_x) < CREEK_CLEARANCE:
		return false
	return true


func _scatter_models(model_names: Array, target_count: int, coast_clearance: float, scale_range: Vector2, category: String) -> void:
	if target_count <= 0 or model_names.is_empty():
		return
	var x_min := LandExpansionManager.TERRAIN_LEFT + 2.0
	var x_max := LandExpansionManager.COASTLINE_BASE_X + 18.0
	var z_min := -LandExpansionManager.TERRAIN_HALF_DEPTH + 2.0
	var z_max := LandExpansionManager.TERRAIN_HALF_DEPTH - 2.0
	var candidate_budget := target_count * 5
	var columns := maxi(1, ceili(sqrt(float(candidate_budget) * (x_max - x_min) / (z_max - z_min))))
	var rows := maxi(1, ceili(float(candidate_budget) / float(columns)))
	var eligible: Array[Vector2] = []
	for row in range(rows):
		for column in range(columns):
			var x := lerpf(x_min, x_max, (float(column) + _rng.randf_range(0.18, 0.82)) / float(columns))
			var z := lerpf(z_min, z_max, (float(row) + _rng.randf_range(0.18, 0.82)) / float(rows))
			if _is_position_allowed(x, z, coast_clearance):
				eligible.append(Vector2(x, z))
	if eligible.is_empty():
		push_warning("[AuthoredNature] No eligible positions for category: " + category)
		return
	var placed := mini(target_count, eligible.size())
	for index in range(placed):
		var sample_index := mini(int(floor((float(index) + 0.5) * float(eligible.size()) / float(placed))), eligible.size() - 1)
		var point: Vector2 = eligible[sample_index]
		var model_name: String
		if category == "trees" and _rng.randf() < 0.05:
			model_name = DEAD_TREE_MODELS[_rng.randi_range(0, DEAD_TREE_MODELS.size() - 1)]
		else:
			model_name = str(model_names[_rng.randi_range(0, model_names.size() - 1)])
		var path := GLTF_ROOT + model_name + ".gltf"
		if not _batches_by_model.has(path):
			_batches_by_model[path] = []
		var scale_value := _rng.randf_range(scale_range.x, scale_range.y)
		var yaw := _rng.randf_range(0.0, TAU)
		var base := Transform3D(Basis(Vector3.UP, yaw).scaled(Vector3.ONE * scale_value), Vector3(point.x, 0.015, point.y))
		(_batches_by_model[path] as Array).append(base)


func _target_model_height(path: String) -> float:
	# glTF packs often mix very different authoring units and pivot conventions.
	# Normalize each imported model to a category-appropriate world height so
	# tiny flowers/grass and full-size trees remain readable in the same scene.
	var variation := float(abs(path.hash()) % 1000) / 999.0
	if path.contains("DeadTree"):
		return lerpf(4.2, 6.8, variation)
	if path.contains("Tree") or path.contains("Pine"):
		return lerpf(5.8, 9.2, variation)
	if path.contains("Bush"):
		return lerpf(1.0, 2.1, variation)
	if path.contains("Grass"):
		if path.contains("Tall"):
			return lerpf(0.28, 0.42, variation)
		return lerpf(0.08, 0.16, variation)
	if path.contains("Clover"):
		return lerpf(0.08, 0.15, variation)
	if path.contains("Fern"):
		return lerpf(0.12, 0.22, variation)
	if path.contains("Flower") or path.contains("Petal"):
		return lerpf(0.26, 0.68, variation)
	if path.contains("Plant"):
		if path.contains("Big"):
			return lerpf(0.32, 0.52, variation)
		return lerpf(0.20, 0.38, variation)
	if path.contains("Mushroom"):
		return lerpf(0.18, 0.58, variation)
	if path.contains("Pebble"):
		return lerpf(0.12, 0.42, variation)
	if path.contains("Rock"):
		return lerpf(0.35, 1.6, variation)
	return 0.8


func _flush_model_batches() -> void:
	var paths: Array = _batches_by_model.keys()
	paths.sort()
	for path_value in paths:
		var path := str(path_value)
		var transforms: Array = _batches_by_model[path]
		if transforms.is_empty():
			continue
		if not ResourceLoader.exists(path):
			push_warning("[AuthoredNature] Missing glTF source: " + path)
			continue
		var packed := load(path) as PackedScene
		if packed == null:
			push_warning("[AuthoredNature] Godot could not import glTF scene: " + path)
			continue
		var source_root := packed.instantiate()
		if source_root == null:
			continue
		if not source_root is Node3D:
			push_warning("[AuthoredNature] glTF root is not Node3D: " + path)
			source_root.free()
			continue
		# Node3D.global_transform is only valid after entering the SceneTree.
		# Keep the imported hierarchy hidden while reading its world-space part
		# transforms, then detach it before building the MultiMesh batches.
		source_root.visible = false
		add_child(source_root)
		var source_root_3d := source_root as Node3D
		var mesh_nodes: Array[Node] = []
		if source_root is MeshInstance3D:
			mesh_nodes.append(source_root)
		mesh_nodes.append_array(source_root.find_children("*", "MeshInstance3D", true, false))
		if mesh_nodes.is_empty():
			push_warning("[AuthoredNature] glTF has no MeshInstance3D: " + path)
			remove_child(source_root)
			source_root.free()
			continue
		var source_parts: Array[Dictionary] = []
		var lowest_y := INF
		var highest_y := -INF
		for mesh_node in mesh_nodes:
			var source_mesh := mesh_node as MeshInstance3D
			if source_mesh.mesh == null or not source_mesh.visible:
				continue
			var local_transform := source_root_3d.global_transform.affine_inverse() * source_mesh.global_transform
			var mesh_bounds := source_mesh.mesh.get_aabb()
			for corner_index in range(8):
				var corner := Vector3(
					mesh_bounds.position.x if (corner_index & 1) == 0 else mesh_bounds.end.x,
					mesh_bounds.position.y if (corner_index & 2) == 0 else mesh_bounds.end.y,
					mesh_bounds.position.z if (corner_index & 4) == 0 else mesh_bounds.end.z
				)
				var transformed_y := (local_transform * corner).y
				lowest_y = minf(lowest_y, transformed_y)
				highest_y = maxf(highest_y, transformed_y)
			source_parts.append({
				"mesh": source_mesh.mesh,
				"transform": local_transform,
				"material": source_mesh.material_override
			})
		remove_child(source_root)
		if source_parts.is_empty():
			source_root.free()
			continue
		var source_height := maxf(highest_y - lowest_y, 0.001)
		var target_height := _target_model_height(path)
		var model_normalization := clampf(target_height / source_height, 0.01, 100.0)
		var model_root := Node3D.new()
		model_root.name = path.get_file().get_basename()
		add_child(model_root)
		var ground_offset := -lowest_y
		for part_index in range(source_parts.size()):
			var part: Dictionary = source_parts[part_index]
			var source_mesh: Mesh = part["mesh"]
			var local_transform: Transform3D = part["transform"]
			var multimesh := MultiMesh.new()
			multimesh.transform_format = MultiMesh.TRANSFORM_3D
			multimesh.mesh = source_mesh
			multimesh.instance_count = transforms.size()
			for instance_index in range(transforms.size()):
				var placement: Transform3D = transforms[instance_index]
				placement.basis = placement.basis.scaled(Vector3.ONE * model_normalization)
				placement.origin.y += ground_offset * placement.basis.get_scale().y + 0.015
				multimesh.set_instance_transform(instance_index, placement * local_transform)
			var batch := MultiMeshInstance3D.new()
			batch.name = "MeshPart_%d" % part_index
			batch.multimesh = multimesh
			if part["material"] is Material:
				batch.material_override = part["material"]
			batch.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
			batch.gi_mode = GeometryInstance3D.GI_MODE_DISABLED
			batch.visibility_range_end = 520.0 if path.contains("Tree") or path.contains("Pine") else 300.0
			batch.visibility_range_end_margin = 28.0
			batch.visibility_range_fade_mode = GeometryInstance3D.VISIBILITY_RANGE_FADE_SELF
			model_root.add_child(batch)
		source_root.free()
