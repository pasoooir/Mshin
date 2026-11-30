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
	var flank_centers: Array[Vector3] = infrastructure.get_mountain_flank_centers()
	if not _require(flank_centers.size() == 2, "expected one mountain range on each side of the motorway"):
		return
	for flank_center in flank_centers:
		var flank_clearance := absf(flank_center.x - (-55.7)) - 28.0 - 13.0 - 1.8
		if not _require(flank_clearance >= 1.9, "side mountain intersects the highway shoulder envelope"):
			return
	var ridge_centers: Array[Vector3] = infrastructure.get_mountain_ridge_centers()
	if not _require(ridge_centers.size() == 2, "expected exactly two mountain ridges at tunnel portals"):
		return
	var portal_targets: Array[Dictionary] = infrastructure.get_portal_view_targets()\n\tif not _require(portal_targets.size() == 2, "both tunnel portals must expose close-up camera targets"):\n\t\treturn\n\tfor target in portal_targets:\n\t\tif not _require(float(target.get("zoom", 0.0)) <= 24.0 and float(target.get("zoom", 0.0)) >= 12.0, "portal close-up zoom must be reachable by the camera"):\n\t\t\treturn\n\tvar geometry_report: Dictionary = infrastructure.get_geometry_report()
	var mountain_vertices: Array = geometry_report.get("mountain_vertex_counts", [])
	var roof_vertices: Array = geometry_report.get("tunnel_roof_vertex_counts", [])\n\tvar frame_vertices: Array = geometry_report.get("portal_frame_vertex_counts", [])
	if not _require(bool(geometry_report.get("built", false)) and int(geometry_report.get("flank_count", 0)) == 2 and int(geometry_report.get("mountain_count", 0)) == 2 and int(geometry_report.get("tunnel_roof_count", 0)) == 2, "geometry report must contain both mountain shells and tunnel roofs"):
		return
	if not _require(int(geometry_report.get("portal_frame_count", 0)) == 2 and int(geometry_report.get("portal_frame_layers", 0)) == 2 and int(geometry_report.get("portal_guide_stripes", 0)) == 6, "both portals must have stepped facade frames and high-contrast guide stripes"):\n\t\treturn\n\tif not _require(frame_vertices.size() == 2, "portal facade tessellation report must include both entrances"):\n\t\treturn\n\tfor vertex_count in frame_vertices:\n\t\tif not _require(int(vertex_count) > 500, "portal facade vertex count is too small for close-up detail"):\n\t\t\treturn\n\tif not _require(int(geometry_report.get("runtime_mesh_nodes", 0)) == 4, "runtime tunnel/mountain infrastructure must stay within four mesh draw nodes"):
		return
	for vertex_count in mountain_vertices:
		if not _require(int(vertex_count) > 1000, "mountain shell vertex count is too small to represent a tunnel ridge"):
			return
	for vertex_count in roof_vertices:
		if not _require(int(vertex_count) > 1000, "tunnel roof vertex count is too small for a continuous arch"):
			return

	var camera_source := FileAccess.get_file_as_string("res://scripts/systems/CameraController.gd")\n\tif not _require(camera_source.contains("world_min_z: float = -380.0") and camera_source.contains("world_max_z: float = 380.0"), "camera pan bounds must reach the highway tunnel portals at both ends"):\n\t\treturn\n\tvar world_source := FileAccess.get_file_as_string("res://scripts/world/WorldPresentation.gd")
	if not _require(world_source.contains("HighwayTunnelInfrastructureScript.new()"), "WorldPresentation does not instantiate tunnel infrastructure"):
		return
	if not _require(world_source.find("_build_coastal_highway()") < world_source.find("_build_highway_tunnel_infrastructure()"), "tunnel integration must follow highway construction"):
		return
	if not _require(world_source.find("_build_highway_tunnel_infrastructure()") < world_source.find("_build_highway_traffic()"), "tunnel integration must precede traffic construction"):
		return

	infrastructure.free()
	print("[HighwayTunnelInfrastructureSmoke] PASS: mountain/tunnel dimensions, mesh tessellation budgets and aligned motorway portals")
	quit(0)


func _require(condition: bool, message: String) -> bool:
	if condition:
		return true
	push_error("[HighwayTunnelInfrastructureSmoke] FAIL: " + message)
	quit(1)
	return false
