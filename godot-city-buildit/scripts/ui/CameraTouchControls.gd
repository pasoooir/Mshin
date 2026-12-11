extends Control
## Compact, explicit camera controls. Touch users never need a stationary-finger gesture.

const BUTTON_SIZE := Vector2(38.0, 36.0)
var _camera_rig: Node = null

func _ready() -> void:
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	anchor_left = 0.0
	anchor_top = 0.0
	anchor_right = 0.0
	anchor_bottom = 0.0
	offset_left = 12.0
	offset_top = get_viewport_rect().size.y * 0.32
	offset_right = 222.0
	offset_bottom = offset_top + 46.0
	if not get_viewport().size_changed.is_connected(_on_viewport_size_changed):
		get_viewport().size_changed.connect(_on_viewport_size_changed)
	var panel := PanelContainer.new()
	panel.name = "CameraControlPanel"
	panel.mouse_filter = Control.MOUSE_FILTER_STOP
	panel.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	var panel_style := StyleBoxFlat.new()
	panel_style.bg_color = Color(0.025, 0.045, 0.065, 0.62)
	panel_style.border_color = Color(0.72, 0.82, 0.9, 0.22)
	panel_style.set_border_width_all(1)
	panel_style.set_corner_radius_all(9)
	panel.add_theme_stylebox_override("panel", panel_style)
	add_child(panel)
	var row := HBoxContainer.new()
	row.alignment = BoxContainer.ALIGNMENT_CENTER
	row.add_theme_constant_override("separation", 3)
	panel.add_child(row)
	_add_button(row, "↶", "Rotate left", Callable(self, "_orbit_left"))
	_add_button(row, "↷", "Rotate right", Callable(self, "_orbit_right"))
	_add_button(row, "＋", "Raise camera angle", Callable(self, "_tilt_up"))
	_add_button(row, "－", "Lower camera angle", Callable(self, "_tilt_down"))
	_add_button(row, "⌂", "Reset camera view", Callable(self, "_reset_camera"))

func _on_viewport_size_changed() -> void:
	offset_top = get_viewport_rect().size.y * 0.32
	offset_bottom = offset_top + 46.0

func _add_button(parent: HBoxContainer, caption: String, hint: String, action: Callable) -> void:
	var button := Button.new()
	button.text = caption
	button.tooltip_text = hint
	button.custom_minimum_size = BUTTON_SIZE
	button.focus_mode = Control.FOCUS_NONE
	button.mouse_filter = Control.MOUSE_FILTER_STOP
	button.add_theme_font_size_override("font_size", 19)
	var normal := StyleBoxFlat.new()
	normal.bg_color = Color(0.12, 0.19, 0.25, 0.72)
	normal.set_corner_radius_all(6)
	button.add_theme_stylebox_override("normal", normal)
	var hover := normal.duplicate()
	hover.bg_color = Color(0.20, 0.32, 0.41, 0.88)
	button.add_theme_stylebox_override("hover", hover)
	button.pressed.connect(action)
	parent.add_child(button)

func _get_camera_rig() -> Node:
	if is_instance_valid(_camera_rig):
		return _camera_rig
	var scene := get_tree().current_scene
	_camera_rig = scene.get_node_or_null("CameraRig") if is_instance_valid(scene) else null
	return _camera_rig

func _orbit_left() -> void:
	var rig := _get_camera_rig()
	if rig != null and rig.has_method("adjust_orbit"):
		rig.call("adjust_orbit", -15.0)

func _orbit_right() -> void:
	var rig := _get_camera_rig()
	if rig != null and rig.has_method("adjust_orbit"):
		rig.call("adjust_orbit", 15.0)

func _tilt_up() -> void:
	var rig := _get_camera_rig()
	if rig != null and rig.has_method("adjust_tilt"):
		rig.call("adjust_tilt", 5.0)

func _tilt_down() -> void:
	var rig := _get_camera_rig()
	if rig != null and rig.has_method("adjust_tilt"):
		rig.call("adjust_tilt", -5.0)

func _reset_camera() -> void:
	var rig := _get_camera_rig()
	if rig != null and rig.has_method("reset_view"):
		rig.call("reset_view")
