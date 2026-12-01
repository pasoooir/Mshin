extends RefCounted

# A continuous shore-to-berth pier aligned with the passenger ferry route.
# Coastline at ROUTE_Z is approximately x=101 m; the deck begins on the sand
# and reaches the existing ferry gangway at x=187 m.
const ROUTE_Z := -22.0
const SHORE_START_X := 106.0
const PIER_END_X := 187.0
const DECK_TOP_Y := 0.83

static func build(parent: Node3D) -> Node3D:
	var harbor := Node3D.new()
	harbor.name = "PassengerHarbor"
	parent.add_child(harbor)

	var timber := _material("#987653", 0.88)
	var timber_light := _material("#B18C61", 0.9)
	var trim := _material("#E4D9C3", 0.82)
	var metal := _material("#536A70", 0.48, 0.55)
	var piling_material := _material("#5D4938", 0.96)
	var glass := _material("#69A9B8", 0.24, 0.08)
	var terminal_wall := _material("#F0E8D8", 0.84)
	var roof := _material("#315D69", 0.78)
	var lamp_material := _material("#F6E7B8", 0.3, 0.0, true)

	# Shore ramp overlaps the sand apron and the first pier section. There is
	# no gap between the beach, ramp and the long deck.
	_add_box(harbor, "ShoreAccessRamp", Vector3(102.5, 0.43, ROUTE_Z), Vector3(7.0, 0.22, 8.2), timber_light, deg_to_rad(4.5))
	_add_box(harbor, "ShoreLandingApron", Vector3(100.2, 0.22, ROUTE_Z), Vector3(4.2, 0.18, 9.0), timber, 0.0)

	var deck_center := (SHORE_START_X + PIER_END_X) * 0.5
	var deck_length := PIER_END_X - SHORE_START_X
	_add_box(harbor, "PierDeck", Vector3(deck_center, 0.66, ROUTE_Z), Vector3(deck_length, 0.34, 7.2), timber)
	_add_box(harbor, "PierDeckCenterInlay", Vector3(deck_center, 0.835, ROUTE_Z), Vector3(deck_length - 1.0, 0.025, 5.9), timber_light)

	# A wider arrival plaza surrounds the terminal; the outer head widens into
	# a proper ferry berth rather than ending as a narrow floating strip.
	_add_box(harbor, "TerminalPlazaDeck", Vector3(155.5, 0.69, ROUTE_Z), Vector3(19.0, 0.36, 12.4), timber)
	_add_box(harbor, "OuterBerthDeck", Vector3(179.0, 0.69, ROUTE_Z), Vector3(16.0, 0.36, 11.0), timber)
	_add_box(harbor, "OuterBerthTrim", Vector3(179.0, 0.885, ROUTE_Z), Vector3(15.2, 0.035, 10.2), trim)

	# Structural piles continue under the whole offshore deck.
	var pile_index := 0
	for x in range(108, 187, 6):
		for z in [ROUTE_Z - 3.0, ROUTE_Z + 3.0]:
			_add_cylinder(harbor, "PierPile_%02d" % pile_index, Vector3(float(x), -0.02, z), 0.19, 1.85, piling_material)
			pile_index += 1
	for x in [153.0, 159.0, 165.0, 171.0, 177.0, 183.0]:
		for z in [ROUTE_Z - 5.0, ROUTE_Z + 5.0]:
			_add_cylinder(harbor, "BerthPile_%02d" % pile_index, Vector3(x, -0.02, z), 0.23, 1.9, piling_material)
			pile_index += 1

	# Stainless-look guardrails protect the long approach; the terminal and
	# berth openings remain clear for passenger flow and vessel access.
	for side in [-1.0, 1.0]:
		var rail_z := ROUTE_Z + side * 3.38
		for x in range(110, 148, 4):
			_add_cylinder(harbor, "RailPost_%s_%d" % [str(side), x], Vector3(float(x), 1.30, rail_z), 0.065, 0.94, metal)
		_add_box(harbor, "UpperRail_%s" % str(side), Vector3(128.0, 1.72, rail_z), Vector3(38.0, 0.10, 0.10), trim)
		_add_box(harbor, "LowerRail_%s" % str(side), Vector3(128.0, 1.22, rail_z), Vector3(38.0, 0.075, 0.075), metal)
		for x in range(170, 183, 4):
			_add_cylinder(harbor, "BerthRailPost_%s_%d" % [str(side), x], Vector3(float(x), 1.30, ROUTE_Z + side * 5.1), 0.065, 0.94, metal)
		_add_box(harbor, "BerthUpperRail_%s" % str(side), Vector3(176.0, 1.72, ROUTE_Z + side * 5.1), Vector3(12.0, 0.10, 0.10), trim)

	# Warm, restrained pier lighting, batched as a handful of simple fixtures.
	for index in range(6):
		var x := 113.0 + float(index) * 13.0
		var z := ROUTE_Z - 2.35
		_add_cylinder(harbor, "PierLampPost_%02d" % index, Vector3(x, 1.72, z), 0.075, 1.85, metal)
		_add_box(harbor, "PierLampHead_%02d" % index, Vector3(x, 2.68, z), Vector3(0.58, 0.16, 0.42), lamp_material)

	# Modern, low-profile passenger terminal with a glazed sea-facing facade.
	_add_box(harbor, "FerryTerminal", Vector3(155.5, 2.10, ROUTE_Z), Vector3(7.0, 2.5, 8.0), terminal_wall)
	_add_box(harbor, "TerminalWaterfrontWindows", Vector3(159.08, 2.10, ROUTE_Z), Vector3(0.08, 1.55, 6.0), glass)
	_add_box(harbor, "TerminalRoof", Vector3(155.5, 3.43, ROUTE_Z), Vector3(8.2, 0.20, 9.0), roof)
	_add_box(harbor, "TerminalCanopy", Vector3(150.7, 1.83, ROUTE_Z), Vector3(2.4, 0.14, 8.5), trim)

	var sign := Label3D.new()
	sign.name = "PassengerFerrySign"
	sign.text = "FERRY TERMINAL"
	sign.font_size = 42
	sign.pixel_size = 0.012
	sign.position = Vector3(159.2, 3.0, ROUTE_Z)
	sign.rotation.y = deg_to_rad(90.0)
	sign.modulate = Color("#F6F0E3")
	harbor.add_child(sign)

	# Gangway meets the ferry bow at the existing berth coordinate.
	_add_box(harbor, "FerryGangway", Vector3(187.0, 0.91, ROUTE_Z), Vector3(6.0, 0.16, 2.5), trim, deg_to_rad(3.0))
	return harbor


static func _material(color: String, roughness: float, metallic: float = 0.0, emissive: bool = false) -> StandardMaterial3D:
	var material := StandardMaterial3D.new()
	material.albedo_color = Color(color)
	material.roughness = roughness
	material.metallic = metallic
	if emissive:
		material.emission_enabled = true
		material.emission = Color(color)
		material.emission_energy_multiplier = 0.55
	return material


static func _add_box(parent: Node3D, node_name: String, box_position: Vector3, dimensions: Vector3, material: Material, z_rotation: float = 0.0) -> void:
	var instance := MeshInstance3D.new()
	instance.name = node_name
	var mesh := BoxMesh.new()
	mesh.size = dimensions
	instance.mesh = mesh
	instance.position = box_position
	instance.rotation.z = z_rotation
	instance.material_override = material
	instance.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	parent.add_child(instance)


static func _add_cylinder(parent: Node3D, node_name: String, cylinder_position: Vector3, radius: float, height: float, material: Material) -> void:
	var instance := MeshInstance3D.new()
	instance.name = node_name
	var mesh := CylinderMesh.new()
	mesh.top_radius = radius
	mesh.bottom_radius = radius * 1.18
	mesh.height = height
	mesh.radial_segments = 10
	instance.mesh = mesh
	instance.position = cylinder_position
	instance.material_override = material
	instance.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	parent.add_child(instance)
