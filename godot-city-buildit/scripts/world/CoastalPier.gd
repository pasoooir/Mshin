extends RefCounted

# Simple timber jetty inspired by the supplied reference image.
# Standard Godot primitive meshes only: no custom mesh generation or plugin.
const ROUTE_Z := -22.0
const SHORE_START_X := 100.0
const PIER_END_X := 187.0
const DECK_Y := 0.78
const PIER_WIDTH := 5.8

static func build(parent: Node3D) -> Node3D:
	var harbor := Node3D.new()
	harbor.name = "PassengerHarbor"
	parent.add_child(harbor)
	var deck_material := _material("#A98253", 0.92)
	var alternate_plank := _material("#B99161", 0.94)
	var beam_material := _material("#725137", 0.96)
	var pile_material := _material("#60452F", 0.98)

	# Landing apron overlaps the sand; the walkway continues to the ferry berth.
	_add_box(harbor, "ShoreLandingApron", Vector3(101.5, 0.56, ROUTE_Z), Vector3(5.0, 0.30, 7.0), deck_material)
	_add_box(harbor, "PierDeck", Vector3((SHORE_START_X + PIER_END_X) * 0.5, DECK_Y, ROUTE_Z), Vector3(PIER_END_X - SHORE_START_X, 0.34, PIER_WIDTH), deck_material)

	# Individual crosswise planks create the visible timber-board surface.
	var plank_index := 0
	for x in range(103, 187, 2):
		_add_box(harbor, "DeckPlank_%03d" % plank_index, Vector3(float(x), DECK_Y + 0.185, ROUTE_Z), Vector3(1.82, 0.055, PIER_WIDTH - 0.12), alternate_plank if plank_index % 3 == 0 else deck_material)
		plank_index += 1

	# Longitudinal support beams and paired timber piles below the waterline.
	for side in [-1.0, 1.0]:
		var beam_z: float = ROUTE_Z + side * 2.45
		_add_box(harbor, "LongitudinalBeam_%s" % str(side), Vector3(144.0, 0.48, beam_z), Vector3(86.0, 0.38, 0.34), beam_material)
	var pile_index := 0
	for x in range(104, 188, 7):
		for side in [-1.0, 1.0]:
			var pile_z: float = ROUTE_Z + side * 2.48
			_add_cylinder(harbor, "TimberPile_%02d" % pile_index, Vector3(float(x), -0.02, pile_z), 0.23, 2.25, pile_material)
			pile_index += 1

	# Simple square bollards; the sides remain open like the reference.
	var post_index := 0
	for x in range(105, 187, 10):
		for side in [-1.0, 1.0]:
			var post_z: float = ROUTE_Z + side * (PIER_WIDTH * 0.5 - 0.18)
			_add_box(harbor, "TimberEdgePost_%02d" % post_index, Vector3(float(x), 1.42, post_z), Vector3(0.48, 1.35, 0.48), beam_material)
			post_index += 1

	# A wider wooden landing at the outer end; no modern terminal building.
	_add_box(harbor, "OuterBerthDeck", Vector3(181.5, DECK_Y, ROUTE_Z), Vector3(11.0, 0.36, 8.0), deck_material)
	_add_box(harbor, "FerryGangway", Vector3(187.0, 0.98, ROUTE_Z), Vector3(5.0, 0.16, 2.4), alternate_plank, deg_to_rad(2.0))
	# Retain a lightweight marker for passenger-stop lookup.
	var terminal_marker := Node3D.new()
	terminal_marker.name = "FerryTerminal"
	terminal_marker.position = Vector3(174.0, DECK_Y, ROUTE_Z)
	harbor.add_child(terminal_marker)
	return harbor


static func _material(color: String, roughness: float) -> StandardMaterial3D:
	var material := StandardMaterial3D.new()
	material.albedo_color = Color(color)
	material.roughness = roughness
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
	mesh.bottom_radius = radius * 1.12
	mesh.height = height
	mesh.radial_segments = 8
	instance.mesh = mesh
	instance.position = cylinder_position
	instance.material_override = material
	instance.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	parent.add_child(instance)
