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
# Low tier keeps a small representative set resident. The complete 68-model
# catalog remains available to higher quality tiers and landmark replacements.
const LOW_TREE_MODELS: Array[String] = ["CommonTree_1", "Pine_1", "TwistedTree_1"]
const LOW_DEAD_TREE_MODELS: Array[String] = ["DeadTree_1", "DeadTree_3"]
const LOW_SHRUB_MODELS: Array[String] = ["Bush_Common"]
const LOW_GROUND_MODELS: Array[String] = [
	"Grass_Common_Short", "Grass_Common_Tall", "Fern_1",
	"Flower_3_Group", "Plant_1", "Clover_1"
]
const LOW_ROCK_MODELS: Array[String] = [
	"Pebble_Round_1", "Pebble_Square_1", "Rock_Medium_1", "RockPath_Round_Small_1"
]
const CREEK_CENTER_X := 36.0
const CREEK_CLEARANCE := 7.0
# Keep the imported nature pass close enough to the playable city to read in
# normal camera views. The western landmark campus remains entirely west of this belt;
# its own exclusion check remains as a second line of defense.
const NATURE_BELT_MIN_X := -96.0
const NATURE_BELT_MAX_X := 104.0
const NATURE_BELT_HALF_DEPTH := 160.0

var _world: Node3D
var _rng := RandomNumberGenerator.new()
var _batches_by_model: Dictionary = {}
var _loaded_model_paths: Array[String] = []
# Keep source Mesh resources alive for the lifetime of their MultiMesh batches.
# The dummy renderer otherwise may release a mesh RID before its batch is freed.
var _retained_source_meshes: Array[Mesh] = []


static func get_model_catalog_paths() -> Array[String]:
	var paths: Array[String] = []
	for model_name in TREE_MODELS + DEAD_TREE_MODELS + SHRUB_MODELS + GROUND_MODELS + ROCK_MODELS:
		paths.append(GLTF_ROOT + model_name + ".gltf")
	return paths


func build_landmark_tree_replacements(positions: Array[Vector3], landmark_models: Array[String]) -> void:
	# The landmark district owns the curated species list and passes it here.
	# This explicit path replaces only the old placeholder trees; the general
	# nature scatter continues to exclude the entire landmark district.
	_batches_by_model.clear()
	_loaded_model_paths.clear()
	var count := mini(positions.size(), landmark_models.size())
	for index in range(count):
		var path := GLTF_ROOT + landmark_models[index] + ".gltf"
		if not _batches_by_model.has(path):
			_batches_by_model[path] = []
		var scale_value := 0.88 + float(index % 3) * 0.06
		var yaw := float(index * 53 % 360) * PI / 180.0
		var position := positions[index]
		var transform := Transform3D(
			Basis(Vector3.UP, yaw).scaled(Vector3.ONE * scale_value),
			Vector3(position.x, 0.015, position.z)
		)
		(_batches_by_model[path] as Array).append(transform)
	_flush_model_batches()
	print("[AuthoredNature] Replaced landmark placeholders with %d imported GLTF trees (%d distinct models)" % [count, _loaded_model_paths.size()])


func build(world: Node3D, quality_preset: Dictionary) -> void:
	_world = world
	_batches_by_model.clear()
	_placed_positions.clear()
	_placed_position_coast_clearances.clear()
	_placed_position_categories.clear()
	_loaded_model_paths.clear()
	_rng.seed = 20261210
	var quality := str(GraphicsSettingsManager.quality)
	# Keep instance counts restrained, and avoid loading dozens of one-off GLTF
	# species on mobile/WebGL. Low uses 16 representative models; higher tiers
	# retain the complete authored catalog.
	var tree_count := 90 if quality == "low" else (160 if quality == "balanced" else 200)
	var dead_tree_count := 15 if quality == "low" else (20 if quality == "balanced" else 25)
	var shrub_count := 30 if quality == "low" else (45 if quality == "balanced" else 60)
	var ground_count := 150 if quality == "low" else (200 if quality == "balanced" else 260)
	var rock_count := 75 if quality == "low" else (115 if quality == "balanced" else 155)
	var active_tree_models: Array[String] = TREE_MODELS if quality != "low" else LOW_TREE_MODELS
	var active_dead_tree_models: Array[String] = DEAD_TREE_MODELS if quality != "low" else LOW_DEAD_TREE_MODELS
	var active_shrub_models: Array[String] = SHRUB_MODELS if quality != "low" else LOW_SHRUB_MODELS
	var active_ground_models: Array[String] = GROUND_MODELS if quality != "low" else LOW_GROUND_MODELS
	var active_rock_models: Array[String] = ROCK_MODELS if quality != "low" else LOW_ROCK_MODELS
	# Place the sparse dead-tree species before the broadleaf/conifer canopy
	# pass. Both are large props and share the global spacing ledger; placing
	# all live trees first can consume every valid 18 m dead-tree candidate,
	# leaving all five dead-tree GLTFs without instances in the production batch.
	_scatter_models(active_dead_tree_models, dead_tree_count, 20.0, Vector2(0.94, 1.16), "dead_trees")
	_scatter_models(active_tree_models, tree_count, 18.0, Vector2(1.02, 1.22), "trees")
	_scatter_models(active_shrub_models, shrub_count, 8.0, Vector2(0.96, 1.20), "shrubs")
	_scatter_models(active_ground_models, ground_count, 3.8, Vector2(0.90, 1.20), "ground")
	_scatter_models(active_rock_models, rock_count, 9.0, Vector2(0.88, 1.14), "rocks")
	_flush_model_batches()
	var target_instances := tree_count + dead_tree_count + shrub_count + ground_count + rock_count
	var placed_instances := _placed_positions.size()
	print("[AuthoredNature] Placed %d/%d restrained 3D instances; loaded %d/%d selected glTF models from the %d-model catalog (%s quality)" % [placed_instances, target_instances, _loaded_model_paths.size(), active_tree_models.size() + active_dead_tree_models.size() + active_shrub_models.size() + active_ground_models.size() + active_rock_models.size(), get_model_catalog_paths().size(), quality])


func _is_plot_grass_position_allowed(x: float, z: float, coast_clearance: float = 16.0) -> bool:
	# This is the actual scatter gate, not a test-only helper: keep every owned
	# buildable parcel and the immediate building safety buffer completely clear.
	var cell := Vector2i(floori(x / BuildManager.GRID_SIZE), floori(z / BuildManager.GRID_SIZE))
	if not LandExpansionManager.is_cell_inside_coastal_build_boundary(cell):
		return false
	if LandExpansionManager.is_cell_unlocked(cell):
		return false
	for offset_z in range(-1, 2):
		for offset_x in range(-1, 2):
			if is_instance_valid(BuildManager.building_at_cell(cell + Vector2i(offset_x, offset_z))):
				return false
	return _is_position_allowed(x, z, coast_clearance)


var _placed_positions: Array[Vector2] = []
var _placed_position_coast_clearances: Array[float] = []
var _placed_position_categories: Array[String] = []


func _minimum_spacing_for_category(category: String) -> float:
	match category:
		"trees":
			# The 13.5 m pass still left the low-quality tree tier short under
			# the production exclusion map. 12.5 m preserves visible canopy
			# separation while allowing all 90 live-tree placements to fit.
			return 12.5
		"dead_trees":
			return 18.0
		"shrubs":
			return 7.0
		"ground":
			return 3.4
		"rocks":
			return 7.5
		_:
			return 5.0


func _minimum_spacing_between_categories(category: String, previous_category: String) -> float:
	# Small stones and pebbles are ground details, not tree-sized props. A
	# single global 7.5 m radius made the final rock pass compete with every
	# clover/grass placement and left the low-quality catalog short by 5+.
	# Keep rocks clear of trunks and shrubs, but allow them to sit naturally
	# among low ground cover and closer to other small stones.
	if category == "rocks":
		match previous_category:
			"rocks":
				return 4.0
			"ground":
				return 2.2
			"shrubs":
				return 4.5
			"trees":
				return 6.5
			"dead_trees":
				return 7.0
		return _minimum_spacing_for_category(category)
	return _minimum_spacing_for_category(category)

func _is_position_allowed(x: float, z: float, coast_clearance: float) -> bool:
	if not _world.has_method("_is_natural_detail_position_allowed"):
		return false
	if not bool(_world.call("_is_natural_detail_position_allowed", x, z, coast_clearance)):
		return false
	# Recheck the live road surface contract at the placement point. The shared
	# eligibility helper also excludes roads, but this explicit guard prevents
	# future helper refactors from placing nature on planned/committed streets.
	if _world.has_method("_is_city_road_footprint") and bool(_world.call("_is_city_road_footprint", x, z)):
		return false
	# The system-built motorway landmark campus (including all three towers,
	# forecourt and landscaped perimeter) is a hard no-vegetation zone.
	if absf(x - HighwayLandmarkDistrict.DISTRICT_CENTER.x) <= HighwayLandmarkDistrict.DISTRICT_HALF_EXTENTS.x + 14.0 and absf(z - HighwayLandmarkDistrict.DISTRICT_CENTER.z) <= HighwayLandmarkDistrict.DISTRICT_HALF_EXTENTS.y + 14.0:
		return false
	# Keep the starter-city footprint visually open even before adjacent parcels
	# are purchased. Creek banks remain clear for the dedicated water/stone pass.
	if absf(x) < 29.0 and absf(z) < 29.0:
		return false
	var creek_x := CREEK_CENTER_X + sin(z * 0.045) * 2.0
	if absf(x - creek_x) < CREEK_CLEARANCE:
		return false
	return true


func _interleave_spatial_sectors(points: Array[Vector2], sector_columns: int = 4, sector_rows: int = 4) -> Array[Vector2]:
	# Round-robin across spatial sectors prevents a shuffled candidate list from
	# accidentally clustering most of the limited catalog in one camera quadrant.
	var buckets: Dictionary = {}
	var sector_order: Array[Vector2i] = []
	for row in range(sector_rows):
		for column in range(sector_columns):
			var key := Vector2i(column, row)
			sector_order.append(key)
			buckets[key] = []
	for point in points:
		var column := clampi(floori((point.x - NATURE_BELT_MIN_X) / (NATURE_BELT_MAX_X - NATURE_BELT_MIN_X) * float(sector_columns)), 0, sector_columns - 1)
		var row := clampi(floori((point.y + NATURE_BELT_HALF_DEPTH) / (NATURE_BELT_HALF_DEPTH * 2.0) * float(sector_rows)), 0, sector_rows - 1)
		(buckets[Vector2i(column, row)] as Array).append(point)
	for key in sector_order:
		(buckets[key] as Array).shuffle()
	var ordered: Array[Vector2] = []
	var max_bucket_size := 0
	for key in sector_order:
		max_bucket_size = maxi(max_bucket_size, (buckets[key] as Array).size())
	for depth in range(max_bucket_size):
		for key in sector_order:
			var bucket: Array = buckets[key]
			if depth < bucket.size():
				ordered.append(bucket[depth])
	return ordered


func _scatter_models(model_names: Array, target_count: int, coast_clearance: float, scale_range: Vector2, category: String) -> void:
	if target_count <= 0 or model_names.is_empty():
		return
	# Keep the restrained catalog around the playable city, not across the full
	# terrain. Oversample candidates so road/parcel exclusions and tree spacing
	# cannot collapse the variety into a handful of accepted points.
	var x_min := NATURE_BELT_MIN_X
	var x_max := NATURE_BELT_MAX_X
	var z_min := -NATURE_BELT_HALF_DEPTH
	var z_max := NATURE_BELT_HALF_DEPTH
	# A denser deterministic candidate lattice reduces false shortages
	# caused by sampling gaps around parcels, roads and the creek.
	var candidate_budget := target_count * 32
	var columns := maxi(1, ceili(sqrt(float(candidate_budget) * (x_max - x_min) / (z_max - z_min))))
	var rows := maxi(1, ceili(float(candidate_budget) / float(columns)))
	var eligible: Array[Vector2] = []
	for row in range(rows):
		for column in range(columns):
			var x := lerpf(x_min, x_max, (float(column) + _rng.randf_range(0.18, 0.82)) / float(columns))
			var z := lerpf(z_min, z_max, (float(row) + _rng.randf_range(0.18, 0.82)) / float(rows))
			# All candidate points pass the live parcel/building, road, creek,
			# coast and motorway-landmark exclusion checks before placement.
			if _is_plot_grass_position_allowed(x, z, coast_clearance):
				eligible.append(Vector2(x, z))
	var spatially_ordered := _interleave_spatial_sectors(eligible)
	if spatially_ordered.is_empty():
		push_warning("[AuthoredNature] No eligible positions for category: " + category)
		return
	var placed := 0
	var spacing_rejections: Dictionary = {}
	for point in spatially_ordered:
		if placed >= target_count:
			break
		var spaced := true
		for previous_index in range(_placed_positions.size()):
			var previous: Vector2 = _placed_positions[previous_index]
			var previous_category := _placed_position_categories[previous_index]
			var minimum_spacing := _minimum_spacing_between_categories(category, previous_category)
			if point.distance_to(previous) < minimum_spacing:
				spacing_rejections[previous_category] = int(spacing_rejections.get(previous_category, 0)) + 1
				spaced = false
				break
		if not spaced:
			continue
		# Model round-robin is intentional: every imported species is placed
		# once before any species repeats at higher quality settings.
		var model_name := str(model_names[placed % model_names.size()])
		var path := GLTF_ROOT + model_name + ".gltf"
		if not _batches_by_model.has(path):
			_batches_by_model[path] = []
		var scale_value := _rng.randf_range(scale_range.x, scale_range.y)
		var yaw := _rng.randf_range(0.0, TAU)
		var base := Transform3D(Basis(Vector3.UP, yaw).scaled(Vector3.ONE * scale_value), Vector3(point.x, 0.015, point.y))
		(_batches_by_model[path] as Array).append(base)
		_placed_positions.append(point)
		_placed_position_coast_clearances.append(coast_clearance)
		_placed_position_categories.append(category)
		placed += 1
	if placed < target_count:
		push_warning("[AuthoredNature] %s placed %d/%d instances after spacing and exclusion rules; spacing rejections by prior category: %s" % [category, placed, target_count, str(spacing_rejections)])


func _target_model_height(path: String) -> float:
	# Explicit species tiers preserve a readable real-world size hierarchy.
	# The small deterministic variation prevents catalog assets from looking
	# mechanically identical without allowing one class to overlap another.
	var model_name := path.get_file().get_basename()
	var variation := float(abs(model_name.hash()) % 1000) / 999.0
	if model_name.begins_with("Pine_"):
		return lerpf(9.5, 11.5, variation)
	if model_name.begins_with("CommonTree_"):
		return lerpf(7.2, 9.0, variation)
	if model_name.begins_with("TwistedTree_"):
		return lerpf(5.8, 7.5, variation)
	if model_name.begins_with("DeadTree_"):
		return lerpf(5.5, 7.2, variation)
	if model_name == "Bush_Common_Flowers":
		return lerpf(0.75, 1.15, variation)
	if model_name == "Bush_Common":
		return lerpf(1.15, 1.65, variation)
	if model_name.begins_with("Grass_"):
		return lerpf(0.65, 0.95, variation) if model_name.contains("Tall") else lerpf(0.38, 0.58, variation)
	if model_name.begins_with("Clover_"):
		return lerpf(0.10, 0.18, variation)
	if model_name.begins_with("Fern_"):
		return lerpf(0.28, 0.55, variation)
	if model_name.begins_with("Flower_"):
		return lerpf(0.30, 0.62, variation) if model_name.contains("Group") else lerpf(0.20, 0.42, variation)
	if model_name.begins_with("Petal_"):
		return lerpf(0.06, 0.12, variation)
	if model_name.begins_with("Plant_"):
		return lerpf(0.65, 0.95, variation) if model_name.contains("Big") else lerpf(0.35, 0.65, variation)
	if model_name.begins_with("Mushroom_"):
		return lerpf(0.12, 0.42, variation)
	if model_name.begins_with("Pebble_"):
		return lerpf(0.08, 0.22, variation)
	if model_name.begins_with("RockPath_"):
		return lerpf(0.10, 0.32, variation)
	if model_name.begins_with("Rock_Medium_"):
		return lerpf(0.35, 1.10, variation)
	return 0.8


static func _build_model_normalization_transform(source_lowest_y: float, model_normalization: float) -> Transform3D:
	# Apply normalization and ground-pivot correction in source-model space,
	# before the imported node hierarchy transforms. This keeps every mesh part
	# aligned to the same ground plane even when the glTF uses nested pivots.
	return Transform3D(
		Basis.IDENTITY.scaled(Vector3.ONE * model_normalization),
		Vector3(0.0, -source_lowest_y * model_normalization, 0.0)
	)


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
		_loaded_model_paths.append(path)
		var normalized_source_transform := _build_model_normalization_transform(lowest_y, model_normalization)
		for part_index in range(source_parts.size()):
			var part: Dictionary = source_parts[part_index]
			var source_mesh: Mesh = part["mesh"]
			if not _retained_source_meshes.has(source_mesh):
				_retained_source_meshes.append(source_mesh)
			var local_transform: Transform3D = part["transform"]
			var multimesh := MultiMesh.new()
			multimesh.transform_format = MultiMesh.TRANSFORM_3D
			multimesh.mesh = source_mesh
			multimesh.instance_count = transforms.size()
			for instance_index in range(transforms.size()):
				var placement: Transform3D = transforms[instance_index]
				# The placement keeps only its authored per-instance variation;
				# source normalization is applied exactly once in model space.
				placement.origin.y += 0.015
				multimesh.set_instance_transform(instance_index, placement * normalized_source_transform * local_transform)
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
