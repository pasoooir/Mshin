extends Control

# Noto Naskh Arabic is a calligraphic serif with Persian/Arabic shaping and
# Latin coverage, so city names remain styled and readable in either script.
const CITY_CALLIGRAPHY_FONT = preload("res://assets/fonts/NotoNaskhArabic[wght].ttf")

var _city_label: Label
var _eyebrow_label: Label
var _frame_style: StyleBoxFlat

func _ready() -> void:
	name = "CityNameBanner"
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	z_index = 24
	custom_minimum_size = Vector2(330.0, 68.0)
	_frame_style = StyleBoxFlat.new()
	_frame_style.bg_color = Color("#102B38")
	_frame_style.bg_color.a = 0.91
	_frame_style.border_color = Color("#D9B66E")
	_frame_style.set_border_width_all(2)
	_frame_style.set_corner_radius_all(13)
	_frame_style.shadow_color = Color(0.0, 0.0, 0.0, 0.38)
	_frame_style.shadow_size = 9
	_frame_style.shadow_offset = Vector2(0.0, 3.0)
	_frame_style.content_margin_left = 18.0
	_frame_style.content_margin_right = 18.0
	_frame_style.content_margin_top = 5.0
	_frame_style.content_margin_bottom = 5.0

	_eyebrow_label = Label.new()
	_eyebrow_label.name = "CityBannerEyebrow"
	_eyebrow_label.text = "M A Y O R   •   C I T Y"
	_eyebrow_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_eyebrow_label.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	_eyebrow_label.add_theme_font_size_override("font_size", 9)
	_eyebrow_label.add_theme_color_override("font_color", Color("#E7CB91"))
	_eyebrow_label.add_theme_constant_override("font_spacing", 1)
	_eyebrow_label.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(_eyebrow_label)

	_city_label = Label.new()
	_city_label.name = "CityNameValue"
	_city_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_city_label.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	_city_label.text_direction = Control.TEXT_DIRECTION_AUTO
	_city_label.clip_text = true
	_city_label.add_theme_font_override("font", CITY_CALLIGRAPHY_FONT)
	_city_label.add_theme_color_override("font_color", Color("#FFF4D8"))
	_city_label.add_theme_color_override("font_shadow_color", Color(0.0, 0.0, 0.0, 0.65))
	_city_label.add_theme_constant_override("shadow_offset_x", 1)
	_city_label.add_theme_constant_override("shadow_offset_y", 2)
	_city_label.add_theme_constant_override("font_spacing", 1)
	_city_label.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(_city_label)
	_layout_banner()
	set_city_name("")

func set_city_name(value: String) -> void:
	var clean_name := value.strip_edges()
	visible = not clean_name.is_empty()
	if not is_instance_valid(_city_label):
		return
	_city_label.text = clean_name
	var base_size := 27
	if clean_name.length() > 19:
		base_size = 18
	elif clean_name.length() > 14:
		base_size = 21
	elif clean_name.length() > 10:
		base_size = 24
	_city_label.add_theme_font_size_override("font_size", base_size)
	queue_redraw()

func _notification(what: int) -> void:
	if what == NOTIFICATION_RESIZED:
		_layout_banner()

func _layout_banner() -> void:
	if not is_instance_valid(_eyebrow_label) or not is_instance_valid(_city_label):
		return
	_eyebrow_label.set_anchors_and_offsets_preset(Control.PRESET_TOP_WIDE)
	_eyebrow_label.offset_left = 12.0
	_eyebrow_label.offset_right = -12.0
	_eyebrow_label.offset_top = 5.0
	_eyebrow_label.offset_bottom = 23.0
	_city_label.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_city_label.offset_left = 13.0
	_city_label.offset_right = -13.0
	_city_label.offset_top = 20.0
	_city_label.offset_bottom = -5.0

func _draw() -> void:
	if size.x <= 0.0 or size.y <= 0.0:
		return
	draw_style_box(_frame_style, Rect2(Vector2.ZERO, size))
	var inset := Rect2(Vector2(5.0, 5.0), size - Vector2(10.0, 10.0))
	var inner := StyleBoxFlat.new()
	inner.bg_color = Color(0.0, 0.0, 0.0, 0.0)
	inner.border_color = Color(0.91, 0.78, 0.53, 0.30)
	inner.set_border_width_all(1)
	inner.set_corner_radius_all(9)
	draw_style_box(inner, inset)
	var gold := Color("#E7CB91")
	var cy := size.y * 0.57
	for side in [-1.0, 1.0]:
		var cx: float = size.x * (0.5 + float(side) * 0.43)
		var diamond := PackedVector2Array([
			Vector2(cx, cy - 4.0), Vector2(cx + 4.0 * side, cy),
			Vector2(cx, cy + 4.0), Vector2(cx - 4.0 * side, cy)
		])
		draw_colored_polygon(diamond, gold)
		draw_line(Vector2(cx - 13.0 * side, cy), Vector2(cx - 7.0 * side, cy), Color(gold, 0.72), 1.2)
		draw_arc(Vector2(cx - 18.0 * side, cy), 3.0, 0.0, TAU, 16, Color(gold, 0.75), 1.0)
