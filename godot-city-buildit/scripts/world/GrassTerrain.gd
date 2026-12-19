extends Node3D
## GPU-instanced grass clusters generated from the supplied GLTF model.
## The source Soil plane is removed; all existing world surfaces remain authoritative.

const GRASS_MODEL_PATH := "res://assets/models/environment/grass_patch/grass_terrain.glb"

var surface_material: StandardMaterial3D
var _grass_instance: MultiMeshInstance3D


func _ready() -> void:
  if not GraphicsSettingsManager.quality_changed.is_connected(_on_quality_changed):
    GraphicsSettingsManager.quality_changed.connect(_on_quality_changed)


func _exit_tree() -> void:
  if GraphicsSettingsManager.quality_changed.is_connected(_on_quality_changed):
    GraphicsSettingsManager.quality_changed.disconnect(_on_quality_changed)


func build(terrain_left: float, half_depth: float, coastline: Callable, excluded: Callable, quality: String) -> bool:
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
    push_warning("[GrassTerrain] Optimized grass cluster must contain one material surface")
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

  var local_bounds: AABB = grass_mesh.get_aabb()
  if local_bounds.size.x <= 0.0 or local_bounds.size.y <= 0.0 or local_bounds.size.z <= 0.0:
    source.free()
    push_warning("[GrassTerrain] Optimized grass mesh has invalid source bounds")
    return false
  # The source GLTF stores model units at a very small, nonuniform scale.
  # Normalize the 2 m source patch to an 8 m terrain cluster and raise its
  # short source blades to a visible 0.65 m grass height.
  var source_scale := Vector3(
    8.0 / local_bounds.size.x,
    0.65 / local_bounds.size.y,
    8.0 / local_bounds.size.z
  )
  var source_transform := Transform3D(Basis.IDENTITY.scaled(source_scale), Vector3.ZERO)
  var bounds: AABB = _transformed_aabb(local_bounds, source_transform)
  source.free()
  if bounds.size.x < 6.0 or bounds.size.z < 6.0 or bounds.size.x > 10.0 or bounds.size.z > 10.0:
    push_warning("[GrassTerrain] Expected an 8 m grass cluster, received bounds %s" % str(bounds.size))
    return false

  var rows := maxi(1, ceili((half_depth * 2.0) / bounds.size.z))
  var cell_depth := (half_depth * 2.0) / float(rows)
  var row_coastlines: Array[float] = []
  var max_land_width := 0.0
  for row in range(rows):
    var z0 := -half_depth + float(row) * cell_depth
    var z1 := z0 + cell_depth
    var center_z := (z0 + z1) * 0.5
    var coast_x := minf(float(coastline.call(z0)), minf(float(coastline.call(center_z)), float(coastline.call(z1))))
    row_coastlines.append(coast_x)
    max_land_width = maxf(max_land_width, coast_x - terrain_left)
  var columns := maxi(1, ceili(max_land_width / bounds.size.x))

  var transforms: Array[Transform3D] = []
  var exclusion_samples := [
    Vector2.ZERO,
    Vector2(-0.44, -0.44),
    Vector2(-0.44, 0.44),
    Vector2(0.44, -0.44),
    Vector2(0.44, 0.44)
  ]
  for row in range(rows):
    var center_z := -half_depth + (float(row) + 0.5) * cell_depth
    var coast_x := row_coastlines[row]
    var cell_width := (coast_x - terrain_left) / float(columns)
    var scale_x := cell_width / bounds.size.x
    var scale_z := cell_depth / bounds.size.z
    var basis := Basis.IDENTITY.scaled(Vector3(scale_x, 1.0, scale_z)) * source_transform.basis
    for column in range(columns):
      var center_x := terrain_left + (float(column) + 0.5) * cell_width
      var is_excluded := false
      if excluded.is_valid():
        for sample: Vector2 in exclusion_samples:
          var sample_x: float = center_x + sample.x * cell_width
          var sample_z: float = center_z + sample.y * cell_depth
          if bool(excluded.call(sample_x, sample_z)):
            is_excluded = true
            break
      if is_excluded:
        continue
      var target_center := Vector3(center_x, 0.025 + bounds.size.y * 0.5, center_z)
      var origin := target_center - basis * local_bounds.get_center()
      transforms.append(Transform3D(basis, origin))

  if transforms.is_empty():
    push_warning("[GrassTerrain] All candidate clusters were excluded; no grass was created")
    return false

  var multimesh := MultiMesh.new()
  multimesh.transform_format = MultiMesh.TRANSFORM_3D
  multimesh.mesh = grass_mesh
  multimesh.instance_count = transforms.size()
  for index in range(transforms.size()):
    multimesh.set_instance_transform(index, transforms[index])

  _grass_instance = MultiMeshInstance3D.new()
  _grass_instance.name = "GrassInstances"
  _grass_instance.multimesh = multimesh
  _grass_instance.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
  _grass_instance.gi_mode = GeometryInstance3D.GI_MODE_DISABLED
  _grass_instance.extra_cull_margin = 24.0
  add_child(_grass_instance)
  _apply_quality(quality)
  print("[GrassTerrain] Ready: %d clusters from %d candidates, %d vertices, cluster=%s" % [
    multimesh.instance_count,
    columns * rows,
    grass_mesh.surface_get_array_len(0),
    str(bounds.size)
  ])
  return true


func _transformed_aabb(source_bounds: AABB, transform: Transform3D) -> AABB:
  var first_corner := transform * source_bounds.position
  var result := AABB(first_corner, Vector3.ZERO)
  for corner_index in range(8):
    var corner := source_bounds.position + Vector3(
      source_bounds.size.x if (corner_index & 1) != 0 else 0.0,
      source_bounds.size.y if (corner_index & 2) != 0 else 0.0,
      source_bounds.size.z if (corner_index & 4) != 0 else 0.0
    )
    result = result.expand(transform * corner)
  return result


func _on_quality_changed(quality: String, _settings: Dictionary) -> void:
  _apply_quality(quality)


func _apply_quality(quality: String) -> void:
  if not is_instance_valid(_grass_instance):
    return
  match quality:
    "low":
      _grass_instance.visibility_range_end = 650.0
    "high":
      _grass_instance.visibility_range_end = 1500.0
    _:
      _grass_instance.visibility_range_end = 1000.0
