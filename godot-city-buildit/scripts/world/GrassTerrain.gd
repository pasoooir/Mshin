extends Node3D
## Builds a single GPU-instanced grass layer from the optimized source model.
## The source Soil plane is removed during optimization; existing terrain,
## roads, plots, buildings, beach and water remain the authoritative surfaces.

const GRASS_MODEL_PATH := "res://assets/models/environment/grass_patch/grass_terrain.glb"

var surface_material: StandardMaterial3D


func build(terrain_left: float, half_depth: float, coastline: Callable, quality: String) -> bool:
  var packed := load(GRASS_MODEL_PATH) as PackedScene
  if packed == null:
    push_warning("[GrassTerrain] Optimized grass model is not imported: " + GRASS_MODEL_PATH)
    return false

  var source := packed.instantiate()
  var mesh_nodes := source.find_children("*", "MeshInstance3D", true, false)
  if source is MeshInstance3D:
    mesh_nodes.push_front(source)
  if mesh_nodes.size() != 1:
    source.free()
    push_warning("[GrassTerrain] Expected one merged MeshInstance3D, found %d" % mesh_nodes.size())
    return false

  var source_instance := mesh_nodes[0] as MeshInstance3D
  if source_instance.mesh == null or source_instance.mesh.get_surface_count() != 1:
    source.free()
    push_warning("[GrassTerrain] Optimized grass mesh must contain exactly one material surface")
    return false

  var grass_mesh := source_instance.mesh.duplicate() as ArrayMesh
  var imported_material := grass_mesh.surface_get_material(0) as StandardMaterial3D
  if imported_material == null:
    source.free()
    push_warning("[GrassTerrain] Grass material was not imported as StandardMaterial3D")
    return false

  surface_material = imported_material.duplicate() as StandardMaterial3D
  surface_material.resource_name = "MshinGrassSurface"
  surface_material.albedo_color = Color.WHITE
  surface_material.roughness = 0.92
  surface_material.metallic = 0.0
  surface_material.cull_mode = BaseMaterial3D.CULL_DISABLED
  surface_material.texture_filter = BaseMaterial3D.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS
  grass_mesh.surface_set_material(0, surface_material)

  var source_transform := source_instance.transform
  var bounds := grass_mesh.get_aabb().transformed(source_transform)
  source.free()
  if bounds.size.x < 10.0 or bounds.size.z < 10.0:
    push_warning("[GrassTerrain] Source grass bounds are unexpectedly small: %s" % str(bounds.size))
    return false

  var columns := 3
  var rows := 4
  var patch_width := bounds.size.x
  var patch_depth := bounds.size.z
  var first_z := -half_depth + patch_depth * 0.5
  var last_z := half_depth - patch_depth * 0.5
  var z_step := (last_z - first_z) / float(maxi(rows - 1, 1))

  var multimesh := MultiMesh.new()
  multimesh.transform_format = MultiMesh.TRANSFORM_3D
  multimesh.mesh = grass_mesh
  multimesh.instance_count = columns * rows

  var instance_index := 0
  for row in range(rows):
    var center_z := first_z + z_step * float(row)
    var coast_x := float(coastline.call(center_z))
    var first_x := terrain_left + patch_width * 0.5
    var last_x := coast_x - patch_width * 0.5
    for column in range(columns):
      var center_x := lerpf(first_x, last_x, float(column) / float(maxi(columns - 1, 1)))
      var target_center := Vector3(center_x, 0.025 + bounds.size.y * 0.5, center_z)
      var transform := Transform3D(Basis.IDENTITY, target_center - bounds.get_center()) * source_transform
      multimesh.set_instance_transform(instance_index, transform)
      instance_index += 1

  var grass := MultiMeshInstance3D.new()
  grass.name = "GrassInstances"
  grass.multimesh = multimesh
  grass.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
  grass.gi_mode = GeometryInstance3D.GI_MODE_DISABLED
  grass.extra_cull_margin = 24.0
  match quality:
    "low":
      grass.visibility_range_end = 420.0
    "high":
      grass.visibility_range_end = 1000.0
    _:
      grass.visibility_range_end = 720.0
  add_child(grass)
  print("[GrassTerrain] Ready: %d instances, %d vertices, bounds=%s" % [
    multimesh.instance_count,
    grass_mesh.surface_get_array_len(0),
    str(bounds.size)
  ])
  return true
