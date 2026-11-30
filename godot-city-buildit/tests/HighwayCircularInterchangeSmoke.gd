extends SceneTree

const CircularInterchange = preload("res://scripts/world/HighwayCircularInterchange.gd")

var failures: Array[String] = []

func _initialize() -> void:
	var root := Node3D.new()
	var asphalt := StandardMaterial3D.new()
	asphalt.albedo_color = Color("#555C59")
	CircularInterchange.build(root, -55.0, asphalt)
	_expect(root.get_node_or_null("InterchangeCityOverpass") != null, "The city overpass deck must be created.")
	for ramp_name in ["ConnectedRamp_NorthToCity", "ConnectedRamp_SouthToCity", "ConnectedRamp_CityToNorth", "ConnectedRamp_CityToSouth"]:
		var ramp := root.get_node_or_null(ramp_name) as MeshInstance3D
		_expect(ramp != null, "Missing connected interchange ramp: " + ramp_name)
		if ramp != null:
			_expect(ramp.mesh != null and ramp.mesh.get_surface_count() == 1, "Connected ramp must have one continuous swept mesh: " + ramp_name)
	_expect(root.get_child_count() >= 25, "The interchange must include deck, four connected ramps, safety edges and structural supports.")
	root.free()
	if failures.is_empty():
		print("[HighwayCircularInterchangeSmoke] PASS")
		quit(0)
	else:
		for failure in failures:
			push_error("[HighwayCircularInterchangeSmoke] " + failure)
		quit(1)

func _expect(condition: bool, message: String) -> void:
	if not condition:
		failures.append(message)
