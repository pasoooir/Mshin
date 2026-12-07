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

func _ready() -> void:
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	mouse_filter = Control.MOUSE_FILTER_STOP
	_build_interface()
	_build_preview_world()
	_populate_categories()
	_populate_types()
	_rebuild_gallery()

func _build_interface() -> void:
	var backdrop := ColorRect.new()
	backdrop.color = Color(0.025, 0.045, 0.075, 0.94)
	backdrop.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	backdrop.mouse_filter = Control.MOUSE_FILTER_STOP
	add_child(backdrop)

	var panel := PanelContainer.new()
	panel.name = "BuildingGalleryPanel"
	panel.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	panel.offset_left = 18.0
	panel.offset_top = 14.0
	panel.offset_right = -18.0
	panel.offset_bottom = -14.0
	add_child(panel)

	var outer := VBoxContainer.new()
	outer.add_theme_constant_override("separation", 8)
	panel.add_child(outer)

	var header := HBoxContainer.new()
	outer.add_child(header)
	var heading := Label.new()
	heading.text = "MSHIN · BUILDING VISUAL ACCEPTANCE"
	heading.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	heading.add_theme_font_size_override("font_size", 22)
	header.add_child(heading)
	var close_button := Button.new()
	close_button.text = "CLOSE"
	close_button.pressed.connect(queue_free)
	header.add_child(close_button)

	var selectors := HBoxContainer.new()
	selectors.add_theme_constant_override("separation", 12)
	outer.add_child(selectors)
	var category_label := Label.new()
	category_label.text = "FAMILY"
	selectors.add_child(category_label)
	_category_option = OptionButton.new()
	_category_option.custom_minimum_size.x = 190.0
	_category_option.item_selected.connect(_on_category_selected)
	selectors.add_child(_category_option)
	var type_label := Label.new()
	type_label.text = "BUILDING"
	selectors.add_child(type_label)
	_type_option = OptionButton.new()
	_type_option.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_type_option.item_selected.connect(_on_type_selected)
	selectors.add_child(_type_option)
	var reset_button := Button.new()
	reset_button.text = "RESET VIEW"
	reset_button.pressed.connect(_reset_camera)
	selectors.add_child(reset_button)

	var stage_header := HBoxContainer.new()
	stage_header.add_theme_constant_override("separation", 4)
	outer.add_child(stage_header)
	for stage in range(1, 7):
		var stage_label := Label.new()
		stage_label.text = "STAGE %d" % stage
		stage_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		stage_label.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		stage_label.add_theme_font_size_override("font_size", 14)
		stage_header.add_child(stage_label)
		_stage_header_labels.append(stage_label)

	_viewport_container = SubViewportContainer.new()
	_viewport_container.name = "BuildingPreviewViewport"
	_viewport_container.custom_minimum_size = Vector2(0.0, 390.0)
	_viewport_container.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_viewport_container.size_flags_vertical = Control.SIZE_EXPAND_FILL
	_viewport_container.stretch = true
	_viewport_container.gui_input.connect(_on_preview_input)
	outer.add_child(_viewport_container)

	_summary_label = Label.new()
	_summary_label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_summary_label.custom_minimum_size.y = 42.0
	outer.add_child(_summary_label)

	var footer := HBoxContainer.new()
	outer.add_child(footer)
	_status_label = Label.new()
	_status_label.text = "Drag to orbit · Mouse wheel to zoom · Capture stores a PNG and JSON report"
	_status_label.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	footer.add_child(_status_label)
	var capture_button := Button.new()
	capture_button.text = "CAPTURE EVIDENCE"
	capture_button.pressed.connect(_capture_evidence)
	footer.add_child(capture_button)

func _build_preview_world() -> void:
	_viewport = SubViewport.new()
	_viewport.name = "BuildingGallerySubViewport"
	_viewport.size = Vector2i(1280, 600)
	_viewport.size_2d_override = Vector2i(1280, 600)
	_viewport.size_2d_override_stretch = true
	_viewport.own_world_3d = true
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
	_camera.look_at(Vector3(0.0, 2.0, 0.0), Vector3.UP)
	_camera.current = true
	_viewport.add_child(_camera)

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
	for building in _displayed_buildings:
		if is_instance_valid(building):
			building.queue_free()
	_displayed_buildings.clear()
	if _selected_type.is_empty() or not BuildManager.building_types.has(_selected_type):
		_summary_label.text = "No buildable catalog entries exist in this family."
		return
	await get_tree().process_frame
	var definition: Dictionary = BuildManager.building_types[_selected_type]
	_max_visible_stage = clampi(int(definition.get("max_stage", 6)), 1, 6)
	var footprint: Vector2i = definition.get("size", Vector2i(2, 2))
	var footprint_width := float(footprint.x) * BuildManager.GRID_SIZE
	var footprint_depth := float(footprint.y) * BuildManager.GRID_SIZE
	var spacing := maxf(7.5, maxf(footprint_width, footprint_depth) + 2.6)
	var total_width := float(_max_visible_stage - 1) * spacing + footprint_width
	_display_root.position = Vector3(-total_width * 0.5 + footprint_width * 0.5, 0.0, 0.0)
	_display_root.rotation = Vector3.ZERO

	for stage in range(1, _max_visible_stage + 1):
		var building := BuildingScene.instantiate() as Building
		building.name = "Preview_%s_Stage_%d" % [_selected_type, stage]
		building.building_id = "gallery_%s_%d" % [_selected_type, stage]
		building.building_type = _selected_type
		building.definition = definition.duplicate(true)
		building.status = "completed"
		building.upgrade_stage = stage
		building.position = Vector3(float(stage - 1) * spacing, 0.0, 0.0)
		_display_root.add_child(building)
		building._create_visual()
		_displayed_buildings.append(building)
	_update_camera_fit(total_width, footprint_depth)
	var category_name := str(CATEGORY_LABELS.get(_selected_category, _selected_category.capitalize()))
	_summary_label.text = "%s  |  %s  |  Plot: %d × %d cells  |  Actual stages shown: %d" % [
		category_name, str(definition.get("name", _selected_type)),
		footprint.x, footprint.y, _max_visible_stage
	]
	_status_label.text = "Same Building scene + procedural/model builder as gameplay. Drag to orbit; wheel to zoom."

func _update_camera_fit(total_width: float, footprint_depth: float) -> void:
	var viewport_size := Vector2(_viewport.size)
	var aspect := maxf(1.0, viewport_size.x / maxf(1.0, viewport_size.y))
	_camera.size = clampf(maxf(15.0, total_width / (2.0 * aspect) * 1.18), 15.0, 42.0)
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
		metrics["stage"] = index + 1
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
