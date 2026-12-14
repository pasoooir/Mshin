extends RefCounted

# Motorway headway is measured between vehicle centres. The clear gap
# subtracts the lead vehicle length before applying the safety envelope.
const VEHICLE_LENGTH: float = 4.8
const HARD_FOLLOWING_GAP: float = 40.0
const COMFORT_FOLLOWING_GAP: float = 72.0

# Motorway vehicles occupy a 1.8 m visual footprint. Keep a substantial
# 0.4 m no-drive buffer beyond the median edge so cars never visually ride
# the double white median marking, including during lane changes.
const HIGHWAY_CARRIAGEWAY_WIDTH: float = 14.8
const HIGHWAY_MEDIAN_WIDTH: float = 0.8
const HIGHWAY_VEHICLE_WIDTH: float = 1.8
const HIGHWAY_EDGE_CLEARANCE: float = 0.4

static func is_vehicle_center_inside_carriageway(
	world_x: float,
	direction: int,
	highway_center_x: float,
	carriageway_offset: float,
	carriageway_width: float = HIGHWAY_CARRIAGEWAY_WIDTH,
	median_width: float = HIGHWAY_MEDIAN_WIDTH,
	vehicle_width: float = HIGHWAY_VEHICLE_WIDTH,
	safety_clearance: float = HIGHWAY_EDGE_CLEARANCE
) -> bool:
	if direction == 0 or carriageway_width <= 0.0 or median_width < 0.0 or vehicle_width <= 0.0:
		return false
	var carriageway_center := highway_center_x + float(direction) * carriageway_offset
	var lateral_distance := absf(world_x - carriageway_center)
	var minimum_inner_center := median_width * 0.5 + vehicle_width * 0.5 + safety_clearance
	var maximum_outer_center := carriageway_width * 0.5 - vehicle_width * 0.5 - safety_clearance
	return lateral_distance >= minimum_inner_center and lateral_distance <= maximum_outer_center

static func calculate_safe_highway_speed(cruise_speed: float, forward_gap: float) -> float:
	var clear_gap := forward_gap - VEHICLE_LENGTH
	if clear_gap <= HARD_FOLLOWING_GAP:
		return 0.0
	if clear_gap >= COMFORT_FOLLOWING_GAP:
		return maxf(0.0, cruise_speed)
	var headway_ratio := (clear_gap - HARD_FOLLOWING_GAP) / (COMFORT_FOLLOWING_GAP - HARD_FOLLOWING_GAP)
	return maxf(0.0, cruise_speed) * clampf(headway_ratio, 0.0, 1.0)

# Overtaking is permitted only on the driver's left-hand adjacent lane.
# A clear forward and rear gap is required before changing lanes.
const OVERTAKE_TRIGGER_GAP: float = 90.0
const MIN_PASSING_FRONT_GAP: float = 75.0
const MIN_PASSING_REAR_GAP: float = 55.0
const RETURN_FRONT_GAP: float = 85.0

static func choose_overtaking_lane(current_lane: int, direction: int, current_forward_gap: float, passing_front_gap: float, passing_rear_gap: float, lane_count: int = 4) -> int:
	if direction == 0 or current_forward_gap >= OVERTAKE_TRIGGER_GAP:
		return -1
	var passing_lane := current_lane + 1 if direction > 0 else current_lane - 1
	if passing_lane < 0 or passing_lane >= lane_count:
		return -1
	if passing_front_gap < maxf(MIN_PASSING_FRONT_GAP, current_forward_gap + 18.0):
		return -1
	if passing_rear_gap < MIN_PASSING_REAR_GAP:
		return -1
	return passing_lane

static func can_return_to_preferred_lane(front_gap: float, rear_gap: float) -> bool:
	return front_gap >= RETURN_FRONT_GAP and rear_gap >= MIN_PASSING_REAR_GAP
