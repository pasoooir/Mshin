extends Node3D
class_name BuildingAssetModel

const SurfaceLibrary = preload("res://scripts/buildings/BuildingSurfaceLibrary.gd")
static var _material_cache: Dictionary = {}
var _tower_batch_active := false
var _tower_batch_tools: Dictionary = {}
var _tower_batch_materials: Dictionary = {}
var _tower_generated_primitive_count := 0
@export var asset_type: String = ""

func _ready() -> void:
	_build_asset()

func _build_asset() -> void:
	# Headless gameplay tests validate scene wiring and data contracts, not
	# rendering. Avoid creating MeshInstance3D nodes on the dummy renderer.
	if DisplayServer.get_name() == "headless":
		return
	for child in get_children():
		child.queue_free()
	_box(Vector3(3.38, 0.22, 3.38), Vector3(0, 0.11, 0), Color("#77766E"), "concrete")
	match asset_type:
		"restaurant_traditional":
			_build_traditional_restaurant()
		"fast_food":
			_build_fast_food()
		"hardware_store":
			_build_hardware_store()
		"farmers_market":
			_build_farmers_market()
		"furniture_store":
			_build_furniture_store()
		"la_glass_tower":
			_build_la_glass_tower()
		"la_dome_tower":
			_build_la_dome_tower()
		"la_modern_apartment":
			_build_la_modern_apartment()
		"la_roof_garden_villa":
			_build_la_roof_garden_villa()
		"la_office_tower":
			_build_la_office_tower()
		"la_commercial_arcade":
			_build_la_commercial_arcade()
		_:
			push_warning("Unknown dedicated building asset type: " + asset_type)

func _sphere(radius: float, pos: Vector3, color: Color, surface: String = "glass", height_scale: float = 1.0) -> void:
	var node := MeshInstance3D.new()
	var mesh := SphereMesh.new()
	mesh.radius = radius
	mesh.height = radius * 2.0
	node.mesh = mesh
	node.scale = Vector3(1.0, height_scale, 1.0)
	node.material_override = _material(color, surface)
	node.position = pos
	add_child(node)

func _material(color: Color, surface: String) -> StandardMaterial3D:
	var cache_key := surface + ":" + color.to_html(false)
	if _material_cache.has(cache_key):
		return _material_cache[cache_key] as StandardMaterial3D
	var maps := SurfaceLibrary.get_maps(surface)
	var material := StandardMaterial3D.new()
	material.albedo_color = color
	material.albedo_texture = maps["albedo"]
	material.normal_enabled = true
	material.normal_texture = maps["normal"]
	material.normal_scale = 0.20
	material.roughness_texture = maps["roughness"]
	material.metallic_texture = maps["metallic"]
	material.uv1_triplanar = true
	material.uv1_scale = Vector3(1.5, 1.5, 1.5)
	material.roughness = 0.78
	if surface == "glass":
		material.roughness = 0.18
		material.metallic = 0.08
	elif surface == "metal" or surface == "painted_metal":
		material.roughness = 0.38
		material.metallic = 0.55 if surface == "metal" else 0.28
	_material_cache[cache_key] = material
	return material

func _box(size: Vector3, pos: Vector3, color: Color, surface: String = "plaster", rot: Vector3 = Vector3.ZERO) -> MeshInstance3D:
	if _tower_batch_active:
		var box_mesh := BoxMesh.new()
		box_mesh.size = size
		_append_tower_batch_mesh(box_mesh, pos, rot, color, surface)
		return null
	var node := MeshInstance3D.new()
	var mesh := BoxMesh.new()
	mesh.size = size
	node.mesh = mesh
	node.material_override = _material(color, surface)
	node.position = pos
	node.rotation = rot
	add_child(node)
	return node

func _cylinder(radius: float, height: float, pos: Vector3, color: Color, surface: String = "metal") -> void:
	var mesh := CylinderMesh.new()
	mesh.top_radius = radius
	mesh.bottom_radius = radius
	mesh.height = height
	if _tower_batch_active:
		_append_tower_batch_mesh(mesh, pos, Vector3.ZERO, color, surface)
		return
	var node := MeshInstance3D.new()
	node.mesh = mesh
	node.material_override = _material(color, surface)
	node.position = pos
	add_child(node)


func _append_tower_batch_mesh(mesh: Mesh, pos: Vector3, rot: Vector3, color: Color, surface: String) -> void:
	_tower_generated_primitive_count += 1
	var batch_key := surface + ":" + color.to_html(false)
	var tool: SurfaceTool
	if _tower_batch_tools.has(batch_key):
		tool = _tower_batch_tools[batch_key] as SurfaceTool
	else:
		tool = SurfaceTool.new()
		tool.begin(Mesh.PRIMITIVE_TRIANGLES)
		tool.set_material(_material(color, surface))
		_tower_batch_tools[batch_key] = tool
		_tower_batch_materials[batch_key] = _material(color, surface)
	var local_transform := Transform3D(Basis.from_euler(rot), pos)
	tool.append_from(mesh, 0, local_transform)



func get_tower_generated_primitive_count() -> int:
	return _tower_generated_primitive_count


func _begin_tower_geometry_batch() -> void:
	_tower_generated_primitive_count = 0
	_tower_batch_tools.clear()
	_tower_batch_materials.clear()
	_tower_batch_active = true


func _finish_tower_geometry_batch() -> void:
	_tower_batch_active = false
	for batch_key in _tower_batch_tools.keys():
		var tool := _tower_batch_tools[batch_key] as SurfaceTool
		var combined_mesh := tool.commit()
		if combined_mesh == null:
			push_error("[BuildingAssetModel] Empty combined tower geometry batch: " + str(batch_key))
			continue
		var instance := MeshInstance3D.new()
		instance.name = "TowerGeometryBatch_" + str(batch_key).replace(":", "_")
		instance.mesh = combined_mesh
		instance.material_override = _tower_batch_materials[batch_key] as Material
		add_child(instance)
	_tower_batch_tools.clear()
	_tower_batch_materials.clear()

func _window(pos: Vector3, width: float, height: float) -> void:
	_box(Vector3(width + 0.14, height + 0.14, 0.10), pos, Color("#D9CBB0"), "painted_metal")
	_box(Vector3(width, height, 0.055), pos + Vector3(0, 0, 0.065), Color("#244C60"), "glass")
	_box(Vector3(0.045, height, 0.075), pos + Vector3(0, 0, 0.095), Color("#D9CBB0"), "painted_metal")
	_box(Vector3(width, 0.045, 0.075), pos + Vector3(0, 0, 0.095), Color("#D9CBB0"), "painted_metal")

func _build_traditional_restaurant() -> void:
	_box(Vector3(3.18, 2.45, 2.95), Vector3(0, 1.34, -0.12), Color("#D8B98A"), "plaster")
	_box(Vector3(3.32, 0.18, 3.08), Vector3(0, 2.58, -0.12), Color("#6A3829"), "wood")
	_box(Vector3(3.30, 0.16, 1.12), Vector3(0, 2.95, 0.84), Color("#9A3F2F"), "roof", Vector3(deg_to_rad(25), 0, 0))
	_box(Vector3(3.30, 0.16, 1.12), Vector3(0, 2.95, -1.08), Color("#9A3F2F"), "roof", Vector3(deg_to_rad(-25), 0, 0))
	_box(Vector3(3.34, 0.13, 0.16), Vector3(0, 3.40, -0.12), Color("#6A3829"), "wood")
	_window(Vector3(-0.92, 1.62, 1.40), 0.88, 0.94)
	_window(Vector3(0.90, 1.62, 1.40), 0.78, 0.94)
	_box(Vector3(0.54, 1.58, 0.10), Vector3(0.05, 0.98, 1.43), Color("#59372B"), "wood")
	_box(Vector3(3.30, 0.14, 0.42), Vector3(0, 2.46, 1.55), Color("#A34B35"), "roof")
	_cylinder(0.10, 1.15, Vector3(-1.15, 3.24, -0.82), Color("#454A4C"), "metal")
	for x in [-0.92, 0.92]:
		_cylinder(0.22, 0.10, Vector3(x, 0.48, 1.45), Color("#E7D8B8"), "wood")
		_cylinder(0.045, 0.48, Vector3(x, 0.24, 1.45), Color("#493A31"), "metal")
	_box(Vector3(0.85, 0.16, 0.12), Vector3(0, 2.05, 1.57), Color("#6E2D25"), "wood")

func _build_fast_food() -> void:
	_box(Vector3(3.28, 2.05, 3.05), Vector3(0, 1.18, -0.05), Color("#E9E4D8"), "plaster")
	_box(Vector3(3.48, 0.22, 3.22), Vector3(0, 2.27, -0.05), Color("#343B40"), "painted_metal")
	_box(Vector3(3.42, 0.36, 0.20), Vector3(0, 2.00, 1.52), Color("#C52D24"), "painted_metal")
	_box(Vector3(3.52, 0.12, 0.62), Vector3(0, 1.60, 1.62), Color("#F3C34F"), "roof")
	_box(Vector3(1.02, 1.05, 0.06), Vector3(-0.92, 1.08, 1.55), Color("#244B5B"), "glass")
	_box(Vector3(0.72, 1.05, 0.06), Vector3(0.25, 1.08, 1.55), Color("#244B5B"), "glass")
	_box(Vector3(0.48, 1.12, 0.08), Vector3(1.22, 1.08, 1.55), Color("#9C382B"), "wood")
	_box(Vector3(0.72, 0.44, 0.12), Vector3(0.86, 2.52, 1.40), Color("#F5D25B"), "painted_metal")
	_box(Vector3(0.18, 0.88, 0.18), Vector3(1.80, 0.48, -0.72), Color("#D5D7D5"), "metal")
	_box(Vector3(0.58, 0.38, 0.10), Vector3(1.80, 0.98, -0.72), Color("#C52D24"), "painted_metal")
	_box(Vector3(0.08, 0.06, 0.72), Vector3(1.78, 0.04, -1.34), Color("#E8D6A5"), "concrete")

func _build_hardware_store() -> void:
	_box(Vector3(3.22, 2.55, 3.28), Vector3(0, 1.40, -0.12), Color("#C5B89C"), "concrete")
	_box(Vector3(3.42, 0.16, 3.48), Vector3(0, 2.72, -0.12), Color("#48535A"), "metal")
	for x in [-1.05, -0.35, 0.35, 1.05]:
		_box(Vector3(0.05, 2.40, 0.08), Vector3(x, 1.38, 1.56), Color("#4A555A"), "painted_metal")
	_box(Vector3(1.52, 1.50, 0.08), Vector3(-0.72, 1.14, 1.60), Color("#31596A"), "glass")
	_box(Vector3(1.10, 1.62, 0.10), Vector3(0.90, 1.08, 1.60), Color("#777E80"), "metal")
	for stack in range(3):
		_box(Vector3(0.62, 0.16, 0.54), Vector3(-1.05 + float(stack) * 0.74, 0.42, 1.45), Color("#A66F3F"), "wood")
		_box(Vector3(0.62, 0.16, 0.54), Vector3(-1.05 + float(stack) * 0.74, 0.60, 1.45), Color("#BD8B58"), "wood")
	_box(Vector3(2.65, 0.20, 0.42), Vector3(0, 2.20, 1.72), Color("#E5B53D"), "painted_metal")
	_box(Vector3(0.90, 0.22, 0.18), Vector3(0, 2.86, -0.15), Color("#39474D"), "metal")
	for x in [-1.15, 1.15]:
		_cylinder(0.12, 0.34, Vector3(x, 0.45, -1.62), Color("#6B777D"), "metal")

func _build_farmers_market() -> void:
	for x in [-1.42, -0.48, 0.48, 1.42]:
		for z in [-1.30, 1.30]:
			_box(Vector3(0.10, 2.48, 0.10), Vector3(x, 1.25, z), Color("#76583C"), "wood")
	_box(Vector3(3.32, 0.16, 3.20), Vector3(0, 2.58, 0), Color("#E7D6B4"), "roof")
	for stall in range(4):
		var x := -1.20 + float(stall) * 0.80
		var awning := Color("#C94B3E") if stall % 2 == 0 else Color("#E7C45E")
		_box(Vector3(0.76, 0.12, 1.18), Vector3(x, 2.18, 0.66), awning, "roof")
		_box(Vector3(0.74, 0.66, 0.64), Vector3(x, 0.60, 0.72), Color("#8B6544"), "wood")
		for crate in range(3):
			var produce: Color = [Color("#D94B35"), Color("#E7B93F"), Color("#65954C")][crate]
			_box(Vector3(0.16, 0.16, 0.16), Vector3(x - 0.20 + float(crate) * 0.20, 1.05, 1.12), produce, "plaster")
	_box(Vector3(3.32, 0.10, 0.18), Vector3(0, 2.74, 0), Color("#77583B"), "wood")
	_box(Vector3(3.12, 0.08, 0.16), Vector3(0, 0.16, -1.54), Color("#C6BBA3"), "concrete")

func _build_furniture_store() -> void:
	_box(Vector3(3.30, 2.92, 3.10), Vector3(0, 1.58, -0.10), Color("#D5D7D1"), "concrete")
	_box(Vector3(3.34, 0.20, 3.14), Vector3(0, 3.08, -0.10), Color("#313B43"), "metal")
	_box(Vector3(3.18, 2.02, 0.06), Vector3(0, 1.40, 1.51), Color("#244A5D"), "glass")
	for x in [-1.10, -0.36, 0.36, 1.10]:
		_box(Vector3(0.055, 1.92, 0.08), Vector3(x, 1.42, 1.58), Color("#D8D8CF"), "painted_metal")
	_box(Vector3(0.92, 0.44, 0.44), Vector3(-0.78, 0.66, 0.10), Color("#A45C42"), "wood")
	_box(Vector3(0.92, 0.14, 0.44), Vector3(-0.78, 0.95, 0.10), Color("#D6A47A"), "wood")
	for x in [-1.08, -0.48]:
		_box(Vector3(0.08, 0.38, 0.08), Vector3(x, 0.30, 0.10), Color("#4C3C33"), "wood")
	_box(Vector3(0.72, 0.64, 0.46), Vector3(0.76, 0.58, 0.10), Color("#5B7182"), "wood")
	_box(Vector3(0.84, 0.10, 0.52), Vector3(0.76, 0.94, 0.10), Color("#C7B79A"), "wood")
	_box(Vector3(2.68, 0.22, 0.26), Vector3(0, 2.82, 1.62), Color("#D7B66C"), "painted_metal")
	_box(Vector3(0.74, 0.18, 0.66), Vector3(1.18, 0.36, -1.52), Color("#555D62"), "metal")


# LA residential showcase pack. Each silhouette is built once at instantiation.
# Shared visual language taken from the mandatory Mshin tower reference:
# deep reflective blue glazing, fine dark mullions, light metal frames,
# warm beige vertical cladding, a detailed podium and an engineered roof.
func _build_reference_style_tower(body_height: float, floor_count: int, beige_side: int, roof_variant: int) -> void:
	# The dummy/headless renderer has no surface RIDs for PrimitiveMesh sources.
	# Do not call SurfaceTool.append_from there; the live renderer path below
	# still builds the complete facade, mullion grid, roof lattice and lobby.
	if DisplayServer.get_name() == "headless":
		_build_headless_tower_proxy(body_height, beige_side, roof_variant)
		return
	_build_reference_style_tower_live(body_height, floor_count, beige_side, roof_variant)


func _build_headless_tower_proxy(body_height: float, beige_side: int, roof_variant: int) -> void:
	var glass := Color("#17466F")
	var glass_highlight := Color("#28658F")
	var warm_cladding := Color("#B8A18A")
	var pale_cladding := Color("#E2E4E1")
	# Lightweight semantic stand-ins keep scene/model integration testable
	# without invoking renderer-backed mesh-surface APIs in headless mode.
	_box(Vector3(3.55, 1.55, 3.55), Vector3(0, 1.20, 0), pale_cladding, "concrete")
	_box(Vector3(2.94, body_height, 2.94), Vector3(0, 2.35 + body_height * 0.5, 0), glass, "glass")
	_box(Vector3(2.82, body_height - 0.12, 0.055), Vector3(0, 2.35 + body_height * 0.5, 1.505), glass_highlight, "glass")
	_box(Vector3(0.055, body_height - 0.12, 2.82), Vector3(1.505, 2.35 + body_height * 0.5, 0), glass_highlight, "glass")
	_box(Vector3(0.38, body_height + 0.28, 0.16), Vector3(0.93 if beige_side != 1 else -0.93, 2.35 + body_height * 0.5, 1.57), warm_cladding, "concrete")
	_box(Vector3(3.12, 0.92, 3.12), Vector3(0, 2.52, 0), glass_highlight, "glass")
	_box(Vector3(3.18, 0.18, 3.18), Vector3(0, 2.35 + body_height + 0.12, 0), pale_cladding, "metal")
	_box(Vector3(0.72, 0.42, 0.72), Vector3(-0.82, 2.35 + body_height + 0.28, -0.82), Color("#7D898C"), "metal")
	_box(Vector3(0.72 if roof_variant == 1 else 1.15, 0.16, 0.72), Vector3(0, 2.35 + body_height + 0.62, 0), glass_highlight, "glass")
	_box(Vector3(1.72, 0.12, 0.72), Vector3(0, 3.08, 1.92), pale_cladding, "metal")


func _build_reference_style_tower_live(body_height: float, floor_count: int, beige_side: int, roof_variant: int) -> void:
	_begin_tower_geometry_batch()
	var glass := Color("#17466F")
	var glass_highlight := Color("#28658F")
	var mullion := Color("#263746")
	var frame := Color("#D7E0E3")
	var warm_cladding := Color("#B8A18A")
	var pale_cladding := Color("#E2E4E1")
	var podium_y := 2.35
	var roof_y := podium_y + body_height

	# Multi-level podium and glazed lobby.
	_box(Vector3(3.55, 0.34, 3.55), Vector3(0, 0.28, 0), Color("#AEB8BA"), "concrete")
	_box(Vector3(3.42, 1.55, 3.42), Vector3(0, 1.20, 0), pale_cladding, "concrete")
	_box(Vector3(3.48, 0.18, 3.48), Vector3(0, 2.04, 0), frame, "metal")
	_box(Vector3(3.12, 0.92, 3.12), Vector3(0, 2.52, 0), glass_highlight, "glass")
	_box(Vector3(3.58, 0.16, 3.58), Vector3(0, 2.98, 0), pale_cladding, "metal")
	# Main tower mass.
	_box(Vector3(2.94, body_height, 2.94), Vector3(0, podium_y + body_height * 0.5, 0), glass, "glass")

	# Four continuous glazed elevations with a disciplined floor-by-floor grid.
	var facade_offset := 1.505
	var window_height := (body_height - 0.18) / float(floor_count)
	for side in range(4):
		var side_sign := 1.0 if side < 2 else -1.0
		var facade_z := facade_offset * side_sign if side % 2 == 0 else 0.0
		var facade_x := facade_offset * side_sign if side % 2 == 1 else 0.0
		var panel_size := Vector3(2.82, body_height - 0.12, 0.055) if side % 2 == 0 else Vector3(0.055, body_height - 0.12, 2.82)
		_box(panel_size, Vector3(facade_x, podium_y + body_height * 0.5, facade_z), glass_highlight, "glass")
		for mullion_index in range(7):
			var offset := -1.22 + float(mullion_index) * 0.407
			var bar_size := Vector3(0.045, body_height, 0.075) if side % 2 == 0 else Vector3(0.075, body_height, 0.045)
			var bar_pos := Vector3(offset, podium_y + body_height * 0.5, facade_z + side_sign * 0.045) if side % 2 == 0 else Vector3(facade_x + side_sign * 0.045, podium_y + body_height * 0.5, offset)
			_box(bar_size, bar_pos, mullion, "painted_metal")
		for floor_index in range(floor_count + 1):
			var y := podium_y + float(floor_index) * window_height
			var band_size := Vector3(2.90, 0.055, 0.085) if side % 2 == 0 else Vector3(0.085, 0.055, 2.90)
			var band_pos := Vector3(0, y, facade_z + side_sign * 0.052) if side % 2 == 0 else Vector3(facade_x + side_sign * 0.052, y, 0)
			_box(band_size, band_pos, frame, "painted_metal")

	# Distinctive warm stone / champagne-metal fins, as in the supplied tower.
	if beige_side == 0:
		_box(Vector3(0.38, body_height + 0.28, 0.16), Vector3(0.93, podium_y + body_height * 0.5, 1.57), warm_cladding, "concrete")
		_box(Vector3(0.24, body_height * 0.55, 0.18), Vector3(-1.18, podium_y + body_height * 0.28, 1.57), pale_cladding, "metal")
	elif beige_side == 1:
		_box(Vector3(0.38, body_height + 0.28, 0.16), Vector3(-0.93, podium_y + body_height * 0.5, 1.57), warm_cladding, "concrete")
		_box(Vector3(0.24, body_height * 0.62, 0.18), Vector3(1.18, podium_y + body_height * 0.31, 1.57), pale_cladding, "metal")
	else:
		_box(Vector3(0.34, body_height + 0.28, 0.16), Vector3(0.0, podium_y + body_height * 0.5, 1.57), warm_cladding, "concrete")

	# Deep roof parapet, mechanical housings and a visible steel roof lattice.
	_box(Vector3(3.18, 0.18, 3.18), Vector3(0, roof_y + 0.12, 0), frame, "metal")
	for x in [-1.48, 1.48]:
		_box(Vector3(0.12, 0.34, 3.12), Vector3(x, roof_y + 0.28, 0), pale_cladding, "metal")
	for z in [-1.48, 1.48]:
		_box(Vector3(3.12, 0.34, 0.12), Vector3(0, roof_y + 0.28, z), pale_cladding, "metal")
	for index in range(7):
		var x := -1.22 + float(index) * 0.405
		_box(Vector3(0.055, 0.055, 2.72), Vector3(x, roof_y + 0.43, 0), frame, "metal")
	for index in range(5):
		var z := -1.08 + float(index) * 0.54
		_box(Vector3(2.72, 0.055, 0.055), Vector3(0, roof_y + 0.43, z), frame, "metal")
	for index in range(3):
		var mech := Vector3(0.42, 0.22, 0.38)
		_box(mech, Vector3(-0.82 + float(index) * 0.82, roof_y + 0.25, -0.82), Color("#7D898C"), "metal")
		_cylinder(0.075, 0.06, Vector3(-0.82 + float(index) * 0.82, roof_y + 0.39, -0.82), Color("#C7D0D0"), "metal")
	if roof_variant == 1:
		_box(Vector3(0.72, 0.16, 0.72), Vector3(0, roof_y + 0.62, 0), Color("#7D9AA7"), "glass")
	elif roof_variant == 2:
		_box(Vector3(1.15, 0.24, 0.72), Vector3(0, roof_y + 0.62, 0), Color("#6D7D84"), "metal")

	# Articulated entrance canopy and cylindrical glass lobby feature.
	_box(Vector3(1.72, 0.12, 0.72), Vector3(0, 3.08, 1.92), frame, "metal")
	_cylinder(0.42, 0.84, Vector3(0, 3.42, 1.66), glass_highlight, "glass")
	_finish_tower_geometry_batch()


func _build_la_glass_tower() -> void:
	_build_reference_style_tower(9.2, 12, 0, 0)


func _build_la_dome_tower() -> void:
	_build_reference_style_tower(7.8, 10, 1, 1)


func _build_la_modern_apartment() -> void:
	_box(Vector3(3.2, 0.42, 3.2), Vector3(0, 0.34, 0), Color("#D6D8D2"), "concrete")
	_box(Vector3(3.0, 5.0, 2.7), Vector3(0, 3.05, -0.12), Color("#D8D4C9"), "plaster")
	_box(Vector3(2.86, 4.48, 0.07), Vector3(0, 3.02, 1.27), Color("#79A9B7"), "glass")
	for y in [1.95, 3.05, 4.15]:
		_box(Vector3(3.10, 0.12, 2.88), Vector3(0, y, 0.04), Color("#B9A88E"), "concrete")
	for x in [-1.0, 0.0, 1.0]:
		_box(Vector3(0.055, 4.7, 0.08), Vector3(x, 3.05, 1.34), Color("#E5E2D8"), "metal")
	for y in [1.55, 2.65, 3.75, 4.85]:
		_box(Vector3(3.08, 0.09, 0.46), Vector3(0, y, 1.46), Color("#E5E2D8"), "concrete")
	_box(Vector3(2.0, 0.18, 2.2), Vector3(0.38, 5.68, -0.15), Color("#C9C1B2"), "concrete")
	_box(Vector3(0.9, 0.12, 0.9), Vector3(-0.85, 5.82, -0.5), Color("#557F5B"), "plaster")

func _build_la_roof_garden_villa() -> void:
	_box(Vector3(3.2, 0.42, 3.2), Vector3(0, 0.34, 0), Color("#D7D1C4"), "concrete")
	_box(Vector3(3.0, 1.72, 2.62), Vector3(0, 1.38, -0.18), Color("#E6E0D3"), "plaster")
	_box(Vector3(2.78, 1.2, 0.08), Vector3(0, 1.48, 1.17), Color("#6FA6B4"), "glass")
	_box(Vector3(3.18, 0.18, 2.82), Vector3(0, 2.35, -0.08), Color("#E8E4D8"), "concrete")
	_box(Vector3(2.72, 0.18, 2.46), Vector3(0, 2.54, -0.08), Color("#527B59"), "plaster")
	for x in [-1.0, 0.0, 1.0]:
		_cylinder(0.07, 0.65, Vector3(x, 2.95, -0.78), Color("#76563B"), "wood")
		_sphere(0.34, Vector3(x, 3.35, -0.78), Color("#4F8757"), "plaster", 0.72)
	_box(Vector3(1.12, 0.12, 0.9), Vector3(-0.88, 2.8, 0.62), Color("#D5B58B"), "wood")
	_box(Vector3(0.72, 0.08, 0.72), Vector3(0.8, 2.68, 0.55), Color("#477F58"), "plaster")

# Commercial and office forms use different massing, not a recolored generic shop.
func _build_la_office_tower() -> void:
	_build_reference_style_tower(8.5, 11, 2, 2)

func _build_la_commercial_arcade() -> void:
	_box(Vector3(3.22, 0.42, 3.22), Vector3(0, 0.32, 0), Color("#D4C9B8"), "concrete")
	_box(Vector3(3.0, 2.45, 2.82), Vector3(0, 1.75, -0.08), Color("#D8D1C3"), "plaster")
	_box(Vector3(2.86, 1.22, 0.08), Vector3(0, 1.42, 1.38), Color("#4F8292"), "glass")
	_box(Vector3(3.16, 0.24, 3.0), Vector3(0, 3.08, -0.08), Color("#B58B5B"), "concrete")
	_box(Vector3(3.0, 0.18, 0.42), Vector3(0, 2.62, 1.48), Color("#D7B46E"), "painted_metal")
	for x in [-1.1, 0.0, 1.1]:
		_box(Vector3(0.12, 2.2, 0.16), Vector3(x, 1.45, 1.42), Color("#8C755B"), "wood")
	_box(Vector3(1.1, 0.08, 0.9), Vector3(-0.85, 0.58, -1.35), Color("#8A765F"), "wood")
	_box(Vector3(1.1, 0.08, 0.9), Vector3(0.85, 0.58, -1.35), Color("#8A765F"), "wood")
