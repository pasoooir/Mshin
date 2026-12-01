extends RefCounted
class_name HighwayTunnelPortals

# Lightweight stylized tunnel portals for the two ends of the permanent motorway.
# Uses built-in meshes only: no terrain addon, CSG runtime work, or external assets.
const HIGHWAY_CENTER_X := -85.0
const HIGHWAY_HALF_WIDTH := 29.0
const HIGHWAY_END_Z := 350.0
const PORTAL_OFFSET_Z := 338.0
const PORTAL_HALF_WIDTH := 31.0
const PORTAL_HEIGHT := 13.0
const TUNNEL_LENGTH := 12.0

static func build(parent: Node3D) -> Node3D:
	var root := Node3D.new()
	root.name = "HighwayTunnelPortals"
	parent.add_child(root)
	for direction in [-1.0, 1.0]:
		_build_portal(root, float(direction))
	return root


static func _build_portal(root: Node3D, direction: float) -> void:
	var portal_z := direction * PORTAL_OFFSET_Z
	var end_z := direction * HIGHWAY_END_Z
	var mountain_material := _material(Color("#718267"), 1.0)
	var rock_material := _material(Color("#817B68"), 1.0)
	var concrete_material := _material(Color("#B5B0A1"), 0.96)
	var inner_material := _material(Color("#343B3A"), 1.0)
	var shadow_material := _material(Color("#111918"), 1.0)

	# Rounded low-poly hills frame the motorway without changing its alignment.
	_add_hill(root, "MountainShoulderOuter_%s" % _side_name(direction), Vector3(HIGHWAY_CENTER_X - 72.0, 12.0, direction * 369.0), Vector3(66.0, 25.0, 58.0), mountain_material)
	_add_hill(root, "MountainShoulderInner_%s" % _side_name(direction), Vector3(HIGHWAY_CENTER_X + 72.0, 12.0, direction * 369.0), Vector3(66.0, 25.0, 58.0), rock_material)
	# The crown sits above the portal arch; the road corridor remains open below it.
	_add_hill(root, "MountainCrown_%s" % _side_name(direction), Vector3(HIGHWAY_CENTER_X, 28.0, direction * 371.0), Vector3(78.0, 18.0, 60.0), mountain_material)

	_add_dark_arch(root, "TunnelDarkOpening_%s" % _side_name(direction), portal_z + direction * 0.56, shadow_material)
	_add_arch_ring(root, "TunnelPortalStone_%s" % _side_name(direction), portal_z, concrete_material, 0.95)
	_add_tunnel_interior(root, direction, portal_z, end_z, inner_material)
	_add_box(root, "TunnelRoadEndShadow_%s" % _side_name(direction), Vector3(HIGHWAY_CENTER_X, 0.19, end_z), Vector3(PORTAL_HALF_WIDTH * 2.0 - 1.0, 0.025, 0.12), shadow_material)


static func _side_name(direction: float) -> String:
	return "North" if direction > 0.0 else "South"


static func _material(color: Color, roughness: float) -> StandardMaterial3D:
	var result := StandardMaterial3D.new()
	result.albedo_color = color
	result.roughness = roughness
	return result


static func _add_hill(parent: Node3D, node_name: String, origin: Vector3, dimensions: Vector3, material: Material) -> void:
	var instance := MeshInstance3D.new()
	instance.name = node_name
	var mesh := SphereMesh.new()
	mesh.radius = 1.0
	mesh.height = 2.0
	mesh.radial_segments = 14
	mesh.rings = 8
	instance.mesh = mesh
	instance.position = origin
	instance.scale = dimensions
	instance.material_override = material
	instance.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	parent.add_child(instance)


static func _add_box(parent: Node3D, node_name: String, origin: Vector3, dimensions: Vector3, material: Material, rotation_z: float = 0.0) -> void:
	var instance := MeshInstance3D.new()
	instance.name = node_name
	var mesh := BoxMesh.new()
	mesh.size = dimensions
	instance.mesh = mesh
	instance.position = origin
	instance.rotation.z = rotation_z
	instance.material_override = material
	instance.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	parent.add_child(instance)


static func _add_arch_ring(parent: Node3D, node_name: String, portal_z: float, material: Material, depth: float) -> void:
	# Two short piers and a segmented semicircular crown form a readable stone portal.
	var left_x := HIGHWAY_CENTER_X - PORTAL_HALF_WIDTH
	var right_x := HIGHWAY_CENTER_X + PORTAL_HALF_WIDTH
	_add_box(parent, node_name + "_LeftPier", Vector3(left_x, PORTAL_HEIGHT * 0.5, portal_z), Vector3(1.25, PORTAL_HEIGHT, depth), material)
	_add_box(parent, node_name + "_RightPier", Vector3(right_x, PORTAL_HEIGHT * 0.5, portal_z), Vector3(1.25, PORTAL_HEIGHT, depth), material)
	var radius_x := PORTAL_HALF_WIDTH
	var radius_y := PORTAL_HEIGHT * 0.76
	var base_y := PORTAL_HEIGHT * 0.24
	for segment in range(16):
		var a0 := -PI * 0.5 + PI * float(segment) / 16.0
		var a1 := -PI * 0.5 + PI * float(segment + 1) / 16.0
		var p0 := Vector2(HIGHWAY_CENTER_X + sin(a0) * radius_x, base_y + cos(a0) * radius_y)
		var p1 := Vector2(HIGHWAY_CENTER_X + sin(a1) * radius_x, base_y + cos(a1) * radius_y)
		var midpoint := (p0 + p1) * 0.5
		var tangent := p1 - p0
		_add_box(parent, node_name + "_Crown_%02d" % segment, Vector3(midpoint.x, midpoint.y, portal_z), Vector3(tangent.length() + 0.18, 1.15, depth), material, atan2(tangent.y, tangent.x))


static func _add_dark_arch(parent: Node3D, node_name: String, portal_z: float, material: Material) -> void:
	# An arch-shaped unlit surface avoids the rectangular black panel look.
	var points := PackedVector2Array()
	points.append(Vector2(HIGHWAY_CENTER_X - PORTAL_HALF_WIDTH + 0.7, 0.12))
	points.append(Vector2(HIGHWAY_CENTER_X + PORTAL_HALF_WIDTH - 0.7, 0.12))
	for segment in range(17):
		var angle := -PI * 0.5 + PI * float(segment) / 16.0
		points.append(Vector2(
			HIGHWAY_CENTER_X + sin(angle) * (PORTAL_HALF_WIDTH - 0.7),
			PORTAL_HEIGHT * 0.24 + cos(angle) * (PORTAL_HEIGHT * 0.76 - 0.7)
		))
	var surface := SurfaceTool.new()
	surface.begin(Mesh.PRIMITIVE_TRIANGLES)
	var center := Vector2(HIGHWAY_CENTER_X, PORTAL_HEIGHT * 0.38)
	for index in range(points.size()):
		var next := (index + 1) % points.size()
		for point in [center, points[index], points[next]]:
			surface.set_normal(Vector3(0.0, 0.0, 1.0))
			surface.add_vertex(Vector3(point.x, point.y, portal_z))
	var instance := MeshInstance3D.new()
	instance.name = node_name
	instance.mesh = surface.commit()
	instance.material_override = material
	instance.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	parent.add_child(instance)


static func _add_tunnel_interior(parent: Node3D, direction: float, portal_z: float, end_z: float, material: Material) -> void:
	var center_z := (portal_z + end_z) * 0.5
	var length := absf(end_z - portal_z) + 0.3
	_add_box(parent, "TunnelInteriorLeft_%s" % _side_name(direction), Vector3(HIGHWAY_CENTER_X - PORTAL_HALF_WIDTH + 0.7, PORTAL_HEIGHT * 0.48, center_z), Vector3(1.0, PORTAL_HEIGHT * 0.96, length), material)
	_add_box(parent, "TunnelInteriorRight_%s" % _side_name(direction), Vector3(HIGHWAY_CENTER_X + PORTAL_HALF_WIDTH - 0.7, PORTAL_HEIGHT * 0.48, center_z), Vector3(1.0, PORTAL_HEIGHT * 0.96, length), material)
	for rib_index in range(4):
		var z := portal_z + direction * (2.0 + float(rib_index) * 3.0)
		_add_arch_ring(parent, "TunnelInteriorRib_%s_%d" % [_side_name(direction), rib_index], z, material, 0.32)
