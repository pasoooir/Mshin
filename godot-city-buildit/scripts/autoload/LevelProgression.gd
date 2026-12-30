extends Node

func _is_admin_session() -> bool:
	var account_manager := get_node_or_null("/root/PlayerAccountManager")
	return account_manager != null and account_manager.get("is_admin") == true

signal unlocked(what: String, level: int)
signal factory_slot_unlocked(count: int)

var xp_table: Dictionary = CityRules.LEVEL_XP_REQUIREMENTS.duplicate(true)

var unlocks: Dictionary = CityRules.MAYOR_LEVEL_UNLOCKS.duplicate(true)
var population_unlocks: Dictionary = CityRules.POPULATION_UNLOCKS.duplicate(true)

var unlocked_commercial: Array = ["building_supplies"]
var unlocked_services: Array = ["power", "water", "government", "trade"]
var max_factories: int = 2

const FACTORY_LIMITS := CityRules.FACTORY_LIMITS
var unlocked_features: Array = ["roads", "residential"]

func _ready() -> void:
	print("[LevelProgression] Loaded - early game mirrors SimCity BuildIt")
	_apply_level(GameManager.level)

func _apply_level(level: int) -> void:
	for lv in range(1, level + 1):
		_emit_catalog_material_unlocks(lv)
		if not unlocks.has(lv):
			continue
		var data = unlocks[lv]
		for feature in data.get("other", []) + data.get("buildings", []):
			if feature not in unlocked_features:
				unlocked_features.append(feature)
				unlocked.emit("feature:" + feature, lv)

	var factory_limit := get_factory_limit_for_level(level)
	if factory_limit > max_factories:
		max_factories = factory_limit
		factory_slot_unlocked.emit(max_factories)
	_sync_commercial_unlocks(level)
	_sync_service_unlocks(level)


func _emit_catalog_material_unlocks(level: int) -> void:
	# ProductionManager owns every raw/crafted item unlock level. Progression
	# emits the notification from that catalog instead of maintaining a second
	# material-level table in CityRules.
	for catalog in [ProductionManager.raw_materials, ProductionManager.crafted_items]:
		for item_id in catalog:
			var required_level := ProductionManager.get_item_effective_unlock_level(str(item_id))
			if required_level != level:
				continue
			unlocked.emit("material:" + str(item_id), level)

func _is_catalog_item_unlocked(item_id: String) -> bool:
	return ProductionManager.is_item_unlock_available(item_id)

func _sync_commercial_unlocks(level: int) -> void:
	# BuildManager is the single source of truth for commercial unlock levels.
	# Keep the progression list in sync for systems that consume unlock signals.
	for type_id in BuildManager.building_types:
		var definition: Dictionary = BuildManager.building_types[type_id]
		if str(definition.get("category", "")) != "commercial" or bool(definition.get("legacy_only", false)):
			continue
		if int(definition.get("level", 1)) > level:
			continue
		if type_id not in unlocked_commercial:
			unlocked_commercial.append(type_id)
			unlocked.emit("commercial:" + str(type_id), int(definition.get("level", 1)))

func is_commercial_unlocked(type_id: String, level_override: int = -1) -> bool:
	if _is_admin_session():
		return BuildManager.building_types.has(type_id) and str(BuildManager.building_types[type_id].get("category", "")) == "commercial"
	if not BuildManager.building_types.has(type_id):
		return false
	var definition: Dictionary = BuildManager.building_types[type_id]
	if str(definition.get("category", "")) != "commercial" or bool(definition.get("legacy_only", false)):
		return false
	var effective_level := GameManager.level if level_override < 0 else level_override
	return effective_level >= int(definition.get("level", 1))

func on_level_up(new_level: int) -> void:
	_apply_level(new_level)
	print("[LevelProgression] Level ", new_level, " applied. Factories: ", max_factories)

func get_factory_limit_for_level(level: int) -> int:
	if _is_admin_session():
		return 2147483647
	var limit := 2
	var thresholds: Array = FACTORY_LIMITS.keys()
	thresholds.sort()
	for threshold in thresholds:
		if level >= int(threshold):
			limit = int(FACTORY_LIMITS[threshold])
	return limit

func is_material_unlocked(id: String) -> bool:
	if _is_admin_session():
		return ProductionManager.raw_materials.has(id) or ProductionManager.crafted_items.has(id)
	if ProductionManager.raw_materials.has(id):
		return _is_catalog_item_unlocked(id)
	if ProductionManager.crafted_items.has(id):
		return _is_catalog_item_unlocked(id)
	return false

func _get_service_group_ids() -> Array[String]:
	var group_ids: Array[String] = []
	for type_id in BuildManager.building_types:
		var definition: Dictionary = BuildManager.building_types[type_id]
		if str(definition.get("category", "")) != "service":
			continue
		var group_id := str(definition.get("service_group", ""))
		if not group_id.is_empty() and group_id not in group_ids:
			group_ids.append(group_id)
	group_ids.sort()
	return group_ids

func get_service_unlock_level(id: String) -> int:
	# The earliest building level in a service group is the group's unlock.
	# This keeps group cards aligned with the actual building catalog.
	var earliest_level := 0
	for type_id in BuildManager.building_types:
		var definition: Dictionary = BuildManager.building_types[type_id]
		if str(definition.get("category", "")) != "service" or str(definition.get("service_group", "")) != id:
			continue
		var building_level := maxi(1, int(definition.get("level", 1)))
		if earliest_level == 0 or building_level < earliest_level:
			earliest_level = building_level
	return earliest_level

func is_service_unlocked(id: String) -> bool:
	if _is_admin_session():
		return get_service_unlock_level(id) > 0
	var required_level := get_service_unlock_level(id)
	return required_level > 0 and GameManager.level >= required_level

func is_service_building_unlocked(type_id: String, level_override: int = -1) -> bool:
	if _is_admin_session():
		return BuildManager.building_types.has(type_id) and str(BuildManager.building_types[type_id].get("category", "")) == "service"
	if not BuildManager.building_types.has(type_id):
		return false
	var definition: Dictionary = BuildManager.building_types[type_id]
	if str(definition.get("category", "")) != "service":
		return false
	var effective_level := GameManager.level if level_override < 0 else level_override
	return effective_level >= maxi(1, int(definition.get("level", 1)))

func _sync_service_unlocks(level: int) -> void:
	for group_id in _get_service_group_ids():
		var required_level := get_service_unlock_level(group_id)
		if required_level <= 0 or level < required_level or group_id in unlocked_services:
			continue
		unlocked_services.append(group_id)
		unlocked.emit("service:" + group_id, required_level)

func get_feature_unlock_level(id: String) -> int:
	var earliest_level := 0
	for level_key in unlocks:
		var data: Dictionary = unlocks[level_key]
		if id not in data.get("other", []) and id not in data.get("buildings", []):
			continue
		var candidate_level := int(level_key)
		if earliest_level == 0 or candidate_level < earliest_level:
			earliest_level = candidate_level
	return earliest_level

func is_feature_unlocked(id: String) -> bool:
	return _is_admin_session() or id in unlocked_features

func get_xp_for_level(level: int) -> int:
	return xp_table.get(level, level * CityRules.XP_FALLBACK_MULTIPLIER)

func check_population_unlocks(pop: int) -> void:
	for threshold in population_unlocks:
		if pop >= threshold:
			var feature = population_unlocks[threshold]
			if feature not in unlocked_features:
				unlocked_features.append(feature)
				unlocked.emit("population:" + feature, threshold)
