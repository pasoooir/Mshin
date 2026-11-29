class_name RoadSystemV3
extends "res://scripts/roads_v3/RoadNetworkRuntimeV3.gd"
## City road domain layer over the independent V3 graph/runtime.
## Highway carriageways and connector are graph-owned but rendered by
## WorldPresentation; ramps and city roads are rendered by the V3 runtime.

const GATEWAY_PATH_ID := "__highway_gateway_connector__"
const HIGHWAY_EASTBOUND_PATH_ID := "__highway_eastbound__"
const HIGHWAY_WESTBOUND_PATH_ID := "__highway_westbound__"
const HIGHWAY_CONNECTOR_STUB_PATH_ID := "__highway_connector_stub__"
const HIGHWAY_RAMP_PREFIX := "__highway_ramp__"
const RAMP_START_STUB_PREFIX := "__ramp_stub_start__"
const RAMP_END_STUB_PREFIX := "__ramp_stub_end__"
const HIGHWAY_EASTBOUND_X := -49.0
const HIGHWAY_WESTBOUND_X := -61.0
const HIGHWAY_HALF_LENGTH := 350.0
const HIGHWAY_CARRIAGEWAY_WIDTH := 11.2
const GATEWAY_CONNECTOR_START_X := -43.38
const GATEWAY_CONNECTOR_END_X := -16.5
const GATEWAY_ANCHOR := Vector3(-45.0, 0.175, -1.0)
const GATEWAY_SURFACE_Y := 0.175
const HIGHWAY_SURFACE_Y := 0.164

func _ready() -> void:
	if not initialize_gateway():
		push_error("[RoadSystemV3] Failed to initialize the permanent highway topology.")

func initialize_gateway() -> bool:
	var candidate := RoadGraphV3.from_dict(graph.to_dict())
	if candidate == null:
		return false
	if not _ensure_topology_path(
		candidate,
		HIGHWAY_EASTBOUND_PATH_ID,
		PackedVector3Array([
			Vector3(HIGHWAY_EASTBOUND_X, HIGHWAY_SURFACE_Y, -HIGHWAY_HALF_LENGTH),
			Vector3(HIGHWAY_EASTBOUND_X, HIGHWAY_SURFACE_Y, HIGHWAY_HALF_LENGTH)
		]),
		PackedFloat32Array([HIGHWAY_CARRIAGEWAY_WIDTH, HIGHWAY_CARRIAGEWAY_WIDTH])
	):
		return false
	if not _ensure_topology_path(
		candidate,
		HIGHWAY_WESTBOUND_PATH_ID,
		PackedVector3Array([
			Vector3(HIGHWAY_WESTBOUND_X, HIGHWAY_SURFACE_Y, -HIGHWAY_HALF_LENGTH),
			Vector3(HIGHWAY_WESTBOUND_X, HIGHWAY_SURFACE_Y, HIGHWAY_HALF_LENGTH)
		]),
		PackedFloat32Array([HIGHWAY_CARRIAGEWAY_WIDTH, HIGHWAY_CARRIAGEWAY_WIDTH])
	):
		return false
	if not _ensure_topology_path(candidate, GATEWAY_PATH_ID, _get_gateway_points(), _get_gateway_widths()):
		return false
	if not _ensure_topology_path(
		candidate,
		HIGHWAY_CONNECTOR_STUB_PATH_ID,
		PackedVector3Array([
			Vector3(HIGHWAY_EASTBOUND_X, HIGHWAY_SURFACE_Y, 0.0),
			Vector3(GATEWAY_CONNECTOR_START_X, GATEWAY_SURFACE_Y, 0.0)
		]),
		PackedFloat32Array([HIGHWAY_CARRIAGEWAY_WIDTH, 8.0])
	):
		return false
	return _commit_candidate(candidate)

func _ensure_topology_path(candidate: RoadGraphV3, path_id: String, points: PackedVector3Array, widths: PackedFloat32Array) -> bool:
	if not candidate.get_path(path_id).is_empty():
		return true
	return candidate.add_path(path_id, points, widths)

func _get_gateway_points() -> PackedVector3Array:
	return PackedVector3Array([
		GATEWAY_ANCHOR,
		Vector3(GATEWAY_CONNECTOR_START_X, GATEWAY_SURFACE_Y, 0.0),
		Vector3(GATEWAY_CONNECTOR_END_X, GATEWAY_SURFACE_Y, 0.0)
	])

func _get_gateway_widths() -> PackedFloat32Array:
	return PackedFloat32Array([1.16, 8.0, 8.0])

func should_render_path(path_id: String) -> bool:
	return path_id.begins_with(HIGHWAY_RAMP_PREFIX) or not _is_protected_path_id(path_id)

func should_render_junction(source_graph: RoadGraphV3, node_id: int) -> bool:
	for path_id in source_graph.get_node_paths(node_id):
		if should_render_path(path_id):
			return true
	return false

func validate_build_path(path_id: String, points: PackedVector3Array, widths: PackedFloat32Array) -> Dictionary:
	if path_id.strip_edges().is_empty() or _is_protected_path_id(path_id):
		return {"valid": false, "error": "Invalid or reserved road path identifier."}
	if graph.get_path(path_id).size() > 0:
		return {"valid": false, "error": "A road path with this identifier already exists."}
	var candidate := RoadGraphV3.from_dict(graph.to_dict())
	if candidate == null:
		return {"valid": false, "error": "The current Road V3 graph could not be cloned."}
	if not candidate.add_path(path_id, points, widths):
		return {"valid": false, "error": "The road geometry is invalid or could not join the network."}
	if not candidate.are_paths_connected(path_id, GATEWAY_PATH_ID):
		return {"valid": false, "error": "The road must connect to the permanent highway gateway."}
	return {"valid": true, "error": "", "path_id": path_id}

func place_build_path(path_id: String, points: PackedVector3Array, widths: PackedFloat32Array) -> bool:
	var validation := validate_build_path(path_id, points, widths)
	if not bool(validation.get("valid", false)):
		return false
	return add_path(path_id, points, widths)

func register_highway_ramp(ramp_name: String, points: PackedVector3Array, widths: PackedFloat32Array) -> bool:
	if ramp_name.strip_edges().is_empty() or points.size() < 2 or points.size() != widths.size():
		return false
	var suffix := ramp_name.to_lower().replace(" ", "_")
	var ramp_path_id := HIGHWAY_RAMP_PREFIX + suffix
	if graph.get_path(GATEWAY_PATH_ID).is_empty() or not graph.get_path(ramp_path_id).is_empty():
		return false
	var candidate := RoadGraphV3.from_dict(graph.to_dict())
	if candidate == null:
		return false
	var start_stub_id := RAMP_START_STUB_PREFIX + suffix
	var end_stub_id := RAMP_END_STUB_PREFIX + suffix
	var start_stub := PackedVector3Array([
		Vector3(HIGHWAY_EASTBOUND_X, points[0].y, points[0].z),
		points[0]
	])
	var start_stub_widths := PackedFloat32Array([HIGHWAY_CARRIAGEWAY_WIDTH, widths[0]])
	var end_stub := PackedVector3Array([
		points[points.size() - 1],
		Vector3(GATEWAY_CONNECTOR_END_X, GATEWAY_SURFACE_Y, 0.0)
	])
	var end_stub_widths := PackedFloat32Array([widths[widths.size() - 1], 8.0])
	if not candidate.add_path(start_stub_id, start_stub, start_stub_widths):
		return false
	if not candidate.add_path(ramp_path_id, points, widths):
		return false
	if not candidate.add_path(end_stub_id, end_stub, end_stub_widths):
		return false
	if not candidate.are_paths_connected(ramp_path_id, GATEWAY_PATH_ID):
		return false
	return _commit_candidate(candidate)

func remove_build_path(path_id: String) -> bool:
	if _is_protected_path_id(path_id):
		return false
	return remove_path(path_id)

func clear_city_paths() -> bool:
	var candidate := RoadGraphV3.from_dict(graph.to_dict())
	if candidate == null or candidate.get_path(GATEWAY_PATH_ID).is_empty():
		return false
	for path_id in candidate.get_path_ids():
		if not _is_protected_path_id(path_id) and not candidate.remove_path(path_id):
			return false
	return _commit_candidate(candidate)

func _is_protected_path_id(path_id: String) -> bool:
	return (
		path_id == GATEWAY_PATH_ID
		or path_id.begins_with(GATEWAY_PATH_ID + "#split-")
		or path_id == HIGHWAY_EASTBOUND_PATH_ID
		or path_id.begins_with(HIGHWAY_EASTBOUND_PATH_ID + "#split-")
		or path_id == HIGHWAY_WESTBOUND_PATH_ID
		or path_id.begins_with(HIGHWAY_WESTBOUND_PATH_ID + "#split-")
		or path_id == HIGHWAY_CONNECTOR_STUB_PATH_ID
		or path_id.begins_with(HIGHWAY_CONNECTOR_STUB_PATH_ID + "#split-")
		or path_id.begins_with(RAMP_START_STUB_PREFIX)
		or path_id.begins_with(RAMP_END_STUB_PREFIX)
		or path_id.begins_with(HIGHWAY_RAMP_PREFIX)
	)

func is_path_gateway_connected(path_id: String) -> bool:
	return graph.are_paths_connected(path_id, GATEWAY_PATH_ID)

func has_gateway_road_access(world_position: Vector3, extra_clearance: float = 0.0) -> bool:
	if not is_finite(extra_clearance) or extra_clearance < 0.0:
		return false
	var sample := get_nearest_road_sample(world_position)
	if sample.is_empty():
		return false
	if float(sample["distance"]) > float(sample["width"]) * 0.5 + extra_clearance:
		return false
	return is_path_gateway_connected(str(sample["path_id"]))
