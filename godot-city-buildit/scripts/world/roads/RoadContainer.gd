extends Node3D
class_name RoadContainer

## One logical road segment rendered as one ArrayMesh instance.
@export var road_points: Array[RoadPoint] = []
@export var uv_repeat_metres: float = 8.0
var road_material: Material


static func create_segment(
	node_name: String,
	points: PackedVector3Array,
	widths: PackedFloat32Array,
	material: Material,
	repeat_metres: float = 8.0
) -> RoadContainer:
	if points.size() < 2 or points.size() != widths.size():
		return null
	var container := RoadContainer.new()
	container.name = node_name
	container.road_material = material
	container.uv_repeat_metres = repeat_metres
	for index in range(points.size()):
		var road_point := RoadPoint.new()
		road_point.position = points[index]
		road_point.width = widths[index]
		container.road_points.append(road_point)
	if not container.build_now():
		container.free()
		return null
	return container


func build_now() -> bool:
	var points := PackedVector3Array()
	var widths := PackedFloat32Array()
	for road_point in road_points:
		if road_point == null:
			continue
		points.append(road_point.position)
		widths.append(road_point.width)
	if not RoadGeometry.validate_path(points, widths):
		push_error("[RoadContainer] Cannot build invalid road segment: " + name)
		return false
	var instance := RoadGeometry.create_road_instance(name + "Surface", points, widths, road_material, uv_repeat_metres)
	if instance == null:
		return false
	add_child(instance)
	return true
