extends Node

const WorldPresentationScript = preload("res://scripts/world/WorldPresentation.gd")
const PassengerFerryScript = preload("res://scripts/world/CargoShipVisual.gd")


func _ready() -> void:
	call_deferred("_run")


func _run() -> void:
	var presentation := WorldPresentationScript.new()
	get_tree().root.add_child(presentation)
	presentation.call("_build_passenger_harbor")
	var harbor := presentation.get_node_or_null("PassengerHarbor")
	if harbor == null:
		_fail("The live world must build the passenger pier.")
		return
	for required_node in ["ShoreAccessRamp", "PierDeck", "OuterBerthDeck", "FerryGangway", "FerryTerminal"]:
		if harbor.get_node_or_null(required_node) == null:
			_fail("The timber pier is missing " + required_node)
			return
	if harbor.get_child_count() < 45:
		_fail("The pier must contain repeated deck planks, timber piles and edge posts.")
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
		'const PILE_WEATHERED := "#594331"'
	]:
		if not pier_source.contains(required):
			_fail("The timber pier geometry or natural wood palette is incomplete: " + required)
			return

	var world_source := FileAccess.get_file_as_string("res://scripts/world/WorldPresentation.gd")
	for required in [
		"vec3 coastal_teal = vec3(0.015, 0.16, 0.22)",
		"vec3 mediterranean_blue = vec3(0.005, 0.04, 0.17)",
		"vec3 pacific_blue = vec3(0.002, 0.014, 0.085)",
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

	print("[HarborWaterSmoke] PASS: natural timber pier palette, shoreline connection, and 8-passenger ferry cycle")
	ferry.queue_free()
	presentation.queue_free()
	# Let SceneTree detach every generated MeshInstance before the dummy
	# RenderingServer releases the imported/generated mesh resources.
	await get_tree().process_frame
	get_tree().quit(0)


func _fail(message: String) -> void:
	push_error("[HarborWaterSmoke] " + message)
	get_tree().quit(1)
