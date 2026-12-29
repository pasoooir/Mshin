extends Node3D
class_name HighwayLandmarkDistrict

## Uses the owner's imported FBX as the sole skyline tower beside the highway.
const DISTRICT_CENTER := Vector3(-164.0, 0.0, 4.0)
const DISTRICT_HALF_EXTENTS := Vector2(48.0, 66.0)
const BILLBOARD_POSITION := Vector3(-127.0, 0.0, 42.0)
const USER_TOWER_MODEL := "res://tower/3d-model.fbx"
const USER_TOWER_TARGET_HEIGHT := 72.0


static func build(parent: Node3D) -> Node3D:
	var existing := parent.get_node_or_null("HighwayLandmarkDistrict") as Node3D
	if existing != null:
		return existing
	var district := HighwayLandmarkDistrict.new()
	district.name = "HighwayLandmarkDistrict"
	parent.add_child(district)
	return district


func _ready() -> void:
	_build_forecourt()
	_build_towers()
	_build_billboard()


func _material(color: Color, roughness: float = 0.82, metallic: float = 0.0) -> StandardMaterial3D:
	var material := StandardMaterial3D.new()
	material.albedo_color = color
	material.roughness = roughness
	material.metallic = metallic
	return material


func _add_box(parent: Node3D, node_name: String, dimensions: Vector3, world_position: Vector3, material: Material, cast_shadow: bool = false) -> MeshInstance3D:
	var instance := MeshInstance3D.new()
	instance.name = node_name
	var mesh := BoxMesh.new()
	mesh.size = dimensions
	instance.mesh = mesh
	instance.position = world_position
	instance.material_override = material
	instance.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_ON if cast_shadow else GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	parent.add_child(instance)
	return instance


func _build_forecourt() -> void:
	var pavement := _material(Color("#777D7C"), 0.94)
	var dark_paving := _material(Color("#555F61"), 0.96)
	var white_paint := _material(Color("#E7E4D8"), 0.82)
	_add_box(self, "LandmarkPavedCampus", Vector3(82.0, 0.11, 112.0), DISTRICT_CENTER + Vector3(0.0, 0.055, 0.0), pavement)
	_add_box(self, "LandmarkFrontApron", Vector3(13.0, 0.10, 92.0), Vector3(-122.5, 0.025, 4.0), dark_paving)
	# A restrained parking court gives the towers a believable street-level base.
	for row in range(2):
		var z_base := -39.0 + float(row) * 14.0
		for slot in range(8):
			var z := z_base + float(slot) * 3.4
			_add_box(self, "ParkingBay_%d_%d" % [row, slot], Vector3(0.075, 0.025, 2.65), Vector3(-145.0 + float(row) * 7.0, 0.025, z), white_paint)
	_add_box(self, "PedestrianPromenade", Vector3(5.0, 0.12, 104.0), Vector3(-119.0, 0.07, 4.0), _material(Color("#B9B6A9"), 0.95))


func _build_towers() -> void:
	# The three generated landmark meshes are intentionally gone. Load the
	# owner's actual FBX asset and use one centered, height-normalized instance.
	var tower_scene := load(USER_TOWER_MODEL) as PackedScene
	if tower_scene == null:
		push_error("[HighwayLandmarkDistrict] Could not import the owner-authored FBX: " + USER_TOWER_MODEL)
		return
	var imported_model := tower_scene.instantiate() as Node3D
	if imported_model == null:
		push_error("[HighwayLandmarkDistrict] FBX scene root must be a Node3D.")
		return
	# Keep imported transforms intact beneath a dedicated normalization pivot.
	var tower := Node3D.new()
	tower.name = "UserAuthoredTower"
	add_child(tower)
	imported_model.name = "ImportedFBXModel"
	# The FBX scene root contains a Z-up to Y-up conversion that rotates the
	# mesh back onto its side in Godot 4.3. Counter-rotate it before measuring.
	imported_model.rotation.x = PI * 0.5
	tower.add_child(imported_model)
	_fit_user_tower_to_campus(tower)


func _transform_aabb(source_bounds: AABB, transform: Transform3D) -> AABB:
	var first_corner := transform * source_bounds.position
	var result := AABB(first_corner, Vector3.ZERO)
	for x_index in range(2):
		for y_index in range(2):
			for z_index in range(2):
				var corner := source_bounds.position + Vector3(
					source_bounds.size.x * float(x_index),
					source_bounds.size.y * float(y_index),
					source_bounds.size.z * float(z_index)
				)
				result = result.expand(transform * corner)
	return result


func _fit_user_tower_to_campus(tower: Node3D) -> void:
	var combined_bounds := AABB()
	var has_bounds := false
	var tower_inverse := tower.global_transform.affine_inverse()
	var mesh_count := 0
	for candidate in tower.find_children("*", "MeshInstance3D", true, false):
		var mesh_instance := candidate as MeshInstance3D
		if mesh_instance == null or mesh_instance.mesh == null:
			continue
		var relative_transform := tower_inverse * mesh_instance.global_transform
		var local_bounds := mesh_instance.get_aabb()
		var mesh_bounds: AABB = _transform_aabb(local_bounds, relative_transform)
		var surface_materials: Array[String] = []
		var facade_palette: Array[Color] = [
			Color("#7896A8"), Color("#34556D"), Color("#B8C7D0"),
			Color("#506F84"), Color("#91AAB8"), Color("#263F52")
		]
		for surface_index in range(mesh_instance.mesh.get_surface_count()):
			var surface_material := mesh_instance.mesh.surface_get_material(surface_index)
			surface_materials.append(surface_material.resource_name if surface_material != null else "<none>")
			# Preserve each imported surface/texture, but apply a deliberate
			# glass-and-steel tint palette so the model does not render as a
			# featureless white mass when its source materials lack texture maps.
			var facade_material: StandardMaterial3D
			var standard_material := surface_material as StandardMaterial3D
			if standard_material != null:
				facade_material = standard_material.duplicate() as StandardMaterial3D
			else:
				facade_material = StandardMaterial3D.new()
			facade_material.albedo_color = facade_palette[surface_index % facade_palette.size()]
			facade_material.metallic = 0.38
			facade_material.roughness = 0.32
			mesh_instance.set_surface_override_material(surface_index, facade_material)
		print("[HighwayLandmarkDistrict][FBX_DIAGNOSTIC] mesh=%s class=%s local_bounds=%s campus_bounds=%s surfaces=%d materials=%s override=%s" % [
			mesh_instance.name,
			mesh_instance.mesh.get_class(),
			str(local_bounds.size),
			str(mesh_bounds.size),
			mesh_instance.mesh.get_surface_count(),
			str(surface_materials),
			str(mesh_instance.material_override)
		])
		combined_bounds = mesh_bounds if not has_bounds else combined_bounds.merge(mesh_bounds)
		has_bounds = true
		mesh_count += 1
	if not has_bounds or combined_bounds.size.y <= 0.01:
		push_error("[HighwayLandmarkDistrict] The imported FBX contains no renderable 3D mesh geometry.")
		tower.queue_free()
		return
	var scale_factor := USER_TOWER_TARGET_HEIGHT / combined_bounds.size.y
	var bounds_center := combined_bounds.position + combined_bounds.size * 0.5
	var fitted_width := combined_bounds.size.x * scale_factor
	var fitted_depth := combined_bounds.size.z * scale_factor
	# Keep the new owner FBX at its original proportions and fit it against
	# the actual paved forecourt, rather than the previous model's smaller limits.
	if fitted_width > 82.0 or fitted_depth > 112.0:
		push_error("[HighwayLandmarkDistrict] Owner FBX exceeds the paved campus footprint after uniform normalization: width=%.2fm depth=%.2fm scale=%.4f" % [fitted_width, fitted_depth, scale_factor])
		tower.queue_free()
		return
	tower.scale = Vector3.ONE * scale_factor
	tower.position = Vector3(
		DISTRICT_CENTER.x - bounds_center.x * scale_factor,
		-combined_bounds.position.y * scale_factor,
		DISTRICT_CENTER.z - bounds_center.z * scale_factor
	)
	print("[HighwayLandmarkDistrict] Owner FBX loaded: meshes=%d height=%.2fm scale=%.4f" % [
		mesh_count,
		USER_TOWER_TARGET_HEIGHT,
		scale_factor
	])


func _build_billboard() -> void:
	var steel := _material(Color("#48535A"), 0.42, 0.68)
	var concrete := _material(Color("#9A9A90"), 0.92)
	var frame := _material(Color("#D4D8D7"), 0.38, 0.72)
	var screen_material := _material(Color("#8BC8E8"), 0.28, 0.12)
	_add_box(self, "BillboardConcreteFooting", Vector3(3.2, 0.65, 22.0), BILLBOARD_POSITION + Vector3(0.0, 0.325, 0.0), concrete)
	for side in [-1.0, 1.0]:
		_add_box(self, "BillboardSteelLeg_%s" % ("A" if side < 0.0 else "B"), Vector3(0.72, 11.2, 0.82), BILLBOARD_POSITION + Vector3(0.0, 5.6, side * 7.6), steel)
		_add_box(self, "BillboardLegBrace_%s" % ("A" if side < 0.0 else "B"), Vector3(0.55, 0.55, 11.0), BILLBOARD_POSITION + Vector3(0.0, 5.8, side * 7.6), steel)
	_add_box(self, "BillboardRearServiceFrame", Vector3(0.85, 9.2, 19.2), BILLBOARD_POSITION + Vector3(0.0, 13.4, 0.0), steel)
	_add_box(self, "BillboardDisplayPanel", Vector3(0.72, 8.6, 18.4), BILLBOARD_POSITION + Vector3(0.48, 13.4, 0.0), frame)
	# The display faces the motorway (+X). It is a 3D emissive panel, not a
	# camera-facing sprite or a flat billboard image.
	var screen := QuadMesh.new()
	screen.size = Vector2(17.3, 7.5)
	var screen_instance := MeshInstance3D.new()
	screen_instance.name = "BillboardEmissiveDisplay"
	screen_instance.mesh = screen
	screen_instance.position = BILLBOARD_POSITION + Vector3(0.855, 13.4, 0.0)
	screen_instance.rotation.y = PI * 0.5
	screen_material.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	screen_material.emission_enabled = true
	screen_material.emission = Color("#6EAED6")
	screen_material.emission_energy_multiplier = 0.42
	screen_instance.material_override = screen_material
	screen_instance.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(screen_instance)
	var skyline_material := _material(Color("#315A78"), 0.78)
	var skyline_heights := [2.0, 3.8, 2.7, 5.1, 6.0, 3.1, 4.5, 2.4, 3.7, 5.4, 2.6]
	for index in range(skyline_heights.size()):
		var height := float(skyline_heights[index])
		var z := -7.3 + float(index) * 1.45
		_add_box(self, "BillboardSkyline_%02d" % index, Vector3(0.16, height, 0.72), BILLBOARD_POSITION + Vector3(0.94, 10.1 + height * 0.5, z), skyline_material)
	_add_box(self, "BillboardDisplayLowerBand", Vector3(0.12, 0.65, 16.7), BILLBOARD_POSITION + Vector3(0.96, 9.9, 0.0), _material(Color("#233D54"), 0.62))
	var top_light_material := _material(Color("#D8EDFF"), 0.32, 0.08)
	top_light_material.emission_enabled = true
	top_light_material.emission = Color("#B9DFFF")
	top_light_material.emission_energy_multiplier = 0.7
	_add_box(self, "BillboardTopLightBar", Vector3(0.16, 0.12, 16.8), BILLBOARD_POSITION + Vector3(0.96, 17.82, 0.0), top_light_material)
