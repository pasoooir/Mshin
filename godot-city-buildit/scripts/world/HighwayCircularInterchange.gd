extends RefCounted
class_name HighwayCircularInterchange

## Procedural cloverleaf interchange presentation.
## Freeway axis is Z; the elevated city arterial crosses on X.
## The four ramp ribbons are generated from sampled circular/spiral alignments.

const RAMP_WIDTH := 6.0
const LOOP_RADIUS := 17.0
const LOOP_SAMPLES := 72
const DECK_Y := 7.0
const DECK_WIDTH := 11.0
const SUPPORT_HEIGHT := 6.8

static func build(parent: Node3D, center_x: float, asphalt: Material) -> void:
	_build_cross_deck(parent, center_x, asphalt)
	_build_ramps(parent, center_x, asphalt)
	_build_supports(parent, center_x)
	_build_barriers(parent, center_x)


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


static func _build_ramps(parent: Node3D, center_x: float, asphalt: Material) -> void:
	# Each quadrant receives a raised circular ramp. A helical elevation
	# transition separates the loop from the mainline and overpass planes.
	var quadrants := [
		{"id": "LoopRamp_NE", "x": 1.0, "z": -1.0, "phase": 0.0, "rise": 5.8},
		{"id": "LoopRamp_SE", "x": 1.0, "z": 1.0, "phase": 1.5707963, "rise": 6.2},
		{"id": "LoopRamp_SW", "x": -1.0, "z": 1.0, "phase": 3.1415926, "rise": 5.8},
		{"id": "LoopRamp_NW", "x": -1.0, "z": -1.0, "phase": 4.712389, "rise": 6.2}
	]
	for item in quadrants:
		var quadrant_x := float(item["x"])
		var quadrant_z := float(item["z"])
		var loop_center := Vector3(center_x + quadrant_x * 28.0, 0.0, quadrant_z * 30.0)
		var points := PackedVector3Array()
		for index in range(LOOP_SAMPLES + 1):
			var t := float(index) / float(LOOP_SAMPLES)
			var angle := float(item["phase"]) + TAU * 0.78 * t
			var y := 0.20 + float(item["rise"]) * smoothstep(0.0, 1.0, t)
			points.append(Vector3(
				loop_center.x + cos(angle) * LOOP_RADIUS,
				y,
				loop_center.z + sin(angle) * LOOP_RADIUS
			))
		var ramp := MeshInstance3D.new()
		ramp.name = str(item["id"])
		ramp.mesh = HighwaySweptSurface.build_ribbon_mesh(points, RAMP_WIDTH, 0.0)
		ramp.material_override = asphalt
		ramp.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_ON
		parent.add_child(ramp)
		_add_ramp_edge(parent, points, RAMP_WIDTH + 0.25, str(item["id"]) + "_OuterEdge")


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
	for x_side in [-1.0, 1.0]:
		for z_side in [-1.0, 1.0]:
			var pier := MeshInstance3D.new()
			pier.name = "CircularRampPier"
			pier.mesh = support_mesh
			pier.position = Vector3(center_x + x_side * 28.0, 2.4, z_side * 30.0)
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
