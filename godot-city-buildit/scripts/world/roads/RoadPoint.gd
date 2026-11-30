extends Resource
class_name RoadPoint

## A world-space control point for a road strip.
@export var position: Vector3 = Vector3.ZERO
@export_range(0.1, 64.0, 0.01) var width: float = 1.32
