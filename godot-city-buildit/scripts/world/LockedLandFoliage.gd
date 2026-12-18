extends Node3D
class_name LockedLandFoliage

const WIND_SHADER: Shader = preload("res://shaders/foliage_wind.gdshader")
const WORLD_SEED := 731_947
const MIN_TREE_SPACING := 4.8
const CLUSTER_SPACING := 23.0
const LOW_TARGET_CLUSTERS := 54
const BALANCED_TARGET_CLUSTERS := 150
const LOW_MAX_INSTANCES := 220
const BALANCED_MAX_INSTANCES := 760
const PLACEMENT_YIELD_INTERVAL := 12
const INSTANCE_WRITE_YIELD_INTERVAL := 128
const BEACH_CLEARANCE := 8.0
const HIGHWAY_CENTER_X := -85.0
const HIGHWAY_CLEARANCE := 20.0
const FOREST_BOUNDS := Rect2(-408.0, -310.0, 496.0, 620.0)
const EDGE_FADE_WIDTH := 34.0

var _materials: Dictionary = {}
var _instances: Dictionary = {}
var _world: Node3D
var _road_system: Node
var _rng := RandomNumberGenerator.new()
var _last_low_quality := false
var _acceptance_enabled := false
var _valid_cell_cache: Dictionary = {}
var _blocked_road_cells: Dictionary = {}
static var _shared_species_resources: Dictionary = {}

func build(world: Node3D) -> void:
    _world = world
    if OS.has_feature("web"):
        _acceptance_enabled = str(JavaScriptBridge.eval("window.location.search")).contains("foliage_acceptance=1")
    _road_system = world.get_parent().get_node_or_null("RoadSystem")
    _last_low_quality = GraphicsSettingsManager.quality == "low"
    _build_species_meshes()
    _prepare_placement_cache()
    call_deferred("_place_locked_foliage_deferred")
    if GraphicsSettingsManager.has_signal("quality_changed"):
        GraphicsSettingsManager.quality_changed.connect(_on_quality_changed)
    _on_quality_changed(GraphicsSettingsManager.quality, GraphicsSettingsManager.get_quality_preset(GraphicsSettingsManager.quality))

func _build_species_meshes() -> void:
    if _shared_species_resources.is_empty():
        for key in ["conifer", "broadleaf", "shrub"]:
            _materials[key] = _make_wind_material()
        for key in ["conifer", "broadleaf", "shrub"]:
            _shared_species_resources[key] = {
                "mesh": _make_tree_mesh(key),
                "material": _materials[key]
            }
    for key in ["conifer", "broadleaf", "shrub"]:
        var resources: Dictionary = _shared_species_resources[key]
        _materials[key] = resources["material"]
        _instances[key] = _make_batch(
            "LockedLandConifers" if key == "conifer" else ("LockedLandBroadleaf" if key == "broadleaf" else "LockedLandShrubs"),
            resources["mesh"],
            _materials[key]
        )
        add_child(_instances[key])

func _prepare_placement_cache() -> void:
    _valid_cell_cache.clear()
    _blocked_road_cells.clear()
    if _road_system == null:
        return
    var roads: Dictionary = _road_system.get("roads")
    for road_cell in roads.keys():
        for dx in range(-2, 3):
            for dz in range(-2, 3):
                _blocked_road_cells[road_cell + Vector2i(dx, dz)] = true

func _place_locked_foliage_deferred() -> void:
    await get_tree().process_frame
    await get_tree().process_frame
    if not is_inside_tree():
        return
    await _place_locked_foliage()

func _make_wind_material() -> ShaderMaterial:
    var material := ShaderMaterial.new()
    material.shader = WIND_SHADER
    return material

func _make_batch(batch_name: String, mesh: Mesh, material: ShaderMaterial) -> MultiMeshInstance3D:
    var data := MultiMesh.new()
    data.transform_format = MultiMesh.TRANSFORM_3D
    data.use_colors = true
    data.use_custom_data = true
    data.mesh = mesh
    var node := MultiMeshInstance3D.new()
    node.name = batch_name
    node.multimesh = data
    node.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
    return node

func _append_surface(target: ArrayMesh, source: Mesh, material: Material, transform: Transform3D) -> void:
    var tool := SurfaceTool.new()
    tool.begin(Mesh.PRIMITIVE_TRIANGLES)
    tool.append_from(source, 0, transform)
    tool.generate_normals()
    var arrays := tool.commit_to_arrays()
    if arrays.is_empty() or arrays[Mesh.ARRAY_VERTEX].is_empty():
        return
    var surface := target.get_surface_count()
    target.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays)
    target.surface_set_material(surface, material)

func _make_tree_mesh(species: String) -> ArrayMesh:
    var result := ArrayMesh.new()
    var bark := StandardMaterial3D.new()
    bark.albedo_color = Color("#594333")
    bark.roughness = 1.0

    if species != "shrub":
        var trunk := CylinderMesh.new()
        trunk.top_radius = 0.075 if species == "conifer" else 0.11
        trunk.bottom_radius = 0.15 if species == "conifer" else 0.17
        trunk.height = 2.05 if species == "conifer" else 2.25
        trunk.radial_segments = 8
        _append_surface(result, trunk, bark, Transform3D(Basis.IDENTITY, Vector3(0.0, trunk.height * 0.5, 0.0)))

    # Compose each species from several low-poly lobes/tiers in one mesh.
    # This avoids the repeated single-cone/sphere silhouette while keeping
    # exactly one MultiMesh batch and one foliage material per species.
    var crown_tool := SurfaceTool.new()
    crown_tool.begin(Mesh.PRIMITIVE_TRIANGLES)

    match species:
        "conifer":
            var tiers := [
                {"radius": 0.92, "height": 2.18, "y": 1.52},
                {"radius": 0.72, "height": 1.82, "y": 2.05},
                {"radius": 0.52, "height": 1.42, "y": 2.48}
            ]
            for tier in tiers:
                var cone := CylinderMesh.new()
                cone.top_radius = 0.025
                cone.bottom_radius = float(tier["radius"])
                cone.height = float(tier["height"])
                cone.radial_segments = 9
                cone.rings = 2
                crown_tool.append_from(cone, 0, Transform3D(Basis.IDENTITY, Vector3(0.0, float(tier["y"]), 0.0)))
        "broadleaf":
            var broadleaf_lobes := [
                {"position": Vector3(0.0, 2.70, 0.0), "scale": Vector3(0.82, 0.72, 0.82)},
                {"position": Vector3(-0.48, 2.53, 0.08), "scale": Vector3(0.62, 0.59, 0.66)},
                {"position": Vector3(0.45, 2.58, -0.10), "scale": Vector3(0.67, 0.62, 0.62)},
                {"position": Vector3(0.06, 2.56, 0.48), "scale": Vector3(0.61, 0.57, 0.62)},
                {"position": Vector3(-0.08, 2.50, -0.47), "scale": Vector3(0.60, 0.56, 0.61)}
            ]
            for lobe in broadleaf_lobes:
                var crown := SphereMesh.new()
                crown.radius = 1.0
                crown.height = 1.72
                crown.radial_segments = 10
                crown.rings = 6
                var broadleaf_scale: Vector3 = lobe["scale"]
                var broadleaf_position: Vector3 = lobe["position"]
                crown_tool.append_from(crown, 0, Transform3D(Basis.from_scale(broadleaf_scale), broadleaf_position))
        _:
            var shrub_lobes := [
                {"position": Vector3(0.0, 0.42, 0.0), "scale": Vector3(0.56, 0.46, 0.56)},
                {"position": Vector3(-0.38, 0.34, 0.12), "scale": Vector3(0.43, 0.36, 0.45)},
                {"position": Vector3(0.34, 0.36, -0.16), "scale": Vector3(0.45, 0.38, 0.43)}
            ]
            for lobe in shrub_lobes:
                var bush := SphereMesh.new()
                bush.radius = 1.0
                bush.height = 0.9
                bush.radial_segments = 9
                bush.rings = 5
                var shrub_scale: Vector3 = lobe["scale"]
                var shrub_position: Vector3 = lobe["position"]
                crown_tool.append_from(bush, 0, Transform3D(Basis.from_scale(shrub_scale), shrub_position))

    crown_tool.generate_normals()
    var leaf_arrays := crown_tool.commit_to_arrays()
    if not leaf_arrays.is_empty() and not leaf_arrays[Mesh.ARRAY_VERTEX].is_empty():
        var leaf_surface := result.get_surface_count()
        result.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, leaf_arrays)
        result.surface_set_material(leaf_surface, _materials[species])
    return result

func _is_valid_locked_position(position: Vector3) -> bool:
    if absf(position.x - HIGHWAY_CENTER_X) <= HIGHWAY_CLEARANCE:
        return false
    if _world.has_method("_coastline") and position.x >= float(_world.call("_coastline", position.z)) - BEACH_CLEARANCE:
        return false
    var cell := Vector2i(floori(position.x / BuildManager.GRID_SIZE), floori(position.z / BuildManager.GRID_SIZE))
    if _blocked_road_cells.has(cell):
        return false
    if _valid_cell_cache.has(cell):
        return bool(_valid_cell_cache[cell])
    var tile := LandExpansionManager.get_tile_for_cell(cell)
    var valid := true
    if tile.x < LandExpansionManager.EXPANSION_MIN_TILE_X or tile.x > LandExpansionManager.EXPANSION_MAX_TILE_X:
        valid = false
    elif tile.y < LandExpansionManager.EXPANSION_MIN_TILE_Y or tile.y > LandExpansionManager.EXPANSION_MAX_TILE_Y:
        valid = false
    elif LandExpansionManager.is_cell_unlocked(cell) or LandExpansionManager.is_tile_owned(tile):
        valid = false
    elif not LandExpansionManager.is_cell_inside_coastal_build_boundary(cell):
        valid = false
    elif BuildManager.building_at_cell(cell) != null:
        valid = false
    _valid_cell_cache[cell] = valid
    return valid

func _edge_acceptance(position: Vector3) -> float:
    var edge_distance := minf(
        minf(position.x - FOREST_BOUNDS.position.x, FOREST_BOUNDS.end.x - position.x),
        minf(position.z - FOREST_BOUNDS.position.y, FOREST_BOUNDS.end.y - position.z)
    )
    return clampf(edge_distance / EDGE_FADE_WIDTH, 0.28, 1.0)

func _is_spaced_from_neighbors(point: Vector3, spatial_hash: Dictionary) -> bool:
    var cell := Vector2i(floori(point.x / MIN_TREE_SPACING), floori(point.z / MIN_TREE_SPACING))
    for dx in range(-1, 2):
        for dz in range(-1, 2):
            var key := cell + Vector2i(dx, dz)
            if not spatial_hash.has(key):
                continue
            var neighbors: Array = spatial_hash[key]
            for other in neighbors:
                var other_point: Vector2 = other
                if Vector2(point.x - other_point.x, point.z - other_point.y).length_squared() < MIN_TREE_SPACING * MIN_TREE_SPACING:
                    return false
    return true

func _register_spatial_point(point: Vector3, spatial_hash: Dictionary) -> void:
    var cell := Vector2i(floori(point.x / MIN_TREE_SPACING), floori(point.z / MIN_TREE_SPACING))
    if not spatial_hash.has(cell):
        spatial_hash[cell] = []
    spatial_hash[cell].append(Vector2(point.x, point.z))

func _place_locked_foliage() -> void:
    _rng.seed = WORLD_SEED
    var low := GraphicsSettingsManager.quality == "low"
    var target_clusters := LOW_TARGET_CLUSTERS if low else BALANCED_TARGET_CLUSTERS
    var max_instances := LOW_MAX_INSTANCES if low else BALANCED_MAX_INSTANCES
    var clusters: Array[Vector2] = []
    var cluster_hash: Dictionary = {}
    var attempts := target_clusters * 12
    var attempts_since_yield := 0
    while clusters.size() < target_clusters and attempts > 0:
        attempts -= 1
        attempts_since_yield += 1
        var center := Vector2(
            _rng.randf_range(FOREST_BOUNDS.position.x, FOREST_BOUNDS.end.x),
            _rng.randf_range(FOREST_BOUNDS.position.y, FOREST_BOUNDS.end.y)
        )
        if not _is_valid_locked_position(Vector3(center.x, 0.0, center.y)):
            continue
        var hash_cell := Vector2i(floori(center.x / CLUSTER_SPACING), floori(center.y / CLUSTER_SPACING))
        var separated := true
        for dx in range(-1, 2):
            for dz in range(-1, 2):
                var neighbors: Array = cluster_hash.get(hash_cell + Vector2i(dx, dz), [])
                for neighbor in neighbors:
                    if center.distance_squared_to(neighbor) < CLUSTER_SPACING * CLUSTER_SPACING:
                        separated = false
                        break
                if not separated:
                    break
            if not separated:
                break
        if separated:
            clusters.append(center)
            if not cluster_hash.has(hash_cell):
                cluster_hash[hash_cell] = []
            cluster_hash[hash_cell].append(center)
        if attempts_since_yield >= 240:
            attempts_since_yield = 0
            await get_tree().process_frame

    var spatial_hash: Dictionary = {}
    var species_positions := {"conifer": [], "broadleaf": [], "shrub": []}
    var accepted_count := 0
    var accepted_cluster_count := 0
    var best_cluster_center := Vector2.ZERO
    var best_cluster_size := 0
    var clusters_since_yield := 0
    for center in clusters:
        var accepted_before_cluster := accepted_count
        if accepted_count >= max_instances:
            break
        var dominant_roll := _rng.randf()
        var dominant_species := "conifer" if dominant_roll < 0.46 else ("broadleaf" if dominant_roll < 0.88 else "shrub")
        var count := _rng.randi_range(4, 8)
        for _j in range(count):
            if accepted_count >= max_instances:
                break
            var angle := _rng.randf_range(0.0, TAU)
            var radius := sqrt(_rng.randf()) * _rng.randf_range(4.0, 11.5)
            var point := Vector3(center.x + cos(angle) * radius, 0.0, center.y + sin(angle) * radius)
            if not _is_valid_locked_position(point) or _rng.randf() > _edge_acceptance(point):
                continue
            if not _is_spaced_from_neighbors(point, spatial_hash):
                continue
            _register_spatial_point(point, spatial_hash)
            accepted_count += 1
            var species := dominant_species
            if _rng.randf() > 0.68:
                var secondary_roll := _rng.randf()
                species = "conifer" if secondary_roll < 0.40 else ("broadleaf" if secondary_roll < 0.84 else "shrub")
            species_positions[species].append(point)
        var cluster_instance_count := accepted_count - accepted_before_cluster
        if cluster_instance_count > 0:
            accepted_cluster_count += 1
            if cluster_instance_count > best_cluster_size:
                best_cluster_size = cluster_instance_count
                best_cluster_center = center
        clusters_since_yield += 1
        if clusters_since_yield >= PLACEMENT_YIELD_INTERVAL:
            clusters_since_yield = 0
            await get_tree().process_frame

    for species in ["conifer", "broadleaf", "shrub"]:
        await _write_instances(species, species_positions[species])
    if _acceptance_enabled:
        _publish_foliage_acceptance_state(accepted_cluster_count, accepted_count, species_positions, best_cluster_center, best_cluster_size)


func _publish_foliage_acceptance_state(cluster_count: int, instance_count: int, species_positions: Dictionary, focus_center: Vector2, best_cluster_size: int) -> void:
    if instance_count <= 0 or best_cluster_size <= 0:
        JavaScriptBridge.eval("window.__mshinLockedLandFoliageState = {ready:true, cluster_count:0, instance_count:0, wind_enabled:false};")
        return
    for species in ["conifer", "broadleaf", "shrub"]:
        var material: ShaderMaterial = _materials[species]
        material.set_shader_parameter("wind_amplitude", 0.36)
        material.set_shader_parameter("wind_frequency", 0.90)
        material.set_shader_parameter("gust_strength", 0.45)
        material.set_shader_parameter("wind_enabled", 1.0)
    var camera_rig := get_tree().root.find_child("CameraRig", true, false)
    if is_instance_valid(camera_rig) and camera_rig.has_method("focus_locked_land_foliage_acceptance"):
        camera_rig.call("focus_locked_land_foliage_acceptance", Vector3(focus_center.x, 0.0, focus_center.y), 18.0)
    var conifer_count := (species_positions["conifer"] as Array).size()
    var broadleaf_count := (species_positions["broadleaf"] as Array).size()
    var shrub_count := (species_positions["shrub"] as Array).size()
    var state_script := "window.__mshinLockedLandFoliageState = {ready:true, cluster_count:%d, instance_count:%d, best_cluster_size:%d, conifer_count:%d, broadleaf_count:%d, shrub_count:%d, wind_enabled:true, focus:{x:%.3f,z:%.3f}};" % [cluster_count, instance_count, best_cluster_size, conifer_count, broadleaf_count, shrub_count, focus_center.x, focus_center.y]
    JavaScriptBridge.eval(state_script)
    print("[LockedLandFoliageAcceptance] clusters=%d instances=%d best_cluster=%d conifer=%d broadleaf=%d shrub=%d focus=(%.2f,%.2f) wind=true" % [cluster_count, instance_count, best_cluster_size, conifer_count, broadleaf_count, shrub_count, focus_center.x, focus_center.y])


func _write_instances(species: String, positions: Array) -> void:
    var batch: MultiMeshInstance3D = _instances[species]
    var multimesh := batch.multimesh
    multimesh.instance_count = positions.size()
    for i in range(positions.size()):
        var point: Vector3 = positions[i]
        var yaw := _rng.randf_range(-PI, PI)
        var base_scale := _rng.randf_range(0.78, 1.28) if species != "shrub" else _rng.randf_range(0.72, 1.22)
        var height_scale := base_scale * _rng.randf_range(0.88, 1.16)
        var lean := _rng.randf_range(-0.055, 0.055)
        var basis := Basis(Vector3.UP, yaw) * Basis(Vector3.FORWARD, lean)
        basis = basis.scaled(Vector3(base_scale, height_scale, base_scale))
        multimesh.set_instance_transform(i, Transform3D(basis, point))

        var palette: Array[Color] = []
        match species:
            "conifer":
                palette = [Color("#244A35"), Color("#315B3D"), Color("#3E6848"), Color("#426B57")]
            "broadleaf":
                palette = [Color("#668B4B"), Color("#789B53"), Color("#8AA85D"), Color("#527B4C")]
            _:
                palette = [Color("#47734A"), Color("#5D8550"), Color("#6F9256"), Color("#3E6848")]
        multimesh.set_instance_color(i, palette[_rng.randi_range(0, palette.size() - 1)])
        var crown_height := 3.605 if species == "conifer" else (3.5 if species == "broadleaf" else 0.81)
        var crown_height_inverse := 1.0 / crown_height
        var species_gain := 0.82 if species == "conifer" else (1.0 if species == "broadleaf" else 0.42)
        multimesh.set_instance_custom_data(i, Color(_rng.randf(), species_gain, crown_height_inverse, 1.0))
        if (i + 1) % INSTANCE_WRITE_YIELD_INTERVAL == 0:
            await get_tree().process_frame

func _on_quality_changed(quality: String, preset: Dictionary) -> void:
    var low := quality == "low"
    if low != _last_low_quality:
        _last_low_quality = low
        _valid_cell_cache.clear()
        _place_locked_foliage()
    for species in ["conifer", "broadleaf", "shrub"]:
        var material: ShaderMaterial = _materials[species]
        material.set_shader_parameter("wind_amplitude", 0.11 if low else 0.18)
        material.set_shader_parameter("wind_frequency", 0.70 if low else 0.82)
        material.set_shader_parameter("gust_strength", 0.26 if low else 0.38)
        # Vertex-shader wind is inexpensive on GL Compatibility and remains
        # enabled on Low so the locked-land forest never becomes static.
        material.set_shader_parameter("wind_enabled", 1.0)
        var batch: MultiMeshInstance3D = _instances[species]
        batch.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF if low else (GeometryInstance3D.SHADOW_CASTING_SETTING_ON if bool(preset.get("shadows", false)) else GeometryInstance3D.SHADOW_CASTING_SETTING_OFF)
