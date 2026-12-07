extends Control
## Renderer-backed inspection gallery. It builds previews through the same Building scene
## and Building._create_visual() path used by live city placement; it never mutates city data.

const BuildingScene := preload("res://scenes/buildings/Building.tscn")

const CATEGORY_LABELS := {
	"residential": "Residential",
	"commercial": "Commercial",
	"industrial": "Industrial",
	"service": "City Services",
	"park": "Parks",
	"specialization": "Culture & Landmarks"
}
const STAGE_DESCRIPTIONS := {
	"residential": ["Base residence", "Connected garage / side wing", "Upper-floor volume and balcony", "Distinctive vertical massing", "Terrace and roof amenities", "Final premium crown / penthouse"],
	"commercial": ["Trade-specific storefront", "Connected side annex", "Upper-floor volume and glazing", "Vertical corner tower", "Rooftop terrace canopy", "Glazed pavilion and crown"],
	"industrial": ["Core production facility", "Production annex and loading bay", "Raised processing hall", "Storage / process equipment", "Elevated pipe gantry", "Control room and exhaust stack"],
	"service": ["Core service facility", "Connected utility structure", "Expanded operational equipment", "Elevated service infrastructure", "Additional functional facility", "Operations / control volume"],
	"park": ["Base public landscape", "Expanded paths and planting", "New public-space feature", "Additional landscape structure", "Expanded visitor amenity", "Roofed pavilion / signature feature"],
	"specialization": ["Core civic / cultural identity", "Connected annex", "Raised gallery volume", "Colonnade / architectural rhythm", "Roof lantern / glazed pavilion", "Type-specific architectural crown"]
}

var _category_option: OptionButton
var _type_option: OptionButton
var _viewport: SubViewport
var _viewport_container: SubViewportContainer
var _display_root: Node3D
var _camera: Camera3D
var _status_label: Label
var _summary_label: Label
var _displayed_buildings: Array[Node3D] = []
var _selected_category := "residential"
var _selected_type := ""
var _dragging := false
var _max_visible_stage := 6
var _stage_header_labels: Array[Label] = []
var _stage_indicator: Label
var _previous_stage_button: Button
var _next_stage_button: Button
var _selected_stage := 1
var _mobile_layout := false
var _compact_landscape := false
var _rebuild_generation := 0

func _ready() -> void:
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	mouse_filter = Control.MOUSE_FILTER_STOP
	_build_interface()
	_build_preview_world()
	_populate_categories()
	_populate_types()
	_rebuild_gallery()
	get_viewport().size_changed.connect(_on_viewport_resized)

func _build_interface() -> void:
	_mobile_layout = _is_mobile_layout()
	_compact_landscape = get_viewport_rect().size.y <= 500.0
	var backdrop := ColorRect.new()
	backdrop.color = Color(0.025, 0.045, 0.075, 0.97)
	backdrop.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	backdrop.mouse_filter = Control.MOUSE_FILTER_STOP
	add_child(backdrop)

	var panel := PanelContainer.new()
	panel.name = "BuildingGalleryPanel"
	panel.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	panel.offset_left = 8.0 if _mobile_layout else 22.0
	panel.offset_top = 8.0 if _mobile_layout else 18.0
	panel.offset_right = -8.0 if _mobile_layout else -22.0
	panel.offset_bottom = -8.0 if _mobile_layout else -18.0
	add_child(panel)

	var outer := VBoxContainer.new()
	outer.add_theme_constant_override("separation", 7 if _mobile_layout else 12)
	panel.add_child(outer)

	var header := HBoxContainer.new()
	outer.add_child(header)
	var heading := Label.new()
	heading.text = "BUILDING GALLERY"
	heading.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	heading.add_theme_font_size_override("font_size", 18 if _mobile_layout else 24)
	header.add_child(heading)
	var close_button := Button.new()
	close_button.text = "✕" if _mobile_layout else "CLOSE"
	close_button.custom_minimum_size = Vector2(48, 44) if _mobile_layout else Vector2(86, 42)
	close_button.pressed.connect(queue_free)
	header.add_child(close_button)

	var selectors := VBoxContainer.new()
	selectors.add_theme_constant_override("separation", 3)
	outer.add_child(selectors)
	var category_label := Label.new()
	category_label.text = "BUILDING FAMILY"
	category_label.add_theme_font_size_override("font_size", 12)
	category_label.visible = not _compact_landscape
	selectors.add_child(category_label)
	_category_option = OptionButton.new()
	_category_option.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_category_option.custom_minimum_size.y = 36 if _compact_landscape else 44
	_category_option.item_selected.connect(_on_category_selected)
	selectors.add_child(_category_option)
	var type_label := Label.new()
	type_label.text = "BUILDING TYPE"
	type_label.add_theme_font_size_override("font_size", 12)
	type_label.visible = not _compact_landscape
	selectors.add_child(type_label)
	_type_option = OptionButton.new()
	_type_option.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_type_option.custom_minimum_size.y = 36 if _compact_landscape else 44
	_type_option.item_selected.connect(_on_type_selected)
	selectors.add_child(_type_option)

	var stage_controls := HBoxContainer.new()
	stage_controls.add_theme_constant_override("separation", 6)
	outer.add_child(stage_controls)
	_previous_stage_button = Button.new()
	_previous_stage_button.text = "‹ PREV"
	_previous_stage_button.custom_minimum_size = Vector2(76, 36) if _compact_landscape else Vector2(82, 42)
	_previous_stage_button.pressed.connect(_change_stage.bind(-1))
	stage_controls.add_child(_previous_stage_button)
	_stage_indicator = Label.new()
	_stage_indicator.text = "STAGE 1 / 6"
	_stage_indicator.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_stage_indicator.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	_stage_indicator.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_stage_indicator.add_theme_font_size_override("font_size", 15)
	stage_controls.add_child(_stage_indicator)
	_next_stage_button = Button.new()
	_next_stage_button.text = "NEXT ›"
	_next_stage_button.custom_minimum_size = Vector2(82, 42)
	_next_stage_button.pressed.connect(_change_stage.bind(1))
	stage_controls.add_child(_next_stage_button)
	var reset_button := Button.new()
	reset_button.text = "RESET"
	reset_button.custom_minimum_size = Vector2(62, 36) if _compact_landscape else Vector2(68, 42)
	reset_button.pressed.connect(_reset_camera)
	stage_controls.add_child(reset_button)

	_viewport_container = SubViewportContainer.new()
	_viewport_container.name = "BuildingPreviewViewport"
	_viewport_container.custom_minimum_size = Vector2(0.0, 145.0 if _compact_landscape else (260.0 if _mobile_layout else 390.0))
	_viewport_container.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_viewport_container.size_flags_vertical = Control.SIZE_EXPAND_FILL
	_viewport_container.stretch = true
	_viewport_container.gui_input.connect(_on_preview_input)
	outer.add_child(_viewport_container)

	_summary_label = Label.new()
	_summary_label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_summary_label.custom_minimum_size.y = 26.0 if _compact_landscape else 38.0
	_summary_label.add_theme_font_size_override("font_size", 13)
	outer.add_child(_summary_label)

	var capture_button := Button.new()
	capture_button.text = "SAVE VISUAL EVIDENCE"
	capture_button.custom_minimum_size.y = 38 if _compact_landscape else 46
	capture_button.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	capture_button.pressed.connect(_capture_evidence)
	outer.add_child(capture_button)

	_status_label = Label.new()
	_status_label.text = "Drag to rotate · Swipe vertically to zoom" if _mobile_layout else "Drag to rotate · Wheel to zoom"
	_status_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_status_label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_status_label.add_theme_font_size_override("font_size", 11)
	outer.add_child(_status_label)

func _is_mobile_layout() -> bool:
	return get_viewport_rect().size.x <= 900.0

func _on_viewport_resized() -> void:
	var should_be_mobile := _is_mobile_layout()
	var should_be_compact := get_viewport_rect().size.y <= 500.0
	if should_be_mobile != _mobile_layout or should_be_compact != _compact_landscape:
		_mobile_layout = should_be_mobile
		_compact_landscape = should_be_compact
		for child in get_children():
			child.queue_free()
		_stage_header_labels.clear()
		_build_interface()
		_build_preview_world()
		_populate_categories()
		_populate_types()
		_rebuild_gallery()
	else:
		_refresh_preview_after_layout()

func _refresh_preview_after_layout() -> void:
	# Control containers resolve their final size after the resize notification.
	# Wait for layout before resizing the SubViewport or fitting its camera.
	await get_tree().process_frame
	await get_tree().process_frame
	if not is_instance_valid(_viewport_container) or not is_instance_valid(_viewport) or not is_instance_valid(_camera):
		return
	if _selected_type.is_empty() or not BuildManager.building_types.has(_selected_type):
		return
	var definition: Dictionary = BuildManager.building_types[_selected_type]
	var footprint: Vector2i = definition.get("size", Vector2i(2, 2))
	var width := float(footprint.x) * BuildManager.GRID_SIZE
	var depth := float(footprint.y) * BuildManager.GRID_SIZE
	var spacing := maxf(7.5, maxf(width, depth) + 2.6)
	var visible_count := 1 if _mobile_layout else _max_visible_stage
	var total_width := float(visible_count - 1) * spacing + width
	_update_camera_fit(total_width, depth)
	_viewport.render_target_update_mode = SubViewport.UPDATE_ALWAYS
	_camera.current = true

func _change_stage(delta: int) -> void:
	_selected_stage = clampi(_selected_stage + delta, 1, _max_visible_stage)
	_rebuild_gallery()

func _build_preview_world() -> void:
	_viewport = SubViewport.new()
	_viewport.name = "BuildingGallerySubViewport"
	_viewport.size = Vector2i(1280, 600)
	_viewport.size_2d_override = Vector2i(1280, 600)
	_viewport.size_2d_override_stretch = true
	_viewport.own_world_3d = true
	# Create and assign the preview world explicitly. This avoids relying on the
	# SubViewportContainer parent-world inheritance path in browser/mobile builds.
	_viewport.world_3d = World3D.new()
	_viewport.render_target_clear_mode = SubViewport.CLEAR_MODE_ALWAYS
	_viewport.render_target_update_mode = SubViewport.UPDATE_ALWAYS
	_viewport_container.add_child(_viewport)

	var environment := Environment.new()
	environment.background_mode = Environment.BG_COLOR
	environment.background_color = Color("#B8CCD7")
	environment.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	environment.ambient_light_color = Color("#DDE8ED")
	environment.ambient_light_energy = 0.85
	var world_environment := WorldEnvironment.new()
	world_environment.environment = environment
	_viewport.add_child(world_environment)

	var light := DirectionalLight3D.new()
	light.rotation_degrees = Vector3(-48.0, -32.0, 0.0)
	light.light_energy = 1.15
	light.shadow_enabled = false
	_viewport.add_child(light)

	var ground := MeshInstance3D.new()
	var ground_mesh := PlaneMesh.new()
	ground_mesh.size = Vector2(72.0, 28.0)
	ground.mesh = ground_mesh
	var ground_material := StandardMaterial3D.new()
	ground_material.albedo_color = Color("#78927F")
	ground_material.roughness = 1.0
	ground.material_override = ground_material
	ground.position.y = -0.12
	_viewport.add_child(ground)

	_display_root = Node3D.new()
	_display_root.name = "SixStageBuildingDisplay"
	_viewport.add_child(_display_root)
	_camera = Camera3D.new()
	_camera.name = "GalleryCamera"
	_camera.projection = Camera3D.PROJECTION_ORTHOGONAL
	_camera.size = 23.0
	_camera.position = Vector3(0.0, 24.0, 34.0)
	_viewport.add_child(_camera)
	_camera.look_at(Vector3(0.0, 2.0, 0.0), Vector3.UP)
	_camera.current = true

func _populate_categories() -> void:
	_category_option.clear()
	var categories: Array[String] = []
	for type_id in BuildManager.building_types.keys():
		var category := str(BuildManager.building_types[type_id].get("category", ""))
		if not category.is_empty() and not categories.has(category):
			categories.append(category)
	categories.sort()
	for category in categories:
		_category_option.add_item(str(CATEGORY_LABELS.get(category, category.capitalize())))
		_category_option.set_item_metadata(_category_option.item_count - 1, category)
	var preferred_index := 0
	for index in range(_category_option.item_count):
		if str(_category_option.get_item_metadata(index)) == _selected_category:
			preferred_index = index
			break
	_category_option.select(preferred_index)
	_selected_category = str(_category_option.get_item_metadata(preferred_index))
	_update_stage_tooltips()

func _update_stage_tooltips() -> void:
	var descriptions: Array = STAGE_DESCRIPTIONS.get(_selected_category, [])
	for index in range(_stage_header_labels.size()):
		var stage_number := index + 1
		var description := str(descriptions[index]) if index < descriptions.size() else "Actual catalog upgrade stage"
		_stage_header_labels[index].tooltip_text = "Stage %d · %s" % [stage_number, description]

func _populate_types() -> void:
	_type_option.clear()
	var ids: Array[String] = []
	for raw_id in BuildManager.building_types.keys():
		var type_id := str(raw_id)
		var definition: Dictionary = BuildManager.building_types[type_id]
		if str(definition.get("category", "")) == _selected_category:
			ids.append(type_id)
	ids.sort()
	for type_id in ids:
		var definition: Dictionary = BuildManager.building_types[type_id]
		_type_option.add_item("%s  ·  %s" % [str(definition.get("name", type_id)), type_id])
		_type_option.set_item_metadata(_type_option.item_count - 1, type_id)
	if ids.is_empty():
		_selected_type = ""
		return
	var selected_index := 0
	for index in range(_type_option.item_count):
		if str(_type_option.get_item_metadata(index)) == _selected_type:
			selected_index = index
			break
	_type_option.select(selected_index)
	_selected_type = str(_type_option.get_item_metadata(selected_index))

func _on_category_selected(index: int) -> void:
	_selected_category = str(_category_option.get_item_metadata(index))
	_update_stage_tooltips()
	_selected_type = ""
	_populate_types()
	_rebuild_gallery()

func _on_type_selected(index: int) -> void:
	_selected_type = str(_type_option.get_item_metadata(index))
	_rebuild_gallery()

func _rebuild_gallery() -> void:
	# Every rebuild supersedes the previous asynchronous build. This prevents
	# overlapping category/type changes from appending duplicate stage previews.
	_rebuild_generation += 1
	var generation := _rebuild_generation
	_displayed_buildings.clear()
	if is_instance_valid(_display_root):
		for child in _display_root.get_children():
			if child is Building:
				_display_root.remove_child(child)
				child.queue_free()
	# queue_free() is deferred. Wait until the old instances have actually left
	# the scene tree before creating same-named replacement previews.
	await get_tree().process_frame
	if generation != _rebuild_generation:
		return
	if _selected_type.is_empty() or not BuildManager.building_types.has(_selected_type):
		_summary_label.text = "No buildable catalog entries exist in this family."
		return
	await get_tree().process_frame
	if generation != _rebuild_generation:
		return
	await get_tree().process_frame
	if generation != _rebuild_generation:
		return
	var definition: Dictionary = BuildManager.building_types[_selected_type]
	_max_visible_stage = clampi(int(definition.get("max_stage", 6)), 1, 6)
	var footprint: Vector2i = definition.get("size", Vector2i(2, 2))
	var footprint_width := float(footprint.x) * BuildManager.GRID_SIZE
	var footprint_depth := float(footprint.y) * BuildManager.GRID_SIZE
	_selected_stage = clampi(_selected_stage, 1, _max_visible_stage)
	var spacing := maxf(7.5, maxf(footprint_width, footprint_depth) + 2.6)
	var first_stage := _selected_stage if _mobile_layout else 1
	var last_stage := _selected_stage if _mobile_layout else _max_visible_stage
	var visible_count := last_stage - first_stage + 1
	var total_width := float(visible_count - 1) * spacing + footprint_width
	_display_root.position = Vector3(-total_width * 0.5 + footprint_width * 0.5, 0.0, 0.0)
	_display_root.rotation = Vector3.ZERO
	_stage_indicator.text = "STAGE %d / %d" % [_selected_stage, _max_visible_stage]
	_previous_stage_button.disabled = _selected_stage <= 1
	_next_stage_button.disabled = _selected_stage >= _max_visible_stage
	_previous_stage_button.visible = _mobile_layout
	_next_stage_button.visible = _mobile_layout
	_stage_indicator.visible = _mobile_layout

	for stage in range(first_stage, last_stage + 1):
		var building := BuildingScene.instantiate() as Building
		building.name = "Preview_%s_Stage_%d" % [_selected_type, stage]
		building.building_id = "gallery_%s_%d" % [_selected_type, stage]
		building.building_type = _selected_type
		building.definition = definition.duplicate(true)
		building.status = "completed"
		building.upgrade_stage = stage
		building.position = Vector3(float(stage - first_stage) * spacing, 0.0, 0.0)
		_display_root.add_child(building)
		# Wait until @onready references and the production scene are fully ready
		# before invoking the procedural visual builder.
		await get_tree().process_frame
		if generation != _rebuild_generation:
			return
		if not is_instance_valid(building):
			continue
		building.visible = true
		if is_instance_valid(building.mesh_root):
			building.mesh_root.visible = true
			building.mesh_root.scale = Vector3.ONE
		building._create_visual()
		_displayed_buildings.append(building)
	_update_camera_fit(total_width, footprint_depth)
	var category_name := str(CATEGORY_LABELS.get(_selected_category, _selected_category.capitalize()))
	_summary_label.text = "%s  |  %s  |  Plot: %d × %d cells  |  Actual stages shown: %d" % [
		category_name, str(definition.get("name", _selected_type)),
		footprint.x, footprint.y, _max_visible_stage
	]
	await RenderingServer.frame_post_draw
	if generation != _rebuild_generation:
		return
	var visible_mesh_count := 0
	for preview in _displayed_buildings:
		if is_instance_valid(preview):
			visible_mesh_count += preview.find_children("*", "MeshInstance3D", true, false).size()
	if visible_mesh_count <= 0:
		_status_label.text = "PREVIEW ERROR: no building geometry was generated. Re-select this type to retry."
		push_error("[BuildingGallery] Preview produced no MeshInstance3D nodes for %s" % _selected_type)
	else:
		_status_label.text = "Preview ready · %d mesh parts · Drag to rotate; swipe to zoom." % visible_mesh_count

func _update_camera_fit(total_width: float, footprint_depth: float) -> void:
	var viewport_size := _viewport_container.size
	if viewport_size.x < 1.0 or viewport_size.y < 1.0:
		viewport_size = Vector2(_viewport.size)
	if viewport_size.x < 32.0 or viewport_size.y < 32.0:
		viewport_size = Vector2(1280.0, 600.0)
	# SubViewportContainer.stretch owns the SubViewport dimensions. Do not
	# assign SubViewport.size here: Godot rejects manual sizing while stretch is on.
	_viewport.render_target_update_mode = SubViewport.UPDATE_ALWAYS
	var aspect := maxf(0.65, viewport_size.x / maxf(1.0, viewport_size.y))
	var fit_width := total_width / (2.0 * aspect) * (1.22 if _mobile_layout else 1.18)
	_camera.size = clampf(maxf(10.0 if _mobile_layout else 15.0, fit_width), 10.0 if _mobile_layout else 15.0, 42.0)
	var target := Vector3(0.0, 2.0, 0.0)
	_camera.position = target + Vector3(0.0, _camera.size * 0.95, _camera.size * 1.35 + footprint_depth * 0.18)
	_camera.look_at(target, Vector3.UP)

func _on_preview_input(event: InputEvent) -> void:
	if event is InputEventMouseButton:
		if event.button_index == MOUSE_BUTTON_LEFT:
			_dragging = event.pressed
		elif event.pressed and event.button_index == MOUSE_BUTTON_WHEEL_UP:
			_camera.size = maxf(10.0, _camera.size - 1.5)
		elif event.pressed and event.button_index == MOUSE_BUTTON_WHEEL_DOWN:
			_camera.size = minf(48.0, _camera.size + 1.5)
	elif event is InputEventMouseMotion and _dragging:
		_display_root.rotation.y += event.relative.x * 0.008
	elif event is InputEventScreenDrag:
		_display_root.rotation.y += event.relative.x * 0.008
		_camera.size = clampf(_camera.size + event.relative.y * 0.025, 10.0, 48.0)

func _reset_camera() -> void:
	if _selected_type.is_empty():
		return
	_rebuild_gallery()

func _capture_evidence() -> void:
	if _displayed_buildings.is_empty():
		_status_label.text = "Nothing to capture: select a building type first."
		return
	_status_label.text = "Rendering comparison evidence…"
	await RenderingServer.frame_post_draw
	var output_dir := OS.get_user_data_dir().path_join("visual_acceptance")
	var directory_error := DirAccess.make_dir_recursive_absolute(output_dir)
	if directory_error != OK and directory_error != ERR_ALREADY_EXISTS:
		_status_label.text = "Could not create evidence folder (error %d)." % directory_error
		return
	var stamp := str(int(Time.get_unix_time_from_system()))
	var stem := "%s_%s" % [_selected_type, stamp]
	var image_path := output_dir.path_join(stem + ".png")
	var report_path := output_dir.path_join(stem + ".json")
	var image := _viewport.get_texture().get_image()
	var image_error := image.save_png(image_path)
	if image_error != OK:
		_status_label.text = "PNG capture failed (error %d)." % image_error
		return
	var definition: Dictionary = BuildManager.building_types[_selected_type]
	var stage_metrics: Array[Dictionary] = []
	for index in range(_displayed_buildings.size()):
		var metrics := _measure_building(_displayed_buildings[index])
		metrics["stage"] = _selected_stage if _mobile_layout else index + 1
		stage_metrics.append(metrics)
	var footprint: Vector2i = definition.get("size", Vector2i(2, 2))
	var report := {
		"schema": "mshin-building-visual-evidence-v1",
		"captured_unix": int(Time.get_unix_time_from_system()),
		"building_type": _selected_type,
		"building_name": str(definition.get("name", _selected_type)),
		"category": _selected_category,
		"footprint_cells": [footprint.x, footprint.y],
		"stages": stage_metrics,
		"image_file": image_path,
		"review_status": "visual_review_pending",
		"review_note": "Metrics and capture are evidence for human review; they do not automatically certify visual quality."
	}
	var report_file := FileAccess.open(report_path, FileAccess.WRITE)
	if report_file == null:
		_status_label.text = "PNG saved, but JSON report could not be written."
		return
	report_file.store_string(JSON.stringify(report, "\t"))
	report_file.close()
	_status_label.text = "Evidence saved: user://visual_acceptance/%s.png + .json" % stem

func _measure_building(root: Node) -> Dictionary:
	var bounds_min := [INF, INF, INF]
	var bounds_max := [-INF, -INF, -INF]
	var mesh_count := [0]
	_collect_mesh_metrics(root, bounds_min, bounds_max, mesh_count)
	if mesh_count[0] == 0:
		return {"mesh_instances": 0, "bounds": []}
	return {
		"mesh_instances": mesh_count[0],
		"bounds_min": bounds_min,
		"bounds_max": bounds_max,
		"dimensions": [bounds_max[0] - bounds_min[0], bounds_max[1] - bounds_min[1], bounds_max[2] - bounds_min[2]]
	}

func _collect_mesh_metrics(node: Node, bounds_min: Array, bounds_max: Array, mesh_count: Array) -> void:
	if node is MeshInstance3D and node.mesh != null:
		var local_bounds: AABB = node.mesh.get_aabb()
		var transform_3d := (node as MeshInstance3D).global_transform
		for x in [local_bounds.position.x, local_bounds.position.x + local_bounds.size.x]:
			for y in [local_bounds.position.y, local_bounds.position.y + local_bounds.size.y]:
				for z in [local_bounds.position.z, local_bounds.position.z + local_bounds.size.z]:
					var point := transform_3d * Vector3(x, y, z)
					bounds_min[0] = minf(bounds_min[0], point.x)
					bounds_min[1] = minf(bounds_min[1], point.y)
					bounds_min[2] = minf(bounds_min[2], point.z)
					bounds_max[0] = maxf(bounds_max[0], point.x)
					bounds_max[1] = maxf(bounds_max[1], point.y)
					bounds_max[2] = maxf(bounds_max[2], point.z)
		mesh_count[0] += 1
	for child in node.get_children():
		_collect_mesh_metrics(child, bounds_min, bounds_max, mesh_count)
