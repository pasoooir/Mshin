extends RefCounted
## Authoritative road-class dimensions. All widths are metres in world space.
## "legacy_local" preserves saved-city/Gateway compatibility during migration.
## New road construction should resolve a named class profile before geometry is generated.

const CLASS_LEGACY_LOCAL := "legacy_local"
const CLASS_LOCAL := "local"
const CLASS_SECONDARY := "secondary"
const CLASS_MAIN := "main"
const CLASS_ARTERIAL := "arterial"
const CLASS_HIGHWAY := "highway"

const LEGACY_TOTAL_WIDTH: float = 7.40
const LEGACY_CARRIAGEWAY_WIDTH: float = 5.84
const LEGACY_CURB_WIDTH: float = 0.08
const LEGACY_SIDEWALK_WIDTH: float = 0.70
const LEGACY_TRAFFIC_LANE_OFFSET: float = 1.46
const LEGACY_OVERTAKE_LANE_OFFSET: float = 1.46
const LEGACY_LANE_DIVIDER_OFFSET: float = 1.46
const LEGACY_SUPPORTS_OVERTAKING: bool = false

const PROFILES: Dictionary = {
	CLASS_LEGACY_LOCAL: {
		"lane_count": 2,
		"lane_width": 2.92,
		"carriageway_width": 5.84,
		"curb_width": 0.08,
		"sidewalk_width": 0.70,
		"total_envelope_width": 7.40,
		"centerline": "single_yellow",
		"same_direction_lines": 0,
		"edge_lines": true,
		"legacy_compatible": true
	},
	CLASS_LOCAL: {
		"lane_count": 2,
		"lane_width": 2.92,
		"carriageway_width": 5.84,
		"curb_width": 0.15,
		"sidewalk_width": 1.22,
		"total_envelope_width": 8.58,
		"centerline": "single_yellow",
		"same_direction_lines": 0,
		"edge_lines": true,
		"legacy_compatible": false
	},
	CLASS_SECONDARY: {
		"lane_count": 3,
		"lane_width": 3.00,
		"carriageway_width": 9.00,
		"curb_width": 0.15,
		"sidewalk_width": 1.50,
		"total_envelope_width": 12.30,
		"centerline": "double_yellow",
		"same_direction_lines": 1,
		"edge_lines": true,
		"legacy_compatible": false
	},
	CLASS_MAIN: {
		"lane_count": 4,
		"lane_width": 3.00,
		"carriageway_width": 12.00,
		"curb_width": 0.15,
		"sidewalk_width": 1.80,
		"total_envelope_width": 15.90,
		"centerline": "double_yellow",
		"same_direction_lines": 2,
		"edge_lines": true,
		"legacy_compatible": false
	},
	CLASS_ARTERIAL: {
		"lane_count": 6,
		"lane_width": 3.10,
		"carriageway_width": 18.60,
		"curb_width": 0.18,
		"sidewalk_width": 2.40,
		"total_envelope_width": 23.76,
		"centerline": "double_yellow",
		"same_direction_lines": 4,
		"edge_lines": true,
		"legacy_compatible": false
	},
	CLASS_HIGHWAY: {
		"lane_count": 14,
		"lane_width": 3.70,
		"carriageway_width": 51.80,
		"curb_width": 0.0,
		"sidewalk_width": 0.0,
		"total_envelope_width": 51.80,
		"centerline": "median_separated",
		"same_direction_lines": 12,
		"edge_lines": true,
		"legacy_compatible": true
	}
}

static func has_class(road_class: String) -> bool:
	return PROFILES.has(road_class)

static func get_profile(road_class: String) -> Dictionary:
	var resolved_class := road_class if PROFILES.has(road_class) else CLASS_LEGACY_LOCAL
	var profile: Dictionary = PROFILES[resolved_class]
	return profile.duplicate(true)

static func get_total_width(road_class: String) -> float:
	return float(get_profile(road_class).get("total_envelope_width", 0.0))

static func get_carriageway_width(road_class: String) -> float:
	return float(get_profile(road_class).get("carriageway_width", 0.0))

static func get_sidewalk_width(road_class: String) -> float:
	return float(get_profile(road_class).get("sidewalk_width", 0.0))

static func get_driver_lane_offset(road_class: String) -> float:
	var profile := get_profile(road_class)
	var lane_count := int(profile.get("lane_count", 0))
	var lane_width := float(profile.get("lane_width", 0.0))
	if lane_count <= 0 or lane_width <= 0.0:
		return 0.0
	# Right-hand traffic uses the lane nearest the right edge of its carriageway.
	return (float(lane_count) * 0.5 - 0.5) * lane_width

static func get_sidewalk_center_offset(road_class: String) -> float:
	var profile := get_profile(road_class)
	return (
		float(profile.get("carriageway_width", 0.0)) * 0.5
		+ float(profile.get("curb_width", 0.0))
		+ float(profile.get("sidewalk_width", 0.0)) * 0.5
	)

static func get_lane_center_offsets(road_class: String) -> PackedFloat32Array:
	var profile := get_profile(road_class)
	var lane_count := int(profile.get("lane_count", 0))
	var lane_width := float(profile.get("lane_width", 0.0))
	var offsets := PackedFloat32Array()
	if lane_count <= 0 or lane_width <= 0.0:
		return offsets
	for lane_index in range(lane_count):
		offsets.append(-float(lane_count) * lane_width * 0.5 + (float(lane_index) + 0.5) * lane_width)
	return offsets

static func validate_profile(road_class: String) -> bool:
	if not PROFILES.has(road_class):
		return false
	var profile: Dictionary = PROFILES[road_class]
	var lane_count := int(profile.get("lane_count", 0))
	var lane_width := float(profile.get("lane_width", 0.0))
	var carriageway := float(profile.get("carriageway_width", 0.0))
	var curb := float(profile.get("curb_width", 0.0))
	var sidewalk := float(profile.get("sidewalk_width", 0.0))
	var total := float(profile.get("total_envelope_width", 0.0))
	if lane_count <= 0 or lane_width <= 0.0 or carriageway <= 0.0 or total <= 0.0:
		return false
	if curb < 0.0 or sidewalk < 0.0:
		return false
	if absf(float(lane_count) * lane_width - carriageway) > 0.01:
		return false
	return absf(carriageway + 2.0 * curb + 2.0 * sidewalk - total) <= 0.01

static func validate_all_profiles() -> bool:
	for road_class in PROFILES.keys():
		if not validate_profile(str(road_class)):
			return false
	return true
