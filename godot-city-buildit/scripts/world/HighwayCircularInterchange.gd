extends RefCounted
class_name HighwayCircularInterchange

## Grade-separated circular access ramps for the permanent six-lane motorway.
## The motorway axis is Z, the city gateway is (-45, -1), and the bridge deck
## crosses the motorway on X. Traffic and rendering consume the same samples.

const RAMP_WIDTH := 6.0
const LOOP_RADIUS := 24.0
const LOOP_SAMPLES := 96
const DECK_Y := 7.0
const DECK_WIDTH := 11.0
const SUPPORT_HEIGHT := 6.8
const HIGHWAY_WESTBOUND_X := -61.0
const HIGHWAY_EASTBOUND_X := -49.0
const HIGHWAY_TIE_IN_Z := 150.0
const GATEWAY := Vector3(-45.0, 0.16, -1.0)
const RAMP_CLEARANCE_Y := 9.5

static func build(parent: Node3D, center_x: float, asphalt: Material) -> void:
	_build_cross_deck(parent, center_x, asphalt)
	for ramp_id in ["NorthToCity", "SouthToCity", "CityToNorth", "CityToSouth"]:
		var points := get_ramp_path(ramp_id)
		var ramp := MeshInstance3D.new()
		ramp.name = "ConnectedRamp_" + ramp_id
		ramp.mesh = HighwaySweptSurface.build_ribbon_mesh(points, RAMP_WIDTH, 0.0)
		ramp.material_override = asphalt
		ramp.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_ON
		parent.add_child(ramp)
		_add_ramp_edge(parent, points, RAMP_WIDTH + 0.25, ramp_id + "_OuterEdge")
	_build_supports(parent, center_x)
	_build_barriers(parent, center_x)


static func get_ramp_path(ramp_id: String) -> PackedVector3Array:
	var start: Vector3
	var control_a: Vector3
	var control_b: Vector3
	var finish: Vector3
	match ramp_id:
		"NorthToCity":
			start = Vector3(HIGHWAY_EASTBOUND_X, 0.16, -HIGHWAY_TIE_IN_Z)
			control_a = Vector3(-5.0, 0.16, -HIGHWAY_TIE_IN_Z)
			control_b = Vector3(-5.0, RAMP_CLEARANCE_Y, -1.0)
			finish = GATEWAY
		"SouthToCity":
			start = Vector3(HIGHWAY_WESTBOUND_X, 0.16, HIGHWAY_TIE_IN_Z)
			control_a = Vector3(-105.0, 0.16, HIGHWAY_TIE_IN_Z)
			control_b = Vector3(-5.0, RAMP_CLEARANCE_Y, -1.0)
			finish = GATEWAY
		"CityToNorth":
			start = GATEWAY
			control_a = Vector3(-5.0, RAMP_CLEARANCE_Y, -1.0)
			control_b = Vector3(-5.0, 0.16, -HIGHWAY_TIE_IN_Z)
			finish = Vector3(HIGHWAY_EASTBOUND_X, 0.16, -HIGHWAY_TIE_IN_Z)
		"CityToSouth":
			start = GATEWAY
			control_a = Vector3(-5.0, RAMP_CLEARANCE_Y, -1.0)
			control_b = Vector3(-105.0, 0.16, HIGHWAY_TIE_IN_Z)
			finish = Vector3(HIGHWAY_WESTBOUND_X, 0.16, HIGHWAY_TIE_IN_Z)
		_:
			return PackedVector3Array()
	return HighwaySweptSurface.sample_cubic_bezier(start, control_a, control_b, finish, LOOP_SAMPLES)


static func _build_cross_deck(parent: Node3D, center_x: float, asphalt: Material) -> void:
	var deck := MeshInstance3D.new()
	deck.name = "InterchangeCityOverpass"
	var path := PackedVector3Array([
		Vector3(center_x - 76.0, DECK_Y, 0.0),
		Vector3(center_x + 76.0, DECK_Y, 0.0)
	])
	deck.mesh = HighwaySweptSurface.build_ribbon_mesh(path, DECK_WIDTH, 0.0)
	deck.material_override = asphalt
	deck.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_ON
	parent.add_child(deck)
	var edge_material := StandardMaterial3D.new()
	edge_material.albedo_color = Color("#D6DAD7")
	edge_material.roughness = 0.82
	for side in [-1.0, 1.0]:
		var rail := MeshInstance3D.new()
		rail.name = "OverpassSafetyBarrier"
		var rail_mesh := BoxMesh.new()
		rail_mesh.size = Vector3(152.0, 0.72, 0.18)
		rail.mesh = rail_mesh
		rail.position = Vector3(center_x, DECK_Y + 0.42, side * (DECK_WIDTH * 0.5 - 0.12))
		rail.material_override = edge_material
		parent.add_child(rail)


static func _add_ramp_edge(parent: Node3D, points: PackedVector3Array, width: float, node_name: String) -> void:
	var edge := MeshInstance3D.new()
	edge.name = node_name
	edge.mesh = HighwaySweptSurface.build_ribbon_mesh(points, width, -0.035)
	var material := StandardMaterial3D.new()
	material.albedo_color = Color("#A9AFAC")
	material.roughness = 0.9
	edge.material_override = material
	parent.add_child(edge)


static func _build_supports(parent: Node3D, center_x: float) -> void:
	var support_mesh := CylinderMesh.new()
	support_mesh.top_radius = 0.48
	support_mesh.bottom_radius = 0.72
	support_mesh.height = SUPPORT_HEIGHT
	var material := StandardMaterial3D.new()
	material.albedo_color = Color("#AEB5B5")
	material.roughness = 0.92
	for x_offset in [-48.0, -20.0, 20.0, 48.0]:
		var pier := MeshInstance3D.new()
		pier.name = "OverpassPier"
		pier.mesh = support_mesh
		pier.position = Vector3(center_x + x_offset, SUPPORT_HEIGHT * 0.5, 0.0)
		pier.material_override = material
		parent.add_child(pier)
	for ramp_id in ["NorthToCity", "SouthToCity", "CityToNorth", "CityToSouth"]:
		var points := get_ramp_path(ramp_id)
		for index in range(24, points.size() - 8, 24):
			var pier := MeshInstance3D.new()
			pier.name = "ConnectedRampPier_" + ramp_id
			pier.mesh = support_mesh
			pier.position = Vector3(points[index].x, maxf(0.0, points[index].y * 0.5), points[index].z)
			pier.material_override = material
			parent.add_child(pier)


static func _build_barriers(parent: Node3D, center_x: float) -> void:
	var material := StandardMaterial3D.new()
	material.albedo_color = Color("#C7CECB")
	material.metallic = 0.45
	material.roughness = 0.56
	for side in [-1.0, 1.0]:
		var barrier := MeshInstance3D.new()
		barrier.name = "OverpassOuterBarrier"
		var mesh := BoxMesh.new()
		mesh.size = Vector3(152.0, 0.62, 0.16)
		barrier.mesh = mesh
		barrier.position = Vector3(center_x, DECK_Y + 0.38, side * (DECK_WIDTH * 0.5))
		barrier.material_override = material
		parent.add_child(barrier)
