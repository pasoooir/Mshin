extends Control

# Calligraphic font keeps Persian/Arabic shaping elegant while retaining Latin coverage.
const CITY_CALLIGRAPHY_FONT = preload("res://assets/fonts/NotoNaskhArabic[wght].ttf")
const SymbolFontScript = preload("res://scripts/ui/SymbolFont.gd")

const PEARL := Color("#FFFDF8")
const PEARL_HIGHLIGHT := Color("#FFFFFF")
const DEEP_TEAL := Color("#155568")
const TURQUOISE := Color("#32C8C5")
const AQUA_LIGHT := Color("#A9F2EA")
const SOFT_GOLD := Color("#D9B66E")

var _city_label: Label
var _eyebrow_label: Label
var _frame_style: StyleBoxFlat

func _ready() -> void:
	name = "CityNameBanner"
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	z_index = 24
	custom_minimum_size = Vector2(330.0, 68.0)

	# Pearl-white plaque with a crisp turquoise frame and a restrained royal accent.
	_frame_style = StyleBoxFlat.new()
	_frame_style.bg_color = PEARL
	_frame_style.bg_color.a = 0.97
	_frame_style.border_color = TURQUOISE
	_frame_style.set_border_width_all(2)
	_frame_style.set_corner_radius_all(16)
	_frame_style.shadow_color = Color(0.015, 0.12, 0.16, 0.30)
	_frame_style.shadow_size = 12
	_frame_style.shadow_offset = Vector2(0.0, 4.0)
	_frame_style.content_margin_left = 18.0
	_frame_style.content_margin_right = 18.0
	_frame_style.content_margin_top = 5.0
	_frame_style.content_margin_bottom = 5.0

	_eyebrow_label = Label.new()
	_eyebrow_label.name = "CityBannerEyebrow"
	_eyebrow_label.text = "Y O U R   C I T Y"
	_eyebrow_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_eyebrow_label.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	_eyebrow_label.add_theme_font_size_override("font_size", 9)
	_eyebrow_label.add_theme_color_override("font_color", DEEP_TEAL)
	_eyebrow_label.add_theme_constant_override("font_spacing", 2)
	_eyebrow_label.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(_eyebrow_label)

	_city_label = Label.new()
	_city_label.name = "CityNameValue"
	_city_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_city_label.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	_city_label.text_direction = Control.TEXT_DIRECTION_AUTO
	_city_label.clip_text = true
	SymbolFontScript.add_fallback_to_font(CITY_CALLIGRAPHY_FONT)
	_city_label.add_theme_font_override("font", CITY_CALLIGRAPHY_FONT)
	_city_label.add_theme_color_override("font_color", DEEP_TEAL)
	_city_label.add_theme_color_override("font_shadow_color", Color(1.0, 1.0, 1.0, 0.9))
	_city_label.add_theme_constant_override("shadow_offset_x", 0)
	_city_label.add_theme_constant_override("shadow_offset_y", 1)
	_city_label.add_theme_constant_override("font_spacing", 1)
	_city_label.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(_city_label)

	_layout_banner()
	set_city_name("")

func set_city_name(value: String) -> void:
	var clean_name := value.strip_edges()
	var display_name := clean_name if not clean_name.is_empty() else "no name"
	visible = true
	if not is_instance_valid(_city_label):
		return
	_city_label.text = display_name
	var base_size := 27
	if display_name.length() > 19:
		base_size = 18
	elif display_name.length() > 14:
		base_size = 21
	elif display_name.length() > 10:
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
	var bounds := Rect2(Vector2.ZERO, size)
	draw_style_box(_frame_style, bounds)

	# Fine inner turquoise keyline and a pearl highlight keep the frame refined,
	# rather than turning it into a heavy opaque HUD plate.
	var inner := StyleBoxFlat.new()
	inner.bg_color = Color(0.0, 0.0, 0.0, 0.0)
	inner.border_color = Color(TURQUOISE, 0.36)
	inner.set_border_width_all(1)
	inner.set_corner_radius_all(11)
	draw_style_box(inner, Rect2(Vector2(5.0, 5.0), size - Vector2(10.0, 10.0)))
	draw_line(Vector2(22.0, 3.5), Vector2(size.x - 22.0, 3.5), Color(PEARL_HIGHLIGHT, 0.95), 1.2)

	# Small symmetrical jewel details provide a subtle fairytale/royal finish.
	var cy := size.y * 0.57
	for side in [-1.0, 1.0]:
		var cx: float = size.x * (0.5 + float(side) * 0.43)
		var diamond := PackedVector2Array([
			Vector2(cx, cy - 4.0), Vector2(cx + 4.0 * side, cy),
			Vector2(cx, cy + 4.0), Vector2(cx - 4.0 * side, cy)
		])
		draw_colored_polygon(diamond, SOFT_GOLD)
		draw_line(Vector2(cx - 13.0 * side, cy), Vector2(cx - 7.0 * side, cy), Color(TURQUOISE, 0.85), 1.3)
		draw_arc(Vector2(cx - 18.0 * side, cy), 3.0, 0.0, TAU, 16, Color(AQUA_LIGHT, 0.95), 1.2)
