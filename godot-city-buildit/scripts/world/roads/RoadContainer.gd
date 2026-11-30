extends Node3D
class_name RoadContainer

## One logical road segment rendered as one ArrayMesh instance.
@export var road_points: Array[RoadPoint] = []
@export var uv_repeat_metres: float = 8.0
var road_material: Material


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
