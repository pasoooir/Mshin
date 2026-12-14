extends RefCounted

# Motorway headway is measured between vehicle centres. The clear gap
# subtracts the lead vehicle length before applying the safety envelope.
const VEHICLE_LENGTH: float = 4.8
const HARD_FOLLOWING_GAP: float = 40.0
const COMFORT_FOLLOWING_GAP: float = 72.0

static func calculate_safe_highway_speed(cruise_speed: float, forward_gap: float) -> float:
	var clear_gap := forward_gap - VEHICLE_LENGTH
	if clear_gap <= HARD_FOLLOWING_GAP:
		return 0.0
	if clear_gap >= COMFORT_FOLLOWING_GAP:
		return maxf(0.0, cruise_speed)
	var headway_ratio := (clear_gap - HARD_FOLLOWING_GAP) / (COMFORT_FOLLOWING_GAP - HARD_FOLLOWING_GAP)
	return maxf(0.0, cruise_speed) * clampf(headway_ratio, 0.0, 1.0)
