extends Node3D

signal road_placed(grid_pos: Vector2i)
signal road_removed(grid_pos: Vector2i)
signal road_upgraded(grid_pos: Vector2i, new_level: int)
signal road_mode_changed(active: bool)
signal road_network_reset

const PlacementGeometry = preload("res://scripts/systems/BuildingPlacementGeometry.gd")
const RoadProfiles = preload("res://scripts/systems/RoadProfileCatalog.gd")
const GRID_SIZE: float = PlacementGeometry.GRID_SIZE
const GRID_HALF: float = GRID_SIZE * 0.5
const ROAD_COST: int = 0 # Base road paving is free; upgrades remain paid.
const MOTORWAY_CARRIAGEWAY_WIDTH: float = PlacementGeometry.ASPHALT_WIDTH
# Road upgrades change capacity/markings only; the physical asphalt stays two-car width.
# The 7.4 m asphalt envelope contains two 0.7 m sidewalks, two 0.08 m curbs and a 5.84 m vehicle carriageway.
const SIDEWALK_CLEAR_WIDTH: float = PlacementGeometry.SIDEWALK_WIDTH
const SIDEWALK_WIDTH_BY_LEVEL: Array[float] = [SIDEWALK_CLEAR_WIDTH, SIDEWALK_CLEAR_WIDTH, SIDEWALK_CLEAR_WIDTH, SIDEWALK_CLEAR_WIDTH]
const CURB_WIDTH: float = PlacementGeometry.CURB_WIDTH
const CURB_OVERLAP: float = PlacementGeometry.CURB_OVERLAP
# Each half-cell arm overlaps its neighbor slightly so connected road surfaces cannot expose seams.
const ROAD_SURFACE_ARM_OVERLAP: float = 0.01
const PEDESTRIAN_SURFACE_ARM_OVERLAP: float = 0.02
const ROAD_SURFACE_ARM_LENGTH: float = GRID_HALF + ROAD_SURFACE_ARM_OVERLAP
const PEDESTRIAN_SURFACE_ARM_LENGTH: float = GRID_HALF + PEDESTRIAN_SURFACE_ARM_OVERLAP
const ROAD_UPGRADE_COSTS_PER_TILE: Array[int] = [300, 1200, 1500]
const ROAD_UPGRADE_REQUIRED_LEVELS: Array[int] = CityRules.ROAD_UPGRADE_REQUIRED_LEVELS
const ROAD_SURFACE_Y: float = 0.04
const ROAD_SURFACE_HEIGHT: float = 0.08
const ROAD_TEXTURE_WORLD_SCALE: float = 8.0
const ROAD_CENTERLINE_DASH_LENGTH: float = 0.72
const ROAD_CENTERLINE_DASH_WIDTH: float = 0.12
const CROSSWALK_STRIPE_COUNT: int = 4
const CROSSWALK_STRIPE_WIDTH: float = 0.30 # 300 mm (approximately 12 in) transverse bar width.
const CROSSWALK_STRIPE_PITCH: float = 0.48 # 180 mm clear gap between adjacent bars.
const CROSSWALK_CARRIAGEWAY_MARGIN: float = 0.30
const STOP_LINE_WIDTH: float = 0.30 # 300 mm stop bar.
const STOP_LINE_OFFSET: float = 2.10
const ROAD_MARKING_Y: float = 0.088
const CITY_CENTERLINE_SOLID_WIDTH: float = 0.18
const CITY_LANE_DIVIDER_OFFSET: float = RoadProfiles.LEGACY_LANE_DIVIDER_OFFSET
const CITY_LANE_DASH_LENGTH: float = 0.62
const CITY_LANE_DASH_WIDTH: float = 0.075
const ROAD_RENDER_CHUNK_SIZE: int = 8
const GATEWAY_ROAD_CELL := Vector2i(-23, -1)
const STARTER_ACCESS_LAST_X: int = -23
const STARTER_ACCESS_LOGICAL_CELL_COUNT: int = 2

const DIR_UP := Vector2i(0, -1)
const DIR_DOWN := Vector2i(0, 1)
const DIR_LEFT := Vector2i(-1, 0)
const DIR_RIGHT := Vector2i(1, 0)
const CARDINAL_DIRECTIONS: Array[Vector2i] = [DIR_UP, DIR_RIGHT, DIR_DOWN, DIR_LEFT]

const TILE_END: String = "end"
const TILE_STRAIGHT: String = "straight"
const TILE_CORNER: String = "corner"
const TILE_T: String = "t_junction"
const TILE_CROSS: String = "cross"

var roads: Dictionary = {}
var _owned_road_meshes: Array[Node3D] = []
var road_levels: Dictionary = {}
var road_refresh_counts: Dictionary = {}
# Logical per-tile meshes are retained for cheap topology rebuilds, while only
# one combined renderer node per spatial chunk is submitted to the scene.
var _road_render_chunks: Dictionary = {}
var is_road_mode: bool = false
var is_road_upgrade_mode: bool = false
var _service_recalc_queued: bool = false
var _road_connectivity_dirty := true
var _gateway_connected_roads: Dictionary = {}
# Frozen classification boundary for the seeded starter corridor. Never infer it from a road map after edits.
var _starter_access_last_x: int = STARTER_ACCESS_LAST_X
# Cached grid cells touched by the rendered street surface (asphalt, curb,
# sidewalks and junction paving), not merely by the logical traffic graph.
var _road_surface_occupancy: Dictionary = {}
# Exact world-space rectangles prevent a whole 2 m grid cell from being treated as blocked when only a thin edge is covered.
var _road_surface_rects: Array[Rect2] = []
var _pedestrian_surface_occupancy: Dictionary = {}
var _junction_pedestrian_occupancy: Dictionary = {}
var _road_surface_occupancy_dirty := true
var _road_preview_root: Node3D
var _road_preview_cells: Array[Vector2i] = []
var _road_preview_valid: bool = true
var _road_preview_materials: Dictionary = {}

static var _shared_asphalt_material: StandardMaterial3D
var _weather_surface_tween: Tween
var _snow_coverage := 0.0
var _current_weather_surface := "clear"
static var _shared_sidewalk_material: StandardMaterial3D
static var _shared_curb_material: StandardMaterial3D
static var _shared_yellow_material: StandardMaterial3D
static var _shared_white_material: StandardMaterial3D

# Autoloads are optional when RoadSystem is loaded by isolated smoke tests.
# Resolve them at runtime instead of binding their global names at parse time.
func _get_optional_autoload(singleton_name: String) -> Node:
	return get_node_or_null(NodePath("/root/" + singleton_name))

func _ready() -> void:
	_road_preview_root = Node3D.new()
	_road_preview_root.name = "RoadPlacementPreview"
	_road_preview_root.visible = false
	add_child(_road_preview_root)
	var weather_manager := _get_optional_autoload("DayNightWeatherManager")
	if is_instance_valid(weather_manager):
		set_weather_surface_state(str(weather_manager.get("current_weather")))
		set_snow_coverage(float(weather_manager.call("get_snow_coverage")))
	print("[RoadSystem] Ready")

func _exit_tree() -> void:
	# The registry is the ownership source of truth: test fixtures and save/load
	# paths can temporarily mutate the logical road dictionary independently.
	for road_mesh in _owned_road_meshes.duplicate():
		if is_instance_valid(road_mesh):
			_release_road_mesh(road_mesh)
	_owned_road_meshes.clear()
	roads.clear()
	_road_render_chunks.clear()


func _register_road_mesh(road_mesh: Node3D) -> Node3D:
	_owned_road_meshes.append(road_mesh)
	return road_mesh


func _release_road_mesh(road_mesh: Node3D) -> void:
	if not is_instance_valid(road_mesh):
		return
	_owned_road_meshes.erase(road_mesh)
	# queue_free() is deferred through SceneTree. Detached logical tiles and
	# temporary preview meshes must be released synchronously.
	if road_mesh.get_parent() == null:
		road_mesh.free()
	else:
		road_mesh.queue_free()

func set_road_mode(active: bool) -> void:
	is_road_mode = active
	is_road_upgrade_mode = false
	road_mode_changed.emit(is_road_mode or is_road_upgrade_mode)
	if active:
		_cancel_build_placement_if_available()
	else:
		clear_road_preview()

func set_road_upgrade_mode(active: bool) -> void:
	is_road_upgrade_mode = active
	if active:
		is_road_mode = false
	road_mode_changed.emit(is_road_mode or is_road_upgrade_mode)
	if active:
		_cancel_build_placement_if_available()
		clear_road_preview()

# RoadSystem is also loaded by isolated geometry/smoke tests where project
# autoload singletons may not be registered. Resolve the optional runtime
# service dynamically so this script has no compile-time BuildManager symbol.
func _cancel_build_placement_if_available() -> void:
	var build_manager := get_node_or_null("/root/BuildManager")
	if build_manager != null and build_manager.has_method("cancel_placement"):
		build_manager.call("cancel_placement")

# Shared physical edge for the curb's outer face and sidewalk's inner face.
func _pedestrian_edge_offset(vehicle_half_width: float) -> float:
	return vehicle_half_width + CURB_WIDTH


# Canonical cross-section used by rendering, intersection paving and collision
# occupancy. Keeping these dimensions together prevents a visible sidewalk from
# extending beyond the cells reserved for it (or reserving cells it never covers).
func _get_road_cross_section(road_level: int, is_gateway: bool = false) -> Dictionary:
	# Upgrade level changes capacity/markings, never physical class. Until a
	# class-selection workflow is introduced, every city tile and Gateway
	# resolves to the saved-city-compatible legacy profile.
	var road_class := RoadProfiles.CLASS_LEGACY_LOCAL
	var profile := RoadProfiles.get_profile(road_class)
	var asphalt_width := float(profile.get("total_envelope_width", PlacementGeometry.ASPHALT_WIDTH))
	var vehicle_width := float(profile.get("carriageway_width", PlacementGeometry.VEHICLE_CARRIAGEWAY_WIDTH))
	var curb_width := float(profile.get("curb_width", CURB_WIDTH))
	var sidewalk_width := float(profile.get("sidewalk_width", SIDEWALK_CLEAR_WIDTH))
	return {
		"road_class": road_class,
		"road_level": clampi(road_level, 1, 4),
		"is_gateway": is_gateway,
		"asphalt_width": asphalt_width,
		"asphalt_half_width": asphalt_width * 0.5,
		"vehicle_width": vehicle_width,
		"vehicle_half_width": vehicle_width * 0.5,
		"curb_width": curb_width,
		"sidewalk_width": sidewalk_width,
		"outer_extent": asphalt_width * 0.5,
		"lane_center_offsets": RoadProfiles.get_lane_center_offsets(road_class),
		"driver_lane_offset": RoadProfiles.get_driver_lane_offset(road_class)
	}

func clear_road_preview() -> void:
	_road_preview_cells.clear()
	_road_preview_valid = true
	if not is_instance_valid(_road_preview_root):
		return
	for child in _road_preview_root.get_children():
		child.free()
	_road_preview_root.visible = false

func update_road_preview(path: Array[Vector2i], valid: bool) -> void:
	clear_road_preview()
	_road_preview_valid = valid
	for cell in path:
		_road_preview_cells.append(cell)
	if path.is_empty() or DisplayServer.get_name() == "headless":
		return
	if not is_instance_valid(_road_preview_root):
		return

	# Build preview tiles with the exact production road-mesh generator. Use a
	# shallow temporary road graph so turns and junctions get their final shape
	# without mutating the real network or triggering traffic/service updates.
	var original_roads: Dictionary = roads
	var preview_roads: Dictionary = roads.duplicate()
	var preview_cells: Array[Vector2i] = []
	var seen: Dictionary = {}
	for cell in path:
		if seen.has(cell) or original_roads.has(cell):
			continue
		seen[cell] = true
		preview_roads[cell] = null
		preview_cells.append(cell)
	if preview_cells.is_empty():
		return

	var tools: Array[SurfaceTool] = []
	for _surface_index in range(5):
		var surface_tool := SurfaceTool.new()
		surface_tool.begin(Mesh.PRIMITIVE_TRIANGLES)
		tools.append(surface_tool)

	roads = preview_roads
	for cell in preview_cells:
		var preview_node := _create_road_mesh(cell)
		if not preview_node is MeshInstance3D:
			if is_instance_valid(preview_node):
				_release_road_mesh(preview_node)
			continue
		var preview_tile := preview_node as MeshInstance3D
		var preview_mesh := preview_tile.mesh as ArrayMesh
		if preview_mesh == null:
			_release_road_mesh(preview_tile)
			continue
		var tile_origin := Vector3(float(cell.x) * GRID_SIZE + GRID_HALF, 0.0, float(cell.y) * GRID_SIZE + GRID_HALF)
		var local_transform := Transform3D(Basis.IDENTITY, tile_origin)
		for surface_index in range(preview_mesh.get_surface_count()):
			var source_material := preview_mesh.surface_get_material(surface_index)
			var material_index := _road_material_surface_index(source_material)
			if material_index >= 0:
				tools[material_index].append_from(preview_mesh, surface_index, local_transform)
		_release_road_mesh(preview_tile)
	roads = original_roads

	var combined_mesh := ArrayMesh.new()
	for material_index in range(tools.size()):
		var arrays: Array = tools[material_index].commit_to_arrays()
		if arrays.size() <= Mesh.ARRAY_VERTEX:
			continue
		var vertex_data: Variant = arrays[Mesh.ARRAY_VERTEX]
		if not vertex_data is PackedVector3Array or vertex_data.size() < 3:
			continue
		var surface_index := combined_mesh.get_surface_count()
		combined_mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays)
		if combined_mesh.get_surface_count() > surface_index:
			combined_mesh.surface_set_material(surface_index, _get_road_preview_material(material_index))
	if combined_mesh.get_surface_count() > 0:
		var preview_instance := MeshInstance3D.new()
		preview_instance.name = "RoadPlacementPreviewGeometry"
		preview_instance.mesh = combined_mesh
		preview_instance.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		preview_instance.set_meta("road_preview_valid", valid)
		_road_preview_root.add_child(preview_instance)
	_add_road_preview_grid(preview_cells, valid)
	_road_preview_root.visible = not _road_preview_root.get_children().is_empty()

func _get_road_preview_material(surface_index: int) -> StandardMaterial3D:
	# Preview and committed road chunks must share the exact same production
	# materials. Validity remains visible through the separate preview grid.
	match surface_index:
		0: return _get_asphalt_material()
		1: return _get_yellow_marking_material()
		2: return _get_white_marking_material()
		3: return _get_curb_material()
		4: return _get_sidewalk_material()
		_: return _get_asphalt_material()

func _add_road_preview_grid(cells: Array[Vector2i], valid: bool) -> void:
	var grid_tool := SurfaceTool.new()
	grid_tool.begin(Mesh.PRIMITIVE_TRIANGLES)
	const GRID_LINE_WIDTH: float = 0.025
	for cell in cells:
		var cell_center := Vector3(float(cell.x) * GRID_SIZE + GRID_HALF, 0.0, float(cell.y) * GRID_SIZE + GRID_HALF)
		_append_top_quad(grid_tool, Vector2i.ZERO, cell_center + Vector3(0.0, 0.18, -GRID_HALF + GRID_LINE_WIDTH * 0.5), Vector3(GRID_SIZE, 0.006, GRID_LINE_WIDTH))
		_append_top_quad(grid_tool, Vector2i.ZERO, cell_center + Vector3(0.0, 0.18, GRID_HALF - GRID_LINE_WIDTH * 0.5), Vector3(GRID_SIZE, 0.006, GRID_LINE_WIDTH))
		_append_top_quad(grid_tool, Vector2i.ZERO, cell_center + Vector3(-GRID_HALF + GRID_LINE_WIDTH * 0.5, 0.18, 0.0), Vector3(GRID_LINE_WIDTH, 0.006, GRID_SIZE))
		_append_top_quad(grid_tool, Vector2i.ZERO, cell_center + Vector3(GRID_HALF - GRID_LINE_WIDTH * 0.5, 0.18, 0.0), Vector3(GRID_LINE_WIDTH, 0.006, GRID_SIZE))
	var grid_mesh := ArrayMesh.new()
	grid_tool.commit(grid_mesh)
	if grid_mesh.get_surface_count() == 0:
		return
	var grid_material := StandardMaterial3D.new()
	grid_material.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	grid_material.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	grid_material.depth_draw_mode = BaseMaterial3D.DEPTH_DRAW_DISABLED
	grid_material.cull_mode = BaseMaterial3D.CULL_DISABLED
	grid_material.albedo_color = Color(0.20, 0.95, 0.48, 0.96) if valid else Color(1.0, 0.20, 0.14, 0.98)
	var grid_instance := MeshInstance3D.new()
	grid_instance.name = "RoadPreviewGrid"
	grid_instance.mesh = grid_mesh
	grid_instance.material_override = grid_material
	grid_instance.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	_road_preview_root.add_child(grid_instance)


func _add_road_upgrade_highlight(cells: Array[Vector2i], valid: bool) -> void:
	var fill_tool := SurfaceTool.new()
	fill_tool.begin(Mesh.PRIMITIVE_TRIANGLES)
	var border_tool := SurfaceTool.new()
	border_tool.begin(Mesh.PRIMITIVE_TRIANGLES)
	var carriageway_width := PlacementGeometry.ASPHALT_WIDTH - 2.0 * SIDEWALK_CLEAR_WIDTH - 2.0 * CURB_WIDTH
	const FILL_Y: float = 0.20
	const BORDER_Y: float = 0.25
	const BORDER_WIDTH: float = 0.10
	for cell in cells:
		var cell_center := Vector3(float(cell.x) * GRID_SIZE + GRID_HALF, 0.0, float(cell.y) * GRID_SIZE + GRID_HALF)
		var connections := get_road_connections(cell)
		var horizontal := connections.has(DIR_LEFT) or connections.has(DIR_RIGHT)
		if horizontal:
			_append_top_quad(fill_tool, Vector2i.ZERO, cell_center + Vector3(0.0, FILL_Y, 0.0), Vector3(GRID_SIZE - 0.12, 0.008, carriageway_width - 0.14))
			_append_top_quad(border_tool, Vector2i.ZERO, cell_center + Vector3(0.0, BORDER_Y, -carriageway_width * 0.5), Vector3(GRID_SIZE, 0.008, BORDER_WIDTH))
			_append_top_quad(border_tool, Vector2i.ZERO, cell_center + Vector3(0.0, BORDER_Y, carriageway_width * 0.5), Vector3(GRID_SIZE, 0.008, BORDER_WIDTH))
			_append_top_quad(border_tool, Vector2i.ZERO, cell_center + Vector3(-GRID_HALF + BORDER_WIDTH * 0.5, BORDER_Y, 0.0), Vector3(BORDER_WIDTH, 0.008, carriageway_width))
			_append_top_quad(border_tool, Vector2i.ZERO, cell_center + Vector3(GRID_HALF - BORDER_WIDTH * 0.5, BORDER_Y, 0.0), Vector3(BORDER_WIDTH, 0.008, carriageway_width))
		else:
			# A road with no horizontal neighbor is vertical; this also provides
			# a deterministic orientation for a one-tile connected section.
			_append_top_quad(fill_tool, Vector2i.ZERO, cell_center + Vector3(0.0, FILL_Y, 0.0), Vector3(carriageway_width - 0.14, 0.008, GRID_SIZE - 0.12))
			_append_top_quad(border_tool, Vector2i.ZERO, cell_center + Vector3(-carriageway_width * 0.5, BORDER_Y, 0.0), Vector3(BORDER_WIDTH, 0.008, GRID_SIZE))
			_append_top_quad(border_tool, Vector2i.ZERO, cell_center + Vector3(carriageway_width * 0.5, BORDER_Y, 0.0), Vector3(BORDER_WIDTH, 0.008, GRID_SIZE))
			_append_top_quad(border_tool, Vector2i.ZERO, cell_center + Vector3(0.0, BORDER_Y, -GRID_HALF + BORDER_WIDTH * 0.5), Vector3(carriageway_width, 0.008, BORDER_WIDTH))
			_append_top_quad(border_tool, Vector2i.ZERO, cell_center + Vector3(0.0, BORDER_Y, GRID_HALF - BORDER_WIDTH * 0.5), Vector3(carriageway_width, 0.008, BORDER_WIDTH))
	var fill_mesh := fill_tool.commit()
	if fill_mesh.get_surface_count() > 0:
		var fill_material := StandardMaterial3D.new()
		fill_material.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
		fill_material.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
		fill_material.depth_draw_mode = BaseMaterial3D.DEPTH_DRAW_DISABLED
		fill_material.cull_mode = BaseMaterial3D.CULL_DISABLED
		fill_material.albedo_color = Color(0.08, 0.62, 1.0, 0.24) if valid else Color(1.0, 0.18, 0.12, 0.24)
		var fill_instance := MeshInstance3D.new()
		fill_instance.name = "RoadUpgradeSelectionFill"
		fill_instance.mesh = fill_mesh
		fill_instance.material_override = fill_material
		fill_instance.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		_road_preview_root.add_child(fill_instance)
	var border_mesh := border_tool.commit()
	if border_mesh.get_surface_count() > 0:
		var border_material := StandardMaterial3D.new()
		border_material.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
		border_material.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
		border_material.depth_draw_mode = BaseMaterial3D.DEPTH_DRAW_DISABLED
		border_material.cull_mode = BaseMaterial3D.CULL_DISABLED
		border_material.albedo_color = Color(1.0, 0.76, 0.16, 0.98) if valid else Color(1.0, 0.18, 0.12, 0.98)
		var border_instance := MeshInstance3D.new()
		border_instance.name = "RoadUpgradeSelectionBorder"
		border_instance.mesh = border_mesh
		border_instance.material_override = border_material
		border_instance.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		_road_preview_root.add_child(border_instance)


func show_road_upgrade_selection(cells: Array[Vector2i], valid: bool = true) -> void:
	clear_road_preview()
	for cell in cells:
		if roads.has(cell) and not _road_preview_cells.has(cell):
			_road_preview_cells.append(cell)
	if _road_preview_cells.is_empty() or DisplayServer.get_name() == "headless":
		return
	if not is_instance_valid(_road_preview_root):
		return
	_add_road_upgrade_highlight(_road_preview_cells, valid)
	_road_preview_root.visible = not _road_preview_root.get_children().is_empty()


func get_road_level(grid_pos: Vector2i) -> int:
	return clampi(int(road_levels.get(grid_pos, 1)), 1, 4)

func get_road_level_name(level: int) -> String:
	# Capacity upgrades do not change the physical cross-section. Until a
	# clearance-checked road-class conversion exists, never label them as
	# additional traffic lanes or a wider avenue.
	match clampi(level, 1, 4):
		1: return "Local street"
		2: return "Local street · capacity I"
		3: return "Local street · capacity II"
		_: return "Local street · capacity III"

func get_road_upgrade_cost(grid_pos: Vector2i) -> int:
	if not roads.has(grid_pos):
		return 0
	var level := get_road_level(grid_pos)
	return ROAD_UPGRADE_COSTS_PER_TILE[level - 1] if level <= ROAD_UPGRADE_COSTS_PER_TILE.size() else 0

func get_road_upgrade_error(grid_pos: Vector2i) -> String:
	if not roads.has(grid_pos):
		return "Tap an existing road tile to upgrade it."
	if grid_pos == GATEWAY_ROAD_CELL:
		return "The permanent highway Gateway cannot be upgraded."
	if not is_road_connected_to_gateway(grid_pos):
		return "Road must be connected to the highway Gateway before upgrading."
	var level := get_road_level(grid_pos)
	if level >= 4:
		return "This road is already at maximum capacity level."
	var required_level := ROAD_UPGRADE_REQUIRED_LEVELS[level - 1]
	var game_manager := _get_optional_autoload("GameManager")
	if game_manager == null or int(game_manager.get("level")) < required_level:
		return "Unlocks at City Level %d." % required_level
	var cost := get_road_upgrade_cost(grid_pos)
	var economy_manager := _get_optional_autoload("EconomyManager")
	if economy_manager == null or not bool(economy_manager.call("can_afford", cost)):
		return "Not enough Simoleons. Upgrade costs %d per tile." % cost
	return ""

func get_road_run_upgrade_quote(run: Array[Vector2i]) -> Dictionary:
	if run.is_empty():
		return {"success": false, "error": "Select a straight, connected road section first."}
	var game_manager := _get_optional_autoload("GameManager")
	var economy_manager := _get_optional_autoload("EconomyManager")
	if game_manager == null or economy_manager == null:
		return {"success": false, "error": "Road upgrade services are unavailable."}
	var unique_cells: Array[Vector2i] = []
	var seen: Dictionary = {}
	var total_cost := 0
	var min_level := 4
	var max_level := 1
	var min_target_level := 4
	var max_target_level := 1
	var city_level := int(game_manager.get("level"))
	for cell in run:
		if seen.has(cell):
			continue
		seen[cell] = true
		if not roads.has(cell):
			return {"success": false, "error": "The selected road section changed. Select it again."}
		if cell == GATEWAY_ROAD_CELL or is_system_seeded_gateway_entrance_cell(cell):
			return {"success": false, "error": "The permanent highway Gateway cannot be upgraded."}
		if not is_road_connected_to_gateway(cell):
			return {"success": false, "error": "Every selected road tile must be connected to the highway Gateway."}
		var level := get_road_level(cell)
		if level >= 4:
			return {"success": false, "error": "The selected section contains a road already at maximum capacity level."}
		var required_level := ROAD_UPGRADE_REQUIRED_LEVELS[level - 1]
		if city_level < required_level:
			return {"success": false, "error": "This section includes a Level %d upgrade. Unlocks at City Level %d." % [level + 1, required_level]}
		total_cost += ROAD_UPGRADE_COSTS_PER_TILE[level - 1]
		min_level = mini(min_level, level)
		max_level = maxi(max_level, level)
		min_target_level = mini(min_target_level, level + 1)
		max_target_level = maxi(max_target_level, level + 1)
		unique_cells.append(cell)
	if unique_cells.is_empty():
		return {"success": false, "error": "No editable road tiles were selected."}
	var simoleons_balance := int(economy_manager.get("simoleons"))
	var simcash_balance := int(economy_manager.get("sim_cash"))
	var simcash_rate := maxi(1, int(CityRules.MSHIN_SIMCASH_TO_SIMOLEONS_RATE))
	var currency := ""
	var amount := 0
	if simoleons_balance >= total_cost:
		currency = "simoleons"
		amount = total_cost
	elif simcash_balance >= ceili(float(total_cost) / float(simcash_rate)):
		currency = "sim_cash"
		amount = ceili(float(total_cost) / float(simcash_rate))
	else:
		return {
			"success": false,
			"error": "Insufficient balance. This section costs %s Simoleons or %d SimCash." % [String.num_int64(total_cost), ceili(float(total_cost) / float(simcash_rate))]
		}
	return {
		"success": true,
		"cells": unique_cells,
		"tile_count": unique_cells.size(),
		"total_simoleons": total_cost,
		"currency": currency,
		"amount": amount,
		"simcash_rate": simcash_rate,
		"from_level_min": min_level,
		"from_level_max": max_level,
		"to_level_min": min_target_level,
		"to_level_max": max_target_level
	}


func get_road_level_benefits(level: int) -> String:
	match clampi(level, 1, 4):
		1:
			return "Standard two-way local street, basic centre marking and base traffic capacity."
		2:
			return "2× traffic capacity and a double yellow centreline for clearer opposing-flow separation."
		3:
			return "3× traffic capacity and reflective roadside edge markers for better visibility."
		_:
			return "4× traffic capacity and continuous high-visibility white edge lines."


func upgrade_road_run(run: Array[Vector2i], selected_currency: String) -> Dictionary:
	var quote := get_road_run_upgrade_quote(run)
	if not bool(quote.get("success", false)):
		return quote
	if str(quote.get("currency", "")) != selected_currency:
		return {"success": false, "error": "Your balance changed. Review the updated price and confirm again."}
	var economy_manager := _get_optional_autoload("EconomyManager")
	if economy_manager == null:
		return {"success": false, "error": "Economy service is unavailable."}
	var amount := int(quote.get("amount", 0))
	var paid := false
	if selected_currency == "simoleons":
		paid = bool(economy_manager.call("spend_simoleons", amount, {
			"source": "road_run_upgrade",
			"tile_count": int(quote.get("tile_count", 0)),
			"from_level_min": int(quote.get("from_level_min", 1)),
			"to_level_max": int(quote.get("to_level_max", 2))
		}))
	elif selected_currency == "sim_cash":
		paid = bool(economy_manager.call("spend_sim_cash", amount))
	if not paid:
		return {"success": false, "error": "Payment could not be completed. No road tiles were changed."}

	var affected: Dictionary = {}
	var upgraded_cells: Array[Vector2i] = quote.get("cells", [])
	for cell in upgraded_cells:
		var new_level := get_road_level(cell) + 1
		road_levels[cell] = new_level
		affected[cell] = true
		for direction in CARDINAL_DIRECTIONS:
			var neighbour: Vector2i = cell + direction
			if roads.has(neighbour):
				affected[neighbour] = true
		road_upgraded.emit(cell, new_level)
	var affected_cells: Array[Vector2i] = []
	for affected_variant in affected.keys():
		var affected_cell: Vector2i = affected_variant
		_refresh_road_mesh(affected_cell)
		affected_cells.append(affected_cell)
	_refresh_road_render_chunks_for_cells(affected_cells)
	_queue_service_recalculation()
	return {
		"success": true,
		"tile_count": upgraded_cells.size(),
		"currency": selected_currency,
		"amount": amount,
		"to_level_min": int(quote.get("to_level_min", 2)),
		"to_level_max": int(quote.get("to_level_max", 2))
	}


func upgrade_road(grid_pos: Vector2i) -> bool:
	if get_road_upgrade_error(grid_pos) != "":
		return false
	var cost := get_road_upgrade_cost(grid_pos)
	var economy_manager := _get_optional_autoload("EconomyManager")
	if economy_manager == null or not bool(economy_manager.call("spend_simoleons", cost)):
		return false
	var new_level := get_road_level(grid_pos) + 1
	road_levels[grid_pos] = new_level
	_refresh_road_neighborhood(grid_pos)
	road_upgraded.emit(grid_pos, new_level)
	_queue_service_recalculation()
	return true

func restore_road_level(grid_pos: Vector2i, level: int) -> void:
	if not roads.has(grid_pos):
		return
	var restored_level := 1 if grid_pos == GATEWAY_ROAD_CELL else clampi(level, 1, 4)
	if restored_level <= 1:
		road_levels.erase(grid_pos)
	else:
		road_levels[grid_pos] = restored_level
	_refresh_road_neighborhood(grid_pos)

# Default behavior remains the legacy full connector for test fixtures and
# explicit compatibility callers. Only the fresh-city bootstrap opts into
# the short player-extended entrance.
func seed_starter_access(short_for_onboarding: bool = false) -> void:
	road_levels.clear()
	road_network_reset.emit()
	# Keep exactly one physical starter tile (two logical routing cells) inside the city.
	# The permanent highway crossing reaches this single Gateway tile; the player
	# builds every additional in-city road segment during first-run onboarding.
	_starter_access_last_x = STARTER_ACCESS_LAST_X if short_for_onboarding else 1
	for x in range(-23, _starter_access_last_x + 1):
		for z in [-1, 0]:
			roads[Vector2i(x, z)] = null
	for cell in roads.keys():
		_refresh_road_mesh(cell)
	_refresh_all_road_render_chunks()
	invalidate_road_connectivity_cache()
	_queue_service_recalculation()

func _get_starter_access_last_x() -> int:
	return _starter_access_last_x


## Configure the immutable classification boundary before restoring saved road tiles.
## Legacy starter corridors are identified by their paired rows; later road edits
## cannot shrink or expand this boundary and accidentally turn a shadow lane into traffic.
func configure_starter_access_from_saved_roads(saved_roads: Array) -> void:
	var saved_cells: Dictionary = {}
	for entry in saved_roads:
		if entry is Array and entry.size() >= 2:
			saved_cells[Vector2i(int(entry[0]), int(entry[1]))] = true
	var detected_last_x := STARTER_ACCESS_LAST_X
	for x in range(-23, 2):
		if saved_cells.has(Vector2i(x, -1)) and saved_cells.has(Vector2i(x, 0)):
			detected_last_x = x
		else:
			break
	_starter_access_last_x = detected_last_x


func is_starter_access_cell(grid_pos: Vector2i) -> bool:
	# Includes the complete legacy starter corridor for save/topology
	# compatibility. This classification does not make legacy tiles immutable.
	return grid_pos.x >= -23 and grid_pos.x <= _get_starter_access_last_x() and grid_pos.y in [-1, 0]


func is_system_seeded_gateway_entrance_cell(grid_pos: Vector2i) -> bool:
	# Only the two physical entrance tiles created by the fresh-city bootstrap
	# are protected from demolition. Legacy continuation tiles remain editable.
	return grid_pos.x >= -23 and grid_pos.x <= STARTER_ACCESS_LAST_X and grid_pos.y in [-1, 0]

func has_player_built_roads() -> bool:
	for cell_variant in roads.keys():
		var cell: Vector2i = cell_variant
		if not is_starter_access_cell(cell):
			return true
	return false

func invalidate_road_connectivity_cache() -> void:
	_road_connectivity_dirty = true
	_road_surface_occupancy_dirty = true

func get_gateway_connected_roads() -> Dictionary:
	if not _road_connectivity_dirty:
		return _gateway_connected_roads
	_gateway_connected_roads.clear()
	_road_connectivity_dirty = false
	if not roads.has(GATEWAY_ROAD_CELL):
		return _gateway_connected_roads
	var pending: Array[Vector2i] = [GATEWAY_ROAD_CELL]
	var cursor := 0
	while cursor < pending.size():
		var current := pending[cursor]
		cursor += 1
		if _gateway_connected_roads.has(current) or not roads.has(current):
			continue
		_gateway_connected_roads[current] = true
		for direction in CARDINAL_DIRECTIONS:
			var neighbour: Vector2i = current + direction
			if roads.has(neighbour) and not _gateway_connected_roads.has(neighbour):
				pending.append(neighbour)
	return _gateway_connected_roads

func is_road_connected_to_gateway(grid_pos: Vector2i) -> bool:
	return get_gateway_connected_roads().has(grid_pos)


func is_cell_covered_by_road_surface(grid_pos: Vector2i) -> bool:
	if _road_surface_occupancy_dirty:
		_rebuild_road_surface_occupancy()
	return _road_surface_occupancy.has(grid_pos)


## Uses the actual rendered road-surface bounds, not coarse grid-cell occupancy.
## A building may touch the outside edge of a sidewalk, but may not overlap it.
func does_footprint_overlap_road_surface(anchor: Vector2i, size: Vector2i) -> bool:
	if _road_surface_occupancy_dirty:
		_rebuild_road_surface_occupancy()
	var footprint := PlacementGeometry.footprint_world_rect(anchor, size)
	for surface_rect in _road_surface_rects:
		if PlacementGeometry.rects_overlap_area(footprint, surface_rect):
			return true
	return false


## Continuous world-space collision query for sub-grid building placement.
## Exact boundary contact is legal; positive-area penetration is not.
func does_world_rect_overlap_road_surface(footprint: Rect2) -> bool:
	if _road_surface_occupancy_dirty:
		_rebuild_road_surface_occupancy()
	for surface_rect in _road_surface_rects:
		if PlacementGeometry.rects_overlap_physical_area(footprint, surface_rect):
			return true
	return false


## Exact world-space road/sidewalk envelopes for placement alignment.
## Rebuild lazily and return a copy so callers cannot mutate the collision cache.
func get_road_surface_rects_for_placement() -> Array[Rect2]:
	if _road_surface_occupancy_dirty:
		_rebuild_road_surface_occupancy()
	return _road_surface_rects.duplicate()


## Walkable paving only; asphalt remains reserved but is not a pedestrian path.
func is_cell_covered_by_pedestrian_surface(grid_pos: Vector2i) -> bool:
	if _road_surface_occupancy_dirty:
		_rebuild_road_surface_occupancy()
	return _pedestrian_surface_occupancy.has(grid_pos)


func is_cell_covered_by_junction_pedestrian_surface(grid_pos: Vector2i) -> bool:
	if _road_surface_occupancy_dirty:
		_rebuild_road_surface_occupancy()
	return _junction_pedestrian_occupancy.has(grid_pos)


func _rebuild_road_surface_occupancy() -> void:
	_road_surface_occupancy.clear()
	_road_surface_rects.clear()
	_pedestrian_surface_occupancy.clear()
	_junction_pedestrian_occupancy.clear()
	_road_surface_occupancy_dirty = false
	const HALF_SEGMENT := ROAD_SURFACE_ARM_LENGTH * 0.5
	const EDGE_EPSILON := 0.001
	for road_cell_variant in roads.keys():
		var road_cell: Vector2i = road_cell_variant
		# This second row is only a graph/traffic lane; it has no rendered asphalt.
		if _is_starter_access_shadow_cell(road_cell):
			continue
		var arms := _get_tile_arms(road_cell)
		if arms.is_empty():
			continue
		var level := get_road_level(road_cell)
		var cross_section := _get_road_cross_section(level, road_cell == GATEWAY_ROAD_CELL)
		var half_width := float(cross_section["asphalt_half_width"])
		var vehicle_half_width := float(cross_section["vehicle_half_width"])
		var sidewalk_width := float(cross_section["sidewalk_width"])
		var outer_extent := float(cross_section["outer_extent"])
		var tile_center := Vector3(
			float(road_cell.x) * GRID_SIZE + GRID_HALF,
			0.0,
			float(road_cell.y) * GRID_SIZE + GRID_HALF
		)
		for direction in arms:
			var left_direction := Vector2i(-direction.y, direction.x)
			var right_direction := -left_direction
			var left_connected: bool = arms.has(left_direction)
			var right_connected: bool = arms.has(right_direction)
			var left_extent: float = maxf(GRID_HALF, half_width) if left_connected else outer_extent
			var right_extent: float = maxf(GRID_HALF, half_width) if right_connected else outer_extent
			var side_offset := (right_extent - left_extent) * 0.5
			var arm_center := tile_center + _direction_to_world(direction) * 0.5 + _direction_to_world(right_direction) * side_offset
			var half_x := HALF_SEGMENT if direction.x != 0 else (left_extent + right_extent) * 0.5
			var half_z := (left_extent + right_extent) * 0.5 if direction.x != 0 else HALF_SEGMENT
			var min_x := arm_center.x - half_x
			var max_x := arm_center.x + half_x
			var min_z := arm_center.z - half_z
			var max_z := arm_center.z + half_z
			var first_x := floori((min_x + EDGE_EPSILON) / GRID_SIZE)
			var last_x := floori((max_x - EDGE_EPSILON) / GRID_SIZE)
			var first_z := floori((min_z + EDGE_EPSILON) / GRID_SIZE)
			var last_z := floori((max_z - EDGE_EPSILON) / GRID_SIZE)
			_mark_road_surface_rect(min_x, max_x, min_z, max_z, EDGE_EPSILON)
			# Pedestrian access follows only rendered curb/sidewalk strips.
			if sidewalk_width > 0.0:
				var pedestrian_half_length := PEDESTRIAN_SURFACE_ARM_LENGTH * 0.5
				var pedestrian_half_width := sidewalk_width * 0.5
				if not left_connected:
					var left_center := tile_center + _direction_to_world(direction) * 0.5 + _direction_to_world(left_direction) * (vehicle_half_width + CURB_WIDTH + pedestrian_half_width)
					var left_half_x := pedestrian_half_length if direction.x != 0 else pedestrian_half_width
					var left_half_z := pedestrian_half_width if direction.x != 0 else pedestrian_half_length
					_mark_surface_rect(_pedestrian_surface_occupancy, left_center.x - left_half_x, left_center.x + left_half_x, left_center.z - left_half_z, left_center.z + left_half_z, EDGE_EPSILON)
				if not right_connected:
					var right_center := tile_center + _direction_to_world(direction) * 0.5 + _direction_to_world(right_direction) * (vehicle_half_width + CURB_WIDTH + pedestrian_half_width)
					var right_half_x := pedestrian_half_length if direction.x != 0 else pedestrian_half_width
					var right_half_z := pedestrian_half_width if direction.x != 0 else pedestrian_half_length
					_mark_surface_rect(_pedestrian_surface_occupancy, right_center.x - right_half_x, right_center.x + right_half_x, right_center.z - right_half_z, right_center.z + right_half_z, EDGE_EPSILON)
		# Junction corner paving is a real part of the pedestrian surface;
		# reserve those small corner pads just like the straight sidewalks.
		var road_tile_kind := _get_render_road_tile_kind(road_cell)
		if sidewalk_width > 0.0 and road_tile_kind in [TILE_CORNER, TILE_T, TILE_CROSS]:
			var corner_offset := outer_extent - sidewalk_width * 0.5
			for x_side: float in [-1.0, 1.0]:
				for z_side: float in [-1.0, 1.0]:
					var horizontal_arm := DIR_RIGHT if x_side > 0.0 else DIR_LEFT
					var vertical_arm := DIR_DOWN if z_side > 0.0 else DIR_UP
					if not arms.has(horizontal_arm) or not arms.has(vertical_arm):
						continue
					var center_x: float = tile_center.x + x_side * corner_offset
					var center_z: float = tile_center.z + z_side * corner_offset
					var pad_half := sidewalk_width * 0.5
					_mark_road_surface_rect(center_x - pad_half, center_x + pad_half, center_z - pad_half, center_z + pad_half, EDGE_EPSILON)
					_mark_surface_rect(_pedestrian_surface_occupancy, center_x - pad_half, center_x + pad_half, center_z - pad_half, center_z + pad_half, EDGE_EPSILON)
					_mark_surface_rect(_junction_pedestrian_occupancy, center_x - pad_half, center_x + pad_half, center_z - pad_half, center_z + pad_half, EDGE_EPSILON)
					if road_tile_kind == TILE_CORNER:
						_mark_road_surface_rect(tile_center.x - x_side * corner_offset - pad_half, tile_center.x - x_side * corner_offset + pad_half, tile_center.z - z_side * corner_offset - pad_half, tile_center.z - z_side * corner_offset + pad_half, EDGE_EPSILON)
						_mark_surface_rect(_pedestrian_surface_occupancy, tile_center.x - x_side * corner_offset - pad_half, tile_center.x - x_side * corner_offset + pad_half, tile_center.z - z_side * corner_offset - pad_half, tile_center.z - z_side * corner_offset + pad_half, EDGE_EPSILON)
						_mark_surface_rect(_junction_pedestrian_occupancy, tile_center.x - x_side * corner_offset - pad_half, tile_center.x - x_side * corner_offset + pad_half, tile_center.z - z_side * corner_offset - pad_half, tile_center.z - z_side * corner_offset + pad_half, EDGE_EPSILON)


func _mark_road_surface_rect(min_x: float, max_x: float, min_z: float, max_z: float, edge_epsilon: float) -> void:
	_road_surface_rects.append(Rect2(Vector2(min_x, min_z), Vector2(max_x - min_x, max_z - min_z)))
	_mark_surface_rect(_road_surface_occupancy, min_x, max_x, min_z, max_z, edge_epsilon)


func _mark_surface_rect(occupancy: Dictionary, min_x: float, max_x: float, min_z: float, max_z: float, edge_epsilon: float) -> void:
	var first_x := floori((min_x + edge_epsilon) / GRID_SIZE)
	var last_x := floori((max_x - edge_epsilon) / GRID_SIZE)
	var first_z := floori((min_z + edge_epsilon) / GRID_SIZE)
	var last_z := floori((max_z - edge_epsilon) / GRID_SIZE)
	for cell_x in range(first_x, last_x + 1):
		for cell_z in range(first_z, last_z + 1):
			occupancy[Vector2i(cell_x, cell_z)] = true


func clear_roads() -> void:
	is_road_mode = false
	is_road_upgrade_mode = false
	clear_road_preview()
	for road_mesh in _owned_road_meshes.duplicate():
		if is_instance_valid(road_mesh):
			_release_road_mesh(road_mesh)
	for chunk in _road_render_chunks.values():
		if is_instance_valid(chunk):
			chunk.queue_free()
	_road_render_chunks.clear()
	roads.clear()
	road_levels.clear()
	road_refresh_counts.clear()
	invalidate_road_connectivity_cache()
	road_network_reset.emit()

func has_road(grid_pos: Vector2i) -> bool:
	return roads.has(grid_pos)

func get_road_connections(grid_pos: Vector2i) -> Array[Vector2i]:
	var connections: Array[Vector2i] = []
	for direction in CARDINAL_DIRECTIONS:
		if roads.has(grid_pos + direction):
			connections.append(direction)
	# The permanent highway is external to the editable road dictionary.
	# Expose its west-side connection only for Gateway tile geometry/topology;
	# do not add a fake road cell or alter the player's road graph.
	if grid_pos == GATEWAY_ROAD_CELL and not connections.has(DIR_LEFT):
		connections.append(DIR_LEFT)
	return connections

func _is_starter_access_shadow_cell(grid_pos: Vector2i) -> bool:
	return grid_pos.y == 0 and grid_pos.x >= -23 and grid_pos.x <= _get_starter_access_last_x()

func is_starter_access_shadow_cell(grid_pos: Vector2i) -> bool:
	# Public topology query for building access: this logical lane is the near-side
	# Gateway access boundary, not a traversable sidewalk cell when its road tile is absent.
	return _is_starter_access_shadow_cell(grid_pos)


func is_player_city_road_cell(grid_pos: Vector2i) -> bool:
	# The seeded Gateway connector is an entrance, not a substitute for a
	# player-built in-city street. Only extensions beyond its reserved lanes
	# satisfy the residential/commercial frontage requirement.
	return roads.has(grid_pos) and not _is_starter_access_primary_cell(grid_pos) and not _is_starter_access_shadow_cell(grid_pos)

func _is_starter_access_primary_cell(grid_pos: Vector2i) -> bool:
	return grid_pos.y == -1 and grid_pos.x >= -23 and grid_pos.x <= _get_starter_access_last_x()

func _get_render_road_connections(grid_pos: Vector2i) -> Array[Vector2i]:
	var connections := get_road_connections(grid_pos)
	# The two logical rows are opposite lanes of one physical carriageway.
	# Do not render their shared graph edge as a perpendicular road spur.
	if _is_starter_access_primary_cell(grid_pos):
		connections.erase(DIR_DOWN)
	elif _is_starter_access_shadow_cell(grid_pos):
		connections.erase(DIR_UP)
	return connections

func _classify_road_connections(connections: Array[Vector2i]) -> String:
	match connections.size():
		0, 1:
			return TILE_END
		2:
			if connections[0] + connections[1] == Vector2i.ZERO:
				return TILE_STRAIGHT
			return TILE_CORNER
		3:
			return TILE_T
		_:
			return TILE_CROSS

func get_road_tile_kind(grid_pos: Vector2i) -> String:
	return _classify_road_connections(get_road_connections(grid_pos))

func _get_render_road_tile_kind(grid_pos: Vector2i) -> String:
	return _classify_road_connections(_get_render_road_connections(grid_pos))

func _get_tile_arms(grid_pos: Vector2i) -> Array[Vector2i]:
	var connections := _get_render_road_connections(grid_pos)
	if connections.is_empty():
		return [DIR_UP, DIR_DOWN]
	if connections.size() == 1:
		var direction: Vector2i = connections[0]
		return [direction, -direction]
	return connections

func _has_adjacent_road(grid_pos: Vector2i) -> bool:
	if roads.is_empty():
		return true
	var connected_roads := get_gateway_connected_roads()
	for direction in CARDINAL_DIRECTIONS:
		if connected_roads.has(grid_pos + direction):
			return true
	return false

func get_road_placement_error(grid_pos: Vector2i) -> String:
	if roads.has(grid_pos):
		return "A road already exists on this tile."
	var build_manager := _get_optional_autoload("BuildManager")
	if build_manager == null or not bool(build_manager.call("is_inside_world", grid_pos)):
		return "This tile is outside the buildable city area."
	var land_manager := _get_optional_autoload("LandExpansionManager")
	if land_manager == null or not bool(land_manager.call("is_cell_unlocked", grid_pos)):
		return "This plot is locked. Expand city land before building roads."
	if not bool(land_manager.call("is_cell_road_buildable", grid_pos)):
		return "This tile is reserved for the permanent highway asphalt corridor."
	if not _has_adjacent_road(grid_pos):
		return "Road must connect to the active highway network."
	if build_manager == null or not bool(build_manager.call("is_cell_free", grid_pos, Vector2i.ONE, true)):
		return "This tile is occupied by a building."
	return ""

func get_road_path_placement_error(path: Array[Vector2i]) -> String:
	if path.is_empty():
		return "Draw a road route first."
	return get_road_path_extension_error({}, path)

# Validate only a new segment against the already accepted route. The prefix
# is a Vector2i-keyed set supplied by CityInput, avoiding a full route scan on
# every mobile touch-drag event.
func get_road_path_extension_error(existing_cells: Dictionary, extension: Array[Vector2i]) -> String:
	var simulated: Dictionary = existing_cells.duplicate()
	var connected := get_gateway_connected_roads()
	for cell in extension:
		if simulated.has(cell):
			continue
		if roads.has(cell):
			return "The route overlaps an existing road."
		var build_manager := _get_optional_autoload("BuildManager")
		if build_manager == null or not bool(build_manager.call("is_inside_world", cell)):
			return "The route leaves the buildable city area."
		var land_manager := _get_optional_autoload("LandExpansionManager")
		if land_manager == null or not bool(land_manager.call("is_cell_unlocked", cell)):
			return "The route crosses locked land."
		if not bool(land_manager.call("is_cell_road_buildable", cell)):
			return "The route crosses the reserved highway corridor."
		if build_manager == null or not bool(build_manager.call("is_cell_free", cell, Vector2i.ONE, true)):
			return "The route crosses an occupied building plot."
		var touches_network := false
		for direction in CARDINAL_DIRECTIONS:
			var neighbour: Vector2i = cell + direction
			if connected.has(neighbour) or simulated.has(neighbour):
				touches_network = true
				break
		if not touches_network:
			return "The route must start at the connected highway road network."
		simulated[cell] = true
	return ""

func place_road_path(path: Array[Vector2i]) -> bool:
	var error := get_road_path_placement_error(path)
	if not error.is_empty():
		return false
	var unique_cells: Array[Vector2i] = []
	var seen: Dictionary = {}
	for cell in path:
		if not seen.has(cell):
			seen[cell] = true
			unique_cells.append(cell)
	# Register the complete path before rebuilding any geometry so every new
	# tile sees its final straight/corner/T-junction neighbors.
	for cell in unique_cells:
		roads[cell] = null
	invalidate_road_connectivity_cache()

	# Refresh each affected tile once, then rebuild each touched 8x8 render
	# chunk once. Calling _refresh_road_neighborhood per tile rebuilt the same
	# chunk repeatedly for every cell in a long drag.
	var affected: Dictionary = {}
	for cell in unique_cells:
		affected[cell] = true
		for direction in CARDINAL_DIRECTIONS:
			var neighbour: Vector2i = cell + direction
			if roads.has(neighbour):
				affected[neighbour] = true
	var affected_cells: Array[Vector2i] = []
	for cell in affected.keys():
		_refresh_road_mesh(cell)
		affected_cells.append(cell)
	_refresh_road_render_chunks_for_cells(affected_cells)

	for cell in unique_cells:
		road_placed.emit(cell)
	_queue_service_recalculation()
	return true

func place_road(grid_pos: Vector2i) -> bool:
	if get_road_placement_error(grid_pos) != "":
		return false
	roads[grid_pos] = null
	invalidate_road_connectivity_cache()
	_refresh_road_neighborhood(grid_pos)
	road_placed.emit(grid_pos)
	_queue_service_recalculation()
	return true

func restore_road(grid_pos: Vector2i, level: int = 1) -> bool:
	# Save restoration bypasses new-placement restrictions (e.g. reserved asphalt),
	# but still requires the saved tile to belong to the restored city land.
	var build_manager := _get_optional_autoload("BuildManager")
	var land_manager := _get_optional_autoload("LandExpansionManager")
	if build_manager == null or land_manager == null or not bool(build_manager.call("is_inside_world", grid_pos)) or not bool(land_manager.call("is_cell_unlocked", grid_pos)):
		return false
	if roads.has(grid_pos):
		return true
	roads[grid_pos] = null
	var restored_level := 1 if grid_pos == GATEWAY_ROAD_CELL else clampi(level, 1, 4)
	if restored_level <= 1:
		road_levels.erase(grid_pos)
	else:
		road_levels[grid_pos] = restored_level
	invalidate_road_connectivity_cache()
	# Apply the saved level before building the tile mesh. This avoids creating
	# an L1 mesh and rebuilding it immediately after restore_road_level().
	_refresh_road_neighborhood(grid_pos)
	road_placed.emit(grid_pos)
	_queue_service_recalculation()
	return true

func place_road_at_world(world_pos: Vector3) -> bool:
	var build_manager := _get_optional_autoload("BuildManager")
	if build_manager == null:
		return false
	return place_road(build_manager.call("world_to_grid", world_pos))

func remove_road(grid_pos: Vector2i) -> bool:
	# System-seeded Gateway entrance tiles are permanent infrastructure.
	# Players may only remove roads they have built beyond this reserved
	# connector, including on legacy saves with the longer starter corridor.
	if is_system_seeded_gateway_entrance_cell(grid_pos) or not roads.has(grid_pos):
		return false
	var level := get_road_level(grid_pos)
	if level > 1:
		var last_upgrade_cost := ROAD_UPGRADE_COSTS_PER_TILE[level - 2]
		var economy_manager := _get_optional_autoload("EconomyManager")
		if economy_manager != null:
			economy_manager.call("add_simoleons", int(floor(float(last_upgrade_cost) * 0.5)))
	var road_mesh = roads[grid_pos]
	roads.erase(grid_pos)
	road_levels.erase(grid_pos)
	invalidate_road_connectivity_cache()
	if road_mesh is Node3D and is_instance_valid(road_mesh):
		_release_road_mesh(road_mesh)
	_refresh_road_neighborhood(grid_pos)
	road_removed.emit(grid_pos)
	_queue_service_recalculation()
	return true

func get_straight_road_run(grid_pos: Vector2i) -> Array[Vector2i]:
	# Resolve one complete player-editable straight street section. System-seeded
	# Gateway access is a hard boundary: it must neither be upgraded nor removed.
	# Stop before a bend or branch so the perpendicular street remains intact.
	var result: Array[Vector2i] = []
	if not roads.has(grid_pos) or grid_pos == GATEWAY_ROAD_CELL or is_system_seeded_gateway_entrance_cell(grid_pos):
		return result
	var has_horizontal := roads.has(grid_pos + DIR_LEFT) or roads.has(grid_pos + DIR_RIGHT)
	var has_vertical := roads.has(grid_pos + DIR_UP) or roads.has(grid_pos + DIR_DOWN)
	# A corner or intersection is shared by multiple streets. Do not remove
	# that junction tile when the user has not selected an unambiguous straight run.
	if has_horizontal and has_vertical:
		return result
	var horizontal := has_horizontal
	var axis_a := DIR_LEFT if horizontal else DIR_UP
	var axis_b := DIR_RIGHT if horizontal else DIR_DOWN
	var seen: Dictionary = {grid_pos: true}
	result.append(grid_pos)
	for direction in [axis_a, axis_b]:
		var cursor := grid_pos
		while true:
			var next_cell: Vector2i = cursor + direction
			if not roads.has(next_cell) or next_cell == GATEWAY_ROAD_CELL or is_system_seeded_gateway_entrance_cell(next_cell) or seen.has(next_cell):
				break
			var perpendicular := Vector2i(-direction.y, direction.x)
			if roads.has(next_cell + perpendicular) or roads.has(next_cell - perpendicular):
				break
			seen[next_cell] = true
			result.append(next_cell)
			cursor = next_cell
	return result

func remove_straight_road_run(grid_pos: Vector2i) -> Array[Vector2i]:
	var run := get_straight_road_run(grid_pos)
	if run.is_empty():
		return []
	var removed: Array[Vector2i] = []
	for cell in run:
		if remove_road(cell):
			removed.append(cell)
	return removed

func _queue_service_recalculation() -> void:
	if _service_recalc_queued:
		return
	_service_recalc_queued = true
	call_deferred("_flush_service_recalculation")

func _flush_service_recalculation() -> void:
	_service_recalc_queued = false
	var traffic_manager := _get_optional_autoload("TrafficManager")
	if traffic_manager != null:
		traffic_manager.call("recalculate_from_roads")
	var service_manager := _get_optional_autoload("ServiceManager")
	if service_manager != null:
		service_manager.call("recalculate_from_buildings")

func _refresh_road_neighborhood(grid_pos: Vector2i) -> void:
	# Connectivity changes can alter the removed/placed tile and each of its
	# four neighbors (for example straight -> T, or corner -> end).
	var affected_cells: Array[Vector2i] = [grid_pos]
	_refresh_road_mesh(grid_pos)
	for direction in CARDINAL_DIRECTIONS:
		var neighbour: Vector2i = grid_pos + direction
		if roads.has(neighbour):
			affected_cells.append(neighbour)
			_refresh_road_mesh(neighbour)
	_refresh_road_render_chunks_for_cells(affected_cells)

func _refresh_road_mesh(grid_pos: Vector2i) -> void:
	if not roads.has(grid_pos):
		return
	var old_mesh = roads.get(grid_pos)
	var new_mesh := _create_road_mesh(grid_pos)
	var revision := int(road_refresh_counts.get(grid_pos, 0)) + 1
	road_refresh_counts[grid_pos] = revision
	new_mesh.set_meta("road_tile_kind", get_road_tile_kind(grid_pos))
	new_mesh.set_meta("road_level", get_road_level(grid_pos))
	new_mesh.set_meta("road_revision", revision)
	# Keep tile geometry detached. The visible renderer is rebuilt as a single
	# ArrayMesh per 8x8 spatial chunk, reducing per-tile draw submission.
	roads[grid_pos] = new_mesh
	if old_mesh is Node3D and is_instance_valid(old_mesh):
		_release_road_mesh(old_mesh)

func _road_chunk_key(grid_pos: Vector2i) -> Vector2i:
	return Vector2i(
		floori(float(grid_pos.x) / float(ROAD_RENDER_CHUNK_SIZE)),
		floori(float(grid_pos.y) / float(ROAD_RENDER_CHUNK_SIZE))
	)

func _refresh_all_road_render_chunks() -> void:
	var chunks: Dictionary = {}
	for cell in roads.keys():
		chunks[_road_chunk_key(cell)] = true
	for chunk_key in _road_render_chunks.keys():
		chunks[chunk_key] = true
	for chunk_key in chunks.keys():
		_rebuild_road_render_chunk(chunk_key)

func _refresh_road_render_chunks_for_cells(cells: Array[Vector2i]) -> void:
	var chunks: Dictionary = {}
	for cell in cells:
		chunks[_road_chunk_key(cell)] = true
	for chunk_key in chunks.keys():
		_rebuild_road_render_chunk(chunk_key)

func _rebuild_road_render_chunk(chunk_key: Vector2i) -> void:
	var old_chunk = _road_render_chunks.get(chunk_key)
	var chunk_cells: Array[Vector2i] = []
	# Visit only this chunk's fixed 8x8 footprint. Rebuilding one block must
	# never scan the entire city's road dictionary as the city grows.
	for x in range(chunk_key.x * ROAD_RENDER_CHUNK_SIZE, (chunk_key.x + 1) * ROAD_RENDER_CHUNK_SIZE):
		for z in range(chunk_key.y * ROAD_RENDER_CHUNK_SIZE, (chunk_key.y + 1) * ROAD_RENDER_CHUNK_SIZE):
			var cell := Vector2i(x, z)
			if roads.has(cell):
				chunk_cells.append(cell)
	if chunk_cells.is_empty():
		if is_instance_valid(old_chunk):
			old_chunk.queue_free()
		_road_render_chunks.erase(chunk_key)
		return

	if DisplayServer.get_name() == "headless":
		return

	var tools: Array[SurfaceTool] = []
	for _surface_index in range(5):
		var surface_tool := SurfaceTool.new()
		surface_tool.begin(Mesh.PRIMITIVE_TRIANGLES)
		tools.append(surface_tool)
	var chunk_origin := Vector3(
		float(chunk_key.x * ROAD_RENDER_CHUNK_SIZE) * GRID_SIZE,
		0.025,
		float(chunk_key.y * ROAD_RENDER_CHUNK_SIZE) * GRID_SIZE
	)
	for cell in chunk_cells:
		var tile_node = roads.get(cell) as MeshInstance3D
		if not is_instance_valid(tile_node) or tile_node.mesh == null:
			continue
		var tile_origin := Vector3(
			float(cell.x) * GRID_SIZE + GRID_HALF,
			0.0,
			float(cell.y) * GRID_SIZE + GRID_HALF
		)
		var local_transform := Transform3D(Basis.IDENTITY, tile_origin - chunk_origin)
		for surface_index in range(tile_node.mesh.get_surface_count()):
			var material: Material = tile_node.mesh.surface_get_material(surface_index)
			var tool_index := _road_material_surface_index(material)
			if tool_index >= 0:
				tools[tool_index].append_from(tile_node.mesh, surface_index, local_transform)

	var combined_mesh := ArrayMesh.new()
	var materials: Array[Material] = [
		_get_asphalt_material(),
		_get_yellow_marking_material(),
		_get_white_marking_material(),
		_get_curb_material(),
		_get_sidewalk_material()
	]
	for index in range(tools.size()):
		var arrays: Array = tools[index].commit_to_arrays()
		if arrays.size() <= Mesh.ARRAY_VERTEX:
			continue
		var vertex_data: Variant = arrays[Mesh.ARRAY_VERTEX]
		if not vertex_data is PackedVector3Array or vertex_data.size() < 3:
			continue
		var surface_index := combined_mesh.get_surface_count()
		combined_mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays)
		if combined_mesh.get_surface_count() > surface_index:
			combined_mesh.surface_set_material(surface_index, materials[index])

	if combined_mesh.get_surface_count() == 0:
		if is_instance_valid(old_chunk):
			old_chunk.queue_free()
		_road_render_chunks.erase(chunk_key)
		return

	var chunk_instance := MeshInstance3D.new()
	chunk_instance.name = "RoadChunk_%d_%d" % [chunk_key.x, chunk_key.y]
	chunk_instance.mesh = combined_mesh
	chunk_instance.position = chunk_origin
	chunk_instance.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	chunk_instance.set_meta("road_tile_count", chunk_cells.size())
	chunk_instance.set_meta("chunk_size", ROAD_RENDER_CHUNK_SIZE)
	add_child(chunk_instance)
	_road_render_chunks[chunk_key] = chunk_instance
	if is_instance_valid(old_chunk):
		old_chunk.queue_free()

func _commit_road_surface(array_mesh: ArrayMesh, surface_tool: SurfaceTool) -> ArrayMesh:
	surface_tool.commit(array_mesh)
	return array_mesh

func _road_material_surface_index(material: Material) -> int:
	if material == _get_asphalt_material():
		return 0
	if material == _get_yellow_marking_material():
		return 1
	if material == _get_white_marking_material():
		return 2
	if material == _get_curb_material():
		return 3
	if material == _get_sidewalk_material():
		return 4
	return -1

func _create_road_mesh(grid_pos: Vector2i) -> Node3D:
	# Headless gameplay tests still exercise the neighbor graph and placement
	# rules without creating renderer resources.
	if DisplayServer.get_name() == "headless":
		return _register_road_mesh(Node3D.new())

	# The shadow row remains in the logical road graph, but has no duplicate
	# asphalt mesh. Its vehicles use the single visible 7.4 m carriageway.
	if _is_starter_access_shadow_cell(grid_pos):
		var hidden_lane := MeshInstance3D.new()
		hidden_lane.mesh = ArrayMesh.new()
		hidden_lane.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		return _register_road_mesh(hidden_lane)

	var arms := _get_tile_arms(grid_pos)
	var tile_kind := _get_render_road_tile_kind(grid_pos)
	var road_level := get_road_level(grid_pos)
	# The permanent motorway Gateway is a two-lane, 7.4 m throat. Keep its
	# asphalt width consistent with GatewayConnector at the tile boundary.
	var is_gateway := grid_pos == GATEWAY_ROAD_CELL
	var cross_section := _get_road_cross_section(road_level, is_gateway)
	var road_half_width := float(cross_section["asphalt_half_width"])
	var vehicle_half_width := float(cross_section["vehicle_half_width"])
	var sidewalk_width := float(cross_section["sidewalk_width"])
	var asphalt_tool := SurfaceTool.new()
	var marking_tool := SurfaceTool.new()
	var white_marking_tool := SurfaceTool.new()
	var curb_tool := SurfaceTool.new()
	var sidewalk_tool := SurfaceTool.new()
	asphalt_tool.begin(Mesh.PRIMITIVE_TRIANGLES)
	marking_tool.begin(Mesh.PRIMITIVE_TRIANGLES)
	white_marking_tool.begin(Mesh.PRIMITIVE_TRIANGLES)
	curb_tool.begin(Mesh.PRIMITIVE_TRIANGLES)
	sidewalk_tool.begin(Mesh.PRIMITIVE_TRIANGLES)

	var asphalt_boxes := 0
	var marking_boxes := 0
	var white_marking_boxes := 0
	var curb_boxes := 0
	var sidewalk_boxes := 0

	# Build the road surface as connected half-cell arms. A connected
	# perpendicular neighbor expands that side to the tile edge; otherwise
	# the road edge, raised curb and sidewalk occupy the remaining strip.
	for direction in arms:
		var left_direction := Vector2i(-direction.y, direction.x)
		var right_direction := -left_direction
		var left_connected: bool = arms.has(left_direction)
		var right_connected: bool = arms.has(right_direction)
		var left_extent: float = maxf(GRID_HALF, road_half_width) if left_connected else road_half_width
		var right_extent: float = maxf(GRID_HALF, road_half_width) if right_connected else road_half_width
		var width: float = left_extent + right_extent
		var side_offset: float = (right_extent - left_extent) * 0.5
		var arm_center_along := _direction_to_world(direction) * 0.5
		var arm_center := arm_center_along + _direction_to_world(right_direction) * side_offset
		var along_x: bool = direction.x != 0
		var road_size := Vector3(ROAD_SURFACE_ARM_LENGTH, ROAD_SURFACE_HEIGHT, width) if along_x else Vector3(width, ROAD_SURFACE_HEIGHT, ROAD_SURFACE_ARM_LENGTH)
		# Keep the horizontal asphalt as a top-only surface. The overlapping
		# curb closes the visible boundary without adding hidden slab faces.
		_append_top_quad(asphalt_tool, grid_pos, arm_center + Vector3(0.0, ROAD_SURFACE_Y, 0.0), road_size)
		asphalt_boxes += 1

		for side_direction in [left_direction, right_direction]:
			if arms.has(side_direction):
				continue
			var side_extent: float = left_extent if side_direction == left_direction else right_extent
			# Sink the curb 2 cm under the asphalt edge to prevent a hairline seam.
			var curb_center := arm_center_along + _direction_to_world(side_direction) * (_pedestrian_edge_offset(vehicle_half_width) - CURB_WIDTH * 0.5)
			curb_center.y = 0.09
			var curb_size := Vector3(PEDESTRIAN_SURFACE_ARM_LENGTH, 0.14, CURB_WIDTH) if along_x else Vector3(CURB_WIDTH, 0.14, PEDESTRIAN_SURFACE_ARM_LENGTH)
			_append_box(curb_tool, grid_pos, curb_center, curb_size)
			curb_boxes += 1

			if sidewalk_width > 0.0:
				var sidewalk_center := arm_center_along + _direction_to_world(side_direction) * (_pedestrian_edge_offset(vehicle_half_width) + sidewalk_width * 0.5)
				sidewalk_center.y = 0.07
				var sidewalk_size := Vector3(PEDESTRIAN_SURFACE_ARM_LENGTH, 0.06, sidewalk_width) if along_x else Vector3(sidewalk_width, 0.06, PEDESTRIAN_SURFACE_ARM_LENGTH)
				_append_top_quad(sidewalk_tool, grid_pos, sidewalk_center, sidewalk_size)
				sidewalk_boxes += 1

	# A dead-end stub receives a transverse curb cap at the unconnected end.
	var connections := get_road_connections(grid_pos)
	if connections.size() <= 1:
		var travel_direction: Vector2i = connections[0] if connections.size() == 1 else DIR_UP
		var cap_direction := -travel_direction
		var cap_center := _direction_to_world(cap_direction) * 0.465
		cap_center.y = 0.09
		var cap_size := Vector3(road_half_width * 2.0, 0.14, CURB_WIDTH) if cap_direction.x != 0 else Vector3(CURB_WIDTH, 0.14, road_half_width * 2.0)
		_append_box(curb_tool, grid_pos, cap_center, cap_size)
		curb_boxes += 1

	_add_road_markings(marking_tool, white_marking_tool, sidewalk_tool, grid_pos, tile_kind, arms, road_level)
	marking_boxes = _count_marking_boxes(tile_kind, arms, grid_pos)
	white_marking_boxes = arms.size() * 5 if tile_kind in [TILE_CROSS, TILE_T] else arms.size() * _lane_divider_offsets(road_level).size() * 2
	if tile_kind in [TILE_CROSS, TILE_T]:
		sidewalk_boxes += 4

	var road_mesh := ArrayMesh.new()
	_add_surface(road_mesh, asphalt_tool, _get_asphalt_material(), asphalt_boxes)
	_add_surface(road_mesh, marking_tool, _get_yellow_marking_material(), marking_boxes)
	_add_surface(road_mesh, white_marking_tool, _get_white_marking_material(), white_marking_boxes)
	_add_surface(road_mesh, curb_tool, _get_curb_material(), curb_boxes)
	_add_surface(road_mesh, sidewalk_tool, _get_sidewalk_material(), sidewalk_boxes)

	var instance := MeshInstance3D.new()
	instance.name = "Road_%d_%d_L%d_%s" % [grid_pos.x, grid_pos.y, road_level, tile_kind]
	instance.mesh = road_mesh
	# Roads are near-horizontal receiver surfaces; building/prop shadows still fall onto them.
	# Disabling per-tile shadow casting avoids submitting every road tile to the shadow pass.
	instance.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	return _register_road_mesh(instance)

func _direction_to_world(direction: Vector2i) -> Vector3:
	return Vector3(float(direction.x), 0.0, float(direction.y))

func _append_top_quad(surface_tool: SurfaceTool, grid_pos: Vector2i, center: Vector3, size: Vector3) -> void:
	# Asphalt, sidewalk slabs and painted markings are viewed from above.
	# Emit only the visible top face instead of six box faces; curbs retain
	# closed box geometry because their vertical sides are part of the silhouette.
	var half := size * 0.5
	var corners: Array[Vector3] = [
		Vector3(-half.x, half.y, -half.z),
		Vector3(-half.x, half.y, half.z),
		Vector3(half.x, half.y, half.z),
		Vector3(half.x, half.y, -half.z)
	]
	for index in [0, 1, 2, 0, 2, 3]:
		var point: Vector3 = center + corners[index]
		surface_tool.set_normal(Vector3.UP)
		surface_tool.set_uv(Vector2(
			(float(grid_pos.x) * GRID_SIZE + GRID_HALF + point.x) / ROAD_TEXTURE_WORLD_SCALE,
			(float(grid_pos.y) * GRID_SIZE + GRID_HALF + point.z) / ROAD_TEXTURE_WORLD_SCALE
		))
		surface_tool.add_vertex(point)

func _append_box(surface_tool: SurfaceTool, grid_pos: Vector2i, center: Vector3, size: Vector3) -> void:
	var half := size * 0.5
	var faces: Array = [
		[Vector3.UP, [Vector3(-half.x, half.y, -half.z), Vector3(-half.x, half.y, half.z), Vector3(half.x, half.y, half.z), Vector3(half.x, half.y, -half.z)]],
		[Vector3.DOWN, [Vector3(-half.x, -half.y, half.z), Vector3(-half.x, -half.y, -half.z), Vector3(half.x, -half.y, -half.z), Vector3(half.x, -half.y, half.z)]],
		[Vector3.FORWARD, [Vector3(half.x, -half.y, -half.z), Vector3(-half.x, -half.y, -half.z), Vector3(-half.x, half.y, -half.z), Vector3(half.x, half.y, -half.z)]],
		[Vector3.BACK, [Vector3(-half.x, -half.y, half.z), Vector3(half.x, -half.y, half.z), Vector3(half.x, half.y, half.z), Vector3(-half.x, half.y, half.z)]],
		[Vector3.RIGHT, [Vector3(half.x, -half.y, half.z), Vector3(half.x, -half.y, -half.z), Vector3(half.x, half.y, -half.z), Vector3(half.x, half.y, half.z)]],
		[Vector3.LEFT, [Vector3(-half.x, -half.y, -half.z), Vector3(-half.x, -half.y, half.z), Vector3(-half.x, half.y, half.z), Vector3(-half.x, half.y, -half.z)]]
	]
	var triangle_indices := [0, 1, 2, 0, 2, 3]
	for face in faces:
		var face_normal: Vector3 = face[0]
		var corners: Array = face[1]
		for index in triangle_indices:
			var point: Vector3 = center + corners[index]
			surface_tool.set_normal(face_normal)
			surface_tool.set_uv(Vector2(
				(float(grid_pos.x) * GRID_SIZE + GRID_HALF + point.x) / ROAD_TEXTURE_WORLD_SCALE,
				(float(grid_pos.y) * GRID_SIZE + GRID_HALF + point.z) / ROAD_TEXTURE_WORLD_SCALE
			))
			surface_tool.add_vertex(point)

func _add_road_markings(yellow_surface_tool: SurfaceTool, white_surface_tool: SurfaceTool, sidewalk_surface_tool: SurfaceTool, grid_pos: Vector2i, tile_kind: String, arms: Array[Vector2i], road_level: int) -> void:
	# The active local street is one lane per direction. Yellow separates
	# opposing flows; white is reserved for crosswalks, stop bars and arrows.
	if tile_kind in [TILE_CROSS, TILE_T]:
		for direction in arms:
			_add_crosswalk(white_surface_tool, grid_pos, direction)
			_add_stop_line(white_surface_tool, grid_pos, direction)
		_add_intersection_corner_sidewalks(sidewalk_surface_tool, grid_pos, arms, road_level)
		return

	if tile_kind == TILE_STRAIGHT:
		var straight_axis := DIR_RIGHT if arms.has(DIR_LEFT) and arms.has(DIR_RIGHT) else DIR_DOWN
		_add_direction_arrows(white_surface_tool, grid_pos, straight_axis)
	elif tile_kind == TILE_CORNER:
		for direction in arms:
			_add_solid_centerline_arm(yellow_surface_tool, grid_pos, direction)
		_add_intersection_corner_sidewalks(sidewalk_surface_tool, grid_pos, arms, road_level)
		return

	var main_axis := Vector2i.ZERO
	if arms.has(DIR_LEFT) and arms.has(DIR_RIGHT):
		main_axis = DIR_RIGHT
	elif arms.has(DIR_UP) and arms.has(DIR_DOWN):
		main_axis = DIR_DOWN
	elif tile_kind == TILE_END and not arms.is_empty():
		main_axis = arms[0]
	if main_axis == Vector2i.ZERO:
		return

	# A yellow median separates opposing traffic on every straight/terminal
	# segment. Upgrades improve median and edge visibility without implying
	# additional physical lanes or changing the 7.4 m road envelope.
	if tile_kind in [TILE_STRAIGHT, TILE_END]:
		if road_level <= 1:
			_add_solid_city_centerline(yellow_surface_tool, grid_pos, main_axis)
		else:
			_add_double_city_centerline(yellow_surface_tool, grid_pos, main_axis)
		if road_level >= 3:
			_add_road_edge_markings(white_surface_tool, grid_pos, main_axis, road_level)

func _add_solid_city_centerline(surface_tool: SurfaceTool, grid_pos: Vector2i, axis: Vector2i) -> void:
	var size := Vector3(GRID_SIZE + 0.04, 0.014, CITY_CENTERLINE_SOLID_WIDTH) if axis.x != 0 else Vector3(CITY_CENTERLINE_SOLID_WIDTH, 0.014, GRID_SIZE + 0.04)
	_append_top_quad(surface_tool, grid_pos, Vector3(0.0, ROAD_MARKING_Y, 0.0), size)


func _add_double_city_centerline(surface_tool: SurfaceTool, grid_pos: Vector2i, axis: Vector2i) -> void:
	var lateral := Vector2i(-axis.y, axis.x)
	var line_size := Vector3(GRID_SIZE + 0.04, 0.014, 0.075) if axis.x != 0 else Vector3(0.075, 0.014, GRID_SIZE + 0.04)
	for side_sign: float in [-1.0, 1.0]:
		var center: Vector3 = _direction_to_world(lateral) * (0.13 * side_sign)
		center.y = ROAD_MARKING_Y
		_append_top_quad(surface_tool, grid_pos, center, line_size)


func _add_road_edge_markings(surface_tool: SurfaceTool, grid_pos: Vector2i, axis: Vector2i, road_level: int) -> void:
	var lateral := Vector2i(-axis.y, axis.x)
	var edge_offset := PlacementGeometry.VEHICLE_CARRIAGEWAY_WIDTH * 0.5 - 0.14
	if road_level == 3:
		# Short reflective edge markers improve night/rain visibility while
		# remaining clearly outside the traffic lanes.
		for side_sign in [-1.0, 1.0]:
			for along_distance: float in [-0.55, 0.55]:
				var center: Vector3 = _direction_to_world(axis) * along_distance + _direction_to_world(lateral) * (edge_offset * side_sign)
				center.y = ROAD_MARKING_Y
				var marker_size := Vector3(0.30, 0.012, 0.07) if axis.x != 0 else Vector3(0.07, 0.012, 0.30)
				_append_top_quad(surface_tool, grid_pos, center, marker_size)
	else:
		# The top tier upgrades the reflectors to continuous high-visibility
		# white edge lines; the carriageway and sidewalk geometry stay unchanged.
		for side_sign in [-1.0, 1.0]:
			var center: Vector3 = _direction_to_world(lateral) * (edge_offset * side_sign)
			center.y = ROAD_MARKING_Y
			var line_size := Vector3(GRID_SIZE + 0.04, 0.012, 0.07) if axis.x != 0 else Vector3(0.07, 0.012, GRID_SIZE + 0.04)
			_append_top_quad(surface_tool, grid_pos, center, line_size)

func _add_solid_centerline_arm(surface_tool: SurfaceTool, grid_pos: Vector2i, direction: Vector2i) -> void:
	var center := _direction_to_world(direction) * 0.5
	center.y = 0.105
	var size := Vector3(1.04, 0.014, CITY_CENTERLINE_SOLID_WIDTH) if direction.x != 0 else Vector3(CITY_CENTERLINE_SOLID_WIDTH, 0.014, 1.04)
	_append_top_quad(surface_tool, grid_pos, center, size)

func _add_city_lane_dividers(surface_tool: SurfaceTool, grid_pos: Vector2i, axis: Vector2i) -> void:
	# Two dashed separators sit symmetrically inside the two directions.
	# Their centres leave two equal-width lanes on each side of the solid median.
	for lateral in [-CITY_LANE_DIVIDER_OFFSET, CITY_LANE_DIVIDER_OFFSET]:
		for step in range(3):
			var along := -0.67 + float(step) * 0.67
			var center := _direction_to_world(axis) * along
			if axis.x != 0:
				center.z += lateral
				_append_top_quad(surface_tool, grid_pos, center + Vector3(0.0, ROAD_MARKING_Y, 0.0), Vector3(CITY_LANE_DASH_LENGTH, 0.012, CITY_LANE_DASH_WIDTH))
			else:
				center.x += lateral
				_append_top_quad(surface_tool, grid_pos, center + Vector3(0.0, 0.103, 0.0), Vector3(CITY_LANE_DASH_WIDTH, 0.012, CITY_LANE_DASH_LENGTH))

func _add_axis_dashes(surface_tool: SurfaceTool, grid_pos: Vector2i, axis: Vector2i, leave_center_gap: bool) -> void:
	var grid_coordinate: int = grid_pos.x if axis.x != 0 else grid_pos.y
	var cell_start: float = float(grid_coordinate) * GRID_SIZE
	for offset in range(int(GRID_SIZE)):
		var dash_center_along: float = float(offset) + 0.31
		var local_along: float = cell_start + dash_center_along - (cell_start + GRID_HALF)
		if leave_center_gap and absf(local_along) < 0.42:
			continue
		var center := _direction_to_world(axis) * local_along
		center.y = ROAD_MARKING_Y
		var dash_size := Vector3(ROAD_CENTERLINE_DASH_LENGTH, 0.012, ROAD_CENTERLINE_DASH_WIDTH) if axis.x != 0 else Vector3(ROAD_CENTERLINE_DASH_WIDTH, 0.012, ROAD_CENTERLINE_DASH_LENGTH)
		_append_top_quad(surface_tool, grid_pos, center, dash_size)

func _add_arm_center_dashes(surface_tool: SurfaceTool, grid_pos: Vector2i, direction: Vector2i) -> void:
	for distance in [0.43, 0.77]:
		var center := _direction_to_world(direction) * float(distance)
		center.y = 0.088
		var dash_size := Vector3(0.42, 0.012, ROAD_CENTERLINE_DASH_WIDTH) if direction.x != 0 else Vector3(ROAD_CENTERLINE_DASH_WIDTH, 0.012, 0.42)
		_append_top_quad(surface_tool, grid_pos, center, dash_size)

func _lane_divider_offsets(level: int) -> Array[float]:
	# Retained for legacy geometry accounting helpers. These offsets are not
	# used to add traffic lanes to the fixed-width local-road profile.
	var offsets: Array[float] = []
	match clampi(level, 1, 4):
		1:
			offsets.append(0.0)
		2:
			offsets.append(0.28)
		3:
			offsets.append(0.28)
			offsets.append(0.52)
		4:
			offsets.append(0.28)
			offsets.append(0.52)
			offsets.append(0.70)
	return offsets


func _add_direction_arrows(surface_tool: SurfaceTool, grid_pos: Vector2i, direction: Vector2i) -> void:
	# Paint paired arrows only at intervals so the two-way road stays legible
	# without becoming visually cluttered. Each arrow points along its own lane.
	var axis_cell: int = grid_pos.x if direction.x != 0 else grid_pos.y
	if posmod(axis_cell, 4) != 0:
		return
	var lateral: Vector2i = Vector2i(-direction.y, direction.x)
	for side_sign: float in [-1.0, 1.0]:
		var lane_center: Vector3 = _direction_to_world(lateral) * (RoadProfiles.LEGACY_TRAFFIC_LANE_OFFSET * side_sign)
		var arrow_direction: Vector2i = direction if side_sign > 0.0 else -direction
		var forward: Vector3 = _direction_to_world(arrow_direction)
		var side: Vector3 = _direction_to_world(Vector2i(-arrow_direction.y, arrow_direction.x))
		var arrow_y: float = ROAD_MARKING_Y
		var shaft_center: Vector3 = lane_center - forward * 0.10
		shaft_center.y = arrow_y
		var shaft_size: Vector3 = Vector3(0.48, 0.012, 0.11) if direction.x != 0 else Vector3(0.11, 0.012, 0.48)
		_append_top_quad(surface_tool, grid_pos, shaft_center, shaft_size)
		var base_center: Vector3 = lane_center + forward * 0.12
		var tip: Vector3 = lane_center + forward * 0.52
		base_center.y = arrow_y
		tip.y = arrow_y
		var half_head_width: float = 0.25
		var points: Array[Vector3] = [
			base_center - side * half_head_width,
			base_center + side * half_head_width,
			tip
		]
		for point: Vector3 in points:
			surface_tool.set_normal(Vector3.UP)
			surface_tool.set_uv(Vector2(
				(float(grid_pos.x) * GRID_SIZE + GRID_HALF + point.x) / ROAD_TEXTURE_WORLD_SCALE,
				(float(grid_pos.y) * GRID_SIZE + GRID_HALF + point.z) / ROAD_TEXTURE_WORLD_SCALE
			))
			surface_tool.add_vertex(point)


func _add_crosswalk(surface_tool: SurfaceTool, grid_pos: Vector2i, direction: Vector2i) -> void:
	# High-visibility zebra bars: 300 mm wide with a consistent 180 mm clear
	# gap. The four-bar band is centred within the 2 m junction approach tile.
	for stripe_index in range(CROSSWALK_STRIPE_COUNT):
		var along_offset := CROSSWALK_STRIPE_PITCH * (float(stripe_index) + 0.5)
		var center := _direction_to_world(direction) * along_offset
		center.y = 0.092
		var vehicle_width := PlacementGeometry.VEHICLE_CARRIAGEWAY_WIDTH
		var crosswalk_span := vehicle_width - 2.0 * CROSSWALK_CARRIAGEWAY_MARGIN
		var stripe_size := Vector3(CROSSWALK_STRIPE_WIDTH, 0.006, crosswalk_span) if direction.x != 0 else Vector3(crosswalk_span, 0.006, CROSSWALK_STRIPE_WIDTH)
		_append_top_quad(surface_tool, grid_pos, center, stripe_size)

func _add_stop_line(surface_tool: SurfaceTool, grid_pos: Vector2i, direction: Vector2i) -> void:
	# Stop bars sit immediately upstream of the crossing on each approach.
	var center := _direction_to_world(direction) * STOP_LINE_OFFSET
	center.y = 0.092
	var vehicle_width := PlacementGeometry.VEHICLE_CARRIAGEWAY_WIDTH
	var stop_line_span := vehicle_width - 2.0 * CROSSWALK_CARRIAGEWAY_MARGIN
	var line_size := Vector3(STOP_LINE_WIDTH, 0.006, stop_line_span) if direction.x != 0 else Vector3(stop_line_span, 0.006, STOP_LINE_WIDTH)
	_append_top_quad(surface_tool, grid_pos, center, line_size)

const CURB_RAMP_RUN: float = 0.72
const TACTILE_WARNING_TILE_SIZE: float = 0.36
const TACTILE_STUD_GRID: int = 4

func _add_intersection_corner_sidewalks(surface_tool: SurfaceTool, grid_pos: Vector2i, arms: Array[Vector2i], road_level: int) -> void:
	var cross_section := _get_road_cross_section(road_level)
	var sidewalk_width := float(cross_section["sidewalk_width"])
	if sidewalk_width <= 0.0:
		return
	var corner_offset := float(cross_section["outer_extent"]) - sidewalk_width * 0.5
	var tile_kind := _classify_road_connections(arms)
	for x_side in [-1.0, 1.0]:
		for z_side in [-1.0, 1.0]:
			var horizontal_arm := DIR_RIGHT if x_side > 0.0 else DIR_LEFT
			var vertical_arm := DIR_DOWN if z_side > 0.0 else DIR_UP
			# Only corners joining two connected approaches receive a ramp.
			if arms.has(horizontal_arm) and arms.has(vertical_arm):
				var corner_center := Vector3(x_side * corner_offset, 0.07, z_side * corner_offset)
				_append_top_quad(surface_tool, grid_pos, corner_center, Vector3(sidewalk_width, 0.06, sidewalk_width))
				if tile_kind in [TILE_CROSS, TILE_T]:
					_add_accessible_corner_ramp(surface_tool, grid_pos, x_side, z_side, corner_offset, sidewalk_width)
				# A 90-degree bend also needs its outer corner connection, but it
				# is not a crossing and therefore receives no ramp or tactile tile.
				if tile_kind == TILE_CORNER:
					var outer_center := Vector3(-x_side * corner_offset, 0.07, -z_side * corner_offset)
					_append_top_quad(surface_tool, grid_pos, outer_center, Vector3(sidewalk_width, 0.06, sidewalk_width))

func _add_accessible_corner_ramp(surface_tool: SurfaceTool, grid_pos: Vector2i, x_side: float, z_side: float, corner_offset: float, sidewalk_width: float) -> void:
	# A shallow, continuous transition overlays the inner edge of the corner
	# landing. It joins the sidewalk top (0.10 m) to the carriageway (0.08 m).
	# The separate tactile tile makes the crossing decision point legible.
	var toward_road := Vector2(-x_side, -z_side).normalized()
	var across := Vector2(-toward_road.y, toward_road.x)
	# Anchor the upper end at the sidewalk's inner edge, not its centre,
	# so the ramp reaches beyond the curb line toward the marked crossing.
	var inner_edge := corner_offset - sidewalk_width * 0.5
	var landing := Vector2(x_side * inner_edge, z_side * inner_edge)
	var run := minf(CURB_RAMP_RUN, sidewalk_width)
	var ramp_start := landing - toward_road * (run * 0.5)
	var ramp_end := landing + toward_road * (run * 0.5)
	var half_width := sidewalk_width * 0.5
	var start_left := ramp_start - across * half_width
	var start_right := ramp_start + across * half_width
	var end_left := ramp_end - across * half_width
	var end_right := ramp_end + across * half_width
	_append_sloped_quad(surface_tool, grid_pos, [
		Vector3(start_left.x, 0.10, start_left.y),
		Vector3(end_left.x, 0.08, end_left.y),
		Vector3(end_right.x, 0.08, end_right.y),
		Vector3(start_right.x, 0.10, start_right.y)
	])
	# Tactile warning surface is placed at the roadway end of the ramp.
	var tactile_center := Vector3(ramp_end.x, 0.086, ramp_end.y)
	_append_top_quad(surface_tool, grid_pos, tactile_center, Vector3(TACTILE_WARNING_TILE_SIZE, 0.006, TACTILE_WARNING_TILE_SIZE))
	var stud_spacing := TACTILE_WARNING_TILE_SIZE / float(TACTILE_STUD_GRID)
	for row in range(TACTILE_STUD_GRID):
		for column in range(TACTILE_STUD_GRID):
			var stud_center := Vector3(
				tactile_center.x + (float(column) - float(TACTILE_STUD_GRID - 1) * 0.5) * stud_spacing,
				0.095,
				tactile_center.z + (float(row) - float(TACTILE_STUD_GRID - 1) * 0.5) * stud_spacing
			)
			_append_box(surface_tool, grid_pos, stud_center, Vector3(0.045, 0.018, 0.045))

func _append_sloped_quad(surface_tool: SurfaceTool, grid_pos: Vector2i, corners: Array[Vector3]) -> void:
	if corners.size() != 4:
		return
	var normal := (corners[1] - corners[0]).cross(corners[2] - corners[0]).normalized()
	if normal.y < 0.0:
		normal = -normal
	for index in [0, 1, 2, 0, 2, 3]:
		var point: Vector3 = corners[index]
		surface_tool.set_normal(normal)
		surface_tool.set_uv(Vector2(
			(float(grid_pos.x) * GRID_SIZE + GRID_HALF + point.x) / ROAD_TEXTURE_WORLD_SCALE,
			(float(grid_pos.y) * GRID_SIZE + GRID_HALF + point.z) / ROAD_TEXTURE_WORLD_SCALE
		))
		surface_tool.add_vertex(point)

func _count_marking_boxes(tile_kind: String, arms: Array[Vector2i], grid_pos: Vector2i) -> int:
	if tile_kind == TILE_CROSS:
		return 0
	if tile_kind == TILE_CORNER:
		return arms.size() * 2
	if tile_kind == TILE_T:
		return 2
	return 2

func _add_surface(array_mesh: ArrayMesh, surface_tool: SurfaceTool, material: Material, expected_boxes: int) -> void:
	# The per-tile counters describe intended geometry, but the committed
	# SurfaceTool buffer is authoritative. Never submit an empty/undersized
	# vertex buffer to RenderingServer.
	if expected_boxes <= 0:
		return
	var arrays: Array = surface_tool.commit_to_arrays()
	if arrays.size() <= Mesh.ARRAY_VERTEX:
		return
	var vertex_data: Variant = arrays[Mesh.ARRAY_VERTEX]
	if not vertex_data is PackedVector3Array or vertex_data.size() < 3:
		return
	var surface_index := array_mesh.get_surface_count()
	array_mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays)
	# Godot can reject malformed surface arrays without adding a surface.
	# Do not follow a rejected add with an out-of-range material assignment.
	if array_mesh.get_surface_count() > surface_index:
		array_mesh.surface_set_material(surface_index, material)

func _get_asphalt_material() -> StandardMaterial3D:
	if _shared_asphalt_material != null:
		return _shared_asphalt_material
	var texture_pair := _create_asphalt_textures()
	_shared_asphalt_material = StandardMaterial3D.new()
	_shared_asphalt_material.albedo_texture = texture_pair[0]
	_shared_asphalt_material.normal_enabled = true
	_shared_asphalt_material.normal_texture = texture_pair[1]
	_shared_asphalt_material.normal_scale = 0.24
	_shared_asphalt_material.roughness = 0.97
	_shared_asphalt_material.metallic = 0.0
	_shared_asphalt_material.texture_filter = BaseMaterial3D.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS
	return _shared_asphalt_material


func set_snow_coverage(amount: float) -> void:
	_snow_coverage = clampf(amount, 0.0, 1.0)
	var snow_color := Color("#DDE8ED")
	var asphalt_base := Color.WHITE
	match _current_weather_surface:
		"rain":
			asphalt_base = Color("#AEBBC4")
		"snow":
			asphalt_base = Color("#D6E0E7")
	var asphalt := _get_asphalt_material()
	var sidewalk := _get_sidewalk_material()
	var curb := _get_curb_material()
	# Keep vehicle lanes legible: asphalt receives a thin, partial dusting.
	asphalt.albedo_color = asphalt_base.lerp(snow_color, _snow_coverage * 0.28)
	# Exposed pedestrian paving and curb tops retain substantially more snow.
	sidewalk.albedo_color = Color.WHITE.lerp(snow_color, _snow_coverage * 0.88)
	curb.albedo_color = Color(0.72, 0.73, 0.69).lerp(snow_color, _snow_coverage * 0.62)


func set_weather_surface_state(weather: String) -> void:
	_current_weather_surface = weather
	var material := _get_asphalt_material()
	var target_color := Color.WHITE
	var target_roughness := 0.97
	var target_metallic := 0.0
	var target_specular := 0.5
	var transition_seconds := 18.0
	match weather:
		"rain":
			target_color = Color("#AEBBC4")
			target_roughness = 0.28
			target_metallic = 0.035
			target_specular = 0.92
			transition_seconds = 2.5
		"snow":
			target_color = Color("#D6E0E7")
			target_roughness = 0.88
			target_specular = 0.28
			transition_seconds = 5.0
	var target_albedo := target_color.lerp(Color("#DDE8ED"), _snow_coverage * 0.28)
	if is_instance_valid(_weather_surface_tween) and _weather_surface_tween.is_running():
		_weather_surface_tween.kill()
	if is_inside_tree():
		_weather_surface_tween = create_tween()
		_weather_surface_tween.set_parallel(true)
		_weather_surface_tween.tween_property(material, "albedo_color", target_albedo, transition_seconds)
		_weather_surface_tween.tween_property(material, "roughness", target_roughness, transition_seconds)
		_weather_surface_tween.tween_property(material, "metallic", target_metallic, transition_seconds)
		_weather_surface_tween.tween_property(material, "metallic_specular", target_specular, transition_seconds)
	else:
		material.albedo_color = target_albedo
		material.roughness = target_roughness
		material.metallic = target_metallic
		material.metallic_specular = target_specular

func get_shared_asphalt_material() -> StandardMaterial3D:
	# Public material accessor for permanent highway and Gateway surfaces.
	return _get_asphalt_material()

func get_shared_sidewalk_material() -> StandardMaterial3D:
	return _get_sidewalk_material()

func get_shared_curb_material() -> StandardMaterial3D:
	return _get_curb_material()


func _create_asphalt_textures() -> Array[Texture2D]:
	const TEXTURE_SIZE: int = 256
	var image := Image.create(TEXTURE_SIZE, TEXTURE_SIZE, false, Image.FORMAT_RGBA8)
	var heights := PackedFloat32Array()
	heights.resize(TEXTURE_SIZE * TEXTURE_SIZE)
	for y in range(TEXTURE_SIZE):
		var angle_y := TAU * float(y) / float(TEXTURE_SIZE)
		for x in range(TEXTURE_SIZE):
			var angle_x := TAU * float(x) / float(TEXTURE_SIZE)
			# Integer-frequency trigonometric layers tile seamlessly in both
			# directions, so neighboring road cells never show texture seams.
			var broad := sin(angle_x * 2.0 + cos(angle_y * 3.0)) * 0.55 + cos(angle_y * 2.0 - sin(angle_x * 3.0)) * 0.45
			var medium := sin(angle_x * 7.0 + angle_y * 5.0) * 0.5 + cos(angle_x * 11.0 - angle_y * 9.0) * 0.5
			var grain := sin(angle_x * 37.0 + angle_y * 29.0) * 0.5 + cos(angle_x * 53.0 - angle_y * 47.0) * 0.5
			var fine_grain := sin(angle_x * 83.0 + angle_y * 71.0) * 0.5 + cos(angle_x * 97.0 - angle_y * 89.0) * 0.5
			var aggregate_signal := sin(angle_x * 61.0 + cos(angle_y * 73.0)) * cos(angle_y * 67.0 - sin(angle_x * 59.0))
			var aggregate := 0.025 if aggregate_signal > 0.985 else (-0.025 if aggregate_signal < -0.985 else 0.0)
			# Seamless multi-scale tonal variation gives the asphalt a natural,
			# compacted aggregate appearance instead of one flat grey colour.
			var height_value := clampf(0.235 + broad * 0.032 + medium * 0.018 + grain * 0.009 + fine_grain * 0.004 + aggregate, 0.12, 0.34)
			heights[y * TEXTURE_SIZE + x] = height_value
			var tonal_variation := broad * 0.040 + medium * 0.026 + grain * 0.016 + fine_grain * 0.008 + aggregate
			var subtle_cool_shift := sin(angle_x * 5.0 - angle_y * 4.0) * 0.006
			var asphalt_pixel := Color(
				clampf(0.205 + tonal_variation + subtle_cool_shift, 0.105, 0.34),
				clampf(0.218 + tonal_variation, 0.115, 0.35),
				clampf(0.211 + tonal_variation - subtle_cool_shift * 0.65, 0.11, 0.345),
				1.0
			)
			image.set_pixel(x, y, asphalt_pixel)
	var normal_image := Image.create(TEXTURE_SIZE, TEXTURE_SIZE, false, Image.FORMAT_RGBA8)
	for y in range(TEXTURE_SIZE):
		for x in range(TEXTURE_SIZE):
			var left := heights[y * TEXTURE_SIZE + posmod(x - 1, TEXTURE_SIZE)]
			var right := heights[y * TEXTURE_SIZE + posmod(x + 1, TEXTURE_SIZE)]
			var up := heights[posmod(y - 1, TEXTURE_SIZE) * TEXTURE_SIZE + x]
			var down := heights[posmod(y + 1, TEXTURE_SIZE) * TEXTURE_SIZE + x]
			var dx := (right - left) * 4.0
			var dy := (down - up) * 4.0
			normal_image.set_pixel(x, y, Color(0.5 - dx, 0.5 - dy, 1.0, 1.0))
	image.generate_mipmaps()
	normal_image.generate_mipmaps()
	return [ImageTexture.create_from_image(image), ImageTexture.create_from_image(normal_image)]

func _get_sidewalk_material() -> StandardMaterial3D:
	if _shared_sidewalk_material != null:
		return _shared_sidewalk_material
	_shared_sidewalk_material = StandardMaterial3D.new()
	_shared_sidewalk_material.albedo_texture = _create_sidewalk_texture()
	_shared_sidewalk_material.albedo_color = Color.WHITE
	_shared_sidewalk_material.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	_shared_sidewalk_material.roughness = 0.98
	_shared_sidewalk_material.metallic = 0.0
	_shared_sidewalk_material.texture_filter = BaseMaterial3D.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS
	return _shared_sidewalk_material


func _create_sidewalk_texture() -> Texture2D:
	# Locally generated, seamless stone pavers: staggered 0.5 m slabs with
	# darker grout joints and restrained per-stone tonal variation.
	const TEXTURE_SIZE := 256
	const PAVER_SIZE := 16
	const GROUT_SIZE := 1
	var image := Image.create(TEXTURE_SIZE, TEXTURE_SIZE, false, Image.FORMAT_RGBA8)
	for y in range(TEXTURE_SIZE):
		var row := floori(float(y) / float(PAVER_SIZE))
		var row_shift := PAVER_SIZE / 2 if row % 2 == 1 else 0
		var local_y := posmod(y, PAVER_SIZE)
		for x in range(TEXTURE_SIZE):
			var shifted_x := posmod(x + row_shift, TEXTURE_SIZE)
			var local_x := posmod(shifted_x, PAVER_SIZE)
			var tile_x := floori(float(shifted_x) / float(PAVER_SIZE))
			var tile_y := row
			if local_x < GROUT_SIZE or local_y < GROUT_SIZE:
				image.set_pixel(x, y, Color(0.25, 0.27, 0.26, 1.0))
				continue
			var stone_seed := float(posmod(tile_x * 37 + tile_y * 61, 19)) / 18.0
			var grain := sin(float(x) * 0.31 + float(y) * 0.17) * 0.012 + cos(float(x) * 0.13 - float(y) * 0.27) * 0.009
			var tone := (stone_seed - 0.5) * 0.075 + grain
			image.set_pixel(x, y, Color(0.42 + tone, 0.43 + tone, 0.40 + tone, 1.0))
	image.generate_mipmaps()
	return ImageTexture.create_from_image(image)

func _get_curb_material() -> StandardMaterial3D:
	if _shared_curb_material != null:
		return _shared_curb_material
	_shared_curb_material = StandardMaterial3D.new()
	_shared_curb_material.albedo_color = Color(0.72, 0.73, 0.69)
	_shared_curb_material.roughness = 0.94
	return _shared_curb_material

func _get_yellow_marking_material() -> StandardMaterial3D:
	if _shared_yellow_material != null:
		return _shared_yellow_material
	_shared_yellow_material = StandardMaterial3D.new()
	_shared_yellow_material.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	_shared_yellow_material.albedo_color = Color(1.0, 0.82, 0.12, 1.0)
	_shared_yellow_material.depth_draw_mode = BaseMaterial3D.DEPTH_DRAW_ALWAYS
	_shared_yellow_material.cull_mode = BaseMaterial3D.CULL_DISABLED
	return _shared_yellow_material

func _get_white_marking_material() -> StandardMaterial3D:
	if _shared_white_material != null:
		return _shared_white_material
	_shared_white_material = StandardMaterial3D.new()
	_shared_white_material.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	_shared_white_material.albedo_color = Color(0.98, 0.99, 1.0, 1.0)
	_shared_white_material.depth_draw_mode = BaseMaterial3D.DEPTH_DRAW_ALWAYS
	_shared_white_material.cull_mode = BaseMaterial3D.CULL_DISABLED
	return _shared_white_material

func get_road_count() -> int:
	return roads.size()

func get_road_render_chunk_count() -> int:
	return _road_render_chunks.size()