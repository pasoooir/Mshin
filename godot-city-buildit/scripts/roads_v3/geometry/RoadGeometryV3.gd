class_name RoadGeometryV3
extends RefCounted
## Pure geometry helpers for the independent Road V3 renderer.

const EPSILON := 0.0001
const DEFAULT_MITER_LIMIT := 2.5

static func is_valid_centerline(points: PackedVector3Array, widths: PackedFloat32Array) -> bool:
	if points.size() < 2 or widths.size() != points.size():
		return false
	for index in range(points.size()):
		var point := points[index]
		if not is_finite(point.x) or not is_finite(point.y) or not is_finite(point.z):
			return false
		if not is_finite(widths[index]) or widths[index] < 0.01 or widths[index] > 64.0:
			return false
		if index > 0 and points[index - 1].distance_squared_to(point) <= EPSILON * EPSILON:
			return false
	return true

static func build_join_frames(points: PackedVector3Array, widths: PackedFloat32Array, miter_limit: float = DEFAULT_MITER_LIMIT) -> Array[Dictionary]:
	var frames: Array[Dictionary] = []
	if not is_valid_centerline(points, widths) or miter_limit < 1.0:
		return frames
	for index in range(points.size()):
		var point := points[index]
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
			return []
		var normal_in := Vector3(-incoming.z, 0.0, incoming.x)
		var normal_out := Vector3(-outgoing.z, 0.0, outgoing.x)
		var half_width := widths[index] * 0.5
		var miter := normal_in + normal_out
		var bevel := miter.length_squared() <= EPSILON
		var left_in: Vector3
		var left_out: Vector3
		var right_in: Vector3
		var right_out: Vector3
		if not bevel:
			miter = miter.normalized()
			var denominator := miter.dot(normal_out)
			var ratio := 1.0 / maxf(absf(denominator), EPSILON)
			bevel = denominator <= EPSILON or ratio > miter_limit
			if not bevel:
				var offset := miter * (half_width / denominator)
				left_in = point + offset
				left_out = left_in
				right_in = point - offset
				right_out = right_in
		if bevel:
			left_in = point + normal_in * half_width
			left_out = point + normal_out * half_width
			right_in = point - normal_in * half_width
			right_out = point - normal_out * half_width
		frames.append({"center": point, "left_in": left_in, "left_out": left_out, "right_in": right_in, "right_out": right_out, "bevel": bevel})
	return frames

static func _horizontal_direction(value: Vector3) -> Vector3:
	var horizontal := Vector3(value.x, 0.0, value.z)
	return horizontal.normalized() if horizontal.length_squared() > EPSILON else Vector3.ZERO
