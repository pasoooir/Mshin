extends RefCounted
## Shared symbol-only font resource. Language fonts remain independent.
const FONT: Font = preload("res://assets/fonts/NotoSansSymbols2-Regular.ttf")
const FALLBACK_FONT: Font = preload("res://assets/fonts/DejaVuSans-Symbols.ttf")

static func get_font() -> Font:
	FONT.set_fallbacks([FALLBACK_FONT])
	return FONT

const REQUIRED_CAMERA_GLYPHS: Array[int] = [
	0x21B6, # ANTICLOCKWISE TOP SEMICIRCLE ARROW
	0x21B7, # CLOCKWISE TOP SEMICIRCLE ARROW
	0x2302, # HOUSE
]

static func missing_required_glyphs() -> Array[int]:
	get_font()
	var missing: Array[int] = []
	for codepoint in REQUIRED_CAMERA_GLYPHS:
		if not FONT.has_char(codepoint) and not FALLBACK_FONT.has_char(codepoint):
			missing.append(codepoint)
	return missing

static func has_required_glyphs() -> bool:
	return missing_required_glyphs().is_empty()
