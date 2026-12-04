extends Node

signal happiness_recalculated(city_average: float, home_scores: Dictionary)
signal household_population_changed(building_id: String, population: int)
signal immigrants_arrived(amount: int, city_population: int)
signal immigration_advice(message: String)

const BASE_HAPPINESS := CityRules.BASE_HAPPINESS
const LOW_HAPPINESS_ABANDONMENT_THRESHOLD := CityRules.MSHIN_LOW_HAPPINESS_ABANDONMENT_THRESHOLD
const ABANDONMENT_GRACE_SECONDS := CityRules.MSHIN_ABANDONMENT_GRACE_SECONDS
const RECALC_INTERVAL := CityRules.MSHIN_HAPPINESS_RECALC_INTERVAL
const IMMIGRATION_INTERVAL := CityRules.MSHIN_IMMIGRATION_INTERVAL
const IMMIGRATION_MIN_HAPPINESS := CityRules.MSHIN_IMMIGRATION_MIN_HAPPINESS
const PARK_RADIUS := CityRules.MSHIN_PARK_RADIUS
const INDUSTRIAL_POLLUTION_RADIUS := CityRules.MSHIN_INDUSTRIAL_POLLUTION_RADIUS
const FIRE_SERVICE_GROUP := "fire"
const POLICE_SERVICE_GROUP := "police"
const HEALTH_SERVICE_GROUP := "health"

var home_scores: Dictionary = {}
var low_happiness_time: Dictionary = {}
var _elapsed := 0.0
var _high_happiness_elapsed := 0.0
var _immigration_elapsed := 0.0
var _immigration_fractional_carry := 0.0
var _immigration_advice_elapsed := 0.0

func _process(delta: float) -> void:
	_elapsed += delta
	_immigration_elapsed += delta
	_immigration_advice_elapsed += delta
	if _elapsed >= RECALC_INTERVAL:
		_elapsed = 0.0
		recalculate_city()
	if _immigration_elapsed >= IMMIGRATION_INTERVAL:
		_immigration_elapsed = 0.0
		_process_immigration()

func reset_transient_city_state() -> void:
	# Happiness/XP streaks belong to the currently loaded city only.
	# Never let time or household state leak between regions or across a save restore.
	_elapsed = 0.0
	_high_happiness_elapsed = 0.0
	_immigration_elapsed = 0.0
	_immigration_fractional_carry = 0.0
	_immigration_advice_elapsed = 0.0
	home_scores.clear()
	low_happiness_time.clear()

func recalculate_city() -> void:
	var homes: Array = []
	var scores: Dictionary = {}
	var population_total := 0
	var happiness_total := 0.0
	for building in BuildManager.buildings.values():
		if not is_instance_valid(building) or not building.is_inside_tree() or building.status != "completed":
			continue
		if str(building.definition.get("category", "")) != "residential":
			continue
		homes.append(building)
		var score := calculate_home_happiness(building)
		scores[building.building_id] = score
		happiness_total += score
		var capacity := _capacity_for_home(building)
		# Establish the initial occupied population once. Immigration fills
		# vacant capacity gradually and is not overwritten by periodic refreshes.
		if not building.has_meta("immigration_population_initialized"):
			var initial_service_factor := _service_capacity_factor(building)
			building.current_population = roundi(float(capacity) * (score / 100.0) * initial_service_factor)
			building.current_population = clampi(building.current_population, 0, capacity)
			building.set_meta("immigration_population_initialized", true)
			household_population_changed.emit(building.building_id, building.current_population)
		if _should_abandon_one_resident(building.building_id, score, int(building.current_population)):
			building.current_population = maxi(0, int(building.current_population) - 1)
			household_population_changed.emit(building.building_id, building.current_population)
		building.current_population = clampi(int(building.current_population), 0, capacity)
		population_total += int(building.current_population)

	GameManager.set_population(population_total)
	TrafficManager.recalculate_from_roads()
	# Re-score after the updated population has changed city-wide traffic demand.
	happiness_total = 0.0
	for home in homes:
		var updated_score := calculate_home_happiness(home)
		scores[home.building_id] = updated_score
		happiness_total += updated_score
	var average := 100.0 if homes.is_empty() else happiness_total / float(homes.size())
	if not homes.is_empty() and average >= CityRules.MSHIN_HIGH_HAPPINESS_XP_THRESHOLD:
		_high_happiness_elapsed += RECALC_INTERVAL
		if _high_happiness_elapsed >= CityRules.MSHIN_HIGH_HAPPINESS_XP_INTERVAL:
			_high_happiness_elapsed = 0.0
			GameManager.add_experience(CityRules.MSHIN_HIGH_HAPPINESS_XP_REWARD)
	else:
		_high_happiness_elapsed = 0.0
	home_scores = scores
	GameManager.set_happiness(average)
	EconomyManager.set_tax_income(roundi(float(population_total) * (average / 100.0) * 0.15))
	happiness_recalculated.emit(average, home_scores)

 

## Returns true once per grace interval while a home remains critically unhappy.
## The timer resets after one resident leaves; it must not remove a resident
## every five-second happiness refresh after the initial 90-second grace period.
func _should_abandon_one_resident(building_id: String, happiness: float, current_population: int) -> bool:
	if happiness >= LOW_HAPPINESS_ABANDONMENT_THRESHOLD or current_population <= 0:
		low_happiness_time.erase(building_id)
		return false
	var elapsed := float(low_happiness_time.get(building_id, 0.0)) + RECALC_INTERVAL
	if elapsed >= ABANDONMENT_GRACE_SECONDS:
		low_happiness_time[building_id] = 0.0
		return true
	low_happiness_time[building_id] = elapsed
	return false

func _process_immigration() -> void:
	var homes: Array = []
	var total_capacity := 0
	var current_population := 0
	var city_has_power := false
	var city_has_water := false
	var city_has_extra_service := false
	var has_abandoning_house := false
	for building in BuildManager.buildings.values():
		if not is_instance_valid(building) or building.status != "completed":
			continue
		if str(building.definition.get("category", "")) != "residential":
			continue
		homes.append(building)
		total_capacity += _capacity_for_home(building)
		current_population += int(building.current_population)
		city_has_power = city_has_power or ServiceManager.power_served_ids.has(building.building_id)
		city_has_water = city_has_water or ServiceManager.water_served_ids.has(building.building_id)
		city_has_extra_service = city_has_extra_service or _home_has_extra_service(building)
		if float(low_happiness_time.get(building.building_id, 0.0)) > 0.0:
			has_abandoning_house = true

	var empty_capacity := maxi(0, total_capacity - current_population)
	if homes.is_empty() or empty_capacity <= 0:
		_immigration_fractional_carry = 0.0
		return
	var average_happiness := GameManager.happiness
	if average_happiness < CityRules.MSHIN_LOW_HAPPINESS_ABANDONMENT_THRESHOLD:
		_immigration_fractional_carry = 0.0
		return
	if average_happiness < IMMIGRATION_MIN_HAPPINESS or has_abandoning_house:
		if _immigration_advice_elapsed >= CityRules.MSHIN_IMMIGRATION_ADVICE_INTERVAL:
			immigration_advice.emit("Citizens need better services and parks. Improve city coverage to attract more residents.")
			_immigration_advice_elapsed = 0.0
		return

	var happiness_factor := _immigration_happiness_factor(average_happiness)
	var service_factor := _immigration_service_factor(city_has_power, city_has_water, city_has_extra_service)
	var attraction_rate := float(empty_capacity) * happiness_factor * service_factor * CityRules.MSHIN_IMMIGRATION_RATE
	_immigration_fractional_carry += attraction_rate
	var new_people := mini(empty_capacity, int(floor(_immigration_fractional_carry)))
	if new_people <= 0:
		return
	_immigration_fractional_carry -= float(new_people)

	homes.sort_custom(func(a: Node3D, b: Node3D) -> bool:
		return _immigration_priority(a) > _immigration_priority(b)
	)
	var remaining := new_people
	while remaining > 0:
		var assigned_this_round := 0
		for home in homes:
			if remaining <= 0:
				break
			if int(home.current_population) >= _capacity_for_home(home):
				continue
			if get_home_happiness(home.building_id) < IMMIGRATION_MIN_HAPPINESS:
				continue
			home.current_population += 1
			remaining -= 1
			assigned_this_round += 1
			household_population_changed.emit(home.building_id, home.current_population)
		if assigned_this_round == 0:
			break

	var arrived := new_people - remaining
	if arrived > 0:
		var updated_population := current_population + arrived
		GameManager.set_population(updated_population)
		immigrants_arrived.emit(arrived, updated_population)

func _immigration_happiness_factor(happiness: float) -> float:
	if happiness >= CityRules.MSHIN_IMMIGRATION_EXCELLENT_HAPPINESS_THRESHOLD:
		return float(CityRules.MSHIN_IMMIGRATION_HAPPINESS_FACTORS[90.0])
	if happiness >= CityRules.MSHIN_IMMIGRATION_HIGH_HAPPINESS_THRESHOLD:
		return float(CityRules.MSHIN_IMMIGRATION_HAPPINESS_FACTORS[80.0])
	if happiness >= CityRules.MSHIN_IMMIGRATION_GOOD_HAPPINESS_THRESHOLD:
		return float(CityRules.MSHIN_IMMIGRATION_HAPPINESS_FACTORS[70.0])
	return float(CityRules.MSHIN_IMMIGRATION_HAPPINESS_FACTORS[60.0])

func _immigration_service_factor(has_power: bool, has_water: bool, has_extra: bool) -> float:
	if has_power and has_water:
		return float(CityRules.MSHIN_IMMIGRATION_SERVICE_FACTORS["dual_utility_with_extra"] if has_extra else CityRules.MSHIN_IMMIGRATION_SERVICE_FACTORS["dual_utility"])
	if has_power or has_water:
		return float(CityRules.MSHIN_IMMIGRATION_SERVICE_FACTORS["single_utility"])
	return float(CityRules.MSHIN_IMMIGRATION_SERVICE_FACTORS["none"])

func _home_has_extra_service(home: Node3D) -> bool:
	if _nearby_bonus(home, "park", PARK_RADIUS, 1.0) > 0.0:
		return true
	if _nearby_service_group(home, FIRE_SERVICE_GROUP, CityRules.MSHIN_FIRE_COVERAGE_RADIUS):
		return true
	if _nearby_service_group(home, POLICE_SERVICE_GROUP, CityRules.MSHIN_POLICE_COVERAGE_RADIUS):
		return true
	if _nearby_sewage_service(home):
		return true
	if _nearby_waste_service(home):
		return true
	if _nearby_service_group(home, HEALTH_SERVICE_GROUP, CityRules.MSHIN_HEALTH_COVERAGE_RADIUS):
		return true
	return false

func _immigration_priority(home: Node3D) -> float:
	var score := get_home_happiness(home.building_id) * CityRules.MSHIN_IMMIGRATION_PRIORITY_HAPPINESS_WEIGHT
	if ServiceManager.power_served_ids.has(home.building_id):
		score += CityRules.MSHIN_IMMIGRATION_PRIORITY_POWER_BONUS
	if ServiceManager.water_served_ids.has(home.building_id):
		score += CityRules.MSHIN_IMMIGRATION_PRIORITY_WATER_BONUS
	if _home_has_extra_service(home):
		score += CityRules.MSHIN_IMMIGRATION_PRIORITY_EXTRA_SERVICE_BONUS
	if not is_instance_valid(home) or not home.is_inside_tree():
		return score
	var nearest_service := INF
	for candidate in BuildManager.buildings.values():
		if not is_instance_valid(candidate) or not candidate.is_inside_tree() or candidate.status != "completed":
			continue
		var category := str(candidate.definition.get("category", ""))
		if category == "service" or category == "park":
			nearest_service = minf(nearest_service, candidate.global_position.distance_to(home.global_position))
	if nearest_service < INF:
		score += maxf(0.0, CityRules.MSHIN_IMMIGRATION_PRIORITY_NEARBY_SERVICE_BASE - nearest_service * CityRules.MSHIN_IMMIGRATION_PRIORITY_DISTANCE_FACTOR)
	return score


func calculate_home_happiness(home: Node3D) -> float:
	var score := BASE_HAPPINESS
	if not BuildManager.has_building_road_access(home):
		score -= CityRules.MSHIN_ROAD_ACCESS_HAPPINESS_PENALTY

	# Match the service-warning system: once a utility is unlocked, every
	# uncovered completed home is affected even when the city has zero
	# operational capacity (for example, no provider or a disconnected provider).
	if _service_group_is_unlocked("power") and not ServiceManager.power_served_ids.has(home.building_id):
		score -= CityRules.MSHIN_POWER_SHORTAGE_HAPPINESS_PENALTY
	elif ServiceManager.power_served_ids.has(home.building_id):
		score += CityRules.MSHIN_POWER_SERVED_HAPPINESS_BONUS
	if _service_group_is_unlocked("water") and not ServiceManager.water_served_ids.has(home.building_id):
		score -= CityRules.MSHIN_WATER_SHORTAGE_HAPPINESS_PENALTY
	elif ServiceManager.water_served_ids.has(home.building_id):
		score += CityRules.MSHIN_WATER_SERVED_HAPPINESS_BONUS

	var park_bonus := _nearby_bonus(home, "park", PARK_RADIUS, CityRules.MSHIN_PARK_HAPPINESS_BONUS)
	score += park_bonus
	var industrial_distance := _nearest_category_distance(home, "industrial")
	if industrial_distance < INDUSTRIAL_POLLUTION_RADIUS:
		score -= lerpf(CityRules.MSHIN_INDUSTRIAL_POLLUTION_MAX_PENALTY, CityRules.MSHIN_INDUSTRIAL_POLLUTION_MIN_PENALTY, clampf(industrial_distance / INDUSTRIAL_POLLUTION_RADIUS, 0.0, 1.0))

	# Essential emergency services affect the rating only after their group unlocks.
	# Missing coverage now carries a visible penalty instead of relying on a +8 bonus
	# that was silently clamped away whenever a home's base score was already 100.
	if _service_group_is_unlocked(FIRE_SERVICE_GROUP) and not _nearby_service_group(home, FIRE_SERVICE_GROUP, CityRules.MSHIN_FIRE_COVERAGE_RADIUS):
		score -= CityRules.MSHIN_EMERGENCY_SERVICE_MISSING_PENALTY
	if _service_group_is_unlocked(POLICE_SERVICE_GROUP) and not _nearby_service_group(home, POLICE_SERVICE_GROUP, CityRules.MSHIN_POLICE_COVERAGE_RADIUS):
		score -= CityRules.MSHIN_EMERGENCY_SERVICE_MISSING_PENALTY
	# Sewage demand begins at City Level 8; Waste Management begins at Level 14.
	# A served home keeps the existing +6 Mshin service bonus; an unmet demand
	# applies the corresponding -6 shortage penalty.
	if GameManager.level >= CityRules.SEWAGE_UNLOCK_LEVEL and ServiceManager.demand_sewage > 0:
		if ServiceManager.sewage_served_ids.has(home.building_id):
			score += CityRules.MSHIN_SEWAGE_HAPPINESS_DELTA
		else:
			score -= CityRules.MSHIN_SEWAGE_HAPPINESS_DELTA
	if GameManager.level >= CityRules.WASTE_UNLOCK_LEVEL and ServiceManager.demand_waste > 0:
		if ServiceManager.waste_served_ids.has(home.building_id):
			score += CityRules.MSHIN_WASTE_HAPPINESS_DELTA
		else:
			score -= CityRules.MSHIN_WASTE_HAPPINESS_DELTA
	if has_node("/root/TrafficManager"):
		score += TrafficManager.get_happiness_penalty()
	if _service_group_is_unlocked(HEALTH_SERVICE_GROUP) and not _nearby_service_group(home, HEALTH_SERVICE_GROUP, CityRules.MSHIN_HEALTH_COVERAGE_RADIUS):
		score -= CityRules.MSHIN_EMERGENCY_SERVICE_MISSING_PENALTY
	return clampf(score, 0.0, 100.0)

func _capacity_for_home(home: Node3D) -> int:
	var base_capacity := int(home.definition.get("population", 15))
	base_capacity = maxi(base_capacity, ProductionManager.get_population_for_stage(home.upgrade_stage))
	if bool(home.get("is_epic_building")):
		base_capacity = roundi(float(base_capacity) * EpicProjectManager.EPIC_POPULATION_MULTIPLIER)
	return base_capacity

func _service_capacity_factor(home: Node3D) -> float:
	var factor := 1.0
	if _service_group_is_unlocked("power") and not ServiceManager.power_served_ids.has(home.building_id):
		factor *= CityRules.MSHIN_UNSERVED_POWER_INITIAL_POPULATION_FACTOR
	if _service_group_is_unlocked("water") and not ServiceManager.water_served_ids.has(home.building_id):
		factor *= CityRules.MSHIN_UNSERVED_WATER_INITIAL_POPULATION_FACTOR
	return factor

func _nearby_bonus(home: Node3D, category: String, radius: float, bonus: float) -> float:
	for candidate in BuildManager.buildings.values():
		if not is_instance_valid(candidate) or not candidate.is_inside_tree() or candidate.status != "completed":
			continue
		if is_instance_valid(home) and home.is_inside_tree() and str(candidate.definition.get("category", "")) == category and candidate.global_position.distance_to(home.global_position) <= radius:
			if category == "park":
				# Mshin park upgrades add two happiness points per completed stage.
				return bonus + CityRules.MSHIN_PARK_UPGRADE_BONUS_PER_STAGE * float(maxi(0, int(candidate.upgrade_stage) - 1))
			return bonus
	return 0.0

func _nearby_service_group(home: Node3D, service_group: String, _radius: float) -> bool:
	# Emergency-service happiness must use the same road-connected coverage
	# allocation as hazards and the persistent HUD warning banner.
	return ServiceManager.is_home_served_by_group(home, service_group)

func _nearby_service(home: Node3D, type_id: String, radius: float) -> bool:
	for candidate in BuildManager.buildings.values():
		if not is_instance_valid(candidate) or not candidate.is_inside_tree() or candidate.status != "completed":
			continue
		if is_instance_valid(home) and home.is_inside_tree() and candidate.building_type == type_id and candidate.global_position.distance_to(home.global_position) <= radius:
			return true
	return false

func _nearby_sewage_service(home: Node3D, _radius: float = 0.0) -> bool:
	return is_instance_valid(home) and ServiceManager.sewage_served_ids.has(home.building_id)

func _nearby_waste_service(home: Node3D, _radius: float = 0.0) -> bool:
	return is_instance_valid(home) and ServiceManager.waste_served_ids.has(home.building_id)

func _nearest_category_distance(home: Node3D, category: String) -> float:
	var nearest := INF
	for candidate in BuildManager.buildings.values():
		if not is_instance_valid(candidate) or not candidate.is_inside_tree() or candidate.status != "completed":
			continue
		if is_instance_valid(home) and home.is_inside_tree() and str(candidate.definition.get("category", "")) == category:
			nearest = minf(nearest, candidate.global_position.distance_to(home.global_position))
	return nearest

func get_home_happiness(building_id: String) -> float:
	return float(home_scores.get(building_id, BASE_HAPPINESS))
func get_city_service_warnings() -> Dictionary:
	var counts := {
		"road": 0,
		"power": 0,
		"water": 0,
		"sewage": 0,
		"waste": 0,
		"fire": 0,
		"police": 0,
		"health": 0
	}
	for home in BuildManager.buildings.values():
		if not is_instance_valid(home) or home.status != "completed":
			continue
		if str(home.definition.get("category", "")) != "residential":
			continue
		if not BuildManager.has_building_road_access(home):
			counts["road"] += 1
		if _service_group_is_unlocked("power") and not ServiceManager.power_served_ids.has(home.building_id):
			counts["power"] += 1
		if _service_group_is_unlocked("water") and not ServiceManager.water_served_ids.has(home.building_id):
			counts["water"] += 1
		if _service_group_is_unlocked("sewage") and not ServiceManager.sewage_served_ids.has(home.building_id):
			counts["sewage"] += 1
		if _service_group_is_unlocked("waste") and not ServiceManager.waste_served_ids.has(home.building_id):
			counts["waste"] += 1
		if _service_group_is_unlocked("fire") and not ServiceManager.fire_served_ids.has(home.building_id):
			counts["fire"] += 1
		if _service_group_is_unlocked("police") and not ServiceManager.police_served_ids.has(home.building_id):
			counts["police"] += 1
		if _service_group_is_unlocked("health") and not ServiceManager.health_served_ids.has(home.building_id):
			counts["health"] += 1

	var warning_parts := PackedStringArray()
	var labels := {
		"road": "road access",
		"power": "power",
		"water": "water",
		"sewage": "sewage",
		"waste": "waste collection",
		"fire": "fire coverage",
		"police": "police coverage",
		"health": "health coverage"
	}
	for service_id in ["road", "power", "water", "sewage", "waste", "fire", "police", "health"]:
		var affected := int(counts[service_id])
		if affected > 0:
			warning_parts.append("%d homes lack %s" % [affected, labels[service_id]])
	return {
		"counts": counts,
		"summary": "City service alerts: " + " · ".join(warning_parts) if not warning_parts.is_empty() else ""
	}

func _service_group_is_unlocked(service_group: String) -> bool:
	var first_unlock := 2147483647
	for definition in BuildManager.building_types.values():
		if str(definition.get("service_group", "")) == service_group:
			first_unlock = mini(first_unlock, int(definition.get("level", 1)))
	if first_unlock == 2147483647:
		return false
	return GameManager.level >= first_unlock

