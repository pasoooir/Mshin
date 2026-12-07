extends Node
## Renderer-backed visual sweep for every real BuildManager catalog entry.
## Captures the same Building.tscn previews used by the in-game gallery.

const BuildingGalleryScript := preload("res://scripts/ui/BuildingGallery.gd")
const MIN_CAPTURE_BYTES := 4096
const PIXEL_DELTA_THRESHOLD := 0.08
const MIN_VISIBLE_DELTA_RATIO := 0.001
const MIN_RENDERED_GEOMETRY_PIXEL_RATIO := 0.002

var _failures: Array[String] = []
var _records: Array[Dictionary] = []
var _gallery: Control


func _ready() -> void:
	call_deferred("_run_acceptance")


func _run_acceptance() -> void:
	if BuildManager.building_types.is_empty():
		_fail("BuildManager building catalog is empty")
		return
	var output_dir := _resolve_output_directory()
	var dir_error := DirAccess.make_dir_recursive_absolute(output_dir)
	if dir_error != OK and dir_error != ERR_ALREADY_EXISTS:
		_fail("Could not create visual acceptance output directory: %s" % output_dir)
		return

	_gallery = BuildingGalleryScript.new()
	_gallery.name = "AutomatedBuildingGallery"
	add_child(_gallery)
	await get_tree().process_frame
	await get_tree().process_frame

	var type_ids: Array[String] = []
	for raw_type_id in BuildManager.building_types.keys():
		type_ids.append(str(raw_type_id))
	type_ids.sort()

	for type_id in type_ids:
		var definition: Dictionary = BuildManager.building_types.get(type_id, {})
		if definition.is_empty():
			_fail("Catalog entry has no definition: " + type_id)
			continue
		var category := str(definition.get("category", ""))
		if category.is_empty():
			_fail("Catalog entry has no category: " + type_id)
			continue

		_gallery._selected_category = category
		_gallery._populate_types()
		_gallery._selected_type = type_id
		for option_index in range(_gallery._type_option.item_count):
			if str(_gallery._type_option.get_item_metadata(option_index)) == type_id:
				_gallery._type_option.select(option_index)
				break
		await _gallery._rebuild_gallery()
		await RenderingServer.frame_post_draw
		await get_tree().process_frame

		var expected_stages := clampi(int(definition.get("max_stage", 6)), 1, 6)
		var scene_preview_count := 0
		for child in _gallery._display_root.get_children():
			if str(child.name).begins_with("Preview_"):
				scene_preview_count += 1
		if _gallery._displayed_buildings.size() != expected_stages or scene_preview_count != expected_stages:
			_fail("%s: expected %d stage previews, tracked %d and present in scene %d" % [
				type_id, expected_stages, _gallery._displayed_buildings.size(), scene_preview_count
			])
			continue

		var image: Image = _gallery._viewport.get_texture().get_image()
		if image == null or image.is_empty() or image.get_width() < 640 or image.get_height() < 300:
			_fail("%s: gallery viewport returned an empty or undersized image" % type_id)
			continue
		var rendered_geometry_ratio := _measure_non_background_pixel_ratio(image)
		if rendered_geometry_ratio < MIN_RENDERED_GEOMETRY_PIXEL_RATIO:
			_fail("%s: rendered viewport is effectively blank (non-background pixel ratio %.5f; required %.5f)" % [type_id, rendered_geometry_ratio, MIN_RENDERED_GEOMETRY_PIXEL_RATIO])
		var png_path := output_dir.path_join(type_id + ".png")
		var png_error := image.save_png(png_path)
		if png_error != OK:
			_fail("%s: failed to save PNG (error %d)" % [type_id, png_error])
			continue
		if FileAccess.get_file_as_bytes(png_path).size() < MIN_CAPTURE_BYTES:
			_fail("%s: PNG capture is unexpectedly small" % type_id)

		var stage_metrics: Array[Dictionary] = []
		var stage_centers: Array[Vector2] = []
		for stage_index in range(_gallery._displayed_buildings.size()):
			var building: Node3D = _gallery._displayed_buildings[stage_index]
			var metrics: Dictionary = _gallery._measure_building(building)
			metrics["stage"] = stage_index + 1
			stage_metrics.append(metrics)
			stage_centers.append(_gallery._camera.unproject_position(building.global_position + Vector3(0.0, 1.0, 0.0)))
			if int(metrics.get("mesh_instances", 0)) <= 0:
				_fail("%s stage %d: no renderer-backed mesh instances" % [type_id, stage_index + 1])

		var adjacent_deltas: Array[Dictionary] = []
		var needs_review: Array[int] = []
		for stage_index in range(stage_centers.size() - 1):
			var center_a := stage_centers[stage_index]
			var center_b := stage_centers[stage_index + 1]
			var crop_width := maxi(48, int(absf(center_b.x - center_a.x) * 0.72))
			var crop_height := maxi(48, int(float(image.get_height()) * 0.76))
			var crop_a := _crop_stage(image, center_a, crop_width, crop_height)
			var crop_b := _crop_stage(image, center_b, crop_width, crop_height)
			var delta_ratio := _measure_pixel_delta(crop_a, crop_b)
			adjacent_deltas.append({
				"from_stage": stage_index + 1,
				"to_stage": stage_index + 2,
				"changed_pixel_ratio": delta_ratio,
				"candidate_visible_difference": delta_ratio >= MIN_VISIBLE_DELTA_RATIO
			})
			if delta_ratio < MIN_VISIBLE_DELTA_RATIO:
				needs_review.append(stage_index + 2)

		var footprint: Vector2i = definition.get("size", Vector2i(2, 2))
		_records.append({
			"building_type": type_id,
			"building_name": str(definition.get("name", type_id)),
			"category": category,
			"footprint_cells": [footprint.x, footprint.y],
			"max_stage": expected_stages,
			"image_file": type_id + ".png",
			"rendered_geometry_pixel_ratio": rendered_geometry_ratio,
			"stages": stage_metrics,
			"adjacent_stage_pixel_deltas": adjacent_deltas,
			"stages_needing_manual_review": needs_review,
			"review_status": "visual_review_pending"
		})
		print("[BuildingGalleryVisualSmoke] captured %s (%d stages)" % [type_id, expected_stages])

	var manifest := {
		"schema": "mshin-building-gallery-visual-sweep-v1",
		"renderer": "Godot 4.3 GL Compatibility",
		"catalog_entry_count": type_ids.size(),
		"captured_entry_count": _records.size(),
		"failed_checks": _failures,
		"review_status": "visual_review_pending",
		"review_note": "Pixel deltas and mesh bounds are screening evidence only. Human visual review is required before accepting architectural quality.",
		"buildings": _records
	}
	var manifest_file := FileAccess.open(output_dir.path_join("manifest.json"), FileAccess.WRITE)
	if manifest_file == null:
		_fail("Could not write visual acceptance manifest")
	else:
		manifest_file.store_string(JSON.stringify(manifest, "\t"))
		manifest_file.close()

	if not _failures.is_empty():
		for failure in _failures:
			push_error("[BuildingGalleryVisualSmoke] " + failure)
		print("[BuildingGalleryVisualSmoke] FAIL — %d failures across %d catalog entries" % [_failures.size(), type_ids.size()])
		get_tree().quit(1)
		return

	print("[BuildingGalleryVisualSmoke] PASS — captured %d/%d catalog entries. Manual visual review remains required." % [_records.size(), type_ids.size()])
	get_tree().quit(0)


func _resolve_output_directory() -> String:
	var workspace := OS.get_environment("GITHUB_WORKSPACE")
	if not workspace.is_empty():
		return workspace.path_join("artifacts/visual-acceptance/building-gallery")
	return OS.get_user_data_dir().path_join("visual_acceptance/building-gallery")


func _measure_non_background_pixel_ratio(image: Image) -> float:
	if image.is_empty():
		return 0.0
	var background := Color("#B8CCD7")
	var total := 0
	var non_background := 0
	# Sample at a fixed stride to keep the full 84-building sweep inexpensive.
	for y in range(0, image.get_height(), 3):
		for x in range(0, image.get_width(), 3):
			var pixel := image.get_pixel(x, y)
			var difference := maxf(absf(pixel.r - background.r), maxf(absf(pixel.g - background.g), absf(pixel.b - background.b)))
			if difference > 0.035:
				non_background += 1
			total += 1
	return float(non_background) / maxf(1.0, float(total))


func _crop_stage(source: Image, center: Vector2, width: int, height: int) -> Image:
	var safe_width := mini(width, source.get_width())
	var safe_height := mini(height, source.get_height())
	var left := clampi(int(center.x - float(safe_width) * 0.5), 0, source.get_width() - safe_width)
	var top := clampi(int(center.y - float(safe_height) * 0.5), 0, source.get_height() - safe_height)
	return source.get_region(Rect2i(left, top, safe_width, safe_height))


func _measure_pixel_delta(first: Image, second: Image) -> float:
	if first.is_empty() or second.is_empty() or first.get_size() != second.get_size():
		return 1.0
	var total := 0
	var changed := 0
	for y in range(0, first.get_height(), 3):
		for x in range(0, first.get_width(), 3):
			var a := first.get_pixel(x, y)
			var b := second.get_pixel(x, y)
			var difference := maxf(absf(a.r - b.r), maxf(absf(a.g - b.g), absf(a.b - b.b)))
			if difference >= PIXEL_DELTA_THRESHOLD:
				changed += 1
			total += 1
	return float(changed) / maxf(1.0, float(total))


func _fail(message: String) -> void:
	_failures.append(message)
