extends RefCounted

# Simple timber jetty built from standard Godot primitive meshes.
const ROUTE_Z := -22.0
const SHORE_START_X := 100.0
const PIER_END_X := 187.0
const DECK_Y := 0.78
const PIER_WIDTH := 5.8

# Natural sun-weathered timber palette: honey oak deck, subtle plank variation,
# walnut structural beams and darker water-aged piles.
const DECK_HONEY := "#B58A59"
const DECK_LIGHT := "#C39A68"
const DECK_GOLDEN := "#A97B4D"
const BEAM_WALNUT := "#76543A"
const PILE_WEATHERED := "#594331"
const EDGE_POST_OAK := "#896344"

static func build(parent: Node3D) -> Node3D:
	var harbor := parent.get_node_or_null("PassengerHarbor") as Node3D
	if harbor == null:
		harbor = Node3D.new()
		harbor.name = "PassengerHarbor"
		parent.add_child(harbor)

	var materials := {
		"deck": _material(DECK_HONEY, 0.94),
		"alternate_plank": _material(DECK_LIGHT, 0.96),
		"golden_plank": _material(DECK_GOLDEN, 0.95),
		"beam": _material(BEAM_WALNUT, 0.97),
		"pile": _material(PILE_WEATHERED, 1.0),
		"post": _material(EDGE_POST_OAK, 0.96)
	}
	for piece in get_layout_descriptors():
		var piece_name := str(piece["name"])
		var piece_position: Vector3 = piece["position"]
		match str(piece["kind"]):
			"box":
				var dimensions: Vector3 = piece["dimensions"]
				var box_material: Material = materials[str(piece["material"])]
				_add_box(
					harbor,
					piece_name,
					piece_position,
					dimensions,
					box_material,
					float(piece.get("z_rotation", 0.0))
				)
			"cylinder":
				var cylinder_material: Material = materials[str(piece["material"])]
				_add_cylinder(
					harbor,
					piece_name,
					piece_position,
					float(piece["radius"]),
					float(piece["height"]),
					cylinder_material
				)
			"marker":
				var terminal_marker := Node3D.new()
				terminal_marker.name = piece_name
				terminal_marker.position = piece_position
				harbor.add_child(terminal_marker)
	return harbor


static func build_async(parent: Node3D, batch_size: int = 12) -> Node3D:
	var harbor := parent.get_node_or_null("PassengerHarbor") as Node3D
	if harbor == null:
		harbor = Node3D.new()
		harbor.name = "PassengerHarbor"
		parent.add_child(harbor)
	var materials := {
		"deck": _material(DECK_HONEY, 0.94),
		"alternate_plank": _material(DECK_LIGHT, 0.96),
		"golden_plank": _material(DECK_GOLDEN, 0.95),
		"beam": _material(BEAM_WALNUT, 0.97),
		"pile": _material(PILE_WEATHERED, 1.0),
		"post": _material(EDGE_POST_OAK, 0.96)
	}
	var pieces := get_layout_descriptors()
	var safe_batch_size := maxi(batch_size, 1)
	for index in range(pieces.size()):
		var piece: Dictionary = pieces[index]
		var piece_name := str(piece["name"])
		var piece_position: Vector3 = piece["position"]
		match str(piece["kind"]):
			"box":
				_add_box(harbor, piece_name, piece_position, piece["dimensions"], materials[str(piece["material"])], float(piece.get("z_rotation", 0.0)))
			"cylinder":
				_add_cylinder(harbor, piece_name, piece_position, float(piece["radius"]), float(piece["height"]), materials[str(piece["material"])])
			"marker":
				var terminal_marker := Node3D.new()
				terminal_marker.name = piece_name
				terminal_marker.position = piece_position
				harbor.add_child(terminal_marker)
		if (index + 1) % safe_batch_size == 0:
			await parent.get_tree().process_frame
	return harbor


static func get_layout_descriptors() -> Array[Dictionary]:
	# Data-only pier layout shared by the production builder and headless smoke
	# tests. Tests can validate every authored part without creating dozens of
	# MeshInstance3D nodes on Godot's dummy RenderingServer.
	var pieces: Array[Dictionary] = [
		{"kind": "box", "name": "ShoreAccessRamp", "position": Vector3(101.5, 0.56, ROUTE_Z), "dimensions": Vector3(5.0, 0.30, 7.0), "material": "deck"},
		{"kind": "box", "name": "PierDeck", "position": Vector3((SHORE_START_X + PIER_END_X) * 0.5, DECK_Y, ROUTE_Z), "dimensions": Vector3(PIER_END_X - SHORE_START_X, 0.34, PIER_WIDTH), "material": "deck"}
	]

	var plank_index := 0
	for x in range(103, 187, 2):
		var plank_material := "deck"
		if plank_index % 5 == 1:
			plank_material = "alternate_plank"
		elif plank_index % 7 == 3:
			plank_material = "golden_plank"
		pieces.append({
			"kind": "box",
			"name": "DeckPlank_%03d" % plank_index,
			"position": Vector3(float(x), DECK_Y + 0.185, ROUTE_Z),
			"dimensions": Vector3(1.82, 0.055, PIER_WIDTH - 0.12),
			"material": plank_material
		})
		plank_index += 1

	for side in [-1.0, 1.0]:
		var beam_z: float = ROUTE_Z + side * 2.45
		pieces.append({
			"kind": "box",
			"name": "LongitudinalBeam_%s" % str(side),
			"position": Vector3(144.0, 0.48, beam_z),
			"dimensions": Vector3(86.0, 0.38, 0.34),
			"material": "beam"
		})

	var pile_index := 0
	for x in range(104, 188, 7):
		for side in [-1.0, 1.0]:
			var pile_z: float = ROUTE_Z + side * 2.48
			pieces.append({
				"kind": "cylinder",
				"name": "TimberPile_%02d" % pile_index,
				"position": Vector3(float(x), -0.02, pile_z),
				"radius": 0.23,
				"height": 2.25,
				"material": "pile"
			})
			pile_index += 1

	var post_index := 0
	for x in range(105, 187, 10):
		for side in [-1.0, 1.0]:
			var post_z: float = ROUTE_Z + side * (PIER_WIDTH * 0.5 - 0.18)
			pieces.append({
				"kind": "box",
				"name": "TimberEdgePost_%02d" % post_index,
				"position": Vector3(float(x), 1.42, post_z),
				"dimensions": Vector3(0.48, 1.35, 0.48),
				"material": "post"
			})
			post_index += 1

	pieces.append({
		"kind": "box",
		"name": "OuterBerthDeck",
		"position": Vector3(181.5, DECK_Y, ROUTE_Z),
		"dimensions": Vector3(11.0, 0.36, 8.0),
		"material": "deck"
	})
	pieces.append({
		"kind": "box",
		"name": "FerryGangway",
		"position": Vector3(187.0, 0.98, ROUTE_Z),
		"dimensions": Vector3(5.0, 0.16, 2.4),
		"material": "alternate_plank",
		"z_rotation": deg_to_rad(2.0)
	})
	pieces.append({
		"kind": "marker",
		"name": "FerryTerminal",
		"position": Vector3(174.0, DECK_Y, ROUTE_Z)
	})
	return pieces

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
