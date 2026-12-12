extends Node3D
class_name LawnGroundCover

# A single authored GLB patch is reused as instanced geometry. The imported
# mesh stays resident once; spatially chunked MultiMeshes keep culling local.
const LAWN_PATCH_SCENE: PackedScene = preload("res://assets/3d/glTF/land/lawn-patch.glb")
const TILE_SIZE := 5.0
const TILE_OVERLAP := 1.035
const COVERAGE_MIN_X := -420.0
const COVERAGE_MAX_X := 112.0
const COVERAGE_HALF_DEPTH := 320.0
const CHUNK_SIZE := 64.0
const CHUNK_AABB_MARGIN := TILE_SIZE * 2.0
const SURFACE_LIFT := 0.022

var _retained_meshes: Array[Mesh] = []


static func get_chunk_culling_aabb(chunk_key: Vector2i, source_height: float = 0.0) -> AABB:
	# MultiMesh culling is all-or-nothing. Bound each 64 m spatial chunk
	# independently instead of assigning one enormous world-wide rectangle.
	# The margin includes the 5 m patch footprint and overlap at chunk edges.
	return AABB(
		Vector3(
			float(chunk_key.x) * CHUNK_SIZE - CHUNK_AABB_MARGIN,
			-10.0,
			float(chunk_key.y) * CHUNK_SIZE - CHUNK_AABB_MARGIN
		),
		Vector3(
			CHUNK_SIZE + CHUNK_AABB_MARGIN * 2.0,
			maxf(20.0, source_height + 20.0),
			CHUNK_SIZE + CHUNK_AABB_MARGIN * 2.0
		)
	)


func build(world: Node3D) -> void:
	if world == null or not world.has_method("_is_natural_detail_position_allowed"):
		push_warning("[LawnGroundCover] World placement contract is unavailable")
		return
	var source_root := LAWN_PATCH_SCENE.instantiate()
	if source_root == null or not source_root is Node3D:
		push_warning("[LawnGroundCover] Could not instantiate lawn-patch.glb")
		if is_instance_valid(source_root):
			source_root.free()
		return
	source_root.visible = false
	add_child(source_root)
	var root_3d := source_root as Node3D
	var mesh_nodes: Array[Node] = []
	if source_root is MeshInstance3D:
		mesh_nodes.append(source_root)
	mesh_nodes.append_array(source_root.find_children("*", "MeshInstance3D", true, false))
	var parts: Array[Dictionary] = []
	var bounds_min := Vector3(INF, INF, INF)
	var bounds_max := Vector3(-INF, -INF, -INF)
	for node in mesh_nodes:
		var mesh_instance := node as MeshInstance3D
		if mesh_instance == null or mesh_instance.mesh == null:
			continue
		var local_transform := root_3d.global_transform.affine_inverse() * mesh_instance.global_transform
		var mesh_bounds := mesh_instance.mesh.get_aabb()
		for corner_index in range(8):
			var corner := Vector3(
				mesh_bounds.position.x if (corner_index & 1) == 0 else mesh_bounds.end.x,
				mesh_bounds.position.y if (corner_index & 2) == 0 else mesh_bounds.end.y,
				mesh_bounds.position.z if (corner_index & 4) == 0 else mesh_bounds.end.z
			)
			var point := local_transform * corner
			bounds_min = bounds_min.min(point)
			bounds_max = bounds_max.max(point)
		parts.append({
			"mesh": mesh_instance.mesh,
			"transform": local_transform,
			"material": mesh_instance.material_override
		})
	if parts.is_empty():
		push_error("[LawnGroundCover] lawn-patch.glb imported, but no MeshInstance3D with a valid Mesh was collected")
		remove_child(source_root)
		source_root.free()
		return
	print("[LawnGroundCover] Collected %d renderable GLB mesh parts from %s" % [parts.size(), str(source_root.get_class())])
	var source_size := bounds_max - bounds_min
	if source_size.x <= 0.001 or source_size.z <= 0.001:
		push_warning("[LawnGroundCover] lawn-patch.glb has invalid horizontal bounds: %s" % str(source_size))
		remove_child(source_root)
		source_root.free()
		return

	# Fit the authored patch to a regular, slightly overlapping 5 m grid.
	# Centering its source bounds prevents an off-origin Blender pivot from
	# creating cracks between adjacent instances.
	var normalize := Transform3D(
		Basis.IDENTITY.scaled(Vector3(TILE_SIZE * TILE_OVERLAP / source_size.x, 1.0, TILE_SIZE * TILE_OVERLAP / source_size.z)),
		Vector3(-((bounds_min.x + bounds_max.x) * 0.5) * TILE_SIZE * TILE_OVERLAP / source_size.x, -bounds_min.y, -((bounds_min.z + bounds_max.z) * 0.5) * TILE_SIZE * TILE_OVERLAP / source_size.z)
	)
	var placements_by_chunk: Dictionary = {}
	var row_index := 0
	for z in range(-int(COVERAGE_HALF_DEPTH), int(COVERAGE_HALF_DEPTH), int(TILE_SIZE)):
		var column_index := 0
		for x in range(int(COVERAGE_MIN_X), int(COVERAGE_MAX_X), int(TILE_SIZE)):
			var sample_x := float(x) + TILE_SIZE * 0.5
			var sample_z := float(z) + TILE_SIZE * 0.5
			# Reuse the game's live exclusion contract: owned/buildable parcels,
			# building buffers, roads, highway, beach and coastline stay clear.
			if _is_tile_allowed(world, sample_x, sample_z):
				var yaw := PI if ((row_index + column_index) & 1) == 1 else 0.0
				var placement := Transform3D(Basis(Vector3.UP, yaw), Vector3(sample_x, SURFACE_LIFT, sample_z))
				var chunk_key := Vector2i(floori(sample_x / CHUNK_SIZE), floori(sample_z / CHUNK_SIZE))
				if not placements_by_chunk.has(chunk_key):
					placements_by_chunk[chunk_key] = []
				var chunk_placements: Array = placements_by_chunk[chunk_key]
				chunk_placements.append(placement * normalize)
			column_index += 1
		row_index += 1
		# The eligibility contract performs parcel, road-surface and coastline checks.
		# Yield during this large scan so WebGL's main thread can keep servicing
		# input, browser bridge messages and rendering instead of freezing the page.
		if row_index % 2 == 0:
			await get_tree().process_frame
	if placements_by_chunk.is_empty():
		push_warning("[LawnGroundCover] No playable city ground tiles were found")
		remove_child(source_root)
		source_root.free()
		return

	var chunk_count := 0
	var total_instance_count := 0
	for part_index in range(parts.size()):
		var part: Dictionary = parts[part_index]
		var source_mesh: Mesh = part["mesh"]
		_retained_meshes.append(source_mesh)
		var local_transform: Transform3D = part["transform"]
		for chunk_key_value in placements_by_chunk.keys():
			var chunk_key: Vector2i = chunk_key_value
			var chunk_placements: Array = placements_by_chunk[chunk_key]
			if chunk_placements.is_empty():
				continue
			var multimesh := MultiMesh.new()
			multimesh.transform_format = MultiMesh.TRANSFORM_3D
			multimesh.mesh = source_mesh
			multimesh.instance_count = chunk_placements.size()
			for instance_index in range(chunk_placements.size()):
				multimesh.set_instance_transform(instance_index, chunk_placements[instance_index] * local_transform)
			# The renderer sees only this chunk's local bounds. A single global
			# MultiMesh can be culled as one object and has no per-instance
			# frustum culling; spatial chunks are the robust fallback on WebGL.
			multimesh.custom_aabb = get_chunk_culling_aabb(chunk_key, source_size.y)
			var batch := MultiMeshInstance3D.new()
			batch.name = "LawnPatchPart_%d_Chunk_%d_%d" % [part_index, chunk_key.x, chunk_key.y]
			batch.multimesh = multimesh
			if part["material"] is Material:
				batch.material_override = part["material"]
			batch.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
			batch.gi_mode = GeometryInstance3D.GI_MODE_DISABLED
			add_child(batch)
			chunk_count += 1
			total_instance_count += chunk_placements.size()
	remove_child(source_root)
	source_root.free()
	print("[LawnGroundCover] Instanced %d authored lawn patches in %d spatial chunks across eligible inactive terrain" % [total_instance_count, chunk_count])


func _is_tile_allowed(world: Node3D, center_x: float, center_z: float) -> bool:
	# Test the tile center and all four corners so overlap never spills onto a
	# road, owned parcel, building buffer, beach or coastline exclusion.
	var half_tile := TILE_SIZE * 0.5
	# The center check includes the expensive road/sidewalk footprint lookup.
	# Corner checks only verify the coastal playable boundary; the center's
	# one-cell road safety margin already protects the full 5 m patch footprint.
	if not bool(world.call("_is_lawn_ground_position_allowed", center_x, center_z)):
		return false
	for offset in [
		Vector2(-half_tile, -half_tile),
		Vector2(half_tile, -half_tile),
		Vector2(-half_tile, half_tile),
		Vector2(half_tile, half_tile)
	]:
		if not bool(world.call(
			"_is_lawn_ground_boundary_position_allowed",
			center_x + offset.x,
			center_z + offset.y
		)):
			return false
	return true
