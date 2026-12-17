extends Node

const BuildingScript = preload("res://scripts/buildings/Building.gd")
const PUBLIC_TYPES := [
	"performing_arts_hall",
	"park_small",
	"public_plaza",
	"botanical_garden"
]
const GRID_SIZE_METERS := 1.7
const PLOT_OVERHANG_TOLERANCE := 0.65


func _ready() -> void:
	var previous_mesh_counts: Dictionary = {}
	for stage in range(1, 7):
		for type_variant in PUBLIC_TYPES:
			var type_id := str(type_variant)
			var definition: Dictionary = BuildManager.building_types.get(type_id, {})
			if definition.is_empty():
				_fail("Missing public architecture catalog entry: " + type_id)
				return
			var footprint: Vector2i = definition.get("size", Vector2i.ZERO)
			if footprint.x <= 0 or footprint.y <= 0:
				_fail("Invalid occupied footprint for " + type_id)
				return
			var width := float(footprint.x) * GRID_SIZE_METERS
			var depth := float(footprint.y) * GRID_SIZE_METERS
			var probe = BuildingScript.new()
			probe.building_type = type_id
			probe.definition = definition
			probe.upgrade_stage = stage
			probe.mesh_root = Node3D.new()
			if str(definition.get("category", "")) == "specialization":
				probe._build_cultural_identity(width, depth, 2.45 + float(stage - 1) * 0.18, definition.get("color", Color.WHITE), stage)
			elif str(definition.get("category", "")) == "park":
				probe._build_park(width, depth, definition.get("color", Color.WHITE), stage)
			else:
				probe.mesh_root.free()
				probe.free()
				_fail("Unsupported public architecture category: " + type_id)
				return

			var mesh_nodes: Array[Node] = probe.mesh_root.find_children("*", "MeshInstance3D", true, false)
			var expected_specimen_canopies := 0
			if type_id == "botanical_garden" or type_id == "public_plaza":
				expected_specimen_canopies = 8
			elif type_id == "park_small":
				expected_specimen_canopies = 4
			if expected_specimen_canopies > 0:
				var specimen_canopy_count := 0
				for mesh_variant in mesh_nodes:
					if str(mesh_variant.name).begins_with("ParkSpecimenCanopy_%s_" % type_id):
						specimen_canopy_count += 1
				if specimen_canopy_count != expected_specimen_canopies:
					probe.mesh_root.free()
					probe.free()
					_fail("%s specimen tree canopy count mismatch: expected=%d actual=%d" % [type_id, expected_specimen_canopies, specimen_canopy_count])
					return
			if type_id == "park_small" or type_id == "botanical_garden":
				var expected_shrubs := 24 if type_id == "park_small" else 48
				var expected_grass := 36 if type_id == "park_small" else 72
				var shrub_batch := probe.mesh_root.get_node_or_null("ParkUnderstoryShrubs") as MultiMeshInstance3D
				var grass_batch := probe.mesh_root.get_node_or_null("ParkUnderstoryWildGrass") as MultiMeshInstance3D
				if shrub_batch == null or grass_batch == null or shrub_batch.multimesh == null or grass_batch.multimesh == null:
					probe.mesh_root.free()
					probe.free()
					_fail("%s must render batched shrub and wild-grass understory" % type_id)
					return
				if shrub_batch.multimesh.instance_count != expected_shrubs or grass_batch.multimesh.instance_count != expected_grass:
					probe.mesh_root.free()
					probe.free()
					_fail("%s understory density mismatch: shrubs=%d/%d grass=%d/%d" % [type_id, shrub_batch.multimesh.instance_count, expected_shrubs, grass_batch.multimesh.instance_count, expected_grass])
					return
				for batch in [shrub_batch, grass_batch]:
					if int(batch.get("cast_shadow")) != int(GeometryInstance3D.SHADOW_CASTING_SETTING_OFF):
						probe.mesh_root.free()
						probe.free()
						_fail("%s understory batches must not cast individual shadows" % type_id)
						return
					var transforms: Array = batch.get_meta("vegetation_transforms", [])
					if transforms.size() != batch.multimesh.instance_count:
						probe.mesh_root.free()
						probe.free()
						_fail("%s vegetation placement metadata must match its MultiMesh instances" % type_id)
						return
					for transform_variant in transforms:
						var local_position: Vector3 = transform_variant.origin
						if absf(local_position.x) > width * 0.5 + PLOT_OVERHANG_TOLERANCE or absf(local_position.z) > depth * 0.5 + PLOT_OVERHANG_TOLERANCE:
							probe.mesh_root.free()
							probe.free()
							_fail("%s understory escaped its buildable park footprint" % type_id)
							return
			if mesh_nodes.is_empty():
				probe.mesh_root.free()
				probe.free()
				_fail("No renderer-backed mesh geometry: %s stage %d" % [type_id, stage])
				return
			var bounds := AABB()
			var has_bounds := false
			for mesh_variant in mesh_nodes:
				var mesh_instance := mesh_variant as MeshInstance3D
				if mesh_instance == null or mesh_instance.mesh == null:
					continue
				var mesh_bounds: AABB = mesh_instance.transform * mesh_instance.mesh.get_aabb()
				bounds = mesh_bounds if not has_bounds else bounds.merge(mesh_bounds)
				has_bounds = true
			if not has_bounds:
				probe.mesh_root.free()
				probe.free()
				_fail("Generated meshes have no measurable bounds: %s stage %d" % [type_id, stage])
				return
			var fits_plot := (
				bounds.position.x >= -width * 0.5 - PLOT_OVERHANG_TOLERANCE
				and bounds.end.x <= width * 0.5 + PLOT_OVERHANG_TOLERANCE
				and bounds.position.z >= -depth * 0.5 - PLOT_OVERHANG_TOLERANCE
				and bounds.end.z <= depth * 0.5 + PLOT_OVERHANG_TOLERANCE
			)
			if not fits_plot:
				probe.mesh_root.free()
				probe.free()
				_fail("Plot overflow: %s stage %d bounds=%s footprint=%sx%s" % [type_id, stage, str(bounds), str(width), str(depth)])
				return
			var previous_count := int(previous_mesh_counts.get(type_id, 0))
			if stage > 1 and mesh_nodes.size() <= previous_count:
				probe.mesh_root.free()
				probe.free()
				_fail("Upgrade stage did not add structural geometry: %s stage %d" % [type_id, stage])
				return
			previous_mesh_counts[type_id] = mesh_nodes.size()
			probe.mesh_root.free()
			probe.free()
	print("[PublicArchitectureVisualSmoke] PASS — 18 rendered stage/type combinations fit their catalog plots.")
	get_tree().quit(0)


func _fail(message: String) -> void:
	push_error("[PublicArchitectureVisualSmoke] " + message)
	get_tree().quit(1)
