extends SceneTree

const Layout = preload("res://scripts/ui/CityKeyboardLayout.gd")

func _initialize() -> void:
	var overlay_layout := Layout.calculate(Vector2(1280, 720), Vector2(1280, 720), 310.0, true, 22.0)
	assert(overlay_layout.keyboard_visible, "IME overlay must be detected")
	assert(overlay_layout.landscape_ime_layout, "Landscape form must use the left app-owned column")
	assert(is_equal_approx(overlay_layout.available_height, 410.0), "Overlay IME height must be excluded from available form height")
	assert(is_equal_approx(overlay_layout.overlay_keyboard_height, 310.0), "Overlay IME height must be removed from the scroll viewport")
	assert(overlay_layout.form_width < 600.0 and overlay_layout.form_width > 300.0, "Landscape form width must adapt to the viewport")

	var resize_layout := Layout.calculate(Vector2(1280, 410), Vector2(1280, 720), 0.0, true, 22.0)
	assert(resize_layout.keyboard_visible, "Resize-mode IME must be detected from the reduced viewport")
	assert(resize_layout.landscape_ime_layout, "Resize-mode landscape form must remain in the left column")
	assert(is_equal_approx(resize_layout.available_height, 410.0), "Resize-mode viewport height must not be reduced twice")
	assert(is_equal_approx(resize_layout.overlay_keyboard_height, 0.0), "Resize-mode IME height must not be subtracted from the scroll viewport")

	var dismissed_layout := Layout.calculate(Vector2(1280, 720), Vector2(1280, 720), 0.0, true, 22.0)
	assert(not dismissed_layout.keyboard_visible, "Dismissed IME must restore normal layout")
	assert(not dismissed_layout.landscape_ime_layout, "Dismissed IME must restore centered full-width layout")
	assert(is_equal_approx(dismissed_layout.form_width, 520.0), "Dismissed IME must restore normal form width")

	var portrait_layout := Layout.calculate(Vector2(720, 1280), Vector2(720, 1280), 420.0, true, 22.0)
	assert(portrait_layout.keyboard_visible, "Portrait IME must be detected")
	assert(not portrait_layout.landscape_ime_layout, "Portrait IME must not use landscape split layout")

	var landscape_phone_layout := Layout.calculate(Vector2(800, 360), Vector2(800, 360), 144.0, true, 11.0)
	assert(landscape_phone_layout.keyboard_visible, "Landscape phone IME must be detected")
	assert(is_equal_approx(landscape_phone_layout.available_height, 216.0), "Landscape form must reserve the keyboard's occupied area")
	assert(landscape_phone_layout.form_width < 400.0, "Landscape onboarding form must narrow before the keyboard covers the input")

	var onboarding_source := FileAccess.get_file_as_string("res://scripts/ui/PlayerAccountPanel.gd")
	assert(onboarding_source.contains("func _process(_delta: float) -> void:"), "Initial city onboarding must continuously track IME geometry")
	assert(onboarding_source.contains("DisplayServer.virtual_keyboard_get_height()"), "Initial city onboarding must read the live IME height")
	assert(onboarding_source.contains("_city_modal_scroll.offset_bottom = -_city_modal_safe_margin - float(layout.overlay_keyboard_height)"), "The onboarding scroll viewport must end above an overlay keyboard")
	assert(onboarding_source.contains("_city_modal_scroll.ensure_control_visible(_city_input)"), "The focused city-name field must be scrolled into the visible safe area")
	assert(onboarding_source.contains("_city_keyboard_requested_at_ms"), "The onboarding form must reserve space before the IME opening animation")

	var hud_source := FileAccess.get_file_as_string("res://scripts/ui/HUD.gd")
	assert(hud_source.contains("DisplayServer.virtual_keyboard_show("), "City name field must request the native/browser keyboard")
	assert(hud_source.contains("DisplayServer.virtual_keyboard_get_height()"), "Layout must read the platform-reported keyboard height")
	assert(hud_source.contains("_city_registration_keyboard_requested_at_ms"), "Settings rename must reserve space before the keyboard opening animation")
	assert(hud_source.contains("var viewport_size := get_viewport().get_visible_rect().size"), "Settings rename must use the live Godot viewport")
	assert(hud_source.contains("form_scroll.offset_bottom = -safe_margin - overlay_keyboard_height"), "Settings rename scroll area must end above an overlay keyboard")
	assert(hud_source.contains("input.focus_exited.connect(_on_city_registration_input_focus_exited.bind("), "Settings rename must release the keyboard reserve after focus leaves the input")
	assert(hud_source.contains("DisplayServer.virtual_keyboard_hide()"), "Closing the modal must dismiss the virtual keyboard")
	assert(hud_source.contains("OS.has_feature(\"android\")") and hud_source.contains("OS.has_feature(\"web\")"), "Android and WebGL must remain explicit runtime paths")

	print("[CityKeyboardLayoutSmoke] PASS")
	quit(0)