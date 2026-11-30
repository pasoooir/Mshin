extends SceneTree

const HighwaySweptSurfaceScript = preload("res://scripts/world/HighwaySweptSurface.gd")

func _initialize() -> void:
	var straight := PackedVector3Array([
		Vector3(-6.0, 0.0, -20.0),
		Vector3(-6.0, 0.0, 0.0),
		Vector3(-6.0, 0.0, 20.0)
	])
	var validation: Dictionary = HighwaySweptSurfaceScript.validate_path(straight, 11.2)
	_expect(bool(validation.get("valid", false)), "A valid three-sample straight motorway path must pass validation.")
	_expect(is_equal_approx(float(validation.get("length", 0.0)), 40.0), "Path length must use accumulated segment lengths.")
	var mesh: ArrayMesh = HighwaySweptSurfaceScript.build_ribbon_mesh(straight, 11.2)
	_expect(mesh != null, "A valid straight road must generate an ArrayMesh.")
	if mesh != null:
		_expect(mesh.get_surface_count() == 1, "A swept road surface must use one batched mesh surface.")
		var arrays := mesh.surface_get_arrays(0)
		var vertices: PackedVector3Array = arrays[Mesh.ARRAY_VERTEX]
		var indices: PackedInt32Array = arrays[Mesh.ARRAY_INDEX]
		_expect(vertices.size() == 8, "Two path segments must generate eight quad vertices.")
		_expect(indices.size() == 12, "Two path segments must generate four triangles.")
		var bounds := mesh.get_aabb()
		_expect(is_equal_approx(bounds.size.x, 11.2), "Generated road width must equal the requested carriageway width.")
		_expect(is_equal_approx(bounds.size.z, 40.0), "Generated road length must span the complete centreline.")
	var curve := PackedVector3Array([
		Vector3(0.0, 0.0, 0.0),
		Vector3(0.0, 0.0, 10.0),
		Vector3(5.0, 0.0, 20.0),
		Vector3(15.0, 0.0, 25.0)
	])
	var curved_mesh := HighwaySweptSurfaceScript.build_ribbon_mesh(curve, 7.0)
	_expect(curved_mesh != null and curved_mesh.get_surface_count() == 1, "A curved sampled centreline must generate a continuous single-surface mesh.")
	var bezier_start := Vector3(-12.0, 0.0, -8.0)
	var bezier_finish := Vector3(14.0, 0.0, 16.0)
	var bezier_path := HighwaySweptSurfaceScript.sample_cubic_bezier(
		bezier_start, Vector3(-12.0, 0.0, 8.0), Vector3(14.0, 0.0, 8.0), bezier_finish, 16
	)
	_expect(bezier_path.size() == 17, "Cubic ramp centreline sampling must return the requested number of intervals plus endpoints.")
	_expect(bezier_path[0].is_equal_approx(bezier_start) and bezier_path[bezier_path.size() - 1].is_equal_approx(bezier_finish), "Cubic ramp samples must preserve their exact endpoints.")
	_expect(HighwaySweptSurfaceScript.build_ribbon_mesh(bezier_path, 6.0) != null, "A sampled cubic ramp centreline must generate a valid swept road surface.")
	var duplicate_point := PackedVector3Array([Vector3.ZERO, Vector3.ZERO])
	_expect(not bool(HighwaySweptSurfaceScript.validate_path(duplicate_point, 8.0).get("valid", true)), "Degenerate centreline segments must be rejected.")
	_expect(not bool(HighwaySweptSurfaceScript.validate_path(straight, 0.0).get("valid", true)), "Zero-width roads must be rejected.")
	if failures.is_empty():
		print("[HighwaySweptSurfaceSmoke] PASS")
		quit(0)
	else:
		for failure in failures:
			push_error("[HighwaySweptSurfaceSmoke] " + failure)
		quit(1)

var failures: Array[String] = []

func _expect(condition: bool, message: String) -> void:
	if not condition:
		failures.append(message)
