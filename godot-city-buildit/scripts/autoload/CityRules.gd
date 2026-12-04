extends RefCounted
class_name CityRules
## Single source of truth for city progression and simulation constants.
## Values marked MSHIN_* are balancing decisions, not claims about EA's implementation.

const MAX_MAYOR_LEVEL := 60
const XP_FALLBACK_MULTIPLIER := 500
const LEVEL_XP_REQUIREMENTS := {
	1: 0, 2: 30, 3: 60, 4: 100, 5: 150,
	6: 210, 7: 280, 8: 360, 9: 450, 10: 550,
	11: 2200, 12: 2680, 13: 3240, 14: 3900, 15: 4610,
	16: 5430, 17: 6320, 18: 7300, 19: 8320, 20: 9400
}
const LEVEL_UP_SIMOLEONS_PER_LEVEL := 100
const LEVEL_UP_GOLDEN_KEYS := 1
const POPULATION_UNLOCK_BASIC_FACTORY_UPGRADE := 4000
const POPULATION_UNLOCK_TRADE_DEPOT := 8000
const POPULATION_UNLOCK_GLOBAL_TRADE_HQ := 10000
const POPULATION_UNLOCK_MONSTER_TROUBLE := 12000
const POPULATION_UNLOCK_CARGO_SHIP := 20000
const POPULATION_UNLOCK_MASS_PRODUCTION_FACTORY := 27000
const POPULATION_UNLOCK_HIGH_TECH_FACTORY := 80000
const POPULATION_UNLOCK_NANO_TECH_FACTORY := 1500000
const STORAGE_UPGRADE_UNLOCK_LEVEL := 4
const MSHIN_SIMCASH_TO_SIMOLEONS_RATE := 1000
const REGION_SUNNY_ISLES_UNLOCK_LEVEL := 25
const REGION_FROSTY_FJORDS_UNLOCK_LEVEL := 30
const REGION_CACTUS_CANYON_UNLOCK_LEVEL := 35
const REGION_GREEN_VALLEY_UNLOCK_LEVEL := 40
const REGION_LIMESTONE_CLIFFS_UNLOCK_LEVEL := 45
const MAYOR_LEVEL_UNLOCKS := {
	1: {"materials": ["metal", "nails"], "factories": 2, "other": ["roads", "residential"]},
	2: {"materials": ["wood"], "factories": 3},
	3: {"materials": ["planks"], "factories": 4, "other": ["parks"]},
	4: {"materials": ["hammer"], "factories": 4, "other": ["storage_upgrade"]},
	5: {"materials": ["plastic"], "buildings": ["city_hall", "fire_station"]},
	6: {"materials": ["measuring_tape"], "factories": 5, "buildings": ["mayors_mansion"]},
	7: {"materials": ["seeds"]},
	8: {"materials": ["vegetables"]},
	9: {"materials": ["shovel"], "other": ["4lane_road"]},
	10: {"materials": ["chair"], "other": ["education", "transportation"]},
	11: {"materials": ["minerals"]},
	12: {"factories": 6},
	13: {"materials": ["chemicals", "bricks"]},
	14: {"materials": ["grass", "cement"]},
	15: {"materials": ["glue", "textiles"], "other": ["6lane_road", "beach"]},
	16: {"materials": ["paint", "table"], "buildings": ["epic_projects_department"]},
	17: {"materials": ["sugar_spices"]},
	18: {"materials": ["donut", "fruit"], "factories": 7},
	19: {"materials": ["glass"]},
	20: {"other": ["entertainment", "avenue"]},
	23: {"materials": ["animal_feed"]},
	24: {"factories": 8, "other": ["epic_projects"]},
	REGION_SUNNY_ISLES_UNLOCK_LEVEL: {"materials": ["coconut"], "buildings": ["island_cottage", "coconut_grove"], "other": ["sunny_isles"]},
	29: {"materials": ["electrical"]},
	REGION_FROSTY_FJORDS_UNLOCK_LEVEL: {"factories": 9, "materials": ["snowberry"], "buildings": ["fjord_chalet", "snowberry_farm"], "other": ["frosty_fjords"]},
	REGION_CACTUS_CANYON_UNLOCK_LEVEL: {"materials": ["cactus_fruit"], "buildings": ["desert_hacienda", "cactus_farm"], "other": ["cactus_canyon"]},
	REGION_GREEN_VALLEY_UNLOCK_LEVEL: {"materials": ["herbs"], "buildings": ["valley_eco_home", "herb_garden"], "other": ["green_valley"]},
	REGION_LIMESTONE_CLIFFS_UNLOCK_LEVEL: {"materials": ["olives"], "buildings": ["cliffside_villa", "olive_grove"], "other": ["limestone_cliffs"]},
	37: {"factories": 10},
	46: {"factories": 11},
	58: {"factories": 12}
}
const POPULATION_UNLOCKS := {
	POPULATION_UNLOCK_BASIC_FACTORY_UPGRADE: "basic_factory_upgrade",
	POPULATION_UNLOCK_TRADE_DEPOT: "trade_depot",
	POPULATION_UNLOCK_GLOBAL_TRADE_HQ: "global_trade_hq",
	POPULATION_UNLOCK_MONSTER_TROUBLE: "monster_trouble",
	POPULATION_UNLOCK_CARGO_SHIP: "cargo_ship",
	POPULATION_UNLOCK_MASS_PRODUCTION_FACTORY: "mass_production_factory",
	POPULATION_UNLOCK_HIGH_TECH_FACTORY: "high_tech_factory",
	POPULATION_UNLOCK_NANO_TECH_FACTORY: "nano_tech_factory"
}
const FACTORY_LIMITS := {1:2, 2:3, 3:4, 6:5, 12:6, 18:7, 24:8, 30:9, 37:10, 46:11, 58:12}

const RESIDENTIAL_POPULATION_BY_STAGE := {1:52, 2:104, 3:154, 4:313, 5:752, 6:1836}

const HOME_UTILITY_UNLOCK_LEVEL := 2
const SEWAGE_UNLOCK_LEVEL := 8
const WASTE_UNLOCK_LEVEL := 14
const MSHIN_WORKFORCE_SHARE := 0.45
const MSHIN_SERVICE_UPGRADE_CAPACITY_PER_STAGE := 0.10

const BASE_HAPPINESS := 100.0
const MSHIN_ROAD_ACCESS_HAPPINESS_PENALTY := 40.0
const MSHIN_POWER_SHORTAGE_HAPPINESS_PENALTY := 25.0
const MSHIN_WATER_SHORTAGE_HAPPINESS_PENALTY := 20.0
const MSHIN_POWER_SERVED_HAPPINESS_BONUS := 15.0
const MSHIN_WATER_SERVED_HAPPINESS_BONUS := 15.0
const MSHIN_PARK_RADIUS := 24.0
const MSHIN_PARK_HAPPINESS_BONUS := 15.0
const MSHIN_PARK_UPGRADE_BONUS_PER_STAGE := 2.0
const MSHIN_INDUSTRIAL_POLLUTION_RADIUS := 42.0
const MSHIN_INDUSTRIAL_POLLUTION_MAX_PENALTY := 30.0
const MSHIN_INDUSTRIAL_POLLUTION_MIN_PENALTY := 15.0
const MSHIN_EMERGENCY_SERVICE_HAPPINESS_BONUS := 8.0
const MSHIN_SEWAGE_HAPPINESS_DELTA := 6.0
const MSHIN_WASTE_HAPPINESS_DELTA := 6.0
const MSHIN_EMERGENCY_COVERAGE_TILES := 15.0
const MSHIN_FIRE_COVERAGE_RADIUS := 38.0
const MSHIN_POLICE_COVERAGE_RADIUS := 38.0
const MSHIN_HEALTH_COVERAGE_RADIUS := 42.0
const MSHIN_LOW_HAPPINESS_ABANDONMENT_THRESHOLD := 25.0
const MSHIN_ABANDONMENT_GRACE_SECONDS := 90.0
const MSHIN_HAPPINESS_RECALC_INTERVAL := 5.0
const MSHIN_IMMIGRATION_INTERVAL := 10.0
const MSHIN_IMMIGRATION_MIN_HAPPINESS := 60.0
const MSHIN_IMMIGRATION_EXCELLENT_HAPPINESS_THRESHOLD := 90.0
const MSHIN_IMMIGRATION_HIGH_HAPPINESS_THRESHOLD := 80.0
const MSHIN_IMMIGRATION_GOOD_HAPPINESS_THRESHOLD := 70.0
const MSHIN_IMMIGRATION_ADVICE_INTERVAL := 30.0
const MSHIN_IMMIGRATION_RATE := 0.12
const MSHIN_HIGH_HAPPINESS_XP_THRESHOLD := 80.0
const MSHIN_HIGH_HAPPINESS_XP_INTERVAL := 60.0
const MSHIN_HIGH_HAPPINESS_XP_REWARD := 5
const MSHIN_UNSERVED_POWER_INITIAL_POPULATION_FACTOR := 0.65
const MSHIN_UNSERVED_WATER_INITIAL_POPULATION_FACTOR := 0.70
const MSHIN_IMMIGRATION_PRIORITY_HAPPINESS_WEIGHT := 2.0
const MSHIN_IMMIGRATION_PRIORITY_POWER_BONUS := 12.0
const MSHIN_IMMIGRATION_PRIORITY_WATER_BONUS := 12.0
const MSHIN_IMMIGRATION_PRIORITY_EXTRA_SERVICE_BONUS := 10.0
const MSHIN_IMMIGRATION_PRIORITY_NEARBY_SERVICE_BASE := 20.0
const MSHIN_IMMIGRATION_PRIORITY_DISTANCE_FACTOR := 0.25

const MSHIN_IMMIGRATION_HAPPINESS_FACTORS := {90.0:1.0, 80.0:0.8, 70.0:0.55, 60.0:0.3}
const MSHIN_IMMIGRATION_SERVICE_FACTORS := {"none":0.4, "single_utility":0.7, "dual_utility":1.0, "dual_utility_with_extra":1.15}

const ROAD_UPGRADE_REQUIRED_LEVELS: Array[int] = [9, 15, 20]
