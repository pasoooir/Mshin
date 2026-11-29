class_name RoadJunctionDataV3
extends RefCounted
## Serializable endpoint junction record for Road V3.

var id: int = -1
var position := Vector3.ZERO
var connected_path_ids := PackedStringArray()

func is_valid() -> bool:
	if id < 1 or not is_finite(position.x) or not is_finite(position.y) or not is_finite(position.z):
		return false
	if connected_path_ids.size() < 1:
		return false
	var unique := {}
	for path_id in connected_path_ids:
		if path_id.strip_edges().is_empty() or unique.has(path_id):
			return false
		unique[path_id] = true
	return true

func to_dict() -> Dictionary:
	var paths := Array(connected_path_ids)
	paths.sort()
	return {"id": id, "position": {"x": position.x, "y": position.y, "z": position.z}, "paths": paths}

static func from_dict(data: Dictionary) -> RoadJunctionDataV3:
	var result := RoadJunctionDataV3.new()
	result.id = int(data.get("id", -1))
	var raw_position: Variant = data.get("position", {})
	if raw_position is Dictionary:
		result.position = Vector3(float(raw_position.get("x", NAN)), float(raw_position.get("y", NAN)), float(raw_position.get("z", NAN)))
	var raw_paths: Variant = data.get("paths", [])
	if raw_paths is Array:
		for path_id in raw_paths:
			result.connected_path_ids.append(str(path_id))
	return result
