extends Node3D
class_name LockedLandFoliage

const WIND_SHADER: Shader = preload("res://shaders/foliage_wind.gdshader")
const WORLD_SEED := 731_947
const MIN_TREE_SPACING := 4.8
const CLUSTER_SPACING := 19.0
const MAX_CANDIDATES := 1900
const HIGHWAY_MIN_CELL_X := -35
const HIGHWAY_MAX_CELL_X := -24
const HIGHWAY_CENTER_X := -85.0
const HIGHWAY_CLEARANCE := 18.0

var _materials: Dictionary = {}
var _instances: Dictionary = {}
var _world: Node3D
var _road_system: Node
var _rng := RandomNumberGenerator.new()

func build(world: Node3D) -> void:
    _world = world
    _road_system = world.get_parent().get_node_or_null("RoadSystem")
    _rng.seed = WORLD_SEED
    _build_species_meshes()
    _place_locked_foliage()
    if GraphicsSettingsManager.has_signal("quality_changed"):
        GraphicsSettingsManager.quality_changed.connect(_on_quality_changed)
    _on_quality_changed(GraphicsSettingsManager.quality, GraphicsSettingsManager.get_quality_preset(GraphicsSettingsManager.quality))

func _build_species_meshes() -> void:
    _materials["conifer"] = _make_wind_material()
    _materials["broadleaf"] = _make_wind_material()
    _materials["shrub"] = _make_wind_material()
    _instances["conifer"] = _make_batch("LockedLandConifers", _make_tree_mesh("conifer"), _materials["conifer"])
    _instances["broadleaf"] = _make_batch("LockedLandBroadleaf", _make_tree_mesh("broadleaf"), _materials["broadleaf"])
    _instances["shrub"] = _make_batch("LockedLandShrubs", _make_tree_mesh("shrub"), _materials["shrub"])
    for key in ["conifer", "broadleaf", "shrub"]:
        add_child(_instances[key])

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
    var trunk := CylinderMesh.new()
    trunk.top_radius = 0.10 if species != "shrub" else 0.035
    trunk.bottom_radius = 0.16 if species != "shrub" else 0.06
    trunk.height = 2.0 if species == "conifer" else (2.35 if species == "broadleaf" else 0.42)
    if species != "shrub":
        _append_surface(result, trunk, bark, Transform3D(Basis.IDENTITY, Vector3(0.0, trunk.height * 0.5, 0.0)))
    var leaves := StandardMaterial3D.new()
    leaves.albedo_color = Color.WHITE
    leaves.vertex_color_use_as_albedo = true
    var crown: Mesh
    var crown_transform := Transform3D.IDENTITY
    match species:
        "conifer":
            var cone := CylinderMesh.new()
            cone.top_radius = 0.03
            cone.bottom_radius = 1.0
            cone.height = 2.65
            crown = cone
            crown_transform.origin = Vector3(0.0, 2.28, 0.0)
        "broadleaf":
            var sphere := SphereMesh.new()
            sphere.radius = 1.0
            sphere.height = 1.9
            crown = sphere
            crown_transform = Transform3D(Basis.from_scale(Vector3(1.0, 0.86, 0.92)), Vector3(0.0, 2.55, 0.0))
        _:
            var bush := SphereMesh.new()
            bush.radius = 0.62
            bush.height = 0.9
            crown = bush
            crown_transform = Transform3D(Basis.from_scale(Vector3(1.25, 0.68, 1.08)), Vector3(0.0, 0.36, 0.0))
    var leaf_tool := SurfaceTool.new()
    leaf_tool.begin(Mesh.PRIMITIVE_TRIANGLES)
    leaf_tool.append_from(crown, 0, crown_transform)
    leaf_tool.generate_normals()
    var leaf_arrays := leaf_tool.commit_to_arrays()
    if not leaf_arrays.is_empty() and not leaf_arrays[Mesh.ARRAY_VERTEX].is_empty():
        var leaf_surface := result.get_surface_count()
        result.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, leaf_arrays)
        result.surface_set_material(leaf_surface, _materials[species])
    return result

func _is_valid_locked_position(position: Vector3) -> bool:
    var cell := Vector2i(floori(position.x / BuildManager.GRID_SIZE), floori(position.z / BuildManager.GRID_SIZE))
    var tile := LandExpansionManager.get_tile_for_cell(cell)
    if tile.x < LandExpansionManager.EXPANSION_MIN_TILE_X or tile.x > LandExpansionManager.EXPANSION_MAX_TILE_X:
        return false
    if tile.y < LandExpansionManager.EXPANSION_MIN_TILE_Y or tile.y > LandExpansionManager.EXPANSION_MAX_TILE_Y:
        return false
    if LandExpansionManager.is_cell_unlocked(cell) or LandExpansionManager.is_tile_owned(tile):
        return false
    if not LandExpansionManager.is_cell_inside_coastal_build_boundary(cell):
        return false
    if cell.x >= HIGHWAY_MIN_CELL_X and cell.x <= HIGHWAY_MAX_CELL_X:
        return false
    if absf(position.x - HIGHWAY_CENTER_X) <= HIGHWAY_CLEARANCE:
        return false
    if _road_system != null:
        var roads: Dictionary = _road_system.get("roads")
        for dx in range(-2, 3):
            for dz in range(-2, 3):
                if roads.has(cell + Vector2i(dx, dz)):
                    return false
    if BuildManager.building_at_cell(cell) != null:
        return false
    return true

func _place_locked_foliage() -> void:
    var clusters: Array[Vector2] = []
    for _i in range(260):
        var x := _rng.randf_range(-408.0, 88.0)
        var z := _rng.randf_range(-310.0, 310.0)
        if _is_valid_locked_position(Vector3(x, 0.0, z)):
            clusters.append(Vector2(x, z))
    var accepted: Array[Vector3] = []
    var species_positions := {"conifer": [], "broadleaf": [], "shrub": []}
    var low_density := 0.42 if GraphicsSettingsManager.quality == "low" else 1.0
    for center in clusters:
        var count := _rng.randi_range(3, 7)
        for _j in range(count):
            if float(accepted.size()) >= float(MAX_CANDIDATES) * low_density:
                break
            var angle := _rng.randf_range(0.0, TAU)
            var radius := sqrt(_rng.randf()) * _rng.randf_range(4.0, 11.5)
            var point := Vector3(center.x + cos(angle) * radius, 0.0, center.y + sin(angle) * radius)
            if not _is_valid_locked_position(point):
                continue
            var spaced := true
            for other in accepted:
                if Vector2(point.x - other.x, point.z - other.z).length() < MIN_TREE_SPACING:
                    spaced = false
                    break
            if not spaced:
                continue
            accepted.append(point)
            var roll := _rng.randf()
            var species := "conifer" if roll < 0.43 else ("broadleaf" if roll < 0.82 else "shrub")
            species_positions[species].append(point)
    for species in ["conifer", "broadleaf", "shrub"]:
        _write_instances(species, species_positions[species])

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
        multimesh.set_instance_custom_data(i, Color(_rng.randf(), 0.82 if species == "conifer" else (1.0 if species == "broadleaf" else 0.42), 0.0, 1.0))

func _on_quality_changed(_quality: String, preset: Dictionary) -> void:
    var low := _quality == "low"
    for species in ["conifer", "broadleaf", "shrub"]:
        var material: ShaderMaterial = _materials[species]
        material.set_shader_parameter("wind_amplitude", 0.055 if low else 0.12)
        material.set_shader_parameter("wind_frequency", 0.62 if low else 0.72)
        material.set_shader_parameter("gust_strength", 0.16 if low else 0.28)
        material.set_shader_parameter("wind_enabled", 0.0 if bool(preset.get("foliage_wind_disabled", false)) else 1.0)
        var batch: MultiMeshInstance3D = _instances[species]
        batch.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_ON if bool(preset.get("shadows", false)) else GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
