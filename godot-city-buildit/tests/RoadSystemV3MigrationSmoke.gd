extends SceneTree

const RoadSystem = preload("res://scripts/roads_v3/RoadSystemV3.gd")

func _initialize() -> void:
	call_deferred("_run")

func _run() -> void:
	var roads := RoadSystem.new()
	roads.set_render_scene_nodes_enabled(false)
	assert(roads.initialize_gateway())
	var protected_path_ids: PackedStringArray = roads.graph.get_path_ids()
	var protected_path_count := protected_path_ids.size()
	var protected_junction_count := roads.get_junction_count()
	var legacy_roads: Array = [
		[-23, -1, 1],
		[-22, -1, 1],
		[-21, -1, 2],
		[-20, -1, 2],
		[-21, 0, 3]
	]
	var migration := roads.migrate_legacy_roads(legacy_roads)
	print("[RoadSystemV3MigrationSmoke] migration=", migration, " path_ids=", roads.graph.get_path_ids(), " junctions=", roads.get_junction_count())
	assert(bool(migration.get("valid", false)))
	assert(int(migration.get("paths_created", 0)) == 3)
	assert(int(migration.get("cells_migrated", 0)) == 5)
	var migration_root_ids := PackedStringArray()
	for index in range(int(migration.get("paths_created", 0))):
		migration_root_ids.append("legacy_road_%04d" % index)
	var migration_split_segments := 0
	for path_id in roads.graph.get_path_ids():
		if not protected_path_ids.has(path_id) and not migration_root_ids.has(path_id):
			migration_split_segments += 1
	assert(roads.get_path_count() == protected_path_count + int(migration.get("paths_created", 0)) + migration_split_segments)
	assert(roads.get_junction_count() >= protected_junction_count + 1)
	for index in range(3):
		var path_id := "legacy_road_%04d" % index
		assert(roads.is_path_gateway_connected(path_id))
	var junction_node := roads.graph.get_path_endpoint_nodes("legacy_road_0000").y
	assert(roads.graph.get_node_paths(junction_node).size() == 3)
	var migrated_level_two_sample: Dictionary = roads.get_nearest_road_sample(Vector3(-41.0, RoadSystem.GATEWAY_SURFACE_Y, -1.0))
	var migrated_level_three_sample: Dictionary = roads.get_nearest_road_sample(Vector3(-41.0, RoadSystem.GATEWAY_SURFACE_Y, 1.0))
	assert(not migrated_level_two_sample.is_empty() and absf(float(migrated_level_two_sample.get("width", 0.0)) - 1.32) < 0.001)
	assert(not migrated_level_three_sample.is_empty() and absf(float(migrated_level_three_sample.get("width", 0.0)) - 1.48) < 0.001)
	var before_invalid := roads.to_dict()
	var invalid_migration := roads.migrate_legacy_roads([[-23, -1, 1], [20, 20, 1]])
	assert(not bool(invalid_migration.get("valid", false)))
	assert(roads.to_dict() == before_invalid)
	assert(roads.clear_city_paths())
	assert(roads.get_path_count() == protected_path_count)

	var loop_system := RoadSystem.new()
	loop_system.set_render_scene_nodes_enabled(false)
	assert(loop_system.initialize_gateway())
	var loop_protected_path_ids: PackedStringArray = loop_system.graph.get_path_ids()
	var loop_protected_path_count := loop_protected_path_ids.size()
	var loop_protected_junction_count := loop_system.get_junction_count()
	var loop_roads: Array = [
		[-23, -1, 1],
		[-22, -1, 1],
		[-22, 0, 2],
		[-23, 0, 1]
	]
	var loop_result := loop_system.migrate_legacy_roads(loop_roads)
	assert(bool(loop_result.get("valid", false)))
	assert(int(loop_result.get("paths_created", 0)) == 2)
	print("[RoadSystemV3MigrationSmoke] loop_result=", loop_result, " protected_paths=", loop_protected_path_count, " actual_paths=", loop_system.get_path_count(), " protected_nodes=", loop_protected_junction_count, " actual_nodes=", loop_system.get_junction_count(), " ids=", loop_system.graph.get_path_ids())
	var loop_root_ids := PackedStringArray()
	for index in range(int(loop_result.get("paths_created", 0))):
		loop_root_ids.append("legacy_road_%04d" % index)
	var loop_split_segments := 0
	for path_id in loop_system.graph.get_path_ids():
		if not loop_protected_path_ids.has(path_id) and not loop_root_ids.has(path_id):
			loop_split_segments += 1
	assert(loop_system.get_path_count() == loop_protected_path_count + int(loop_result.get("paths_created", 0)) + loop_split_segments)
	# The new straight Gateway start places the legacy loop anchor directly at
	# the connector endpoint, so the loop contributes one additional junction.
	assert(loop_system.get_junction_count() >= loop_protected_junction_count + 1)
	assert(loop_system.graph.validate().is_empty())
	assert(loop_system.is_path_gateway_connected("legacy_road_0000"))
	assert(loop_system.is_path_gateway_connected("legacy_road_0001"))
	roads.free()
	loop_system.free()
	print("[RoadSystemV3MigrationSmoke] PASS: legacy tile chains, level widths, T-junctions, closed loops and atomic rejection")
	quit(0)
