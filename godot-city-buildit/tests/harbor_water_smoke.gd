extends Node

const PassengerFerryScript = preload("res://scripts/world/CargoShipVisual.gd")
const CoastalPierScript = preload("res://scripts/world/CoastalPier.gd")
const CoastalBiomeScript = preload("res://scripts/world/CoastalBiome.gd")


func _ready() -> void:
	call_deferred("_run")


func _run() -> void:
	# Validate the same data-only layout consumed by the production pier builder.
	# Avoid creating 90 renderer-backed MeshInstance3D nodes on Godot's dummy
	# headless renderer, which reports null mesh RIDs during node teardown.
	var pier_layout := CoastalPierScript.get_layout_descriptors()
	if pier_layout.size() != 91:
		_fail("The timber pier layout must contain all 91 authored geometry pieces; found %d." % pier_layout.size())
		return
	var pier_names: Dictionary = {}
	var plank_count := 0
	var pile_count := 0
	var edge_post_count := 0
	for piece in pier_layout:
		var piece_name := str(piece.get("name", ""))
		pier_names[piece_name] = true
		if piece_name.begins_with("DeckPlank_"):
			plank_count += 1
		elif piece_name.begins_with("TimberPile_"):
			pile_count += 1
		elif piece_name.begins_with("TimberEdgePost_"):
			edge_post_count += 1
	for required_node in ["ShoreAccessRamp", "PierDeck", "OuterBerthDeck", "FerryGangway", "FerryTerminal"]:
		if not pier_names.has(required_node):
			_fail("The timber pier layout is missing " + required_node)
			return
	if plank_count != 42 or pile_count != 24 or edge_post_count != 18:
		_fail("The pier must preserve 42 planks, 24 timber piles and 18 edge posts.")
		return

	var pier_source := FileAccess.get_file_as_string("res://scripts/world/CoastalPier.gd")
	for required in [
		"const SHORE_START_X := 100.0",
		"const PIER_END_X := 187.0",
		"DeckPlank_",
		"TimberPile_",
		"TimberEdgePost_",
		'const DECK_HONEY := "#B58A59"',
		'const DECK_LIGHT := "#C39A68"',
		'const DECK_GOLDEN := "#A97B4D"',
		'const BEAM_WALNUT := "#76543A"',
		'const PILE_WEATHERED := "#594331"',
		"static func get_layout_descriptors() -> Array[Dictionary]:",
		"for piece in get_layout_descriptors():",
		"_add_box(",
		"_add_cylinder("
	]:
		if not pier_source.contains(required):
			_fail("The timber pier geometry or natural wood palette is incomplete: " + required)
			return

	var world_source := FileAccess.get_file_as_string("res://scripts/world/WorldPresentation.gd")
	var coastal_source := FileAccess.get_file_as_string("res://scripts/world/CoastalBiome.gd")
	for required in [
		"const STRAIT_CENTER_LOCAL_X := 22.0",
		"const STRAIT_HALF_WIDTH := 72.0",
		"const STRAIT_FLOOR_HEIGHT := -0.35",
		"const STRAIT_SHOULDER_WIDTH := 18.0",
		"var has_strait_channel := wall_name == \"EastPerimeter\"",
		"strait_half_width",
		"strait_floor_height"
	]:
		if not coastal_source.contains(required):
			_fail("The eastern mountain perimeter must contain a navigable sea strait: " + required)
			return
	if not world_source.contains("const OFFSHORE_WATER_EDGE := 1500.0") or not world_source.contains("_create_coastal_water_mesh(32.0, OFFSHORE_WATER_EDGE"):
		_fail("Coastal water must continue beyond the eastern mountain wall into open sea.")
		return

	# Inspect the actual generated east-ridge mesh, not just source-code tokens.
	# Every vertex across the 144 m navigable corridor must be below water level
	# for all depth rows, otherwise a high ridge surface can still block ships.
	var biome := CoastalBiomeScript.new()
	var east_ridge: ArrayMesh = biome._build_ridge_mesh(
		900.0, 130.0, 122.0, 1030,
		0.0, 0.0, 3.12, 13.0,
		22.0, 72.0, -0.35, 18.0
	)
	var ridge_vertices: PackedVector3Array = east_ridge.surface_get_arrays(0)[Mesh.ARRAY_VERTEX]
	var channel_vertices := 0
	for vertex in ridge_vertices:
		if absf(vertex.x - 22.0) <= 71.9:
			channel_vertices += 1
			if vertex.y > -0.34:
				_fail("The east-ridge strait still contains a mountain surface above the waterline.")
				biome.free()
				return
	if channel_vertices < 100:
		_fail("The east-ridge strait mesh does not contain a continuous lowered channel.")
		biome.free()
		return
	biome.free()

	var ship_source := FileAccess.get_file_as_string("res://scripts/world/CargoShipVisual.gd")
	for required in [
		"const DEPARTURE_X := 1260.0",
		"const EXIT_SPEED := 30.0",
		"VoyageState.RETURNING",
		"func has_exited_to_open_sea() -> bool"
	]:
		if not ship_source.contains(required):
			_fail("The cargo ship must use the eastern strait as its open-sea exit route: " + required)
			return

	for required in [
		"vec3 lagoon_teal = vec3(0.035, 0.285, 0.325)",
		"vec3 coastal_blue = vec3(0.025, 0.205, 0.315)",
		"vec3 ocean_blue = vec3(0.012, 0.112, 0.245)",
		"vec3 deep_pacific = vec3(0.006, 0.052, 0.135)",
		"float cross_wave = cos(",
		"float glint_pattern = pow(",
		"vec3 clear_turquoise = vec3(0.055, 0.385, 0.365)",
		"float foam_breakup = smoothstep(",
		"wave_normal_x",
		"shallow_wave_x",
		"FerryGangway",
		"PassengerHarbor"
	]:
		if not world_source.contains(required):
			_fail("Pacific water or harbor visual is missing: " + required)
			return

	var ferry := PassengerFerryScript.new()
	get_tree().root.add_child(ferry)
	ferry.set_process(false)
	if ferry.get_waiting_passenger_count() != 8:
		_fail("The arriving ferry must initialize all eight passenger actors.")
		return
	for index in range(8):
		if ferry.get_node_or_null("Passenger_%02d" % index) == null:
			_fail("The arriving ferry is missing passenger actor %d." % index)
			return

	for frame in range(28):
		ferry.call("_process", 1.0)
		await get_tree().process_frame

	if ferry.get_completed_voyages() < 1:
		_fail("The ferry did not reach its harbor berth.")
		return
	if ferry.get_last_voyage_unloaded_count() != 8:
		_fail("All eight passengers must disembark before the ferry departs.")
		return
	if ferry.get_waiting_passenger_count() != 0 or ferry.get_walking_passenger_count() != 0:
		_fail("Passengers must finish walking from the gangway to the pier.")
		return

	# Continue the same production state machine until the ship clears the
	# eastern perimeter and reaches open water beyond the mountain wall.
	for frame in range(50):
		ferry.call("_process", 1.0)
		await get_tree().process_frame
	if not ferry.has_exited_to_open_sea():
		_fail("The cargo ship did not clear the eastern strait into open sea.")
		return

	print("[HarborWaterSmoke] PASS: timber harbor, continuous ocean strait, and cargo ship open-sea exit")
	ferry.queue_free()
	await get_tree().process_frame
	get_tree().quit(0)


func _fail(message: String) -> void:
	push_error("[HarborWaterSmoke] " + message)
	get_tree().quit(1)
