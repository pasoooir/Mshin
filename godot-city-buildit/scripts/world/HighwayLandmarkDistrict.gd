extends Node3D
class_name HighwayLandmarkDistrict
## Landmark cluster on the western verge of the existing coastal motorway.
## Uses the locally authored LA showcase building archetypes and local Godot meshes only.

const TOWER_SCENES: Array[PackedScene] = [
	preload("res://assets/models/residential/la_glass_tower.tscn"),
	preload("res://assets/models/residential/la_dome_tower.tscn"),
	preload("res://assets/models/commercial/la_office_tower.tscn")
]

const DISTRICT_CENTER := Vector3(-164.0, 0.0, 4.0)
const DISTRICT_HALF_EXTENTS := Vector2(48.0, 66.0)
const BILLBOARD_POSITION := Vector3(-127.0, 0.0, 42.0)
const TOWER_ASSET_TYPES := ["la_glass_tower", "la_dome_tower", "la_office_tower"]
const TOWER_SCALES := [5.2, 4.8, 5.5]
const TOWER_Z_OFFSETS := [-28.0, 0.0, 28.0]


static func build(parent: Node3D) -> Node3D:
	var existing := parent.get_node_or_null("HighwayLandmarkDistrict") as Node3D
	if existing != null:
		return existing
	var district := HighwayLandmarkDistrict.new()
	district.name = "HighwayLandmarkDistrict"
	parent.add_child(district)
	return district


func _ready() -> void:
	# The landmark is a purely visual showcase. Its PackedScene and placement
	# contracts are checked by smoke tests; instantiate geometry only with a
	# real renderer to avoid null mesh RIDs in Godot's headless dummy backend.
	if DisplayServer.get_name() == "headless":
		return
	_build_forecourt()
	_build_towers()
	_build_billboard()
	_build_landscaping()


func _material(color: Color, roughness: float = 0.82, metallic: float = 0.0) -> StandardMaterial3D:
	var material := StandardMaterial3D.new()
	material.albedo_color = color
	material.roughness = roughness
	material.metallic = metallic
	return material


func _add_box(parent: Node3D, node_name: String, dimensions: Vector3, world_position: Vector3, material: Material, cast_shadow: bool = false) -> MeshInstance3D:
	var instance := MeshInstance3D.new()
	instance.name = node_name
	var mesh := BoxMesh.new()
	mesh.size = dimensions
	instance.mesh = mesh
	instance.position = world_position
	instance.material_override = material
	instance.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_ON if cast_shadow else GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	parent.add_child(instance)
	return instance


func _build_forecourt() -> void:
	var pavement := _material(Color("#777D7C"), 0.94)
	var dark_paving := _material(Color("#555F61"), 0.96)
	var white_paint := _material(Color("#E7E4D8"), 0.82)
	_add_box(self, "LandmarkPavedCampus", Vector3(82.0, 0.22, 112.0), DISTRICT_CENTER + Vector3(0.0, -0.12, 0.0), pavement)
	_add_box(self, "LandmarkFrontApron", Vector3(13.0, 0.10, 92.0), Vector3(-122.5, 0.025, 4.0), dark_paving)
	# A restrained parking court gives the towers a believable street-level base.
	for row in range(2):
		var z_base := -39.0 + float(row) * 14.0
		for slot in range(8):
			var z := z_base + float(slot) * 3.4
			_add_box(self, "ParkingBay_%d_%d" % [row, slot], Vector3(0.075, 0.025, 2.65), Vector3(-145.0 + float(row) * 7.0, 0.025, z), white_paint)
	_add_box(self, "PedestrianPromenade", Vector3(5.0, 0.12, 104.0), Vector3(-119.0, 0.07, 4.0), _material(Color("#B9B6A9"), 0.95))


func _build_towers() -> void:
	for index in range(TOWER_SCENES.size()):
		# Use the project's reusable Godot PackedScene building templates.
		var tower := TOWER_SCENES[index].instantiate() as Node3D
		if tower == null:
			push_error("[HighwayLandmarkDistrict] Tower template could not be instantiated: " + str(TOWER_ASSET_TYPES[index]))
			continue
		tower.name = "ShowcaseTower_%02d" % (index + 1)
		var scale_factor := float(TOWER_SCALES[index])
		tower.scale = Vector3.ONE * scale_factor
		tower.position = Vector3(-166.0 + (4.0 if index == 1 else 0.0), 0.0, float(TOWER_Z_OFFSETS[index]))
		add_child(tower)
		# Keep authored 3D facade details, but avoid many mobile shadow casters.
		_set_shadow_policy(tower)


func _set_shadow_policy(root: Node) -> void:
	for child in root.get_children():
		if child is GeometryInstance3D:
			(child as GeometryInstance3D).cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		_set_shadow_policy(child)


func _build_billboard() -> void:
	var steel := _material(Color("#48535A"), 0.42, 0.68)
	var concrete := _material(Color("#9A9A90"), 0.92)
	var frame := _material(Color("#D4D8D7"), 0.38, 0.72)
	var screen_material := _material(Color("#8BC8E8"), 0.28, 0.12)
	_add_box(self, "BillboardConcreteFooting", Vector3(3.2, 0.65, 22.0), BILLBOARD_POSITION + Vector3(0.0, 0.325, 0.0), concrete)
	for side in [-1.0, 1.0]:
		_add_box(self, "BillboardSteelLeg_%s" % ("A" if side < 0.0 else "B"), Vector3(0.72, 11.2, 0.82), BILLBOARD_POSITION + Vector3(0.0, 5.6, side * 7.6), steel)
		_add_box(self, "BillboardLegBrace_%s" % ("A" if side < 0.0 else "B"), Vector3(0.55, 0.55, 11.0), BILLBOARD_POSITION + Vector3(0.0, 5.8, side * 7.6), steel)
	_add_box(self, "BillboardRearServiceFrame", Vector3(0.85, 9.2, 19.2), BILLBOARD_POSITION + Vector3(0.0, 13.4, 0.0), steel)
	_add_box(self, "BillboardDisplayPanel", Vector3(0.72, 8.6, 18.4), BILLBOARD_POSITION + Vector3(0.48, 13.4, 0.0), frame)
	# The display faces the motorway (+X). It is a 3D emissive panel, not a
	# camera-facing sprite or a flat billboard image.
	var screen := QuadMesh.new()
	screen.size = Vector2(17.3, 7.5)
	var screen_instance := MeshInstance3D.new()
	screen_instance.name = "BillboardEmissiveDisplay"
	screen_instance.mesh = screen
	screen_instance.position = BILLBOARD_POSITION + Vector3(0.855, 13.4, 0.0)
	screen_instance.rotation.y = PI * 0.5
	screen_material.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	screen_material.emission_enabled = true
	screen_material.emission = Color("#6EAED6")
	screen_material.emission_energy_multiplier = 0.42
	screen_instance.material_override = screen_material
	screen_instance.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(screen_instance)
	var skyline_material := _material(Color("#315A78"), 0.78)
	var skyline_heights := [2.0, 3.8, 2.7, 5.1, 6.0, 3.1, 4.5, 2.4, 3.7, 5.4, 2.6]
	for index in range(skyline_heights.size()):
		var height := float(skyline_heights[index])
		var z := -7.3 + float(index) * 1.45
		_add_box(self, "BillboardSkyline_%02d" % index, Vector3(0.16, height, 0.72), BILLBOARD_POSITION + Vector3(0.94, 10.1 + height * 0.5, z), skyline_material)
	_add_box(self, "BillboardDisplayLowerBand", Vector3(0.12, 0.65, 16.7), BILLBOARD_POSITION + Vector3(0.96, 9.9, 0.0), _material(Color("#233D54"), 0.62))
	var top_light_material := _material(Color("#D8EDFF"), 0.32, 0.08)
	top_light_material.emission_enabled = true
	top_light_material.emission = Color("#B9DFFF")
	top_light_material.emission_energy_multiplier = 0.7
	_add_box(self, "BillboardTopLightBar", Vector3(0.16, 0.12, 16.8), BILLBOARD_POSITION + Vector3(0.96, 17.82, 0.0), top_light_material)


func _build_landscaping() -> void:
	var planter := _material(Color("#686D58"), 0.96)
	var trunk := _material(Color("#72533B"), 0.95)
	var foliage := _material(Color("#426C49"), 0.92)
	for index in range(10):
		var z := -48.0 + float(index) * 10.5
		var x := -188.0 if index % 2 == 0 else -137.0
		_add_box(self, "LandscapePlanter_%02d" % index, Vector3(4.0, 0.24, 4.0), Vector3(x, 0.12, z), planter)
		var trunk_mesh := CylinderMesh.new()
		trunk_mesh.top_radius = 0.20
		trunk_mesh.bottom_radius = 0.31
		trunk_mesh.height = 2.6
		trunk_mesh.radial_segments = 7
		var trunk_instance := MeshInstance3D.new()
		trunk_instance.name = "LandscapeTreeTrunk_%02d" % index
		trunk_instance.mesh = trunk_mesh
		trunk_instance.position = Vector3(x, 1.55, z)
		trunk_instance.material_override = trunk
		trunk_instance.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		add_child(trunk_instance)
		var crown_mesh := SphereMesh.new()
		crown_mesh.radius = 1.8
		crown_mesh.height = 3.6
		crown_mesh.radial_segments = 8
		crown_mesh.rings = 5
		var crown := MeshInstance3D.new()
		crown.name = "LandscapeTreeCrown_%02d" % index
		crown.mesh = crown_mesh
		crown.position = Vector3(x, 3.5, z)
		crown.scale = Vector3(1.0 + float(index % 3) * 0.12, 0.86, 0.94)
		crown.material_override = foliage
		crown.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		add_child(crown)
