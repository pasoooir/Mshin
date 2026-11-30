extends SceneTree

const RoadSystem = preload("res://scripts/roads_v3/RoadSystemV3.gd")
const RoadJunctionMeshGeneratorV4 = preload("res://scripts/roads_v3/geometry/RoadJunctionMeshGeneratorV4.gd")

func _initialize() -> void:
	call_deferred("_run")

func _run() -> void:
	var roads := RoadSystem.new()
	roads.set_render_scene_nodes_enabled(false)
	assert(roads.initialize_gateway())
	assert(roads.initialize_gateway())
	assert(roads.get_path_count() >= 3)
	assert(roads.is_path_gateway_connected(RoadSystem.GATEWAY_PATH_ID))
	assert(roads.is_path_gateway_connected(RoadSystem.HIGHWAY_EASTBOUND_PATH_ID))
	assert(roads.is_path_gateway_connected(RoadSystem.HIGHWAY_WESTBOUND_PATH_ID))
	assert(not roads.has_gateway_road_access(Vector3(RoadSystem.HIGHWAY_WESTBOUND_X, RoadSystem.HIGHWAY_SURFACE_Y, 100.0)))
	assert(not roads.has_gateway_road_access(Vector3(RoadSystem.HIGHWAY_EASTBOUND_X, RoadSystem.HIGHWAY_SURFACE_Y, -100.0)))
	assert(not roads.has_gateway_road_access(Vector3(-45.0, RoadSystem.GATEWAY_SURFACE_Y, -50.0)))
	assert(roads.has_gateway_road_access(Vector3(-30.0, RoadSystem.GATEWAY_SURFACE_Y, 0.0)))
	assert(roads.has_gateway_road_access(Vector3(3.0, RoadSystem.GATEWAY_SURFACE_Y, 1.0)))
	assert(not roads.has_gateway_road_access(Vector3(-15.0, RoadSystem.GATEWAY_SURFACE_Y, 4.0), 0.44))
	assert(roads.has_gateway_road_access(Vector3(-10.0, RoadSystem.GATEWAY_SURFACE_Y, 0.0), 0.44))
	assert(roads.get_junction_count() >= 1)
	assert(roads.get_path_edge_marking_sides(RoadSystem.HIGHWAY_EASTBOUND_PATH_ID) == [-1.0])
	assert(roads.get_path_edge_marking_sides(RoadSystem.HIGHWAY_WESTBOUND_PATH_ID) == [1.0])
	assert(roads.get_path_edge_marking_sides(RoadSystem.GATEWAY_PATH_ID) == [1.0, -1.0])

	var gateway: Dictionary = roads.graph.get_path(RoadSystem.GATEWAY_PATH_ID)
	assert(not gateway.is_empty())
	var gateway_points: PackedVector3Array = roads._get_gateway_points()
	var gateway_widths: PackedFloat32Array = roads._get_gateway_widths()
	assert(gateway_points.size() == 2 and gateway_widths.size() == 2)
	assert(is_equal_approx(gateway_points[0].x, RoadSystem.GATEWAY_CONNECTOR_START_X))
	assert(is_equal_approx(gateway_points[1].x, RoadSystem.GATEWAY_CONNECTOR_END_X))
	assert(is_equal_approx(gateway_points[0].z, 0.0) and is_equal_approx(gateway_points[1].z, 0.0))
	for connector_width in gateway_widths:
		assert(is_equal_approx(connector_width, 8.0))
	var starter_access: Dictionary = roads.graph.get_path(RoadSystem.STARTER_ACCESS_PATH_ID)
	var starter_points: PackedVector3Array = starter_access["points"]
	var starter_widths: PackedFloat32Array = starter_access["widths"]
	assert(starter_points.size() == 3 and starter_widths.size() == 3)
	assert(starter_points[0].distance_to(gateway_points[-1]) < 0.001)
	assert(is_equal_approx(starter_widths[0], gateway_widths[-1]))
	assert(is_equal_approx(starter_points[1].x - starter_points[0].x, 4.0))
	assert(is_equal_approx(starter_points[1].z, 0.0) and is_equal_approx(starter_points[2].z, 1.0))
	assert(is_equal_approx(starter_widths[1], 1.16) and is_equal_approx(starter_widths[2], 1.16), "Starter access must preserve the existing city-road footprint used by legacy plot restoration.")
	assert(is_equal_approx(starter_points[2].x, 3.0), "Legacy starter-road endpoint must remain fixed for saved plot access.")
	var starter_gateway_node: int = roads.graph.get_path_endpoint_nodes(RoadSystem.STARTER_ACCESS_PATH_ID).x
	assert(roads.graph.get_node_paths(starter_gateway_node).size() == 2)
	assert(not RoadJunctionMeshGeneratorV4.requires_patch(roads.graph, starter_gateway_node), "Straight gateway continuation must not create a wide degree-two junction apron.")
	assert(is_equal_approx(starter_points[2].x, 3.0))
	for ramp_id in [RoadSystem.EASTBOUND_ENTRY_RAMP_ID, RoadSystem.EASTBOUND_EXIT_RAMP_ID, RoadSystem.WESTBOUND_ENTRY_RAMP_ID, RoadSystem.WESTBOUND_EXIT_RAMP_ID]:
		assert(roads.graph.get_path(ramp_id).is_empty())
	assert(roads.graph.get_path(RoadSystem.HIGHWAY_CONNECTOR_STUB_PATH_ID).is_empty())
	var expected_rendered_path_count := 0
	for existing_path_id in roads.graph.get_path_ids():
		if roads.should_render_path(existing_path_id):
			expected_rendered_path_count += 1
	print("[RoadSystemV3Smoke] generated_paths=", roads.get_generated_path_mesh_count(), " expected_renderable=", expected_rendered_path_count, " path_ids=", roads.graph.get_path_ids())
	if roads.get_generated_path_mesh_count() != expected_rendered_path_count:
		push_error("Road V3 rendered path mesh count does not match the graph's renderable paths.")
		quit(1)
		return
	assert(roads.should_render_path(RoadSystem.GATEWAY_PATH_ID) and roads.should_render_path(RoadSystem.STARTER_ACCESS_PATH_ID))
	assert(not roads.remove_build_path(RoadSystem.GATEWAY_PATH_ID))
	var highway_junctions := roads.get_junction_count()

	var widths := PackedFloat32Array([1.16, 1.16])
	var connected_points := PackedVector3Array([Vector3(-16.5, 0.175, 0.0), Vector3(-10.0, 0.175, 0.0)])
	var validation := roads.validate_build_path("city-main", connected_points, widths)
	assert(bool(validation.get("valid", false)))
	assert(roads.place_build_path("city-main", connected_points, widths))
	assert(roads.is_path_gateway_connected("city-main"))
	var city_frontage_node := roads.graph.get_path_endpoint_nodes("city-main").x
	assert(roads.graph.get_node_paths(city_frontage_node).size() >= 3)
	var tee_points := PackedVector3Array([Vector3(-30.0, 0.175, -8.0), Vector3(-30.0, 0.175, 0.0)])
	assert(roads.validate_build_path("north-tee", tee_points, widths).get("valid", false))
	assert(roads.place_build_path("north-tee", tee_points, widths))
	# The new north route crosses the two-way city connector and terminates
	# on the city access path, so its true intersection becomes a graph junction.
	var actual_junctions_after_tee := roads.get_junction_count()
	print("[RoadSystemV3Smoke] junction baseline=", highway_junctions, " actual=", actual_junctions_after_tee, " tee_connected=", roads.graph.get_connected_paths("north-tee"))
	if actual_junctions_after_tee <= highway_junctions:
		push_error("Road V3 connector intersection did not create a junction: baseline %d, received %d" % [highway_junctions, actual_junctions_after_tee])
		quit(1)
		return
	var tee_reaches_gateway := false
	for connected_path_id in roads.graph.get_connected_paths("north-tee"):
		if connected_path_id.begins_with(RoadSystem.GATEWAY_PATH_ID):
			tee_reaches_gateway = true
	assert(tee_reaches_gateway)
	assert(roads.is_path_gateway_connected("north-tee"))
	assert(roads.has_gateway_road_access(Vector3(-30.0, 0.175, -1.0)))
	var graph_before_idempotent_initialize := roads.to_dict()
	assert(roads.initialize_gateway())
	assert(roads.to_dict() == graph_before_idempotent_initialize)
	var split_gateway_ids := PackedStringArray()
	for path_id in roads.graph.get_path_ids():
		if path_id.begins_with(RoadSystem.GATEWAY_PATH_ID + "#split-"):
			split_gateway_ids.append(path_id)
	assert(not roads.remove_build_path(RoadSystem.GATEWAY_PATH_ID))
	if not split_gateway_ids.is_empty():
		assert(not roads.remove_build_path(split_gateway_ids[0]))
	var disconnected_points := PackedVector3Array([Vector3(100.0, 0.175, 100.0), Vector3(110.0, 0.175, 100.0)])
	assert(not roads.validate_build_path("isolated", disconnected_points, widths).get("valid", false))

	var snapshot := roads.to_dict()
	var restored := RoadSystem.new()
	restored.set_render_scene_nodes_enabled(false)
	assert(restored.restore_network(snapshot))
	assert(restored.is_path_gateway_connected("north-tee"))
	var legacy_graph := RoadGraphV3.from_dict(snapshot)
	assert(legacy_graph != null)
	var legacy_ramp_points := PackedVector3Array([
		Vector3(10.0, RoadSystem.GATEWAY_SURFACE_Y, 10.0),
		Vector3(20.0, RoadSystem.GATEWAY_SURFACE_Y, 10.0)
	])
	assert(legacy_graph.add_path(RoadSystem.HIGHWAY_RAMP_PREFIX + "legacy_entry_exit", legacy_ramp_points, PackedFloat32Array([6.4, 4.0])))
	assert(restored.restore_network(legacy_graph.to_dict()))
	assert(restored.is_path_gateway_connected("north-tee"))
	for ramp_id in [RoadSystem.EASTBOUND_ENTRY_RAMP_ID, RoadSystem.EASTBOUND_EXIT_RAMP_ID, RoadSystem.WESTBOUND_ENTRY_RAMP_ID, RoadSystem.WESTBOUND_EXIT_RAMP_ID]:
		assert(restored.graph.get_path(ramp_id).is_empty())
	assert(restored.graph.get_path(RoadSystem.HIGHWAY_RAMP_PREFIX + "legacy_entry_exit").is_empty())
	assert(restored.is_path_gateway_connected(RoadSystem.HIGHWAY_EASTBOUND_PATH_ID))
	assert(restored.is_path_gateway_connected(RoadSystem.HIGHWAY_WESTBOUND_PATH_ID))
	assert(restored.is_path_gateway_connected(RoadSystem.HIGHWAY_WESTBOUND_PATH_ID))

	assert(roads.clear_city_paths())
	assert(roads.get_junction_count() == highway_junctions)
	assert(roads.is_path_gateway_connected(RoadSystem.GATEWAY_PATH_ID))
	assert(roads.is_path_gateway_connected(RoadSystem.HIGHWAY_EASTBOUND_PATH_ID))
	assert(roads.graph.get_path("city-main").is_empty())
	assert(roads.graph.get_path("north-tee").is_empty())
	for path_id in roads.graph.get_path_ids():
		assert(path_id.begins_with("__highway_") or path_id.begins_with("__starter_"))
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
	if not bool(migration.get("valid", false)):
		push_error("[RoadSystemV3Smoke] Legacy road migration failed: " + str(migration.get("error", "unknown error")))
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
	print("[RoadSystemV3Smoke] PASS: divided highway, single at-grade gateway, continuous city tie-in, gateway-connected placement, T-junctions, access, persistence, protected clearing and legacy save migration")
	quit(0)
