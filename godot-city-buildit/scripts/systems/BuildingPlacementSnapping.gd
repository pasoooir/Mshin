extends RefCounted
## Deterministic, world-space alignment helpers for building placement.
## These helpers only adjust the preview; BuildManager remains authoritative for validity.

const ALIGNMENT_EPSILON: float = 0.000001
const WORLD_POINT_PRECISION: float = 0.001

static func snap_origin_to_rects(origin: Vector2, size: Vector2i, nearby_rects: Array[Rect2], threshold: float = 0.18) -> Dictionary:
	var width := float(size.x) * 2.0
	var depth := float(size.y) * 2.0
	var result := origin
	var guide_x := false
	var guide_z := false
	var best_x := threshold
	var best_z := threshold
	for rect in nearby_rects:
		var z_nearby := rect.end.y >= origin.y - threshold and rect.position.y <= origin.y + depth + threshold
		var x_nearby := rect.end.x >= origin.x - threshold and rect.position.x <= origin.x + width + threshold
		var x_candidates: Array[float] = [
			rect.position.x,
			rect.end.x,
			rect.position.x - width,
			rect.end.x - width,
		]
		var z_candidates: Array[float] = [
			rect.position.y,
			rect.end.y,
			rect.position.y - depth,
			rect.end.y - depth,
		]
		if z_nearby:
			for candidate in x_candidates:
				var delta := absf(candidate - origin.x)
				if delta + ALIGNMENT_EPSILON < best_x:
					best_x = delta
					result.x = candidate
					guide_x = true
		if x_nearby:
			for candidate in z_candidates:
				var delta := absf(candidate - origin.y)
				if delta + ALIGNMENT_EPSILON < best_z:
					best_z = delta
					result.y = candidate
					guide_z = true
	result = Vector2(snappedf(result.x, WORLD_POINT_PRECISION), snappedf(result.y, WORLD_POINT_PRECISION))
	return {"origin": result, "guide_x": guide_x, "guide_z": guide_z, "snapped": guide_x or guide_z}

static func rects_for_buildings(buildings: Dictionary, ignored: Node = null) -> Array[Rect2]:
	var rects: Array[Rect2] = []
	for value in buildings.values():
		var building := value as Node
		if not is_instance_valid(building) or building == ignored:
			continue
		var definition: Dictionary = building.get("definition") if building.get("definition") is Dictionary else {}
		var size: Vector2i = definition.get("size", Vector2i(2, 2))
		var origin: Vector2 = building.get("world_footprint_origin")
		if not origin.is_finite():
			var grid: Vector2i = building.get("grid_pos")
			origin = Vector2(float(grid.x) * 2.0, float(grid.y) * 2.0)
		rects.append(Rect2(origin, Vector2(float(size.x) * 2.0, float(size.y) * 2.0)))
	return rects
