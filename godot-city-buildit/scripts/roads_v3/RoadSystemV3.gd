class_name RoadSystemV3
extends "res://scripts/roads_v3/RoadNetworkRuntimeV3.gd"
## City road domain layer over the independent V3 graph/runtime.
## The permanent gateway path is topology-only: WorldPresentation owns its
## highway/connector pavement mesh, while V3 owns all connectivity from it.

const GATEWAY_PATH_ID := "__highway_gateway_connector__"
const GATEWAY_CONNECTOR_START_X := -43.38
const GATEWAY_CONNECTOR_END_X := -16.5
const GATEWAY_ANCHOR := Vector3(-45.0, 0.175, -1.0)
const GATEWAY_SURFACE_Y := 0.175

func _ready() -> void:
	if not initialize_gateway():
		push_error("[RoadSystemV3] Failed to initialize the permanent highway gateway path.")

func initialize_gateway() -> bool:
	if graph.get_path(GATEWAY_PATH_ID).size() > 0:
		return true
	return add_path(GATEWAY_PATH_ID, _get_gateway_points(), _get_gateway_widths())

func _get_gateway_points() -> PackedVector3Array:
	return PackedVector3Array([
		GATEWAY_ANCHOR,
		Vector3(GATEWAY_CONNECTOR_START_X, GATEWAY_SURFACE_Y, 0.0),
		Vector3(GATEWAY_CONNECTOR_END_X, GATEWAY_SURFACE_Y, 0.0)
	])

func _get_gateway_widths() -> PackedFloat32Array:
	return PackedFloat32Array([6.0, 8.0, 8.0])

func should_render_path(path_id: String) -> bool:
	return not _is_gateway_path_id(path_id)

func validate_build_path(path_id: String, points: PackedVector3Array, widths: PackedFloat32Array) -> Dictionary:
	if path_id.strip_edges().is_empty() or _is_gateway_path_id(path_id):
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

func remove_build_path(path_id: String) -> bool:
	if _is_gateway_path_id(path_id):
		return false
	return remove_path(path_id)

func clear_city_paths() -> bool:
	var candidate := RoadGraphV3.from_dict(graph.to_dict())
	if candidate == null or candidate.get_path(GATEWAY_PATH_ID).is_empty():
		return false
	for path_id in candidate.get_path_ids():
		if not _is_gateway_path_id(path_id) and not candidate.remove_path(path_id):
			return false
	return _commit_candidate(candidate)

func _is_gateway_path_id(path_id: String) -> bool:
	return path_id == GATEWAY_PATH_ID or path_id.begins_with(GATEWAY_PATH_ID + "#split-")

func is_path_gateway_connected(path_id: String) -> bool:
	return graph.are_paths_connected(path_id, GATEWAY_PATH_ID)

func has_gateway_road_access(world_position: Vector3, extra_clearance: float = 0.0) -> bool:
	var sample := get_nearest_road_sample(world_position)
	if sample.is_empty():
		return false
	if float(sample["distance"]) > float(sample["width"]) * 0.5 + maxf(0.0, extra_clearance):
		return false
	return is_path_gateway_connected(str(sample["path_id"]))
