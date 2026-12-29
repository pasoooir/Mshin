extends Node3D
class_name HighwayLandmarkDistrict

## Uses the owner-supplied glTF radio antenna as the sole skyline landmark beside the highway.
const DISTRICT_CENTER := Vector3(-164.0, 0.0, 4.0)
const DISTRICT_HALF_EXTENTS := Vector2(48.0, 66.0)
const BILLBOARD_POSITION := Vector3(-127.0, 0.0, 42.0)
const OWNER_TOWER_MODEL := "res://assets/3d/tower/Radio_Antenna_01.glb"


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
	# The previous FBX is no longer referenced or instantiated. Load the exact
	# owner-supplied GLB, including its embedded PBR textures and materials.
	var tower_scene := load(OWNER_TOWER_MODEL) as PackedScene
	if tower_scene == null:
		push_error("[HighwayLandmarkDistrict] Could not import the owner-supplied GLB: " + OWNER_TOWER_MODEL)
		return
	var imported_model := tower_scene.instantiate() as Node3D
	if imported_model == null:
		push_error("[HighwayLandmarkDistrict] FBX scene root must be a Node3D.")
		return
	# Keep imported transforms intact beneath a dedicated normalization pivot.
	var tower := Node3D.new()
	tower.name = "UserAuthoredTower"
	add_child(tower)
	imported_model.name = "ImportedGLBModel"
	# glTF 2.0 is Y-up. Keep the imported orientation, geometry, materials,
	# textures and real-world dimensions unchanged.
	tower.add_child(imported_model)
	_place_owner_tower_at_real_world_scale(tower)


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


func _place_owner_tower_at_real_world_scale(tower: Node3D) -> void:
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
		for surface_index in range(mesh_instance.mesh.get_surface_count()):
			var surface_material := mesh_instance.mesh.surface_get_material(surface_index)
			surface_materials.append(surface_material.resource_name if surface_material != null else "<none>")
		# Preserve the uploaded FBX materials and textures exactly. No generated
		# tint palette or surface overrides are applied to owner-authored geometry.
		print("[HighwayLandmarkDistrict][GLB_DIAGNOSTIC] mesh=%s class=%s local_bounds=%s campus_bounds=%s surfaces=%d materials=%s override=%s" % [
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
		push_error("[HighwayLandmarkDistrict] The imported GLB contains no renderable 3D mesh geometry.")
		tower.queue_free()
		return
	var bounds_center := combined_bounds.position + combined_bounds.size * 0.5
	# The supplied GLB is authored in real-world metres (22 m tall). Do not
	# normalize, rotate, recolor, replace materials, or otherwise reshape it.
	if combined_bounds.size.x > 82.0 or combined_bounds.size.z > 112.0:
		push_error("[HighwayLandmarkDistrict] Owner GLB exceeds the paved campus footprint at its authored scale: width=%.2fm depth=%.2fm" % [combined_bounds.size.x, combined_bounds.size.z])
		tower.queue_free()
		return
	tower.scale = Vector3.ONE
	tower.position = Vector3(
		DISTRICT_CENTER.x - bounds_center.x,
		-combined_bounds.position.y,
		DISTRICT_CENTER.z - bounds_center.z
	)
	print("[HighwayLandmarkDistrict] Owner GLB loaded at authored scale: meshes=%d bounds=%s" % [
		mesh_count,
		str(combined_bounds.size)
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
