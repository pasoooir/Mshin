extends RefCounted
## Shared symbol-only font resource. Language fonts remain independent.
const FONT: Font = preload("res://assets/fonts/NotoSansSymbols2-Regular.ttf")

const REQUIRED_CAMERA_GLYPHS: Array[int] = [
	0x21B6, # ANTICLOCKWISE TOP SEMICIRCLE ARROW
	0x21B7, # CLOCKWISE TOP SEMICIRCLE ARROW
	0x2302, # HOUSE
]

static func has_required_glyphs() -> bool:
	for codepoint in REQUIRED_CAMERA_GLYPHS:
		if not FONT.has_char(codepoint):
			return false
	return true
