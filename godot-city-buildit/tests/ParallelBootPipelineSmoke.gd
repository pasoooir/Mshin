extends SceneTree

func _initialize() -> void:
	call_deferred("_run")

func _run() -> void:
	var launcher := FileAccess.get_file_as_string("res://web/launcher.html")
	var shell := FileAccess.get_file_as_string("res://web/custom_game_shell.html")
	var account := FileAccess.get_file_as_string("res://scripts/autoload/PlayerAccountManager.gd")
	var bootstrap := FileAccess.get_file_as_string("res://scripts/GameBootstrap.gd")
	var errors: Array[String] = []

	if launcher.is_empty() or account.is_empty() or bootstrap.is_empty():
		errors.append("Could not read all boot pipeline source files.")
	var start_game_index := launcher.find("const startGame")
	var start_auth_call_index := launcher.find("beginStartupGoogleSignIn();", start_game_index)
	var nonce_flow_index := launcher.find("const beginStartupGoogleSignIn")
	var nonce_fetch_index := launcher.find("GOOGLE_AUTH_BASE_URL + '/v1/auth/nonce'", nonce_flow_index)
	if start_game_index < 0 or start_auth_call_index < start_game_index or nonce_fetch_index < nonce_flow_index:
		errors.append("The launcher must fetch the Cloudflare nonce directly from Play without waiting for Godot.")
	var launcher_auth_verify_index := launcher.find("GOOGLE_AUTH_BASE_URL + '/v1/auth/google'")
	var launcher_profile_fetch_index := launcher.find("GOOGLE_AUTH_BASE_URL + '/v1/profile'")
	var launcher_rewards_fetch_index := launcher.find("GOOGLE_AUTH_BASE_URL + '/v1/rewards/claim'")
	var boot_response_post_index := launcher.find("type: 'mshin-google-boot-auth-response'")
	if (
		launcher_auth_verify_index < 0
		or launcher_profile_fetch_index <= launcher_auth_verify_index
		or launcher_rewards_fetch_index <= launcher_profile_fetch_index
		or boot_response_post_index <= launcher_rewards_fetch_index
	):
		errors.append("The launcher must verify Google, prefetch the private profile and bounded reward state before handing off to Godot.")
	if not launcher.contains("mshin-google-boot-auth-response") or not launcher.contains("mshin-google-boot-auth-response-ack"):
		errors.append("The launcher must deliver the verified bootstrap payload with an acknowledged retry.")
	if not launcher.contains('id="startup-splash"') or not launcher.contains('src="./game/__GAME_BUILD__/Intro.jpg"'):
		errors.append("The top-level launcher must provide the original Intro.jpg splash while authenticated startup completes.")
	if not launcher.contains("startStartupSplash('Verifying Google account") or not launcher.contains("finishStartupSplash(true)"):
		errors.append("The startup splash must replace the Google chooser after credential selection and finish only after authentication.")
	if not launcher.contains("mshin-loading-progress") or not launcher.contains("Math.min(70, rawProgress)"):
		errors.append("The launcher splash must mirror the real Godot progress and reserve 100% for authenticated city readiness.")
	if not shell.contains("publishLoadingProgress") or not shell.contains("type: 'mshin-loading-progress'"):
		errors.append("The Godot WebGL shell must publish real loading progress through the authenticated parent bridge.")
	if launcher.contains("frame.contentDocument") or launcher.contains("gameDocument.createElement"):
		errors.append("The top-level launcher must not inspect or construct UI inside the Godot iframe.")
	if not account.contains("_on_launcher_boot_auth_response") or not account.contains("mshinGoogleBootAuthResponseCallback"):
		errors.append("PlayerAccountManager must accept the launcher credential independently of the first scene load.")
	var auth_request_index := account.find('_auth_url() + "/v1/auth/google"')
	var save_wait_index := account.find("if not await _wait_for_save_manager_ready()", auth_request_index)
	var profile_apply_index := account.find("fetch_remote_profile(prefetched_profile)", save_wait_index)
	if auth_request_index < 0 or save_wait_index <= auth_request_index:
		errors.append("The legacy Google verification path must retain its secure Worker exchange before local-save activation.")
	if profile_apply_index <= save_wait_index:
		errors.append("A prefetched private profile must only be applied after the guest-save readiness boundary.")
	if not account.contains("prefetched_auth_response") or not account.contains("prefetched_profile") or not account.contains("prefetched_rewards"):
		errors.append("PlayerAccountManager must accept and validate the launcher's preverified identity/profile/reward payload.")
	var sign_in_start := account.find("func sign_in_with_google_id_token")
	var sign_in_end := account.find("static func validate_city_name", sign_in_start)
	var sign_in_source := account.substr(sign_in_start, sign_in_end - sign_in_start)
	var profile_fetch_start := account.find("func fetch_remote_profile")
	var profile_fetch_end := account.find("func _read_local_game_state", profile_fetch_start)
	var profile_fetch_source := account.substr(profile_fetch_start, profile_fetch_end - profile_fetch_start)
	var profile_restore_start := account.find("func _restore_authenticated_profile_game_state")
	var profile_restore_end := account.find("func begin_google_sign_in", profile_restore_start)
	var profile_restore_source := account.substr(profile_restore_start, profile_restore_end - profile_restore_start)
	if sign_in_source.contains("await save_profile_now"):
		errors.append("The first playable frame must not wait for a player-profile snapshot upload.")
	if sign_in_source.contains("await claim_login_rewards"):
		errors.append("Login reward network latency must not block the first playable frame.")
	if not sign_in_source.contains("_apply_prefetched_login_rewards(prefetched_rewards)"):
		errors.append("Verified launcher-prefetched reward balances must be applied before the account city is revealed.")
	if not account.contains("call_deferred(\"_claim_login_rewards_background\", player_id)"):
		errors.append("A failed or unavailable reward prefetch must use a non-blocking fallback claim.")
	if profile_fetch_source.contains("await save_profile_now") or profile_restore_source.contains("await save_profile_now"):
		errors.append("Account-scoped local snapshots must be applied immediately and uploaded through the background save queue.")
	if not sign_in_source.contains("queue_profile_save(guest_snapshot)") or not profile_fetch_source.contains("queue_profile_save(existing_local_snapshot)"):
		errors.append("Guest/offline city migration must remain queued for durable background cloud synchronization.")
	var reward_start := account.find("func claim_login_rewards")
	var reward_end := account.find("func _activate_session", reward_start)
	var reward_source := account.substr(reward_start, reward_end - reward_start)
	if reward_source.contains("_write_local_game_state(game_state)"):
		errors.append("Reward synchronization must not overwrite the already-restored player city.")
	if not account.contains("profile_revision = maxi(profile_revision, int(response.body.get(\"revision\", profile_revision + 1)))"):
		errors.append("Concurrent profile saves must never move the player revision backwards.")
	if not bootstrap.contains("window.parent === window"):
		errors.append("Standalone WebGL acceptance must retain its direct-auth fallback.")
	var login_ready_index := launcher.find("if (request.type === 'mshin-login-ready')")
	var auth_message_index := launcher.find("if (request.type === 'mshin-authenticated')")
	var auth_state_guard_index := launcher.find("window.__mshinAuthenticated !== true", login_ready_index)
	var auth_state_set_index := launcher.find("window.__mshinAuthenticated = true", auth_message_index)
	if login_ready_index < 0 or auth_message_index < login_ready_index or auth_state_guard_index < login_ready_index or auth_state_set_index < auth_message_index:
		errors.append("A late world-ready message must not reopen the login overlay after authentication.")
	var auth_success_index := account.find("if success:")
	var world_gate_index := account.find("essential_world.world_geometry_ready", auth_success_index)
	var reveal_index := account.find("_notify_web_login_gate(true)", auth_success_index)
	if auth_success_index < 0 or world_gate_index < auth_success_index or reveal_index <= world_gate_index:
		errors.append("The authenticated city must remain hidden until essential world geometry is ready.")
	if not errors.is_empty():
		for error_text in errors:
			push_error("[ParallelBootPipelineSmoke] " + error_text)
		quit(1)
		return
	print("[ParallelBootPipelineSmoke] PASS")
	quit(0)
