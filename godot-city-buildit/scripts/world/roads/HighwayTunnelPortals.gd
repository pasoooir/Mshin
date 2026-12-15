extends RefCounted
class_name HighwayTunnelPortals

# Two lightweight, bidirectional tunnel bores through the existing north/south
# perimeter ridges. The mountain footprint and road cross-section stay unchanged.
const HIGHWAY_CENTER_X := -85.0
const HIGHWAY_HALF_WIDTH := 18.5
const HIGHWAY_END_Z := 450.0
const PORTAL_OFFSET_Z := 320.0
const PORTAL_HALF_WIDTH := 18.5
const PORTAL_HEIGHT := 13.0
const PORTAL_SPRING_HEIGHT := 3.12
const PORTAL_ROOF_RADIUS := PORTAL_HEIGHT - PORTAL_SPRING_HEIGHT
const TUNNEL_LENGTH := HIGHWAY_END_Z - PORTAL_OFFSET_Z
const TUNNEL_WALL_THICKNESS := 0.9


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
	var stone_material := _material(Color("#77766E"), 0.96)
	var interior_material := _material(Color("#242A2A"), 1.0)
	interior_material.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	interior_material.cull_mode = BaseMaterial3D.CULL_DISABLED
	var shadow_material := _material(Color("#080B0C"), 1.0)
	shadow_material.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	shadow_material.cull_mode = BaseMaterial3D.CULL_DISABLED

	# The dark reveal sits behind the stone frame, inside the mountain, not in front of it.
	_add_dark_arch(root, "TunnelDarkOpening_%s" % _side_name(direction), portal_z + direction * 0.48, shadow_material)
	_add_arch_ring(root, "TunnelPortalStone_%s" % _side_name(direction), portal_z, stone_material, 1.15)
	_add_tunnel_interior(root, direction, portal_z, end_z, interior_material)


static func _side_name(direction: float) -> String:
	return "South" if direction > 0.0 else "North"


static func _material(color: Color, roughness: float) -> StandardMaterial3D:
	var result := StandardMaterial3D.new()
	result.albedo_color = color
	result.roughness = roughness
	return result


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
	# All stone piers and crown voussoirs share one mesh/draw call per portal.
	var surface := SurfaceTool.new()
	surface.begin(Mesh.PRIMITIVE_TRIANGLES)
	_append_box(surface, Vector3(HIGHWAY_CENTER_X - PORTAL_HALF_WIDTH, PORTAL_HEIGHT * 0.5, portal_z), Vector3(1.25, PORTAL_HEIGHT, depth))
	_append_box(surface, Vector3(HIGHWAY_CENTER_X + PORTAL_HALF_WIDTH, PORTAL_HEIGHT * 0.5, portal_z), Vector3(1.25, PORTAL_HEIGHT, depth))
	for segment in range(20):
		var a0 := -PI * 0.5 + PI * float(segment) / 20.0
		var a1 := -PI * 0.5 + PI * float(segment + 1) / 20.0
		var p0 := Vector2(HIGHWAY_CENTER_X + sin(a0) * PORTAL_HALF_WIDTH, PORTAL_SPRING_HEIGHT + cos(a0) * PORTAL_ROOF_RADIUS)
		var p1 := Vector2(HIGHWAY_CENTER_X + sin(a1) * PORTAL_HALF_WIDTH, PORTAL_SPRING_HEIGHT + cos(a1) * PORTAL_ROOF_RADIUS)
		var midpoint := (p0 + p1) * 0.5
		var tangent := p1 - p0
		_append_box(surface, Vector3(midpoint.x, midpoint.y, portal_z), Vector3(tangent.length() + 0.16, 1.0, depth), atan2(tangent.y, tangent.x))
	surface.generate_normals()
	var instance := MeshInstance3D.new()
	instance.name = node_name
	instance.mesh = surface.commit()
	instance.material_override = material
	instance.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	parent.add_child(instance)

static func _add_dark_arch(parent: Node3D, node_name: String, portal_z: float, material: Material) -> void:
	var points := PackedVector2Array()
	points.append(Vector2(HIGHWAY_CENTER_X - PORTAL_HALF_WIDTH + 0.45, 0.12))
	points.append(Vector2(HIGHWAY_CENTER_X + PORTAL_HALF_WIDTH - 0.45, 0.12))
	for segment in range(21):
		var angle := PI * 0.5 - PI * float(segment) / 20.0
		points.append(Vector2(
			HIGHWAY_CENTER_X + sin(angle) * (PORTAL_HALF_WIDTH - 0.45),
			PORTAL_SPRING_HEIGHT + cos(angle) * (PORTAL_ROOF_RADIUS - 0.45)
		))
	var surface := SurfaceTool.new()
	surface.begin(Mesh.PRIMITIVE_TRIANGLES)
	var center := Vector2(HIGHWAY_CENTER_X, PORTAL_HEIGHT * 0.36)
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
	var inner_start_z := portal_z + direction * 0.65
	var inner_end_z := end_z - direction * 0.5
	var inner_length := absf(inner_end_z - inner_start_z)
	var center_z := (inner_start_z + inner_end_z) * 0.5
	var wall_x := PORTAL_HALF_WIDTH - TUNNEL_WALL_THICKNESS * 0.5
	var wall_height := PORTAL_SPRING_HEIGHT
	# Side walls and all four support ribs are batched into one static mesh.
	var structure_surface := SurfaceTool.new()
	structure_surface.begin(Mesh.PRIMITIVE_TRIANGLES)
	_append_box(structure_surface, Vector3(HIGHWAY_CENTER_X - wall_x, wall_height * 0.5, center_z), Vector3(TUNNEL_WALL_THICKNESS, wall_height, inner_length))
	_append_box(structure_surface, Vector3(HIGHWAY_CENTER_X + wall_x, wall_height * 0.5, center_z), Vector3(TUNNEL_WALL_THICKNESS, wall_height, inner_length))
	for rib_index in range(4):
		var rib_z := portal_z + direction * (20.0 + float(rib_index) * 30.0)
		_append_tunnel_rib(structure_surface, rib_z)
	structure_surface.generate_normals()
	var structure := MeshInstance3D.new()
	structure.name = "TunnelInteriorStructure_%s" % _side_name(direction)
	structure.mesh = structure_surface.commit()
	structure.material_override = material
	structure.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	parent.add_child(structure)
	# A thin unshaded road tint sits below lane markings so the bore remains visibly darker without relying on costly real-time shadows.
	var road_darkening := _material(Color("#202526"), 1.0)
	road_darkening.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	_add_box(parent, "TunnelRoadDarkening_%s" % _side_name(direction), Vector3(HIGHWAY_CENTER_X, 0.165, center_z), Vector3(30.4, 0.006, inner_length), road_darkening)
	_add_tunnel_roof(parent, "TunnelInteriorRoof_%s" % _side_name(direction), inner_start_z, inner_end_z, material)

static func _add_tunnel_roof(parent: Node3D, node_name: String, start_z: float, end_z: float, material: Material) -> void:
	# One low-poly curved ceiling mesh replaces dozens of separate roof pieces.
	const CROSS_SEGMENTS := 24
	const LONG_SEGMENTS := 12
	var vertices := PackedVector3Array()
	for longitudinal in range(LONG_SEGMENTS + 1):
		var z := lerpf(start_z, end_z, float(longitudinal) / float(LONG_SEGMENTS))
		for cross in range(CROSS_SEGMENTS + 1):
			var t := float(cross) / float(CROSS_SEGMENTS)
			var x_offset := lerpf(-PORTAL_HALF_WIDTH + TUNNEL_WALL_THICKNESS, PORTAL_HALF_WIDTH - TUNNEL_WALL_THICKNESS, t)
			var normalized_x := x_offset / (PORTAL_HALF_WIDTH - TUNNEL_WALL_THICKNESS)
			var y := PORTAL_SPRING_HEIGHT + PORTAL_ROOF_RADIUS * sqrt(maxf(0.0, 1.0 - normalized_x * normalized_x))
			vertices.append(Vector3(HIGHWAY_CENTER_X + x_offset, y, z))
	var surface := SurfaceTool.new()
	surface.begin(Mesh.PRIMITIVE_TRIANGLES)
	for longitudinal in range(LONG_SEGMENTS):
		for cross in range(CROSS_SEGMENTS):
			var a := longitudinal * (CROSS_SEGMENTS + 1) + cross
			var b := a + 1
			var c := a + CROSS_SEGMENTS + 1
			var d := c + 1
			for vertex_index in [a, c, b, b, c, d]:
				surface.add_vertex(vertices[vertex_index])
	surface.generate_normals()
	var roof := MeshInstance3D.new()
	roof.name = node_name
	roof.mesh = surface.commit()
	roof.material_override = material
	roof.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	parent.add_child(roof)


static func _append_tunnel_rib(surface: SurfaceTool, z: float) -> void:
	var wall_x := PORTAL_HALF_WIDTH - TUNNEL_WALL_THICKNESS * 0.5
	_append_box(surface, Vector3(HIGHWAY_CENTER_X - wall_x, PORTAL_SPRING_HEIGHT * 0.5, z), Vector3(TUNNEL_WALL_THICKNESS * 0.7, PORTAL_SPRING_HEIGHT, 0.28))
	_append_box(surface, Vector3(HIGHWAY_CENTER_X + wall_x, PORTAL_SPRING_HEIGHT * 0.5, z), Vector3(TUNNEL_WALL_THICKNESS * 0.7, PORTAL_SPRING_HEIGHT, 0.28))
	for segment in range(20):
		var a0 := -PI * 0.5 + PI * float(segment) / 20.0
		var a1 := -PI * 0.5 + PI * float(segment + 1) / 20.0
		var p0 := Vector2(HIGHWAY_CENTER_X + sin(a0) * (PORTAL_HALF_WIDTH - TUNNEL_WALL_THICKNESS), PORTAL_SPRING_HEIGHT + cos(a0) * PORTAL_ROOF_RADIUS)
		var p1 := Vector2(HIGHWAY_CENTER_X + sin(a1) * (PORTAL_HALF_WIDTH - TUNNEL_WALL_THICKNESS), PORTAL_SPRING_HEIGHT + cos(a1) * PORTAL_ROOF_RADIUS)
		var midpoint := (p0 + p1) * 0.5
		var tangent := p1 - p0
		_append_box(surface, Vector3(midpoint.x, midpoint.y, z), Vector3(tangent.length() + 0.08, 0.55, 0.28), atan2(tangent.y, tangent.x))


static func _append_box(surface: SurfaceTool, center: Vector3, size: Vector3, rotation_z: float = 0.0) -> void:
	# Emit a 12-triangle box directly; this avoids runtime Mesh RID lookups and
	# lets all portal stones/ribs be combined into one Compatibility-safe mesh.
	var half := size * 0.5
	var local_vertices := [
		Vector3(-half.x, -half.y, -half.z),
		Vector3(half.x, -half.y, -half.z),
		Vector3(half.x, half.y, -half.z),
		Vector3(-half.x, half.y, -half.z),
		Vector3(-half.x, -half.y, half.z),
		Vector3(half.x, -half.y, half.z),
		Vector3(half.x, half.y, half.z),
		Vector3(-half.x, half.y, half.z)
	]
	var triangle_indices := [
		0, 2, 1, 0, 3, 2,
		4, 5, 6, 4, 6, 7,
		0, 4, 7, 0, 7, 3,
		1, 2, 6, 1, 6, 5,
		0, 1, 5, 0, 5, 4,
		3, 7, 6, 3, 6, 2
	]
	var rotation_basis := Basis(Vector3(0.0, 0.0, 1.0), rotation_z)
	for vertex_index in triangle_indices:
		surface.add_vertex(center + rotation_basis * local_vertices[vertex_index])
