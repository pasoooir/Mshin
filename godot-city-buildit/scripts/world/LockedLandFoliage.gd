extends Node3D
class_name LockedLandFoliage

const WIND_SHADER: Shader = preload("res://shaders/foliage_wind.gdshader")
const WORLD_SEED := 731_947
const MIN_TREE_SPACING := 6.0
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
# Keep only the actual facility aprons clear; natural meadow grass remains between campuses.
const FACILITY_CLEAR_RECTS: Array[Rect2] = [
    Rect2(-251.0, -39.0, 106.0, 68.0),
    Rect2(-177.5, 71.0, 55.0, 66.0),
    Rect2(-177.0, -113.0, 54.0, 51.0)
]

var _materials: Dictionary = {}
var _instances: Dictionary = {}
var _world: Node3D
var _road_system: Node
var _rng := RandomNumberGenerator.new()
var _last_low_quality := false
var _snow_coverage := 0.0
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
        for key in ["conifer", "broadleaf", "shrub", "grass"]:
            _materials[key] = _make_wind_material()
        for key in ["conifer", "broadleaf", "shrub", "grass"]:
            _shared_species_resources[key] = {
                "mesh": _make_tree_mesh(key),
                "material": _materials[key]
            }
    for key in ["conifer", "broadleaf", "shrub", "grass"]:
        var resources: Dictionary = _shared_species_resources[key]
        _materials[key] = resources["material"]
        _instances[key] = _make_batch(
            "LockedLandConifers" if key == "conifer" else ("LockedLandBroadleaf" if key == "broadleaf" else ("LockedLandShrubs" if key == "shrub" else "LockedLandGrass")),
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

func _append_organic_blob(tool: SurfaceTool, center: Vector3, scale: Vector3, seed: float, first_vertex: int, rings: int = 7, segments: int = 12) -> int:
    for ring in range(rings + 1):
        var latitude := PI * float(ring) / float(rings)
        var sin_latitude := sin(latitude)
        var cos_latitude := cos(latitude)
        for segment in range(segments + 1):
            var longitude := TAU * float(segment) / float(segments)
            var organic := 1.0
            organic += 0.105 * sin(3.0 * longitude + seed) * sin_latitude * sin_latitude
            organic += 0.065 * cos(5.0 * longitude - seed * 1.7) * sin_latitude * sin_latitude
            organic += 0.045 * sin(2.0 * latitude + seed)
            var vertex := Vector3(
                cos(longitude) * sin_latitude * scale.x,
                cos_latitude * scale.y,
                sin(longitude) * sin_latitude * scale.z
            ) * organic
            tool.add_vertex(center + vertex)
    var row_width := segments + 1
    for ring in range(rings):
        for segment in range(segments):
            var a := first_vertex + ring * row_width + segment
            var b := a + row_width
            tool.add_index(a)
            tool.add_index(b)
            tool.add_index(a + 1)
            tool.add_index(a + 1)
            tool.add_index(b)
            tool.add_index(b + 1)
    return first_vertex + (rings + 1) * (segments + 1)


func _append_branch(target: ArrayMesh, bark: Material, start_point: Vector3, end_point: Vector3, radius: float) -> void:
    var direction := end_point - start_point
    var length := direction.length()
    if length < 0.08:
        return
    var branch := CylinderMesh.new()
    branch.top_radius = maxf(radius * 0.12, 0.012)
    branch.bottom_radius = radius
    branch.height = length
    branch.radial_segments = 6
    var y_axis := direction / length
    var x_axis := Vector3.UP.cross(y_axis).normalized()
    if x_axis.length_squared() < 0.001:
        x_axis = Vector3.RIGHT
    var z_axis := x_axis.cross(y_axis).normalized()
    var basis := Basis(x_axis, y_axis, z_axis)
    _append_surface(target, branch, bark, Transform3D(basis, (start_point + end_point) * 0.5))


func _make_grass_mesh() -> ArrayMesh:
    # One low-poly tuft per MultiMesh instance: crossed, tapered blades remain
    # legible at gameplay distance without one node or draw call per blade.
    var result := ArrayMesh.new()
    var surface := SurfaceTool.new()
    surface.begin(Mesh.PRIMITIVE_TRIANGLES)
    var first_vertex := 0
    for blade_index in range(13):
        var angle := TAU * float(blade_index) / 13.0 + float(blade_index % 4) * 0.14
        var direction := Vector3(cos(angle), 0.0, sin(angle))
        var side := Vector3(-direction.z, 0.0, direction.x)
        var height: float = [1.30, 1.48, 1.62, 1.38, 1.55, 1.22, 1.72, 1.42, 1.32, 1.58, 1.40, 1.66, 1.50][blade_index]
        var width := 0.38 + float(blade_index % 4) * 0.045
        var offset := direction * (0.42 if blade_index >= 7 else 0.12)
        var tip := offset + direction * (0.44 + float(blade_index % 3) * 0.14) + Vector3(0.0, height, 0.0)
        var left_base := offset - side * width * 0.5
        var right_base := offset + side * width * 0.5
        var left_tip := tip - side * width * 0.075
        var right_tip := tip + side * width * 0.075
        surface.add_vertex(left_base)
        surface.add_vertex(right_base)
        surface.add_vertex(left_tip)
        surface.add_vertex(right_tip)
        surface.add_index(first_vertex)
        surface.add_index(first_vertex + 1)
        surface.add_index(first_vertex + 2)
        surface.add_index(first_vertex + 2)
        surface.add_index(first_vertex + 1)
        surface.add_index(first_vertex + 3)
        # Give the reverse-facing triangles independent vertices so generated
        # normals do not cancel the front-face normals.
        surface.add_vertex(left_base)
        surface.add_vertex(right_base)
        surface.add_vertex(left_tip)
        surface.add_vertex(right_tip)
        surface.add_index(first_vertex + 6)
        surface.add_index(first_vertex + 5)
        surface.add_index(first_vertex + 4)
        surface.add_index(first_vertex + 7)
        surface.add_index(first_vertex + 5)
        surface.add_index(first_vertex + 6)
        first_vertex += 8
    surface.generate_normals()
    var arrays := surface.commit_to_arrays()
    if not arrays.is_empty() and not arrays[Mesh.ARRAY_VERTEX].is_empty():
        result.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays)
        result.surface_set_material(0, _materials["grass"])
    return result


func _make_tree_mesh(species: String) -> ArrayMesh:
    if species == "grass":
        return _make_grass_mesh()
    var result := ArrayMesh.new()
    var bark := StandardMaterial3D.new()
    bark.albedo_color = Color("#594333")
    bark.roughness = 1.0

    var foliage := SurfaceTool.new()
    foliage.begin(Mesh.PRIMITIVE_TRIANGLES)
    var foliage_vertex_count := 0

    if species == "conifer":
        var trunk := CylinderMesh.new()
        trunk.top_radius = 0.035
        trunk.bottom_radius = 0.22
        trunk.height = 3.55
        trunk.radial_segments = 7
        _append_surface(result, trunk, bark, Transform3D(Basis.IDENTITY, Vector3(0.0, 1.775, 0.0)))
        # Irregular branch whorls break the stacked-cone silhouette.
        for level in range(5):
            var y := 0.85 + float(level) * 0.49
            var spread := 1.12 * (1.0 - float(level) * 0.12)
            for arm in range(5):
                var angle := TAU * float(arm) / 5.0 + float(level) * 0.43
                var start_point := Vector3(cos(angle) * 0.035, y, sin(angle) * 0.035)
                var end_point := Vector3(cos(angle) * spread, y + 0.24, sin(angle) * spread)
                _append_branch(result, bark, start_point, end_point, 0.045 - float(level) * 0.004)
                foliage_vertex_count = _append_organic_blob(foliage, end_point, Vector3(spread * 0.49, 0.31, spread * 0.49), angle + float(level), foliage_vertex_count, 5, 9)
        foliage_vertex_count = _append_organic_blob(foliage, Vector3(0.0, 2.85, 0.0), Vector3(0.39, 0.92, 0.39), 1.7, foliage_vertex_count, 8, 12)
    elif species == "broadleaf":
        var trunk := CylinderMesh.new()
        trunk.top_radius = 0.085
        trunk.bottom_radius = 0.23
        trunk.height = 2.65
        trunk.radial_segments = 8
        _append_surface(result, trunk, bark, Transform3D(Basis.IDENTITY, Vector3(0.0, 1.325, 0.0)))
        for arm in range(6):
            var angle := TAU * float(arm) / 6.0 + 0.24
            var branch_start := Vector3(0.0, 1.65 + float(arm % 2) * 0.16, 0.0)
            var branch_end := Vector3(cos(angle) * 1.12, 2.55 + float(arm % 3) * 0.13, sin(angle) * 1.12)
            _append_branch(result, bark, branch_start, branch_end, 0.075)
        # Overlapping, asymmetrical crown masses create a broken natural canopy.
        var crown_centers := [
            Vector3(0.0, 2.93, 0.0),
            Vector3(-0.54, 2.72, 0.13),
            Vector3(0.48, 2.78, -0.21),
            Vector3(0.12, 2.68, 0.58),
            Vector3(-0.18, 2.66, -0.57),
            Vector3(0.67, 2.55, 0.39)
        ]
        for i in range(crown_centers.size()):
            var offset := float(i) * 1.31
            var crown_scale := Vector3(0.72, 0.62, 0.74) if i == 0 else Vector3(0.64, 0.53, 0.66)
            foliage_vertex_count = _append_organic_blob(foliage, crown_centers[i], crown_scale, offset + 0.8, foliage_vertex_count, 7, 11)
    else:
        var shrub_centers := [
            Vector3(0.0, 0.43, 0.0),
            Vector3(-0.35, 0.35, 0.14),
            Vector3(0.31, 0.37, -0.19),
            Vector3(0.08, 0.32, 0.36)
        ]
        for i in range(shrub_centers.size()):
            foliage_vertex_count = _append_organic_blob(foliage, shrub_centers[i], Vector3(0.56, 0.44, 0.58), float(i) * 2.17, foliage_vertex_count, 6, 10)

    foliage.generate_normals()
    var foliage_arrays := foliage.commit_to_arrays()
    if not foliage_arrays.is_empty() and not foliage_arrays[Mesh.ARRAY_VERTEX].is_empty():
        var surface := result.get_surface_count()
        result.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, foliage_arrays)
        result.surface_set_material(surface, _materials[species])
    return result

func _is_valid_locked_position(position: Vector3) -> bool:
    for facility_rect in FACILITY_CLEAR_RECTS:
        if facility_rect.has_point(Vector2(position.x, position.z)):
            return false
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
    elif cell.x >= LandExpansionManager.HIGHWAY_RESERVED_CELL_MIN_X and cell.x <= LandExpansionManager.HIGHWAY_RESERVED_CELL_MAX_X:
        valid = false
    elif not LandExpansionManager.is_cell_inside_coastal_build_boundary(cell):
        valid = false
    elif BuildManager.building_at_cell(cell) != null:
        valid = false
    _valid_cell_cache[cell] = valid
    return valid

func _is_valid_locked_footprint(position: Vector3, species: String) -> bool:
    # Validate the complete rendered crown/tuft footprint, not only its trunk
    # origin. Every intersected parcel cell must remain locked, unowned and
    # free of roads, highway clearance, beach clearance and buildings.
    var footprint_radius := 4.6 if species == "broadleaf" else (3.2 if species == "shrub" else (4.8 if species == "conifer" else 3.6))
    var grid_size := float(BuildManager.GRID_SIZE)
    var center_cell := Vector2i(floori(position.x / grid_size), floori(position.z / grid_size))
    var center_2d := Vector2(position.x, position.z)
    var radius_cells := ceili(footprint_radius / grid_size) + 1
    for dx in range(-radius_cells, radius_cells + 1):
        for dz in range(-radius_cells, radius_cells + 1):
            var sample_cell := center_cell + Vector2i(dx, dz)
            var cell_min := Vector2(float(sample_cell.x) * grid_size, float(sample_cell.y) * grid_size)
            var closest_point := Vector2(
                clampf(center_2d.x, cell_min.x, cell_min.x + grid_size),
                clampf(center_2d.y, cell_min.y, cell_min.y + grid_size)
            )
            if closest_point.distance_squared_to(center_2d) > footprint_radius * footprint_radius:
                continue
            var cell_center := Vector3(
                (float(sample_cell.x) + 0.5) * grid_size,
                0.0,
                (float(sample_cell.y) + 0.5) * grid_size
            )
            if not _is_valid_locked_position(cell_center):
                return false
    return true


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
    var species_positions := {"conifer": [], "broadleaf": [], "shrub": [], "grass": []}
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
            if _rng.randf() > _edge_acceptance(point):
                continue
            var species := dominant_species
            if _rng.randf() > 0.68:
                var secondary_roll := _rng.randf()
                species = "conifer" if secondary_roll < 0.40 else ("broadleaf" if secondary_roll < 0.84 else "shrub")
            if not _is_valid_locked_footprint(point, species):
                continue
            if not _is_spaced_from_neighbors(point, spatial_hash):
                continue
            _register_spatial_point(point, spatial_hash)
            accepted_count += 1
            species_positions[species].append(point)
        # Grass tufts share the locked-land validator with every other species.
        # Each MultiMesh instance contains thirteen broad blades, not separate scene nodes.
        var grass_cluster_count := _rng.randi_range(2, 4)
        for _grass_index in range(grass_cluster_count):
            var grass_angle := _rng.randf_range(0.0, TAU)
            var grass_radius := _rng.randf_range(2.2, 8.0)
            var grass_point := Vector3(
                center.x + cos(grass_angle) * grass_radius,
                0.0,
                center.y + sin(grass_angle) * grass_radius
            )
            if _is_valid_locked_footprint(grass_point, "grass"):
                species_positions["grass"].append(grass_point)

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

    for species in ["conifer", "broadleaf", "shrub", "grass"]:
        await _write_instances(species, species_positions[species])
    if _acceptance_enabled:
        _publish_foliage_acceptance_state(accepted_cluster_count, accepted_count, species_positions, best_cluster_center, best_cluster_size)


func _publish_foliage_acceptance_state(cluster_count: int, instance_count: int, species_positions: Dictionary, focus_center: Vector2, best_cluster_size: int) -> void:
    if instance_count <= 0 or best_cluster_size <= 0:
        JavaScriptBridge.eval("window.__mshinLockedLandFoliageState = {ready:true, cluster_count:0, instance_count:0, wind_enabled:false};")
        return
    for species in ["conifer", "broadleaf", "shrub", "grass"]:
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
    var grass_count := (species_positions["grass"] as Array).size()
    var total_instance_count := instance_count + grass_count
    var state_script := "window.__mshinLockedLandFoliageState = {ready:true, cluster_count:%d, instance_count:%d, tree_instance_count:%d, best_cluster_size:%d, conifer_count:%d, broadleaf_count:%d, shrub_count:%d, grass_count:%d, wind_enabled:true, focus:{x:%.3f,z:%.3f}};" % [cluster_count, total_instance_count, instance_count, best_cluster_size, conifer_count, broadleaf_count, shrub_count, grass_count, focus_center.x, focus_center.y]
    JavaScriptBridge.eval(state_script)
    print("[LockedLandFoliageAcceptance] clusters=%d instances=%d trees=%d grass=%d best_cluster=%d conifer=%d broadleaf=%d shrub=%d focus=(%.2f,%.2f) wind=true" % [cluster_count, total_instance_count, instance_count, grass_count, best_cluster_size, conifer_count, broadleaf_count, shrub_count, focus_center.x, focus_center.y])


func _write_instances(species: String, positions: Array) -> void:
    var batch: MultiMeshInstance3D = _instances[species]
    var multimesh := batch.multimesh
    multimesh.instance_count = positions.size()
    for i in range(positions.size()):
        var point: Vector3 = positions[i]
        var yaw := _rng.randf_range(-PI, PI)
        var base_scale := 1.0
        var height_scale := 1.0
        match species:
            "conifer":
                base_scale = _rng.randf_range(2.95, 3.25)
                height_scale = _rng.randf_range(3.80, 4.20)
            "broadleaf":
                base_scale = _rng.randf_range(2.85, 3.15)
                height_scale = _rng.randf_range(3.60, 4.00)
            "shrub":
                base_scale = _rng.randf_range(3.00, 3.40)
                height_scale = _rng.randf_range(3.10, 3.50)
            "grass":
                base_scale = _rng.randf_range(2.85, 3.15)
                height_scale = _rng.randf_range(1.80, 2.05)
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
            "shrub":
                palette = [Color("#47734A"), Color("#5D8550"), Color("#6F9256"), Color("#3E6848")]
            _:
                palette = [Color("#527D3F"), Color("#68934A"), Color("#7BA451"), Color("#47723D")]
        multimesh.set_instance_color(i, palette[_rng.randi_range(0, palette.size() - 1)])
        var crown_height := 3.605 if species == "conifer" else (3.5 if species == "broadleaf" else (0.81 if species == "shrub" else 1.46))
        var crown_height_inverse := 1.0 / crown_height
        var species_gain := 0.82 if species == "conifer" else (1.0 if species == "broadleaf" else (0.42 if species == "shrub" else 0.62))
        multimesh.set_instance_custom_data(i, Color(_rng.randf(), species_gain, crown_height_inverse, 1.0))
        if (i + 1) % INSTANCE_WRITE_YIELD_INTERVAL == 0:
            await get_tree().process_frame

func set_snow_coverage(amount: float) -> void:
    _snow_coverage = clampf(amount, 0.0, 1.0)
    for species in ["conifer", "broadleaf", "shrub", "grass"]:
        var material: ShaderMaterial = _materials.get(species) as ShaderMaterial
        if is_instance_valid(material):
            material.set_shader_parameter("snow_coverage", _snow_coverage)


func _on_quality_changed(quality: String, preset: Dictionary) -> void:
    var low := quality == "low"
    if low != _last_low_quality:
        _last_low_quality = low
        _valid_cell_cache.clear()
        _place_locked_foliage()
    for species in ["conifer", "broadleaf", "shrub", "grass"]:
        var material: ShaderMaterial = _materials[species]
        material.set_shader_parameter("wind_amplitude", 0.11 if low else 0.18)
        material.set_shader_parameter("wind_frequency", 0.70 if low else 0.82)
        material.set_shader_parameter("gust_strength", 0.26 if low else 0.38)
        # Vertex-shader wind is inexpensive on GL Compatibility and remains
        # enabled on Low so the locked-land forest never becomes static.
        material.set_shader_parameter("wind_enabled", 1.0)
        material.set_shader_parameter("snow_coverage", _snow_coverage)
        var batch: MultiMeshInstance3D = _instances[species]
        batch.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF if low or species == "grass" else (GeometryInstance3D.SHADOW_CASTING_SETTING_ON if bool(preset.get("shadows", false)) else GeometryInstance3D.SHADOW_CASTING_SETTING_OFF)
