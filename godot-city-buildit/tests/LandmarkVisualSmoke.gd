extends Node

const DistrictScript = preload("res://scripts/world/HighwayLandmarkDistrict.gd")

const CAMPUS_BOUNDS := {
	"Airport": Rect2(-251.0, -39.0, 106.0, 68.0),
	"NASA": Rect2(-177.5, 71.0, 55.0, 66.0),
	"Military": Rect2(-177.0, -113.0, 54.0, 51.0)
}

func _ready() -> void:
	call_deferred("_run")

func _run() -> void:
	var world := Node3D.new()
	get_tree().root.add_child(world)
	var district = DistrictScript.build(world)
	await get_tree().process_frame
	var required := {
		"Airport": ["AirportTerminalFacadePier", "AirportRoofRafter", "AirportApronLightMast", "AirportTowerCabFrame"],
		"NASA": ["NASAMissionOperationsWing", "NASATrackingDishReflector", "NASARadome", "NASATelemetryMast"],
		"Military": ["MilitaryCommandBuilding", "MilitaryVehicleHangar", "MilitaryGateInspectionBooth", "MilitaryPerimeterWallPier"]
	}
	for campus in required:
		for expected_name in required[campus]:
			if district.find_children(expected_name, "MeshInstance3D", true, false).is_empty():
				_fail("Missing premium landmark geometry: " + expected_name)
				return
	var added_geometry := 0
	for mesh_node in district.find_children("*", "MeshInstance3D", true, false):
		var owner := ""
		for prefix in CAMPUS_BOUNDS:
			if str(mesh_node.name).begins_with(prefix):
				owner = prefix
				break
		if owner.is_empty():
			continue
		var mesh_instance := mesh_node as MeshInstance3D
		if mesh_instance == null or mesh_instance.mesh == null:
			continue
		if not (str(mesh_node.name).begins_with("AirportTerminalFacadePier")
			or str(mesh_node.name).begins_with("AirportRoofRafter")
			or str(mesh_node.name).begins_with("AirportApron")
			or str(mesh_node.name).begins_with("AirportTaxiwaySign")
			or str(mesh_node.name).begins_with("AirportTowerCab")
			or str(mesh_node.name).begins_with("NASAMission")
			or str(mesh_node.name).begins_with("NASATracking")
			or str(mesh_node.name).begins_with("NASARoof")
			or str(mesh_node.name).begins_with("NASARadome")
			or str(mesh_node.name).begins_with("NASATelemetry")
			or str(mesh_node.name).begins_with("NASALoading")
			or str(mesh_node.name).begins_with("MilitaryCommand")
			or str(mesh_node.name).begins_with("MilitaryVehicleHangar")
			or str(mesh_node.name).begins_with("MilitaryHangar")
			or str(mesh_node.name).begins_with("MilitaryGateInspection")
			or str(mesh_node.name).begins_with("MilitaryGateBooth")
			or str(mesh_node.name).begins_with("MilitaryPerimeterWallPier")
			or str(mesh_node.name).begins_with("MilitaryServiceYard")):
			continue
		var world_bounds: AABB = district._transform_mesh_aabb(mesh_instance.mesh.get_aabb(), mesh_instance.global_transform)
		var campus_bounds: Rect2 = CAMPUS_BOUNDS[owner]
		var rect := Rect2(world_bounds.position.x, world_bounds.position.z, world_bounds.size.x, world_bounds.size.z)
		if rect.position.x < campus_bounds.position.x - 0.05 or rect.position.y < campus_bounds.position.y - 0.05 or rect.end.x > campus_bounds.end.x + 0.05 or rect.end.y > campus_bounds.end.y + 0.05:
			_fail("%s detail escapes campus footprint: %s (%s)" % [owner, mesh_node.name, rect])
			return
		added_geometry += 1
	for identity in [
		["AirportTerminalIdentity", "INTERNATIONAL AIRPORT"],
		["AirportTerminalIdentityRear", "INTERNATIONAL AIRPORT"],
		["AirportTerminalIdentityLeft", "INTERNATIONAL AIRPORT"],
		["AirportTerminalIdentityRight", "INTERNATIONAL AIRPORT"],
		["NASASpaceCenterIdentity", "NASA"],
		["NASASpaceCenterIdentityRear", "NASA"],
		["NASASpaceCenterIdentityLeft", "NASA"],
		["NASASpaceCenterIdentityRight", "NASA"],
		["NASASpaceCenterSubtitle", "SPACE CENTER"],
		["NASASpaceCenterSubtitleRear", "SPACE CENTER"],
		["MilitaryCommandIdentity", "MILITARY COMMAND"],
		["MilitaryCommandIdentityRear", "MILITARY COMMAND"],
		["MilitaryCommandIdentityLeft", "MILITARY COMMAND"],
		["MilitaryCommandIdentityRight", "MILITARY COMMAND"]
	]:
		var sign := district.get_node_or_null(str(identity[0])) as Node3D
		if sign == null or not sign.has_meta("sign_text") or str(sign.get_meta("sign_text")) != str(identity[1]):
			_fail("Missing visible landmark identity sign: " + str(identity[0]))
			return
		var sign_mesh := sign.get_node_or_null("PixelTextMesh") as MeshInstance3D
		var sign_panel := sign.get_node_or_null("SignPanel") as MeshInstance3D
		if sign_mesh == null or sign_mesh.mesh == null or sign_panel == null:
			_fail("Landmark sign is missing its pixel geometry or backing panel: " + str(identity[0]))
			return
	var flag := district.get_node_or_null("CeremonialFlagCloth") as MeshInstance3D
	if flag == null or flag.mesh == null:
		_fail("Ceremonial flag mesh is missing")
		return
	var arrays := flag.mesh.surface_get_arrays(0)
	var vertices: PackedVector3Array = arrays[Mesh.ARRAY_VERTEX]
	if vertices.size() < 650:
		_fail("Flag cloth mesh is not sufficiently tessellated: %d vertices" % vertices.size())
		return
	var flag_material := flag.material_override as ShaderMaterial
	if flag_material == null or flag_material.shader == null:
		_fail("Flag cloth ShaderMaterial is missing")
		return
	var shader_source := flag_material.shader.code
	for contract in ["wind_strength", "broad_fold", "fine_fold", "ROUGHNESS = 0.92"]:
		if not shader_source.contains(contract):
			_fail("Flag wind/fabric shader contract missing: " + contract)
			return
	if added_geometry < 30:
		_fail("Expected at least 30 bounded premium detail meshes; found %d" % added_geometry)
		return
	print("[LandmarkVisualSmoke] PASS — airport, NASA and military detail geometry present and bounded; flag mesh=%d vertices; checked=%d new meshes." % [vertices.size(), added_geometry])
	world.queue_free()
	await get_tree().process_frame
	get_tree().quit(0)

func _fail(message: String) -> void:
	push_error("[LandmarkVisualSmoke] " + message)
	get_tree().quit(1)
