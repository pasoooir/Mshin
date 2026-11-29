extends Node3D
## Procedural motorway mountain flanks and two open-bore tunnel portals.
## Road V3 remains the sole owner of asphalt and routing geometry.

const ROAD_SURFACE_Y := 0.164
const TUNNEL_LENGTH := 42.0
const TUNNEL_CLEAR_HEIGHT := 7.2
const MOUNTAIN_HEIGHT := 24.0
const MOUNTAIN_RADIUS_X := 28.0
const MOUNTAIN_RADIUS_Y := 20.0
const MOUNTAIN_RADIUS_Z := 390.0
const PORTAL_SEGMENTS := 24
const LONGITUDINAL_SEGMENTS := 12

var _highway_center_x := -55.0
var _highway_length := 700.0
var _road_envelope_width := 23.2

func configure(center_x: float, highway_length: float, road_envelope_width: float) -> void:
	_highway_center_x = center_x
	_highway_length = highway_length
	_road_envelope_width = road_envelope_width

func get_tunnel_specs() -> Array[Dictionary]:
	var half_length := _highway_length * 0.5
	var half_width := maxf(14.0, _road_envelope_width * 0.5 + 1.8)
	return [
		{"id": "north", "center": Vector3(_highway_center_x, ROAD_SURFACE_Y, -half_length + TUNNEL_LENGTH * 0.5), "length": TUNNEL_LENGTH, "half_width": half_width, "clear_height": TUNNEL_CLEAR_HEIGHT},
		{"id": "south", "center": Vector3(_highway_center_x, ROAD_SURFACE_Y, half_length - TUNNEL_LENGTH * 0.5), "length": TUNNEL_LENGTH, "half_width": half_width, "clear_height": TUNNEL_CLEAR_HEIGHT}
	]

func get_mountain_flank_centers() -> Array[Vector3]:
	var centers: Array[Vector3] = []
	for side in [-1.0, 1.0]:
		centers.append(Vector3(_highway_center_x + side * (_road_envelope_width * 0.5 + MOUNTAIN_RADIUS_X + 2.0), MOUNTAIN_HEIGHT * 0.42, 0.0))
	return centers

func _ready() -> void:
	if DisplayServer.get_name() == "headless":
		return
	_build_mountain_flanks()
	_build_tunnel_bores()

func _build_mountain_flanks() -> void:
	var half_length := _highway_length * 0.5
	for side in [-1.0, 1.0]:
		var mountain := MeshInstance3D.new()
		mountain.name = "HighwayMountainFlankWest" if side < 0.0 else "HighwayMountainFlankEast"
		var mesh := SphereMesh.new()
		mesh.radius = 1.0
		mesh.height = 2.0
		mesh.radial_segments = 32
		mesh.rings = 16
		mountain.mesh = mesh
		mountain.position = Vector3(_highway_center_x + side * (_road_envelope_width * 0.5 + MOUNTAIN_RADIUS_X + 2.0), MOUNTAIN_HEIGHT * 0.42, 0.0)
		mountain.scale = Vector3(MOUNTAIN_RADIUS_X, MOUNTAIN_RADIUS_Y, MOUNTAIN_RADIUS_Z)
		mountain.material_override = _mountain_material()
		mountain.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_ON
		add_child(mountain)
		# A second shoulder mound softens the ridge termination beyond each portal.
		for end_sign in [-1.0, 1.0]:
			var shoulder := MeshInstance3D.new()
			shoulder.name = "MountainPortalShoulder_%s_%s" % ["west" if side < 0.0 else "east", "north" if end_sign < 0.0 else "south"]
			var shoulder_mesh := SphereMesh.new()
			shoulder_mesh.radius = 1.0
			shoulder_mesh.height = 2.0
			shoulder_mesh.radial_segments = 20
			shoulder_mesh.rings = 10
			shoulder.mesh = shoulder_mesh
			shoulder.position = Vector3(_highway_center_x + side * (_road_envelope_width * 0.5 + 25.0), 7.0, end_sign * (half_length - 8.0))
			shoulder.scale = Vector3(23.0, 17.0, 38.0)
			shoulder.material_override = _mountain_material()
			shoulder.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_ON
			add_child(shoulder)

func _build_tunnel_bores() -> void:
	for spec in get_tunnel_specs():
		var tunnel := Node3D.new()
		tunnel.name = "HighwayTunnel_%s" % str(spec["id"]).capitalize()
		tunnel.position = spec["center"]
		add_child(tunnel)
		var half_width: float = spec["half_width"]
		var half_length: float = float(spec["length"]) * 0.5
		_add_tunnel_arch(tunnel, half_width, float(spec["clear_height"]), half_length)
		var wall_material := _tunnel_concrete_material()
		for side in [-1.0, 1.0]:
			var wall := MeshInstance3D.new()
			wall.name = "TunnelSideWall"
			var wall_mesh := BoxMesh.new()
			wall_mesh.size = Vector3(0.8, float(spec["clear_height"]), float(spec["length"]))
			wall.mesh = wall_mesh
			wall.position = Vector3(side * (half_width - 0.4), float(spec["clear_height"]) * 0.5, 0.0)
			wall.material_override = wall_material
			tunnel.add_child(wall)
		_add_portal_frame(tunnel, half_width, float(spec["clear_height"]), -half_length)
		_add_portal_frame(tunnel, half_width, float(spec["clear_height"]), half_length)

func _add_tunnel_arch(parent: Node3D, half_width: float, clear_height: float, half_length: float) -> void:
	var surface := SurfaceTool.new()
	surface.begin(Mesh.PRIMITIVE_TRIANGLES)
	for segment in range(PORTAL_SEGMENTS):
		var a0 := PI * float(segment) / PORTAL_SEGMENTS
		var a1 := PI * float(segment + 1) / PORTAL_SEGMENTS
		for depth in range(LONGITUDINAL_SEGMENTS):
			var z0 := lerpf(-half_length, half_length, float(depth) / LONGITUDINAL_SEGMENTS)
			var z1 := lerpf(-half_length, half_length, float(depth + 1) / LONGITUDINAL_SEGMENTS)
			var p00 := Vector3(cos(a0) * half_width, sin(a0) * clear_height, z0)
			var p10 := Vector3(cos(a1) * half_width, sin(a1) * clear_height, z0)
			var p01 := Vector3(cos(a0) * half_width, sin(a0) * clear_height, z1)
			var p11 := Vector3(cos(a1) * half_width, sin(a1) * clear_height, z1)
			surface.add_vertex(p00)
			surface.add_vertex(p01)
			surface.add_vertex(p10)
			surface.add_vertex(p10)
			surface.add_vertex(p01)
			surface.add_vertex(p11)
	surface.generate_normals()
	var arch := MeshInstance3D.new()
	arch.name = "ContinuousTunnelRoof"
	arch.mesh = surface.commit()
	arch.material_override = _tunnel_concrete_material()
	arch.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_ON
	parent.add_child(arch)

func _add_portal_frame(parent: Node3D, half_width: float, clear_height: float, z: float) -> void:
	var frame := MeshInstance3D.new()
	frame.name = "TunnelPortalRim"
	var rim := BoxMesh.new()
	rim.size = Vector3(0.72, 0.72, 0.9)
	frame.mesh = rim
	frame.position = Vector3(0.0, clear_height + 0.34, z)
	frame.material_override = _tunnel_concrete_material()
	parent.add_child(frame)
	for side in [-1.0, 1.0]:
		var pier := MeshInstance3D.new()
		pier.name = "TunnelPortalPier"
		var pier_mesh := BoxMesh.new()
		pier_mesh.size = Vector3(0.9, clear_height + 0.4, 1.0)
		pier.mesh = pier_mesh
		pier.position = Vector3(side * (half_width - 0.45), (clear_height + 0.4) * 0.5, z)
		pier.material_override = _tunnel_concrete_material()
		parent.add_child(pier)

func _mountain_material() -> StandardMaterial3D:
	var material := StandardMaterial3D.new()
	material.albedo_color = Color("#657A55")
	material.roughness = 1.0
	return material

func _tunnel_concrete_material() -> StandardMaterial3D:
	var material := StandardMaterial3D.new()
	material.albedo_color = Color("#777F80")
	material.roughness = 0.94
	return material
