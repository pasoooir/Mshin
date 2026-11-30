extends SceneTree

const CircularInterchange = preload("res://scripts/world/HighwayCircularInterchange.gd")

var failures: Array[String] = []

func _initialize() -> void:
	var root := Node3D.new()
	var asphalt := StandardMaterial3D.new()
	asphalt.albedo_color = Color("#555C59")
	CircularInterchange.build(root, -55.0, asphalt)

	_expect(root.get_node_or_null("TrumpetVillageUnderpassRoad") != null, "The village road must pass below the existing motorway.")
	_expect(root.get_node_or_null("TrumpetUnderpassRoof") != null, "The underpass roof must be rendered.")
	_expect(root.get_node_or_null("TrumpetMajorLeftTurnLoop") != null, "Exactly one major-left-turn loop must be rendered.")
	_expect(root.get_node_or_null("TrumpetMajorLeftTurnLoop_Edge") != null, "The loop edge must be rendered.")
	_expect(root.get_node_or_null("Trumpet_LoopRamp_NE") == null, "The former four-loop cloverleaf must not remain.")
	_expect(root.get_node_or_null("InterchangeCityOverpass") == null, "The former elevated city overpass must be removed.")

	var east_exit := CircularInterchange.get_ramp_path("EastboundDirectExit")
	var west_exit := CircularInterchange.get_ramp_path("WestboundDirectExit")
	var loop_route := CircularInterchange.get_major_left_loop_path()
	_expect(east_exit.size() > 20, "Eastbound direct exit path must be sampled.")
	_expect(west_exit.size() > 20, "Westbound direct exit path must be sampled.")
	_expect(loop_route.size() > 100, "The single major-left-turn loop must be a continuous sampled route.")
	if east_exit.size() > 0:
		_expect(east_exit[east_exit.size() - 1].distance_to(CircularInterchange.GATEWAY) < 0.01, "Eastbound exit must terminate at the permanent city gateway.")
	if west_exit.size() > 0 and loop_route.size() > 0:
		_expect(west_exit[west_exit.size() - 1].distance_to(loop_route[0]) < 0.01, "Westbound direct exit must join the underpass village-road portal.")
		_expect(loop_route[loop_route.size() - 1].distance_to(Vector3(-61.0, 0.16, 350.0)) < 0.01, "The major-left-turn loop must return to the opposite motorway carriageway.")

	_expect(is_equal_approx(CircularInterchange.UNDERPASS_Y, -4.5), "The underpass road level must provide the specified 4.5 m vertical separation from the motorway surface.")
	_expect(root.get_node_or_null("TrumpetGatewayConnector") != null, "The underpass approach must connect to the permanent buildable city gateway.")
	root.free()

	if failures.is_empty():
		print("[HighwayCircularInterchangeSmoke] PASS")
		quit(0)
	else:
		for failure in failures:
			push_error("[HighwayCircularInterchangeSmoke] " + failure)
		quit(1)


func _expect(condition: bool, message: String) -> void:
	if not condition:
		failures.append(message)
