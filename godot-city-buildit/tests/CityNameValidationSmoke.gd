extends SceneTree

func _initialize() -> void:
	call_deferred("_run_validation")

func _run_validation() -> void:
	var manager := root.get_node_or_null("PlayerAccountManager")
	if manager == null:
		push_error("PlayerAccountManager autoload is unavailable.")
		quit(1)
		return
	var valid_names := ["Mshin 2040", "Harbor-7", "تهران ۱۴۰۵", "New_City 2035"]
	for city_name in valid_names:
		var reason: String = manager.validate_city_name(city_name)
		if not reason.is_empty():
			push_error("Expected valid city name '%s': %s" % [city_name, reason])
			quit(1)
			return
	var invalid_names := ["", "AB", "Harbor", "2040", "City 20!", "   "]
	for city_name in invalid_names:
		var reason: String = manager.validate_city_name(city_name)
		if reason.is_empty():
			push_error("Expected invalid city name: '%s'" % city_name)
			quit(1)
			return
	print("CITY_NAME_VALIDATION_OK: Unicode letters, digits, length and allowed characters")
	quit(0)
