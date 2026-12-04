extends Node

const CityPedestrianScript = preload("res://scripts/systems/CityPedestrian.gd")
const PlacementGeometry = preload("res://scripts/systems/BuildingPlacementGeometry.gd")
const GRID_SIZE := 2.0
const SIDEWALK_OFFSET := PlacementGeometry.VEHICLE_HALF_WIDTH + PlacementGeometry.CURB_WIDTH + PlacementGeometry.SIDEWALK_WIDTH * 0.5
const PEDESTRIAN_Y := 0.13
const SPAWN_INTERVAL := 2.8
const MAX_PEDESTRIANS := 12
const MIN_ROUTE_CELLS := 4
const MAX_ROUTE_CELLS := 10

var _spawn_elapsed := 0.0
var _rng := RandomNumberGenerator.new()
var _active: Array[CityPedestrian] = []

func _ready() -> void:
	_rng.randomize()

func _process(delta: float) -> void:
	_prune_active()
	_spawn_elapsed += delta
	if _spawn_elapsed < SPAWN_INTERVAL:
		return
	_spawn_elapsed = fmod(_spawn_elapsed, SPAWN_INTERVAL)
	if _active.size() < MAX_PEDESTRIANS:
		spawn_pedestrian_now()

func spawn_pedestrian_now() -> CityPedestrian:
	_prune_active()
	if _active.size() >= MAX_PEDESTRIANS:
		return null
	var scene := get_tree().current_scene
	var world := scene.get_node_or_null("World") as Node3D if scene else null
	var road_system := scene.get_node_or_null("World/RoadSystem") if scene else null
	if world == null or road_system == null:
		return null
	var connected: Dictionary = road_system.get_gateway_connected_roads()
	if connected.size() < MIN_ROUTE_CELLS:
		return null
	var cells: Array[Vector2i] = []
	for cell_value in connected.keys():
		var cell: Vector2i = cell_value
		if not TrafficManager._blocked_road_cells.has(cell):
			cells.append(cell)
	if cells.size() < MIN_ROUTE_CELLS:
		return null
	for attempt in range(12):
		var start: Vector2i = cells[_rng.randi_range(0, cells.size() - 1)]
		var goal: Vector2i = cells[_rng.randi_range(0, cells.size() - 1)]
		var distance := absi(goal.x - start.x) + absi(goal.y - start.y)
		if distance < MIN_ROUTE_CELLS:
			continue
		var route := TrafficManager.build_route_between(start, goal)
		if route.size() < MIN_ROUTE_CELLS or route.size() > MAX_ROUTE_CELLS:
			continue
		var side_sign := -1.0 if _rng.randf() < 0.5 else 1.0
		var points := _build_sidewalk_path(route, side_sign)
		if points.size() < 2:
			continue
		var pedestrian := CityPedestrianScript.new()
		pedestrian.route_points = points
		pedestrian.speed = _rng.randf_range(0.65, 0.95)
		world.add_child(pedestrian)
		_active.append(pedestrian)
		return pedestrian
	return null

func _build_sidewalk_path(route: Array[Vector2i], side_sign: float) -> PackedVector3Array:
	var points := PackedVector3Array()
	if route.size() < 2:
		return points
	var first_direction := Vector2(route[1] - route[0]).normalized()
	var first_right := Vector2(-first_direction.y, first_direction.x)
	points.append(_sidewalk_point(route[0], first_right, side_sign))
	for index in range(1, route.size() - 1):
		var incoming := Vector2(route[index] - route[index - 1]).normalized()
		var outgoing := Vector2(route[index + 1] - route[index]).normalized()
		var incoming_right := Vector2(-incoming.y, incoming.x) * side_sign
		var outgoing_right := Vector2(-outgoing.y, outgoing.x) * side_sign
		var from_angle := incoming_right.angle()
		var angle_delta := wrapf(outgoing_right.angle() - from_angle, -PI, PI)
		var center := _cell_world_center(route[index])
		for sample in range(1, 6):
			var angle := from_angle + angle_delta * float(sample) / 5.0
			var offset := Vector2(cos(angle), sin(angle)) * SIDEWALK_OFFSET
			points.append(Vector3(center.x + offset.x, PEDESTRIAN_Y, center.z + offset.y))
	var last_direction := Vector2(route[-1] - route[-2]).normalized()
	var last_right := Vector2(-last_direction.y, last_direction.x)
	points.append(_sidewalk_point(route[-1], last_right, side_sign))
	return points

func _cell_world_center(cell: Vector2i) -> Vector3:
	return Vector3(float(cell.x) * GRID_SIZE + GRID_SIZE * 0.5, PEDESTRIAN_Y, float(cell.y) * GRID_SIZE + GRID_SIZE * 0.5)

func _sidewalk_point(cell: Vector2i, right: Vector2, side_sign: float) -> Vector3:
	var center := _cell_world_center(cell)
	var offset := right * SIDEWALK_OFFSET * side_sign
	return Vector3(center.x + offset.x, PEDESTRIAN_Y, center.z + offset.y)

func _prune_active() -> void:
	var valid: Array[CityPedestrian] = []
	for pedestrian in _active:
		if is_instance_valid(pedestrian) and not pedestrian.is_queued_for_deletion():
			valid.append(pedestrian)
	_active = valid

func clear_active_pedestrians() -> void:
	for pedestrian in _active:
		if is_instance_valid(pedestrian):
			pedestrian.queue_free()
	_active.clear()
	_spawn_elapsed = 0.0
