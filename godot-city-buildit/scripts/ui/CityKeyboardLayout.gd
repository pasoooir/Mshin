extends RefCounted

## Pure layout policy for the city-name form while the OS/browser IME is visible.
## Android owns the IME window; this class only sizes the app-owned form area.
static func calculate(viewport_size: Vector2, window_size: Vector2, keyboard_height: float, input_focused: bool, safe_margin: float) -> Dictionary:
	var viewport_resized_for_keyboard := input_focused and viewport_size.y < window_size.y - 32.0
	var keyboard_visible := keyboard_height > 0.0 or viewport_resized_for_keyboard
	var overlay_keyboard_height := keyboard_height if keyboard_height > 0.0 and viewport_size.y >= window_size.y - 2.0 else 0.0
	var available_height := maxf(120.0, viewport_size.y - overlay_keyboard_height)
	var landscape_ime_layout := keyboard_visible and viewport_size.x > viewport_size.y and viewport_size.x >= 560.0
	var form_width := maxf(220.0, minf(520.0, viewport_size.x * 0.48 - safe_margin * 2.0)) if landscape_ime_layout else maxf(260.0, minf(520.0, viewport_size.x - safe_margin * 2.0))
	return {
		"keyboard_visible": keyboard_visible,
		"landscape_ime_layout": landscape_ime_layout,
		"available_height": maxf(120.0, available_height),
		"overlay_keyboard_height": overlay_keyboard_height,
		"form_width": form_width
	}