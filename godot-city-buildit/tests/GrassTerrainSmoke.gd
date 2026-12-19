extends SceneTree

func _initialize() -> void:
  var packed := load("res://assets/models/environment/grass_patch/grass_terrain.glb") as PackedScene
  if packed == null:
    push_error("[GrassTerrainSmoke] Optimized GLB did not import")
    quit(1)
    return
  var scene := packed.instantiate()
  var mesh_nodes := scene.find_children("*", "MeshInstance3D", true, false)
  if scene is MeshInstance3D:
    mesh_nodes.push_front(scene)
  if mesh_nodes.size() != 1:
    push_error("[GrassTerrainSmoke] Expected one merged mesh node, found %d" % mesh_nodes.size())
    scene.free()
    quit(1)
    return
  var mesh_instance := mesh_nodes[0] as MeshInstance3D
  if mesh_instance.mesh == null or mesh_instance.mesh.get_surface_count() != 1:
    push_error("[GrassTerrainSmoke] Expected one mesh surface")
    scene.free()
    quit(1)
    return
  var imported_material := mesh_instance.mesh.surface_get_material(0) as StandardMaterial3D
  if imported_material == null or imported_material.albedo_texture != null:
    push_error("[GrassTerrainSmoke] Grass material must use the optimized natural-green base color, not the unrelated atlas texture")
    scene.free()
    quit(1)
    return
  scene.free()
  var builder_script := load("res://scripts/world/GrassTerrain.gd") as Script
  if builder_script == null or not builder_script.can_instantiate():
    push_error("[GrassTerrainSmoke] GrassTerrain builder script failed to load")
    quit(1)
    return
  var root := Node3D.new()
  get_root().add_child(root)
  var builder := builder_script.new() as Node3D
  root.add_child(builder)
  if not builder.build(-420.0, 320.0, Callable(self, "_test_coastline"), Callable(self, "_test_exclusion"), "low"):
    push_error("[GrassTerrainSmoke] Terrain builder could not create the MultiMesh")
    root.free()
    quit(1)
    return
  var grass_instances := builder.get_node_or_null("GrassInstances") as MultiMeshInstance3D
  if grass_instances == null or grass_instances.multimesh == null or grass_instances.multimesh.instance_count < 5000 or grass_instances.multimesh.instance_count >= 5360:
    push_error("[GrassTerrainSmoke] Expected terrain-wide GPU instancing, found fewer than 5,000 clusters")
    root.free()
    quit(1)
    return
  builder.call("_on_quality_changed", "high", {})
  if not is_equal_approx(grass_instances.visibility_range_end, 1500.0):
    push_error("[GrassTerrainSmoke] High quality preset did not update grass visibility")
    root.free()
    quit(1)
    return
  root.free()
  print("[GrassTerrainSmoke] PASS")
  quit(0)


func _test_coastline(_z: float) -> float:
  return 110.0

# Re-run the import smoke test after the 8 m cluster was regenerated.

# Validate the current regenerated 8 m grass-cluster asset.


func _test_exclusion(x: float, z: float) -> bool:
  return absf(x) < 10.0 and absf(z) < 10.0

# Revalidate after the world-transform-baked grass GLB was regenerated.

# Validate the latest optimized GLB after its 8 m runtime bounds check passed.
