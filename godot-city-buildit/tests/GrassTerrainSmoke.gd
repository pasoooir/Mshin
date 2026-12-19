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
  var bounds := mesh_instance.mesh.get_aabb()
  if bounds.size.x < 6.0 or bounds.size.z < 6.0 or bounds.size.x > 10.0 or bounds.size.z > 10.0 or bounds.size.y <= 0.0:
    push_error("[GrassTerrainSmoke] Invalid 8 m grass cluster bounds: %s" % str(bounds.size))
    scene.free()
    quit(1)
    return
  scene.free()
  var builder_script := load("res://scripts/world/GrassTerrain.gd") as Script
  if builder_script == null or not builder_script.can_instantiate():
    push_error("[GrassTerrainSmoke] GrassTerrain builder script failed to load")
    quit(1)
    return
  print("[GrassTerrainSmoke] PASS")
  quit(0)

# Re-run the import smoke test after the 8 m cluster was regenerated.
