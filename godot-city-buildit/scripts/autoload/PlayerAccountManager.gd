extends Node

signal session_changed(player_id: int, authenticated: bool)
signal profile_loaded(player_id: int, revision: int)
signal profile_save_failed(reason: String)
signal authentication_feedback(message: String, success: bool)
signal profile_identity_changed
signal city_name_onboarding_required
signal city_name_registration_feedback(message: String, success: bool)
signal city_name_updated(city_name: String)

var player_id: int = 0
var is_admin: bool = false
var access_token: String = ""
var profile_revision: int = 0
var identity_label: String = ""
var google_avatar_url: String = ""
var google_display_name: String = ""
var city_name: String = ""
var city_name_registration_in_flight: bool = false
var last_city_name_error: String = ""
var _pending_game_state: Dictionary = {}
var _save_in_flight: bool = false
var _last_profile_save_ok: bool = true
var _google_pending_nonces: Dictionary = {}
var _google_callback: Variant
var _google_nonce_callback: Variant
var _pending_google_nonce_request_id: String = ""
var _pending_google_client_id: String = ""
var _pending_google_auto_select: bool = false
var _last_login_rewards: Dictionary = {}
var _remote_profile_has_game_state: bool = false
var _last_auth_error: String = ""
var _last_login_reward_error: String = ""
var _launcher_boot_auth_response_callback: Variant
var _handled_launcher_auth_request_ids: Dictionary = {}

func _ready() -> void:
	if not OS.has_feature("web"):
		return
	# The launcher owns the Play-time nonce, Google chooser, Cloudflare token
	# verification and private-profile prefetch. The iframe receives only the
	# Worker-verified identity/profile payload plus the in-memory Google token
	# needed for the existing account display-name/avatar extraction.
	_launcher_boot_auth_response_callback = JavaScriptBridge.create_callback(_on_launcher_boot_auth_response)
	var window := JavaScriptBridge.get_interface("window")
	window.set("mshinGoogleBootAuthResponseCallback", _launcher_boot_auth_response_callback)
	JavaScriptBridge.eval("console.info('[MshinStartupTrace] launcher_boot_auth_listener_ready');")
	JavaScriptBridge.eval("""
		(function () {
			if (window.__mshinGoogleBootAuthListenerInstalled) return;
			window.__mshinGoogleBootAuthListenerInstalled = true;
			window.addEventListener("message", function (event) {
				if (event.source !== window.parent || event.origin !== window.location.origin) return;
				if (!event.data || event.data.type !== "mshin-google-boot-auth-response") return;
				if (typeof window.mshinGoogleBootAuthResponseCallback === "function") {
					try {
						window.mshinGoogleBootAuthResponseCallback(
							event.data.requestId || "",
							event.data.nonce || "",
							event.data.authResponseJson || "",
							event.data.profileResponseJson || "",
							event.data.rewardsResponseJson || "",
							typeof event.data.credential === "string" ? event.data.credential : "",
							event.data.bootstrapError || "",
							event.data.rewardsError || ""
						);
						window.parent.postMessage({
							type: "mshin-google-boot-auth-response-ack",
							requestId: event.data.requestId || ""
						}, window.location.origin);
					} catch (error) {
						console.error("[MshinStartupTrace] launcher_boot_auth_callback_failed", error);
					}
				}
			});
		})();
	""")
	var auto_select_literal := "true" if should_auto_sign_in() else "false"
	JavaScriptBridge.eval(
		"window.parent.postMessage({type:'mshin-auth-preferences',autoSelect:%s}, window.location.origin);" % auto_select_literal
	)

func _on_launcher_boot_auth_response(args: Array) -> void:
	if args.size() < 8:
		return
	var request_id := str(args[0])
	var nonce := str(args[1])
	var auth_json := str(args[2])
	var profile_json := str(args[3])
	var rewards_json := str(args[4])
	var credential := str(args[5]) if args[5] is String else ""
	var bootstrap_error := str(args[6])
	var rewards_error := str(args[7])
	var nonce_regex := RegEx.new()
	nonce_regex.compile("^[A-Za-z0-9_-]{40,60}$")
	if request_id.is_empty() or nonce_regex.search(nonce) == null:
		return
	if _handled_launcher_auth_request_ids.has(request_id):
		return
	_handled_launcher_auth_request_ids[request_id] = true
	_google_pending_nonces[nonce] = false
	var auth_variant: Variant = JSON.parse_string(auth_json) if not auth_json.is_empty() else {}
	var profile_variant: Variant = JSON.parse_string(profile_json) if not profile_json.is_empty() else {}
	var rewards_variant: Variant = JSON.parse_string(rewards_json) if not rewards_json.is_empty() else {}
	if bootstrap_error.is_empty():
		if not auth_variant is Dictionary or not profile_variant is Dictionary:
			bootstrap_error = "invalid_bootstrap_response"
		elif int(auth_variant.get("user_id", 0)) < 1 or str(auth_variant.get("access_token", "")).is_empty():
			bootstrap_error = "invalid_verified_identity"
		elif int(profile_variant.get("user_id", 0)) != int(auth_variant.get("user_id", 0)):
			bootstrap_error = "profile_identity_mismatch"
	if rewards_error.is_empty() and not rewards_json.is_empty():
		if not rewards_variant is Dictionary:
			rewards_error = "invalid_login_rewards_response"
		else:
			var balances: Variant = rewards_variant.get("balances")
			if not balances is Dictionary or not balances.has("simoleons") or not balances.has("sim_cash"):
				rewards_error = "invalid_login_rewards_balances"
			elif int(rewards_variant.get("revision", -1)) < 0:
				rewards_error = "invalid_login_rewards_revision"
	var auth_body: Dictionary = auth_variant if auth_variant is Dictionary else {}
	var profile_body: Dictionary = profile_variant if profile_variant is Dictionary else {}
	var rewards_body: Dictionary = rewards_variant if rewards_variant is Dictionary and rewards_error.is_empty() else {}
	print("[MshinStartupTrace] launcher_boot_auth_received request_id=%s nonce_length=%d credential_present=%s verified_identity=%s profile_prefetched=%s rewards_prefetched=%s bootstrap_error=%s rewards_error=%s" % [
		request_id, nonce.length(), not credential.is_empty(), not auth_body.is_empty(), not profile_body.is_empty(), not rewards_body.is_empty(), bootstrap_error, rewards_error
	])
	call_deferred("_complete_google_sign_in", credential, nonce, auth_body, profile_body, rewards_body, bootstrap_error, rewards_error)

func _set_google_auto_sign_in(enabled: bool) -> void:
	var preferences := ConfigFile.new()
	preferences.load("user://account_session.cfg")
	preferences.set_value("account", "google_auto_sign_in", enabled)
	var error := preferences.save("user://account_session.cfg")
	if error != OK:
		push_warning("Could not save Google sign-in preference: %s" % error)

func should_auto_sign_in() -> bool:
	# Remember only the user's opt-in to Google's own silent account selection.
	# Never persist Google ID tokens or Mshin bearer credentials in browser storage.
	var preferences := ConfigFile.new()
	if preferences.load("user://account_session.cfg") != OK:
		return false
	return bool(preferences.get_value("account", "google_auto_sign_in", false))

func _has_completed_guest_city_migration() -> bool:
	var preferences := ConfigFile.new()
	if preferences.load("user://account_session.cfg") != OK:
		return false
	return bool(preferences.get_value("account", "guest_city_migration_completed", false))


func _mark_guest_city_migration_completed() -> void:
	var preferences := ConfigFile.new()
	preferences.load("user://account_session.cfg")
	preferences.set_value("account", "guest_city_migration_completed", true)
	var error := preferences.save("user://account_session.cfg")
	if error != OK:
		push_warning("Could not persist the one-time guest city migration marker: %s" % error)

func is_authenticated() -> bool:
	return player_id > 0 and not access_token.is_empty()

func has_completed_city_name_onboarding() -> bool:
	if not is_authenticated():
		return false
	var preferences := ConfigFile.new()
	if preferences.load(get_player_file_path("account_ui.cfg")) != OK:
		return false
	return bool(preferences.get_value("onboarding", "city_name_completed", false))

func should_prompt_for_city_name(profile_city_name: String, onboarding_completed: bool = false) -> bool:
	# A registered server-side name always wins. If the player explicitly skips
	# naming, keep that choice in this player's local account scope so the modal
	# does not block the next session on the same device.
	return profile_city_name.strip_edges().is_empty() and not onboarding_completed

func should_show_city_name_onboarding() -> bool:
	return is_authenticated() and should_prompt_for_city_name(city_name, has_completed_city_name_onboarding())

func mark_city_name_onboarding_completed() -> bool:
	if not is_authenticated():
		return false
	var preferences := ConfigFile.new()
	var preferences_path := get_player_file_path("account_ui.cfg")
	var preferences_directory := ProjectSettings.globalize_path(preferences_path.get_base_dir())
	if DirAccess.make_dir_recursive_absolute(preferences_directory) != OK and not DirAccess.dir_exists_absolute(preferences_directory):
		push_warning("Could not create the account UI preferences directory.")
		return false
	preferences.load(preferences_path)
	preferences.set_value("onboarding", "city_name_completed", true)
	var error := preferences.save(preferences_path)
	if error != OK:
		push_warning("Could not persist the one-time city-name onboarding marker: %s" % error)
		return false
	if OS.has_feature("web"):
		StartupProfiler.mark_playable({"platform": "web", "authenticated": true, "player_id": player_id, "city_name_onboarding_completed": true})
		JavaScriptBridge.eval("if (typeof window.mshinMarkPlayable === 'function') window.mshinMarkPlayable();")
	return true

func get_local_save_path() -> String:
	if not is_authenticated():
		return "user://pasoo_city_buildit_save.json"
	return "user://players/%d/pasoo_city_buildit_save.json" % player_id


static func should_prefer_local_profile_state(local_state: Variant, remote_state: Variant) -> bool:
	if not local_state is Dictionary:
		return false
	if not remote_state is Dictionary:
		return true
	var local_saved_at := str(local_state.get("saved_at", ""))
	var remote_saved_at := str(remote_state.get("saved_at", ""))
	if local_saved_at.is_empty():
		return false
	if remote_saved_at.is_empty():
		return true
	var local_timestamp := Time.get_unix_time_from_datetime_string(local_saved_at)
	var remote_timestamp := Time.get_unix_time_from_datetime_string(remote_saved_at)
	return local_timestamp > remote_timestamp

func should_seed_guest_city(remote_profile_has_game_state: bool, guest_state: Variant, guest_migration_available: bool = true) -> bool:
	return guest_migration_available and not remote_profile_has_game_state and guest_state is Dictionary

static func should_initialize_clean_city(profile_has_game_state: bool, local_state: Variant) -> bool:
	return not profile_has_game_state and not local_state is Dictionary

func get_player_file_path(file_name: String) -> String:
	if not is_authenticated():
		return "user://" + file_name
	return "user://players/%d/%s" % [player_id, file_name.get_file()]

func _api_base() -> String:
	return str(ProjectSettings.get_setting("mshin/account/api_base_url", "")).strip_edges().trim_suffix("/")

func _auth_url() -> String:
	return str(ProjectSettings.get_setting("mshin/account/auth_url", "")).strip_edges().trim_suffix("/")

func _request_json(url: String, method: int, headers: PackedStringArray = PackedStringArray(), payload: Dictionary = {}) -> Dictionary:
	if url.is_empty():
		return {"ok": false, "status": 0, "body": {}, "error": "endpoint_not_configured"}
	var request_node := HTTPRequest.new()
	# Settings modals pause gameplay while profile writes continue. The HTTP
	# request must therefore remain processable independently of the SceneTree pause.
	request_node.process_mode = Node.PROCESS_MODE_ALWAYS
	request_node.timeout = 15.0
	add_child(request_node)
	var request_headers := headers.duplicate()
	if method != HTTPClient.METHOD_GET:
		request_headers.append("Content-Type: application/json")
	var body := JSON.stringify(payload) if not payload.is_empty() else ""
	var endpoint_label := url.trim_prefix(_api_base()).trim_prefix(_auth_url())
	if endpoint_label == url:
		endpoint_label = url.get_file()
	var method_label: String = str(["GET", "HEAD", "POST", "PUT", "DELETE", "OPTIONS", "TRACE", "CONNECT", "PATCH"][clampi(method, 0, 8)])
	var request_started_ms := Time.get_ticks_msec()
	print("[MshinStartupTrace] request_start endpoint=%s method=%s" % [endpoint_label, method_label])
	var request_error := request_node.request(url, request_headers, method, body)
	if request_error != OK:
		request_node.queue_free()
		print("[MshinStartupTrace] request_start_failed endpoint=%s method=%s error=%d elapsed_ms=%d" % [endpoint_label, method_label, request_error, Time.get_ticks_msec() - request_started_ms])
		return {"ok": false, "status": 0, "body": {}, "error": "request_start_failed_%d" % request_error}
	var completed: Array = await request_node.request_completed
	request_node.queue_free()
	var response_code := int(completed[1])
	var response_bytes: PackedByteArray = completed[3]
	print("[MshinStartupTrace] request_complete endpoint=%s method=%s status=%d elapsed_ms=%d response_bytes=%d" % [endpoint_label, method_label, response_code, Time.get_ticks_msec() - request_started_ms, response_bytes.size()])
	var response_text := response_bytes.get_string_from_utf8()
	var parsed: Variant = JSON.parse_string(response_text) if not response_text.strip_edges().is_empty() else {}
	var response_body: Dictionary = parsed if parsed is Dictionary else {}
	var response_error := str(response_body.get("error", "empty_response" if response_text.strip_edges().is_empty() else "invalid_json_response"))
	return {
		"ok": response_code >= 200 and response_code < 300,
		"status": response_code,
		"body": response_body,
		"error": response_error
	}

func bootstrap() -> bool:
	# Synthetic identities exist only in the editor and only when explicitly enabled
	# by the developer's local environment. They are never a production login path.
	if not OS.has_feature("editor") or OS.get_environment("MSHIN_DEV_AUTH") != "1" or _api_base().is_empty():
		return false
	var identity := OS.get_environment("MSHIN_DEV_IDENTITY")
	if identity.is_empty():
		identity = "admin"
	var response := await _request_json(
		_api_base() + "/v1/dev/session",
		HTTPClient.METHOD_POST,
		PackedStringArray(),
		{"identity": identity}
	)
	if not response.ok:
		push_warning("Mshin development sign-in unavailable: " + response.error)
		return false
	_activate_session(response.body, identity)
	if not is_authenticated():
		return false
	await fetch_remote_profile()
	return true

func sign_in_with_google_id_token(
	id_token: String,
	nonce: String,
	prefetched_auth_response: Dictionary = {},
	prefetched_profile: Dictionary = {},
	prefetched_rewards: Dictionary = {},
	rewards_error: String = ""
) -> bool:
	_last_auth_error = ""
	_last_login_reward_error = ""
	_last_login_rewards.clear()
	if id_token.is_empty() or nonce.is_empty() or _auth_url().is_empty():
		_last_auth_error = "Google sign-in is not configured. Please retry from Settings."
		return false
	# Do not let a second Google identity attach to an already active Mayor.
	# The launcher may prefetch the Worker-verified identity and private profile
	# while the world boots, but neither is activated/applied until the guest
	# city has been safely snapshotted below.
	if is_authenticated():
		_last_auth_error = "Sign out of the current Mayor before switching Google accounts."
		return false
	var response: Dictionary
	if prefetched_auth_response.is_empty():
		StartupProfiler.begin_stage("auth.google_token_verification")
		response = await _request_json(
			_auth_url() + "/v1/auth/google",
			HTTPClient.METHOD_POST,
			PackedStringArray(),
			{"id_token": id_token, "nonce": nonce}
		)
		StartupProfiler.end_stage("auth.google_token_verification", {
			"success": response.ok,
			"status": int(response.get("status", 0))
		})
	else:
		# The top-level launcher performed this same nonce-bound Cloudflare
		# exchange while Godot was still importing/constructing the world.
		# The signed Worker token is still required for every profile operation.
		response = {"ok": true, "status": 200, "body": prefetched_auth_response, "error": ""}
	if not response.ok:
		_last_auth_error = "Google authentication failed: " + response.error
		push_warning(_last_auth_error)
		return false
	# Keep the verified response in memory only. Wait for the local guest save
	# to finish before activating the account-scoped path or applying its
	# already-prefetched profile data.
	StartupProfiler.begin_stage("auth.wait_guest_save_ready")
	if not await _wait_for_save_manager_ready():
		StartupProfiler.end_stage("auth.wait_guest_save_ready", {"ready": false})
		_last_auth_error = "The city save system did not become ready in time. Your guest city remains unchanged; retry Google sign-in."
		return false
	StartupProfiler.end_stage("auth.wait_guest_save_ready", {"ready": true})
	if is_authenticated():
		_last_auth_error = "Another Mayor session became active. Sign out before switching Google accounts."
		return false
	# Preserve the guest city before switching the active save path to a Mayor ID.
	if not SaveManager.save_game(false):
		_last_auth_error = "Your current city could not be saved before Google sign-in."
		return false
	# Capture the guest city before activating the Google player scope. The first
	# cloud profile is intentionally empty, so without this snapshot a new Mayor
	# would start with a blank city instead of inheriting the city they just built.
	var guest_save_path := SaveManager.get_active_save_path()
	var guest_snapshot: Variant = null
	if FileAccess.file_exists(guest_save_path):
		guest_snapshot = JSON.parse_string(FileAccess.get_file_as_string(guest_save_path))
	if not guest_snapshot is Dictionary:
		_last_auth_error = "Your guest city snapshot could not be read safely. Google sign-in was cancelled to protect your city."
		return false
	_activate_session(response.body, "Google player")
	if not is_authenticated():
		_last_auth_error = "Mshin could not create a player session from the Google response."
		return false
	var profile_stage := "auth.private_profile_apply" if not prefetched_profile.is_empty() else "auth.private_profile_fetch"
	StartupProfiler.begin_stage(profile_stage)
	if not await fetch_remote_profile(prefetched_profile):
		StartupProfiler.end_stage(profile_stage, {
			"success": false,
			"prefetched": not prefetched_profile.is_empty(),
			"player_id": player_id,
			"revision": profile_revision
		})
		_last_auth_error = "Google was verified, but the private player JSON profile could not be created or loaded. Check Cloudflare/GitHub storage and retry."
		_clear_failed_session()
		return false
	StartupProfiler.end_stage(profile_stage, {
		"success": true,
		"prefetched": not prefetched_profile.is_empty(),
		"player_id": player_id,
		"revision": profile_revision
	})
	if should_seed_guest_city(_remote_profile_has_game_state, guest_snapshot, not _has_completed_guest_city_migration()):
		if not _write_local_game_state(guest_snapshot):
			_last_auth_error = "Your new Google profile could not safely receive the guest city. The original guest save has been preserved."
			_clear_failed_session()
			return false
		# The account-scoped local snapshot is durable. Upload it in the
		# background so cloud latency cannot hold the first interactive frame.
		queue_profile_save(guest_snapshot)
		_remote_profile_has_game_state = true
	if not await _restore_authenticated_profile_game_state():
		_last_auth_error = "The saved city for this Google account could not be restored. Your guest city has been preserved."
		_clear_failed_session()
		return false
	StartupProfiler.begin_stage("blackworld.after_authenticated_profile_restore")
	var audit_scene := get_tree().current_scene
	var audit_world := audit_scene.get_node_or_null("World") if is_instance_valid(audit_scene) else null
	var audit_presentation := audit_world.get_node_or_null("WorldPresentation") if is_instance_valid(audit_world) else null
	var audit_camera := audit_scene.get_viewport().get_camera_3d() if is_instance_valid(audit_scene) else null
	var audit_world_environment := audit_presentation.get_node_or_null("WorldEnvironment") as WorldEnvironment if is_instance_valid(audit_presentation) else null
	var audit_environment := audit_world_environment.environment if is_instance_valid(audit_world_environment) else null
	var audit_viewport_environment := audit_scene.get_viewport().world_3d.environment if is_instance_valid(audit_scene) and audit_scene.get_viewport().world_3d != null else null
	var audit_key_light := audit_world.get_node_or_null("DirectionalLight3D") as DirectionalLight3D if is_instance_valid(audit_world) else null
	var audit_terrain := audit_presentation.get_node_or_null("NaturalTerrain") as MeshInstance3D if is_instance_valid(audit_presentation) else null
	var audit_terrain_material := audit_terrain.material_override if is_instance_valid(audit_terrain) else null
	var audit_road_system := audit_world.get_node_or_null("RoadSystem") if is_instance_valid(audit_world) else null
	StartupProfiler.end_stage("blackworld.after_authenticated_profile_restore", {
		"player_id": player_id,
		"camera": {
			"current": audit_camera.current if is_instance_valid(audit_camera) else false,
			"position": audit_camera.global_position if is_instance_valid(audit_camera) else Vector3.ZERO,
			"forward": -audit_camera.global_transform.basis.z if is_instance_valid(audit_camera) else Vector3.ZERO,
			"cull_mask": audit_camera.cull_mask if is_instance_valid(audit_camera) else 0,
			"camera_environment_override": is_instance_valid(audit_camera) and is_instance_valid(audit_camera.environment),
			"rig_position": audit_scene.get_node("CameraRig").global_position if is_instance_valid(audit_scene) and audit_scene.has_node("CameraRig") else Vector3.ZERO,
			"zoom": float(audit_scene.get_node("CameraRig").get("current_zoom")) if is_instance_valid(audit_scene) and audit_scene.has_node("CameraRig") else 0.0
		},
		"environment": {
			"valid": is_instance_valid(audit_environment),
			"viewport_environment_matches": is_instance_valid(audit_environment) and audit_environment == audit_viewport_environment,
			"viewport_environment_valid": is_instance_valid(audit_viewport_environment),
			"background_mode": audit_environment.background_mode if is_instance_valid(audit_environment) else -1,
			"ambient_source": audit_environment.ambient_light_source if is_instance_valid(audit_environment) else -1,
			"ambient_energy": audit_environment.ambient_light_energy if is_instance_valid(audit_environment) else 0.0,
			"ambient_color": audit_environment.ambient_light_color if is_instance_valid(audit_environment) else Color.BLACK,
			"sky_valid": is_instance_valid(audit_environment.sky) if is_instance_valid(audit_environment) else false,
			"sky_top": (audit_environment.sky.sky_material as ProceduralSkyMaterial).sky_top_color if is_instance_valid(audit_environment) and is_instance_valid(audit_environment.sky) and audit_environment.sky.sky_material is ProceduralSkyMaterial else Color.BLACK,
			"sky_horizon": (audit_environment.sky.sky_material as ProceduralSkyMaterial).sky_horizon_color if is_instance_valid(audit_environment) and is_instance_valid(audit_environment.sky) and audit_environment.sky.sky_material is ProceduralSkyMaterial else Color.BLACK
		},
		"key_light": {
			"valid": is_instance_valid(audit_key_light),
			"visible": audit_key_light.is_visible_in_tree() if is_instance_valid(audit_key_light) else false,
			"energy": audit_key_light.light_energy if is_instance_valid(audit_key_light) else 0.0,
			"shadow_enabled": audit_key_light.shadow_enabled if is_instance_valid(audit_key_light) else false
		},
		"terrain": {
			"valid": is_instance_valid(audit_terrain),
			"visible": audit_terrain.is_visible_in_tree() if is_instance_valid(audit_terrain) else false,
			"layers": audit_terrain.layers if is_instance_valid(audit_terrain) else 0,
			"surface_count": audit_terrain.mesh.get_surface_count() if is_instance_valid(audit_terrain) and is_instance_valid(audit_terrain.mesh) else 0,
			"material_class": audit_terrain_material.get_class() if is_instance_valid(audit_terrain_material) else "none",
			"snow_coverage": audit_terrain_material.get_shader_parameter("snow_coverage") if audit_terrain_material is ShaderMaterial else -1.0,
			"wetness": audit_terrain_material.get_shader_parameter("wetness") if audit_terrain_material is ShaderMaterial else -1.0
		},
		"city": {
			"roads": audit_road_system.roads.size() if is_instance_valid(audit_road_system) else 0,
			"buildings": BuildManager.buildings.size(),
			"world_presentation_visible": audit_presentation.is_visible_in_tree() if is_instance_valid(audit_presentation) else false
		}
	})
	# The shared guest city is a one-time migration source, never a template that
	# every later Google account on this browser can inherit.
	_mark_guest_city_migration_completed()
	if not prefetched_rewards.is_empty():
		_apply_prefetched_login_rewards(prefetched_rewards)
	elif not rewards_error.is_empty():
		_last_login_reward_error = rewards_error
	return true

static func validate_city_name(value: String) -> String:
	var normalized := value.strip_edges().replace("\t", " ")
	while normalized.contains("  "):
		normalized = normalized.replace("  ", " ")
	var length := normalized.length()
	if length < 1:
		return "Enter a city name."
	if length > 15:
		return "City name can contain up to 15 characters."
	return ""

func register_city_name(value: String) -> bool:
	last_city_name_error = ""
	if not is_authenticated():
		last_city_name_error = "Sign in with Google before saving your city name."
		return false
	if city_name_registration_in_flight:
		last_city_name_error = "A city-name save is already in progress. Please wait."
		return false
	var normalized := value.strip_edges().replace("\t", " ")
	while normalized.contains("  "):
		normalized = normalized.replace("  ", " ")
	var validation_error := validate_city_name(normalized)
	if not validation_error.is_empty():
		last_city_name_error = validation_error
		city_name_registration_feedback.emit(validation_error, false)
		return false
	var api_base := _api_base()
	if api_base.is_empty():
		last_city_name_error = "City name service is temporarily unavailable. Please try again."
		city_name_registration_feedback.emit(last_city_name_error, false)
		return false
	city_name_registration_in_flight = true
	var headers := PackedStringArray(["Authorization: Bearer " + access_token])
	var response := await _request_json(api_base + "/v1/city/name", HTTPClient.METHOD_POST, headers, {"city_name": normalized})
	city_name_registration_in_flight = false
	if not response.ok:
		var message := "Could not save your city name. Check your connection and try again."
		match int(response.status):
			400:
				message = "City name must contain 1–15 characters."
			409:
				message = "That city name is already taken. Choose another name."
			_:
				message = "City name service is temporarily unavailable. Please try again."
		last_city_name_error = message
		city_name_registration_feedback.emit(message, false)
		return false
	city_name = str(response.body.get("city_name", normalized))
	profile_revision = maxi(profile_revision, int(response.body.get("revision", profile_revision)))
	city_name_updated.emit(city_name)
	city_name_registration_feedback.emit("Your city, %s, is ready." % city_name, true)
	if OS.has_feature("web"):
		StartupProfiler.mark_playable({"platform": "web", "authenticated": true, "player_id": player_id, "city_name_saved": true})
		JavaScriptBridge.eval("if (typeof window.mshinMarkPlayable === 'function') window.mshinMarkPlayable();")
	return true

func _apply_prefetched_login_rewards(rewards: Dictionary) -> void:
	var balances: Dictionary = rewards.get("balances", {})
	if balances.has("simoleons"):
		EconomyManager.simoleons = maxi(0, int(balances.simoleons))
	if balances.has("sim_cash"):
		EconomyManager.sim_cash = maxi(0, int(balances.sim_cash))
	EconomyManager.simoleons_changed.emit(EconomyManager.simoleons)
	EconomyManager.sim_cash_changed.emit(EconomyManager.sim_cash)
	profile_revision = maxi(profile_revision, int(rewards.get("revision", profile_revision)))
	_last_login_rewards = rewards.duplicate(true)
	_last_login_reward_error = ""
	# Persist the updated wallet into the account-scoped local city before the
	# authenticated view is revealed; cloud upload remains queued asynchronously.
	if has_node("/root/SaveManager") and SaveManager.persistence_ready:
		SaveManager.save_game()

func _claim_login_rewards_background(expected_player_id: int) -> void:
	if not is_authenticated() or player_id != expected_player_id:
		return
	var result := await claim_login_rewards(expected_player_id)
	if not bool(result.get("ok", false)) and player_id == expected_player_id:
		_last_login_reward_error = str(result.get("error", "reward_sync_unavailable"))

func claim_login_rewards(expected_player_id: int = -1) -> Dictionary:
	if not is_authenticated() or _api_base().is_empty():
		return {"ok": false, "error": "sign_in_required"}
	var claiming_player_id := player_id
	if expected_player_id > 0 and expected_player_id != claiming_player_id:
		return {"ok": false, "error": "session_changed"}
	var starting_simoleons := EconomyManager.simoleons
	var starting_sim_cash := EconomyManager.sim_cash
	var headers := PackedStringArray(["Authorization: Bearer " + access_token])
	var response := await _request_json(_api_base() + "/v1/rewards/claim", HTTPClient.METHOD_POST, headers, {})
	if not response.ok:
		push_warning("Could not claim login rewards: " + response.error)
		return {"ok": false, "error": response.error}
	if not is_authenticated() or player_id != claiming_player_id:
		return {"ok": false, "error": "session_changed"}
	profile_revision = maxi(profile_revision, int(response.body.get("revision", profile_revision)))
	_last_login_rewards = response.body.duplicate(true)
	var balances: Dictionary = response.body.get("balances", {})
	var simoleons_delta := int(balances.get("simoleons", starting_simoleons)) - starting_simoleons
	var sim_cash_delta := int(balances.get("sim_cash", starting_sim_cash)) - starting_sim_cash
	EconomyManager.simoleons = maxi(0, EconomyManager.simoleons + simoleons_delta)
	EconomyManager.sim_cash = maxi(0, EconomyManager.sim_cash + sim_cash_delta)
	EconomyManager.simoleons_changed.emit(EconomyManager.simoleons)
	EconomyManager.sim_cash_changed.emit(EconomyManager.sim_cash)
	if has_node("/root/SaveManager") and SaveManager.persistence_ready:
		SaveManager.save_game()
	return response.body

func _activate_session(data: Dictionary, label: String) -> void:
	var new_id := int(data.get("user_id", 0))
	var new_token := str(data.get("access_token", ""))
	if new_id < 1 or new_token.is_empty():
		return
	if player_id != new_id:
		profile_revision = 0
		_pending_game_state.clear()
	player_id = new_id
	access_token = new_token
	is_admin = data.get("is_admin", false) == true and str(data.get("role", "")) == "admin"
	identity_label = label
	_apply_player_scope()
	session_changed.emit(player_id, true)

func _apply_player_scope() -> void:
	if has_node("/root/AudioManager"):
		AudioManager.set_player_scope(get_player_file_path("audio_settings.cfg"))
	if has_node("/root/HapticsManager"):
		HapticsManager.set_player_scope(get_player_file_path("haptics_settings.cfg"))
	if has_node("/root/GraphicsSettingsManager"):
		GraphicsSettingsManager.set_player_scope(get_player_file_path("graphics_settings.cfg"))
	var scene = get_tree().current_scene
	if scene != null:
		var tutorial = scene.get_node_or_null("TutorialGuide")
		if tutorial != null and tutorial.has_method("set_player_scope"):
			tutorial.set_player_scope(get_player_file_path("tutorial_progress.cfg"))

func fetch_remote_profile(prefetched_profile: Dictionary = {}) -> bool:
	_remote_profile_has_game_state = false
	if not is_authenticated() or _api_base().is_empty():
		return false
	var data: Dictionary
	if prefetched_profile.is_empty():
		var headers := PackedStringArray(["Authorization: Bearer " + access_token])
		var response := await _request_json(_api_base() + "/v1/profile", HTTPClient.METHOD_GET, headers)
		if not response.ok:
			push_warning("Could not restore online player profile: " + response.error)
			return false
		data = response.body
	else:
		# The Worker profile GET is safe to prefetch: it only reads/initializes
		# the player-scoped JSON. Guest save snapshotting still happens before
		# this data is activated or any game-state migration is written.
		data = prefetched_profile
	if int(data.get("user_id", 0)) != player_id:
		push_error("Profile service returned a mismatched player id.")
		return false
	profile_revision = maxi(0, int(data.get("revision", 0)))
	city_name = str(data.get("city_name", "")).strip_edges()
	var game_state: Variant = data.get("game_state")
	var local_state: Variant = _read_local_game_state()
	if game_state is Dictionary:
		if should_prefer_local_profile_state(local_state, game_state):
			# Preserve a newer offline snapshot instead of replacing it with an
			# older cloud revision; sync it before exposing the restored session.
			var newer_local_snapshot: Dictionary = local_state
			_remote_profile_has_game_state = true
			# Preserve the newer account-scoped local city immediately; cloud sync
			# runs through the coalescing background save queue.
			queue_profile_save(newer_local_snapshot)
		else:
			if not _write_local_game_state(game_state):
				push_error("Could not write the authenticated remote profile to its player-scoped local JSON save.")
				return false
			_remote_profile_has_game_state = true
	elif local_state is Dictionary:
		# The cloud profile may have been initialized before a previous offline
		# session could upload its first save. Keep and sync that local snapshot.
		var existing_local_snapshot: Dictionary = local_state
		_remote_profile_has_game_state = true
		# Keep the existing local account snapshot authoritative and upload it
		# asynchronously after the account is revealed.
		queue_profile_save(existing_local_snapshot)
	elif player_id == 100001 and OS.get_environment("MSHIN_MIGRATE_LEGACY_SAVE") == "1":
		_migrate_legacy_admin_save()
	profile_loaded.emit(player_id, profile_revision)
	return true

func _read_local_game_state() -> Variant:
	var save_path := get_local_save_path()
	if not FileAccess.file_exists(save_path):
		return null
	var parsed: Variant = JSON.parse_string(FileAccess.get_file_as_string(save_path))
	return parsed if parsed is Dictionary else null


func _write_local_game_state(game_state: Dictionary) -> bool:
	var file_path := get_local_save_path()
	var directory := file_path.get_base_dir()
	var absolute_directory := ProjectSettings.globalize_path(directory)
	if DirAccess.make_dir_recursive_absolute(absolute_directory) != OK and not DirAccess.dir_exists_absolute(absolute_directory):
		return false
	var file := FileAccess.open(file_path, FileAccess.WRITE)
	if file == null:
		return false
	file.store_string(JSON.stringify(game_state))
	file.close()
	return true

func _migrate_legacy_admin_save() -> void:
	var legacy_path := "user://pasoo_city_buildit_save.json"
	if not FileAccess.file_exists(legacy_path) or FileAccess.file_exists(get_local_save_path()):
		return
	var parsed: Variant = JSON.parse_string(FileAccess.get_file_as_string(legacy_path))
	if parsed is Dictionary and _write_local_game_state(parsed):
		queue_profile_save(parsed)
		print("[PlayerAccountManager] Migrated legacy local city save into development admin profile.")

func queue_profile_save(game_state: Dictionary) -> void:
	if not is_authenticated():
		return
	_pending_game_state = game_state.duplicate(true)
	if not _save_in_flight:
		call_deferred("_flush_pending_save")


func save_profile_now(game_state: Dictionary) -> bool:
	if not is_authenticated() or _api_base().is_empty():
		return false
	_pending_game_state = game_state.duplicate(true)
	while _save_in_flight:
		await get_tree().process_frame
	if not _pending_game_state.is_empty():
		await _flush_pending_save()
	return _last_profile_save_ok and _pending_game_state.is_empty()

func _flush_pending_save() -> void:
	if _save_in_flight or not is_authenticated():
		return
	_save_in_flight = true
	_last_profile_save_ok = true
	var revision_conflict_retries := 0
	while not _pending_game_state.is_empty() and is_authenticated():
		var snapshot := _pending_game_state.duplicate(true)
		_pending_game_state.clear()
		var headers := PackedStringArray(["Authorization: Bearer " + access_token])
		var response := await _request_json(
			_api_base() + "/v1/profile",
			HTTPClient.METHOD_PUT,
			headers,
			{"expected_revision": profile_revision, "game_state": snapshot}
		)
		if response.ok:
			profile_revision = maxi(profile_revision, int(response.body.get("revision", profile_revision + 1)))
			revision_conflict_retries = 0
		elif int(response.status) == 409:
			# A marketplace transaction or another save may have advanced the
			# profile while this snapshot was in flight. Refresh the revision and
			# preserve the server-owned wallet/warehouse before retrying the save.
			var latest := await _request_json(_api_base() + "/v1/profile", HTTPClient.METHOD_GET, headers)
			var latest_game_state: Variant = latest.body.get("game_state") if latest.ok else null
			if latest.ok and (latest_game_state == null or latest_game_state is Dictionary):
				profile_revision = maxi(0, int(latest.body.get("revision", profile_revision)))
				var server_state: Dictionary = latest_game_state if latest_game_state is Dictionary else {}
				var server_economy: Variant = server_state.get("economy", {})
				var merged_economy: Dictionary = snapshot.get("economy", {}).duplicate(true)
				if server_economy is Dictionary:
					if server_economy.has("simoleons"):
						merged_economy["simoleons"] = server_economy.simoleons
					if server_economy.has("sim_cash"):
						merged_economy["sim_cash"] = server_economy.sim_cash
				snapshot["economy"] = merged_economy
				if server_state.get("storage", {}) is Dictionary:
					snapshot["storage"] = server_state.storage.duplicate(true)
				_pending_game_state = snapshot
				revision_conflict_retries += 1
				if revision_conflict_retries <= 3:
					continue
			if _pending_game_state.is_empty():
				_pending_game_state = snapshot
			profile_save_failed.emit("revision_conflict")
			push_warning("Online save conflicted with a newer profile; latest wallet and inventory were preserved.")
			break
		else:
			_last_profile_save_ok = false
			if _pending_game_state.is_empty():
				_pending_game_state = snapshot
			profile_save_failed.emit(response.error)
			push_warning("Online save was not accepted; local account save remains available: " + response.error)
			break
	_save_in_flight = false

func logout() -> bool:
	var cloud_sync_ok := true
	if is_authenticated():
		if not has_node("/root/SaveManager") or not SaveManager.persistence_ready:
			authentication_feedback.emit("Your city save system is not ready. You are still signed in; retry sign-out when the city is ready.", false)
			return false
		if SaveManager.save_game(false):
			var current_state: Variant = JSON.parse_string(FileAccess.get_file_as_string(SaveManager.get_active_save_path()))
			if current_state is Dictionary:
				var current_snapshot: Dictionary = current_state
				cloud_sync_ok = await save_profile_now(current_snapshot)
			else:
				cloud_sync_ok = false
		else:
			cloud_sync_ok = false
	if not cloud_sync_ok:
		authentication_feedback.emit("Cloud sync failed. You are still signed in and your local account save is safe; retry sign-out when the connection is restored.", false)
		return false
	_set_google_auto_sign_in(false)
	_google_pending_nonces.clear()
	_clear_session_state()
	if has_node("/root/SaveManager") and SaveManager.persistence_ready and get_tree().current_scene != null:
		# Return to the guest save instead of leaving another Mayor's city in memory.
		SaveManager.load_game()
	return true


func _clear_session_state() -> void:
	google_avatar_url = ""
	google_display_name = ""
	player_id = 0
	access_token = ""
	is_admin = false
	profile_revision = 0
	identity_label = ""
	_pending_game_state.clear()
	_last_login_rewards.clear()
	_remote_profile_has_game_state = false
	_apply_player_scope()
	session_changed.emit(0, false)
	profile_identity_changed.emit()


func _clear_failed_session() -> void:
	_clear_session_state()
	if has_node("/root/SaveManager") and SaveManager.persistence_ready and get_tree().current_scene != null:
		SaveManager.load_game()


func _wait_for_save_manager_ready() -> bool:
	if not has_node("/root/SaveManager"):
		return false
	# Resource/world startup can legitimately exceed a few seconds on mobile.
	# Use a bounded wall-clock deadline rather than a fragile 180-frame cutoff.
	var deadline_msec := Time.get_ticks_msec() + 30000
	while not SaveManager.persistence_ready and Time.get_ticks_msec() < deadline_msec:
		await get_tree().process_frame
	return SaveManager.persistence_ready


func _restore_authenticated_profile_game_state() -> bool:
	if not has_node("/root/SaveManager") or not SaveManager.persistence_ready or get_tree().current_scene == null:
		return false
	var local_snapshot: Variant = _read_local_game_state()
	if should_initialize_clean_city(_remote_profile_has_game_state, local_snapshot):
		# A genuinely new account must receive a clean starter city. Leaving the
		# previous account's live scene untouched would visually leak its homes
		# and roads into this identity even though the JSON paths are isolated.
		if not SaveManager.reset_to_new_player_city():
			return false
		if not SaveManager.save_game(false):
			push_error("Could not persist the clean starter city for the new player.")
			return false
		var starter_snapshot: Variant = _read_local_game_state()
		if not starter_snapshot is Dictionary:
			push_error("Could not initialize the new player's private city profile.")
			return false
		queue_profile_save(starter_snapshot)
		_remote_profile_has_game_state = true
		return true
	if not _remote_profile_has_game_state and local_snapshot is Dictionary:
		# Recover an account-scoped offline snapshot if it appeared after profile fetch.
		queue_profile_save(local_snapshot)
		_remote_profile_has_game_state = true
	# fetch_remote_profile wrote this account's remote game_state to the active
	# player-specific path. Load it before the post-login autosave can run.
	return SaveManager.load_game()


func begin_google_sign_in(auto_select: bool = false) -> bool:
	if not OS.has_feature("web"):
		if not auto_select:
			authentication_feedback.emit("Google sign-in is available in the web version.", false)
		return false
	var client_id := str(ProjectSettings.get_setting("mshin/account/google_client_id", "")).strip_edges()
	if client_id.is_empty() or not client_id.ends_with(".apps.googleusercontent.com"):
		if not auto_select:
			authentication_feedback.emit("Google sign-in is not configured yet.", false)
		return false
	call_deferred("_request_google_nonce_and_launch", client_id, auto_select)
	return true

func _request_google_nonce_and_launch(client_id: String, auto_select: bool = false) -> void:
	if _auth_url().is_empty():
		if StartupProfiler.is_stage_active("auth.play_to_nonce_ready"):
			StartupProfiler.end_stage("auth.play_to_nonce_ready", {"nonce_ready": false, "reason": "auth_endpoint_not_configured"})
		_notify_web_login_unavailable("auth_endpoint_not_configured")
		return
	# Fetch the one-time challenge in the top-level launcher, which also owns
	# Google Identity Services. This avoids WebView-specific failures in
	# Godot's cross-origin HTTPRequest bridge.
	_pending_google_nonce_request_id = "%d_%d" % [Time.get_ticks_usec(), randi()]
	var nonce_request_id := _pending_google_nonce_request_id
	print("[MshinStartupTrace] auth_nonce_bridge_start")
	get_tree().create_timer(18.0).timeout.connect(func():
		if _pending_google_nonce_request_id == nonce_request_id:
			_pending_google_nonce_request_id = ""
			if StartupProfiler.is_stage_active("auth.play_to_nonce_ready"):
				StartupProfiler.end_stage("auth.play_to_nonce_ready", {"nonce_ready": false, "reason": "timeout"})
			print("[MshinStartupTrace] auth_nonce_bridge_timeout elapsed_ms=18000")
			_notify_web_login_unavailable("nonce_bridge_timeout")
			if not _pending_google_auto_select:
				authentication_feedback.emit("Secure sign-in timed out. Check your connection and retry.", false)
	)
	_pending_google_client_id = client_id
	_pending_google_auto_select = auto_select
	_google_nonce_callback = JavaScriptBridge.create_callback(_on_google_nonce_response)
	var window := JavaScriptBridge.get_interface("window")
	window.set("mshinGoogleNonceCallback", _google_nonce_callback)
	var request_id_js := JSON.stringify(_pending_google_nonce_request_id)
	var script := """
	(function () {
		const requestId = %s;
		const receiveNonce = function (event) {
			if (event.source !== window.parent || event.origin !== window.location.origin) return;
			const data = event.data;
			if (!data || data.type !== "mshin-google-nonce-response" || data.requestId !== requestId) return;
			window.removeEventListener("message", receiveNonce);
			window.mshinGoogleNonceCallback(data.nonce || null, data.error || null, requestId);
		};
		window.addEventListener("message", receiveNonce);
		window.parent.postMessage({ type: "mshin-google-nonce-request", requestId: requestId }, window.location.origin);
	})();
	""" % request_id_js
	JavaScriptBridge.eval(script)


func _on_google_nonce_response(args: Array) -> void:
	var nonce := str(args[0]) if args.size() > 0 and args[0] != null else ""
	var error := str(args[1]) if args.size() > 1 and args[1] != null else "nonce_response_empty"
	var request_id := str(args[2]) if args.size() > 2 else ""
	if request_id.is_empty() or request_id != _pending_google_nonce_request_id:
		return
	_pending_google_nonce_request_id = ""
	if nonce.length() < 32 or nonce.length() > 128:
		if StartupProfiler.is_stage_active("auth.play_to_nonce_ready"):
			StartupProfiler.end_stage("auth.play_to_nonce_ready", {"nonce_ready": false, "reason": error})
		print("[MshinStartupTrace] auth_nonce_bridge_failed reason=%s" % error)
		push_warning("Secure Google sign-in challenge failed: " + error)
		_notify_web_login_unavailable(error)
		if not _pending_google_auto_select:
			authentication_feedback.emit("Could not start secure Google sign-in. Please retry.", false)
		return
	print("[MshinStartupTrace] auth_nonce_bridge_complete")
	if StartupProfiler.is_stage_active("auth.play_to_nonce_ready"):
		StartupProfiler.end_stage("auth.play_to_nonce_ready", {"nonce_ready": true})
	var request_nonce := nonce
	var client_id := _pending_google_client_id
	var auto_select := _pending_google_auto_select
	_launch_google_sign_in_with_nonce(client_id, request_nonce, auto_select)


func _launch_google_sign_in_with_nonce(client_id: String, request_nonce: String, auto_select: bool) -> void:
	_google_pending_nonces[request_nonce] = auto_select
	_google_callback = JavaScriptBridge.create_callback(_on_google_credential)
	var window := JavaScriptBridge.get_interface("window")
	window.set("mshinGoogleCredentialCallback", _google_callback)
	var client_id_js := JSON.stringify(client_id)
	var nonce_js := JSON.stringify(request_nonce)
	var script := """
	(function () {
		const clientId = %s;
		const nonce = %s;
		const shouldAutoSelect = %s;
		const callback = function (credential) {
			try { window.mshinGoogleCredentialCallback(credential || null, nonce); }
			finally {
				const overlay = document.getElementById("mshin-google-signin-overlay");
				if (overlay) overlay.remove();
			}
		};
		// The launcher owns Google Identity Services. Mobile browsers often refuse
		// to deliver FedCM callbacks reliably into a cross-document game iframe.
		// Keep the credential inside the same-origin parent/child boundary instead.
		if (window.parent !== window) {
			const receiveGoogleCredential = function (event) {
				if (event.source !== window.parent || event.origin !== window.location.origin) return;
				const data = event.data;
				if (!data || data.type !== "mshin-google-auth-response" || data.nonce !== nonce) return;
				window.removeEventListener("message", receiveGoogleCredential);
				callback(typeof data.credential === "string" ? data.credential : null);
			};
			window.addEventListener("message", receiveGoogleCredential);
			window.parent.postMessage({
				type: "mshin-google-auth-request",
					clientId: clientId,
					nonce: nonce,
					autoSelect: shouldAutoSelect
			}, window.location.origin);
			return;
		}
		const initialize = function () {
			try {
				if (!window.google || !window.google.accounts || !window.google.accounts.id) {
					callback(null);
					return;
				}
				window.google.accounts.id.initialize({
					client_id: clientId,
					nonce: nonce,
					auto_select: shouldAutoSelect,
					cancel_on_tap_outside: true,
					callback: function (response) {
						callback(response && response.credential ? response.credential : null);
					}
				});
				if (shouldAutoSelect) {
					window.google.accounts.id.prompt(function (moment) {
						if (moment && (moment.isNotDisplayed() || moment.isSkippedMoment())) {
							window.mshinGoogleCredentialCallback(null, nonce);
						}
					});
					return;
				}
				let overlay = document.getElementById("mshin-google-signin-overlay");
				if (overlay) overlay.remove();
				overlay = document.createElement("div");
				overlay.id = "mshin-google-signin-overlay";
				overlay.setAttribute("role", "dialog");
				overlay.setAttribute("aria-label", "Sign in with Google");
				overlay.style.cssText = "position:fixed;inset:0;z-index:2147483000;display:flex;align-items:center;justify-content:center;padding:20px;background:rgba(3,13,27,.78);backdrop-filter:blur(9px);";
				const card = document.createElement("div");
				card.style.cssText = "position:relative;display:flex;flex-direction:column;align-items:center;gap:18px;min-width:300px;max-width:92vw;padding:30px 26px 24px;border:1px solid rgba(91,215,247,.8);border-radius:22px;background:linear-gradient(145deg,#1c3d5d,#10253d);box-shadow:0 22px 70px rgba(0,0,0,.55);";
				const heading = document.createElement("div");
				heading.textContent = "Connect your city";
				heading.style.cssText = "font:700 22px system-ui,sans-serif;color:#f5fbff;letter-spacing:.3px;";
				const subtitle = document.createElement("div");
				subtitle.textContent = "Sign in securely to save and sync your progress";
				subtitle.style.cssText = "font:14px system-ui,sans-serif;color:#c8dced;text-align:center;max-width:290px;";
				const button = document.createElement("div");
				button.id = "mshin-google-render-button";
				const close = document.createElement("button");
				close.type = "button";
				close.textContent = "Cancel";
				close.style.cssText = "border:0;border-radius:12px;padding:9px 20px;background:rgba(255,255,255,.10);color:#d8ebf7;font:600 14px system-ui,sans-serif;cursor:pointer;";
				close.addEventListener("click", function () { callback(null); });
				card.append(heading, subtitle, button, close);
				overlay.appendChild(card);
				document.body.appendChild(overlay);
				window.google.accounts.id.renderButton(button, {
					type: "standard",
					theme: "outline",
					size: "large",
					text: "continue_with",
					shape: "pill",
					logo_alignment: "left",
					width: Math.min(300, Math.floor(window.innerWidth * .78))
				});
			} catch (_) {
				callback(null);
			}
		};
		const loadIdentity = function () {
			if (window.google && window.google.accounts && window.google.accounts.id) {
				initialize();
				return;
			}
			let loader = document.getElementById("mshin-google-identity-script");
			if (loader) {
				const loadState = loader.dataset.mshinLoadState || "unknown";
				if (loadState !== "loading") {
					// A previous failed/partial load must not poison every later retry.
					loader.remove();
					loader = null;
				} else {
					loader.addEventListener("load", function () {
						loader.dataset.mshinLoadState = "loaded";
						initialize();
					}, { once: true });
					loader.addEventListener("error", function () {
						loader.dataset.mshinLoadState = "failed";
						callback(null);
					}, { once: true });
					return;
				}
			}
			loader = document.createElement("script");
			loader.id = "mshin-google-identity-script";
			loader.dataset.mshinLoadState = "loading";
			loader.src = "https://accounts.google.com/gsi/client";
			loader.async = true;
			loader.defer = true;
			loader.addEventListener("load", function () {
				loader.dataset.mshinLoadState = "loaded";
				initialize();
			}, { once: true });
			loader.addEventListener("error", function () {
				loader.dataset.mshinLoadState = "failed";
				callback(null);
			}, { once: true });
			document.head.appendChild(loader);
		};
		loadIdentity();
	})();
	""" % [client_id_js, nonce_js, str(auto_select).to_lower()]
	JavaScriptBridge.eval(script)
	if not auto_select:
		authentication_feedback.emit("Choose your Google account to continue…", true)



func _update_google_identity_from_token(id_token: String) -> void:
	google_avatar_url = ""
	google_display_name = ""
	var token_parts := id_token.split(".")
	if token_parts.size() < 2:
		return
	var payload_segment := str(token_parts[1]).replace("-", "+").replace("_", "/")
	while payload_segment.length() % 4 != 0:
		payload_segment += "="
	var payload_text := Marshalls.base64_to_utf8(payload_segment)
	var claims: Variant = JSON.parse_string(payload_text)
	if not claims is Dictionary:
		return
	google_avatar_url = str(claims.get("picture", "")).strip_edges()
	google_display_name = str(claims.get("name", claims.get("email", "Google player"))).strip_edges()
	if google_display_name.is_empty():
		google_display_name = "Google player"
	identity_label = google_display_name
	profile_identity_changed.emit()

func _on_google_credential(args: Array) -> void:
	var credential := str(args[0]) if args.size() > 0 and args[0] != null else ""
	var returned_nonce := str(args[1]) if args.size() > 1 else ""
	call_deferred("_complete_google_sign_in", credential, returned_nonce)

func _complete_google_sign_in(
	id_token: String,
	nonce: String,
	prefetched_auth_response: Dictionary = {},
	prefetched_profile: Dictionary = {},
	prefetched_rewards: Dictionary = {},
	bootstrap_error: String = "",
	rewards_error: String = ""
) -> void:
	if nonce.is_empty() or not _google_pending_nonces.has(nonce):
		return
	var auth_flow_started_ms := Time.get_ticks_msec()
	print("[MshinStartupTrace] google_credential_received token_present=%s verified_identity=%s profile_prefetched=%s" % [
		str(not id_token.is_empty()), str(not prefetched_auth_response.is_empty()), str(not prefetched_profile.is_empty())
	])
	var silent_attempt := bool(_google_pending_nonces[nonce])
	_google_pending_nonces.erase(nonce)
	if not bootstrap_error.is_empty():
		_last_auth_error = "Google sign-in could not finish securely: " + bootstrap_error
		_notify_web_login_gate(false)
		if not silent_attempt:
			authentication_feedback.emit(_last_auth_error, false)
		return
	if id_token.is_empty():
		_notify_web_login_gate(false)
		if not silent_attempt:
			authentication_feedback.emit("Google sign-in was cancelled. Reload the page to try again.", false)
		return
	var success := await sign_in_with_google_id_token(
		id_token, nonce, prefetched_auth_response, prefetched_profile, prefetched_rewards, rewards_error
	)
	print("[MshinStartupTrace] google_auth_flow_complete success=%s elapsed_ms=%d" % [str(success), Time.get_ticks_msec() - auth_flow_started_ms])
	if success:
		# Authentication and private profile restoration may finish before the
		# essential world geometry. Keep the city hidden until both independent
		# boot branches are ready; optional scenery remains deferred.
		if OS.has_feature("web"):
			var boot_scene := get_tree().current_scene if get_tree() else null
			var essential_world := boot_scene.get_node_or_null("World/WorldPresentation") if boot_scene else null
			if is_instance_valid(essential_world) and not bool(essential_world.get("is_world_geometry_ready")):
				StartupProfiler.begin_stage("auth.wait_essential_world_geometry")
				await essential_world.world_geometry_ready
				StartupProfiler.end_stage("auth.wait_essential_world_geometry", {"ready": bool(essential_world.get("is_world_geometry_ready"))})
			# Keep the city label in the gameplay save aligned with the authoritative
		# account profile for returning players from older builds.
		if not city_name.strip_edges().is_empty() and GameManager.city_name.strip_edges().is_empty():
			GameManager.set_city_name(city_name)
		# Reveal the authenticated game surface, then require a unique city name
		# only for a first-time account without a registered name.
		_notify_web_login_gate(true)
		# On Web, start music only after the authenticated player profile and city are restored.
		AudioManager.start_background_music()
		if OS.has_feature("web"):
			# The game bootstrap may finish before or after Google verification.
			# Reconfirm the account-scoped save is ready here, after the essential
			# world geometry wait above, before releasing the parent-owned splash.
			if not await _wait_for_save_manager_ready():
				_last_auth_error = "The account city restore is not ready. Keep the startup screen visible and retry sign-in."
				_notify_web_login_gate(false)
				authentication_feedback.emit(_last_auth_error, false)
				return
			# The account-specific city JSON and essential geometry are ready.
			# Start optional meshes and vegetation only after the city handoff.
			var active_scene := get_tree().current_scene if get_tree() else null
			var world_presentation := active_scene.get_node_or_null("World/WorldPresentation") if active_scene else null
			if is_instance_valid(world_presentation):
				world_presentation.call_deferred("build_authored_nature_after_restore")
				world_presentation.call_deferred("start_background_presentation")
			DayNightWeatherManager.call_deferred("initialize_optional_celestial_visuals")
			HighwayTrafficManager.call_deferred("start_initial_fleet")
			# This callback runs after the account-scoped save is ready and the essential world geometry above has completed.
			JavaScriptBridge.eval("if (typeof window.mshinCompleteAuthenticatedLoading === 'function') window.mshinCompleteAuthenticatedLoading();")
			if not should_show_city_name_onboarding():
				JavaScriptBridge.eval("if (typeof window.mshinMarkPlayable === 'function') window.mshinMarkPlayable();")
			# Only use the Godot HTTPRequest fallback when the launcher's bounded
			# reward prefetch was unavailable. It runs after reveal and cannot block
			# the first interactive city frame.
			if prefetched_rewards.is_empty():
				call_deferred("_claim_login_rewards_background", player_id)
		_update_google_identity_from_token(id_token)
		_set_google_auto_sign_in(true)
		var reward_parts: PackedStringArray = []
		var welcome: Dictionary = _last_login_rewards.get("welcome", {})
		var daily: Dictionary = _last_login_rewards.get("daily", {})
		if bool(welcome.get("granted", false)):
			reward_parts.append("+%d Simoleons" % int(welcome.get("simoleons", 0)))
			reward_parts.append("+%d SimCash" % int(welcome.get("sim_cash", 0)))
		if bool(daily.get("granted", false)):
			reward_parts.append("+%d daily Simoleons" % int(daily.get("simoleons", 0)))
		var reward_message := " · " + ", ".join(reward_parts) if not reward_parts.is_empty() else ""
		if reward_parts.is_empty() and not _last_login_reward_error.is_empty():
			reward_message = " · city saved; reward sync pending"
		authentication_feedback.emit("Signed in as Mayor #%d%s" % [player_id, reward_message], true)
		if has_node("/root/SaveManager") and SaveManager.persistence_ready:
			SaveManager.save_game()
		if should_show_city_name_onboarding():
			_show_city_name_onboarding_panel()
			city_name_onboarding_required.emit()
		else:
			StartupProfiler.mark_playable({"platform": "web", "authenticated": true, "player_id": player_id})
			JavaScriptBridge.eval("if (typeof window.mshinMarkPlayable === 'function') window.mshinMarkPlayable();")
	else:
		_notify_web_login_gate(false)
		if not silent_attempt:
			var failure_message := _last_auth_error if not _last_auth_error.is_empty() else "Google sign-in failed. Please reload and try again."
			authentication_feedback.emit(failure_message, false)

func _show_city_name_onboarding_panel() -> void:
	var tree_root := get_tree().root if get_tree() else null
	if tree_root == null or tree_root.get_node_or_null("CityNameOnboardingHost") != null:
		return
	var panel_script := load("res://scripts/ui/PlayerAccountPanel.gd")
	if panel_script == null:
		push_error("Could not load the city-name onboarding UI.")
		return
	var panel := CanvasLayer.new()
	panel.name = "CityNameOnboardingHost"
	panel.set_script(panel_script)
	tree_root.add_child(panel)

func _notify_web_login_unavailable(reason: String = "nonce_unavailable") -> void:
	if not OS.has_feature("web"):
		return
	var reason_js := JSON.stringify(reason)
	JavaScriptBridge.eval("window.parent.postMessage({type:'mshin-google-auth-unavailable', reason:%s}, window.location.origin);" % reason_js)


func _notify_web_login_gate(authenticated: bool) -> void:
	if not OS.has_feature("web"):
		return
	var message_type := "mshin-authenticated" if authenticated else "mshin-auth-failed"
	JavaScriptBridge.eval("window.parent.postMessage({type:%s}, window.location.origin);" % JSON.stringify(message_type))

