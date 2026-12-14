extends RefCounted
class_name HighwayTunnelPortals

# Paired portals are cut into the existing north/south perimeter ridges.
# Highway geometry, coordinates and the independent two-way traffic loop stay unchanged.
const HIGHWAY_CENTER_X := -85.0
const HIGHWAY_END_Z := 350.0
const PORTAL_OFFSET_Z := 320.0
const PORTAL_HALF_WIDTH := 31.5
const PORTAL_HEIGHT := 13.0
const TUNNEL_LENGTH := 30.0
const ARCH_SEGMENTS := 24
const LIGHT_COUNT_PER_TUNNEL := 3

static func build(parent: Node3D) -> Node3D:
	var root := Node3D.new()
	root.name = "HighwayTunnelPortals"
	parent.add_child(root)
	for direction in [-1.0, 1.0]:
		_build_portal(root, float(direction))
	return root


static func _build_portal(root: Node3D, direction: float) -> void:
	var side := _side_name(direction)
	var portal_z := direction * PORTAL_OFFSET_Z
	var end_z := direction * HIGHWAY_END_Z
	var stone_material := _material(Color("#A69A82"), 0.96)
	var inner_material := _material(Color("#77766D"), 0.98)
	inner_material.emission_enabled = true
	inner_material.emission = Color("#292B28")
	inner_material.emission_energy_multiplier = 0.35
	var dark_material := _material(Color("#020304"), 1.0)
	dark_material.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	dark_material.cull_mode = BaseMaterial3D.CULL_DISABLED
	var rock_materials: Array[StandardMaterial3D] = [
		_material(Color("#77766D"), 1.0),
		_material(Color("#898477"), 1.0),
		_material(Color("#666B65"), 1.0)
	]
	_add_arch_ring(root, "TunnelPortalStone_%s" % side, portal_z, stone_material, 1.25)
	_add_tunnel_interior(root, direction, portal_z, end_z, inner_material)
	_add_tunnel_ceiling(root, direction, portal_z, end_z, inner_material)
	_add_dark_arch(root, "TunnelExitDarkArch_%s" % side, end_z, dark_material)
	_add_tunnel_lights(root, direction, portal_z)
	_add_tunnel_collision(root, direction, portal_z)
	_add_portal_rocks(root, direction, portal_z, rock_materials)
	_add_mountain_mass(root, direction, portal_z, rock_materials)
	_add_tunnel_lamp_fixtures(root, direction, portal_z)
	_add_box(root, "TunnelRoadEndShadow_%s" % side, Vector3(HIGHWAY_CENTER_X, 0.19, end_z), Vector3(PORTAL_HALF_WIDTH * 2.0 - 1.0, 0.025, 0.12), dark_material)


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
	var left_x := HIGHWAY_CENTER_X - PORTAL_HALF_WIDTH
	var right_x := HIGHWAY_CENTER_X + PORTAL_HALF_WIDTH
	_add_box(parent, node_name + "_LeftPier", Vector3(left_x, PORTAL_HEIGHT * 0.5, portal_z), Vector3(1.45, PORTAL_HEIGHT, depth), material)
	_add_box(parent, node_name + "_RightPier", Vector3(right_x, PORTAL_HEIGHT * 0.5, portal_z), Vector3(1.45, PORTAL_HEIGHT, depth), material)
	var radius_x := PORTAL_HALF_WIDTH
	var radius_y := PORTAL_HEIGHT * 0.76
	var base_y := PORTAL_HEIGHT * 0.24
	for segment in range(ARCH_SEGMENTS):
		var a0 := -PI * 0.5 + PI * float(segment) / float(ARCH_SEGMENTS)
		var a1 := -PI * 0.5 + PI * float(segment + 1) / float(ARCH_SEGMENTS)
		var p0 := Vector2(HIGHWAY_CENTER_X + sin(a0) * radius_x, base_y + cos(a0) * radius_y)
		var p1 := Vector2(HIGHWAY_CENTER_X + sin(a1) * radius_x, base_y + cos(a1) * radius_y)
		var midpoint := (p0 + p1) * 0.5
		var tangent := p1 - p0
		_add_box(parent, node_name + "_Crown_%02d" % segment, Vector3(midpoint.x, midpoint.y, portal_z), Vector3(tangent.length() + 0.12, 1.05, depth), material, atan2(tangent.y, tangent.x))


static func _add_dark_arch(parent: Node3D, node_name: String, portal_z: float, material: Material) -> void:
	var points := PackedVector2Array()
	points.append(Vector2(HIGHWAY_CENTER_X - PORTAL_HALF_WIDTH + 0.8, 0.12))
	points.append(Vector2(HIGHWAY_CENTER_X + PORTAL_HALF_WIDTH - 0.8, 0.12))
	for segment in range(ARCH_SEGMENTS + 1):
		var angle := PI * 0.5 - PI * float(segment) / float(ARCH_SEGMENTS)
		points.append(Vector2(HIGHWAY_CENTER_X + sin(angle) * (PORTAL_HALF_WIDTH - 0.8), PORTAL_HEIGHT * 0.24 + cos(angle) * (PORTAL_HEIGHT * 0.76 - 0.7)))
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
	var side := _side_name(direction)
	var center_z := (portal_z + end_z) * 0.5
	var length := absf(end_z - portal_z) + 0.25
	_add_box(parent, "TunnelInteriorLeft_%s" % side, Vector3(HIGHWAY_CENTER_X - PORTAL_HALF_WIDTH + 0.7, PORTAL_HEIGHT * 0.48, center_z), Vector3(1.4, PORTAL_HEIGHT * 0.96, length), material)
	_add_box(parent, "TunnelInteriorRight_%s" % side, Vector3(HIGHWAY_CENTER_X + PORTAL_HALF_WIDTH - 0.7, PORTAL_HEIGHT * 0.48, center_z), Vector3(1.4, PORTAL_HEIGHT * 0.96, length), material)
	for rib_index in range(9):
		var z := portal_z + direction * (2.0 + float(rib_index) * 3.25)
		_add_arch_ring(parent, "TunnelInteriorRib_%s_%d" % [side, rib_index], z, material, 0.28)


static func _add_tunnel_ceiling(parent: Node3D, direction: float, portal_z: float, end_z: float, material: Material) -> void:
	var surface := SurfaceTool.new()
	surface.begin(Mesh.PRIMITIVE_TRIANGLES)
	var length_segments := 8
	var radius_x := PORTAL_HALF_WIDTH - 1.0
	var radius_y := PORTAL_HEIGHT * 0.76 - 0.35
	var base_y := PORTAL_HEIGHT * 0.24
	for length_index in range(length_segments):
		var z0 := lerpf(portal_z, end_z, float(length_index) / float(length_segments))
		var z1 := lerpf(portal_z, end_z, float(length_index + 1) / float(length_segments))
		for arc_index in range(ARCH_SEGMENTS):
			var a0 := -PI * 0.5 + PI * float(arc_index) / float(ARCH_SEGMENTS)
			var a1 := -PI * 0.5 + PI * float(arc_index + 1) / float(ARCH_SEGMENTS)
			var p0 := Vector2(HIGHWAY_CENTER_X + sin(a0) * radius_x, base_y + cos(a0) * radius_y)
			var p1 := Vector2(HIGHWAY_CENTER_X + sin(a1) * radius_x, base_y + cos(a1) * radius_y)
			for point in [Vector3(p0.x, p0.y, z0), Vector3(p1.x, p1.y, z0), Vector3(p0.x, p0.y, z1), Vector3(p1.x, p1.y, z0), Vector3(p1.x, p1.y, z1), Vector3(p0.x, p0.y, z1)]:
				surface.add_vertex(point)
	surface.generate_normals()
	var ceiling := MeshInstance3D.new()
	ceiling.name = "TunnelCeiling_%s" % _side_name(direction)
	ceiling.mesh = surface.commit()
	ceiling.material_override = material
	if material is StandardMaterial3D:
		(material as StandardMaterial3D).cull_mode = BaseMaterial3D.CULL_DISABLED
	ceiling.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	parent.add_child(ceiling)


static func _add_tunnel_lights(parent: Node3D, direction: float, portal_z: float) -> void:
	for light_index in range(LIGHT_COUNT_PER_TUNNEL):
		var light := OmniLight3D.new()
		light.name = "TunnelLight_%s_%d" % [_side_name(direction), light_index]
		light.position = Vector3(HIGHWAY_CENTER_X, PORTAL_HEIGHT - 2.0, portal_z + direction * (5.0 + float(light_index) * 9.0))
		light.light_color = Color("#FFDDA6")
		light.light_energy = 2.4
		light.omni_range = 24.0
		light.shadow_enabled = false
		parent.add_child(light)


static func _add_tunnel_collision(parent: Node3D, direction: float, portal_z: float) -> void:
	var body := StaticBody3D.new()
	body.name = "TunnelCollision_%s" % _side_name(direction)
	body.collision_layer = 1
	body.collision_mask = 1
	var center_z := portal_z + direction * TUNNEL_LENGTH * 0.5
	for side in [-1.0, 1.0]:
		var wall_shape := BoxShape3D.new()
		wall_shape.size = Vector3(1.6, PORTAL_HEIGHT, TUNNEL_LENGTH)
		var wall_collision := CollisionShape3D.new()
		wall_collision.shape = wall_shape
		wall_collision.position = Vector3(HIGHWAY_CENTER_X + side * (PORTAL_HALF_WIDTH - 0.5), PORTAL_HEIGHT * 0.5, center_z)
		body.add_child(wall_collision)
	var roof_shape := BoxShape3D.new()
	roof_shape.size = Vector3(PORTAL_HALF_WIDTH * 2.0, 1.2, TUNNEL_LENGTH)
	var roof_collision := CollisionShape3D.new()
	roof_collision.shape = roof_shape
	roof_collision.position = Vector3(HIGHWAY_CENTER_X, PORTAL_HEIGHT + 0.15, center_z)
	body.add_child(roof_collision)
	parent.add_child(body)



static func _add_tunnel_lamp_fixtures(parent: Node3D, direction: float, portal_z: float) -> void:
	var lamp_material := StandardMaterial3D.new()
	lamp_material.albedo_color = Color("#FFE7B8")
	lamp_material.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	lamp_material.emission_enabled = true
	lamp_material.emission = Color("#FFCA78")
	lamp_material.emission_energy_multiplier = 3.2
	for index in range(LIGHT_COUNT_PER_TUNNEL):
		var fixture := MeshInstance3D.new()
		fixture.name = "TunnelLampFixture_%s_%d" % [_side_name(direction), index]
		var mesh := BoxMesh.new()
		mesh.size = Vector3(2.4, 0.24, 0.9)
		fixture.mesh = mesh
		fixture.position = Vector3(HIGHWAY_CENTER_X, PORTAL_HEIGHT - 1.6, portal_z + direction * (5.0 + float(index) * 9.0))
		fixture.material_override = lamp_material
		fixture.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		parent.add_child(fixture)


static func _add_mountain_mass(parent: Node3D, direction: float, portal_z: float, materials: Array[StandardMaterial3D]) -> void:
	# The ridge is an open terrain shell. Its tunnel cutout intentionally leaves
	# a full-width corridor, so close the exposed shell around that corridor with
	# overlapping low-poly rock masses. Keep every inner rock edge outside the
	# 63 m road aperture and place the crown above the portal arch.
	var side := _side_name(direction)
	var mass := Node3D.new()
	mass.name = "TunnelMountainMass_%s" % side
	parent.add_child(mass)
	var specs := [
		{"offset": Vector3(-62.0, 9.0, 15.0), "scale": Vector3(30.0, 13.0, 42.0), "material": 0},
		{"offset": Vector3(62.0, 9.0, 15.0), "scale": Vector3(30.0, 13.0, 42.0), "material": 1},
		{"offset": Vector3(0.0, 48.0, 18.0), "scale": Vector3(92.0, 38.0, 48.0), "material": 2},
		{"offset": Vector3(-112.0, 20.0, 28.0), "scale": Vector3(62.0, 28.0, 52.0), "material": 1},
		{"offset": Vector3(112.0, 20.0, 28.0), "scale": Vector3(62.0, 28.0, 52.0), "material": 0},
		{"offset": Vector3(0.0, 16.0, 48.0), "scale": Vector3(112.0, 22.0, 34.0), "material": 1}
	]
	for index in range(specs.size()):
		var spec: Dictionary = specs[index]
		var boulder := MeshInstance3D.new()
		boulder.name = "TunnelMountainBoulder_%s_%d" % [side, index]
		var mesh := SphereMesh.new()
		mesh.radial_segments = 9
		mesh.rings = 5
		mesh.radius = 1.0
		mesh.height = 1.6
		boulder.mesh = mesh
		boulder.position = Vector3(
			HIGHWAY_CENTER_X + float(spec.offset.x),
			float(spec.offset.y),
			portal_z + direction * float(spec.offset.z)
		)
		boulder.scale = spec.scale
		boulder.material_override = materials[int(spec.material)]
		boulder.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		mass.add_child(boulder)

static func _add_portal_rocks(parent: Node3D, direction: float, portal_z: float, materials: Array[StandardMaterial3D]) -> void:
	var side := _side_name(direction)
	var rock_specs := [
		Vector3(-1.0, 1.0, -1.2), Vector3(-1.0, 2.2, 1.0), Vector3(-1.0, 0.8, 2.4),
		Vector3(1.0, 1.0, -1.0), Vector3(1.0, 2.4, 1.3), Vector3(1.0, 0.75, 2.5)
	]
	for index in range(rock_specs.size()):
		var spec: Vector3 = rock_specs[index]
		var rock := MeshInstance3D.new()
		rock.name = "TunnelPortalRock_%s_%d" % [side, index]
		var mesh := SphereMesh.new()
		mesh.radial_segments = 8
		mesh.rings = 4
		mesh.radius = 1.0
		mesh.height = 1.6
		rock.mesh = mesh
		rock.scale = Vector3(2.2 + float(index % 3) * 0.6, 1.1 + float(index % 2) * 0.5, 1.6 + float(index % 2) * 0.45)
		rock.position = Vector3(HIGHWAY_CENTER_X + spec.x * (PORTAL_HALF_WIDTH + 2.5 + float(index % 2) * 1.8), spec.y, portal_z + direction * spec.z)
		rock.material_override = materials[index % materials.size()]
		rock.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		parent.add_child(rock)
