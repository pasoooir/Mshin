extends SceneTree

func _initialize() -> void:
	call_deferred("_run")

func _run() -> void:
	var account = root.get_node_or_null("PlayerAccountManager")
	var save_manager = root.get_node_or_null("SaveManager")
	var audio = root.get_node_or_null("AudioManager")
	var haptics = root.get_node_or_null("HapticsManager")
	var graphics = root.get_node_or_null("GraphicsSettingsManager")
	if account == null or save_manager == null or audio == null or haptics == null or graphics == null:
		push_error("[PlayerAccountSmoke] Required autoload is missing.")
		quit(1)
		return
	var hud_source := FileAccess.get_file_as_string("res://scripts/ui/HUD.gd")
	if not hud_source.contains("call_deferred(\"_restart_after_account_sign_out\")") or not hud_source.contains("func _restart_after_account_sign_out()") or not hud_source.contains("get_tree().reload_current_scene()"):
		push_error("[PlayerAccountSmoke] Successful settings sign-out does not restart the game scene.")
		quit(1)
		return
	if not hud_source.contains("var logout_ok: bool = await PlayerAccountManager.logout()") or not hud_source.contains("if not logout_ok:"):
		push_error("[PlayerAccountSmoke] Sign-out must preserve the authenticated session when cloud save fails.")
		quit(1)
		return
	account._activate_session({"user_id": 990001, "access_token": "test-token-a"}, "admin")
	var path_a: String = save_manager.get_active_save_path()
	if str(audio.get("settings_path")) != "user://players/990001/audio_settings.cfg" or str(haptics.get("settings_path")) != "user://players/990001/haptics_settings.cfg" or str(graphics.get("settings_path")) != "user://players/990001/graphics_settings.cfg":
		push_error("[PlayerAccountSmoke] Player A preferences are not account-scoped.")
		quit(1)
		return
	if path_a != "user://players/990001/pasoo_city_buildit_save.json":
		push_error("[PlayerAccountSmoke] Player A save path is not isolated: " + path_a)
		quit(1)
		return
	account._activate_session({"user_id": 990002, "access_token": "test-token-b"}, "player2")
	var path_b: String = save_manager.get_active_save_path()
	if str(audio.get("settings_path")) != "user://players/990002/audio_settings.cfg" or str(haptics.get("settings_path")) != "user://players/990002/haptics_settings.cfg" or str(graphics.get("settings_path")) != "user://players/990002/graphics_settings.cfg":
		push_error("[PlayerAccountSmoke] Player B preferences reused another account.")
		quit(1)
		return
	if path_b != "user://players/990002/pasoo_city_buildit_save.json" or path_a == path_b:
		push_error("[PlayerAccountSmoke] Player B reused Player A save path.")
		quit(1)
		return

	# Use disposable test IDs to verify that city JSON snapshots do not bleed
	# across accounts when a user signs out and signs into another Google account.
	var city_a := {"game": {"city_name": "Alpha Test City", "level": 8}, "roads": [[1, 2, 1]]}
	var city_b := {"game": {"city_name": "Beta Test City", "level": 3}, "roads": [[9, 8, 2]]}
	if not account._write_local_game_state(city_b):
		push_error("[PlayerAccountSmoke] Could not write Player B test city.")
		quit(1)
		return
	account._activate_session({"user_id": 990001, "access_token": "test-token-a"}, "admin")
	if not account._write_local_game_state(city_a):
		push_error("[PlayerAccountSmoke] Could not write Player A test city.")
		quit(1)
		return
	account._activate_session({"user_id": 990002, "access_token": "test-token-b"}, "player2")
	var restored_b: Variant = account._read_local_game_state()
	if not restored_b is Dictionary or str(restored_b.get("game", {}).get("city_name", "")) != "Beta Test City" or int(restored_b.get("game", {}).get("level", 0)) != 3 or restored_b.get("roads", []).size() != 1:
		push_error("[PlayerAccountSmoke] Player B did not restore its own city snapshot: " + JSON.stringify(restored_b))
		quit(1)
		return
	account._activate_session({"user_id": 990001, "access_token": "test-token-a-returning"}, "admin")
	var restored_a: Variant = account._read_local_game_state()
	if not restored_a is Dictionary or str(restored_a.get("game", {}).get("city_name", "")) != "Alpha Test City" or int(restored_a.get("game", {}).get("level", 0)) != 8 or restored_a.get("roads", []).size() != 1:
		push_error("[PlayerAccountSmoke] Returning Player A did not restore its own city snapshot: " + JSON.stringify(restored_a))
		quit(1)
		return
	# Keep test runs repeatable and never touch the real provisioned player IDs.
	for test_id in [990001, 990002]:
		var test_path := "user://players/%d/pasoo_city_buildit_save.json" % test_id
		if FileAccess.file_exists(test_path):
			DirAccess.remove_absolute(ProjectSettings.globalize_path(test_path))
	# Exercise the session-scope reset independently; logout's network-save gate
	# is covered by the notification/settings smoke with explicit failure cases.
	account._clear_session_state()
	if str(audio.get("settings_path")) != "user://audio_settings.cfg" or str(haptics.get("settings_path")) != "user://haptics_settings.cfg" or str(graphics.get("settings_path")) != "user://graphics_settings.cfg":
		push_error("[PlayerAccountSmoke] Guest preference paths did not reset.")
		quit(1)
		return
	if save_manager.get_active_save_path() != "user://pasoo_city_buildit_save.json":
		push_error("[PlayerAccountSmoke] Guest fallback path changed unexpectedly.")
		quit(1)
		return
	var guest_snapshot := {
		"saved_at": "2026-12-19T12:00:00",
		"game": {"city_name": "Guest City", "level": 7},
		"roads": [[1, 2, 1]],
		"buildings": [{"type": "residential_1", "grid": [3, 4]}]
	}
	if not account.should_seed_guest_city(false, guest_snapshot):
		push_error("[PlayerAccountSmoke] A first-time Google profile did not qualify to inherit the saved guest city.")
		quit(1)
		return
	if account.should_seed_guest_city(false, guest_snapshot, false):
		push_error("[PlayerAccountSmoke] A later Google account could inherit the already-consumed guest city.")
		quit(1)
		return
	if account.should_seed_guest_city(true, guest_snapshot):
		push_error("[PlayerAccountSmoke] Guest city would overwrite an existing remote Google profile.")
		quit(1)
		return
	if account.should_seed_guest_city(false, null):
		push_error("[PlayerAccountSmoke] An invalid guest snapshot was accepted for first-login seeding.")
		quit(1)
		return
	# Empty profiles with no account-scoped local save require a clean starter city.
	if not account.should_initialize_clean_city(false, null):
		push_error("[PlayerAccountSmoke] An empty account profile did not request a clean starter city.")
		quit(1)
		return
	if account.should_initialize_clean_city(true, null):
		push_error("[PlayerAccountSmoke] A returning cloud profile was incorrectly treated as a new city.")
		quit(1)
		return
	if account.should_initialize_clean_city(false, guest_snapshot):
		push_error("[PlayerAccountSmoke] An existing account-local offline city would be discarded.")
		quit(1)
		return
	print("[PlayerAccountSmoke] PASS")
	quit(0)
