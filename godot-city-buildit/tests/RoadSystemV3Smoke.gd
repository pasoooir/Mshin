extends SceneTree

const RoadSystem = preload("res://scripts/roads_v3/RoadSystemV3.gd")

func _initialize() -> void:
	call_deferred("_run")

func _run() -> void:
	var roads := RoadSystem.new()
	roads.set_render_scene_nodes_enabled(false)
	assert(roads.initialize_gateway())
	assert(roads.initialize_gateway())
	assert(roads.get_path_count() == 7)
	assert(roads.is_path_gateway_connected(RoadSystem.GATEWAY_PATH_ID))
	assert(roads.is_path_gateway_connected(RoadSystem.HIGHWAY_EASTBOUND_PATH_ID))
	assert(not roads.is_path_gateway_connected(RoadSystem.HIGHWAY_WESTBOUND_PATH_ID))
	assert(not roads.has_gateway_road_access(Vector3(RoadSystem.HIGHWAY_WESTBOUND_X, RoadSystem.HIGHWAY_SURFACE_Y, 1.0)))
	assert(roads.get_junction_count() == 2)

	var ramp_points := PackedVector3Array([
		Vector3(-43.58, 0.159, -11.5),
		Vector3(-40.0, 0.162, -10.8),
		Vector3(-36.0, 0.166, -9.0),
		Vector3(-31.5, 0.170, -7.0),
		Vector3(-27.5, 0.174, -5.3),
		Vector3(-22.0, 0.177, -3.6),
		Vector3(-16.32, 0.179, -2.0)
	])
	var ramp_widths := PackedFloat32Array([6.4, 6.0, 5.6, 5.2, 4.8, 4.4, 4.0])
	var ramp_id := RoadSystem.HIGHWAY_RAMP_PREFIX + "highway_ramp_exit"
	assert(roads.register_highway_ramp("highway_ramp_exit", ramp_points, ramp_widths))
	assert(roads.is_path_gateway_connected(ramp_id))
	var entry_points := PackedVector3Array([
		Vector3(-43.58, 0.159, 11.5),
		Vector3(-40.0, 0.162, 10.8),
		Vector3(-36.0, 0.166, 9.0),
		Vector3(-31.5, 0.170, 7.0),
		Vector3(-27.5, 0.174, 5.3),
		Vector3(-22.0, 0.177, 3.6),
		Vector3(-16.32, 0.179, 2.0)
	])
	var entry_id := RoadSystem.HIGHWAY_RAMP_PREFIX + "highway_ramp_entry"
	assert(roads.register_highway_ramp("highway_ramp_entry", entry_points, ramp_widths))
	assert(roads.is_path_gateway_connected(entry_id))
	assert(roads.get_generated_path_mesh_count() == 3)
	assert(not roads.remove_build_path(ramp_id))
	assert(not roads.remove_build_path(entry_id))
	var highway_junctions := roads.get_junction_count()

	var widths := PackedFloat32Array([1.16, 1.16])
	var connected_points := PackedVector3Array([Vector3(-16.5, 0.175, 0.0), Vector3(-10.0, 0.175, 0.0)])
	var validation := roads.validate_build_path("city-main", connected_points, widths)
	assert(bool(validation.get("valid", false)))
	assert(roads.place_build_path("city-main", connected_points, widths))
	assert(roads.is_path_gateway_connected("city-main"))
	var tee_points := PackedVector3Array([Vector3(-30.0, 0.175, -8.0), Vector3(-30.0, 0.175, 0.0)])
	assert(roads.validate_build_path("north-tee", tee_points, widths).get("valid", false))
	assert(roads.place_build_path("north-tee", tee_points, widths))
	assert(roads.get_junction_count() == highway_junctions + 1)
	assert(roads.is_path_gateway_connected("north-tee"))
	assert(roads.has_gateway_road_access(Vector3(-30.0, 0.175, 1.0)))
	var split_gateway_ids := PackedStringArray()
	for path_id in roads.graph.get_path_ids():
		if path_id.begins_with(RoadSystem.GATEWAY_PATH_ID + "#split-"):
			split_gateway_ids.append(path_id)
	assert(split_gateway_ids.size() == 2)
	assert(not roads.remove_build_path(RoadSystem.GATEWAY_PATH_ID))
	assert(not roads.remove_build_path(split_gateway_ids[0]))
	var disconnected_points := PackedVector3Array([Vector3(100.0, 0.175, 100.0), Vector3(110.0, 0.175, 100.0)])
	assert(not roads.validate_build_path("isolated", disconnected_points, widths).get("valid", false))

	var snapshot := roads.to_dict()
	var restored := RoadSystem.new()
	restored.set_render_scene_nodes_enabled(false)
	assert(restored.restore_network(snapshot))
	assert(restored.is_path_gateway_connected("north-tee"))
	assert(restored.is_path_gateway_connected(ramp_id))
	assert(restored.is_path_gateway_connected(entry_id))
	assert(restored.to_dict() == snapshot)

	assert(roads.clear_city_paths())
	assert(roads.get_junction_count() == highway_junctions)
	assert(roads.is_path_gateway_connected(RoadSystem.GATEWAY_PATH_ID))
	assert(roads.is_path_gateway_connected(ramp_id))
	assert(roads.graph.get_path("city-main").is_empty())
	assert(roads.graph.get_path("north-tee").is_empty())
	for path_id in roads.graph.get_path_ids():
		assert(path_id.begins_with("__highway_") or path_id.begins_with("__ramp_stub_") or path_id.begins_with("__starter_"))
	assert(roads.has_gateway_road_access(Vector3(-30.0, 0.175, 1.0)))
	var migration_system := RoadSystem.new()
	migration_system.set_render_scene_nodes_enabled(false)
	var legacy_cells: Array = [
		[-23, -1, 1],
		[-22, -1, 2],
		[-21, -1, 3],
		[-21, 0, 1],
		[-21, 1, 2]
	]
	var migration := migration_system.migrate_legacy_roads(legacy_cells)
	assert(bool(migration.get("valid", false)))
	assert(int(migration.get("cells_migrated", 0)) == 5)
	assert(int(migration.get("paths_created", 0)) == 2)
	for migrated_path_id in migration_system.graph.get_path_ids():
		if migrated_path_id.begins_with("legacy_road_"):
			assert(migration_system.is_path_gateway_connected(migrated_path_id))
	assert(migration_system.graph.validate().is_empty())

	var invalid_migration_system := RoadSystem.new()
	invalid_migration_system.set_render_scene_nodes_enabled(false)
	assert(invalid_migration_system.initialize_gateway())
	var invalid_migration_baseline := invalid_migration_system.get_path_count()
	var invalid_migration := invalid_migration_system.migrate_legacy_roads([
		[-23, -1, 1],
		[20, 20, 1]
	])
	assert(not bool(invalid_migration.get("valid", false)))
	assert(invalid_migration_system.get_path_count() == invalid_migration_baseline)

	roads.free()
	restored.free()
	migration_system.free()
	invalid_migration_system.free()
	print("[RoadSystemV3Smoke] PASS: highway topology, entry/exit ramp graph/render, gateway-connected placement, T-junctions, access, persistence, protected clearing and legacy save migration")
	quit(0)
