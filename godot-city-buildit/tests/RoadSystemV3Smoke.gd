extends SceneTree

const RoadSystem = preload("res://scripts/roads_v3/RoadSystemV3.gd")

func _initialize() -> void:
	call_deferred("_run")

func _run() -> void:
	var roads := RoadSystem.new()
	roads.set_render_scene_nodes_enabled(false)
	assert(roads.initialize_gateway())
	assert(roads.initialize_gateway())
	assert(roads.get_path_count() >= 13)
	assert(roads.is_path_gateway_connected(RoadSystem.GATEWAY_PATH_ID))
	assert(roads.is_path_gateway_connected(RoadSystem.HIGHWAY_EASTBOUND_PATH_ID))
	assert(not roads.is_path_gateway_connected(RoadSystem.HIGHWAY_WESTBOUND_PATH_ID))
	assert(not roads.has_gateway_road_access(Vector3(RoadSystem.HIGHWAY_WESTBOUND_X, RoadSystem.HIGHWAY_SURFACE_Y, 1.0)))
	assert(roads.get_junction_count() >= 4)

	var ramp_id := RoadSystem.HIGHWAY_RAMP_PREFIX + "highway_ramp_exit"
	var entry_id := RoadSystem.HIGHWAY_RAMP_PREFIX + "highway_ramp_entry"
	assert(not roads.graph.get_path(ramp_id).is_empty())
	assert(not roads.graph.get_path(entry_id).is_empty())
	assert(roads.is_path_gateway_connected(ramp_id))
	assert(roads.is_path_gateway_connected(entry_id))
	var exit_ramp: Dictionary = roads.graph.get_path(ramp_id)
	var entry_ramp: Dictionary = roads.graph.get_path(entry_id)
	var exit_points: PackedVector3Array = exit_ramp["points"]
	var exit_widths: PackedFloat32Array = exit_ramp["widths"]
	var entry_points: PackedVector3Array = entry_ramp["points"]
	var entry_widths: PackedFloat32Array = entry_ramp["widths"]
	assert(exit_points.size() == 25 and entry_points.size() == 25)
	assert(exit_widths.size() == exit_points.size() and entry_widths.size() == entry_points.size())
	assert(exit_points[0].z < 0.0 and exit_points[exit_points.size() - 1].z < 0.0)
	assert(entry_points[0].z > 0.0 and entry_points[entry_points.size() - 1].z > 0.0)
	assert(exit_widths[0] > exit_widths[exit_widths.size() - 1])
	assert(entry_widths[0] > entry_widths[entry_widths.size() - 1])
	for ramp_index in range(1, exit_points.size()):
		assert(exit_widths[ramp_index] <= exit_widths[ramp_index - 1])
		assert(entry_widths[ramp_index] <= entry_widths[ramp_index - 1])
	var expected_rendered_path_count := 0
	for existing_path_id in roads.graph.get_path_ids():
		if roads.should_render_path(existing_path_id):
			expected_rendered_path_count += 1
	print("[RoadSystemV3Smoke] generated_paths=", roads.get_generated_path_mesh_count(), " expected_renderable=", expected_rendered_path_count, " path_ids=", roads.graph.get_path_ids())
	if roads.get_generated_path_mesh_count() != expected_rendered_path_count:
		push_error("Road V3 rendered path mesh count does not match the graph's renderable paths.")
		quit(1)
		return
	assert(roads.should_render_path(ramp_id) and roads.should_render_path(entry_id) and roads.should_render_path(RoadSystem.STARTER_ACCESS_PATH_ID))
	assert(not roads.remove_build_path(ramp_id))
	assert(not roads.remove_build_path(entry_id))
	var highway_junctions := roads.get_junction_count()

	var widths := PackedFloat32Array([1.16, 1.16])
	var connected_points := PackedVector3Array([Vector3(-16.5, 0.175, 0.0), Vector3(-10.0, 0.175, 0.0)])
	var validation := roads.validate_build_path("city-main", connected_points, widths)
	assert(bool(validation.get("valid", false)))
	assert(roads.place_build_path("city-main", connected_points, widths))
	assert(roads.is_path_gateway_connected("city-main"))
	var city_frontage_node := roads.graph.get_path_endpoint_nodes("city-main").x
	assert(roads.graph.get_node_paths(city_frontage_node).size() >= 4)
	var tee_points := PackedVector3Array([Vector3(-30.0, 0.175, -8.0), Vector3(-30.0, 0.175, 0.0)])
	assert(roads.validate_build_path("north-tee", tee_points, widths).get("valid", false))
	assert(roads.place_build_path("north-tee", tee_points, widths))
	# The new north route crosses the exit ramp mid-segment and terminates
	# on the connector, so both true intersections must become graph junctions.
	var actual_junctions_after_tee := roads.get_junction_count()
	print("[RoadSystemV3Smoke] junction baseline=", highway_junctions, " actual=", actual_junctions_after_tee, " tee_connected=", roads.graph.get_connected_paths("north-tee"), " ramp=", ramp_id)
	if actual_junctions_after_tee != highway_junctions + 2:
		push_error("Road V3 intersection count mismatch: expected %d, received %d" % [highway_junctions + 2, actual_junctions_after_tee])
		quit(1)
		return
	assert(roads.graph.get_connected_paths("north-tee").has(ramp_id))
	assert(roads.is_path_gateway_connected("north-tee"))
	assert(roads.has_gateway_road_access(Vector3(-30.0, 0.175, -1.0)))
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
		[-21, 1, 2],
		[-20, -1, 1]
	]
	var migration := migration_system.migrate_legacy_roads(legacy_cells)
	assert(bool(migration.get("valid", false)))
	assert(int(migration.get("cells_migrated", 0)) == 6)
	# The fixture is a real T-junction: one gateway approach and two branch arms.
	assert(int(migration.get("paths_created", 0)) == 3)
	assert(migration_system.graph.get_junction_count() >= 1)
	var migrated_level_three_width_found := false
	for migrated_path_id in migration_system.graph.get_path_ids():
		if migrated_path_id.begins_with("legacy_road_"):
			assert(migration_system.is_path_gateway_connected(migrated_path_id))
			var migrated_path := migration_system.graph.get_path(migrated_path_id)
			var migrated_widths: PackedFloat32Array = migrated_path["widths"]
			for migrated_width in migrated_widths:
				if is_equal_approx(migrated_width, 1.48):
					migrated_level_three_width_found = true
	assert(migrated_level_three_width_found)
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
