class_name TrafficVehicle
extends Node3D

const RoadProfiles = preload("res://scripts/systems/RoadProfileCatalog.gd")
const HIGHWAY_CAR_SCENE_PATH: String = "res://assets/3d/cars/Low_Poly_City_Cars.fbx"
const HIGHWAY_CAR_TARGET_SIZE := Vector3(1.8, 1.5, 4.8)

signal route_completed

var route: Array[Vector2i] = []
var speed: float = 2.0833333333
var current_speed: float = -1.0
var vehicle_kind: String = "civilian"
var highway_direction: int = 0
var station_building_id: String = ""
var origin_building_id: String = ""
var route_key: String = ""
var lane_index: int = 0
var lane_offset: float = RoadProfiles.LEGACY_TRAFFIC_LANE_OFFSET
var city_overtake_active: bool = false
var city_overtake_abort: bool = false
var city_overtake_target_id: int = 0
var city_lane_offset_current: float = RoadProfiles.LEGACY_TRAFFIC_LANE_OFFSET
var ground_height: float = 0.05
var highway_visual_mesh_count: int = 0
var highway_visual_ready: bool = false
var _highway_visual_root: Node3D = null
var lane_direction: Vector2i = Vector2i.ZERO
var route_distance: float = 0.0
var initial_position: Vector3 = Vector3.ZERO
var use_initial_position: bool = false

var _segment_index: int = 0
var _segment_progress: float = 0.0
var _started: bool = false
var _initial_leg_complete: bool = false
var _last_segment_direction: Vector2i = Vector2i.ZERO
var _route_recovery_pending: bool = false
var _traffic_stop_elapsed: float = 0.0
var congestion_release_active: bool = false
# World-space centreline overrides preserve grid cells for junction and traffic logic.
var world_route_centers: Dictionary = {}
var world_route_lane_offsets: Dictionary = {}

func _ready() -> void:
	# Traffic simulation remains active in headless tests, but its visual
	# car meshes require renderer resources that the dummy backend cannot own.
	if DisplayServer.get_name() != "headless":
		if vehicle_kind == "highway":
			_build_highway_vehicle_mesh()
		else:
			_build_vehicle_mesh()
	if route.size() < 2:
		return
	if use_initial_position:
		global_position = initial_position
	else:
		global_position = _route_position(0, route[1] - route[0])
	_initial_leg_complete = not use_initial_position
	city_lane_offset_current = lane_offset
	_started = true

func _process(delta: float) -> void:
	if not _started:
		return
	if _segment_index >= route.size() - 1:
		_started = false
		TrafficManager.release_all_junction_entries(self)
		route_completed.emit()
		queue_free()
		return

	var target_city_offset := TrafficManager.CITY_OVERTAKE_LANE_OFFSET if city_overtake_active else lane_offset
	city_lane_offset_current = move_toward(city_lane_offset_current, target_city_offset, 2.4 * delta)
	var from_cell: Vector2i = route[_segment_index]
	var to_cell: Vector2i = route[_segment_index + 1]
	var travel_direction: Vector2i = to_cell - from_cell
	lane_direction = travel_direction
	var from_position: Vector3
	var to_position: Vector3
	if not _initial_leg_complete:
		from_position = initial_position
		to_position = _route_position(_segment_index, travel_direction)
	else:
		from_position = global_position if _route_recovery_pending or (_last_segment_direction != Vector2i.ZERO and _last_segment_direction != travel_direction) else _route_position(_segment_index, travel_direction)
		to_position = _route_position(_segment_index + 1, travel_direction)

	var segment_length := from_position.distance_to(to_position)
	if segment_length <= 0.001:
		if not _initial_leg_complete:
			_initial_leg_complete = true
		else:
			_last_segment_direction = travel_direction
			_segment_index += 1
		_segment_progress = 0.0
		return

	var desired_speed: float = TrafficManager.get_speed_for_segment(from_cell, to_cell, vehicle_kind)
	var safe_speed: float = TrafficManager.get_safe_vehicle_speed(self, desired_speed)
	var junction_entry_denied := false
	# Junction admission is phase-controlled and remains a hard stop. The
	# four-second congestion recovery must never override a red/yellow phase.
	if safe_speed > 0.001:
		if not TrafficManager.request_junction_entry(self, to_cell, from_cell):
			junction_entry_denied = true
			safe_speed = 0.0
	else:
		TrafficManager.release_junction_entry(self, to_cell)
	if safe_speed <= 0.001:
		if TrafficManager.is_frontmost_vehicle_in_lane(self):
			_traffic_stop_elapsed += delta
			if _traffic_stop_elapsed >= TrafficManager.MAX_TRAFFIC_STOP_SECONDS:
				congestion_release_active = true
				safe_speed = TrafficManager.get_safe_vehicle_speed(self, desired_speed)
				if junction_entry_denied:
					safe_speed = 0.0
		else:
			# A follower is not allowed to start its own release timer or push
			# into the vehicle ahead; it waits for the leader to move.
			_traffic_stop_elapsed = 0.0
			congestion_release_active = false
		if safe_speed <= 0.001:
			current_speed = 0.0
			return
	else:
		_traffic_stop_elapsed = 0.0
		congestion_release_active = false
	current_speed = safe_speed
	var movement: float = safe_speed * delta
	var remaining: float = segment_length * (1.0 - _segment_progress)
	var step: float = minf(movement, remaining)
	_segment_progress = minf(1.0, _segment_progress + step / segment_length)
	route_distance += step
	global_position = from_position.lerp(to_position, _segment_progress)
	if global_position.distance_squared_to(to_position) > 0.0001:
		look_at(to_position, Vector3.UP)
	if _segment_progress >= 1.0:
		if not _initial_leg_complete:
			_initial_leg_complete = true
		else:
			_last_segment_direction = travel_direction
			_route_recovery_pending = false
			TrafficManager.release_junction_entry(self, from_cell)
			_segment_index += 1
		_segment_progress = 0.0

func replace_route(new_route: Array[Vector2i]) -> void:
	if new_route.size() < 2:
		return
	route = new_route.duplicate()
	world_route_centers.clear()
	world_route_lane_offsets.clear()
	city_overtake_active = false
	city_overtake_abort = false
	city_overtake_target_id = 0
	city_lane_offset_current = lane_offset
	current_speed = -1.0
	_segment_index = 0
	_segment_progress = 0.0
	_initial_leg_complete = true
	_last_segment_direction = Vector2i.ZERO
	_route_recovery_pending = true
	_traffic_stop_elapsed = 0.0
	congestion_release_active = false
	route_key = TrafficManager._route_key(route)
	lane_direction = route[1] - route[0]
	_started = true
	TrafficManager.release_all_junction_entries(self)

func _route_position(route_index: int, travel_direction: Vector2i) -> Vector3:
	if route_index < 0 or route_index >= route.size() or not world_route_centers.has(route_index):
		return _lane_position(route[route_index], travel_direction)
	var center: Vector3 = world_route_centers[route_index]
	var tangent := Vector3(float(travel_direction.x), 0.0, float(travel_direction.y))
	if route_index + 1 < route.size():
		var next_center: Vector3 = world_route_centers.get(route_index + 1, _lane_position(route[route_index + 1], travel_direction))
		tangent = next_center - center
	elif route_index > 0:
		var previous_center: Vector3 = world_route_centers.get(route_index - 1, _lane_position(route[route_index - 1], travel_direction))
		tangent = center - previous_center
	var direction := Vector2(tangent.x, tangent.z).normalized()
	if direction.length_squared() <= 0.0001:
		direction = Vector2(float(travel_direction.x), float(travel_direction.y)).normalized()
	var right := Vector2(-direction.y, direction.x)
	var lateral_offset := float(world_route_lane_offsets.get(route_index, lane_offset))
	return center + Vector3(right.x * lateral_offset, 0.0, right.y * lateral_offset)

func _cell_center(cell: Vector2i) -> Vector3:
	var world_x := float(cell.x) * 2.0 + 1.0
	if vehicle_kind == "highway" and cell.x == TrafficManager.HIGHWAY_GRID_X:
		world_x = TrafficManager.HIGHWAY_WORLD_X
	return Vector3(world_x, ground_height, float(cell.y) * 2.0 + 1.0)

func _lane_position(cell: Vector2i, travel_direction: Vector2i) -> Vector3:
	# Right-hand traffic: the vehicle occupies the lane to the driver's right.
	# In X/Z world coordinates this perpendicular points to the right for
	# every cardinal travel direction, so opposing traffic uses the other side.
	var direction := Vector2(float(travel_direction.x), float(travel_direction.y)).normalized()
	var right := Vector2(-direction.y, direction.x)
	var center := _cell_center(cell)
	var is_motorway_segment := vehicle_kind == "highway" and cell.x == TrafficManager.HIGHWAY_GRID_X
	var is_gateway_connector := vehicle_kind == "highway" and cell.y == -1 and cell.x >= TrafficManager.HIGHWAY_GRID_X and cell.x <= -23
	var uses_city_lanes := vehicle_kind == "civilian" or (vehicle_kind == "highway" and not is_motorway_segment and not is_gateway_connector)
	var lateral_offset := city_lane_offset_current if uses_city_lanes else lane_offset
	# On the six-lane motorway, lane_index selects one of three physical
	# lanes on the driver's right-hand carriageway. On the city connector and
	# city roads, vehicles merge back to the standard city lane offset.
	if vehicle_kind == "highway" and cell.x == TrafficManager.HIGHWAY_GRID_X and travel_direction.x == 0:
		var highway_offsets: Array[float] = TrafficManager.HIGHWAY_LANE_OFFSETS
		lateral_offset = highway_offsets[clampi(lane_index, 0, highway_offsets.size() - 1)]

	return center + Vector3(right.x * lateral_offset, 0.0, right.y * lateral_offset)

func _build_vehicle_mesh() -> void:
	var civilian_palette: Array[Color] = [
		Color("#D94A3A"), Color("#2878B9"), Color("#E5B83D"),
		Color("#E9E9E4"), Color("#3F8B68"), Color("#8B5CA8"),
		Color("#D77C35"), Color("#394B5D")
	]
	var color_seed := origin_building_id if not origin_building_id.is_empty() else route_key
	var body_color := civilian_palette[posmod(absi(hash(color_seed)), civilian_palette.size())]
	var glass_color := Color("#183A4A")
	if vehicle_kind == "police":
		body_color = Color("#F0F2F4")
	elif vehicle_kind == "fire":
		body_color = Color("#D5221E")
	var body_material := StandardMaterial3D.new()
	body_material.albedo_color = body_color
	body_material.roughness = 0.48
	var glass_material := StandardMaterial3D.new()
	glass_material.albedo_color = glass_color
	glass_material.metallic = 0.12
	glass_material.roughness = 0.22
	var tire_material := StandardMaterial3D.new()
	tire_material.albedo_color = Color("#090B0D")
	var light_material := StandardMaterial3D.new()
	light_material.albedo_color = Color("#FFE5A6")
	light_material.emission_enabled = true
	light_material.emission = Color("#D88A38")
	var beacon_material := StandardMaterial3D.new()
	beacon_material.albedo_color = Color("#F51F24") if vehicle_kind == "fire" else Color("#245BFF")
	beacon_material.emission_enabled = true
	beacon_material.emission = beacon_material.albedo_color * 1.8

	_add_box("Body", Vector3(0.56, 0.34, 1.50), Vector3(0.0, 0.30, 0.0), body_material)
	_add_box("Cabin", Vector3(0.46, 0.36, 0.78), Vector3(0.0, 0.63, 0.04), glass_material)
	_add_box("FrontBumper", Vector3(0.54, 0.10, 0.10), Vector3(0.0, 0.20, -0.84), tire_material)
	_add_box("RearBumper", Vector3(0.88, 0.10, 0.10), Vector3(0.0, 0.20, 0.84), tire_material)
	_add_box("LeftHeadlight", Vector3(0.16, 0.09, 0.04), Vector3(-0.18, 0.34, -0.77), light_material)
	_add_box("RightHeadlight", Vector3(0.16, 0.09, 0.04), Vector3(0.18, 0.34, -0.77), light_material)
	if vehicle_kind == "police" or vehicle_kind == "fire":
		_add_box("EmergencyLightbar", Vector3(0.56, 0.09, 0.16), Vector3(0.0, 0.86, 0.02), beacon_material)
		if vehicle_kind == "fire":
			_add_box("FireEquipment", Vector3(0.54, 0.16, 0.72), Vector3(0.0, 0.86, 0.43), body_material)

	var wheel_mesh := CylinderMesh.new()
	wheel_mesh.top_radius = 0.17
	wheel_mesh.bottom_radius = 0.17
	wheel_mesh.height = 0.13
	for x_sign in [-1.0, 1.0]:
		for z_sign in [-1.0, 1.0]:
			var wheel := MeshInstance3D.new()
			wheel.name = "Wheel"
			wheel.mesh = wheel_mesh
			wheel.material_override = tire_material
			wheel.rotation.z = PI * 0.5
			wheel.position = Vector3(x_sign * 0.25, 0.17, z_sign * 0.48)
			add_child(wheel)


func _build_highway_vehicle_mesh() -> void:
	# All motorway vehicles share one imported mesh extracted from the source
	# FBX pack. Do not instantiate the full twelve-car preview scene per vehicle.
	StartupProfiler.begin_stage("asset.highway_car_instance")
	var template: Dictionary = HighwayTrafficManager.get_highway_car_visual_template()
	if template.is_empty():
		StartupProfiler.end_stage("asset.highway_car_instance", {"success": false})
		push_error("[TrafficVehicle] Shared highway car mesh template is unavailable.")
		return
	var source_bounds: AABB = template["bounds"]
	var source_size := source_bounds.size
	var visual_root := Node3D.new()
	visual_root.name = "ImportedHighwayCar"
	_highway_visual_root = visual_root
	add_child(visual_root)
	var mesh_instance := MeshInstance3D.new()
	mesh_instance.name = "SharedHighwayCarMesh"
	mesh_instance.mesh = template["mesh"] as Mesh
	var mesh_transform: Transform3D = template["transform"]
	mesh_instance.transform = mesh_transform
	var traffic_material := StandardMaterial3D.new()
	traffic_material.albedo_color = Color("#FFB52E") if highway_direction < 0 else Color("#32C9F4")
	traffic_material.roughness = 0.72
	traffic_material.metallic = 0.08
	mesh_instance.material_override = traffic_material
	visual_root.add_child(mesh_instance)
	if source_size.x > source_size.z:
		visual_root.rotation.y = PI * 0.5
		var swap := source_size.x
		source_size.x = source_size.z
		source_size.z = swap
	var safe_size := Vector3(
		maxf(source_size.x, 0.001),
		maxf(source_size.y, 0.001),
		maxf(source_size.z, 0.001)
	)
	visual_root.scale = Vector3(
		HIGHWAY_CAR_TARGET_SIZE.x / safe_size.x,
		HIGHWAY_CAR_TARGET_SIZE.y / safe_size.y,
		HIGHWAY_CAR_TARGET_SIZE.z / safe_size.z
	)
	mesh_instance.position -= source_bounds.get_center()
	visual_root.position.y = HIGHWAY_CAR_TARGET_SIZE.y * 0.5
	_refresh_highway_visual_diagnostics(visual_root)
	StartupProfiler.end_stage("asset.highway_car_instance", {
		"success": true,
		"source_mesh_nodes": int(template.get("source_mesh_nodes", 0)),
		"visible_mesh_nodes": highway_visual_mesh_count,
		"shared_mesh": true
	})

func _normalize_highway_car_model(visual_root: Node3D, imported_model: Node3D) -> void:
	# Low_Poly_City_Cars.fbx is an asset pack, not a single vehicle scene:
	# it contains a large ground Plane and twelve car meshes laid out across
	# the pack's preview grid. Normalizing the entire scene shrinks every car
	# into a few centimetres. Select one complete vehicle mesh and exclude the
	# pack plane/other display models before applying vehicle dimensions.
	var mesh_nodes: Array[MeshInstance3D] = []
	_collect_highway_meshes(imported_model, mesh_nodes)
	var selected_mesh: MeshInstance3D = null
	var selected_bounds := AABB()
	var selected_extent := 0.0
	for mesh_instance in mesh_nodes:
		if mesh_instance.mesh == null or mesh_instance.mesh.get_surface_count() == 0:
			continue
		var relative_transform := imported_model.global_transform.affine_inverse() * mesh_instance.global_transform
		var mesh_bounds: AABB = mesh_instance.mesh.get_aabb() * relative_transform
		var horizontal_extent := maxf(mesh_bounds.size.x, mesh_bounds.size.z)
		var horizontal_minor := minf(mesh_bounds.size.x, mesh_bounds.size.z)
		# The imported pack's Plane is 94 x 113 m with near-zero height.
		# Reject it and tiny decorative fragments; select the largest
		# plausible individual vehicle mesh from the twelve packed models.
		if mesh_bounds.size.y < 0.12 or horizontal_extent < 0.5 or horizontal_minor < 0.15:
			continue
		if horizontal_extent > selected_extent:
			selected_extent = horizontal_extent
			selected_mesh = mesh_instance
			selected_bounds = mesh_bounds
	if selected_mesh == null or selected_bounds.size.length_squared() <= 0.0001:
		push_error("[TrafficVehicle] FBX car pack contains no usable individual vehicle mesh.")
		return

	for mesh_instance in mesh_nodes:
		mesh_instance.visible = mesh_instance == selected_mesh
	# The source pack's body material is dark and low-contrast at mobile
	# camera distances. Preserve the actual imported mesh and apply a clear
	# direction-specific PBR body tint so the live WebGL image can distinguish
	# both carriageways; this is a real 3D material, not a billboard/proxy.
	var traffic_material := StandardMaterial3D.new()
	traffic_material.albedo_color = Color("#FFB52E") if highway_direction < 0 else Color("#32C9F4")
	traffic_material.roughness = 0.72
	traffic_material.metallic = 0.08
	selected_mesh.material_override = traffic_material
	print("[TrafficVehicle][HighwayVisual] selected=%s source_bounds=%s surfaces=%d direction=%d color=%s" % [selected_mesh.name, selected_bounds.size, selected_mesh.mesh.get_surface_count(), highway_direction, traffic_material.albedo_color])

	# The longest horizontal source axis is treated as the vehicle's length.
	var source_size := selected_bounds.size
	if source_size.x > source_size.z:
		visual_root.rotation.y = PI * 0.5
		var swap := source_size.x
		source_size.x = source_size.z
		source_size.z = swap
	var safe_size := Vector3(
		maxf(source_size.x, 0.001),
		maxf(source_size.y, 0.001),
		maxf(source_size.z, 0.001)
	)
	visual_root.scale = Vector3(
		HIGHWAY_CAR_TARGET_SIZE.x / safe_size.x,
		HIGHWAY_CAR_TARGET_SIZE.y / safe_size.y,
		HIGHWAY_CAR_TARGET_SIZE.z / safe_size.z
	)
	imported_model.position -= selected_bounds.get_center()
	visual_root.position.y = HIGHWAY_CAR_TARGET_SIZE.y * 0.5

func _refresh_highway_visual_diagnostics(imported_model: Node3D) -> void:
	highway_visual_mesh_count = 0
	var meshes: Array[MeshInstance3D] = []
	_collect_highway_meshes(imported_model, meshes)
	for mesh_instance in meshes:
		if mesh_instance.mesh != null and mesh_instance.is_visible_in_tree() and mesh_instance.mesh.get_surface_count() > 0:
			highway_visual_mesh_count += 1
	highway_visual_ready = highway_visual_mesh_count > 0

func _get_highway_visual_bounds(imported_model: Node3D) -> Vector3:
	var meshes: Array[MeshInstance3D] = []
	_collect_highway_meshes(imported_model, meshes)
	var bounds := AABB()
	var has_bounds := false
	for mesh_instance in meshes:
		if mesh_instance.mesh == null or not mesh_instance.visible:
			continue
		var local_transform := imported_model.global_transform.affine_inverse() * mesh_instance.global_transform
		var mesh_bounds: AABB = mesh_instance.mesh.get_aabb() * local_transform
		bounds = mesh_bounds if not has_bounds else bounds.merge(mesh_bounds)
		has_bounds = true
	return bounds.size if has_bounds else Vector3.ZERO

func get_highway_visual_diagnostics() -> Dictionary:
	return {
		"ready": highway_visual_ready,
		"mesh_count": highway_visual_mesh_count,
		"inside_tree": is_inside_tree(),
		"visible": is_visible_in_tree(),
		"position": global_position,
		"scale": scale,
		"mesh_visible": _get_highway_mesh_visible(),
		"mesh_bounds": _get_highway_mesh_bounds()
	}

func _get_highway_mesh_visible() -> bool:
	if not is_instance_valid(_highway_visual_root):
		return false
	var mesh_nodes: Array[MeshInstance3D] = []
	_collect_highway_meshes(_highway_visual_root, mesh_nodes)
	for mesh_instance in mesh_nodes:
		if mesh_instance.mesh != null and mesh_instance.visible:
			return mesh_instance.is_visible_in_tree()
	return false

func _get_highway_mesh_bounds() -> Vector3:
	if not is_instance_valid(_highway_visual_root):
		return Vector3.ZERO
	var mesh_nodes: Array[MeshInstance3D] = []
	_collect_highway_meshes(_highway_visual_root, mesh_nodes)
	for mesh_instance in mesh_nodes:
		if mesh_instance.mesh != null and mesh_instance.visible:
			return mesh_instance.mesh.get_aabb().size
	return Vector3.ZERO

func _collect_highway_meshes(node: Node, output: Array[MeshInstance3D]) -> void:
	if node is MeshInstance3D:
		output.append(node as MeshInstance3D)
	for child in node.get_children():
		_collect_highway_meshes(child, output)


func _add_box(node_name: String, box_size: Vector3, local_position: Vector3, material: Material) -> void:
	var mesh := BoxMesh.new()
	mesh.size = box_size
	var instance := MeshInstance3D.new()
	instance.name = node_name
	instance.mesh = mesh
	instance.material_override = material
	instance.position = local_position
	add_child(instance)
