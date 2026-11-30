extends Node3D

const Interchange = preload("res://scripts/world/HighwayCircularInterchange.gd")
const SweptSurface = preload("res://scripts/world/HighwaySweptSurface.gd")
const RoadSystemScript = preload("res://scripts/systems/RoadSystem.gd")

var failures: Array[String] = []

func _ready() -> void:
	call_deferred("_run")


func _run() -> void:
	for ramp_id in ["NorthToCity", "SouthToCity", "CityToNorth", "CityToSouth"]:
		var path: PackedVector3Array = Interchange.get_ramp_path(ramp_id)
		_expect(path.size() >= 90, "%s must provide a continuous sampled centreline." % ramp_id)
		_expect(bool(SweptSurface.validate_path(path, 3.5).get("valid", false)), "%s must pass swept-road geometry validation." % ramp_id)
		if ramp_id == "NorthToCity":
			_expect(path[0].distance_to(Vector3(-49.0, 0.16, -250.0)) < 0.1, "Northbound entry must start on its eastbound carriageway tie-in.")
		if ramp_id == "SouthToCity":
			_expect(path[0].distance_to(Vector3(-61.0, 0.16, 250.0)) < 0.1, "Southbound entry must start on its westbound carriageway tie-in.")
		if ramp_id.ends_with("ToCity"):
			_expect(path[path.size() - 1].distance_to(Vector3(-45.0, 0.16, -1.32)) < 0.1, "%s must terminate in the inbound city lane." % ramp_id)
		if ramp_id.begins_with("CityTo"):
			_expect(path[0].distance_to(Vector3(-45.0, 0.16, -0.68)) < 0.1, "%s must begin in the outbound city lane." % ramp_id)
		var maximum_grade := 0.0
		var minimum_clearance := INF
		for index in range(1, path.size()):
			var previous: Vector3 = path[index - 1]
			var current: Vector3 = path[index]
			var horizontal_length := Vector2(current.x - previous.x, current.z - previous.z).length()
			if horizontal_length > 0.001:
				maximum_grade = maxf(maximum_grade, absf(current.y - previous.y) / horizontal_length)
			if current.x <= -55.0 and absf(current.z) <= 8.0:
				minimum_clearance = minf(minimum_clearance, current.y)
		_expect(maximum_grade <= 0.08, "%s maximum longitudinal grade %.3f exceeds the 8%% interchange limit." % [ramp_id, maximum_grade])
		if ramp_id == "SouthToCity" or ramp_id == "CityToSouth":
			_expect(minimum_clearance >= 11.0, "%s must clear the motorway and bridge deck at the crossing." % ramp_id)

	var visual_root := Node3D.new()
	var asphalt := StandardMaterial3D.new()
	Interchange.build(visual_root, -55.0, asphalt)
	for ramp_id in ["NorthToCity", "SouthToCity", "CityToNorth", "CityToSouth"]:
		var ramp := visual_root.get_node_or_null("ConnectedRamp_" + ramp_id) as MeshInstance3D
		_expect(ramp != null and ramp.mesh != null, "Rendered ramp mesh must exist for " + ramp_id)
	visual_root.free()

	var world := Node3D.new()
	world.name = "World"
	add_child(world)
	var roads := RoadSystemScript.new()
	roads.name = "RoadSystem"
	world.add_child(roads)
	roads.seed_starter_access()
	await get_tree().process_frame
	var north_route: PackedVector3Array = TrafficManager.build_highway_city_world_route(true)
	var south_route: PackedVector3Array = TrafficManager.build_highway_city_world_route(false)
	_expect(north_route.size() > 200, "Northbound live traffic route must connect highway, ramps, city roads and opposite carriageway.")
	_expect(south_route.size() > 200, "Southbound live traffic route must connect highway, ramps, city roads and opposite carriageway.")
	if north_route.size() > 10:
		_expect(north_route[0].z > 300.0 and north_route[north_route.size() - 1].z > 300.0, "Northbound traffic must enter from the north carriageway and leave on the southbound carriageway.")
	if south_route.size() > 10:
		_expect(south_route[0].z < -300.0 and south_route[south_route.size() - 1].z < -300.0, "Southbound traffic must enter from the south carriageway and leave on the northbound carriageway.")

	TrafficManager.vehicle_simulation_enabled = false
	var north_completed := [false]
	var live_vehicle: TrafficVehicle = TrafficManager.spawn_highway_vehicle_now()
	_expect(is_instance_valid(live_vehicle), "The live highway traffic spawner must create a vehicle on the connected interchange route.")
	if is_instance_valid(live_vehicle):
		_expect(live_vehicle.world_route.size() > 200 and live_vehicle.route.is_empty(), "Live highway vehicles must use the connected world-space route, not the legacy grid shortcut.")
		_expect(live_vehicle.world_route_merge_index > 0 and live_vehicle.route_key == "coastal-interchange-shared-city-gateway", "Live vehicles must synchronize their following gap at the shared buildable city gateway.")
		var initial_position := live_vehicle.global_position
		for _frame in range(30):
			await get_tree().process_frame
		_expect(live_vehicle.route_distance > 1.0, "A live highway vehicle must advance along its real interchange route.")
		_expect(live_vehicle.global_position.z < initial_position.z, "The northbound vehicle must move toward its city-side ramp in the correct direction.")
		live_vehicle.route_completed.connect(func() -> void: north_completed[0] = true)
		live_vehicle.speed = 300.0
		for speed_index in range(live_vehicle.world_route_speed_limits.size()):
			live_vehicle.world_route_speed_limits[speed_index] = 300.0
		for _frame in range(900):
			await get_tree().process_frame
			if north_completed[0]:
				break
		_expect(north_completed[0], "A real northbound vehicle must traverse the ramp, city road network and opposite carriageway to complete its route.")

	await get_tree().process_frame
	TrafficManager._prune_vehicle_list()
	var south_completed := [false]
	var south_vehicle: TrafficVehicle = TrafficManager.spawn_highway_vehicle_now()
	_expect(is_instance_valid(south_vehicle), "The southbound traffic spawner must create a second vehicle.")
	if is_instance_valid(south_vehicle):
		_expect(south_vehicle.world_route.size() > 200, "The southbound vehicle must receive a complete connected route.")
		_expect(south_vehicle.world_route[0].z < -300.0 and south_vehicle.world_route[south_vehicle.world_route.size() - 1].z < -300.0, "The southbound vehicle must leave the city on the opposite northbound carriageway.")
		south_vehicle.route_completed.connect(func() -> void: south_completed[0] = true)
		south_vehicle.speed = 300.0
		for speed_index in range(south_vehicle.world_route_speed_limits.size()):
			south_vehicle.world_route_speed_limits[speed_index] = 300.0
		for _frame in range(900):
			await get_tree().process_frame
			if south_completed[0]:
				break
		_expect(south_completed[0], "A real southbound vehicle must traverse the opposite ramps, city road network and northbound carriageway to complete its route.")

	if failures.is_empty():
		print("[HighwayConnectedInterchangeSmoke] PASS")
		get_tree().quit(0)
	else:
		for failure in failures:
			push_error("[HighwayConnectedInterchangeSmoke] " + failure)
		get_tree().quit(1)


func _expect(condition: bool, message: String) -> void:
	if not condition:
		failures.append(message)
