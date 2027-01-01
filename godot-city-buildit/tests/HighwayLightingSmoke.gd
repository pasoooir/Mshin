extends SceneTree

const HighwayLightingScript = preload("res://scripts/world/roads/HighwayLighting.gd")
const HighwaySystemScript = preload("res://scripts/world/roads/HighwaySystem.gd")


func _initialize() -> void:
	call_deferred("_run")


func _run() -> void:
	var scene_root := Node3D.new()
	var world := Node3D.new()
	world.name = "World"
	scene_root.add_child(world)
	var key_light := DirectionalLight3D.new()
	key_light.name = "DirectionalLight3D"
	world.add_child(key_light)
	var presentation := Node3D.new()
	presentation.name = "WorldPresentation"
	world.add_child(presentation)
	var environment_node := WorldEnvironment.new()
	environment_node.name = "WorldEnvironment"
	var environment := Environment.new()
	environment.background_mode = Environment.BG_SKY
	var sky := Sky.new()
	sky.sky_material = ProceduralSkyMaterial.new()
	environment.sky = sky
	environment_node.environment = environment
	presentation.add_child(environment_node)

	var highway := Node3D.new()
	highway.name = "CoastalHighway"
	presentation.add_child(highway)
	# Match the two production carriageway surface nodes that HighwayLighting
	# decorates after HighwaySystem has created the road ribbons. Build a tiny
	# explicit ArrayMesh so the headless dummy renderer never has to lazily
	# generate primitive mesh surfaces during teardown.
	var fixture_mesh := ArrayMesh.new()
	var fixture_arrays: Array = []
	fixture_arrays.resize(Mesh.ARRAY_MAX)
	fixture_arrays[Mesh.ARRAY_VERTEX] = PackedVector3Array([
		Vector3(-1.0, 0.0, -1.0), Vector3(1.0, 0.0, -1.0), Vector3(0.0, 0.0, 1.0)
	])
	fixture_arrays[Mesh.ARRAY_NORMAL] = PackedVector3Array([
		Vector3.UP, Vector3.UP, Vector3.UP
	])
	fixture_arrays[Mesh.ARRAY_INDEX] = PackedInt32Array([0, 1, 2])
	fixture_mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, fixture_arrays)
	for direction in ["Westbound", "Eastbound"]:
		var asphalt_surface := MeshInstance3D.new()
		asphalt_surface.name = "HighwayCarriageway_%sSurface" % direction
		asphalt_surface.mesh = fixture_mesh
		asphalt_surface.material_override = StandardMaterial3D.new()
		highway.add_child(asphalt_surface)
	var lighting := HighwayLightingScript.new()
	lighting.name = "HighwayLighting"
	highway.add_child(lighting)
	lighting.build()

	var pole_batches := lighting.find_children("HighwayPoleBatch_*", "MultiMeshInstance3D", true, false)
	var fixture_batches := lighting.find_children("HighwayLEDHeadBatch_*", "MultiMeshInstance3D", true, false)
	var lights := lighting.find_children("HighwayLEDLight_*", "OmniLight3D", true, false)
	var asphalt_surfaces := highway.find_children("HighwayCarriageway_*Surface", "MeshInstance3D", true, false)
	if asphalt_surfaces.size() != 2:
		push_error("[HighwayLightingSmoke] Both highway carriageways must expose their own asphalt surface.")
		quit(1)
		return
	var asphalt_materials: Array[StandardMaterial3D] = []
	for surface_node in asphalt_surfaces:
		var surface := surface_node as MeshInstance3D
		var asphalt_material := surface.material_override as StandardMaterial3D
		if asphalt_material == null or not asphalt_material.emission_enabled:
			push_error("[HighwayLightingSmoke] Highway asphalt must use an isolated emissive material for the night-light pass.")
			quit(1)
			return
		asphalt_materials.append(asphalt_material)
	if pole_batches.size() != 2 or fixture_batches.size() != 2:
		push_error("[HighwayLightingSmoke] Two batched pole rows and two LED fixture batches are required")
		quit(1)
		return
	for batch in pole_batches:
		var multi := (batch as MultiMeshInstance3D).multimesh
		if multi == null or multi.instance_count != HighwayLightingScript.POLE_Z_POSITIONS.size():
			push_error("[HighwayLightingSmoke] Pole instances must be complete and MultiMesh-batched")
			quit(1)
			return
		for instance_index in range(multi.instance_count):
			var pole_transform := multi.get_instance_transform(instance_index)
			if absf(pole_transform.origin.x - HighwaySystemScript.HIGHWAY_CENTER_X) < 17.5:
				push_error("[HighwayLightingSmoke] Physical pole bases must stay beyond the shoulder safety edge")
				quit(1)
				return
	for batch in pole_batches:
		var pole_batch := batch as MultiMeshInstance3D
		var pole_material := pole_batch.material_override as StandardMaterial3D
		if pole_material == null or pole_material.metallic < 0.7 or pole_material.roughness > 0.5:
			push_error("[HighwayLightingSmoke] Steel poles must use the shared metallic industrial material")
			quit(1)
			return
	for index in range(1, HighwayLightingScript.LIGHT_Z_POSITIONS.size()):
		var spacing := HighwayLightingScript.LIGHT_Z_POSITIONS[index] - HighwayLightingScript.LIGHT_Z_POSITIONS[index - 1]
		if not is_equal_approx(spacing, 144.0):
			push_error("[HighwayLightingSmoke] Light positions must form a uniform 144m spacing; got %.2f" % spacing)
			quit(1)
			return
	if HighwayLightingScript.LIGHT_Z_POSITIONS.front() > -350.0 or HighwayLightingScript.LIGHT_Z_POSITIONS.back() < 350.0:
		push_error("[HighwayLightingSmoke] Lighting must cover the full central highway run while leaving tunnel portals clear")
		quit(1)
		return
	if lights.size() != 12:
		push_error("[HighwayLightingSmoke] Expected exactly twelve shadowless motorway illumination lights; got %d" % lights.size())
		quit(1)
		return
	for light_node in lights:
		var light := light_node as OmniLight3D
		if light.shadow_enabled or light.omni_range < 120.0:
			push_error("[HighwayLightingSmoke] Highway lights must have broad coverage and no shadow maps")
			quit(1)
			return
		if absf(light.position.x - HighwaySystemScript.HIGHWAY_CENTER_X) < 8.0 or absf(light.position.x - HighwaySystemScript.HIGHWAY_CENTER_X) > 12.0:
			push_error("[HighwayLightingSmoke] Luminaires must be centered above their assigned carriageways")
			quit(1)
			return

	root.add_child(scene_root)
	var manager := root.get_node_or_null("DayNightWeatherManager")
	if not is_instance_valid(manager) or not manager.bind_to_scene(scene_root):
		push_error("[HighwayLightingSmoke] DayNightWeatherManager must bind to the production world hierarchy")
		quit(1)
		return
	manager.set_cycle_enabled(false)
	manager.set_time_hours(12.0)
	for asphalt_material in asphalt_materials:
		if not is_zero_approx(asphalt_material.emission_energy_multiplier):
			push_error("[HighwayLightingSmoke] Highway asphalt emission must be disabled at noon.")
			quit(1)
			return
	for light_node in lights:
		if not is_zero_approx((light_node as OmniLight3D).light_energy):
			push_error("[HighwayLightingSmoke] Highway lights must be off at noon")
			quit(1)
			return
	manager.set_time_hours(0.0)
	for asphalt_material in asphalt_materials:
		if not is_equal_approx(asphalt_material.emission_energy_multiplier, 0.72):
			push_error("[HighwayLightingSmoke] Highway asphalt must reach the configured emissive fill at midnight.")
			quit(1)
			return
	for light_node in lights:
		if (light_node as OmniLight3D).light_energy < 27.9:
			push_error("[HighwayLightingSmoke] Highway lights must reach full output at midnight")
			quit(1)
			return
	manager.set_time_hours(18.0)
	var sunset_energy := (lights[0] as OmniLight3D).light_energy
	if sunset_energy <= 0.0 or sunset_energy >= 28.0:
		push_error("[HighwayLightingSmoke] Dusk must produce a gradual intermediate lighting level")
		quit(1)
		return
	manager.set_time_hours(7.0)
	var sunrise_energy := (lights[0] as OmniLight3D).light_energy
	if sunrise_energy <= 0.0 or sunrise_energy >= 28.0:
		push_error("[HighwayLightingSmoke] Dawn must produce a gradual intermediate lighting level")
		quit(1)
		return

	print("[HighwayLightingSmoke] PASS")
	# Release the temporary world while the tree is still running so the
	# autoload cannot retain references to its MeshInstances during shutdown.
	scene_root.free()
	await process_frame
	quit(0)
