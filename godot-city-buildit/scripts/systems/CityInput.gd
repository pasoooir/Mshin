extends Node3D

const PlacementGeometry = preload("res://scripts/systems/BuildingPlacementGeometry.gd")
const PlacementSnapping = preload("res://scripts/systems/BuildingPlacementSnapping.gd")

const TAP_SLOP: float = 14.0
const LONG_PRESS_MOVE_SLOP: float = 36.0

@onready var camera: Camera3D = null

var pointer_start: Dictionary = {}
var pointer_moved: Dictionary = {}
var pointer_hold_elapsed: Dictionary = {}
var pointer_last_position: Dictionary = {}
var placement_rotate_pointer: Dictionary = {}
var move_pointer_id: int = -999
const LONG_PRESS_SECONDS: float = 0.55
var _placement_snap_rects: Array[Rect2] = []
var _placement_snap_cache_dirty := true
var multi_touch_gesture: bool = false
var road_stroke_active: Dictionary = {}
var road_stroke_last_cell: Dictionary = {}
var road_stroke_start_cell: Dictionary = {}
var road_stroke_start_has_road: Dictionary = {}
var road_stroke_cells: Dictionary = {}
var road_stroke_lookup: Dictionary = {}
var road_stroke_direction: Dictionary = {}
var road_stroke_turn_direction: Dictionary = {}
var road_stroke_run_length: Dictionary = {}
var road_stroke_pending_direction: Dictionary = {}
var road_stroke_pending_samples: Dictionary = {}
var bulldoze_mode: bool = false
var bulldoze_road_mode: bool = false
var pending_bulldoze_building_id: String = ""
var pending_road_confirmation: Array[Vector2i] = []
var road_confirmation_layer: CanvasLayer
var road_confirmation_panel: PanelContainer
var pending_road_upgrade: Array[Vector2i] = []
var pending_road_upgrade_currency := ""
var road_upgrade_confirmation_layer: CanvasLayer
var road_upgrade_confirmation_panel: PanelContainer
var _drag_preview_test_road_added := false
var _drag_preview_test_road_cell := Vector2i(2, 0)
var _drag_preview_test_road_system: Node
var _drag_preview_test_tutorial: Node
var _drag_preview_test_previous_road_milestone := false
var _drag_preview_acceptance_active := false

func _ready() -> void:
	_refresh_camera_reference()
	if not BuildManager.building_placed.is_connected(_on_placement_snap_cache_invalidated):
		BuildManager.building_placed.connect(_on_placement_snap_cache_invalidated)
	if not BuildManager.building_removed.is_connected(_on_placement_snap_cache_invalidated):
		BuildManager.building_removed.connect(_on_placement_snap_cache_invalidated)
	var road_system = _road_system()
	if road_system != null:
		if not road_system.road_placed.is_connected(_on_placement_snap_cache_invalidated):
			road_system.road_placed.connect(_on_placement_snap_cache_invalidated)
		if not road_system.road_removed.is_connected(_on_placement_snap_cache_invalidated):
			road_system.road_removed.connect(_on_placement_snap_cache_invalidated)
		if not road_system.road_network_reset.is_connected(_on_placement_snap_cache_invalidated):
			road_system.road_network_reset.connect(_on_placement_snap_cache_invalidated)
	if road_system != null and not road_system.road_mode_changed.is_connected(_on_road_mode_changed):
		road_system.road_mode_changed.connect(_on_road_mode_changed)
		if road_system.is_road_mode:
			call_deferred("_show_idle_road_preview")
	if OS.has_feature("web") and bool(JavaScriptBridge.eval("window.parent && (window.parent.location.hostname === '127.0.0.1' || window.parent.location.hostname === 'localhost')")):
		call_deferred("_watch_drag_preview_acceptance")


func _watch_drag_preview_acceptance() -> void:
	# Poll only on the local CI host. The acceptance page raises this flag after
	# the real authenticated city has finished loading; production never polls.
	for attempt in 600:
		if not is_inside_tree():
			return
		if bool(JavaScriptBridge.eval("window.parent && window.parent.__mshin_drag_preview_acceptance === true")):
			await _prepare_drag_preview_acceptance()
			return
		await get_tree().create_timer(0.25).timeout


func _prepare_drag_preview_acceptance() -> void:
	# This branch is activated only by the isolated Playwright acceptance page.
	# It prepares a real placement preview without committing or saving a building.
	await get_tree().process_frame
	await get_tree().process_frame
	const preview_type := "residential_1"
	if not BuildManager.building_types.has(preview_type):
		JavaScriptBridge.eval("window.parent.__mshin_drag_preview_valid = false; window.parent.__mshin_drag_preview_ready = true;")
		return
	var footprint: Vector2i = BuildManager.get_building_size(preview_type, 0)
	_refresh_camera_reference()
	var scene := get_tree().current_scene
	var tutorial_guide = scene.get_node_or_null("TutorialGuide") if is_instance_valid(scene) else null
	# The first-run tutorial blocks building placement until a player road is
	# connected to the Gateway. Add one temporary, legal extension to the real
	# Gateway graph; never seed a disconnected road that cannot satisfy frontage.
	var road_system: Node = _road_system()
	if is_instance_valid(road_system) and not road_system.has_player_built_roads():
		var connected_roads: Dictionary = road_system.get_gateway_connected_roads()
		for connected_variant in connected_roads.keys():
			var connected_cell: Vector2i = connected_variant
			for direction in [Vector2i.UP, Vector2i.RIGHT, Vector2i.DOWN, Vector2i.LEFT]:
				var candidate_road: Vector2i = connected_cell + direction
				if road_system.roads.has(candidate_road):
					continue
				if not road_system.get_road_placement_error(candidate_road).is_empty():
					continue
				road_system.roads[candidate_road] = null
				road_system.invalidate_road_connectivity_cache()
				if road_system.is_road_connected_to_gateway(candidate_road) and road_system.is_player_city_road_cell(candidate_road):
					_drag_preview_test_road_cell = candidate_road
					_drag_preview_test_road_system = road_system
					_drag_preview_test_road_added = true
					_placement_snap_cache_dirty = true
					break
				road_system.roads.erase(candidate_road)
				road_system.invalidate_road_connectivity_cache()
			if _drag_preview_test_road_added:
				break
	if is_instance_valid(tutorial_guide) and _drag_preview_test_road_added:
		_drag_preview_test_tutorial = tutorial_guide
		_drag_preview_test_previous_road_milestone = bool(tutorial_guide.milestones.get("road", false))
		# This is an in-memory acceptance fixture only. Do not call tutorial save.
		tutorial_guide.milestones["road"] = true
	var viewport_center := get_viewport().get_visible_rect().size * 0.5
	var ray_position: Variant = _raycast_ground(viewport_center)
	var search_origin := Vector2(float(_drag_preview_test_road_cell.x) * BuildManager.GRID_SIZE, float(_drag_preview_test_road_cell.y + 1) * BuildManager.GRID_SIZE)
	# When a temporary Gateway-connected road is seeded, search outward from
	# that frontage rather than the camera centre. This guarantees the candidate
	# is road-accessible and keeps the fixture near the visible starter highway.
	if ray_position is Vector3 and not _drag_preview_test_road_added:
		search_origin = PlacementGeometry.quantize_world_origin(PlacementGeometry.world_to_footprint_origin(ray_position, footprint))
	var chosen_origin := Vector2(float(_drag_preview_test_road_cell.x) * BuildManager.GRID_SIZE, float(_drag_preview_test_road_cell.y + 1) * BuildManager.GRID_SIZE) if _drag_preview_test_road_added else search_origin
	var found_valid_plot := false
	var viewport_size := get_viewport().get_visible_rect().size
	# Leave room below the preview for the physical finger offset used by touch placement.
	var visible_view_rect := Rect2(Vector2(36.0, 36.0), Vector2(viewport_size.x - 72.0, viewport_size.y - 112.0))
	for ring in range(0, 21):
		for dx in range(-ring, ring + 1):
			for dz in range(-ring, ring + 1):
				if ring > 0 and maxi(absi(dx), absi(dz)) != ring:
					continue
				var candidate := search_origin + Vector2(float(dx) * BuildManager.GRID_SIZE, float(dz) * BuildManager.GRID_SIZE)
				if not is_instance_valid(camera):
					continue
				var candidate_center := Vector3(candidate.x + float(footprint.x) * BuildManager.GRID_SIZE * 0.5, 0.2, candidate.y + float(footprint.y) * BuildManager.GRID_SIZE * 0.5)
				if camera.is_position_behind(candidate_center) or not visible_view_rect.has_point(camera.unproject_position(candidate_center)):
					continue
				if BuildManager.can_place_at_world(candidate, preview_type, 0):
					chosen_origin = candidate
					found_valid_plot = true
					break
			if found_valid_plot:
				break
		if found_valid_plot:
			break
	if not found_valid_plot:
		JavaScriptBridge.eval("window.parent.__mshin_drag_preview_valid = false; window.parent.__mshin_drag_preview_ready = true; window.parent.__mshin_drag_preview_error = 'No valid residential plot was visible in the current camera view.';")
		return
	BuildManager.selected_building_type = preview_type
	BuildManager.placement_rotation_quarters = 0
	BuildManager.is_placing = true
	scene = get_tree().current_scene
	var ghost = scene.get_node_or_null("GhostPreview") if is_instance_valid(scene) else null
	if not is_instance_valid(ghost):
		JavaScriptBridge.eval("window.parent.__mshin_drag_preview_valid = false; window.parent.__mshin_drag_preview_ready = true;")
		return
	var definition: Dictionary = BuildManager.building_types[preview_type]
	var valid := found_valid_plot and BuildManager.can_place_at_world(chosen_origin, preview_type, 0)
	ghost.show_at_world_origin(chosen_origin, footprint, valid, definition, 0.0)
	var preview_model := ghost.get("preview_building") as Node3D
	var preview_mesh_root: Node = preview_model.get_node_or_null("MeshRoot") if is_instance_valid(preview_model) else null
	var preview_footprint := ghost.get("footprint_root") as Node3D
	var visual_ready: bool = ghost.visible and is_instance_valid(preview_model) and preview_model.visible and is_instance_valid(preview_mesh_root) and preview_mesh_root.get_child_count() > 0 and is_instance_valid(preview_footprint) and preview_footprint.visible
	if not visual_ready:
		JavaScriptBridge.eval("window.parent.__mshin_drag_preview_valid = false; window.parent.__mshin_drag_preview_ready = true; window.parent.__mshin_drag_preview_error = 'Ghost model or footprint nodes are not visibly initialized.';")
		return
	_drag_preview_acceptance_active = true
	_publish_drag_preview_acceptance_state(ghost, valid)
	JavaScriptBridge.eval("window.parent.__mshin_drag_preview_touch_events = []; window.parent.__mshin_drag_preview_ready = true;")

	if _drag_preview_test_road_added:
		get_tree().create_timer(12.0).timeout.connect(_cleanup_drag_preview_acceptance)



func _publish_drag_preview_acceptance_state(ghost: Node, valid: bool) -> void:
	if not _drag_preview_acceptance_active or not is_instance_valid(ghost) or not is_instance_valid(camera):
		return
	var screen_position := camera.unproject_position(ghost.global_position + Vector3(0.0, 0.8, 0.0))
	var model := ghost.get("preview_building") as Node3D
	var model_root: Node = model.get_node_or_null("MeshRoot") if is_instance_valid(model) else null
	var footprint := ghost.get("footprint_root") as Node3D
	var visual_ready: bool = ghost.visible and is_instance_valid(model) and model.visible and is_instance_valid(model_root) and model_root.get_child_count() > 0 and is_instance_valid(footprint) and footprint.visible
	var valid_js := "true" if valid else "false"
	var visual_js := "true" if visual_ready else "false"
	var viewport_size := get_viewport().get_visible_rect().size
	var touch_offset_y := touch_preview_vertical_offset(viewport_size.y, viewport_size.y)
	JavaScriptBridge.eval("window.parent.__mshin_drag_preview_valid = %s; window.parent.__mshin_drag_preview_visual_ready = %s; window.parent.__mshin_drag_preview_screen = {x:%f,y:%f}; window.parent.__mshin_drag_preview_viewport = {x:%f,y:%f}; window.parent.__mshin_drag_preview_touch_offset_y = %f;" % [valid_js, visual_js, screen_position.x, screen_position.y, viewport_size.x, viewport_size.y, touch_offset_y])


func _cleanup_drag_preview_acceptance() -> void:
	if _drag_preview_test_road_added and is_instance_valid(_drag_preview_test_road_system):
		_drag_preview_test_road_system.roads.erase(_drag_preview_test_road_cell)
		_drag_preview_test_road_system.invalidate_road_connectivity_cache()
		_drag_preview_test_road_system.call("_refresh_road_neighborhood", _drag_preview_test_road_cell)
		_placement_snap_cache_dirty = true
	if is_instance_valid(_drag_preview_test_tutorial):
		_drag_preview_test_tutorial.milestones["road"] = _drag_preview_test_previous_road_milestone
	if BuildManager.is_placing and BuildManager.selected_building_type == "residential_1":
		BuildManager.cancel_placement()
	_drag_preview_acceptance_active = false
	_drag_preview_test_road_added = false
	_drag_preview_test_road_system = null
	_drag_preview_test_tutorial = null
	if OS.has_feature("web"):
		JavaScriptBridge.eval("window.parent.__mshin_drag_preview_cleaned = true;")

func _on_road_mode_changed(active: bool) -> void:
	if active:
		call_deferred("_show_idle_road_preview")
	else:
		_cancel_pending_road()
		_cancel_pending_road_upgrade()
		var road_system = _road_system()
		if road_system != null:
			road_system.clear_road_preview()

func _show_idle_road_preview() -> void:
	if not is_inside_tree() or not _is_road_mode():
		return
	_refresh_camera_reference()
	var road_system = _road_system()
	if camera == null or road_system == null:
		return
	# Immediately place a visible asphalt ghost under the centre of the view.
	# This is only a preview: it never adds a road to the live road graph.
	var screen_position := get_viewport().get_visible_rect().size * 0.5
	var world_position: Variant = _raycast_ground(screen_position)
	if world_position == null:
		road_system.clear_road_preview()
		_set_status("Move the camera over the city ground to preview the road.")
		return
	var cell: Vector2i = BuildManager.world_to_grid(world_position)
	if road_system.has_road(cell):
		var alternatives: Array[Vector2i] = [
			cell + Vector2i.RIGHT,
			cell + Vector2i.LEFT,
			cell + Vector2i.DOWN,
			cell + Vector2i.UP
		]
		var found_preview := false
		for candidate_cell in alternatives:
			if road_system.has_road(candidate_cell):
				continue
			var candidate_path: Array[Vector2i] = [candidate_cell]
			var candidate_error: String = road_system.get_road_path_placement_error(candidate_path)
			if candidate_error.is_empty():
				road_system.update_road_preview(candidate_path, true)
				found_preview = true
				break
		if not found_preview:
			road_system.clear_road_preview()
		return
	var preview_path: Array[Vector2i] = [cell]
	var placement_error: String = road_system.get_road_path_placement_error(preview_path)
	road_system.update_road_preview(preview_path, placement_error.is_empty())
	if placement_error.is_empty():
		_set_status("Road preview ready. Drag to draw, release to build.")
	else:
		_set_status(placement_error)

# Camera3D.current can change after CityInput enters the scene tree (for
# example when a city camera rig is re-created). Never raycast with a stale
# camera while projecting touch coordinates from the active viewport camera.
func _refresh_camera_reference() -> void:
	var active_camera := get_viewport().get_camera_3d()
	if is_instance_valid(active_camera):
		camera = active_camera

# Godot can synthesize mouse events from a physical touch. Treat the real
# ScreenTouch stream as authoritative so one finger is never counted twice.
func _has_active_screen_touch() -> bool:
	for pointer_id in pointer_start.keys():
		if int(pointer_id) >= 0:
			return true
	return false

func _clear_emulated_mouse_pointer() -> void:
	pointer_start.erase(-1)
	pointer_moved.erase(-1)
	pointer_hold_elapsed.erase(-1)
	pointer_last_position.erase(-1)
	_clear_road_stroke(-1)

func _process(delta: float) -> void:
	if _drag_preview_acceptance_active and OS.has_feature("web") and bool(JavaScriptBridge.eval("window.parent && window.parent.__mshin_drag_preview_cleanup === true")):
		_cleanup_drag_preview_acceptance()
		return
	# Modal detail views own the whole pointer session. This also clears a
	# touch/mouse-down that began on the city immediately before a panel opened.
	if _has_building_detail_modal_open():
		pointer_start.clear()
		pointer_moved.clear()
		pointer_hold_elapsed.clear()
		pointer_last_position.clear()
		placement_rotate_pointer.clear()
		return
	if BuildManager.is_moving or bulldoze_mode or bulldoze_road_mode or _is_road_mode():
		return
	# Once a second finger joins, this pointer session belongs to the camera.
	# Do not restart a building long-press when the gesture falls back to one finger.
	if multi_touch_gesture:
		return
	if pointer_start.size() != 1:
		return
	var pointer_id = pointer_start.keys()[0]
	var last_position: Vector2 = pointer_last_position.get(pointer_id, pointer_start[pointer_id])
	# Small touch jitter is normal on phones. Only cancel long-press after a
	# deliberate movement beyond the larger long-press tolerance.
	if Vector2(pointer_start[pointer_id]).distance_to(last_position) > LONG_PRESS_MOVE_SLOP:
		pointer_hold_elapsed.erase(pointer_id)
		return
	pointer_hold_elapsed[pointer_id] = float(pointer_hold_elapsed.get(pointer_id, 0.0)) + delta
	if float(pointer_hold_elapsed[pointer_id]) >= LONG_PRESS_SECONDS:
		pointer_hold_elapsed[pointer_id] = -1.0
		var pressed_building := _building_at_screen(pointer_start[pointer_id])
		if pressed_building != null:
			_begin_move_from_screen(pointer_id, pointer_start[pointer_id])
		elif BuildManager.is_placing:
			if BuildManager.rotate_placement():
				placement_rotate_pointer[pointer_id] = true
				pointer_moved[pointer_id] = true
				pointer_hold_elapsed[pointer_id] = 0.0
				_update_ghost(last_position, int(pointer_id) >= 0)
				_set_status("Building rotated 90 degrees. Keep holding to rotate again, or tap a plot to place.")
		else:
			_begin_move_from_screen(pointer_id, pointer_start[pointer_id])

func _begin_move_from_screen(pointer_id: int, screen_position: Vector2) -> void:
	# Resolve the visible building volume: in an oblique view the ground point
	# under a roof/facade touch can be behind the actual building footprint.
	var building := _building_at_screen(screen_position)
	if building == null or not is_instance_valid(building):
		_set_status("No building selected. Press and hold directly on a building to move it.")
		return
	if building.status != "completed":
		_set_status("Still under construction")
		return
	if BuildManager.begin_move(building):
		if BuildManager.is_placing:
			BuildManager.cancel_placement()
		_focus_camera_on_building(building)
		move_pointer_id = int(pointer_id)
		pointer_moved[pointer_id] = true
		_update_move_from_screen(screen_position, int(pointer_id) >= 0)
		_set_status("Move mode: drag the highlighted building to a green valid plot. Release to place or press X to cancel.")
	else:
		_set_status("This building cannot be moved right now.")

func _focus_camera_on_building(building: Building) -> void:
	if not is_instance_valid(building) or not building.is_inside_tree():
		return
	var scene := get_tree().current_scene
	var camera_rig = scene.get_node_or_null("CameraRig") if is_instance_valid(scene) else null
	if is_instance_valid(camera_rig) and camera_rig.has_method("focus_on"):
		camera_rig.focus_on(building.global_position, 18.0)

func _restore_camera_focus() -> void:
	var scene := get_tree().current_scene
	var camera_rig = scene.get_node_or_null("CameraRig") if is_instance_valid(scene) else null
	if is_instance_valid(camera_rig) and camera_rig.has_method("restore_focus"):
		camera_rig.call("restore_focus")

func _building_at_screen(screen_position: Vector2) -> Building:
	_refresh_camera_reference()
	if camera == null:
		return null
	var ray_origin: Vector3 = camera.project_ray_origin(screen_position)
	var ray_direction: Vector3 = camera.project_ray_normal(screen_position)
	var closest_building: Building = null
	var closest_distance := INF
	for candidate in BuildManager.buildings.values():
		if not is_instance_valid(candidate) or not (candidate is Building):
			continue
		var building := candidate as Building
		# A queued-for-deletion or detached node can remain valid until the end
		# of the frame. Never query Node3D.global_position outside the SceneTree.
		if not building.is_inside_tree():
			continue
		var footprint: Vector2i = building.definition.get("size", Vector2i(2, 2))
		var half_width := float(footprint.x) * BuildManager.GRID_SIZE * 0.5 + 0.18
		var half_depth := float(footprint.y) * BuildManager.GRID_SIZE * 0.5 + 0.18
		# Use the authored building height where available. The old fixed 14 m
		# envelope made upper floors of towers/skyscrapers impossible to select.
		var authored_height: float = maxf(14.0, float(building.definition.get("height", 14.0)))
		var bounds := AABB(
			Vector3(building.global_position.x - half_width, 0.0, building.global_position.z - half_depth),
			Vector3(half_width * 2.0, authored_height + 1.0, half_depth * 2.0)
		)
		var hit_position: Variant = bounds.intersects_ray(ray_origin, ray_direction)
		if hit_position == null:
			continue
		var hit_distance := ray_origin.distance_to(hit_position)
		if hit_distance < closest_distance:
			closest_distance = hit_distance
			closest_building = building
	return closest_building

func is_camera_pan_blocked() -> bool:
	return BuildManager.is_moving or BuildManager.is_placing or bulldoze_mode or bulldoze_road_mode or _is_road_mode()

# A drag beyond tap slop is an intentional camera gesture, even when it
# starts on top of a building. CityInput relinquishes that pointer so release
# cannot become a building tap or a delayed long-press/move action.
func take_over_camera_drag(pointer_id: int, screen_position: Vector2) -> bool:
	if BuildManager.is_moving and move_pointer_id == pointer_id:
		return false
	if not pointer_start.has(pointer_id):
		return true
	var start_position: Vector2 = pointer_start[pointer_id]
	if start_position.distance_to(screen_position) <= TAP_SLOP:
		return false
	pointer_start.erase(pointer_id)
	pointer_moved.erase(pointer_id)
	pointer_hold_elapsed.erase(pointer_id)
	pointer_last_position.erase(pointer_id)
	placement_rotate_pointer.erase(pointer_id)
	_clear_road_stroke(pointer_id)
	return true

# Kept for callers that only need to query a pending building hold.
func is_building_press_pending(pointer_id: int) -> bool:
	if not pointer_start.has(pointer_id):
		return false
	var building := _building_at_screen(pointer_start[pointer_id])
	return building != null and is_instance_valid(building)

func _update_move_from_screen(screen_position: Vector2, touch_input: bool = false) -> void:
	if not BuildManager.is_moving or not is_instance_valid(BuildManager.moving_building):
		return
	var world_position: Variant = _raycast_ground(_placement_screen_position(screen_position, touch_input))
	if world_position == null:
		BuildManager.invalidate_move_preview()
		_set_status("Invalid location — move back onto the map or press X to cancel.")
		return
	var size: Vector2i = BuildManager.get_building_footprint_size(BuildManager.moving_building)
	var target_origin := PlacementGeometry.world_to_footprint_origin(world_position, size)
	target_origin = PlacementGeometry.quantize_world_origin(target_origin)
	# Rebuild only for move previews so the selected building never snaps to its own footprint.
	var snap_data := _smart_snap_data(target_origin, size, BuildManager.moving_building)
	target_origin = snap_data.get("origin", target_origin)
	var valid := BuildManager.preview_move_at_world(target_origin)
	_set_status("Valid location — release to move." if valid else "Invalid location — move to a green plot or press X to cancel.")

func _move_anchor_from_world(world_position: Vector3) -> Vector2i:
	if not BuildManager.is_moving or not is_instance_valid(BuildManager.moving_building):
		return BuildManager.world_to_grid(world_position)
	var footprint: Vector2i = BuildManager.get_building_footprint_size(BuildManager.moving_building)
	return BuildManager.world_to_footprint_anchor(world_position, footprint)

func _has_building_detail_modal_open() -> bool:
	var scene := get_tree().current_scene
	var detail_hud := scene.get_node_or_null("HUD") if is_instance_valid(scene) else null
	if not is_instance_valid(detail_hud):
		return false
	for property_name in ["production_overlay", "residential_overlay"]:
		var modal = detail_hud.get(property_name)
		if modal is Control and is_instance_valid(modal):
			return true
	return false


func _unhandled_input(event: InputEvent) -> void:
	# CI-only event telemetry distinguishes browser delivery from preview/raycast failures.
	if _drag_preview_acceptance_active and OS.has_feature("web") and (event is InputEventScreenTouch or event is InputEventScreenDrag):
		var screen_touch := event as InputEventScreenTouch
		var screen_drag := event as InputEventScreenDrag
		var touch_kind := "drag" if screen_drag != null else "start" if screen_touch.pressed else "end"
		var touch_position: Vector2 = screen_drag.position if screen_drag != null else screen_touch.position
		var touch_index: int = screen_drag.index if screen_drag != null else screen_touch.index
		JavaScriptBridge.eval("window.parent.__mshin_drag_preview_touch_events.push({kind:'%s',index:%d,x:%f,y:%f,pointers:%d,placing:%s});" % [touch_kind, touch_index, touch_position.x, touch_position.y, pointer_start.size(), "true" if BuildManager.is_placing else "false"])
	if event is InputEventScreenTouch or event is InputEventScreenDrag or event is InputEventMouseButton or event is InputEventMouseMotion:
		_refresh_camera_reference()
	# Factory, store and residential detail views own the whole input layer.
	# Never let a background city tap or keyboard shortcut leak through them.
	var scene := get_tree().current_scene
	var detail_hud := scene.get_node_or_null("HUD") if is_instance_valid(scene) else null
	if (event is InputEventScreenTouch or event is InputEventScreenDrag) and is_instance_valid(detail_hud) and detail_hud.has_method("has_active_native_ui_touch") and detail_hud.has_active_native_ui_touch():
		# Do not let a world pointer start/continue an action while another
		# physical finger is owned by the HUD.
		pointer_start.clear()
		pointer_moved.clear()
		pointer_hold_elapsed.clear()
		pointer_last_position.clear()
		placement_rotate_pointer.clear()
		_cancel_all_road_strokes()
		move_pointer_id = -999
		multi_touch_gesture = false
		# Both world handlers must observe a blocked pointer to clear their own state.
		if should_consume_blocked_world_input(event):
			get_viewport().set_input_as_handled()
		return
	if (not pending_road_confirmation.is_empty() or not pending_road_upgrade.is_empty()) and (event is InputEventScreenTouch or event is InputEventScreenDrag or event is InputEventMouseButton or event is InputEventMouseMotion):
		# Only the confirmation controls may interact while a road is awaiting approval.
		get_viewport().set_input_as_handled()
		return
	if _has_building_detail_modal_open():
		if event is InputEventKey and event.pressed and not event.echo and event.keycode in [KEY_ESCAPE, KEY_BACKSPACE]:
			if is_instance_valid(detail_hud):
				var residential_modal = detail_hud.get("residential_overlay")
				if residential_modal is Control and is_instance_valid(residential_modal):
					detail_hud.call("_close_residential_panel")
				elif detail_hud.has_method("_close_production_panel"):
					detail_hud.call("_close_production_panel")
		if should_consume_blocked_world_input(event):
			get_viewport().set_input_as_handled()
		return
	if event is InputEventKey and event.pressed and not event.echo and event.keycode == KEY_R and BuildManager.is_placing:
		if BuildManager.rotate_placement():
			var ghost = get_tree().current_scene.get_node_or_null("GhostPreview") if get_tree().current_scene else null
			if ghost and ghost.visible:
				var previous_size: Vector2i = BuildManager.get_building_size(BuildManager.selected_building_type, posmod(BuildManager.placement_rotation_quarters - 1, 4))
				var grid: Vector2i = BuildManager.world_to_footprint_anchor(ghost.global_position, previous_size)
				ghost.show_at(BuildManager.grid_to_world(grid), BuildManager.get_selected_size(), BuildManager.can_place_at(grid, BuildManager.selected_building_type, BuildManager.placement_rotation_quarters), BuildManager.building_types.get(BuildManager.selected_building_type, {}), float(BuildManager.placement_rotation_quarters) * PI * 0.5)
			_set_status("Building rotated 90 degrees.")
		get_viewport().set_input_as_handled()
		return
	if event is InputEventKey and event.pressed and not event.echo and event.keycode == KEY_X:
		if BuildManager.is_moving:
			BuildManager.cancel_move()
			_restore_camera_focus()
			move_pointer_id = -999
			pointer_start.clear()
			pointer_moved.clear()
			pointer_hold_elapsed.clear()
			pointer_last_position.clear()
			_set_status("Move cancelled. Building returned to its original location.")
			get_viewport().set_input_as_handled()
			return
		if bulldoze_mode or bulldoze_road_mode or BuildManager.is_placing or _is_road_mode() or _is_road_upgrade_mode():
			var hud = get_tree().current_scene.get_node_or_null("HUD") if get_tree().current_scene else null
			if hud and hud.has_method("_on_cancel_pressed"):
				hud._on_cancel_pressed()
			else:
				set_bulldoze_mode(false)
				set_bulldoze_road_mode(false)
				BuildManager.cancel_placement()
				var roads = _road_system()
				if roads:
					roads.set_road_mode(false)
					roads.set_road_upgrade_mode(false)
				_set_status("Tool cancelled.")
			get_viewport().set_input_as_handled()
			return
	if event is InputEventMouseButton and event.button_index == MOUSE_BUTTON_LEFT:
		# Ignore synthetic mouse input while a real touch owns the gesture.
		if _has_active_screen_touch():
			return
		if event.pressed:
			pointer_start[-1] = event.position
			pointer_moved[-1] = false
			pointer_hold_elapsed[-1] = 0.0
			pointer_last_position[-1] = event.position
			if _is_road_mode():
				_start_road_stroke(-1, event.position)
		else:
			if BuildManager.is_moving and move_pointer_id == -1:
				var moved_ok := BuildManager.finish_move()
				_set_status("Building moved successfully." if moved_ok else "Invalid location. Building returned to its original location.")
				_restore_camera_focus()
				move_pointer_id = -999
			elif road_stroke_active.has(-1):
				_end_road_stroke(-1)
			else:
				var start: Vector2 = pointer_start.get(-1, event.position)
				var moved := bool(pointer_moved.get(-1, false))
				# In building mode, dragging the placement ghost commits the final
				# green preview on release. Other interactions remain tap-only.
				if BuildManager.is_placing and moved and not placement_rotate_pointer.has(-1):
					_handle_tap(event.position)
				elif start.distance_to(event.position) <= TAP_SLOP and not moved:
					_handle_tap(event.position)
			pointer_start.erase(-1)
			pointer_moved.erase(-1)
			pointer_hold_elapsed.erase(-1)
			pointer_last_position.erase(-1)
			placement_rotate_pointer.erase(-1)
	elif event is InputEventMouseMotion:
		if _has_active_screen_touch():
			return
		if pointer_start.has(-1):
			pointer_last_position[-1] = event.position
		if pointer_start.has(-1) and Vector2(pointer_start[-1]).distance_to(event.position) > TAP_SLOP:
			pointer_moved[-1] = true
		if road_stroke_active.has(-1):
			_continue_road_stroke(-1, event.position)
		elif BuildManager.is_moving and move_pointer_id == -1:
			_update_move_from_screen(event.position)
		elif BuildManager.is_placing:
			_update_ghost(event.position)
	elif event is InputEventScreenTouch:
		if event.pressed:
			# If emulation produced a mouse-down first, discard that duplicate
			# pointer before starting the authoritative touch pointer.
			_clear_emulated_mouse_pointer()
			if pointer_start.size() > 0:
				multi_touch_gesture = true
				_cancel_all_road_strokes()
				for pointer_id in pointer_moved.keys():
					pointer_moved[pointer_id] = true
			pointer_start[event.index] = event.position
			pointer_moved[event.index] = false
			pointer_hold_elapsed[event.index] = 0.0
			pointer_last_position[event.index] = event.position
			if pointer_start.size() == 1 and _is_road_mode():
				_start_road_stroke(event.index, event.position)
		else:
			# OS cancellation is not a confirmed release: discard the edit session.
			if not should_commit_city_touch_release(event):
				if BuildManager.is_moving and move_pointer_id == event.index:
					BuildManager.cancel_move()
					_restore_camera_focus()
					move_pointer_id = -999
					_set_status("Move cancelled. Building returned to its original location.")
				_clear_road_stroke(event.index)
				_clear_touch_pointer_state(event.index)
				# Let CameraController observe the same cancelled release.
				return
			if road_stroke_active.has(event.index):
				_end_road_stroke(event.index)
			elif pointer_start.has(event.index):
				if BuildManager.is_moving and move_pointer_id == event.index:
					var moved_ok := BuildManager.finish_move()
					_set_status("Building moved successfully." if moved_ok else "Invalid location. Building returned to its original location.")
					_restore_camera_focus()
					move_pointer_id = -999
				else:
					var start: Vector2 = pointer_start[event.index]
					var moved := bool(pointer_moved.get(event.index, false))
					if not event.canceled and not multi_touch_gesture and not BuildManager.is_moving:
						if BuildManager.is_placing and moved and not placement_rotate_pointer.has(event.index):
							_handle_tap(event.position, true)
						elif start.distance_to(event.position) <= TAP_SLOP and not moved:
							_handle_tap(event.position, true)
			pointer_start.erase(event.index)
			pointer_moved.erase(event.index)
			pointer_hold_elapsed.erase(event.index)
			pointer_last_position.erase(event.index)
			placement_rotate_pointer.erase(event.index)
			if pointer_start.is_empty():
				multi_touch_gesture = false
	elif event is InputEventScreenDrag:
		if pointer_start.has(event.index):
			pointer_last_position[event.index] = event.position
		if pointer_start.size() > 1:
			multi_touch_gesture = true
			_cancel_all_road_strokes()
			for pointer_id in pointer_moved.keys():
				pointer_moved[pointer_id] = true
			# A two-finger session belongs exclusively to CameraController.
			# Never move a placement ghost or commit an edit from either finger.
			if multi_touch_gesture:
				return
		if pointer_start.has(event.index) and Vector2(pointer_start[event.index]).distance_to(event.position) > TAP_SLOP:
			pointer_moved[event.index] = true
		if road_stroke_active.has(event.index) and pointer_start.size() == 1:
			_continue_road_stroke(event.index, event.position)
		elif BuildManager.is_moving and move_pointer_id == event.index:
			_update_move_from_screen(event.position, true)
		elif BuildManager.is_placing and pointer_start.size() == 1:
			# Touch indices are pointer identities, not a guarantee that the
			# active finger is always index 0 after a prior multi-touch session.
			_update_ghost(event.position, true)

static func should_consume_blocked_world_input(event: InputEvent) -> bool:
	return not (event is InputEventScreenTouch or event is InputEventScreenDrag)

static func should_commit_city_touch_release(event: InputEvent) -> bool:
	return event is InputEventScreenTouch and not event.pressed and not event.canceled

func _clear_touch_pointer_state(pointer_id: int) -> void:
	pointer_start.erase(pointer_id)
	pointer_moved.erase(pointer_id)
	pointer_hold_elapsed.erase(pointer_id)
	pointer_last_position.erase(pointer_id)
	placement_rotate_pointer.erase(pointer_id)
	if pointer_start.is_empty():
		multi_touch_gesture = false

func _notification(what: int) -> void:
	if what != NOTIFICATION_APPLICATION_FOCUS_OUT:
		return
	if BuildManager.is_moving:
		BuildManager.cancel_move()
		_restore_camera_focus()
	move_pointer_id = -999
	pointer_start.clear()
	pointer_moved.clear()
	pointer_hold_elapsed.clear()
	pointer_last_position.clear()
	placement_rotate_pointer.clear()
	_cancel_all_road_strokes()
	multi_touch_gesture = false

func _is_road_mode() -> bool:
	var scene = get_tree().current_scene
	var road_system = scene.get_node_or_null("World/RoadSystem") if scene else null
	return road_system != null and road_system.is_road_mode

func _is_road_upgrade_mode() -> bool:
	var road_system = _road_system()
	return road_system != null and road_system.is_road_upgrade_mode

func set_bulldoze_mode(active: bool) -> void:
	_clear_bulldoze_highlight()
	bulldoze_mode = active
	if active:
		bulldoze_road_mode = false
		BuildManager.cancel_placement()
		var road_system = _road_system()
		if road_system:
			road_system.set_road_mode(false)

func set_bulldoze_road_mode(active: bool) -> void:
	_clear_bulldoze_highlight()
	bulldoze_road_mode = active
	if active:
		bulldoze_mode = false
		BuildManager.cancel_placement()
		var road_system = _road_system()
		if road_system:
			road_system.set_road_mode(false)

func _clear_bulldoze_highlight() -> void:
	if pending_bulldoze_building_id == "":
		return
	var previous = BuildManager.buildings.get(pending_bulldoze_building_id)
	if is_instance_valid(previous) and previous.has_method("set_demolition_highlight"):
		previous.set_demolition_highlight(false)
	pending_bulldoze_building_id = ""

func _handle_bulldoze_cell(grid: Vector2i, road_system = null) -> void:
	var roads = road_system if road_system != null else _road_system()
	if roads != null and roads.has_road(grid):
		_clear_bulldoze_highlight()
		var removed_cells: Array[Vector2i] = roads.remove_straight_road_run(grid) if roads.has_method("remove_straight_road_run") else []
		if not removed_cells.is_empty():
			_set_status("Removed %d road tiles up to the next 90-degree turn. Connected streets beyond the turn were preserved." % removed_cells.size())
		else:
			_set_status("Could not remove this straight road section.")
		return
	if bulldoze_road_mode:
		_clear_bulldoze_highlight()
		_set_status("No road on this tile. Road bulldozer only removes asphalt.")
		return
	if not bulldoze_mode:
		return
	var building = BuildManager.building_at_cell(grid)
	if building == null or not is_instance_valid(building):
		_clear_bulldoze_highlight()
		_set_status("Nothing to demolish on this tile.")
		return
	if pending_bulldoze_building_id != building.building_id:
		_clear_bulldoze_highlight()
		pending_bulldoze_building_id = building.building_id
		if building.has_method("set_demolition_highlight"):
			building.set_demolition_highlight(true)
		_set_status("Building highlighted. Tap the highlighted building again to confirm demolition.")
		return
	var removed_name := str(building.definition.get("name", building.building_type))
	if building.has_method("set_demolition_highlight"):
		building.set_demolition_highlight(false)
	BuildManager.unregister_building(building.building_id)
	building.queue_free()
	pending_bulldoze_building_id = ""
	_set_status("%s demolished. City cells, population, factory slots and services were updated." % removed_name)

func _road_system():
	if not is_inside_tree():
		return null
	var tree := get_tree()
	if tree == null:
		return null
	var scene = tree.current_scene
	return scene.get_node_or_null("World/RoadSystem") if scene else null

func _start_road_stroke(pointer_id: int, screen_position: Vector2) -> void:
	if not pending_road_confirmation.is_empty():
		return
	_clear_road_stroke(pointer_id)
	road_stroke_active[pointer_id] = true
	var empty_route: Array[Vector2i] = []
	road_stroke_cells[pointer_id] = empty_route
	road_stroke_lookup[pointer_id] = {}
	road_stroke_direction[pointer_id] = Vector2i.ZERO
	road_stroke_turn_direction[pointer_id] = Vector2i.ZERO
	road_stroke_run_length[pointer_id] = 0
	road_stroke_pending_direction[pointer_id] = Vector2i.ZERO
	road_stroke_pending_samples[pointer_id] = 0
	var world_position: Variant = _raycast_ground(screen_position)
	if world_position == null:
		_set_status("Tap or drag on the ground to preview a road route.")
		return
	var cell: Vector2i = BuildManager.world_to_grid(world_position)
	var road_system = _road_system()
	if road_system == null:
		_set_status("Road system is unavailable.")
		return
	# Perspective projection can map a finger touching the wide Gateway asphalt
	# to an adjacent grid cell. Snap the stroke origin to the nearest connected
	# logical road cell only when the touch is physically on that road corridor.
	if not road_system.has_road(cell):
		var connected_roads: Dictionary = road_system.get_gateway_connected_roads()
		var nearest_cell := cell
		var nearest_distance := INF
		for connected_variant in connected_roads.keys():
			var connected_cell: Vector2i = connected_variant
			var road_center: Vector3 = BuildManager.grid_to_world(connected_cell)
			var distance := Vector2(world_position.x, world_position.z).distance_to(Vector2(road_center.x, road_center.z))
			if distance < nearest_distance:
				nearest_distance = distance
				nearest_cell = connected_cell
		if nearest_distance <= 5.0:
			cell = nearest_cell
	road_stroke_last_cell[pointer_id] = cell
	road_stroke_start_cell[pointer_id] = cell
	road_stroke_start_has_road[pointer_id] = road_system.has_road(cell)
	if road_system.has_road(cell):
		_set_status("Drag from this connected road to preview a straight extension.")
		return
	var candidate: Array[Vector2i] = [cell]
	var error: String = road_system.get_road_path_placement_error(candidate)
	if error.is_empty():
		road_stroke_cells[pointer_id] = candidate
		road_stroke_lookup[pointer_id][cell] = true
		road_system.update_road_preview(candidate, true)
		_set_status("Preview: 1 free road tile. Release to build.")
	else:
		road_system.update_road_preview(candidate, false)
		_set_status(error)

func _cardinal_direction_from_delta(delta: Vector2i) -> Vector2i:
	if delta == Vector2i.ZERO:
		return Vector2i.ZERO
	if absi(delta.x) >= absi(delta.y):
		return Vector2i(1 if delta.x > 0 else -1, 0)
	return Vector2i(0, 1 if delta.y > 0 else -1)

# Resolve a grid-snapped route with one deliberate 90-degree turn.
# The first axis locks after the initial movement; a perpendicular turn is
# accepted only after a two-cell straight lead-in, filtering finger jitter.
# Backward-compatible straight resolver retained for existing gameplay tests
# and any callers that intentionally require a single straight segment.
static func resolve_straight_road_stroke(start_cell: Vector2i, target_cell: Vector2i, locked_direction: Vector2i) -> Dictionary:
	var delta := target_cell - start_cell
	var direction := locked_direction
	if direction == Vector2i.ZERO:
		if delta == Vector2i.ZERO:
			return {"direction": Vector2i.ZERO, "distance": 0, "endpoint": start_cell}
		if absi(delta.x) >= absi(delta.y):
			direction = Vector2i(1 if delta.x > 0 else -1, 0)
		else:
			direction = Vector2i(0, 1 if delta.y > 0 else -1)
	var distance := maxi(0, delta.x * direction.x + delta.y * direction.y)
	return {"direction": direction, "distance": distance, "endpoint": start_cell + direction * distance}

static func resolve_orthogonal_road_stroke(start_cell: Vector2i, target_cell: Vector2i, locked_direction: Vector2i, locked_turn_direction: Vector2i) -> Dictionary:
	var delta := target_cell - start_cell
	var direction := locked_direction
	if direction == Vector2i.ZERO:
		if delta == Vector2i.ZERO:
			return {"direction": Vector2i.ZERO, "distance": 0, "turn_direction": Vector2i.ZERO, "turn_distance": 0, "corner": start_cell, "endpoint": start_cell}
		if absi(delta.x) >= absi(delta.y):
			direction = Vector2i(1 if delta.x > 0 else -1, 0)
		else:
			direction = Vector2i(0, 1 if delta.y > 0 else -1)
	var distance := maxi(0, delta.x * direction.x + delta.y * direction.y)
	var perpendicular := Vector2i(-direction.y, direction.x)
	var perpendicular_distance := delta.x * perpendicular.x + delta.y * perpendicular.y
	var turn_direction := locked_turn_direction
	if turn_direction == Vector2i.ZERO and distance >= 2 and absi(perpendicular_distance) >= 2:
		turn_direction = perpendicular * (1 if perpendicular_distance > 0 else -1)
	var turn_distance := 0
	if turn_direction != Vector2i.ZERO:
		turn_distance = maxi(0, delta.x * turn_direction.x + delta.y * turn_direction.y)
	var corner := start_cell + direction * distance
	var endpoint := corner + turn_direction * turn_distance
	return {
		"direction": direction,
		"distance": distance,
		"turn_direction": turn_direction,
		"turn_distance": turn_distance,
		"corner": corner,
		"endpoint": endpoint
	}

func _continue_road_stroke(pointer_id: int, screen_position: Vector2) -> void:
	var world_position: Variant = _raycast_ground(screen_position)
	if world_position == null or not road_stroke_start_cell.has(pointer_id):
		return
	var target_cell: Vector2i = BuildManager.world_to_grid(world_position)
	var start_cell: Vector2i = road_stroke_start_cell[pointer_id]
	var direction: Vector2i = road_stroke_direction.get(pointer_id, Vector2i.ZERO)
	var turn_direction: Vector2i = road_stroke_turn_direction.get(pointer_id, Vector2i.ZERO)
	var stroke_result := resolve_orthogonal_road_stroke(start_cell, target_cell, direction, turn_direction)
	direction = stroke_result.direction
	if direction == Vector2i.ZERO:
		return
	turn_direction = stroke_result.turn_direction
	road_stroke_direction[pointer_id] = direction
	road_stroke_turn_direction[pointer_id] = turn_direction
	var distance := int(stroke_result.distance)
	var turn_distance := int(stroke_result.turn_distance)
	var road_system = _road_system()
	if road_system == null:
		return
	var route: Array[Vector2i] = []
	var route_lookup: Dictionary = {}
	var starts_on_existing_road := bool(road_stroke_start_has_road.get(pointer_id, false))
	if distance > 0:
		if not starts_on_existing_road:
			route.append(start_cell)
			route_lookup[start_cell] = true
		for step in range(1, distance + 1):
			var cell: Vector2i = start_cell + direction * step
			if not road_system.has_road(cell):
				route.append(cell)
				route_lookup[cell] = true
	for step in range(1, turn_distance + 1):
		var turn_cell: Vector2i = stroke_result.corner + turn_direction * step
		if not road_system.has_road(turn_cell):
			route.append(turn_cell)
			route_lookup[turn_cell] = true
	if route.is_empty():
		road_stroke_cells[pointer_id] = route
		road_stroke_lookup[pointer_id] = route_lookup
		road_stroke_last_cell[pointer_id] = start_cell
		road_system.clear_road_preview()
		_set_status("Road preview cancelled at its starting point.")
		return
	var error: String = road_system.get_road_path_placement_error(route)
	road_stroke_cells[pointer_id] = route
	road_stroke_lookup[pointer_id] = route_lookup
	road_stroke_last_cell[pointer_id] = stroke_result.endpoint
	road_stroke_run_length[pointer_id] = distance + turn_distance
	road_system.update_road_preview(route, error.is_empty())
	if error.is_empty():
		_set_status("Preview: %d snapped road tiles%s. Release to build." % [route.size(), " with a 90-degree turn" if turn_distance > 0 else ""])
	else:
		_set_status(error)

func _grid_line(start_cell: Vector2i, finish_cell: Vector2i) -> Array[Vector2i]:
	# The road graph is cardinal; never generate diagonal-only contacts.
	var cells: Array[Vector2i] = []
	var cursor := start_cell
	var step_x := 1 if finish_cell.x > cursor.x else -1
	while cursor.x != finish_cell.x:
		cursor.x += step_x
		cells.append(cursor)
	var step_y := 1 if finish_cell.y > cursor.y else -1
	while cursor.y != finish_cell.y:
		cursor.y += step_y
		cells.append(cursor)
	return cells

static func should_commit_road_stroke(route: Array[Vector2i]) -> bool:
	# A valid tap starts with one preview cell and must place it on release.
	# A stroke that begins on an existing road remains empty until the finger
	# moves into a new cell, so an empty route is still a safe no-op.
	return not route.is_empty()

func _end_road_stroke(pointer_id: int) -> void:
	var route: Array[Vector2i] = []
	for saved_cell in road_stroke_cells.get(pointer_id, []):
		route.append(saved_cell)
	_clear_road_stroke(pointer_id)
	if not should_commit_road_stroke(route):
		return
	_show_road_confirmation(route)

func _show_road_confirmation(route: Array[Vector2i]) -> void:
	var roads = _road_system()
	if roads == null:
		return
	var error: String = roads.get_road_path_placement_error(route)
	if not error.is_empty():
		_set_status(error)
		return
	pending_road_confirmation = route.duplicate()
	roads.update_road_preview(pending_road_confirmation, true)
	if is_instance_valid(road_confirmation_layer):
		road_confirmation_layer.queue_free()
	road_confirmation_layer = CanvasLayer.new()
	road_confirmation_layer.name = "RoadConfirmationLayer"
	road_confirmation_layer.layer = 125
	add_child(road_confirmation_layer)
	road_confirmation_panel = PanelContainer.new()
	road_confirmation_panel.name = "RoadConfirmationPanel"
	road_confirmation_panel.mouse_filter = Control.MOUSE_FILTER_STOP
	var style := StyleBoxFlat.new()
	style.bg_color = Color(0.06, 0.13, 0.18, 0.96)
	style.border_color = Color(0.72, 0.84, 0.91, 0.95)
	style.set_border_width_all(2)
	style.set_corner_radius_all(12)
	style.content_margin_left = 10.0
	style.content_margin_right = 10.0
	style.content_margin_top = 8.0
	style.content_margin_bottom = 8.0
	road_confirmation_panel.add_theme_stylebox_override("panel", style)
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 8)
	road_confirmation_panel.add_child(row)
	var confirm := Button.new()
	confirm.name = "ConfirmRoadButton"
	confirm.text = "✓  Confirm"
	confirm.custom_minimum_size = Vector2(118, 48)
	confirm.pressed.connect(_confirm_pending_road)
	row.add_child(confirm)
	var cancel := Button.new()
	cancel.name = "CancelRoadButton"
	cancel.text = "✕  Cancel"
	cancel.custom_minimum_size = Vector2(104, 48)
	cancel.pressed.connect(_cancel_pending_road)
	row.add_child(cancel)
	road_confirmation_layer.add_child(road_confirmation_panel)
	var middle_cell: Vector2i = pending_road_confirmation[int(pending_road_confirmation.size() / 2)]
	var camera_now := get_viewport().get_camera_3d()
	var screen_anchor := get_viewport().get_visible_rect().size * 0.5
	if camera_now != null:
		var world_anchor: Vector3 = BuildManager.grid_to_world(middle_cell) + Vector3(0.0, 0.25, 0.0)
		if not camera_now.is_position_behind(world_anchor):
			screen_anchor = camera_now.unproject_position(world_anchor)
	road_confirmation_panel.position = Vector2(
		clampf(screen_anchor.x - 110.0, 8.0, get_viewport().get_visible_rect().size.x - 230.0),
		clampf(screen_anchor.y + 24.0, 8.0, get_viewport().get_visible_rect().size.y - 72.0)
	)
	_set_status("Road preview: %d tiles. Confirm to save this asphalt, or Cancel to discard it." % pending_road_confirmation.size())

func _confirm_pending_road() -> void:
	if pending_road_confirmation.is_empty():
		return
	var route := pending_road_confirmation.duplicate()
	pending_road_confirmation.clear()
	var roads = _road_system()
	if roads != null:
		roads.clear_road_preview()
	if is_instance_valid(road_confirmation_layer):
		road_confirmation_layer.queue_free()
	road_confirmation_layer = null
	road_confirmation_panel = null
	_commit_road_path(route)

func _cancel_pending_road() -> void:
	pending_road_confirmation.clear()
	var roads = _road_system()
	if roads != null:
		roads.clear_road_preview()
	if is_instance_valid(road_confirmation_layer):
		road_confirmation_layer.queue_free()
	road_confirmation_layer = null
	road_confirmation_panel = null
	_set_status("Road preview cancelled. No asphalt was saved.")

func _show_road_upgrade_confirmation(selected_cell: Vector2i, road_system: Node) -> void:
	var run: Array[Vector2i] = road_system.get_straight_road_run(selected_cell)
	if run.is_empty():
		var message := "Select a straight road section. Intersections and bends are protected junctions."
		if not road_system.has_road(selected_cell):
			message = "Tap an existing asphalt road to select its straight section."
		_set_status(message)
		return
	var quote: Dictionary = road_system.get_road_run_upgrade_quote(run)
	if not bool(quote.get("success", false)):
		var reason := str(quote.get("error", "This road section cannot be upgraded."))
		var next_step := "Reach the required City Level, or earn more Simoleons/SimCash and try again."
		_show_action_advisor("Road upgrade", reason, next_step)
		return
	_cancel_pending_road_upgrade()
	pending_road_upgrade = run.duplicate()
	pending_road_upgrade_currency = str(quote.get("currency", "simoleons"))
	road_system.show_road_upgrade_selection(pending_road_upgrade, true)

	road_upgrade_confirmation_layer = CanvasLayer.new()
	road_upgrade_confirmation_layer.name = "RoadUpgradeConfirmationLayer"
	road_upgrade_confirmation_layer.layer = 126
	add_child(road_upgrade_confirmation_layer)
	var backdrop := ColorRect.new()
	backdrop.name = "RoadUpgradeBackdrop"
	backdrop.color = Color(0.015, 0.035, 0.055, 0.72)
	backdrop.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	backdrop.mouse_filter = Control.MOUSE_FILTER_STOP
	road_upgrade_confirmation_layer.add_child(backdrop)
	var center := CenterContainer.new()
	center.name = "RoadUpgradeCenter"
	center.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	center.mouse_filter = Control.MOUSE_FILTER_STOP
	backdrop.add_child(center)
	road_upgrade_confirmation_panel = PanelContainer.new()
	road_upgrade_confirmation_panel.name = "RoadUpgradeConfirmationPanel"
	road_upgrade_confirmation_panel.custom_minimum_size = Vector2(minf(500.0, get_viewport().get_visible_rect().size.x - 28.0), 0.0)
	var panel_style := StyleBoxFlat.new()
	panel_style.bg_color = Color(0.93, 0.96, 0.98, 0.99)
	panel_style.border_color = Color(0.36, 0.65, 0.78, 1.0)
	panel_style.set_border_width_all(2)
	panel_style.set_corner_radius_all(16)
	panel_style.content_margin_left = 20.0
	panel_style.content_margin_right = 20.0
	panel_style.content_margin_top = 18.0
	panel_style.content_margin_bottom = 18.0
	road_upgrade_confirmation_panel.add_theme_stylebox_override("panel", panel_style)
	center.add_child(road_upgrade_confirmation_panel)
	var content := VBoxContainer.new()
	content.name = "RoadUpgradeContent"
	content.add_theme_constant_override("separation", 10)
	road_upgrade_confirmation_panel.add_child(content)
	var heading := Label.new()
	heading.text = "UPGRADE ROAD SECTION"
	heading.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	heading.add_theme_color_override("font_color", Color("#17384A"))
	heading.add_theme_font_size_override("font_size", 21)
	content.add_child(heading)
	var levels := Label.new()
	levels.name = "RoadUpgradeLevels"
	var from_min := int(quote.get("from_level_min", 1))
	var from_max := int(quote.get("from_level_max", from_min))
	var to_min := int(quote.get("to_level_min", 2))
	var to_max := int(quote.get("to_level_max", to_min))
	var level_text := "Level %d → %d" % [from_min, to_min] if from_min == from_max and to_min == to_max else "Mixed levels → next level for each tile"
	levels.text = "%d connected road tiles  ·  %s" % [int(quote.get("tile_count", run.size())), level_text]
	levels.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	levels.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	levels.add_theme_color_override("font_color", Color("#344F60"))
	levels.add_theme_font_size_override("font_size", 16)
	content.add_child(levels)
	var benefits := Label.new()
	benefits.name = "RoadUpgradeBenefits"
	benefits.text = road_system.get_road_level_benefits(to_max)
	benefits.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	benefits.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	benefits.add_theme_color_override("font_color", Color("#36586A"))
	benefits.add_theme_font_size_override("font_size", 14)
	content.add_child(benefits)
	var price := Label.new()
	price.name = "RoadUpgradePrice"
	var currency_label := "Simoleons" if pending_road_upgrade_currency == "simoleons" else "SimCash"
	price.text = "Total cost: %s %s" % [String.num_int64(int(quote.get("amount", 0))), currency_label]
	price.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	price.add_theme_color_override("font_color", Color("#17384A"))
	price.add_theme_font_size_override("font_size", 19)
	content.add_child(price)
	var note := Label.new()
	note.text = "Road width and sidewalks remain unchanged; this upgrade improves traffic capacity and road markings."
	note.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	note.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	note.add_theme_color_override("font_color", Color("#526A78"))
	note.add_theme_font_size_override("font_size", 12)
	content.add_child(note)
	var actions := HBoxContainer.new()
	actions.alignment = BoxContainer.ALIGNMENT_CENTER
	actions.add_theme_constant_override("separation", 12)
	content.add_child(actions)
	var confirm := Button.new()
	confirm.name = "ConfirmRoadUpgradeButton"
	confirm.text = "✓  Confirm"
	confirm.custom_minimum_size = Vector2(150.0, 48.0)
	confirm.pressed.connect(_confirm_pending_road_upgrade)
	actions.add_child(confirm)
	var cancel := Button.new()
	cancel.name = "CancelRoadUpgradeButton"
	cancel.text = "✕  Cancel"
	cancel.custom_minimum_size = Vector2(130.0, 48.0)
	cancel.pressed.connect(_cancel_pending_road_upgrade)
	actions.add_child(cancel)
	_set_status("Road section selected: %d tiles. Confirm to upgrade the whole straight section, or Cancel." % run.size())


func _confirm_pending_road_upgrade() -> void:
	if pending_road_upgrade.is_empty():
		return
	var roads := _road_system()
	if roads == null:
		_cancel_pending_road_upgrade()
		_set_status("Road system is unavailable. No payment was taken.")
		return
	var result: Dictionary = roads.upgrade_road_run(pending_road_upgrade, pending_road_upgrade_currency)
	if not bool(result.get("success", false)):
		var reason := str(result.get("error", "Road upgrade failed."))
		_cancel_pending_road_upgrade()
		_show_action_advisor("Road upgrade", reason, "Select the road section again and review the current price.")
		return
	var count := int(result.get("tile_count", 0))
	var level := int(result.get("to_level_max", 1))
	_cancel_pending_road_upgrade()
	_set_status("Upgraded %d road tiles to %s." % [count, roads.get_road_level_name(level)])


func _cancel_pending_road_upgrade() -> void:
	pending_road_upgrade.clear()
	pending_road_upgrade_currency = ""
	var roads := _road_system()
	if roads != null:
		roads.clear_road_preview()
	if is_instance_valid(road_upgrade_confirmation_layer):
		road_upgrade_confirmation_layer.queue_free()
	road_upgrade_confirmation_layer = null
	road_upgrade_confirmation_panel = null


func _clear_road_stroke(pointer_id: int) -> void:
	if is_inside_tree():
		var roads = _road_system()
		if roads != null:
			roads.clear_road_preview()
	road_stroke_active.erase(pointer_id)
	road_stroke_last_cell.erase(pointer_id)
	road_stroke_start_cell.erase(pointer_id)
	road_stroke_start_has_road.erase(pointer_id)
	road_stroke_cells.erase(pointer_id)
	road_stroke_lookup.erase(pointer_id)
	road_stroke_direction.erase(pointer_id)
	road_stroke_turn_direction.erase(pointer_id)
	road_stroke_run_length.erase(pointer_id)
	road_stroke_pending_direction.erase(pointer_id)
	road_stroke_pending_samples.erase(pointer_id)

func _commit_road_path(route: Array[Vector2i]) -> void:
	var roads = _road_system()
	if roads == null:
		_set_status("Road system is unavailable.")
		return
	var error: String = roads.get_road_path_placement_error(route)
	if not error.is_empty():
		_set_status(error)
	elif roads.place_road_path(route):
		_set_status("Built %d connected road tiles." % route.size())
	else:
		_set_status("Road construction could not be completed.")

func _cancel_all_road_strokes() -> void:
	if not pending_road_confirmation.is_empty():
		_cancel_pending_road()
	if not pending_road_upgrade.is_empty():
		_cancel_pending_road_upgrade()
	var roads = _road_system()
	if roads != null:
		roads.clear_road_preview()
	road_stroke_active.clear()
	road_stroke_last_cell.clear()
	road_stroke_start_cell.clear()
	road_stroke_start_has_road.clear()
	road_stroke_cells.clear()
	road_stroke_lookup.clear()
	road_stroke_direction.clear()
	road_stroke_turn_direction.clear()
	road_stroke_run_length.clear()
	road_stroke_pending_direction.clear()
	road_stroke_pending_samples.clear()

func _handle_tap(screen_position: Vector2, touch_input: bool = false) -> void:
	if not pending_road_confirmation.is_empty():
		return
	var placement_screen_position := _placement_screen_position(screen_position, touch_input) if touch_input and BuildManager.is_placing else screen_position
	var world_position: Variant = _raycast_ground(placement_screen_position)
	# Normal city inspection must test the visible building volume first.
	# Projecting a facade tap onto the ground can land behind the building,
	# selecting an adjacent plot or nothing at all in the oblique camera view.
	if not bulldoze_mode and not bulldoze_road_mode and not BuildManager.is_placing and not _is_road_mode() and not _is_road_upgrade_mode():
		var visible_building := _visible_building_for_tap(screen_position)
		if visible_building != null:
			_try_interact_with_building(visible_building)
			return
	if world_position == null:
		return
	var road_system = _road_system()
	var cell: Vector2i = BuildManager.world_to_grid(world_position)
	if bulldoze_mode or bulldoze_road_mode:
		_handle_bulldoze_cell(cell, road_system)
		return
	if road_system and road_system.is_road_upgrade_mode:
		_show_road_upgrade_confirmation(cell, road_system)
		return
	if road_system and road_system.is_road_mode:
		if road_system.place_road(cell):
			_set_status("Road placed free. Tap an adjacent tile to continue.")
		else:
			_set_status(road_system.get_road_placement_error(cell))
		return
	if BuildManager.is_placing:
		var footprint := BuildManager.get_selected_size()
		var origin := _smart_snapped_placement_origin(world_position, footprint)
		var ghost = get_tree().current_scene.get_node_or_null("GhostPreview")
		if ghost:
			ghost.show_at_world_origin(origin, footprint, BuildManager.can_place_at_world(origin), BuildManager.building_types.get(BuildManager.selected_building_type, {}), float(BuildManager.placement_rotation_quarters) * PI * 0.5)
		if BuildManager.place_building_at_world_origin(origin):
			HapticsManager.pulse_for("place")
			_set_status("Construction started. Tap another green plot to build again.")
			if ghost:
				if ghost.has_method("play_placement_confirmation"):
					ghost.call("play_placement_confirmation")
				ghost.hide_ghost()
		else:
			_set_status("Cannot build here: use an empty plot beside a road. Red preview means blocked or not connected.")
		return
	if _try_open_land_expansion_for_cell(cell):
		return
	_try_interact(world_position)


func _try_open_land_expansion_for_cell(cell: Vector2i) -> bool:
	var tile := LandExpansionManager.get_tile_for_cell(cell)
	if LandExpansionManager.is_tile_owned(tile):
		return false
	var tile_state := LandExpansionManager.get_tile_state(tile)
	if tile_state != "available" and tile_state != "level_locked":
		return false
	var scene := get_tree().current_scene
	var hud := scene.get_node_or_null("HUD") if is_instance_valid(scene) else null
	if not is_instance_valid(hud) or not hud.has_method("open_land_expansion_for_tile"):
		return false
	hud.call("open_land_expansion_for_tile", tile)
	_set_status("Land plot selected. Review the three Dozer parts to claim this expansion.")
	return true


func _visible_building_for_tap(screen_position: Vector2) -> Building:
	var building := _building_at_screen(screen_position)
	return building if building != null and is_instance_valid(building) else null

func _set_status(message: String) -> void:
	var label = get_tree().current_scene.get_node_or_null("HUD/StatusLabel")
	if label:
		label.text = message

func _show_action_advisor(item_title: String, reason: String, next_step: String) -> void:
	_set_status(reason)
	var scene := get_tree().current_scene
	var hud = scene.get_node_or_null("HUD") if scene else null
	if is_instance_valid(hud) and hud.has_method("_show_unlock_advisor"):
		hud.call("_show_unlock_advisor", item_title, reason, next_step)

func _update_ghost(screen_position: Vector2, touch_input: bool = false) -> void:
	var world_position: Variant = _raycast_ground(_placement_screen_position(screen_position, touch_input))
	var ghost = get_tree().current_scene.get_node_or_null("GhostPreview")
	if ghost == null or not BuildManager.is_placing:
		return
	if world_position == null:
		# Never leave a stale green preview visible when the pointer leaves valid terrain.
		if ghost.has_method("set_placement_valid"):
			ghost.call("set_placement_valid", false)
		_publish_drag_preview_acceptance_state(ghost, false)
		return
	var footprint := BuildManager.get_selected_size()
	var raw_origin := PlacementGeometry.quantize_world_origin(PlacementGeometry.world_to_footprint_origin(world_position, footprint))
	var snap_data := _smart_snap_data(raw_origin, footprint)
	var origin: Vector2 = snap_data.get("origin", raw_origin)
	var definition: Dictionary = BuildManager.building_types.get(BuildManager.selected_building_type, {})
	var rotation_y := float(BuildManager.placement_rotation_quarters) * PI * 0.5
	var placement_valid := BuildManager.can_place_at_world(origin)
	ghost.show_at_world_origin(origin, footprint, placement_valid, definition, rotation_y)
	_publish_drag_preview_acceptance_state(ghost, placement_valid)
	if ghost.has_method("set_smart_guides"):
		ghost.call("set_smart_guides", snap_data)

func _smart_snapped_placement_origin(world_position: Vector3, footprint: Vector2i) -> Vector2:
	var raw_origin := PlacementGeometry.quantize_world_origin(PlacementGeometry.world_to_footprint_origin(world_position, footprint))
	var snap_data := _smart_snap_data(raw_origin, footprint)
	return PlacementGeometry.quantize_world_origin(snap_data.get("origin", raw_origin))

func _on_placement_snap_cache_invalidated(_unused = null) -> void:
	_placement_snap_cache_dirty = true

func _smart_snap_data(origin: Vector2, footprint: Vector2i, ignored_building: Node = null) -> Dictionary:
	var snap_rects: Array[Rect2]
	if ignored_building != null:
		# The moving building remains in BuildManager.buildings while its occupancy is cleared.
		# Exclude it from this transient list to prevent self-snapping.
		snap_rects = PlacementSnapping.rects_for_buildings(BuildManager.buildings, ignored_building)
		var road_system = _road_system()
		if road_system != null and road_system.has_method("get_road_surface_rects_for_placement"):
			snap_rects.append_array(road_system.call("get_road_surface_rects_for_placement"))
	else:
		if _placement_snap_cache_dirty:
			_placement_snap_rects = PlacementSnapping.rects_for_buildings(BuildManager.buildings)
			var road_system = _road_system()
			if road_system != null and road_system.has_method("get_road_surface_rects_for_placement"):
				_placement_snap_rects.append_array(road_system.call("get_road_surface_rects_for_placement"))
			_placement_snap_cache_dirty = false
		snap_rects = _placement_snap_rects
	return PlacementSnapping.snap_origin_to_rects(PlacementGeometry.quantize_world_origin(origin), footprint, snap_rects, 0.18)

static func touch_preview_vertical_offset(viewport_height: float, pointer_y: float) -> float:
	return minf(clampf(viewport_height * 0.12, 64.0, 112.0), maxf(0.0, pointer_y - 8.0))

func _placement_screen_position(screen_position: Vector2, touch_input: bool) -> Vector2:
	if not touch_input:
		return screen_position
	var offset := touch_preview_vertical_offset(get_viewport().get_visible_rect().size.y, screen_position.y)
	return Vector2(screen_position.x, maxf(0.0, screen_position.y - offset))

func _raycast_ground(screen_position: Vector2) -> Variant:
	_refresh_camera_reference()
	if camera == null:
		return null
	var ray_origin: Vector3 = camera.project_ray_origin(screen_position)
	var ray_direction: Vector3 = camera.project_ray_normal(screen_position)
	if absf(ray_direction.y) < 0.0001:
		return null
	var distance: float = -ray_origin.y / ray_direction.y
	if distance < 0.0:
		return null
	var hit: Vector3 = ray_origin + ray_direction * distance
	# Land expansion spans the full authored terrain, not only the 80 m starter core.
	# Keep world taps available across the buildable inland map while rejecting ocean/outside hits.
	if hit.x < LandExpansionManager.TERRAIN_LEFT - BuildManager.GRID_SIZE or hit.x > LandExpansionManager.COASTLINE_BASE_X + 24.0 or absf(hit.z) > LandExpansionManager.TERRAIN_HALF_DEPTH + BuildManager.GRID_SIZE:
		return null
	return hit

func _try_interact(world_position: Vector3) -> void:
	var grid: Vector2i = BuildManager.world_to_grid(world_position)
	var building = BuildManager.building_at_cell(grid)
	if building == null or not is_instance_valid(building):
		return
	_try_interact_with_building(building)

func _try_interact_with_building(building: Building) -> void:
	if building == null or not is_instance_valid(building):
		return
	if building.status != "completed":
		var construction_hud := get_tree().current_scene.get_node_or_null("HUD")
		if construction_hud and construction_hud.has_method("open_construction_cancel_panel"):
			construction_hud.open_construction_cancel_panel(building)
		else:
			_set_status("Still under construction…")
		return

	var category := str(building.definition.get("category", ""))

	var trade_role := str(building.definition.get("trade_role", ""))
	if trade_role != "":
		var trade_hud := get_tree().current_scene.get_node_or_null("HUD")
		if trade_hud and trade_hud.has_method("open_trade_panel"):
			trade_hud.open_trade_panel(trade_role)
			_focus_camera_on_building(building)
		return

	# Residential buildings open a full upgrade-plan panel. The city-wide
	# dashboard remains available so the player never needs to inspect homes one by one.
	if category == "residential":
		var residential_hud := get_tree().current_scene.get_node_or_null("HUD")
		if residential_hud and residential_hud.has_method("open_residential_panel"):
			residential_hud.open_residential_panel(building)
		else:
			_set_status(building.get_info())
		return

	# Production buildings open an explicit item/collect panel.
	if category in ["industrial", "commercial"]:
		var production_hud := get_tree().current_scene.get_node_or_null("HUD")
		if production_hud and production_hud.has_method("open_production_panel"):
			production_hud.open_production_panel(building)
		else:
			_set_status(building.get_info())
		return

	# Service and park buildings expose the new non-residential upgrade flow.
	if category in ["service", "park"]:
		var upgrade_hud := get_tree().current_scene.get_node_or_null("HUD")
		if upgrade_hud and upgrade_hud.has_method("open_building_upgrade_panel"):
			upgrade_hud.open_building_upgrade_panel(building)
		else:
			_set_status(building.get_info())
		return

	_set_status(building.get_info())