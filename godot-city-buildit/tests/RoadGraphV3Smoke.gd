extends SceneTree

const RoadGraphScript = preload("res://scripts/roads_v3/RoadGraphV3.gd")
const NetworkData = preload("res://scripts/roads_v3/data/RoadNetworkDataV3.gd")
const PlacementController = preload("res://scripts/roads_v3/RoadPlacementControllerV3.gd")

func _initialize() -> void:
	call_deferred("_run")

func _run() -> void:
	var graph = RoadGraphScript.new()
	var widths := PackedFloat32Array([6.0, 6.0])
	assert(graph.add_path("west", PackedVector3Array([Vector3(-10, 0, 0), Vector3(0, 0, 0)]), widths))
	assert(graph.add_path("east", PackedVector3Array([Vector3(0.01, 0, 0), Vector3(10, 0, 0)]), widths))
	assert(graph.add_path("north", PackedVector3Array([Vector3(0, 0, 0), Vector3(0, 0, -10)]), widths))
	assert(graph.get_path_count() == 3)
	assert(graph.get_node_count() == 4)
	assert(graph.get_junction_count() == 1)
	assert(graph.get_connected_paths("west") == PackedStringArray(["east", "north"]))
	assert(graph.get_path_ids() == PackedStringArray(["east", "north", "west"]))
	assert(graph.are_paths_connected("west", "north"))
	assert(not graph.are_paths_connected("west", "missing"))
	assert(graph.get_connected_component("west") == PackedStringArray(["east", "north", "west"]))
	var endpoints: Vector2i = graph.get_path_endpoint_nodes("west")
	assert(endpoints.x > 0 and endpoints.y > 0 and endpoints.x != endpoints.y)
	assert(graph.get_node_position(endpoints.x).distance_to(Vector3(-10, 0, 0)) < 0.001)
	assert(graph.validate().is_empty())
	var nodes_before_rejected_path := graph.get_node_count()
	assert(not graph.add_path("duplicate", PackedVector3Array([Vector3(0, 0, 0), Vector3(0, 0, 0)]), widths))
	assert(graph.get_node_count() == nodes_before_rejected_path)
	assert(not graph.add_path("bad-width", PackedVector3Array([Vector3(0, 0, 0), Vector3(5, 0, 0)]), PackedFloat32Array([0.0, 6.0])))
	assert(not graph.add_path("bad-points", PackedVector3Array([Vector3.ZERO]), PackedFloat32Array([6.0])))
	var saved := graph.to_dict()
	assert(int(saved.get("schema", 0)) == 3)
	assert(saved.get("paths", []).size() == 3)
	var network_data = NetworkData.from_graph(graph)
	assert(network_data != null)
	assert(network_data.is_valid())
	var network_snapshot: Dictionary = network_data.to_dict()
	assert(int(network_snapshot.get("schema", 0)) == 3)
	assert(network_snapshot.get("paths", []).size() == 3)
	assert(network_snapshot.get("junctions", []).size() == 4)
	var restored = NetworkData.from_dict(network_snapshot)
	assert(restored != null and restored.is_valid())
	assert(restored.to_dict() == network_snapshot)
	var restored_graph = RoadGraphScript.from_dict(network_snapshot)
	assert(restored_graph != null)
	assert(restored_graph.get_path_ids() == graph.get_path_ids())
	assert(restored_graph.get_node_count() == graph.get_node_count())
	assert(restored_graph.get_connected_component("west") == graph.get_connected_component("west"))
	assert(restored_graph.to_dict() == network_snapshot)
	var corrupt_endpoint := network_snapshot.duplicate(true)
	corrupt_endpoint["junctions"][0]["position"]["x"] = 999.0
	assert(NetworkData.from_dict(corrupt_endpoint) == null)
	assert(RoadGraphScript.from_dict({"schema": 2, "paths": []}) == null)
	var unsupported_snapshot := network_snapshot.duplicate(true)
	unsupported_snapshot["schema"] = 2
	assert(NetworkData.from_dict(unsupported_snapshot) == null)
	var split_graph = RoadGraphScript.new()
	assert(split_graph.add_path("mainline", PackedVector3Array([Vector3(-10.0, 0.0, 0.0), Vector3(10.0, 0.0, 0.0)]), PackedFloat32Array([4.0, 8.0])))
	assert(split_graph.add_path("tee", PackedVector3Array([Vector3(0.0, 0.0, -8.0), Vector3(0.0, 0.0, 0.2)]), widths))
	assert(split_graph.get_path_count() == 3)
	assert(split_graph.get_node_count() == 4)
	assert(split_graph.get_junction_count() == 1)
	var tee_endpoints: Vector2i = split_graph.get_path_endpoint_nodes("tee")
	var split_node := tee_endpoints.y
	assert(split_graph.get_node_paths(split_node).size() == 3)
	assert(split_graph.get_path("tee")["points"][1] == Vector3.ZERO)
	assert(split_graph.are_paths_connected("mainline", "tee"))
	assert(split_graph.validate().is_empty())
	var split_ids := split_graph.get_path_ids()
	var split_continuation := ""
	for candidate_id in split_ids:
		if candidate_id != "mainline" and candidate_id != "tee":
			split_continuation = candidate_id
	assert(not split_continuation.is_empty())
	assert(absf(float(split_graph.get_path(split_continuation)["widths"][0]) - 6.0) < 0.001)
	var split_snapshot := split_graph.to_dict()
	var split_restored = RoadGraphScript.from_dict(split_snapshot)
	assert(split_restored != null and split_restored.validate().is_empty())
	assert(split_restored.to_dict() == split_snapshot)

	# A true interior-to-interior crossing must split both roads and create
	# one degree-four graph junction, not merely overlap two independent meshes.
	var crossing_graph = RoadGraphScript.new()
	assert(crossing_graph.add_path("east-west", PackedVector3Array([
		Vector3(-10.0, 0.0, 0.0), Vector3(10.0, 0.0, 0.0)
	]), PackedFloat32Array([4.0, 8.0])))
	assert(crossing_graph.add_path("north-south", PackedVector3Array([
		Vector3(0.0, 0.0, -10.0), Vector3(0.0, 0.0, 10.0)
	]), widths))
	assert(crossing_graph.get_path_count() == 4)
	assert(crossing_graph.get_junction_count() == 1)
	var crossing_node := crossing_graph.get_path_endpoint_nodes("east-west").y
	assert(crossing_graph.get_node_paths(crossing_node).size() == 4)
	assert(crossing_graph.are_paths_connected("east-west", "north-south"))
	var east_west_split_id := ""
	for crossing_path_id in crossing_graph.get_path_ids():
		if crossing_path_id.begins_with("east-west#split-"):
			east_west_split_id = crossing_path_id
	assert(not east_west_split_id.is_empty())
	assert(absf(float(crossing_graph.get_path("east-west")["widths"][1]) - 6.0) < 0.001)
	assert(absf(float(crossing_graph.get_path(east_west_split_id)["widths"][0]) - 6.0) < 0.001)
	assert(crossing_graph.validate().is_empty())

	# Crossings at authored interior knots must also promote the knot to a
	# shared graph node, preserving the original width profile on both halves.
	var knot_crossing_graph = RoadGraphScript.new()
	assert(knot_crossing_graph.add_path("knotted-road", PackedVector3Array([
		Vector3(-10.0, 0.0, 0.0), Vector3.ZERO, Vector3(10.0, 0.0, 0.0)
	]), PackedFloat32Array([4.0, 6.0, 8.0])))
	assert(knot_crossing_graph.add_path("knot-crossing", PackedVector3Array([
		Vector3(0.0, 0.0, -10.0), Vector3(0.0, 0.0, 10.0)
	]), widths))
	assert(knot_crossing_graph.get_path_count() == 4)
	assert(knot_crossing_graph.get_junction_count() == 1)
	var knot_node := knot_crossing_graph.get_path_endpoint_nodes("knotted-road").y
	assert(knot_crossing_graph.get_node_paths(knot_node).size() == 4)
	var knot_continuation_id := ""
	for knot_path_id in knot_crossing_graph.get_path_ids():
		if knot_path_id.begins_with("knotted-road#split-"):
			knot_continuation_id = knot_path_id
	assert(not knot_continuation_id.is_empty())
	assert(absf(float(knot_crossing_graph.get_path("knotted-road")["widths"][1]) - 6.0) < 0.001)
	assert(absf(float(knot_crossing_graph.get_path(knot_continuation_id)["widths"][0]) - 6.0) < 0.001)
	assert(knot_crossing_graph.validate().is_empty())

	# Two crossings against the same existing path are split from farthest
	# to nearest without losing the earlier segment or its width profile.
	var multi_cross_graph = RoadGraphScript.new()
	assert(multi_cross_graph.add_path("multi-mainline", PackedVector3Array([
		Vector3(-10.0, 0.0, 0.0), Vector3(10.0, 0.0, 0.0)
	]), PackedFloat32Array([4.0, 8.0])))
	assert(multi_cross_graph.add_path("multi-detour", PackedVector3Array([
		Vector3(-5.0, 0.0, -10.0), Vector3(-5.0, 0.0, 10.0),
		Vector3(5.0, 0.0, 10.0), Vector3(5.0, 0.0, -10.0)
	]), PackedFloat32Array([6.0, 6.0, 6.0, 6.0])))
	assert(multi_cross_graph.get_path_count() == 6)
	assert(multi_cross_graph.get_junction_count() == 2)
	assert(multi_cross_graph.are_paths_connected("multi-mainline", "multi-detour"))
	var four_way_nodes := 0
	for multi_node_id in multi_cross_graph.get_node_ids():
		if multi_cross_graph.get_node_paths(multi_node_id).size() == 4:
			four_way_nodes += 1
	assert(four_way_nodes == 2)
	assert(multi_cross_graph.validate().is_empty())

	# A vertically separated crossing is not a junction (e.g. bridge overpass).
	var overpass_graph = RoadGraphScript.new()
	assert(overpass_graph.add_path("ground-road", PackedVector3Array([
		Vector3(-10.0, 0.0, 0.0), Vector3(10.0, 0.0, 0.0)
	]), widths))
	assert(overpass_graph.add_path("bridge-road", PackedVector3Array([
		Vector3(0.0, 1.0, -10.0), Vector3(0.0, 1.0, 10.0)
	]), widths))
	assert(overpass_graph.get_path_count() == 2)
	assert(overpass_graph.get_junction_count() == 0)
	assert(not overpass_graph.are_paths_connected("ground-road", "bridge-road"))
	assert(overpass_graph.validate().is_empty())

	assert(split_graph.remove_path("tee"))
	assert(split_graph.get_junction_count() == 0)
	assert(split_graph.are_paths_connected("mainline", split_continuation))
	assert(split_graph.validate().is_empty())
	assert(graph.remove_path("north"))
	assert(graph.get_junction_count() == 0)
	assert(graph.get_connected_paths("west") == PackedStringArray(["east"]))
	assert(graph.are_paths_connected("west", "east"))
	assert(graph.validate().is_empty())
	assert(not graph.remove_path("missing"))
	var placement_graph = RoadGraphScript.new()
	var placement = PlacementController.new(placement_graph)
	assert(placement.begin_stroke(Vector3(-5, 0, 0), 6.0))
	assert(not placement.append_point(Vector3(-5, 0, 0), 6.0))
	assert(placement.append_point(Vector3(0, 0, 0), 6.0))
	assert(placement.append_point(Vector3(5, 0, 0), 8.0))
	assert(placement.can_commit())
	assert(not placement.commit_stroke(""))
	assert(placement.is_active())
	assert(placement.commit_stroke("placed-road"))
	assert(not placement.is_active())
	assert(placement_graph.get_path_count() == 1)
	assert(placement_graph.get_path("placed-road")["widths"] == PackedFloat32Array([6.0, 6.0, 8.0]))
	assert(not placement.begin_stroke(Vector3.ZERO, 0.0))
	assert(placement.begin_stroke(Vector3.ZERO, 6.0))
	placement.cancel_stroke()
	assert(not placement.is_active())
	print("[RoadGraphV3Smoke] PASS: endpoint and interior-crossing topology, grade-separated overpasses, mid-segment splitting, junction detection, width validation, persistence and path removal")
	quit(0)
