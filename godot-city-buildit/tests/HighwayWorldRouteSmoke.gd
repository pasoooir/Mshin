extends SceneTree

const VehicleScript = preload("res://scripts/systems/TrafficVehicle.gd")

var failures: Array[String] = []

func _initialize() -> void:
	_run_test()


func _run_test() -> void:
	var vehicle := VehicleScript.new() as TrafficVehicle
	vehicle.vehicle_kind = "highway"
	vehicle.speed = 40.0
	vehicle.route_key = "smoke-world-waypoint-route"
	vehicle.world_route = PackedVector3Array([
		Vector3(-61.0, 0.16, 76.0),
		Vector3(-58.0, 1.8, 73.0),
		Vector3(-52.0, 3.4, 69.0),
		Vector3(-49.0, 6.5, 64.0)
	])
	var completed := [false]
	vehicle.route_completed.connect(func() -> void: completed[0] = true)
	root.add_child(vehicle)

	for _frame in range(60):
		await process_frame
		if completed[0]:
			break

	_expect(completed[0], "A world-space highway route must advance through all waypoints and emit route_completed.")
	_expect(vehicle.route_distance > 0.0, "World-space route motion must accumulate travelled distance.")
	if failures.is_empty():
		print("[HighwayWorldRouteSmoke] PASS")
		quit(0)
	else:
		for failure in failures:
			push_error("[HighwayWorldRouteSmoke] " + failure)
		quit(1)


func _expect(condition: bool, message: String) -> void:
	if not condition:
		failures.append(message)
