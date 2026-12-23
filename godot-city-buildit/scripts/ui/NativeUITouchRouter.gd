extends RefCounted

# Shared activation logic for controls reached by the game's native touch
# router. Godot's TabBar is not a BaseButton, so it needs an explicit path.
static func activate_target(target: Control, viewport_position: Vector2, dragged: bool) -> bool:
	if dragged or not is_instance_valid(target) or not target.is_visible_in_tree():
		return false
	if target is BaseButton:
		var button := target as BaseButton
		if button.disabled:
			return false
		if button.toggle_mode:
			button.button_pressed = not button.button_pressed
		button.emit_signal("pressed")
		return true
	if target is TabBar:
		var tab_bar := target as TabBar
		var local_position: Vector2 = tab_bar.get_global_transform_with_canvas().affine_inverse() * viewport_position
		var tab_index := tab_bar.get_tab_idx_at_point(local_position)
		var tabs := tab_bar.get_parent() as TabContainer
		if tab_index < 0 or not is_instance_valid(tabs) or tab_index >= tabs.get_tab_count() or tab_bar.is_tab_disabled(tab_index):
			return false
		tabs.current_tab = tab_index
		return true
	return false
