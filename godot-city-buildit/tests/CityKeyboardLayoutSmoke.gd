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

	var hud_source := FileAccess.get_file_as_string("res://scripts/ui/HUD.gd")
	assert(hud_source.contains("DisplayServer.virtual_keyboard_show("), "City name field must request the native/browser keyboard")
	assert(hud_source.contains("DisplayServer.virtual_keyboard_get_height()"), "Layout must read the platform-reported keyboard height")
	assert(hud_source.contains("DisplayServer.virtual_keyboard_hide()"), "Closing the modal must dismiss the virtual keyboard")
	assert(hud_source.contains("OS.has_feature(\"android\")") and hud_source.contains("OS.has_feature(\"web\")"), "Android and WebGL must remain explicit runtime paths")

	print("[CityKeyboardLayoutSmoke] PASS")
	quit(0)