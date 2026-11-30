extends SceneTree

const Interchange = preload("res://scripts/world/HighwayCircularInterchange.gd")
const SweptSurface = preload("res://scripts/world/HighwaySweptSurface.gd")
const RoadSystemScript = preload("res://scripts/systems/RoadSystem.gd")

var failures: Array[String] = []

func _initialize() -> void:
	call_deferred("_run")


func _run() -> void:
	for ramp_id in ["NorthToCity", "SouthToCity", "CityToNorth", "CityToSouth"]:
		var path: PackedVector3Array = Interchange.get_ramp_path(ramp_id)
		_expect(path.size() >= 90, "%s must provide a continuous sampled centreline." % ramp_id)
		_expect(bool(SweptSurface.validate_path(path, 6.0).get("valid", false)), "%s must pass swept-road geometry validation." % ramp_id)
		_expect(path[0].distance_to(Vector3(-49.0, 0.16, -250.0)) < 0.1 if ramp_id == "NorthToCity" else true, "Northbound entry must start on its eastbound carriageway tie-in.")
		_expect(path[path.size() - 1].distance_to(Vector3(-45.0, 0.16, -1.0)) < 0.1 if ramp_id.ends_with("ToCity") else true, "%s must terminate exactly at the city gateway." % ramp_id)
		_expect(path[0].distance_to(Vector3(-45.0, 0.16, -1.0)) < 0.1 if ramp_id.begins_with("CityTo") else true, "%s must begin exactly at the city gateway." % ramp_id)
		var maximum_grade := 0.0
		var minimum_clearance := INF
		for index in range(1, path.size()):
			var previous: Vector3 = path[index - 1]
			var current: Vector3 = path[index]
			var horizontal_length := Vector2(current.x - previous.x, current.z - previous.z).length()
			if horizontal_length > 0.001:
				maximum_grade = maxf(maximum_grade, absf(current.y - previous.y) / horizontal_length)
			if absf(current.x + 55.0) <= 13.0 and absf(current.z) <= 8.0:
				minimum_clearance = minf(minimum_clearance, current.y)
		_expect(maximum_grade <= 0.08, "%s maximum longitudinal grade %.3f exceeds the 8%% interchange limit." % [ramp_id, maximum_grade])
		if ramp_id == "SouthToCity" or ramp_id == "CityToSouth":
			_expect(minimum_clearance >= 11.0, "%s must clear the motorway and bridge deck at the crossing." % ramp_id)

	var root := Node3D.new()
	var asphalt := StandardMaterial3D.new()
	Interchange.build(root, -55.0, asphalt)
	for ramp_id in ["NorthToCity", "SouthToCity", "CityToNorth", "CityToSouth"]:
		_expect(root.get_node_or_null("ConnectedRamp_" + ramp_id) != null, "Missing rendered connected ramp: " + ramp_id)
	_expect(root.get_node_or_null("InterchangeCityOverpass") != null, "The elevated city overpass must remain present.")
	root.free()

	var main := Node3D.new()
	root = Node3D.new()
	root.name = "World"
	main.add_child(root)
	var roads := RoadSystemScript.new()
	roads.name = "RoadSystem"
	root.add_child(roads)
	current_scene = main
	get_root().add_child(main)
	roads.seed_starter_access()
	await process_frame
	var traffic_manager := get_root().get_node_or_null("TrafficManager")
	_expect(traffic_manager != null, "TrafficManager autoload must be available to the route integration test.")
	if traffic_manager == null:
		quit(1)
		return
	var north_route: PackedVector3Array = traffic_manager.call("build_highway_city_world_route", true)
	var south_route: PackedVector3Array = traffic_manager.call("build_highway_city_world_route", false)
	_expect(north_route.size() > 200, "Northbound live traffic route must connect highway, ramps, city roads and opposite carriageway.")
	_expect(south_route.size() > 200, "Southbound live traffic route must connect highway, ramps, city roads and opposite carriageway.")
	if north_route.size() > 10:
		_expect(north_route[0].z > 300.0 and north_route[north_route.size() - 1].z > 300.0, "Northbound traffic must enter from the north carriageway and leave on the southbound carriageway.")
	if south_route.size() > 10:
		_expect(south_route[0].z < -300.0 and south_route[south_route.size() - 1].z < -300.0, "Southbound traffic must enter from the south carriageway and leave on the northbound carriageway.")

	var live_vehicle: TrafficVehicle = traffic_manager.call("spawn_highway_vehicle_now") as TrafficVehicle
	_expect(is_instance_valid(live_vehicle), "The live highway traffic spawner must create a vehicle on the connected interchange route.")
	if is_instance_valid(live_vehicle):
		_expect(live_vehicle.world_route.size() > 200 and live_vehicle.route.is_empty(), "Live highway vehicles must use the connected world-space route, not the legacy grid shortcut.")
		var initial_position := live_vehicle.global_position
		for _frame in range(30):
			await process_frame
		_expect(live_vehicle.route_distance > 1.0, "A live highway vehicle must advance along its real interchange route.")
		_expect(live_vehicle.global_position.z < initial_position.z, "The northbound vehicle must move toward its city-side ramp in the correct direction.")

	if failures.is_empty():
		print("[HighwayConnectedInterchangeSmoke] PASS")
		quit(0)
	else:
		for failure in failures:
			push_error("[HighwayConnectedInterchangeSmoke] " + failure)
		quit(1)


func _expect(condition: bool, message: String) -> void:
	if not condition:
		failures.append(message)
