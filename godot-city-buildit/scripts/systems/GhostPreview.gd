extends Node3D

const PlacementGeometry = preload("res://scripts/systems/BuildingPlacementGeometry.gd")
const BuildingScene = preload("res://scenes/buildings/Building.tscn")

const FLOAT_HEIGHT := 0.48
const FLOAT_AMPLITUDE := 0.055
const FLOAT_SPEED := 2.35
const FOLLOW_SPEED := 22.0

var ghost_mesh: MeshInstance3D
var preview_building: Node3D
var preview_key := ""
var ghost_material: StandardMaterial3D
var footprint_root: Node3D
var footprint_fill: MeshInstance3D
var footprint_glow: MeshInstance3D
var footprint_edges: Array[MeshInstance3D] = []
var footprint_corners: Array[MeshInstance3D] = []
var footprint_fill_material: ShaderMaterial
var footprint_edge_material: StandardMaterial3D
var footprint_corner_material: StandardMaterial3D
var confirmation_ring: MeshInstance3D
var _confirmation_base_scale := Vector3.ONE
var coverage_preview_root: Node3D
var coverage_disc: MeshInstance3D
var coverage_ring: MeshInstance3D
var is_valid := false
var current_coverage_radius := -1.0
var smart_guide_x: MeshInstance3D
var smart_guide_z: MeshInstance3D
var _target_position := Vector3.ZERO
var _target_rotation := 0.0
var _local_footprint_size := Vector2i(2, 2)
var _has_target := false
var _elapsed := 0.0
var _hide_tween: Tween

func _ready() -> void:
	visible = false
	if DisplayServer.get_name() == "headless":
		return
	_build_footprint()
	_build_confirmation_ring()
	_build_smart_guides()
	_build_coverage_preview()

func _process(delta: float) -> void:
	if not visible or DisplayServer.get_name() == "headless":
		return
	_elapsed += delta
	if _has_target:
		var blend := 1.0 - exp(-FOLLOW_SPEED * delta)
		global_position = global_position.lerp(_target_position, blend)
		rotation.y = lerp_angle(rotation.y, _target_rotation, blend)
	if is_instance_valid(preview_building):
		preview_building.position.y = FLOAT_HEIGHT + sin(_elapsed * FLOAT_SPEED) * FLOAT_AMPLITUDE
		var breath := 1.0 + sin(_elapsed * 1.65) * 0.004
		preview_building.scale = Vector3.ONE * breath
	if is_instance_valid(footprint_edge_material):
		var pulse := 0.72 + sin(_elapsed * 3.2) * 0.12
		var edge_color := footprint_edge_material.albedo_color
		edge_color.a = pulse
		footprint_edge_material.albedo_color = edge_color
	if is_instance_valid(footprint_corner_material):
		var corner_color := footprint_corner_material.albedo_color
		corner_color.a = 0.72 + sin(_elapsed * 3.2 + 0.8) * 0.16
		footprint_corner_material.albedo_color = corner_color

func set_building_definition(definition: Dictionary, rotation_y: float = 0.0) -> void:
	if DisplayServer.get_name() == "headless":
		return
	var model_path := str(definition.get("model_path", ""))
	var building_name := str(definition.get("name", "Building"))
	var size: Vector2i = definition.get("size", Vector2i(2, 2))
	var rotation_quarters := posmod(roundi(rotation_y / (PI * 0.5)), 4)
	var key := "%s|%s|%s|%s|%d" % [building_name, model_path, str(size), str(definition.get("category", "")), rotation_quarters]
	if key == preview_key and is_instance_valid(preview_building):
		return
	preview_key = key
	var preview_definition := definition.duplicate(true)
	if posmod(rotation_quarters, 2) == 1:
		preview_definition["size"] = Vector2i(size.y, size.x)
	if is_instance_valid(preview_building):
		preview_building.queue_free()
		preview_building = null
	var instance := BuildingScene.instantiate()
	if not is_instance_valid(instance):
		return
	preview_building = instance as Node3D
	preview_building.name = "BuildingGhostModel"
	add_child(preview_building)
	preview_building.set_process(false)
	preview_building.set_physics_process(false)
	preview_building.set("definition", preview_definition)
	preview_building.set("upgrade_stage", 1)
	if preview_building.has_method("_create_visual"):
		preview_building.call("_create_visual")
	for child_name in ["ScaffoldRoot", "HardHat"]:
		var child := preview_building.get_node_or_null(NodePath(child_name))
		if is_instance_valid(child):
			child.visible = false
	for child_name in ["NameLabel", "StageLabel", "ProductionIcon", "ReadyItemThumbnail", "ActionNotification"]:
		var child := preview_building.get_node_or_null(NodePath(child_name))
		if is_instance_valid(child):
			child.visible = false
	var mesh_root := preview_building.get_node_or_null("MeshRoot")
	if is_instance_valid(mesh_root):
		_apply_ghost_overlay(mesh_root)
	preview_building.position = Vector3(0.0, FLOAT_HEIGHT, 0.0)
	preview_building.rotation = Vector3.ZERO

func _apply_ghost_overlay(node: Node) -> void:
	if node is GeometryInstance3D:
		if ghost_material == null:
			ghost_material = StandardMaterial3D.new()
			ghost_material.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
			ghost_material.albedo_color = Color(0.78, 0.91, 1.0, 0.62)
			ghost_material.shading_mode = BaseMaterial3D.SHADING_MODE_PER_PIXEL
			ghost_material.roughness = 0.78
		node.material_overlay = ghost_material
	for child in node.get_children():
		_apply_ghost_overlay(child)

func _build_footprint() -> void:
	footprint_root = Node3D.new()
	footprint_root.name = "SmartFootprint"
	add_child(footprint_root)

	var gradient_shader := Shader.new()
	gradient_shader.code = """
shader_type spatial;
render_mode unshaded, cull_disabled, depth_draw_never;
uniform vec4 tint : source_color = vec4(0.12, 0.88, 0.72, 0.34);
void fragment() {
	vec2 centered = (UV - vec2(0.5)) * 2.0;
	float edge_distance = min(min(UV.x, 1.0 - UV.x), min(UV.y, 1.0 - UV.y));
	float edge_fade = smoothstep(0.0, 0.075, edge_distance);
	float radial = 1.0 - smoothstep(0.18, 1.0, length(centered));
	ALBEDO = tint.rgb;
	EMISSION = tint.rgb * 0.22;
	ALPHA = tint.a * edge_fade * (0.28 + radial * 0.62);
}
"""
	footprint_fill_material = ShaderMaterial.new()
	footprint_fill_material.shader = gradient_shader
	footprint_fill_material.set_shader_parameter("tint", Color(0.12, 0.88, 0.72, 0.42))

	var fill_plane := PlaneMesh.new()
	fill_plane.size = Vector2(4.0, 4.0)
	footprint_fill = MeshInstance3D.new()
	footprint_fill.name = "FootprintSurface"
	footprint_fill.mesh = fill_plane
	footprint_fill.material_override = footprint_fill_material
	footprint_fill.position.y = 0.045
	footprint_root.add_child(footprint_fill)

	var glow_material := StandardMaterial3D.new()
	glow_material.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	glow_material.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	glow_material.albedo_color = Color(0.10, 0.84, 0.72, 0.075)
	glow_material.emission_enabled = true
	glow_material.emission = Color(0.08, 0.72, 0.62)
	glow_material.emission_energy_multiplier = 0.35
	var glow_plane := PlaneMesh.new()
	glow_plane.size = Vector2(4.5, 4.5)
	footprint_glow = MeshInstance3D.new()
	footprint_glow.name = "GroundGlow"
	footprint_glow.mesh = glow_plane
	footprint_glow.material_override = glow_material
	footprint_glow.position.y = 0.018
	footprint_root.add_child(footprint_glow)

	footprint_edge_material = StandardMaterial3D.new()
	footprint_edge_material.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	footprint_edge_material.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	footprint_edge_material.albedo_color = Color(0.20, 1.0, 0.78, 0.82)
	footprint_edge_material.emission_enabled = true
	footprint_edge_material.emission = Color(0.08, 0.92, 0.70)
	footprint_edge_material.emission_energy_multiplier = 0.8
	for edge_index in 4:
		var edge := MeshInstance3D.new()
		edge.name = "FootprintEdge%d" % edge_index
		var beam := BoxMesh.new()
		beam.size = Vector3(4.0, 0.025, 0.035) if edge_index < 2 else Vector3(0.035, 0.025, 4.0)
		edge.mesh = beam
		edge.material_override = footprint_edge_material
		edge.position.y = 0.075
		footprint_root.add_child(edge)
		footprint_edges.append(edge)

	footprint_corner_material = StandardMaterial3D.new()
	footprint_corner_material.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	footprint_corner_material.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	footprint_corner_material.albedo_color = Color(0.55, 1.0, 0.88, 0.86)
	footprint_corner_material.emission_enabled = true
	footprint_corner_material.emission = Color(0.20, 1.0, 0.82)
	footprint_corner_material.emission_energy_multiplier = 0.9
	for corner_index in 4:
		var corner := MeshInstance3D.new()
		corner.name = "FootprintCorner%d" % corner_index
		var pip := SphereMesh.new()
		pip.radius = 0.075
		pip.height = 0.055
		pip.radial_segments = 8
		pip.rings = 4
		corner.mesh = pip
		corner.material_override = footprint_corner_material
		corner.position.y = 0.095
		footprint_root.add_child(corner)
		footprint_corners.append(corner)

func _update_footprint_geometry(size: Vector2i) -> void:
	var width := maxf(0.5, float(size.x) * BuildManager.GRID_SIZE)
	var depth := maxf(0.5, float(size.y) * BuildManager.GRID_SIZE)
	_confirmation_base_scale = Vector3(width * 0.55, 1.0, depth * 0.55)
	var fill_plane := footprint_fill.mesh as PlaneMesh
	fill_plane.size = Vector2(width, depth)
	var glow_plane := footprint_glow.mesh as PlaneMesh
	glow_plane.size = Vector2(width + 0.65, depth + 0.65)
	for i in 4:
		var edge := footprint_edges[i]
		var beam := edge.mesh as BoxMesh
		if i < 2:
			beam.size = Vector3(width, 0.025, 0.035)
			edge.position = Vector3(0.0, 0.075, -depth * 0.5 if i == 0 else depth * 0.5)
		else:
			beam.size = Vector3(0.035, 0.025, depth)
			edge.position = Vector3(-width * 0.5 if i == 2 else width * 0.5, 0.075, 0.0)
	var positions := [
		Vector3(-width * 0.5, 0.095, -depth * 0.5),
		Vector3(width * 0.5, 0.095, -depth * 0.5),
		Vector3(-width * 0.5, 0.095, depth * 0.5),
		Vector3(width * 0.5, 0.095, depth * 0.5)
	]
	for i in mini(footprint_corners.size(), positions.size()):
		footprint_corners[i].position = positions[i]

func _set_validity(valid: bool) -> void:
	is_valid = valid
	var tint := Color(0.10, 0.88, 0.70, 0.42) if valid else Color(1.0, 0.34, 0.20, 0.42)
	var edge := Color(0.20, 1.0, 0.78, 0.82) if valid else Color(1.0, 0.48, 0.30, 0.84)
	var glow := Color(0.08, 0.76, 0.62, 0.075) if valid else Color(0.92, 0.20, 0.10, 0.075)
	if is_instance_valid(footprint_fill_material):
		footprint_fill_material.set_shader_parameter("tint", tint)
	if is_instance_valid(footprint_edge_material):
		footprint_edge_material.albedo_color = edge
		footprint_edge_material.emission = edge
	if is_instance_valid(footprint_corner_material):
		footprint_corner_material.albedo_color = edge.lightened(0.18)
	if is_instance_valid(footprint_glow) and footprint_glow.material_override is StandardMaterial3D:
		var glow_material := footprint_glow.material_override as StandardMaterial3D
		glow_material.albedo_color = glow
		glow_material.emission = glow
	if is_instance_valid(ghost_material):
		ghost_material.albedo_color = Color(0.78, 0.91, 1.0, 0.62) if valid else Color(1.0, 0.84, 0.78, 0.60)

func _build_confirmation_ring() -> void:
	confirmation_ring = MeshInstance3D.new()
	confirmation_ring.name = "PlacementConfirmationRipple"
	var ring := TorusMesh.new()
	ring.inner_radius = 0.92
	ring.outer_radius = 1.0
	ring.rings = 32
	ring.ring_segments = 8
	confirmation_ring.mesh = ring
	var material := StandardMaterial3D.new()
	material.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	material.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	material.albedo_color = Color(0.34, 1.0, 0.78, 0.72)
	material.emission_enabled = true
	material.emission = Color(0.18, 1.0, 0.72)
	material.emission_energy_multiplier = 1.0
	confirmation_ring.material_override = material
	confirmation_ring.position.y = 0.11
	confirmation_ring.visible = false
	add_child(confirmation_ring)

func play_placement_confirmation() -> void:
	if not is_instance_valid(confirmation_ring):
		return
	var material := confirmation_ring.material_override as StandardMaterial3D
	var ring_color := material.albedo_color
	ring_color.a = 0.72
	material.albedo_color = ring_color
	confirmation_ring.visible = true
	confirmation_ring.scale = _confirmation_base_scale * 0.45
	var tween := create_tween().set_parallel(true)
	tween.tween_property(confirmation_ring, "scale", _confirmation_base_scale * 1.55, 0.28).set_trans(Tween.TRANS_CUBIC).set_ease(Tween.EASE_OUT)
	tween.tween_property(material, "albedo_color:a", 0.0, 0.28).set_trans(Tween.TRANS_CUBIC).set_ease(Tween.EASE_OUT)

func _build_smart_guides() -> void:
	var guide_material := StandardMaterial3D.new()
	guide_material.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	guide_material.albedo_color = Color(0.10, 0.88, 1.0, 0.62)
	guide_material.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	smart_guide_x = MeshInstance3D.new()
	smart_guide_x.name = "SmartGuideX"
	var x_mesh := BoxMesh.new()
	x_mesh.size = Vector3(0.025, 0.012, 40.0)
	smart_guide_x.mesh = x_mesh
	smart_guide_x.material_override = guide_material
	smart_guide_x.visible = false
	add_child(smart_guide_x)
	smart_guide_z = MeshInstance3D.new()
	smart_guide_z.name = "SmartGuideZ"
	var z_mesh := BoxMesh.new()
	z_mesh.size = Vector3(40.0, 0.012, 0.025)
	smart_guide_z.mesh = z_mesh
	smart_guide_z.material_override = guide_material
	smart_guide_z.visible = false
	add_child(smart_guide_z)

func set_smart_guides(data: Dictionary) -> void:
	if not is_instance_valid(smart_guide_x) or not is_instance_valid(smart_guide_z):
		return
	smart_guide_x.visible = bool(data.get("guide_x", false))
	smart_guide_z.visible = bool(data.get("guide_z", false))
	if smart_guide_x.visible:
		smart_guide_x.position = Vector3(-float(_local_footprint_size.x) * BuildManager.GRID_SIZE * 0.5, 0.09, 0.0)
	if smart_guide_z.visible:
		smart_guide_z.position = Vector3(0.0, 0.09, -float(_local_footprint_size.y) * BuildManager.GRID_SIZE * 0.5)

func _build_coverage_preview() -> void:
	coverage_preview_root = Node3D.new()
	coverage_preview_root.name = "EmergencyCoveragePreview"
	coverage_preview_root.visible = false
	add_child(coverage_preview_root)
	coverage_disc = MeshInstance3D.new()
	coverage_disc.name = "CoverageArea"
	var disc := CylinderMesh.new()
	disc.top_radius = 1.0
	disc.bottom_radius = 1.0
	disc.height = 0.025
	disc.radial_segments = 48
	coverage_disc.mesh = disc
	coverage_disc.position.y = -0.02
	var disc_material := StandardMaterial3D.new()
	disc_material.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	disc_material.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	disc_material.albedo_color = Color(0.08, 0.82, 0.91, 0.13)
	disc_material.cull_mode = BaseMaterial3D.CULL_DISABLED
	disc_material.render_priority = 1
	coverage_disc.material_override = disc_material
	coverage_preview_root.add_child(coverage_disc)
	coverage_ring = MeshInstance3D.new()
	coverage_ring.name = "CoverageBoundary"
	var ring := TorusMesh.new()
	ring.inner_radius = 0.985
	ring.outer_radius = 1.0
	ring.rings = 48
	ring.ring_segments = 8
	coverage_ring.mesh = ring
	coverage_ring.position.y = 0.0
	var ring_material := StandardMaterial3D.new()
	ring_material.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	ring_material.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	ring_material.albedo_color = Color(0.12, 0.94, 1.0, 0.82)
	ring_material.cull_mode = BaseMaterial3D.CULL_DISABLED
	ring_material.render_priority = 2
	coverage_ring.material_override = ring_material
	coverage_preview_root.add_child(coverage_ring)

static func get_coverage_preview_data(definition: Dictionary) -> Dictionary:
	if int(definition.get("power", 0)) > 0:
		return {"visible": true, "radius": ServiceManager.coverage_radius, "disc_color": Color(0.92, 0.66, 0.10, 0.16), "ring_color": Color(1.0, 0.76, 0.16, 0.96)}
	if int(definition.get("water", 0)) > 0:
		return {"visible": true, "radius": ServiceManager.coverage_radius, "disc_color": Color(0.08, 0.42, 0.92, 0.16), "ring_color": Color(0.20, 0.62, 1.0, 0.96)}
	if int(definition.get("fire", 0)) > 0:
		return {"visible": true, "radius": FireHazardManager.get_coverage_radius_world(definition), "disc_color": Color(0.08, 0.82, 0.91, 0.13), "ring_color": Color(0.12, 0.94, 1.0, 0.92)}
	if int(definition.get("police", 0)) > 0:
		var radius := float(definition.get("coverage_tiles", 15)) * float(BuildManager.GRID_SIZE)
		return {"visible": true, "radius": radius, "disc_color": Color(0.10, 0.22, 0.72, 0.15), "ring_color": Color(0.18, 0.38, 0.98, 0.95)}
	if int(definition.get("health", 0)) > 0:
		var radius := float(definition.get("coverage_tiles", 15)) * float(BuildManager.GRID_SIZE)
		return {"visible": true, "radius": radius, "disc_color": Color(0.12, 0.72, 0.48, 0.16), "ring_color": Color(0.20, 0.96, 0.62, 0.96)}
	var service_group := str(definition.get("service_group", ""))
	if service_group == "sewage" or service_group == "waste":
		return {"visible": false, "radius": -1.0, "network_required": true, "network_scope": "citywide"}
	return {"visible": false, "radius": -1.0}

func _update_coverage_preview(definition: Dictionary) -> void:
	if not is_instance_valid(coverage_preview_root):
		return
	var preview: Dictionary = get_coverage_preview_data(definition)
	coverage_preview_root.visible = bool(preview.get("visible", false))
	if not coverage_preview_root.visible:
		current_coverage_radius = -1.0
		return
	var radius := float(preview.get("radius", 0.0))
	var disc_material := coverage_disc.material_override as StandardMaterial3D
	var ring_material := coverage_ring.material_override as StandardMaterial3D
	disc_material.albedo_color = preview["disc_color"]
	ring_material.albedo_color = preview["ring_color"]
	if is_equal_approx(radius, current_coverage_radius):
		return
	current_coverage_radius = radius
	coverage_disc.scale = Vector3(radius, 1.0, radius)
	coverage_ring.scale = Vector3(radius, 1.0, radius)

func show_at(world_pos: Vector3, size: Vector2i = Vector2i(2, 2), valid: bool = true, definition: Dictionary = {}, rotation_y: float = 0.0) -> void:
	var origin := PlacementGeometry.world_to_footprint_origin(world_pos, size)
	show_at_world_origin(origin, size, valid, definition, rotation_y)

func show_at_world_origin(origin: Vector2, size: Vector2i, valid: bool = true, definition: Dictionary = {}, rotation_y: float = 0.0) -> void:
	if DisplayServer.get_name() == "headless":
		return
	if footprint_root == null:
		return
	if is_instance_valid(_hide_tween):
		_hide_tween.kill()
		_hide_tween = null
	scale = Vector3.ONE
	if not definition.is_empty():
		set_building_definition(definition, rotation_y)
	var rotated := posmod(roundi(rotation_y / (PI * 0.5)), 2) == 1
	var local_size := Vector2i(size.y, size.x) if rotated else size
	_local_footprint_size = local_size
	_update_footprint_geometry(local_size)
	_target_position = Vector3(origin.x + float(size.x) * BuildManager.GRID_SIZE * 0.5, 0.0, origin.y + float(size.y) * BuildManager.GRID_SIZE * 0.5)
	_target_rotation = rotation_y
	if not _has_target:
		global_position = _target_position
		rotation.y = rotation_y
		_has_target = true
	visible = true
	_set_validity(valid)
	_update_coverage_preview(definition)
	if is_instance_valid(smart_guide_x):
		smart_guide_x.position.y = 0.09
	if is_instance_valid(smart_guide_z):
		smart_guide_z.position.y = 0.09

func set_placement_valid(valid: bool) -> void:
	_set_validity(valid)

func hide_ghost() -> void:
	if not visible:
		return
	if is_instance_valid(_hide_tween):
		_hide_tween.kill()
	_hide_tween = create_tween()
	_hide_tween.tween_property(self, "scale", Vector3.ONE * 0.94, 0.30).set_trans(Tween.TRANS_CUBIC).set_ease(Tween.EASE_IN)
	_hide_tween.tween_callback(func():
		visible = false
		scale = Vector3.ONE
		_has_target = false
		if is_instance_valid(smart_guide_x):
			smart_guide_x.visible = false
		if is_instance_valid(smart_guide_z):
			smart_guide_z.visible = false
		if is_instance_valid(confirmation_ring):
			confirmation_ring.visible = false
	)

func _set_color(valid: bool) -> void:
	_set_validity(valid)
