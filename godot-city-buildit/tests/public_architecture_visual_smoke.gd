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
			# Vegetation is intentionally absent from every public-building stage.
			# Guard against regressions without requiring the removed trees or understory.
			for child_variant in probe.mesh_root.find_children("*", "", true, false):
				var child_name := str(child_variant.name)
				if child_name.begins_with("ParkSpecimenCanopy_") or child_name in ["ParkUnderstoryShrubs", "ParkUnderstoryWildGrass"]:
					probe.mesh_root.free()
					probe.free()
					_fail("%s unexpectedly generated removed vegetation node: %s" % [type_id, child_name])
					return
				if child_variant is MultiMeshInstance3D:
					probe.mesh_root.free()
					probe.free()
					_fail("%s unexpectedly generated a vegetation MultiMesh: %s" % [type_id, child_name])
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
