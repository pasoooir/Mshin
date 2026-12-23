extends SceneTree

func _initialize() -> void:
	call_deferred("_run_validation")

func _run_validation() -> void:
	var manager := root.get_node_or_null("PlayerAccountManager")
	if manager == null:
		push_error("PlayerAccountManager autoload is unavailable.")
		quit(1)
		return
	var valid_names := ["Mshin 2040", "Harbor-7", "تهران ۱۴۰۵", "AB", "2040", "City 20!", "🏙️", "A#@! 123"]
	for city_name in valid_names:
		var reason: String = manager.validate_city_name(city_name)
		if not reason.is_empty():
			push_error("Expected valid city name '%s': %s" % [city_name, reason])
			quit(1)
			return
	var invalid_names := ["", "   ", "1234567890123456"]
	for city_name in invalid_names:
		var reason: String = manager.validate_city_name(city_name)
		if reason.is_empty():
			push_error("Expected invalid city name: '%s'" % city_name)
			quit(1)
			return
	var first_entry: bool = manager.should_prompt_for_city_name("", false)
	var returning_named_player: bool = manager.should_prompt_for_city_name("Mshin 2040", false)
	var returning_unmarked_player: bool = manager.should_prompt_for_city_name("Mshin 2040", false)
	var empty_profile_with_completed_skip: bool = manager.should_prompt_for_city_name("", true)
	if not first_entry or returning_named_player or returning_unmarked_player or empty_profile_with_completed_skip:
		push_error("City-name onboarding must honor an explicit per-player skip while preserving the server profile name when present.")
		quit(1)
		return
	var web_export_source := FileAccess.get_file_as_string("res://export_presets.cfg")
	if not web_export_source.contains("html/experimental_virtual_keyboard=true"):
		push_error("Web export must enable the browser virtual keyboard for Android city-name entry.")
		quit(1)
		return
	var account_panel_source := FileAccess.get_file_as_string("res://scripts/ui/PlayerAccountPanel.gd")
	var account_manager_source := FileAccess.get_file_as_string("res://scripts/autoload/PlayerAccountManager.gd")
	if account_panel_source.contains("exitFullscreen"):
		push_error("City-name input must never exit the browser fullscreen session.")
		quit(1)
		return
	if account_panel_source.contains("_city_submit.pressed.connect(_submit_city_name)"):
		push_error("Create must not wait for a pointer-up/pressed event on mobile.")
		quit(1)
		return
	if not account_panel_source.contains("_city_submit.button_down.connect(_on_city_submit_button_down)"):
		push_error("Create must submit immediately from the single button_down signal.")
		quit(1)
		return
	if not account_panel_source.contains("func _on_city_submit_button_down() -> void:") or not account_panel_source.contains("CREATE button_down received"):
		push_error("Create touch-down diagnostics are missing.")
		quit(1)
		return
	var skip_start := account_panel_source.find("func _skip_city_name_registration() -> void:")
	var skip_end := account_panel_source.find("func _sign_out_from_city_name_modal() -> void:", skip_start)
	if skip_start < 0 or skip_end <= skip_start:
		push_error("The city-name skip handler is missing or malformed.")
		quit(1)
		return
	var skip_handler := account_panel_source.substr(skip_start, skip_end - skip_start)
	if skip_handler.contains("SaveManager.save_game()"):
		push_error("Skipping city naming must not be blocked by the gameplay save pipeline.")
		quit(1)
		return
	if not skip_handler.contains("_close_city_name_dialog()"):
		push_error("The X action must close the city-name modal.")
		quit(1)
		return
	if not account_manager_source.contains("GameManager.set_city_name(city_name)"):
		push_error("Returning accounts must restore their registered city name into the gameplay state.")
		quit(1)
		return
	for ui_contract in [
		"layer = 127",
		"process_mode = Node.PROCESS_MODE_ALWAYS",
		"scroll.mouse_filter = Control.MOUSE_FILTER_STOP",
		"center.mouse_filter = Control.MOUSE_FILTER_STOP",
		"_suspend_world_feedback_for_city_entry()",
		"_restore_world_feedback_after_city_entry()",
		"_city_input.focus_mode = Control.FOCUS_ALL",
		"_city_input.mouse_filter = Control.MOUSE_FILTER_STOP",
		"_city_input.virtual_keyboard_enabled = true",
		"_city_input.max_length = 15",
		"DisplayServer.virtual_keyboard_show(",
		"_city_input.gui_input.connect(_on_city_name_input_gui_input)",
		"func _on_city_name_input_gui_input(event: InputEvent) -> void:",
		"user_pressed_field",
		"_city_input.grab_focus()",
		"_city_submit.mouse_filter = Control.MOUSE_FILTER_STOP",
		"_city_submit.button_down.connect(_on_city_submit_button_down)",
		"_city_overlay.name = \"CityNameOnboardingModal\"",
		"shade.name = \"ModalBackdrop\"",
		"scroll.name = \"ModalScroll\"",
		"card.name = \"CityNameModalWindow\"",
		"_city_input.add_theme_color_override(\"font_color\", Color(\"#172536\"))",
		"_city_skip_button.name = \"CityNameSkip\"",
		"_city_skip_button.pressed.connect(_skip_city_name_registration)",
		"func _skip_city_name_registration() -> void:",
		"var marker_saved := PlayerAccountManager.mark_city_name_onboarding_completed()",
		"cancel.pressed.connect(_sign_out_from_city_name_modal)",
		"func _sign_out_from_city_name_modal() -> void:",
		"if _city_submission_started or not is_instance_valid(_city_input)",
		"GameManager.set_city_name(PlayerAccountManager.city_name)",
		"SaveManager.save_game()"
	]:
		if not account_panel_source.contains(ui_contract):
			push_error("City-name modal interaction contract is missing: " + ui_contract)
			quit(1)
			return
	print("CITY_NAME_VALIDATION_OK: immediate mobile button-down submission, runtime diagnostics, free-form 1–15 character names, one-time onboarding and modal input isolation")
	quit(0)
