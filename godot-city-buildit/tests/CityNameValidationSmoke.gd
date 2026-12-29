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
	var audio_manager := root.get_node_or_null("AudioManager")
	var music_player := audio_manager.get_node_or_null("BackgroundMusicPlayer") as AudioStreamPlayer if audio_manager != null else null
	if audio_manager == null or music_player == null or audio_manager.process_mode != Node.PROCESS_MODE_ALWAYS:
		push_error("AudioManager and its existing background music player must remain available during city registration.")
		quit(1)
		return
	var was_tree_paused := root.get_tree().paused
	root.get_tree().paused = true
	var audio_processes_during_pause := audio_manager.can_process() and music_player.can_process()
	root.get_tree().paused = was_tree_paused
	if not audio_processes_during_pause:
		push_error("Background music player must remain processable while the gameplay SceneTree is paused.")
		quit(1)
		return
	var hud_contract_source := FileAccess.get_file_as_string("res://scripts/ui/HUD.gd")
	for required_contract in [
		"input.select_all_on_focus = true",
		"input.caret_blink = true",
		"input.select_all()",
		"await PlayerAccountManager.register_city_name(next_name)",
		"PlayerAccountManager.city_name_updated.connect(_on_city_name_updated)",
		"previous_save_json",
		"previous_save_exists",
		"DirAccess.remove_absolute"
	]:
		if not hud_contract_source.contains(required_contract):
			push_error("City-name edit/save contract is missing: " + required_contract)
			quit(1)
			return
	var account_panel_source := FileAccess.get_file_as_string("res://scripts/ui/PlayerAccountPanel.gd")
	var account_manager_source := FileAccess.get_file_as_string("res://scripts/autoload/PlayerAccountManager.gd")
	if account_panel_source.contains("exitFullscreen"):
		push_error("City-name input must never exit the browser fullscreen session.")
		quit(1)
		return
	if account_panel_source.contains("_city_submit.button_down.connect(_on_city_submit_button_down)"):
		push_error("Create must use the modal native-touch router, not mouse-emulated button_down.")
		quit(1)
		return
	if not account_panel_source.contains("_city_submit.pressed.connect(_submit_city_name)"):
		push_error("Create must retain one pressed action for desktop mouse and native-touch dispatch.")
		quit(1)
		return
	if not account_panel_source.contains("func handle_native_modal_touch(event: InputEvent) -> bool:"):
		push_error("Root-hosted city modal is missing its native touch entry point.")
		quit(1)
		return
	if not account_panel_source.contains("button.emit_signal(\"pressed\")") or not account_panel_source.contains("_find_modal_native_touch_target(event.position)"):
		push_error("Modal native touch must hit-test its own controls and dispatch button presses.")
		quit(1)
		return
	var hud_source := FileAccess.get_file_as_string("res://scripts/ui/HUD.gd")
	if not hud_source.contains('account_modal.call("handle_native_modal_touch", event)'):
		push_error("HUD must route native touch to the root-hosted modal before searching current_scene.")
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
	if not account_manager_source.contains("if api_base.is_empty()"): 
		push_error("City-name profile sync must fail cleanly when its API endpoint is not configured.")
		quit(1)
		return
	if not account_manager_source.contains("request_node.process_mode = Node.PROCESS_MODE_ALWAYS"):
		push_error("Authenticated profile requests must complete while the city-name modal pauses the gameplay tree.")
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
		"_city_submit.pressed.connect(_submit_city_name)",
		"func handle_native_modal_touch(event: InputEvent) -> bool:",
		"func _find_modal_native_touch_target(viewport_position: Vector2) -> Control:",
		"func _native_modal_control_has_point(control: Control, viewport_position: Vector2) -> bool:",
		"func _focus_city_name_input_from_native_touch(input: LineEdit) -> void:",
		"_native_modal_touch_targets.clear()",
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
		"if _city_submission_started",
		"GameManager.set_city_name(PlayerAccountManager.city_name)",
		"SaveManager.save_game()"
	]:
		if not account_panel_source.contains(ui_contract):
			push_error("City-name modal interaction contract is missing: " + ui_contract)
			quit(1)
			return
	# Exercise the real native-touch hit-test, not only source-string contracts.
	var panel_script = load("res://scripts/ui/PlayerAccountPanel.gd")
	var modal_host := CanvasLayer.new()
	modal_host.set_script(panel_script)
	root.add_child(modal_host)
	await process_frame
	var modal_root := modal_host.get("_root") as Control
	var overlay := Control.new()
	overlay.name = "CityNameModalTouchSmokeOverlay"
	overlay.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	overlay.mouse_filter = Control.MOUSE_FILTER_STOP
	modal_root.add_child(overlay)
	modal_host.set("_city_overlay", overlay)

	var create_button := Button.new()
	create_button.name = "SmokeCreateButton"
	create_button.position = Vector2(100, 100)
	create_button.size = Vector2(180, 64)
	overlay.add_child(create_button)
	var close_button := Button.new()
	close_button.name = "SmokeCloseButton"
	close_button.position = Vector2(300, 100)
	close_button.size = Vector2(64, 64)
	overlay.add_child(close_button)
	var press_counts := {"create": 0, "close": 0}
	create_button.pressed.connect(func() -> void: press_counts["create"] += 1)
	close_button.pressed.connect(func() -> void: press_counts["close"] += 1)
	await process_frame

	var create_position := create_button.get_global_transform_with_canvas() * (create_button.size * 0.5)
	var create_down := InputEventScreenTouch.new()
	create_down.index = 71
	create_down.pressed = true
	create_down.position = create_position
	var create_up := InputEventScreenTouch.new()
	create_up.index = 71
	create_up.pressed = false
	create_up.position = create_position
	if not modal_host.call("handle_native_modal_touch", create_down) or not modal_host.call("handle_native_modal_touch", create_up) or press_counts["create"] != 1:
		push_error("A native mobile tap on CREATE must activate exactly one modal button press.")
		quit(1)
		return

	var close_position := close_button.get_global_transform_with_canvas() * (close_button.size * 0.5)
	var close_down := InputEventScreenTouch.new()
	close_down.index = 72
	close_down.pressed = true
	close_down.position = close_position
	var close_up := InputEventScreenTouch.new()
	close_up.index = 72
	close_up.pressed = false
	close_up.position = close_position
	if not modal_host.call("handle_native_modal_touch", close_down) or not modal_host.call("handle_native_modal_touch", close_up) or press_counts["close"] != 1:
		push_error("A native mobile tap on the modal X must activate exactly one close-button press.")
		quit(1)
		return

	# A touch on the modal backdrop is still consumed; it must not fall through
	# to the hint or world control behind the modal.
	var backdrop_down := InputEventScreenTouch.new()
	backdrop_down.index = 73
	backdrop_down.pressed = true
	backdrop_down.position = Vector2(500, 500)
	var backdrop_up := InputEventScreenTouch.new()
	backdrop_up.index = 73
	backdrop_up.pressed = false
	backdrop_up.position = Vector2(500, 500)
	if not modal_host.call("handle_native_modal_touch", backdrop_down) or not modal_host.call("handle_native_modal_touch", backdrop_up) or press_counts["create"] != 1 or press_counts["close"] != 1:
		push_error("Touches on the modal backdrop must be consumed without activating controls behind it.")
		quit(1)
		return

	# A scroll/drag gesture that starts on a button must never submit it.
	var drag_down := InputEventScreenTouch.new()
	drag_down.index = 74
	drag_down.pressed = true
	drag_down.position = create_position
	modal_host.call("handle_native_modal_touch", drag_down)
	var drag := InputEventScreenDrag.new()
	drag.index = 74
	drag.position = create_position + Vector2(35, 0)
	modal_host.call("handle_native_modal_touch", drag)
	var drag_up := InputEventScreenTouch.new()
	drag_up.index = 74
	drag_up.pressed = false
	drag_up.position = create_position
	modal_host.call("handle_native_modal_touch", drag_up)
	if press_counts["create"] != 1:
		push_error("Dragging from the Create button must not trigger a registration.")
		quit(1)
		return
	modal_host.queue_free()

	print("CITY_NAME_VALIDATION_OK: native modal Create/X touch routing, click-through blocking, drag suppression, free-form 1–15 character names and one-time onboarding")
	quit(0)
