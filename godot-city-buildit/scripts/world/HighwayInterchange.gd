extends RefCounted
class_name HighwayInterchange

## Geometry contract for a compact, grade-separated diamond interchange.
## Coordinates are world metres. The freeway runs along Z; the crossroad runs
## along X. The crossroad bridge passes above both freeway carriageways.
##
## This module deliberately separates alignment definition from scene creation:
## traffic routing and rendering must consume the same named ramp centre-lines.

const FREEWAY_CENTER_X := -55.0
const NORTHBOUND_CENTER_X := -61.0
const SOUTHBOUND_CENTER_X := -49.0
const FREEWAY_SURFACE_Y := 0.16
const CROSSROAD_DECK_Y := 6.50
const CROSSROAD_Z := 0.0
const BRIDGE_HALF_SPAN_X := 47.0
const BRIDGE_DECK_WIDTH := 10.5
const RAMP_WIDTH := 6.0
const RAMP_SAMPLE_COUNT := 48
const MAX_DESIGN_GRADE := 0.05
const MAX_SHORT_GRADE := 0.08
const MIN_RAMP_RADIUS := 45.0

## The initial interchange is a diamond: one ramp in each quadrant.
## The bridge crossroad links the east-side playable city to the west-side
## ramp terminal, avoiding a left-side merge into either freeway direction.
static func get_bridge_centerline() -> PackedVector3Array:
	return PackedVector3Array([
		Vector3(FREEWAY_CENTER_X - BRIDGE_HALF_SPAN_X, CROSSROAD_DECK_Y, CROSSROAD_Z),
		Vector3(FREEWAY_CENTER_X + BRIDGE_HALF_SPAN_X, CROSSROAD_DECK_Y, CROSSROAD_Z)
	])


static func get_ramp_definitions() -> Array[Dictionary]:
	# Right-hand traffic. Each ramp remains in its own quadrant and reaches the
	# crossroad at a separated terminal. The bridge deck is the only crossing
	# over the freeway; ramp paths never cross a through carriageway at grade.
	return [
		{
			"id": "northbound_exit_east",
			"kind": "exit",
			"freeway_direction": "northbound",
			"start": Vector3(NORTHBOUND_CENTER_X + 4.7, FREEWAY_SURFACE_Y, 76.0),
			"control_a": Vector3(NORTHBOUND_CENTER_X + 18.0, 0.30, 76.0),
			"control_b": Vector3(FREEWAY_CENTER_X + 38.0, 5.85, 24.0),
			"finish": Vector3(FREEWAY_CENTER_X + 39.0, CROSSROAD_DECK_Y, CROSSROAD_Z)
		},
		{
			"id": "northbound_entry_west",
			"kind": "entry",
			"freeway_direction": "northbound",
			"start": Vector3(NORTHBOUND_CENTER_X - 4.7, FREEWAY_SURFACE_Y, -76.0),
			"control_a": Vector3(NORTHBOUND_CENTER_X - 18.0, 0.30, -76.0),
			"control_b": Vector3(FREEWAY_CENTER_X - 38.0, 5.85, -24.0),
			"finish": Vector3(FREEWAY_CENTER_X - 39.0, CROSSROAD_DECK_Y, CROSSROAD_Z)
		},
		{
			"id": "southbound_exit_west",
			"kind": "exit",
			"freeway_direction": "southbound",
			"start": Vector3(SOUTHBOUND_CENTER_X - 4.7, FREEWAY_SURFACE_Y, -76.0),
			"control_a": Vector3(SOUTHBOUND_CENTER_X - 18.0, 0.30, -76.0),
			"control_b": Vector3(FREEWAY_CENTER_X - 38.0, 5.85, 24.0),
			"finish": Vector3(FREEWAY_CENTER_X - 39.0, CROSSROAD_DECK_Y, CROSSROAD_Z)
		},
		{
			"id": "southbound_entry_east",
			"kind": "entry",
			"freeway_direction": "southbound",
			"start": Vector3(SOUTHBOUND_CENTER_X + 4.7, FREEWAY_SURFACE_Y, 76.0),
			"control_a": Vector3(SOUTHBOUND_CENTER_X + 18.0, 0.30, 76.0),
			"control_b": Vector3(FREEWAY_CENTER_X + 38.0, 5.85, -24.0),
			"finish": Vector3(FREEWAY_CENTER_X + 39.0, CROSSROAD_DECK_Y, CROSSROAD_Z)
		}
	]


static func sample_ramp(definition: Dictionary, sample_count: int = RAMP_SAMPLE_COUNT) -> PackedVector3Array:
	return HighwaySweptSurface.sample_cubic_bezier(
		definition["start"],
		definition["control_a"],
		definition["control_b"],
		definition["finish"],
		sample_count
	)


static func validate_ramp(definition: Dictionary) -> Dictionary:
	var path := sample_ramp(definition)
	var geometry := HighwaySweptSurface.validate_path(path, RAMP_WIDTH)
	if not bool(geometry.get("valid", false)):
		return geometry
	var max_grade := 0.0
	var min_horizontal_segment := INF
	for index in range(1, path.size()):
		var delta: Vector3 = path[index] - path[index - 1]
		var horizontal := Vector2(delta.x, delta.z).length()
		if horizontal < 0.001:
			return {"valid": false, "error": "Ramp contains a vertical-only segment."}
		max_grade = maxf(max_grade, absf(delta.y) / horizontal)
		min_horizontal_segment = minf(min_horizontal_segment, horizontal)
	if max_grade > MAX_SHORT_GRADE:
		return {"valid": false, "error": "Ramp grade exceeds the absolute short-section limit.", "max_grade": max_grade}
	return {
		"valid": true,
		"id": str(definition.get("id", "")),
		"kind": str(definition.get("kind", "")),
		"length": float(geometry["length"]),
		"max_sample_grade": max_grade,
		"width": RAMP_WIDTH,
		"sample_count": path.size()
	}


static func validate_layout() -> Dictionary:
	var definitions := get_ramp_definitions()
	var ids: Dictionary = {}
	var reports: Array[Dictionary] = []
	for definition in definitions:
		var ramp_id := str(definition.get("id", ""))
		if ids.has(ramp_id):
			return {"valid": false, "error": "Ramp IDs must be unique: " + ramp_id}
		ids[ramp_id] = true
		var report := validate_ramp(definition)
		reports.append(report)
		if not bool(report.get("valid", false)):
			return {"valid": false, "error": str(report.get("error", "Invalid ramp.")), "ramp_id": ramp_id, "ramps": reports}
	if definitions.size() != 4:
		return {"valid": false, "error": "A full diamond interchange requires four directed ramp connections.", "ramps": reports}
	return {"valid": true, "ramp_count": definitions.size(), "ramps": reports}
