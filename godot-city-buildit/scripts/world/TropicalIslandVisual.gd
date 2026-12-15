extends Node3D

# Lightweight stylized island landmark for the Compatibility renderer.
# The scene uses a small set of shared meshes and MultiMesh batches so the
# distant island stays inexpensive on mobile and WebGL.

const PALM_POSITIONS := [
	Vector2(-10.0, -5.0),
	Vector2(-7.0, 4.0),
	Vector2(3.0, 6.0),
	Vector2(10.0, 3.0)
]

var _materials: Dictionary = {}


func _ready() -> void:
	_create_materials()
	_build_island_ground()
	_build_coastal_rocks()
	_build_lighthouse()
	_build_dock()
	_build_palms()
	_build_shrubs()


func _create_materials() -> void:
	_materials = {
		"sand": _make_material(Color("#E2C58F")),
		"grass": _make_material(Color("#4D8B4F")),
		"rock": _make_material(Color("#596863")),
		"wood": _make_material(Color("#825330")),
		"ivory": _make_material(Color("#EFE8D0")),
		"red": _make_material(Color("#BE4134")),
		"glass": _make_emissive_material(Color("#FFD078")),
		"leaf": _make_material(Color("#27703E")),
		"trunk": _make_material(Color("#745031"))
	}


func _make_material(color: Color) -> StandardMaterial3D:
	var material := StandardMaterial3D.new()
	material.albedo_color = color
	material.roughness = 0.92
	return material


func _make_emissive_material(color: Color) -> StandardMaterial3D:
	var material := _make_material(color)
	material.emission_enabled = true
	material.emission = color * 0.45
	material.emission_energy_multiplier = 0.7
	return material


func _add_mesh(node_name: String, mesh: Mesh, material_key: String, mesh_position: Vector3, mesh_scale: Vector3 = Vector3.ONE) -> MeshInstance3D:
	var instance := MeshInstance3D.new()
	instance.name = node_name
	instance.mesh = mesh
	instance.position = mesh_position
	instance.scale = mesh_scale
	instance.material_override = _materials[material_key]
	instance.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_ON
	add_child(instance)
	return instance


func _add_multimesh(node_name: String, mesh: Mesh, material_key: String, transforms: Array[Transform3D]) -> MultiMeshInstance3D:
	var multimesh := MultiMesh.new()
	multimesh.transform_format = MultiMesh.TRANSFORM_3D
	multimesh.mesh = mesh
	multimesh.instance_count = transforms.size()
	for index in range(transforms.size()):
		multimesh.set_instance_transform(index, transforms[index])
	var instance := MultiMeshInstance3D.new()
	instance.name = node_name
	instance.multimesh = multimesh
	instance.material_override = _materials[material_key]
	instance.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_ON
	add_child(instance)
	return instance


func _scaled_transform(position: Vector3, scale: Vector3) -> Transform3D:
	return Transform3D(Basis.from_scale(scale), position)


func _basis_aligned_to_y(direction: Vector3, scale: Vector3) -> Basis:
	var y_axis := direction.normalized()
	var reference := Vector3.FORWARD
	if absf(y_axis.dot(reference)) > 0.92:
		reference = Vector3.RIGHT
	var x_axis := reference.cross(y_axis).normalized()
	var z_axis := x_axis.cross(y_axis).normalized()
	return Basis(x_axis, y_axis, z_axis).scaled(scale)


func _segment_transform(start: Vector3, finish: Vector3, radius: float) -> Transform3D:
	var direction := finish - start
	var length := direction.length()
	return Transform3D(
		_basis_aligned_to_y(direction, Vector3(radius, length, radius)),
		(start + finish) * 0.5
	)


func _build_island_ground() -> void:
	var sand := SphereMesh.new()
	sand.radius = 1.0
	sand.height = 2.0
	sand.radial_segments = 24
	sand.rings = 12
	_add_mesh("SandyIslandFoundation", sand, "sand", Vector3(0.0, 1.2, 0.0), Vector3(19.0, 3.8, 13.2))

	var grass := SphereMesh.new()
	grass.radius = 1.0
	grass.height = 2.0
	grass.radial_segments = 20
	grass.rings = 10
	_add_mesh("RaisedGrassland", grass, "grass", Vector3(0.0, 3.25, -0.1), Vector3(15.5, 2.1, 10.6))


func _build_coastal_rocks() -> void:
	var rock_mesh := SphereMesh.new()
	rock_mesh.radial_segments = 8
	rock_mesh.rings = 4
	var transforms: Array[Transform3D] = []
	for index in range(8):
		var angle := TAU * float(index) / 8.0
		var radius := 16.7 + sin(float(index) * 2.1) * 0.8
		var position := Vector3(cos(angle) * radius, 0.25, sin(angle) * radius * 0.69)
		var scale := Vector3(1.0 + fmod(float(index) * 0.37, 0.8), 0.65 + fmod(float(index) * 0.19, 0.35), 0.85 + fmod(float(index) * 0.23, 0.7))
		transforms.append(_scaled_transform(position, scale))
	_add_multimesh("CoastalRocks", rock_mesh, "rock", transforms)


func _build_lighthouse() -> void:
	var tower := CylinderMesh.new()
	tower.top_radius = 0.78
	tower.bottom_radius = 1.05
	tower.height = 7.0
	tower.radial_segments = 12
	_add_mesh("LighthouseTower", tower, "ivory", Vector3(6.5, 7.5, -3.0))

	var stripe := CylinderMesh.new()
	stripe.top_radius = 0.96
	stripe.bottom_radius = 0.99
	stripe.height = 0.42
	stripe.radial_segments = 12
	_add_mesh("LighthouseLowerRedBand", stripe, "red", Vector3(6.5, 5.2, -3.0))
	_add_mesh("LighthouseUpperRedBand", stripe, "red", Vector3(6.5, 7.2, -3.0))

	var gallery := CylinderMesh.new()
	gallery.top_radius = 1.2
	gallery.bottom_radius = 1.2
	gallery.height = 0.25
	gallery.radial_segments = 12
	_add_mesh("LighthouseGallery", gallery, "wood", Vector3(6.5, 11.05, -3.0))

	var lantern := CylinderMesh.new()
	lantern.top_radius = 0.78
	lantern.bottom_radius = 0.78
	lantern.height = 1.15
	lantern.radial_segments = 12
	_add_mesh("LighthouseLanternRoom", lantern, "glass", Vector3(6.5, 11.75, -3.0))

	var roof := CylinderMesh.new()
	roof.top_radius = 0.08
	roof.bottom_radius = 0.98
	roof.height = 0.85
	roof.radial_segments = 12
	_add_mesh("LighthouseRoof", roof, "red", Vector3(6.5, 12.75, -3.0))

	var beacon := OmniLight3D.new()
	beacon.name = "LighthouseBeacon"
	beacon.position = Vector3(6.5, 11.8, -3.0)
	beacon.light_color = Color("#FFD78A")
	beacon.light_energy = 0.7
	beacon.omni_range = 14.0
	beacon.shadow_enabled = false
	add_child(beacon)


func _build_dock() -> void:
	var plank := BoxMesh.new()
	plank.size = Vector3(0.82, 0.18, 2.8)
	var planks: Array[Transform3D] = []
	for index in range(4):
		planks.append(_scaled_transform(Vector3(13.4 + float(index) * 0.85, 0.35, -5.5), Vector3.ONE))
	_add_multimesh("TimberDockDeck", plank, "wood", planks)

	var piling := CylinderMesh.new()
	piling.top_radius = 0.14
	piling.bottom_radius = 0.14
	piling.height = 1.25
	piling.radial_segments = 7
	var pilings: Array[Transform3D] = []
	for x_position in [13.1, 16.7]:
		for z_position in [-6.6, -4.4]:
			pilings.append(_scaled_transform(Vector3(x_position, -0.15, z_position), Vector3.ONE))
	_add_multimesh("TimberDockPiles", piling, "wood", pilings)

	var crossbeam := BoxMesh.new()
	crossbeam.size = Vector3(5.0, 0.18, 0.18)
	_add_mesh("TimberDockCrossbeam", crossbeam, "wood", Vector3(15.2, 0.38, -5.5))


func _build_palms() -> void:
	var trunk_mesh := CylinderMesh.new()
	trunk_mesh.top_radius = 0.16
	trunk_mesh.bottom_radius = 0.28
	trunk_mesh.height = 1.0
	trunk_mesh.radial_segments = 7
	var trunks: Array[Transform3D] = []
	var frond_mesh := CylinderMesh.new()
	frond_mesh.top_radius = 0.015
	frond_mesh.bottom_radius = 0.15
	frond_mesh.height = 1.0
	frond_mesh.radial_segments = 6
	var fronds: Array[Transform3D] = []

	for palm_index in range(PALM_POSITIONS.size()):
		var palm_position: Vector2 = PALM_POSITIONS[palm_index]
		var base := Vector3(palm_position.x, 4.0, palm_position.y)
		var lean := -0.55 if palm_index % 2 == 0 else 0.55
		var crown := base + Vector3(lean, 6.6, 0.25)
		trunks.append(_segment_transform(base, crown, 0.26))
		for frond_index in range(5):
			var angle := TAU * float(frond_index) / 5.0 + float(palm_index) * 0.43
			var reach := 3.0 + fmod(float(palm_index + frond_index) * 0.31, 0.75)
			var tip := crown + Vector3(cos(angle) * reach, -0.85, sin(angle) * reach * 0.72)
			fronds.append(_segment_transform(crown, tip, 0.15))

	_add_multimesh("PalmTreeTrunks", trunk_mesh, "trunk", trunks)
	_add_multimesh("PalmFronds", frond_mesh, "leaf", fronds)


func _build_shrubs() -> void:
	var shrub_mesh := SphereMesh.new()
	shrub_mesh.radial_segments = 8
	shrub_mesh.rings = 4
	var shrubs: Array[Transform3D] = [
		_scaled_transform(Vector3(-8.0, 4.4, -1.0), Vector3(1.0, 0.62, 0.85)),
		_scaled_transform(Vector3(-4.0, 4.5, 7.0), Vector3(0.9, 0.55, 0.75)),
		_scaled_transform(Vector3(8.0, 4.5, 6.0), Vector3(1.0, 0.58, 0.8))
	]
	_add_multimesh("TropicalShrubs", shrub_mesh, "leaf", shrubs)
