extends SceneTree
## Isolated Stage 5+ stress fixture. It never bootstraps PlayerAccountManager,
## calls Google/Cloudflare/GitHub, or loads/saves a real player's profile.
## The test account exists only in this process and uses the existing BuildManager
## construction and registration path against a synthetic scene tree.

const ROAD_SYSTEM := preload("res://scripts/systems/RoadSystem.gd")
const REPORT_PATH := "user://stage5_city_stress_report.json"
const GRID_SIZE := 2.0

var failures: Array[String] = []
var build_manager: Node
var game_manager: Node
var player_account_manager: Node
var economy_manager: Node

func _initialize() -> void:
	call_deferred("_run")

func _check(condition: bool, message: String) -> void:
	if condition:
		print("[Stage5CityStress] PASS ", message)
	else:
		failures.append(message)
		push_error("[Stage5CityStress] FAIL " + message)

func _run() -> void:
	var fixture := Node3D.new()
	fixture.name = "Stage5TemporaryFixture"
	root.add_child(fixture)
	current_scene = fixture

	var world := Node3D.new()
	world.name = "World"
	fixture.add_child(world)
	var buildings_root := Node3D.new()
	buildings_root.name = "Buildings"
	world.add_child(buildings_root)

	var roads := Node3D.new()
	roads.name = "RoadSystem"
	roads.set_script(ROAD_SYSTEM)
	world.add_child(roads)

	# Explicitly mark the in-memory identity as a mock. No bootstrap(), token,
	# profile fetch, profile save, or persistent player ID is ever requested.
	player_account_manager = root.get_node("PlayerAccountManager")
	game_manager = root.get_node("GameManager")
	build_manager = root.get_node("BuildManager")
	economy_manager = root.get_node("EconomyManager")
	player_account_manager.set("is_admin", true)
	player_account_manager.set("player_id", 0)
	player_account_manager.set("access_token", "")
	player_account_manager.set("identity_label", "MSHIN_STAGE5_STRESS_TEST")
	player_account_manager.set("city_name", "MSHIN_STAGE5_STRESS_TEST")
	economy_manager.call("add_simoleons", 1000000)

	await process_frame
	await process_frame
	var presentation := Node3D.new()
	presentation.name = "WorldPresentation"
	var presentation_script: Script = load("res://scripts/world/WorldPresentation.gd")
	if presentation_script != null:
		presentation.set_script(presentation_script)
		world.add_child(presentation)
	else:
		_check(false, "WorldPresentation script loads after autoload initialization.")
	var baseline_metrics := {
		"node_count": Performance.get_monitor(Performance.OBJECT_NODE_COUNT),
		"static_memory_bytes": Performance.get_monitor(Performance.MEMORY_STATIC),
		"object_count": Performance.get_monitor(Performance.OBJECT_COUNT),
		"resource_count": Performance.get_monitor(Performance.OBJECT_RESOURCE_COUNT)
	}
	_check(root.get_node_or_null("BuildManager") != null, "BuildManager autoload is available.")
	_check(root.get_node_or_null("LandExpansionManager") != null, "LandExpansionManager autoload is available.")

	roads.call("seed_starter_access", true)
	var road_tiles := 0
	# Keep the synthetic road network inside the guaranteed initial 6x6 land
	# expansion (cells -24..23) and away from the residential/industrial plots.
	for x in range(-24, 24):
		for y in [-20, -15, -10]:
			if bool(roads.call("restore_road", Vector2i(x, y))):
				road_tiles += 1
	var intersection_cells := 0
	for intersection_index in range(6):
		var x := -20 + intersection_index * 8
		for y in range(-19, -15):
			if bool(roads.call("restore_road", Vector2i(x, y))):
				road_tiles += 1
				intersection_cells += 1
		for y in range(-14, -10):
			if bool(roads.call("restore_road", Vector2i(x, y))):
				road_tiles += 1
				intersection_cells += 1
	_check(road_tiles >= 180, "Road graph created: %d additional road cells; 6 cross-street junctions (%d connector cells)." % [road_tiles, intersection_cells])

	var counts := {"residential": 0, "industrial": 0, "commercial": 0, "upgraded": 0}
	var build_failures: Array[String] = []
	var grid_size := GRID_SIZE

	# 30 residential buildings: 6 columns x 5 rows.
	for index in range(30):
		var cell := Vector2i(-30 + (index % 6) * 3, 15 + int(index / 6) * 3)
		var placement_ok: bool = build_manager.callv("place_building_at_world_origin", [Vector2(cell.x * grid_size, cell.y * grid_size), "residential_1", 1, "completed", 0, true])
		if placement_ok:
			counts["residential"] += 1
		else:
			build_failures.append("residential_1@%s" % cell)

	# 12 active industrial buildings: 4 columns x 3 rows.
	for index in range(12):
		var cell := Vector2i(-5 + (index % 4) * 3, 15 + int(index / 4) * 3)
		var placement_ok: bool = build_manager.callv("place_building_at_world_origin", [Vector2(cell.x * grid_size, cell.y * grid_size), "factory_small", 1, "completed", 0, true])
		if placement_ok:
			counts["industrial"] += 1
		else:
			build_failures.append("factory_small@%s" % cell)

	# 12 commercial stores: 4 columns x 3 rows.
	for index in range(12):
		var cell := Vector2i(10 + (index % 4) * 3, 15 + int(index / 4) * 3)
		var placement_ok: bool = build_manager.callv("place_building_at_world_origin", [Vector2(cell.x * grid_size, cell.y * grid_size), "shop_chain", 1, "completed", 0, true])
		if placement_ok:
			counts["commercial"] += 1
		else:
			build_failures.append("shop_chain@%s" % cell)

	# 10 upgraded residential buildings, restored at stage 6.
	for index in range(10):
		var cell := Vector2i(25 + (index % 5) * 3, 27 + int(index / 5) * 3)
		var placement_ok: bool = build_manager.callv("place_building_at_world_origin", [Vector2(cell.x * grid_size, cell.y * grid_size), "residential_2", 6, "completed", 0, true])
		if placement_ok:
			counts["upgraded"] += 1
		else:
			build_failures.append("residential_2_stage6@%s" % cell)

	_check(counts["residential"] == 30, "Residential placed through BuildManager: %d/30." % counts["residential"])
	_check(counts["industrial"] == 12, "Industrial placed through BuildManager: %d/12." % counts["industrial"])
	_check(counts["commercial"] == 12, "Commercial placed through BuildManager: %d/12." % counts["commercial"])
	_check(counts["upgraded"] == 10, "Stage-6 upgraded buildings placed through BuildManager: %d/10." % counts["upgraded"])
	if not build_failures.is_empty():
		push_error("[Stage5CityStress] Placement failures: " + ", ".join(build_failures))

	# Building placement itself awards XP; reset only the temporary fixture progression
	# so this test independently proves the Level 1 -> Level 5 XP path.
	game_manager.set("level", 1)
	game_manager.set("experience", 0)
	var xp_guard := 0
	while int(game_manager.get("level")) < 5 and xp_guard < 10000:
		game_manager.call("add_experience", 1)
		xp_guard += 1
	_check(int(game_manager.get("level")) >= 5, "Reached Mayor Level %d from a clean Level 1 fixture through %d real XP awards." % [int(game_manager.get("level")), xp_guard])
	_check((build_manager.get("buildings") as Dictionary).size() == 64, "Registered building nodes: %d/64." % (build_manager.get("buildings") as Dictionary).size())

	await process_frame
	await process_frame
	var report := {
		"scenario": "isolated_stage5_plus_city_stress_fixture",
		"temporary_account": {
			"name": "MSHIN_STAGE5_STRESS_TEST",
			"test_id": "TEMP_PLAYER_STAGE5_001",
			"player_id": 0,
			"persistent_profile_access": false,
			"google_auth": false,
			"cloudflare": false,
			"github_player_data": false
		},
		"mayor_level": int(game_manager.get("level")),
		"xp_awards_to_target": xp_guard,
		"buildings": counts,
		"registered_buildings": (build_manager.get("buildings") as Dictionary).size(),
		"roads_added": road_tiles,
		"junction_connector_cells": intersection_cells,
		"road_graph_total": (roads.get("roads") as Dictionary).size(),
		"runtime_metrics": {
			"node_count_start": baseline_metrics["node_count"],
			"node_count_end": Performance.get_monitor(Performance.OBJECT_NODE_COUNT),
			"node_count_delta": int(Performance.get_monitor(Performance.OBJECT_NODE_COUNT)) - int(baseline_metrics["node_count"]),
			"static_memory_bytes_start": baseline_metrics["static_memory_bytes"],
			"static_memory_bytes_end": Performance.get_monitor(Performance.MEMORY_STATIC),
			"static_memory_delta_bytes": int(Performance.get_monitor(Performance.MEMORY_STATIC)) - int(baseline_metrics["static_memory_bytes"]),
			"object_count_start": baseline_metrics["object_count"],
			"object_count_end": Performance.get_monitor(Performance.OBJECT_COUNT),
			"resource_count_start": baseline_metrics["resource_count"],
			"resource_count_end": Performance.get_monitor(Performance.OBJECT_RESOURCE_COUNT),
			"draw_calls": Performance.get_monitor(Performance.RENDER_TOTAL_DRAW_CALLS_IN_FRAME),
			"rendered_objects": Performance.get_monitor(Performance.RENDER_TOTAL_OBJECTS_IN_FRAME),
			"rendered_primitives": Performance.get_monitor(Performance.RENDER_TOTAL_PRIMITIVES_IN_FRAME),
			"video_memory_bytes": Performance.get_monitor(Performance.RENDER_VIDEO_MEM_USED),
			"texture_memory_bytes": Performance.get_monitor(Performance.RENDER_TEXTURE_MEM_USED),
			"render_buffer_memory_bytes": Performance.get_monitor(Performance.RENDER_BUFFER_MEM_USED)
		},
		"rendering_scope": "Headless CI metrics are structural/memory smoke values; they are not GPU or FPS measurements.",
		"failures": failures
	}
	var file := FileAccess.open(REPORT_PATH, FileAccess.WRITE)
	if file != null:
		file.store_string(JSON.stringify(report, "\\t"))
		file.close()
		print("[Stage5CityStress] REPORT ", REPORT_PATH)
		var workspace := OS.get_environment("GITHUB_WORKSPACE")
		if not workspace.is_empty():
			var artifact_path := workspace.path_join("stage5_city_stress_report.json")
			var artifact_file := FileAccess.open(artifact_path, FileAccess.WRITE)
			if artifact_file != null:
				artifact_file.store_string(JSON.stringify(report, "\\t"))
				artifact_file.close()
				print("[Stage5CityStress] ARTIFACT ", artifact_path)
			else:
				_check(false, "Could not write CI stress report artifact: " + artifact_path)
	else:
		_check(false, "Could not write isolated stress report: " + error_string(FileAccess.get_open_error()))

	print("[Stage5CityStress] SUMMARY level=%d buildings=%d roads=%d nodes=%s static_memory=%s" % [
		int(game_manager.get("level")), (build_manager.get("buildings") as Dictionary).size(), (roads.get("roads") as Dictionary).size(),
		str(report["runtime_metrics"]["node_count_end"]), str(report["runtime_metrics"]["static_memory_bytes_end"])
	])
	if not failures.is_empty() or (build_manager.get("buildings") as Dictionary).size() != 64 or int(game_manager.get("level")) < 5:
		quit(1)
		return
	quit(0)
