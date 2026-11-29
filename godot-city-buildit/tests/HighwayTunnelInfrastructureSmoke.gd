extends SceneTree

const TunnelScript = preload("res://scripts/world/HighwayTunnelInfrastructure.gd")

func _initialize() -> void:
	var infrastructure = TunnelScript.new()
	infrastructure.configure(-55.0, 700.0, 23.2)

	var mountain_centers: Array[Vector3] = infrastructure.get_mountain_flank_centers()
	if not _require(mountain_centers.size() == 2, "expected exactly two mountain flanks"):
		return
	for mountain_center in mountain_centers:
		# Compare the nearest edge of each mound with the highway envelope,
		# not with the world origin. The mountain centers are offset from x=-55.
		var clearance := absf(mountain_center.x - (-55.0)) - 28.0
		if not _require(clearance > 23.2 * 0.5, "mountain flank intersects highway envelope; clearance=%s" % clearance):
			return

	var specs: Array[Dictionary] = infrastructure.get_tunnel_specs()
	if not _require(specs.size() == 2, "expected exactly two tunnel bores"):
		return
	if not _require(str(specs[0]["id"]) == "north", "first tunnel must be north"):
		return
	if not _require(str(specs[1]["id"]) == "south", "second tunnel must be south"):
		return
	for spec in specs:
		if not _require(float(spec["length"]) >= 40.0, "tunnel length is below 40m"):
			return
		if not _require(float(spec["half_width"]) >= 14.0, "tunnel half-width is below 14m"):
			return
		if not _require(float(spec["clear_height"]) >= 7.0, "tunnel clearance is below 7m"):
			return
		var center: Vector3 = spec["center"]
		if not _require(is_equal_approx(center.x, -55.0), "tunnel centerline is not aligned with highway"):
			return
		if not _require(is_equal_approx(center.y, 0.164), "tunnel floor is not aligned with road surface"):
			return
	if not _require(float(specs[0]["center"].z) < 0.0, "north tunnel is not at negative Z"):
		return
	if not _require(float(specs[1]["center"].z) > 0.0, "south tunnel is not at positive Z"):
		return

	var world_source := FileAccess.get_file_as_string("res://scripts/world/WorldPresentation.gd")
	if not _require(world_source.contains("HighwayTunnelInfrastructureScript.new()"), "WorldPresentation does not instantiate tunnel infrastructure"):
		return
	if not _require(world_source.contains("_build_highway_tunnel_infrastructure()"), "WorldPresentation integration method is missing"):
		return
	if not _require(world_source.find("_build_coastal_highway()") < world_source.find("_build_highway_tunnel_infrastructure()"), "tunnel integration must follow highway construction"):
		return
	if not _require(world_source.find("_build_highway_tunnel_infrastructure()") < world_source.find("_build_highway_traffic()"), "tunnel integration must precede traffic construction"):
		return

	infrastructure.free()
	print("[HighwayTunnelInfrastructureSmoke] PASS: paired open-bore tunnel envelopes, mountain clearance and WorldPresentation integration")
	quit(0)


func _require(condition: bool, message: String) -> bool:
	if condition:
		return true
	push_error("[HighwayTunnelInfrastructureSmoke] FAIL: " + message)
	quit(1)
	return false
