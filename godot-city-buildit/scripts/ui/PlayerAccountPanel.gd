extends CanvasLayer

const CityKeyboardLayout = preload("res://scripts/ui/CityKeyboardLayout.gd")

var _panel: PanelContainer
var _status: Label
var _action: Button
var _root: Control
var _city_overlay: Control
var _city_input: LineEdit
var _city_error: Label
var _city_submit: Button
var _city_skip_button: Button
var _city_submission_started := false
var _city_modal_scroll: ScrollContainer
var _city_modal_center: CenterContainer
var _city_modal_card: PanelContainer
var _city_modal_initial_viewport_size := Vector2.ZERO
var _city_modal_safe_margin := 16.0
var _city_modal_ui_scale := 1.0
var _city_modal_layout_signature := ""
var _city_keyboard_requested_at_ms := 0
var _city_modal_ime_height_observed := false
var _city_modal_viewport_was_resized := false
var _city_name_skipped_for_session := false
var _city_updates_were_enabled := false
var _native_modal_touch_targets: Dictionary = {}
var _native_modal_touch_origins: Dictionary = {}
var _native_modal_touch_last_positions: Dictionary = {}
var _native_modal_touch_dragged: Dictionary = {}
const NATIVE_MODAL_TOUCH_DRAG_THRESHOLD := 12.0

func _ready() -> void:
	# Reserve the highest CanvasLayer for account onboarding so newly spawned HUD,
	# tutorial and notification layers cannot cover it or receive pointer events.
	layer = 127
	process_mode = Node.PROCESS_MODE_ALWAYS
	_build_ui()
	_panel.hide()
	if OS.has_feature("web") and bool(JavaScriptBridge.eval("new URLSearchParams(window.location.search).get('mshin_audit_hide_all_ui') === '1")):
		visible = false
	PlayerAccountManager.session_changed.connect(_on_session_changed)
	PlayerAccountManager.authentication_feedback.connect(_on_authentication_feedback)
	PlayerAccountManager.city_name_onboarding_required.connect(_show_city_name_dialog)
	PlayerAccountManager.city_name_registration_feedback.connect(_on_city_name_registration_feedback)
	_refresh()
	if PlayerAccountManager.should_show_city_name_onboarding():
		_show_city_name_dialog()

func _process(_delta: float) -> void:
	if not is_instance_valid(_city_overlay):
		return
	_update_city_modal_ime_layout()

func _build_ui() -> void:
	_root = Control.new()
	_root.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_root.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(_root)

	_panel = PanelContainer.new()
	_panel.name = "PlayerAccountPanel"
	_panel.anchor_left = 1.0
	_panel.anchor_right = 1.0
	_panel.anchor_top = 0.0
	_panel.anchor_bottom = 0.0
	_panel.offset_left = -350.0
	_panel.offset_right = -12.0
	_panel.offset_top = 112.0
	_panel.offset_bottom = 174.0
	_panel.custom_minimum_size = Vector2(338.0, 62.0)
	_panel.mouse_filter = Control.MOUSE_FILTER_STOP
	var style := StyleBoxFlat.new()
	style.bg_color = Color(0.035, 0.075, 0.12, 0.88)
	style.border_color = Color(0.28, 0.68, 0.92, 0.82)
	style.set_border_width_all(1)
	style.set_corner_radius_all(12)
	style.content_margin_left = 10
	style.content_margin_right = 10
	style.content_margin_top = 6
	style.content_margin_bottom = 6
	_panel.add_theme_stylebox_override("panel", style)
	_root.add_child(_panel)

	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 8)
	_panel.add_child(row)

	_status = Label.new()
	_status.name = "AccountStatus"
	_status.text = "Player account · Guest"
	_status.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_status.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	_status.add_theme_font_size_override("font_size", 13)
	_status.add_theme_color_override("font_color", Color(0.9, 0.95, 1.0))
	_status.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	row.add_child(_status)

	_action = Button.new()
	_action.name = "AccountAction"
	_action.text = "Sign in"
	_action.custom_minimum_size = Vector2(104.0, 40.0)
	_action.focus_mode = Control.FOCUS_NONE
	_action.pressed.connect(_on_action_pressed)
	row.add_child(_action)

func _refresh() -> void:
	if not is_instance_valid(_status) or not is_instance_valid(_action):
		return
	if PlayerAccountManager.is_authenticated():
		_status.text = PlayerAccountManager.city_name if not PlayerAccountManager.city_name.is_empty() else "Connected · Mayor #%d" % PlayerAccountManager.player_id
		_action.text = "Sign out"
	else:
		_status.text = "Player account · Guest"
		_action.text = "Sign in with Google"

func _on_action_pressed() -> void:
	if PlayerAccountManager.is_authenticated():
		_action.disabled = true
		_status.text = "Saving your city before sign-out…"
		var logout_ok: bool = await PlayerAccountManager.logout()
		_refresh()
		_action.disabled = false
		if not logout_ok:
			_status.text = "Cloud sync failed. You are still signed in; retry when online."
		return
	_action.disabled = true
	var started := PlayerAccountManager.begin_google_sign_in()
	if not started:
		_action.disabled = false

func _on_session_changed(_player_id: int, _authenticated: bool) -> void:
	_refresh()
	if not PlayerAccountManager.is_authenticated():
		_city_name_skipped_for_session = false
		_close_city_name_dialog()

func _on_authentication_feedback(message: String, success: bool) -> void:
	if is_instance_valid(_status):
		_status.text = message
	if is_instance_valid(_action):
		_action.disabled = false
		_action.text = "Sign out" if success and PlayerAccountManager.is_authenticated() else "Sign in with Google"

func _show_city_name_dialog() -> void:
	if _city_name_skipped_for_session or not PlayerAccountManager.should_show_city_name_onboarding():
		return
	if is_instance_valid(_city_overlay):
		return

	_suspend_world_feedback_for_city_entry()
	_city_submission_started = false
	_city_overlay = Control.new()
	_city_overlay.name = "CityNameOnboardingModal"
	_city_overlay.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_city_overlay.mouse_filter = Control.MOUSE_FILTER_STOP
	_city_overlay.process_mode = Node.PROCESS_MODE_ALWAYS
	_city_overlay.z_index = 200
	_root.add_child(_city_overlay)

	# Full-screen dimmer blocks every gameplay control behind this true modal.
	var shade := ColorRect.new()
	shade.name = "ModalBackdrop"
	shade.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	shade.color = Color(0.012, 0.025, 0.043, 0.82)
	shade.mouse_filter = Control.MOUSE_FILTER_STOP
	_city_overlay.add_child(shade)

	var viewport_size := get_viewport().get_visible_rect().size
	_city_modal_initial_viewport_size = viewport_size
	_city_modal_ui_scale = clampf(minf(viewport_size.x / 720.0, viewport_size.y / 600.0), 0.68, 1.0)
	_city_modal_safe_margin = 16.0 * _city_modal_ui_scale
	_city_modal_layout_signature = ""
	_city_modal_ime_height_observed = false
	_city_modal_viewport_was_resized = false
	var ui_scale := _city_modal_ui_scale
	var safe_margin := int(_city_modal_safe_margin)

	# Scroll support keeps the whole dialog reachable when the mobile keyboard
	# reduces the usable viewport height or the device is in landscape.
	var scroll := ScrollContainer.new()
	scroll.name = "ModalScroll"
	_city_modal_scroll = scroll
	scroll.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	scroll.offset_left = safe_margin
	scroll.offset_right = -safe_margin
	scroll.offset_top = safe_margin
	scroll.offset_bottom = -safe_margin
	scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	scroll.vertical_scroll_mode = ScrollContainer.SCROLL_MODE_AUTO
	# The full-screen scroll surface must STOP input outside the card too.
	# PASS lets taps fall through to newly spawned HUD/notification controls.
	scroll.mouse_filter = Control.MOUSE_FILTER_STOP
	_city_overlay.add_child(scroll)
	_update_city_modal_ime_layout(true)

	var center := CenterContainer.new()
	center.name = "ModalCenter"
	_city_modal_center = center
	center.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	center.size_flags_vertical = Control.SIZE_EXPAND_FILL
	center.custom_minimum_size = Vector2(0, viewport_size.y - safe_margin * 2)
	center.mouse_filter = Control.MOUSE_FILTER_STOP
	scroll.add_child(center)

	var card := PanelContainer.new()
	card.name = "CityNameModalWindow"
	_city_modal_card = card
	card.custom_minimum_size = Vector2(minf(560.0 * ui_scale, viewport_size.x - safe_margin * 2), 0)
	card.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
	card.add_theme_stylebox_override("panel", _city_card_style())
	center.add_child(card)

	var content := VBoxContainer.new()
	content.name = "ModalContent"
	content.add_theme_constant_override("separation", int(13 * ui_scale))
	card.add_child(content)

	# The close control is deliberately part of the modal card, not the
	# fullscreen backdrop. It skips naming and lets the player enter the city.
	var modal_header := HBoxContainer.new()
	modal_header.name = "ModalHeader"
	modal_header.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	modal_header.alignment = BoxContainer.ALIGNMENT_END
	content.add_child(modal_header)

	_city_skip_button = Button.new()
	_city_skip_button.name = "CityNameSkip"
	_city_skip_button.text = "×"
	_city_skip_button.tooltip_text = "Skip city name and enter the city"
	_city_skip_button.custom_minimum_size = Vector2(48.0, 48.0) * ui_scale
	_city_skip_button.focus_mode = Control.FOCUS_NONE
	_city_skip_button.mouse_filter = Control.MOUSE_FILTER_STOP
	_city_skip_button.action_mode = BaseButton.ACTION_MODE_BUTTON_RELEASE
	_city_skip_button.disabled = false
	_city_skip_button.add_theme_font_size_override("font_size", int(28 * ui_scale))
	_city_skip_button.add_theme_color_override("font_color", Color("#344C60"))
	_city_skip_button.add_theme_stylebox_override("normal", _city_secondary_button_style())
	_city_skip_button.add_theme_stylebox_override("hover", _city_secondary_button_style(true))
	_city_skip_button.add_theme_stylebox_override("pressed", _city_secondary_button_style(true))
	_city_skip_button.pressed.connect(_skip_city_name_registration)
	modal_header.add_child(_city_skip_button)

	var eyebrow := Label.new()
	eyebrow.text = "M S H I N   /   MAYOR REGISTRATION"
	eyebrow.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	eyebrow.add_theme_font_size_override("font_size", int(12 * ui_scale))
	eyebrow.add_theme_color_override("font_color", Color("#45A9D5"))
	content.add_child(eyebrow)

	var heading := Label.new()
	heading.text = "Name your city"
	heading.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	heading.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	heading.add_theme_font_size_override("font_size", int(29 * ui_scale))
	heading.add_theme_color_override("font_color", Color("#172B3D"))
	content.add_child(heading)

	var subtitle := Label.new()
	subtitle.text = "Choose a unique name. It will be saved to your personal player profile."
	subtitle.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	subtitle.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	subtitle.add_theme_font_size_override("font_size", int(14 * ui_scale))
	subtitle.add_theme_color_override("font_color", Color("#586D7E"))
	content.add_child(subtitle)

	var field_label := Label.new()
	field_label.text = "CITY NAME"
	field_label.add_theme_font_size_override("font_size", int(12 * ui_scale))
	field_label.add_theme_color_override("font_color", Color("#344C60"))
	content.add_child(field_label)

	_city_input = LineEdit.new()
	_city_input.name = "CityNameInput"
	_city_input.placeholder_text = "e.g. Mshin 2040"
	_city_input.max_length = 15
	_city_input.editable = true
	_city_input.focus_mode = Control.FOCUS_ALL
	_city_input.mouse_filter = Control.MOUSE_FILTER_STOP
	_city_input.custom_minimum_size = Vector2(0, 56.0 * ui_scale)
	_city_input.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_city_input.clear_button_enabled = true
	_city_input.virtual_keyboard_enabled = true
	_city_input.gui_input.connect(_on_city_name_input_gui_input)
	_city_input.focus_exited.connect(_on_city_name_input_focus_exited)
	_city_input.add_theme_font_size_override("font_size", int(19 * ui_scale))
	_city_input.add_theme_color_override("font_color", Color("#172536"))
	_city_input.add_theme_color_override("font_placeholder_color", Color("#8797A5"))
	_city_input.add_theme_color_override("caret_color", Color("#147EA8"))
	_city_input.add_theme_stylebox_override("normal", _city_input_style())
	_city_input.add_theme_stylebox_override("focus", _city_input_style(true))
	_city_input.text_submitted.connect(_on_city_name_submitted)
	content.add_child(_city_input)

	var hint := Label.new()
	hint.text = "Up to 15 characters · any letters, numbers or symbols"
	hint.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	hint.add_theme_font_size_override("font_size", int(12 * ui_scale))
	hint.add_theme_color_override("font_color", Color("#687D8E"))
	content.add_child(hint)

	_city_error = Label.new()
	_city_error.name = "CityNameFeedback"
	_city_error.text = ""
	_city_error.custom_minimum_size = Vector2(0, 22 * ui_scale)
	_city_error.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_city_error.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_city_error.add_theme_font_size_override("font_size", int(13 * ui_scale))
	_city_error.add_theme_color_override("font_color", Color("#B43D36"))
	content.add_child(_city_error)

	var actions := HBoxContainer.new()
	actions.name = "ModalActions"
	actions.add_theme_constant_override("separation", int(10 * ui_scale))
	content.add_child(actions)

	var cancel := Button.new()
	cancel.name = "CityNameSignOut"
	cancel.text = "SIGN OUT"
	cancel.custom_minimum_size = Vector2(116 * ui_scale, 52 * ui_scale)
	cancel.size_flags_horizontal = Control.SIZE_SHRINK_BEGIN
	cancel.focus_mode = Control.FOCUS_ALL
	cancel.mouse_filter = Control.MOUSE_FILTER_STOP
	cancel.add_theme_font_size_override("font_size", int(13 * ui_scale))
	cancel.add_theme_color_override("font_color", Color("#42586B"))
	cancel.add_theme_stylebox_override("normal", _city_secondary_button_style())
	cancel.add_theme_stylebox_override("hover", _city_secondary_button_style(true))
	cancel.pressed.connect(_sign_out_from_city_name_modal)
	actions.add_child(cancel)

	_city_submit = Button.new()
	_city_submit.name = "CityNameContinue"
	_city_submit.text = "CREATE MY CITY"
	_city_submit.custom_minimum_size = Vector2(0, 52 * ui_scale)
	_city_submit.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_city_submit.focus_mode = Control.FOCUS_NONE
	_city_submit.mouse_filter = Control.MOUSE_FILTER_STOP
	_city_submit.action_mode = BaseButton.ACTION_MODE_BUTTON_RELEASE
	_city_submit.disabled = false
	_city_submit.add_theme_font_size_override("font_size", int(15 * ui_scale))
	_city_submit.add_theme_color_override("font_color", Color("#FFFFFF"))
	_city_submit.add_theme_stylebox_override("normal", _city_button_style())
	_city_submit.add_theme_stylebox_override("hover", _city_button_style(true))
	_city_submit.add_theme_stylebox_override("pressed", _city_button_style(true))
	_city_submit.pressed.connect(_submit_city_name)
	actions.add_child(_city_submit)


func _skip_city_name_registration() -> void:
	if not is_instance_valid(_city_overlay):
		return
	# Skipping does not modify city data, so it must not depend on the gameplay
	# save pipeline. Close immediately; persist the per-player choice best-effort.
	_city_name_skipped_for_session = true
	DisplayServer.virtual_keyboard_hide()
	var marker_saved := PlayerAccountManager.mark_city_name_onboarding_completed()
	if not marker_saved:
		push_warning("City-name skip was applied for this session, but its persistent marker could not be saved.")
	_refresh()
	_close_city_name_dialog()

func _sign_out_from_city_name_modal() -> void:
	if _city_submission_started:
		return
	var sign_out_button := _city_overlay.find_child("CityNameSignOut", true, false) as Button
	if is_instance_valid(sign_out_button):
		sign_out_button.disabled = true
		sign_out_button.text = "SIGNING OUT…"
	if is_instance_valid(_city_submit):
		_city_submit.disabled = true
	var signed_out: bool = await PlayerAccountManager.logout()
	if not signed_out:
		if is_instance_valid(sign_out_button):
			sign_out_button.disabled = false
			sign_out_button.text = "SIGN OUT"
		if is_instance_valid(_city_submit):
			_city_submit.disabled = false
		if is_instance_valid(_city_error):
			_city_error.text = "Sign out failed. Please retry."
			_city_error.add_theme_color_override("font_color", Color("#B43D36"))

func _on_city_name_input_gui_input(event: InputEvent) -> void:
	# Do not grab focus when the modal opens: mobile browsers only show the
	# virtual keyboard in response to a real user gesture. Focus synchronously
	# while the pointer/touch gesture is still active.
	var user_pressed_field: bool = (event is InputEventMouseButton and event.pressed) or (event is InputEventScreenTouch and event.pressed)
	if not user_pressed_field or not is_instance_valid(_city_input) or not _city_input.is_visible_in_tree():
		return
	_city_input.editable = true
	_city_input.focus_mode = Control.FOCUS_ALL
	# Keep the launcher/game fullscreen state untouched. The HTML export has
	# experimental_virtual_keyboard enabled; request the mobile keyboard directly
	# from this user gesture without changing the fullscreen state.
	_city_input.grab_focus()
	_city_input.set_caret_column(_city_input.text.length())
	_city_keyboard_requested_at_ms = Time.get_ticks_msec()
	_update_city_modal_ime_layout(true)
	if OS.has_feature("web") or OS.has_feature("android") or OS.has_feature("ios"):
		DisplayServer.virtual_keyboard_show(
			_city_input.text,
			_city_input.get_global_rect(),
			DisplayServer.KEYBOARD_TYPE_DEFAULT,
			15,
			_city_input.caret_column,
			_city_input.caret_column
		)

func _on_city_name_input_focus_exited() -> void:
	# Moving from the text field to Save/Cancel closes the IME on most Android
	# builds. Release the preflight reserve when focus genuinely leaves the field.
	if DisplayServer.virtual_keyboard_get_height() <= 0 and get_viewport().get_visible_rect().size.y >= _city_modal_initial_viewport_size.y - 32.0:
		_city_keyboard_requested_at_ms = 0
		_city_modal_ime_height_observed = false
	_update_city_modal_ime_layout(true)

func _update_city_modal_ime_layout(force: bool = false) -> void:
	if not is_instance_valid(_city_overlay) or not is_instance_valid(_city_modal_scroll) or not is_instance_valid(_city_modal_center) or not is_instance_valid(_city_modal_card):
		return
	var viewport_size := get_viewport().get_visible_rect().size
	var ime_height := float(DisplayServer.virtual_keyboard_get_height())
	var viewport_is_resized := viewport_size.y < _city_modal_initial_viewport_size.y - 32.0
	if ime_height > 0.0:
		_city_modal_ime_height_observed = true
	elif _city_keyboard_requested_at_ms > 0:
		# If this platform has reported an IME height, a later zero means it was
		# dismissed. Resize-mode browsers are detected by the viewport returning
		# to its original height. If neither signal exists, keep the safe reserve
		# rather than allowing a still-visible keyboard to cover the LineEdit.
		if (_city_modal_ime_height_observed or _city_modal_viewport_was_resized) and not viewport_is_resized:
			_city_keyboard_requested_at_ms = 0
			_city_modal_ime_height_observed = false
		elif not _city_modal_ime_height_observed:
			ime_height = viewport_size.y * (0.40 if viewport_size.x > viewport_size.y else 0.34)
	_city_modal_viewport_was_resized = viewport_is_resized
	var layout := CityKeyboardLayout.calculate(
		viewport_size,
		_city_modal_initial_viewport_size,
		ime_height,
		is_instance_valid(_city_input) and _city_input.has_focus(),
		_city_modal_safe_margin
	)
	var signature := "%s|%s|%.1f|%.1f|%.1f" % [
		str(layout.keyboard_visible),
		str(layout.landscape_ime_layout),
		float(layout.available_height),
		float(layout.overlay_keyboard_height),
		float(layout.form_width)
	]
	if not force and signature == _city_modal_layout_signature:
		return
	_city_modal_layout_signature = signature
	_city_modal_scroll.offset_left = _city_modal_safe_margin
	_city_modal_scroll.offset_right = -_city_modal_safe_margin
	_city_modal_scroll.offset_top = _city_modal_safe_margin
	_city_modal_scroll.offset_bottom = -_city_modal_safe_margin - float(layout.overlay_keyboard_height)
	_city_modal_center.custom_minimum_size = Vector2(
		0.0,
		maxf(120.0, float(layout.available_height) - _city_modal_safe_margin * 2.0)
	)
	_city_modal_card.custom_minimum_size.x = minf(
		560.0 * _city_modal_ui_scale,
		float(layout.form_width)
	)
	if bool(layout.keyboard_visible) and is_instance_valid(_city_input):
		call_deferred("_ensure_city_modal_input_visible")

func _ensure_city_modal_input_visible() -> void:
	if is_instance_valid(_city_modal_scroll) and is_instance_valid(_city_input) and _city_input.is_visible_in_tree():
		_city_modal_scroll.ensure_control_visible(_city_input)

func _city_card_style() -> StyleBoxFlat:
	var style := StyleBoxFlat.new()
	style.bg_color = Color("#F7FAFC")
	style.border_color = Color("#D5E1E9")
	style.set_border_width_all(1)
	style.set_corner_radius_all(20)
	style.shadow_color = Color(0.0, 0.08, 0.16, 0.24)
	style.shadow_size = 18
	style.shadow_offset = Vector2(0, 7)
	style.content_margin_left = 26
	style.content_margin_right = 26
	style.content_margin_top = 24
	style.content_margin_bottom = 24
	return style

func _city_input_style(focused: bool = false) -> StyleBoxFlat:
	var style := StyleBoxFlat.new()
	style.bg_color = Color("#FFFFFF")
	style.border_color = Color("#1687B5") if focused else Color("#B9C9D5")
	style.set_border_width_all(2 if focused else 1)
	style.set_corner_radius_all(10)
	style.content_margin_left = 16
	style.content_margin_right = 16
	style.content_margin_top = 10
	style.content_margin_bottom = 10
	return style

func _city_button_style(hovered: bool = false) -> StyleBoxFlat:
	var style := StyleBoxFlat.new()
	style.bg_color = Color("#9BE6FA") if hovered else Color("#65D2F2")
	style.set_corner_radius_all(12)
	return style

func _city_secondary_button_style(hovered: bool = false) -> StyleBoxFlat:
	var style := StyleBoxFlat.new()
	style.bg_color = Color("#E8EEF3") if hovered else Color("#F0F4F7")
	style.border_color = Color("#D4DEE6")
	style.set_border_width_all(1)
	style.set_corner_radius_all(10)
	return style

func _on_city_name_submitted(_value: String) -> void:
	_submit_city_name()

# The game intentionally disables touch-to-mouse emulation. Native mobile
# touches are routed by HUD._input(), but this account panel lives beside (not
# inside) current_scene, so HUD must delegate modal touches here explicitly.
func handle_native_modal_touch(event: InputEvent) -> bool:
	if not is_instance_valid(_city_overlay) or not _city_overlay.is_visible_in_tree():
		return false
	if event is InputEventScreenTouch:
		var touch_index: int = event.index
		if event.pressed:
			var target := _find_modal_native_touch_target(event.position)
			_native_modal_touch_targets[touch_index] = target
			_native_modal_touch_origins[touch_index] = event.position
			_native_modal_touch_last_positions[touch_index] = event.position
			_native_modal_touch_dragged[touch_index] = false
			if target is LineEdit:
				_focus_city_name_input_from_native_touch(target as LineEdit)
			print("[CityNameModal] Native touch DOWN target: %s" % (target.name if is_instance_valid(target) else "modal backdrop"))
			return true

		if _native_modal_touch_targets.has(touch_index):
			var target := _native_modal_touch_targets[touch_index] as Control
			var dragged := bool(_native_modal_touch_dragged.get(touch_index, false))
			if not event.canceled and not dragged and is_instance_valid(target) and target is BaseButton and target.is_visible_in_tree() and _native_modal_control_has_point(target, event.position):
				var button := target as BaseButton
				if not button.disabled:
					if button.toggle_mode:
						button.button_pressed = not button.button_pressed
					print("[CityNameModal] Activating native touch button: %s" % button.name)
					button.emit_signal("pressed")
			_clear_native_modal_touch(touch_index)
		return true

	if event is InputEventScreenDrag:
		var drag_index: int = event.index
		if not _native_modal_touch_targets.has(drag_index):
			return true
		var target := _native_modal_touch_targets[drag_index] as Control
		var origin: Vector2 = _native_modal_touch_origins.get(drag_index, event.position)
		var last_position: Vector2 = _native_modal_touch_last_positions.get(drag_index, event.position)
		if not bool(_native_modal_touch_dragged.get(drag_index, false)) and origin.distance_to(event.position) >= NATIVE_MODAL_TOUCH_DRAG_THRESHOLD:
			_native_modal_touch_dragged[drag_index] = true
		if bool(_native_modal_touch_dragged.get(drag_index, false)):
			var scroll := target as ScrollContainer if target is ScrollContainer else _find_modal_scroll_ancestor(target)
			if is_instance_valid(scroll):
				var vertical := scroll.get_v_scroll_bar()
				vertical.value = clampf(vertical.value + last_position.y - event.position.y, vertical.min_value, maxf(vertical.min_value, vertical.max_value - vertical.page))
		_native_modal_touch_last_positions[drag_index] = event.position
		return true
	return false


func _find_modal_native_touch_target(viewport_position: Vector2) -> Control:
	if not is_instance_valid(_city_overlay):
		return null
	var controls := _city_overlay.find_children("*", "Control", true, false)
	for index in range(controls.size() - 1, -1, -1):
		var control := controls[index] as Control
		if not is_instance_valid(control) or not control.is_visible_in_tree() or not _native_modal_control_has_point(control, viewport_position):
			continue
		var ancestor: Node = control
		var scroll_ancestor: ScrollContainer = null
		while ancestor != null and ancestor != _city_overlay:
			if ancestor is BaseButton or ancestor is LineEdit:
				return ancestor as Control
			if ancestor is ScrollContainer and not is_instance_valid(scroll_ancestor):
				scroll_ancestor = ancestor as ScrollContainer
			ancestor = ancestor.get_parent()
		if is_instance_valid(scroll_ancestor):
			return scroll_ancestor
		if control.mouse_filter == Control.MOUSE_FILTER_STOP:
			return control
	return null


func _native_modal_control_has_point(control: Control, viewport_position: Vector2) -> bool:
	if not is_instance_valid(control) or not control.is_visible_in_tree():
		return false
	var local_position := control.get_global_transform_with_canvas().affine_inverse() * viewport_position
	return Rect2(Vector2.ZERO, control.size).has_point(local_position)


func _find_modal_scroll_ancestor(control: Control) -> ScrollContainer:
	var ancestor := control.get_parent() if is_instance_valid(control) else null
	while ancestor != null and ancestor != _city_overlay:
		if ancestor is ScrollContainer:
			return ancestor as ScrollContainer
		ancestor = ancestor.get_parent()
	return null


func _focus_city_name_input_from_native_touch(input: LineEdit) -> void:
	if not is_instance_valid(input) or not input.is_visible_in_tree():
		return
	input.editable = true
	input.focus_mode = Control.FOCUS_ALL
	input.grab_focus()
	input.set_caret_column(input.text.length())
	_city_keyboard_requested_at_ms = Time.get_ticks_msec()
	_update_city_modal_ime_layout(true)
	if OS.has_feature("web") or OS.has_feature("android") or OS.has_feature("ios"):
		DisplayServer.virtual_keyboard_show(
			input.text,
			input.get_global_rect(),
			DisplayServer.KEYBOARD_TYPE_DEFAULT,
			15,
			input.caret_column,
			input.caret_column
		)


func _clear_native_modal_touch(touch_index: int) -> void:
	_native_modal_touch_targets.erase(touch_index)
	_native_modal_touch_origins.erase(touch_index)
	_native_modal_touch_last_positions.erase(touch_index)
	_native_modal_touch_dragged.erase(touch_index)


func _submit_city_name() -> void:
	if not is_instance_valid(_city_input) or not is_instance_valid(_city_submit):
		push_warning("[CityNameModal] Submit ignored: modal controls are no longer valid.")
		return
	if _city_submission_started:
		print("[CityNameModal] Submit ignored: request already in flight.")
		return
	if not PlayerAccountManager.is_authenticated():
		_city_error.text = "Your sign-in session expired. Sign in again and retry."
		_city_error.add_theme_color_override("font_color", Color("#FFB7A8"))
		push_warning("[CityNameModal] Submit blocked: player is not authenticated.")
		return
	var validation_error := PlayerAccountManager.validate_city_name(_city_input.text)
	if not validation_error.is_empty():
		_city_error.text = validation_error
		_city_error.add_theme_color_override("font_color", Color("#FFB7A8"))
		return
	_city_submission_started = true
	print("[CityNameModal] Starting city-name registration request.")
	_city_submit.disabled = true
	_city_submit.text = "CHECKING AVAILABILITY…"
	_city_error.text = "Checking that this name is available…"
	_city_error.add_theme_color_override("font_color", Color("#9BE6FA"))
	var registered: bool = await PlayerAccountManager.register_city_name(_city_input.text)
	if is_instance_valid(_city_submit):
		_city_submission_started = false
		_city_submit.disabled = false
		_city_submit.text = "CREATE MY CITY"
	if not registered and is_instance_valid(_city_error) and _city_error.text == "Checking that this name is available…":
		_city_error.text = "The request did not start. Check your connection and sign-in, then retry."
		_city_error.add_theme_color_override("font_color", Color("#FFB7A8"))
		push_warning("[CityNameModal] Registration returned false without a service feedback message.")
	elif registered:
		print("[CityNameModal] Registration request completed successfully.")

func _on_city_name_registration_feedback(message: String, success: bool) -> void:
	if not success:
		if is_instance_valid(_city_error):
			_city_error.text = message
			_city_error.add_theme_color_override("font_color", Color("#FFB7A8"))
		return
	# Registration can finish after the player has dismissed the modal. Apply
	# the authoritative server name independently of whether the dialog exists.
	if not GameManager.set_city_name(PlayerAccountManager.city_name):
		push_error("The city name was registered remotely but could not be applied to the active city.")
		if is_instance_valid(_city_error):
			_city_error.text = "The city name was registered, but could not be applied to this city. Please retry."
			_city_error.add_theme_color_override("font_color", Color("#FFB7A8"))
		return
	if SaveManager.persistence_ready and not SaveManager.save_game():
		push_error("The city name was registered remotely, but the local city save failed.")
		if is_instance_valid(_city_error):
			_city_error.text = "Your city name is registered, but the local city save failed. Please retry."
			_city_error.add_theme_color_override("font_color", Color("#FFB7A8"))
		return
	PlayerAccountManager.mark_city_name_onboarding_completed()
	_city_name_skipped_for_session = false
	_refresh()
	_close_city_name_dialog()

func _suspend_world_feedback_for_city_entry() -> void:
	var scene := get_tree().current_scene
	if scene == null:
		return
	var citizen_feedback := scene.get_node_or_null("CitizenFeedback")
	if is_instance_valid(citizen_feedback) and citizen_feedback.has_method("are_city_updates_enabled"):
		_city_updates_were_enabled = citizen_feedback.are_city_updates_enabled()
		if _city_updates_were_enabled:
			citizen_feedback.set_city_updates_enabled(false)

func _restore_world_feedback_after_city_entry() -> void:
	var scene := get_tree().current_scene
	if scene == null:
		return
	var citizen_feedback := scene.get_node_or_null("CitizenFeedback")
	if _city_updates_were_enabled and is_instance_valid(citizen_feedback) and citizen_feedback.has_method("set_city_updates_enabled"):
		citizen_feedback.set_city_updates_enabled(true)
	_city_updates_were_enabled = false

func _close_city_name_dialog() -> void:
	_native_modal_touch_targets.clear()
	_native_modal_touch_origins.clear()
	_native_modal_touch_last_positions.clear()
	_native_modal_touch_dragged.clear()
	DisplayServer.virtual_keyboard_hide()
	_city_keyboard_requested_at_ms = 0
	_city_modal_ime_height_observed = false
	_city_modal_viewport_was_resized = false
	_city_modal_layout_signature = ""
	_city_modal_scroll = null
	_city_modal_center = null
	_city_modal_card = null
	if is_instance_valid(_city_overlay):
		_city_overlay.queue_free()
	_city_overlay = null
	_city_input = null
	_city_error = null
	_city_submit = null
	_city_skip_button = null
	_restore_world_feedback_after_city_entry()
