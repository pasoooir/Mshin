extends Node3D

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
var multi_touch_gesture: bool = false
var road_stroke_active: Dictionary = {}
var road_stroke_last_cell: Dictionary = {}
var road_stroke_cells: Dictionary = {}
var road_stroke_lookup: Dictionary = {}
var road_stroke_direction: Dictionary = {}
var road_stroke_run_length: Dictionary = {}
var road_stroke_pending_direction: Dictionary = {}
var road_stroke_pending_samples: Dictionary = {}
var bulldoze_mode: bool = false
var bulldoze_road_mode: bool = false
var pending_bulldoze_building_id: String = ""

func _ready() -> void:
	_refresh_camera_reference()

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
				_update_ghost(last_position)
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
		move_pointer_id = int(pointer_id)
		pointer_moved[pointer_id] = true
		_set_status("Move mode: drag the highlighted building to a green valid plot. Release to place or press X to cancel.")
	else:
		_set_status("This building cannot be moved right now.")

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

func _update_move_from_screen(screen_position: Vector2) -> void:
	if not BuildManager.is_moving:
		return
	var world_position: Variant = _raycast_ground(screen_position)
	if world_position == null:
		BuildManager.invalidate_move_preview()
		_set_status("Invalid location — move back onto the map or press X to cancel.")
		return
	# The finger tracks the building centre; convert it to the footprint anchor.
	var target_anchor := _move_anchor_from_world(world_position)
	var valid := BuildManager.preview_move_at(target_anchor)
	_set_status("Valid location — release to move." if valid else "Invalid location — move to a green plot or press X to cancel.")

func _move_anchor_from_world(world_position: Vector3) -> Vector2i:
	if not BuildManager.is_moving or not is_instance_valid(BuildManager.moving_building):
		return BuildManager.world_to_grid(world_position)
	var footprint: Vector2i = BuildManager.moving_building.definition.get("size", Vector2i(2, 2))
	var anchor_offset := Vector3((footprint.x - 1) * BuildManager.GRID_SIZE * 0.5, 0.0, (footprint.y - 1) * BuildManager.GRID_SIZE * 0.5)
	return BuildManager.world_to_grid(world_position - anchor_offset)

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
				var anchor_world: Vector3 = ghost.global_position - Vector3((previous_size.x - 1) * BuildManager.GRID_SIZE * 0.5, 0.95, (previous_size.y - 1) * BuildManager.GRID_SIZE * 0.5)
				var grid: Vector2i = BuildManager.world_to_grid(anchor_world)
				ghost.show_at(BuildManager.grid_to_world(grid), BuildManager.get_selected_size(), BuildManager.can_place_at(grid, BuildManager.selected_building_type, BuildManager.placement_rotation_quarters), BuildManager.building_types.get(BuildManager.selected_building_type, {}), float(BuildManager.placement_rotation_quarters) * PI * 0.5)
			_set_status("Building rotated 90 degrees.")
		get_viewport().set_input_as_handled()
		return
	if event is InputEventKey and event.pressed and not event.echo and event.keycode == KEY_X:
		if BuildManager.is_moving:
			BuildManager.cancel_move()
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
					move_pointer_id = -999
				else:
					var start: Vector2 = pointer_start[event.index]
					var moved := bool(pointer_moved.get(event.index, false))
					if not event.canceled and not multi_touch_gesture and not BuildManager.is_moving:
						if BuildManager.is_placing and moved and not placement_rotate_pointer.has(event.index):
							_handle_tap(event.position)
						elif start.distance_to(event.position) <= TAP_SLOP and not moved:
							_handle_tap(event.position)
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
			_update_move_from_screen(event.position)
		elif BuildManager.is_placing and pointer_start.size() == 1:
			# Touch indices are pointer identities, not a guarantee that the
			# active finger is always index 0 after a prior multi-touch session.
			_update_ghost(event.position)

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
		if roads.remove_road(grid):
			_set_status("Road tile removed. Buildings and the rest of the road network were left untouched.")
		else:
			_set_status("Could not remove this road tile.")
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
	_clear_road_stroke(pointer_id)
	road_stroke_active[pointer_id] = true
	var empty_route: Array[Vector2i] = []
	road_stroke_cells[pointer_id] = empty_route
	road_stroke_lookup[pointer_id] = {}
	road_stroke_direction[pointer_id] = Vector2i.ZERO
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
	road_stroke_last_cell[pointer_id] = cell
	if road_system.has_road(cell):
		_set_status("Drag from this connected road to preview an extension.")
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

func _minimum_road_segment_cells() -> int:
	# One road tile is the smallest paving increment (half the width of the
	# standard 2-cell residential frontage). Allow a turn after one tile so
	# short driveways and compact city intersections are easy to draw.
	return 1

func _cardinal_direction_from_delta(delta: Vector2i) -> Vector2i:
	if delta == Vector2i.ZERO:
		return Vector2i.ZERO
	if absi(delta.x) >= absi(delta.y):
		return Vector2i(1 if delta.x > 0 else -1, 0)
	return Vector2i(0, 1 if delta.y > 0 else -1)

static func resolve_road_direction_sample(current_direction: Vector2i, requested_direction: Vector2i, pending_direction: Vector2i, pending_samples: int, run_length: int, minimum_segment: int = 1) -> Dictionary:
	if requested_direction == Vector2i.ZERO:
		return {"accepted": false, "direction": current_direction, "pending_direction": pending_direction, "pending_samples": pending_samples}
	if current_direction == Vector2i.ZERO:
		return {"accepted": true, "direction": requested_direction, "pending_direction": Vector2i.ZERO, "pending_samples": 0}
	if requested_direction == current_direction:
		return {"accepted": true, "direction": current_direction, "pending_direction": Vector2i.ZERO, "pending_samples": 0}
	if run_length < minimum_segment:
		return {"accepted": false, "direction": current_direction, "pending_direction": pending_direction, "pending_samples": pending_samples}
	var next_samples := pending_samples + 1 if pending_direction == requested_direction else 1
	if next_samples < 2:
		return {"accepted": false, "direction": current_direction, "pending_direction": requested_direction, "pending_samples": next_samples}
	return {"accepted": true, "direction": requested_direction, "pending_direction": Vector2i.ZERO, "pending_samples": 0}

func _continue_road_stroke(pointer_id: int, screen_position: Vector2) -> void:
	var world_position: Variant = _raycast_ground(screen_position)
	if world_position == null or not road_stroke_last_cell.has(pointer_id):
		return
	var target_cell: Vector2i = BuildManager.world_to_grid(world_position)
	var last_cell: Vector2i = road_stroke_last_cell[pointer_id]
	var target_delta := target_cell - last_cell
	if target_delta == Vector2i.ZERO:
		return

	# Snap against the last accepted road cell, not the previous finger event.
	# This accumulates sub-cell/jitter movement and keeps the route cardinal.
	var requested_direction := _cardinal_direction_from_delta(target_delta)
	var direction: Vector2i = road_stroke_direction.get(pointer_id, Vector2i.ZERO)
	var run_length := int(road_stroke_run_length.get(pointer_id, 0))
	var direction_result := resolve_road_direction_sample(
		direction,
		requested_direction,
		road_stroke_pending_direction.get(pointer_id, Vector2i.ZERO),
		int(road_stroke_pending_samples.get(pointer_id, 0)),
		run_length,
		_minimum_road_segment_cells()
	)
	road_stroke_pending_direction[pointer_id] = direction_result.pending_direction
	road_stroke_pending_samples[pointer_id] = direction_result.pending_samples
	if not bool(direction_result.accepted):
		return
	if direction != direction_result.direction:
		run_length = 0
	direction = direction_result.direction

	var road_system = _road_system()
	if road_system == null:
		return
	var target_axis := target_cell.x if direction.x != 0 else target_cell.y
	var last_axis := last_cell.x if direction.x != 0 else last_cell.y
	var direction_axis := direction.x if direction.x != 0 else direction.y
	var signed_distance := (target_axis - last_axis) * direction_axis
	if signed_distance <= 0:
		return

	# Keep the route array and membership set for the whole finger session.
	# A drag event now examines only newly crossed cells; it never copies or
	# searches the complete route accumulated by earlier events.
	var route: Array[Vector2i] = road_stroke_cells[pointer_id]
	var route_lookup: Dictionary = road_stroke_lookup[pointer_id]
	var new_cells: Array[Vector2i] = []
	var candidate_lookup: Dictionary = route_lookup.duplicate()
	for _step in range(signed_distance):
		var next_cell := last_cell + direction
		# Reversing over the preview or an existing road moves the endpoint
		# without inserting duplicate paving cells.
		if not candidate_lookup.has(next_cell) and not road_system.has_road(next_cell):
			new_cells.append(next_cell)
			candidate_lookup[next_cell] = true
		last_cell = next_cell
		run_length += 1

	# Validate only the newly crossed cells against the already accepted route.
	# This makes total drag validation linear in the number of road tiles.
	if not new_cells.is_empty():
		var error: String = road_system.get_road_path_extension_error(route_lookup, new_cells)
		if not error.is_empty():
			var rejected_preview: Array[Vector2i] = []
			for accepted_cell in route:
				rejected_preview.append(accepted_cell)
			for rejected_cell in new_cells:
				rejected_preview.append(rejected_cell)
			road_system.update_road_preview(rejected_preview, false)
			_set_status(error)
			return
		for cell in new_cells:
			route.append(cell)
			route_lookup[cell] = true

	road_stroke_direction[pointer_id] = direction
	road_stroke_last_cell[pointer_id] = last_cell
	road_stroke_run_length[pointer_id] = run_length
	road_stroke_cells[pointer_id] = route
	road_stroke_lookup[pointer_id] = route_lookup
	if not new_cells.is_empty():
		road_system.update_road_preview(route, true)
		_set_status("Preview: %d free road tiles. Release to build." % route.size())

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

func _end_road_stroke(pointer_id: int) -> void:
	var route: Array[Vector2i] = []
	for saved_cell in road_stroke_cells.get(pointer_id, []):
		route.append(saved_cell)
	_clear_road_stroke(pointer_id)
	if route.is_empty():
		return
	_commit_road_path(route)

func _clear_road_stroke(pointer_id: int) -> void:
	if is_inside_tree():
		var roads = _road_system()
		if roads != null:
			roads.clear_road_preview()
	road_stroke_active.erase(pointer_id)
	road_stroke_last_cell.erase(pointer_id)
	road_stroke_cells.erase(pointer_id)
	road_stroke_lookup.erase(pointer_id)
	road_stroke_direction.erase(pointer_id)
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
	var roads = _road_system()
	if roads != null:
		roads.clear_road_preview()
	road_stroke_active.clear()
	road_stroke_last_cell.clear()
	road_stroke_cells.clear()
	road_stroke_lookup.clear()
	road_stroke_direction.clear()
	road_stroke_run_length.clear()
	road_stroke_pending_direction.clear()
	road_stroke_pending_samples.clear()

func _handle_tap(screen_position: Vector2) -> void:
	var world_position: Variant = _raycast_ground(screen_position)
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
		if road_system.upgrade_road(cell):
			_set_status("Road upgraded to %s." % road_system.get_road_level_name(road_system.get_road_level(cell)))
		else:
			_set_status(road_system.get_road_upgrade_error(cell))
		return
	if road_system and road_system.is_road_mode:
		if road_system.place_road(cell):
			_set_status("Road placed free. Tap an adjacent tile to continue.")
		else:
			_set_status(road_system.get_road_placement_error(cell))
		return
	if BuildManager.is_placing:
		var grid := BuildManager.world_to_grid(world_position)
		var ghost = get_tree().current_scene.get_node_or_null("GhostPreview")
		if ghost:
			ghost.show_at(BuildManager.grid_to_world(grid), BuildManager.get_selected_size(), BuildManager.can_place_at(grid), BuildManager.building_types.get(BuildManager.selected_building_type, {}), float(BuildManager.placement_rotation_quarters) * PI * 0.5)
		if BuildManager.place_building_at_world(world_position):
			HapticsManager.pulse_for("place")
			_set_status("Construction started. Tap another green plot to build again.")
			if ghost:
				ghost.hide_ghost()
		else:
			_set_status("Cannot build here: use an empty plot beside a road. Red preview means blocked or not connected.")
		return
	_try_interact(world_position)

func _visible_building_for_tap(screen_position: Vector2) -> Building:
	var building := _building_at_screen(screen_position)
	return building if building != null and is_instance_valid(building) else null

func _set_status(message: String) -> void:
	var label = get_tree().current_scene.get_node_or_null("HUD/StatusLabel")
	if label:
		label.text = message

func _update_ghost(screen_position: Vector2) -> void:
	var world_position: Variant = _raycast_ground(screen_position)
	var ghost = get_tree().current_scene.get_node_or_null("GhostPreview")
	if ghost == null or world_position == null or not BuildManager.is_placing:
		return
	var grid: Vector2i = BuildManager.world_to_grid(world_position)
	ghost.show_at(BuildManager.grid_to_world(grid), BuildManager.get_selected_size(), BuildManager.can_place_at(grid), BuildManager.building_types.get(BuildManager.selected_building_type, {}), float(BuildManager.placement_rotation_quarters) * PI * 0.5)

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
	if absf(hit.x) > 80.0 or absf(hit.z) > 80.0:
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
	var scene := get_tree().current_scene
	var camera_rig = scene.get_node_or_null("CameraRig") if scene else null
	if camera_rig != null and camera_rig.has_method("focus_on"):
		camera_rig.focus_on(building.global_position, 18.0)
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