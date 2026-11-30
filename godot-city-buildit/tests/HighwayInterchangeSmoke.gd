extends SceneTree

const Interchange = preload("res://scripts/world/HighwayInterchange.gd")

func _initialize() -> void:
	var layout: Dictionary = Interchange.validate_layout()
	_expect(bool(layout.get("valid", false)), "The grade-separated diamond interchange geometry must pass validation: " + str(layout))
	_expect(int(layout.get("ramp_count", 0)) == 4, "A complete interchange must define four ramp movements.")
	var definitions: Array[Dictionary] = Interchange.get_ramp_definitions()
	var kinds: Dictionary = {"entry": 0, "exit": 0}
	var ids: Dictionary = {}
	for definition in definitions:
		var ramp_id := str(definition.get("id", ""))
		_expect(not ids.has(ramp_id), "Ramp IDs must be unique.")
		ids[ramp_id] = true
		var kind := str(definition.get("kind", ""))
		kinds[kind] = int(kinds.get(kind, 0)) + 1
		var path := Interchange.sample_ramp(definition)
		_expect(path.size() == Interchange.RAMP_SAMPLE_COUNT + 1, "Each ramp must use a stable, evenly sampled centreline.")
		_expect(path[0].is_equal_approx(definition["start"]), "Ramp centreline must preserve its freeway terminal.")
		_expect(path[path.size() - 1].is_equal_approx(definition["finish"]), "Ramp centreline must preserve its crossroad terminal.")
		var mesh := HighwaySweptSurface.build_ribbon_mesh(path, Interchange.RAMP_WIDTH)
		_expect(mesh != null and mesh.get_surface_count() == 1, "Each ramp must build one continuous swept road surface.")
	_expect(int(kinds["entry"]) == 2 and int(kinds["exit"]) == 2, "The interchange must contain two entries and two exits.")
	if failures.is_empty():
		print("[HighwayInterchangeSmoke] PASS")
		quit(0)
	else:
		for failure in failures:
			push_error("[HighwayInterchangeSmoke] " + failure)
		quit(1)

var failures: Array[String] = []

func _expect(condition: bool, message: String) -> void:
	if not condition:
		failures.append(message)
