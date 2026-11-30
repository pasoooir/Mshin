extends SceneTree

const RoadSystem = preload("res://scripts/roads_v3/RoadSystemV3.gd")

func _initialize() -> void:
	var roads := RoadSystem.new()
	roads.set_render_scene_nodes_enabled(false)
	if not _require(roads.initialize_gateway(), "single at-grade highway gateway must initialize"):
		return
	var world_source := FileAccess.get_file_as_string("res://scripts/world/WorldPresentation.gd")
	if not _require(not world_source.contains("HighwayTunnelInfrastructureScript") and not world_source.contains("_build_highway_tunnel_infrastructure()"), "tunnel and mountain infrastructure must not be instantiated"):
		return
	if not _require(not world_source.contains("_build_highway_ramp_supports()"), "elevated ramp supports must be removed"):
		return
	var gateway: Dictionary = roads.graph.get_path(RoadSystem.GATEWAY_PATH_ID)
	var points: PackedVector3Array = gateway.get("points", PackedVector3Array())
	if not _require(points.size() == 2 and is_equal_approx(points[0].y, points[1].y), "city access must be one continuous level connector"):
		return
	if not _require(roads.graph.get_path(RoadSystem.EASTBOUND_ENTRY_RAMP_ID).is_empty() and roads.graph.get_path(RoadSystem.EASTBOUND_EXIT_RAMP_ID).is_empty() and roads.graph.get_path(RoadSystem.WESTBOUND_ENTRY_RAMP_ID).is_empty() and roads.graph.get_path(RoadSystem.WESTBOUND_EXIT_RAMP_ID).is_empty(), "legacy elevated and diagonal ramp paths must be absent"):
		return
	roads.free()
	print("[HighwayTunnelInfrastructureSmoke] PASS: no tunnel masses, no elevated ramps, one level city gateway")
	quit(0)

func _require(condition: bool, message: String) -> bool:
	if condition:
		return true
	push_error("[HighwayTunnelInfrastructureSmoke] FAIL: " + message)
	quit(1)
	return false
