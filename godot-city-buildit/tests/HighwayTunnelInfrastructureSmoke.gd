extends SceneTree

const TunnelScript = preload("res://scripts/world/HighwayTunnelInfrastructure.gd")

func _initialize() -> void:
	var infrastructure = TunnelScript.new()
	infrastructure.configure(-55.0, 700.0, 23.2)
	var mountain_centers := infrastructure.get_mountain_flank_centers()
	assert(mountain_centers.size() == 2)
	for mountain_center in mountain_centers:
		assert(absf(mountain_center.x) - 28.0 > 23.2 * 0.5)
	var specs: Array[Dictionary] = infrastructure.get_tunnel_specs()
	assert(specs.size() == 2)
	assert(str(specs[0]["id"]) == "north")
	assert(str(specs[1]["id"]) == "south")
	for spec in specs:
		assert(float(spec["length"]) >= 40.0)
		assert(float(spec["half_width"]) >= 14.0)
		assert(float(spec["clear_height"]) >= 7.0)
		var center: Vector3 = spec["center"]
		assert(is_equal_approx(center.x, -55.0))
		assert(is_equal_approx(center.y, 0.164))
	assert(float(specs[0]["center"].z) < 0.0)
	assert(float(specs[1]["center"].z) > 0.0)
	var world_source := FileAccess.get_file_as_string("res://scripts/world/WorldPresentation.gd")
	assert(world_source.contains("HighwayTunnelInfrastructureScript.new()"))
	assert(world_source.contains("_build_highway_tunnel_infrastructure()"))
	assert(world_source.find("_build_coastal_highway()") < world_source.find("_build_highway_tunnel_infrastructure()"))
	assert(world_source.find("_build_highway_tunnel_infrastructure()") < world_source.find("_build_highway_traffic()"))
	infrastructure.free()
	print("[HighwayTunnelInfrastructureSmoke] PASS: paired open-bore tunnel envelopes and WorldPresentation integration")
	quit(0)
