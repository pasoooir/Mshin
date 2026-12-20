extends Node3D

const PlacementGeometry = preload("res://scripts/systems/BuildingPlacementGeometry.gd")

var ghost_mesh: MeshInstance3D
var coverage_preview_root: Node3D
var coverage_disc: MeshInstance3D
var coverage_ring: MeshInstance3D
var is_valid := false
var current_coverage_radius := -1.0
var smart_guide_x: MeshInstance3D
var smart_guide_z: MeshInstance3D

func _ready() -> void:
	visible = false
	if DisplayServer.get_name() == "headless":
		return
	ghost_mesh = MeshInstance3D.new()
	ghost_mesh.name = "BuildingGhost"
	var box := BoxMesh.new()
	box.size = Vector3(3.4, 1.8, 3.4)
	ghost_mesh.mesh = box
	add_child(ghost_mesh)
	_set_color(false)
	_build_smart_guides()
	_build_coverage_preview()

func _build_smart_guides() -> void:
	var guide_material := StandardMaterial3D.new()
	guide_material.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	guide_material.albedo_color = Color(0.10, 0.88, 1.0, 0.92)
	guide_material.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	guide_material.no_depth_test = true
	smart_guide_x = MeshInstance3D.new()
	smart_guide_x.name = "SmartGuideX"
	var x_mesh := BoxMesh.new()
	x_mesh.size = Vector3(0.035, 0.018, 40.0)
	smart_guide_x.mesh = x_mesh
	smart_guide_x.material_override = guide_material
	smart_guide_x.visible = false
	add_child(smart_guide_x)
	smart_guide_z = MeshInstance3D.new()
	smart_guide_z.name = "SmartGuideZ"
	var z_mesh := BoxMesh.new()
	z_mesh.size = Vector3(40.0, 0.018, 0.035)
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
		smart_guide_x.position = Vector3(-(ghost_mesh.mesh as BoxMesh).size.x * 0.5, -0.82, 0.0)
	if smart_guide_z.visible:
		smart_guide_z.position = Vector3(0.0, -0.82, -(ghost_mesh.mesh as BoxMesh).size.z * 0.5)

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
	disc.radial_segments = 64
	coverage_disc.mesh = disc
	coverage_disc.position.y = -0.91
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
	ring.rings = 64
	ring.ring_segments = 8
	coverage_ring.mesh = ring
	coverage_ring.position.y = -0.875
	var ring_material := StandardMaterial3D.new()
	ring_material.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	ring_material.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	ring_material.albedo_color = Color(0.12, 0.94, 1.0, 0.92)
	ring_material.cull_mode = BaseMaterial3D.CULL_DISABLED
	ring_material.render_priority = 2
	coverage_ring.material_override = ring_material
	coverage_preview_root.add_child(coverage_ring)

func show_at(world_pos: Vector3, size: Vector2i = Vector2i(2, 2), valid: bool = true, definition: Dictionary = {}, rotation_y: float = 0.0) -> void:
	if not is_instance_valid(ghost_mesh):
		return
	visible = true
	global_position = PlacementGeometry.footprint_center_world(BuildManager.world_to_grid(world_pos), size, 0.95)
	rotation.y = rotation_y
	var box := ghost_mesh.mesh as BoxMesh
	box.size = Vector3(size.x * BuildManager.GRID_SIZE * 0.88, 1.8, size.y * BuildManager.GRID_SIZE * 0.88)
	is_valid = valid
	_set_color(valid)
	_update_coverage_preview(definition)

func show_at_world_origin(origin: Vector2, size: Vector2i, valid: bool = true, definition: Dictionary = {}, rotation_y: float = 0.0) -> void:
	if not is_instance_valid(ghost_mesh):
		return
	visible = true
	global_position = Vector3(origin.x + float(size.x) * BuildManager.GRID_SIZE * 0.5, 0.95, origin.y + float(size.y) * BuildManager.GRID_SIZE * 0.5)
	rotation.y = rotation_y
	var box := ghost_mesh.mesh as BoxMesh
	var unrotated_size := Vector2i(size.y, size.x) if posmod(roundi(rotation_y / (PI * 0.5)), 2) == 1 else size
	box.size = Vector3(unrotated_size.x * BuildManager.GRID_SIZE, 1.8, unrotated_size.y * BuildManager.GRID_SIZE)
	is_valid = valid
	_set_color(valid)
	_update_coverage_preview(definition)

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

func hide_ghost() -> void:
	visible = false
	if is_instance_valid(smart_guide_x):
		smart_guide_x.visible = false
	if is_instance_valid(smart_guide_z):
		smart_guide_z.visible = false

func _set_color(valid: bool) -> void:
	var material := StandardMaterial3D.new()
	material.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	material.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	material.albedo_color = Color(0.15, 0.95, 0.3, 0.38) if valid else Color(0.95, 0.12, 0.12, 0.42)
	ghost_mesh.material_override = material
