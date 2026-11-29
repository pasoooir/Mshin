extends SceneTree

const TunnelScript = preload("res://scripts/world/HighwayTunnelInfrastructure.gd")

func _initialize() -> void:
	var infrastructure = TunnelScript.new()
	infrastructure.configure(-55.7, 700.0, 26.0)
	get_root().add_child(infrastructure)
	if not _require(infrastructure.build_geometry_for_acceptance(), "mountain and tunnel meshes failed to build"):
		return

	var specs: Array[Dictionary] = infrastructure.get_tunnel_specs()
	if not _require(specs.size() == 2, "expected exactly two tunnel bores"):
		return
	var ridge_centers: Array[Vector3] = infrastructure.get_mountain_ridge_centers()
	if not _require(ridge_centers.size() == 2, "expected exactly two mountain ridges at tunnel portals"):
		return
	if DisplayServer.get_name() != "headless":
		if not _require(infrastructure.get_child_count() == 6, "expected two side mountain ranges, two portal ridges and two tunnel assemblies"):
			return
		if not _require(infrastructure.get_node_or_null("HighwayMountainFlankWest") is MeshInstance3D and infrastructure.get_node_or_null("HighwayMountainFlankEast") is MeshInstance3D, "mountain ranges must flank both sides of the motorway"):
			return

	if not _require(infrastructure.get_node_or_null("HighwayMountainFlankWest") is MeshInstance3D and infrastructure.get_node_or_null("HighwayMountainFlankEast") is MeshInstance3D, "mountain ranges must flank both sides of the motorway"):
		return
	for index in range(specs.size()):
		var spec: Dictionary = specs[index]
		var ridge_center: Vector3 = ridge_centers[index]
		var center: Vector3 = spec["center"]
		if not _require(is_equal_approx(ridge_center.x, -55.7) and is_equal_approx(ridge_center.z, center.z), "mountain ridge must surround the matching highway portal"):
			return
		if not _require(float(spec["length"]) >= 40.0, "tunnel length is below 40m"):
			return
		if not _require(float(spec["half_width"]) >= 14.0, "tunnel opening is narrower than the full road envelope"):
			return
		if not _require(float(spec["clear_height"]) >= 7.0, "tunnel clearance is below 7m"):
			return
		if not _require(is_equal_approx(center.x, -55.7) and is_equal_approx(center.y, 0.164), "tunnel floor is not aligned with the motorway"):
			return
		if DisplayServer.get_name() != "headless":
			var tunnel_name := "HighwayTunnel_%s" % str(spec["id"]).capitalize()
			var tunnel := infrastructure.get_node_or_null(tunnel_name)
			var mountain_name := "HighwayMountainRidge_%s" % str(spec["id"]).capitalize()
			var mountain := infrastructure.get_node_or_null(mountain_name) as MeshInstance3D
			if not _require(tunnel is Node3D and mountain != null and mountain.mesh is ArrayMesh, "tunnel or surrounding mountain mesh is missing"):
				return
			var roof := tunnel.get_node_or_null("ContinuousTunnelRoof") as MeshInstance3D
			if not _require(roof != null and roof.mesh is ArrayMesh, "continuous tunnel roof mesh is missing"):
				return
			if not _require(tunnel.get_child_count() >= 5, "tunnel needs roof, two walls and two portal frames"):
				return

	var geometry_report: Dictionary = infrastructure.get_geometry_report()
	var mountain_vertices: Array = geometry_report.get("mountain_vertex_counts", [])
	var roof_vertices: Array = geometry_report.get("tunnel_roof_vertex_counts", [])
	if not _require(bool(geometry_report.get("built", false)) and int(geometry_report.get("mountain_count", 0)) == 2 and int(geometry_report.get("tunnel_roof_count", 0)) == 2, "geometry report must contain both mountain shells and tunnel roofs"):
		return
	for vertex_count in mountain_vertices:
		if not _require(int(vertex_count) > 1000, "mountain shell vertex count is too small to represent a tunnel ridge"):
			return
	for vertex_count in roof_vertices:
		if not _require(int(vertex_count) > 1000, "tunnel roof vertex count is too small for a continuous arch"):
			return

	var world_source := FileAccess.get_file_as_string("res://scripts/world/WorldPresentation.gd")
	if not _require(world_source.contains("HighwayTunnelInfrastructureScript.new()"), "WorldPresentation does not instantiate tunnel infrastructure"):
		return
	if not _require(world_source.find("_build_coastal_highway()") < world_source.find("_build_highway_tunnel_infrastructure()"), "tunnel integration must follow highway construction"):
		return
	if not _require(world_source.find("_build_highway_tunnel_infrastructure()") < world_source.find("_build_highway_traffic()"), "tunnel integration must precede traffic construction"):
		return

	infrastructure.free()
	print("[HighwayTunnelInfrastructureSmoke] PASS: generated mountain shells, continuous passable tunnel bores and aligned motorway portals")
	quit(0)


func _require(condition: bool, message: String) -> bool:
	if condition:
		return true
	push_error("[HighwayTunnelInfrastructureSmoke] FAIL: " + message)
	quit(1)
	return false
