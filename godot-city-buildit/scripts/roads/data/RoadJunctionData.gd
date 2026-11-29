extends Resource
class_name RoadJunctionData

@export var stable_id: String = ""
@export var center: Vector3 = Vector3.ZERO
@export var junction_kind: String = "four_way"
@export var connected_path_ids: Array[String] = []


func is_valid() -> bool:
	if stable_id.strip_edges().is_empty() or junction_kind.strip_edges().is_empty():
		return false
	if connected_path_ids.size() < 2:
		return false
	var unique_ids: Dictionary = {}
	for path_id in connected_path_ids:
		if path_id.strip_edges().is_empty() or unique_ids.has(path_id):
			return false
		unique_ids[path_id] = true
	return is_finite(center.x) and is_finite(center.y) and is_finite(center.z)
