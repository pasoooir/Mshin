extends RefCounted
class_name RoadGeometryUtils

## Geometry-only helpers shared by city roads, ramps, and highway connectors.
## Input points are world-space centerline knots. Widths are full pavement widths.

const EPSILON: float = 0.0001
const DEFAULT_MITER_LIMIT: float = 2.5


static func is_valid_centerline(points: PackedVector3Array, widths: PackedFloat32Array) -> bool:
	if points.size() < 2 or widths.size() != points.size():
		return false
	for index in range(points.size()):
		var point: Vector3 = points[index]
		var width: float = widths[index]
		if not is_finite(point.x) or not is_finite(point.y) or not is_finite(point.z):
			return false
		if not is_finite(width) or width <= EPSILON:
			return false
		if index > 0 and points[index - 1].distance_squared_to(point) <= EPSILON * EPSILON:
			return false
	return true


## Returns one join frame per centerline knot. A frame contains left_in,
## left_out, right_in and right_out. At a normal/miter join, in == out.
## At an over-limit or reversing corner, separate incoming/outgoing offsets
## are retained so the mesh generator can close the join with a bevel patch.
static func build_join_frames(
	points: PackedVector3Array,
	widths: PackedFloat32Array,
	miter_limit: float = DEFAULT_MITER_LIMIT
) -> Array[Dictionary]:
	var frames: Array[Dictionary] = []
	if not is_valid_centerline(points, widths) or miter_limit < 1.0:
		return frames

	for index in range(points.size()):
		var point: Vector3 = points[index]
		var half_width: float = widths[index] * 0.5
		var incoming: Vector3
		var outgoing: Vector3

		if index == 0:
			outgoing = _horizontal_direction(points[1] - point)
			incoming = outgoing
		elif index == points.size() - 1:
			incoming = _horizontal_direction(point - points[index - 1])
			outgoing = incoming
		else:
			incoming = _horizontal_direction(point - points[index - 1])
			outgoing = _horizontal_direction(points[index + 1] - point)

		if incoming.length_squared() <= EPSILON or outgoing.length_squared() <= EPSILON:
			frames.clear()
			return frames

		var normal_in: Vector3 = Vector3(-incoming.z, 0.0, incoming.x)
		var normal_out: Vector3 = Vector3(-outgoing.z, 0.0, outgoing.x)
		var miter: Vector3 = normal_in + normal_out
		var use_bevel: bool = miter.length_squared() <= EPSILON
		var left_in: Vector3
		var left_out: Vector3
		var right_in: Vector3
		var right_out: Vector3

		if not use_bevel:
			miter = miter.normalized()
			var denominator: float = miter.dot(normal_out)
			var miter_ratio: float = 1.0 / maxf(absf(denominator), EPSILON)
			use_bevel = denominator <= EPSILON or miter_ratio > miter_limit
			if not use_bevel:
				var offset: Vector3 = miter * (half_width / denominator)
				left_in = point + offset
				left_out = left_in
				right_in = point - offset
				right_out = right_in

		if use_bevel:
			left_in = point + normal_in * half_width
			left_out = point + normal_out * half_width
			right_in = point - normal_in * half_width
			right_out = point - normal_out * half_width

		frames.append({
			"center": point,
			"left_in": left_in,
			"left_out": left_out,
			"right_in": right_in,
			"right_out": right_out,
			"bevel": use_bevel
		})
	return frames


static func _horizontal_direction(vector: Vector3) -> Vector3:
	var horizontal := Vector3(vector.x, 0.0, vector.z)
	if horizontal.length_squared() <= EPSILON:
		return Vector3.ZERO
	return horizontal.normalized()
