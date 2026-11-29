class_name RoadPathDataV3
extends RefCounted
## Serializable, validated path record for the independent Road V3 schema.

var id: String = ""
var start_node: int = -1
var end_node: int = -1
var points := PackedVector3Array()
var widths := PackedFloat32Array()

func is_valid() -> bool:
	if id.strip_edges().is_empty() or start_node < 1 or end_node < 1 or start_node == end_node:
		return false
	if points.size() < 2 or widths.size() != points.size():
		return false
	for index in range(points.size()):
		var point := points[index]
		if not is_finite(point.x) or not is_finite(point.y) or not is_finite(point.z):
			return false
		if not is_finite(widths[index]) or widths[index] < 1.0 or widths[index] > 64.0:
			return false
		if index > 0 and points[index - 1].distance_to(point) < 0.05:
			return false
	return true

func to_dict() -> Dictionary:
	var serialized_points: Array[Dictionary] = []
	for index in range(points.size()):
		var point := points[index]
		serialized_points.append({"x": point.x, "y": point.y, "z": point.z, "width": float(widths[index])})
	return {"id": id, "start_node": start_node, "end_node": end_node, "points": serialized_points}

static func from_dict(data: Dictionary) -> RoadPathDataV3:
	var result := RoadPathDataV3.new()
	result.id = str(data.get("id", ""))
	result.start_node = int(data.get("start_node", -1))
	result.end_node = int(data.get("end_node", -1))
	var serialized_points: Variant = data.get("points", [])
	if not serialized_points is Array:
		return result
	for item in serialized_points:
		if not item is Dictionary:
			return result
		result.points.append(Vector3(float(item.get("x", NAN)), float(item.get("y", NAN)), float(item.get("z", NAN))))
		result.widths.append(float(item.get("width", NAN)))
	return result
