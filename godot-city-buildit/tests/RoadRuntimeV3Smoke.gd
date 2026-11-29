extends SceneTree

const RuntimeScript = preload("res://scripts/roads_v3/RoadNetworkRuntimeV3.gd")

func _initialize() -> void:
	call_deferred("_run")

func _run() -> void:
	var runtime := RuntimeScript.new()
	root.add_child(runtime)
	var widths := PackedFloat32Array([6.0, 6.0])
	assert(runtime.add_path("west", PackedVector3Array([Vector3(-10.0, 0.0, 0.0), Vector3.ZERO]), widths))
	await process_frame
	assert(runtime.add_path("east", PackedVector3Array([Vector3.ZERO, Vector3(10.0, 0.0, 0.0)]), widths))
	await process_frame
	assert(runtime.get_path_count() == 2)
	assert(runtime.get_rendered_path_count() == 2)
	assert(runtime.get_rendered_junction_count() == 0)
	assert(runtime.add_path("north", PackedVector3Array([Vector3.ZERO, Vector3(0.0, 0.0, -10.0)]), widths))
	await process_frame
	assert(runtime.get_path_count() == 3)
	assert(runtime.get_junction_count() == 1)
	assert(runtime.get_rendered_junction_count() == 1)
	assert(runtime.get_child_count() == 16)
	var snapshot := runtime.to_dict()
	var restored := RuntimeScript.new()
	root.add_child(restored)
	assert(restored.restore_network(snapshot))
	await process_frame
	assert(restored.to_dict() == snapshot)
	assert(restored.get_rendered_path_count() == 3)
	assert(restored.get_rendered_junction_count() == 1)
	assert(not runtime.add_path("bad-width", PackedVector3Array([Vector3.ZERO, Vector3(5.0, 0.0, 0.0)]), PackedFloat32Array([0.0, 6.0])))
	assert(runtime.get_path_count() == 3)
	var vertical_only := PackedVector3Array([Vector3.ZERO, Vector3(0.0, 5.0, 0.0)])
	assert(not runtime.add_path("invalid-render", vertical_only, widths))
	assert(runtime.get_path_count() == 3)
	assert(runtime.to_dict() == snapshot)
	assert(runtime.remove_path("north"))
	await process_frame
	assert(runtime.get_path_count() == 2)
	assert(runtime.get_junction_count() == 0)
	assert(runtime.get_rendered_junction_count() == 0)
	assert(runtime.get_rendered_path_count() == 2)
	assert(not runtime.remove_path("missing"))
	print("[RoadRuntimeV3Smoke] PASS: atomic path rendering, junction rebuild, invalid mutation rollback and schema restore")
	quit(0)
