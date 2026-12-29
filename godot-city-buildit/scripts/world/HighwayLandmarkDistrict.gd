extends Node3D
class_name HighwayLandmarkDistrict

## Landmark cluster on the western verge of the existing coastal motorway.
## Uses locally authored New York-inspired landmark geometry and Godot meshes only.

const DISTRICT_CENTER := Vector3(-164.0, 0.0, 4.0)
const DISTRICT_HALF_EXTENTS := Vector2(48.0, 66.0)
const BILLBOARD_POSITION := Vector3(-127.0, 0.0, 42.0)

# Three purpose-built skyline landmarks. These are isolated showcase meshes,
# not BuildManager assets and never enter the player-building catalog.
const TOWER_POSITIONS := [
	Vector3(-184.0, 0.0, -16.0),
	Vector3(-164.0, 0.0, 0.0),
	Vector3(-144.0, 0.0, 16.0)
]
const TOWER_HEIGHT_TARGETS := [78.75, 56.8, 67.7]


static func build(parent: Node3D) -> Node3D:
	var existing := parent.get_node_or_null("HighwayLandmarkDistrict") as Node3D
	if existing != null:
		return existing
	var district := HighwayLandmarkDistrict.new()
	district.name = "HighwayLandmarkDistrict"
	parent.add_child(district)
	return district


func _ready() -> void:
	_build_forecourt()
	_build_towers()
	_build_billboard()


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
	# Keep renderer-owned SurfaceTool/ArrayMesh creation out of Godot's dummy
	# headless backend; the real-render RoadVisualSmoke validates these meshes.
	if DisplayServer.get_name() == "headless":
		return
	_build_manhattan_modern_tower()
	_build_art_deco_landmark()
	_build_sculptural_contemporary_tower()


func _make_pbr(color: Color, roughness: float, metallic: float, emission_color: Color = Color.BLACK, emission_energy: float = 0.0) -> StandardMaterial3D:
	var material := StandardMaterial3D.new()
	material.albedo_color = color
	material.roughness = roughness
	material.metallic = metallic
	if emission_energy > 0.0:
		material.emission_enabled = true
		material.emission = emission_color
		material.emission_energy_multiplier = emission_energy
	return material


func _new_tower_batches(materials: Dictionary) -> Dictionary:
	var batches: Dictionary = {}
	for key in materials.keys():
		var tool := SurfaceTool.new()
		tool.begin(Mesh.PRIMITIVE_TRIANGLES)
		tool.set_material(materials[key] as Material)
		batches[key] = tool
	return batches


func _batch_box(batches: Dictionary, batch_name: String, dimensions: Vector3, local_position: Vector3, rotation: Vector3 = Vector3.ZERO) -> void:
	var tool := batches[batch_name] as SurfaceTool
	var box := BoxMesh.new()
	box.size = dimensions
	tool.append_from(box, 0, Transform3D(Basis.from_euler(rotation), local_position))


func _finish_tower_batches(root: Node3D, batches: Dictionary) -> void:
	for key in batches.keys():
		var tool := batches[key] as SurfaceTool
		var mesh := tool.commit()
		if mesh == null:
			push_error("[HighwayLandmarkDistrict] Could not commit landmark mesh batch: " + str(key))
			continue
		var instance := MeshInstance3D.new()
		instance.name = "LandmarkMesh_" + str(key)
		instance.mesh = mesh
		instance.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_ON if key == "mass" else GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		root.add_child(instance)


func _make_tower_root(node_name: String, world_position: Vector3) -> Node3D:
	var root := Node3D.new()
	root.name = node_name
	root.position = world_position
	add_child(root)
	return root


func _add_cylinder(root: Node3D, node_name: String, radius: float, height: float, local_position: Vector3, material: Material, radial_segments: int = 12) -> void:
	var mesh := CylinderMesh.new()
	mesh.top_radius = radius
	mesh.bottom_radius = radius
	mesh.height = height
	mesh.radial_segments = radial_segments
	var instance := MeshInstance3D.new()
	instance.name = node_name
	instance.mesh = mesh
	instance.material_override = material
	instance.position = local_position
	instance.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	root.add_child(instance)


func _build_manhattan_modern_tower() -> void:
	# Tallest landmark: a slender Manhattan curtain-wall tower with a recessed
	# upper shaft, champagne fins and a luminous architectural crown.
	var root := _make_tower_root("ManhattanModernTower", TOWER_POSITIONS[0])
	var materials := {
		"mass": _make_pbr(Color("#183B55"), 0.24, 0.24),
		"glass": _make_pbr(Color("#39718D"), 0.12, 0.36, Color("#6FAFCB"), 0.06),
		"steel": _make_pbr(Color("#B8C8CE"), 0.34, 0.78),
		"dark": _make_pbr(Color("#1C2C38"), 0.42, 0.58),
		"stone": _make_pbr(Color("#C6C9C4"), 0.76, 0.08)
	}
	var batches := _new_tower_batches(materials)
	var podium_height := 4.2
	var shaft_height := 53.0
	var upper_height := 11.0
	_batch_box(batches, "mass", Vector3(14.0, podium_height, 12.0), Vector3(0.0, podium_height * 0.5, 0.0))
	_batch_box(batches, "glass", Vector3(12.2, 1.8, 10.4), Vector3(0.0, 3.2, 0.0))
	_batch_box(batches, "steel", Vector3(14.5, 0.32, 12.5), Vector3(0.0, podium_height, 0.0))
	_batch_box(batches, "glass", Vector3(11.6, shaft_height, 9.8), Vector3(0.0, podium_height + shaft_height * 0.5, 0.0))
	_batch_box(batches, "glass", Vector3(9.4, upper_height, 8.0), Vector3(0.55, podium_height + shaft_height + upper_height * 0.5, -0.35))
	# Curtain wall: four correctly oriented elevations, real recessed glass
	# panels, repeated floor spandrels and narrow metal mullions.
	var floor_height: float = shaft_height / 19.0
	for side in range(4):
		var sign: float = 1.0 if side < 2 else -1.0
		var front: bool = side % 2 == 0
		var z_face: float = sign * 4.94 if front else 0.0
		var x_face: float = sign * 5.84 if not front else 0.0
		var span: float = 10.9 if front else 12.7
		for floor_index in range(19):
			var window_y: float = podium_height + (float(floor_index) + 0.5) * floor_height
			for bay_index in range(8):
				var offset: float = -5.0 + (float(bay_index) + 0.5) * 1.25
				var pane_size := Vector3(1.08, floor_height - 0.22, 0.065) if front else Vector3(0.065, floor_height - 0.22, 1.08)
				var pane_pos := Vector3(offset, window_y, z_face + sign * 0.025) if front else Vector3(x_face + sign * 0.025, window_y, offset)
				_batch_box(batches, "glass", pane_size, pane_pos)
		for floor_index in range(1, 19):
			var y: float = podium_height + float(floor_index) * floor_height
			var band_size := Vector3(span, 0.075, 0.12) if front else Vector3(0.12, 0.075, span)
			var band_pos := Vector3(0.0, y, z_face + sign * 0.055) if front else Vector3(x_face + sign * 0.055, y, 0.0)
			_batch_box(batches, "steel", band_size, band_pos)
		for mullion_index in range(9):
			var offset: float = -5.0 + float(mullion_index) * 1.25
			var mullion_size := Vector3(0.065, shaft_height, 0.11) if front else Vector3(0.11, shaft_height, 0.065)
			var mullion_pos := Vector3(offset, podium_height + shaft_height * 0.5, z_face + sign * 0.06) if front else Vector3(x_face + sign * 0.06, podium_height + shaft_height * 0.5, offset)
			_batch_box(batches, "dark", mullion_size, mullion_pos)
	# The recessed upper shaft remains glazed instead of reading as a solid cap.
	var upper_floor_height: float = upper_height / 4.0
	for side in range(4):
		var sign: float = 1.0 if side < 2 else -1.0
		var front: bool = side % 2 == 0
		for floor_index in range(4):
			var window_y: float = podium_height + shaft_height + (float(floor_index) + 0.5) * upper_floor_height
			for bay_index in range(6):
				var offset: float = -4.2 + (float(bay_index) + 0.5) * 1.4
				var pane_size := Vector3(1.18, upper_floor_height - 0.18, 0.065) if front else Vector3(0.065, upper_floor_height - 0.18, 1.18)
				var pane_pos := Vector3(offset, window_y, sign * 4.05) if front else Vector3(sign * 4.75, window_y, offset)
				_batch_box(batches, "glass", pane_size, pane_pos)
		for mullion_index in range(7):
			var offset: float = -4.2 + float(mullion_index) * 1.4
			var mullion_size := Vector3(0.07, upper_height, 0.11) if front else Vector3(0.11, upper_height, 0.07)
			var mullion_pos := Vector3(offset, podium_height + shaft_height + upper_height * 0.5, sign * 4.08) if front else Vector3(sign * 4.78, podium_height + shaft_height + upper_height * 0.5, offset)
			_batch_box(batches, "steel", mullion_size, mullion_pos)
	# Champagne vertical fins and a crisp double-height crown.
	for x in [-5.35, 5.35]:
		_batch_box(batches, "steel", Vector3(0.24, shaft_height + 1.0, 0.30), Vector3(x, podium_height + shaft_height * 0.5, 5.02))
		_batch_box(batches, "steel", Vector3(0.24, shaft_height + 1.0, 0.30), Vector3(x, podium_height + shaft_height * 0.5, -5.02))
	_batch_box(batches, "steel", Vector3(10.0, 0.28, 8.6), Vector3(0.55, 68.5, -0.35))
	_batch_box(batches, "glass", Vector3(8.7, 3.0, 7.2), Vector3(0.55, 70.0, -0.35))
	_batch_box(batches, "steel", Vector3(0.16, 7.5, 0.16), Vector3(0.55, 75.0, -0.35))
	_batch_box(batches, "steel", Vector3(0.12, 5.5, 0.12), Vector3(-3.2, 73.5, -0.35))
	_batch_box(batches, "steel", Vector3(0.12, 5.5, 0.12), Vector3(4.3, 73.5, -0.35))
	_batch_box(batches, "stone", Vector3(14.8, 0.55, 12.8), Vector3(0.0, 0.32, 0.0))
	_finish_tower_batches(root, batches)


func _build_art_deco_landmark() -> void:
	# Medium-height warm limestone landmark: emphatic vertical piers, setbacks,
	# bronze spandrels and a stepped crown rather than a glass slab.
	var root := _make_tower_root("ArtDecoLandmarkTower", TOWER_POSITIONS[1])
	var materials := {
		"mass": _make_pbr(Color("#B7A58D"), 0.78, 0.10),
		"glass": _make_pbr(Color("#31596A"), 0.22, 0.28, Color("#D6B77D"), 0.07),
		"bronze": _make_pbr(Color("#92734D"), 0.34, 0.72),
		"stone": _make_pbr(Color("#E0D4BE"), 0.68, 0.12),
		"dark": _make_pbr(Color("#3D4548"), 0.46, 0.48)
	}
	var batches := _new_tower_batches(materials)
	_batch_box(batches, "mass", Vector3(14.0, 4.0, 12.0), Vector3(0.0, 2.0, 0.0))
	_batch_box(batches, "stone", Vector3(12.8, 15.0, 10.8), Vector3(0.0, 11.5, 0.0))
	_batch_box(batches, "stone", Vector3(10.2, 13.0, 8.8), Vector3(-0.15, 25.5, -0.1))
	_batch_box(batches, "stone", Vector3(7.5, 9.0, 6.5), Vector3(0.25, 36.5, -0.2))
	_batch_box(batches, "stone", Vector3(4.8, 4.0, 4.4), Vector3(0.25, 43.0, -0.2))
	# Recessed dark glazing and bronze floor bands on all four stepped tiers.
	for tier in range(3):
		var tier_y: float = [11.5, 25.5, 36.5][tier]
		var tier_h: float = [15.0, 13.0, 9.0][tier]
		var half_x: float = [6.4, 5.1, 3.75][tier]
		var half_z: float = [5.4, 4.4, 3.25][tier]
		var floor_count: int = maxi(1, int(tier_h / 2.7))
		var column_count: int = [5, 4, 3][tier]
		var pane_height: float = tier_h / float(floor_count) - 0.30
		for floor_index in range(1, floor_count):
			var y: float = tier_y - tier_h * 0.5 + float(floor_index) * (tier_h / float(floor_count))
			_batch_box(batches, "bronze", Vector3(half_x * 2.0 + 0.15, 0.12, 0.18), Vector3(0.0, y, half_z + 0.04))
			_batch_box(batches, "bronze", Vector3(0.18, 0.12, half_z * 2.0 + 0.15), Vector3(half_x + 0.04, y, 0.0))
		for side in range(4):
			var sign: float = 1.0 if side < 2 else -1.0
			var front: bool = side % 2 == 0
			var face_half: float = half_x if front else half_z
			var pane_width: float = (face_half * 2.0 - 0.9) / float(column_count)
			for floor_index in range(floor_count):
				var window_y: float = tier_y - tier_h * 0.5 + (float(floor_index) + 0.5) * (tier_h / float(floor_count))
				for bay_index in range(column_count):
					var offset: float = -face_half + 0.45 + (float(bay_index) + 0.5) * pane_width
					var pane_size := Vector3(pane_width - 0.12, pane_height, 0.07) if front else Vector3(0.07, pane_height, pane_width - 0.12)
					var pane_pos := Vector3(offset, window_y, sign * (half_z + 0.06)) if front else Vector3(sign * (half_x + 0.06), window_y, offset)
					_batch_box(batches, "glass", pane_size, pane_pos)
	# Art Deco fluting and stepped metal crown.
	for x in [-5.8, -3.8, -1.9, 0.0, 1.9, 3.8, 5.8]:
		_batch_box(batches, "bronze", Vector3(0.20, 18.0, 0.24), Vector3(x, 12.0, 5.55))
		_batch_box(batches, "bronze", Vector3(0.20, 18.0, 0.24), Vector3(x, 12.0, -5.55))
	for z in [-4.5, -2.25, 0.0, 2.25, 4.5]:
		_batch_box(batches, "bronze", Vector3(0.24, 18.0, 0.20), Vector3(6.55, 12.0, z))
		_batch_box(batches, "bronze", Vector3(0.24, 18.0, 0.20), Vector3(-6.55, 12.0, z))
	_batch_box(batches, "bronze", Vector3(8.2, 0.34, 7.0), Vector3(0.25, 41.3, -0.2))
	_batch_box(batches, "bronze", Vector3(6.4, 0.38, 5.6), Vector3(0.25, 42.4, -0.2))
	_batch_box(batches, "stone", Vector3(4.6, 0.42, 4.2), Vector3(0.25, 44.0, -0.2))
	_batch_box(batches, "bronze", Vector3(2.5, 0.30, 2.3), Vector3(0.25, 45.0, -0.2))
	_batch_box(batches, "bronze", Vector3(0.28, 8.5, 0.28), Vector3(0.25, 49.35, -0.2))
	_batch_box(batches, "dark", Vector3(0.12, 3.0, 0.12), Vector3(0.25, 55.3, -0.2))
	_batch_box(batches, "stone", Vector3(14.5, 0.55, 12.5), Vector3(0.0, 0.30, 0.0))
	_finish_tower_batches(root, batches)


func _build_sculptural_contemporary_tower() -> void:
	# Shorter than the Manhattan tower but taller than the Art Deco landmark.
	# Offset glass volumes, carved terraces and diagonal silver braces form a
	# recognisably asymmetric silhouette from the gameplay camera.
	var root := _make_tower_root("SculpturalContemporaryTower", TOWER_POSITIONS[2])
	var materials := {
		"mass": _make_pbr(Color("#245C66"), 0.22, 0.24),
		"glass": _make_pbr(Color("#397B83"), 0.13, 0.34, Color("#80C4BC"), 0.05),
		"silver": _make_pbr(Color("#C1D0CE"), 0.32, 0.76),
		"dark": _make_pbr(Color("#253A43"), 0.40, 0.52),
		"stone": _make_pbr(Color("#A8B5B0"), 0.72, 0.10)
	}
	var batches := _new_tower_batches(materials)
	# Offset stacked volumes: broad lower body, east-shifted middle, west-shifted crown.
	_batch_box(batches, "mass", Vector3(13.0, 4.0, 11.0), Vector3(0.0, 2.0, 0.0))
	_batch_box(batches, "glass", Vector3(10.0, 22.0, 8.6), Vector3(-0.7, 15.0, -0.3))
	_batch_box(batches, "glass", Vector3(8.6, 18.0, 7.4), Vector3(2.1, 35.0, 0.8))
	_batch_box(batches, "glass", Vector3(6.4, 10.0, 5.8), Vector3(-1.3, 49.0, -1.0))
	# Exposed glazing on each elevation, broken into shifted panels.
	_batch_box(batches, "glass", Vector3(9.2, 20.0, 0.10), Vector3(-0.7, 15.0, 4.36))
	_batch_box(batches, "glass", Vector3(9.2, 20.0, 0.10), Vector3(-0.7, 15.0, -4.36))
	_batch_box(batches, "glass", Vector3(0.10, 17.0, 6.8), Vector3(4.46, 35.0, 0.8))
	_batch_box(batches, "glass", Vector3(0.10, 17.0, 6.8), Vector3(-4.66, 35.0, 0.8))
	_batch_box(batches, "glass", Vector3(5.8, 9.0, 0.10), Vector3(-1.3, 49.0, 2.96))
	_batch_box(batches, "glass", Vector3(5.8, 9.0, 0.10), Vector3(-1.3, 49.0, -2.96))
	# Fine mullions and floor spandrels turn broad glass planes into articulated
	# curtain wall rather than unbroken cyan slabs.
	for z_face in [4.44, -4.44]:
		for x in [-4.3, -2.1, 0.1, 2.3]:
			_batch_box(batches, "dark", Vector3(0.075, 20.0, 0.13), Vector3(x - 0.7, 15.0, z_face))
		for floor_y in [7.0, 11.0, 15.0, 19.0, 23.0]:
			_batch_box(batches, "silver", Vector3(9.2, 0.075, 0.14), Vector3(-0.7, floor_y, z_face))
	for x_face in [4.54, -4.74]:
		for z in [-2.4, -0.2, 2.0]:
			_batch_box(batches, "dark", Vector3(0.13, 17.0, 0.075), Vector3(x_face, 35.0, z + 0.8))
		for floor_y in [28.0, 32.0, 36.0, 40.0, 44.0]:
			_batch_box(batches, "silver", Vector3(0.14, 0.075, 6.8), Vector3(x_face, floor_y, 0.8))
	for x in [-3.4, -1.3, 0.8]:
		_batch_box(batches, "dark", Vector3(0.075, 9.0, 0.12), Vector3(x - 1.3, 49.0, 3.02))
	for floor_y in [46.0, 49.0, 52.0]:
		_batch_box(batches, "silver", Vector3(5.8, 0.07, 0.14), Vector3(-1.3, floor_y, 3.02))
	# Terrace slabs and planted-looking but non-vegetated roof ledges.
	for terrace_y in [9.0, 27.0, 45.0]:
		_batch_box(batches, "silver", Vector3(13.8, 0.34, 11.8), Vector3(0.0, terrace_y, 0.0))
		_batch_box(batches, "dark", Vector3(13.5, 0.10, 0.28), Vector3(0.0, terrace_y + 0.22, 5.85))
		_batch_box(batches, "dark", Vector3(0.28, 0.10, 11.5), Vector3(6.85, terrace_y + 0.22, 0.0))
	# Diagonal braces, rotated real box geometry, not painted lines.
	_batch_box(batches, "silver", Vector3(0.42, 26.0, 0.42), Vector3(4.8, 22.0, 5.3), Vector3(0.0, 0.0, deg_to_rad(13.0)))
	_batch_box(batches, "silver", Vector3(0.42, 26.0, 0.42), Vector3(-4.8, 22.0, -5.3), Vector3(0.0, 0.0, deg_to_rad(-13.0)))
	_batch_box(batches, "silver", Vector3(0.36, 20.0, 0.36), Vector3(5.6, 40.0, -3.6), Vector3(deg_to_rad(11.0), 0.0, deg_to_rad(-8.0)))
	_batch_box(batches, "silver", Vector3(0.36, 20.0, 0.36), Vector3(-4.2, 40.0, 4.2), Vector3(deg_to_rad(-11.0), 0.0, deg_to_rad(8.0)))
	_batch_box(batches, "silver", Vector3(7.6, 0.38, 6.8), Vector3(-1.3, 54.2, -1.0))
	_batch_box(batches, "glass", Vector3(5.4, 3.2, 5.0), Vector3(-1.3, 56.0, -1.0))
	_batch_box(batches, "silver", Vector3(0.18, 3.4, 0.18), Vector3(-1.3, 66.0, -1.0))
	_batch_box(batches, "stone", Vector3(13.5, 0.55, 11.5), Vector3(0.0, 0.30, 0.0))
	_finish_tower_batches(root, batches)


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


