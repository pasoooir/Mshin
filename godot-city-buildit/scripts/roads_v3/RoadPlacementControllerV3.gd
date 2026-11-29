class_name RoadPlacementControllerV3
extends RefCounted
## Input-independent stroke transaction for Road V3.
## UI code supplies world-space points; this class owns validation and commit.

const Geometry = preload("res://scripts/roads_v3/geometry/RoadGeometryV3.gd")

var graph: RoadGraphV3
var _points := PackedVector3Array()
var _widths := PackedFloat32Array()
var _active := false

func _init(target_graph: RoadGraphV3 = null) -> void:
	graph = target_graph

func begin_stroke(start: Vector3, width: float) -> bool:
	if _active or graph == null or not _is_valid_point(start) or not _is_valid_width(width):
		return false
	_points = PackedVector3Array([start])
	_widths = PackedFloat32Array([width])
	_active = true
	return true

func append_point(point: Vector3, width: float) -> bool:
	if not _active or not _is_valid_point(point) or not _is_valid_width(width):
		return false
	if _points[_points.size() - 1].distance_to(point) < Geometry.EPSILON:
		return false
	_points.append(point)
	_widths.append(width)
	return true

func can_commit() -> bool:
	return _active and graph != null and _points.size() >= 2 and Geometry.is_valid_centerline(_points, _widths)

func commit_stroke(path_id: String) -> bool:
	if not can_commit() or path_id.strip_edges().is_empty():
		return false
	if not graph.add_path(path_id, _points, _widths):
		return false
	cancel_stroke()
	return true

func cancel_stroke() -> void:
	_points.clear()
	_widths.clear()
	_active = false

func is_active() -> bool:
	return _active

func get_preview_points() -> PackedVector3Array:
	return _points.duplicate()

func get_preview_widths() -> PackedFloat32Array:
	return _widths.duplicate()

func _is_valid_point(point: Vector3) -> bool:
	return is_finite(point.x) and is_finite(point.y) and is_finite(point.z)

func _is_valid_width(width: float) -> bool:
	return is_finite(width) and width >= 1.0 and width <= 64.0
