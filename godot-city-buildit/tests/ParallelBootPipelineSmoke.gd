extends SceneTree

func _initialize() -> void:
	call_deferred("_run")

func _run() -> void:
	var launcher := FileAccess.get_file_as_string("res://web/launcher.html")
	var account := FileAccess.get_file_as_string("res://scripts/autoload/PlayerAccountManager.gd")
	var bootstrap := FileAccess.get_file_as_string("res://scripts/GameBootstrap.gd")
	var errors: Array[String] = []

	if launcher.is_empty() or account.is_empty() or bootstrap.is_empty():
		errors.append("Could not read all boot pipeline source files.")
	if not launcher.contains("requestEarlyGoogleSignIn") or not launcher.contains("mshin-play-trigger"):
		errors.append("The launcher must send an early authentication trigger from Play.")
	if not launcher.contains("mshin-play-trigger-ack") or not launcher.contains("window.__mshinPlayTriggerAcknowledged"):
		errors.append("The launcher must stop retrying after the iframe acknowledges the Play trigger.")
	if not account.contains("_on_launcher_play_trigger") or not account.contains("mshinPlayTriggerCallback"):
		errors.append("PlayerAccountManager must receive the top-level Play trigger.")
	var auth_request_index := account.find('_auth_url() + "/v1/auth/google"')
	var save_wait_index := account.find("if not await _wait_for_save_manager_ready()", auth_request_index)
	var profile_fetch_index := account.find("fetch_remote_profile()", save_wait_index)
	if auth_request_index < 0 or save_wait_index <= auth_request_index:
		errors.append("Google token verification must start before waiting for the local SaveManager.")
	if profile_fetch_index <= save_wait_index:
		errors.append("Private profile retrieval must remain after the guest-save readiness boundary.")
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
