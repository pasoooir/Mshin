extends SceneTree

const OUTPUT_DIR := "res://../artifacts/real-player-city-audit"
const LOCAL_TEST_SAVE := "user://pasoo_city_buildit_save.json"
const SUPPORTED_SAVE_VERSION := 5

var _failures: Array[String] = []
var _results: Array[Dictionary] = []
var account_manager: Node
var save_manager: Node
var build_manager: Node

func _initialize() -> void:
	call_deferred("_run")

func _run() -> void:
	var data_dir := OS.get_environment("MSHIN_PLAYER_DATA_DIR")
	if data_dir.is_empty():
		push_error("[RealPlayerCityAudit] MSHIN_PLAYER_DATA_DIR is required.")
		quit(2)
		return
	var players_dir := data_dir.path_join("players")
	if not DirAccess.dir_exists_absolute(players_dir):
		push_error("[RealPlayerCityAudit] Private players directory is unavailable.")
		quit(2)
		return
	var output_absolute := ProjectSettings.globalize_path(OUTPUT_DIR)
	DirAccess.make_dir_recursive_absolute(output_absolute)

	var packed := load("res://scenes/main.tscn") as PackedScene
	if packed == null:
		push_error("[RealPlayerCityAudit] Main scene could not be loaded.")
		quit(2)
		return
	var main_scene := packed.instantiate()
	root.add_child(main_scene)
	current_scene = main_scene
	account_manager = root.get_node("PlayerAccountManager")
	save_manager = root.get_node("SaveManager")
	build_manager = root.get_node("BuildManager")

	# Let the normal bootstrap finish its local, unauthenticated initialization.
	var bootstrap_deadline := Time.get_ticks_msec() + 45000
	while Time.get_ticks_msec() < bootstrap_deadline:
		await process_frame
		if bool(main_scene.get("is_city_restored")):
			break
	if not bool(main_scene.get("is_city_restored")):
		_failures.append("GameBootstrap did not finish its normal local restore.")
		_finish()
		return

	# Audit mode is deliberately offline and read-only with respect to player data.
	# SaveManager writes only to this runner's disposable user:// test file.
	account_manager.set("player_id", 0)
	account_manager.set("access_token", "")
	save_manager.set("persistence_ready", false)
	save_manager.set("_save_pending", false)
	var debounce_timer := save_manager.get("_save_debounce_timer") as Timer
	if is_instance_valid(debounce_timer):
		debounce_timer.stop()

	var files: PackedStringArray = DirAccess.get_files_at(players_dir)
	var json_files: Array[String] = []
	for candidate in files:
		if candidate.ends_with(".json"):
			json_files.append(candidate)
	json_files.sort()
	if json_files.is_empty():
		_failures.append("No player JSON files were found in the private repository.")
		_finish()
		return

	for file_name in json_files:
		var player_path := players_dir.path_join(file_name)
		var raw := FileAccess.get_file_as_string(player_path)
		var parsed: Variant = JSON.parse_string(raw)
		if not parsed is Dictionary or not parsed.get("game_state") is Dictionary:
			_failures.append("%s: invalid profile JSON or missing game_state." % file_name)
			continue
		var profile: Dictionary = parsed
		var game_state: Dictionary = profile.get("game_state", {})
		var player_label := file_name.get_basename()
		var version := int(game_state.get("version", 0))
		if version < 1 or version > SUPPORTED_SAVE_VERSION:
			_failures.append("%s: unsupported city save version %d." % [file_name, version])
			continue

		var temp := FileAccess.open(LOCAL_TEST_SAVE, FileAccess.WRITE)
		if temp == null:
			_failures.append("%s: cannot create disposable local test save." % file_name)
			continue
		temp.store_string(JSON.stringify(game_state))
		temp.close()

		var loaded := bool(save_manager.call("load_game"))
		if not loaded:
			_failures.append("%s: SaveManager rejected the actual saved game_state." % file_name)
			continue
		await process_frame
		await process_frame
		await create_timer(0.75).timeout
		await RenderingServer.frame_post_draw

		var road_system := main_scene.get_node_or_null("World/RoadSystem")
		var restored_roads: Dictionary = road_system.get("roads") if is_instance_valid(road_system) else {}
		var actual_roads: int = restored_roads.size() if is_instance_valid(road_system) else -1
		var restored_buildings: Dictionary = build_manager.get("buildings")
		var actual_buildings: int = restored_buildings.size()
		var expected_roads: int = _active_saved_roads(game_state).size()
		var expected_buildings: int = _active_saved_buildings(game_state).size()
		var mismatch: bool = actual_roads != expected_roads or actual_buildings != expected_buildings
		if mismatch:
			_failures.append("%s: restored geometry mismatch (roads %d/%d, buildings %d/%d)." % [
				file_name, actual_roads, expected_roads, actual_buildings, expected_buildings
			])

		var image := root.get_viewport().get_texture().get_image()
		var pixel_metrics := _measure_world_pixels(image)
		var screenshot_path := output_absolute.path_join("city-" + player_label + ".png")
		var screenshot_error := image.save_png(screenshot_path)
		if screenshot_error != OK:
			_failures.append("%s: screenshot write failed (%s)." % [file_name, error_string(screenshot_error)])
		if float(pixel_metrics.get("near_black_ratio", 1.0)) > 0.72 or float(pixel_metrics.get("mean_luminance", 0.0)) < 7.0:
			_failures.append("%s: rendered viewport is effectively black (mean=%0.2f black=%0.3f)." % [
				file_name, float(pixel_metrics.get("mean_luminance", 0.0)), float(pixel_metrics.get("near_black_ratio", 1.0))
			])

		_results.append({
			"player_file": file_name,
			"revision": int(profile.get("revision", 0)),
			"game_level": int(game_state.get("game", {}).get("level", 1)),
			"expected_roads": expected_roads,
			"restored_roads": actual_roads,
			"expected_buildings": expected_buildings,
			"restored_buildings": actual_buildings,
			"geometry_match": not mismatch,
			"render": pixel_metrics,
			"screenshot": screenshot_path.get_file(),
			"status": "failed" if mismatch or float(pixel_metrics.get("near_black_ratio", 1.0)) > 0.72 or float(pixel_metrics.get("mean_luminance", 0.0)) < 7.0 else "passed"
		})
		print("[RealPlayerCityAudit] %s level=%d roads=%d buildings=%d mean_luma=%0.2f black_ratio=%0.3f status=%s" % [
			file_name, int(game_state.get("game", {}).get("level", 1)), actual_roads, actual_buildings,
			float(pixel_metrics.get("mean_luminance", 0.0)), float(pixel_metrics.get("near_black_ratio", 1.0)),
			_results.back().status
		])

	var report := {
		"mode": "read-only private player city audit",
		"players_tested": _results.size(),
		"failures": _failures,
		"results": _results
	}
	var report_file := FileAccess.open(output_absolute.path_join("report.json"), FileAccess.WRITE)
	if report_file != null:
		report_file.store_string(JSON.stringify(report, "\t"))
		report_file.close()
	if not _failures.is_empty():
		push_error("[RealPlayerCityAudit] FAIL: %d issue(s) across %d profile(s)." % [_failures.size(), _results.size()])
		_finish(1)
	else:
		print("[RealPlayerCityAudit] PASS: %d real player profile(s) restored and rendered." % _results.size())
		_finish(0)

func _active_saved_roads(game_state: Dictionary) -> Array:
	var regions: Dictionary = game_state.get("regions", {})
	var states: Dictionary = regions.get("region_states", {})
	var active := str(regions.get("active_region_id", "capital"))
	var snapshot: Dictionary = states.get(active, {})
	var roads: Variant = snapshot.get("roads", game_state.get("roads", []))
	return roads if roads is Array else []

func _active_saved_buildings(game_state: Dictionary) -> Array:
	var regions: Dictionary = game_state.get("regions", {})
	var states: Dictionary = regions.get("region_states", {})
	var active := str(regions.get("active_region_id", "capital"))
	var snapshot: Dictionary = states.get(active, {})
	var buildings: Variant = snapshot.get("buildings", game_state.get("buildings", []))
	return buildings if buildings is Array else []

func _measure_world_pixels(image: Image) -> Dictionary:
	if image == null or image.is_empty():
		return {"mean_luminance": 0.0, "near_black_ratio": 1.0, "sampled_pixels": 0}
	var x_start := int(image.get_width() * 0.20)
	var x_end := int(image.get_width() * 0.96)
	var y_start := int(image.get_height() * 0.08)
	var y_end := int(image.get_height() * 0.94)
	var total := 0.0
	var black := 0
	var samples := 0
	for y in range(y_start, y_end, 3):
		for x in range(x_start, x_end, 3):
			var color := image.get_pixel(x, y)
			var luminance := 0.2126 * color.r + 0.7152 * color.g + 0.0722 * color.b
			total += luminance
			if luminance < 0.035:
				black += 1
			samples += 1
	return {
		"mean_luminance": total / float(maxi(1, samples)) * 255.0,
		"near_black_ratio": float(black) / float(maxi(1, samples)),
		"sampled_pixels": samples,
		"viewport_width": image.get_width(),
		"viewport_height": image.get_height()
	}

func _finish(exit_code: int = 0) -> void:
	save_manager.set("persistence_ready", false)
	save_manager.set("_save_pending", false)
	if FileAccess.file_exists(LOCAL_TEST_SAVE):
		DirAccess.remove_absolute(ProjectSettings.globalize_path(LOCAL_TEST_SAVE))
	quit(exit_code)
