extends RefCounted
## Shared symbol-only font resource. Language fonts remain independent.
const FONT: Font = preload("res://assets/fonts/NotoSansSymbols2-Regular.ttf")
const FALLBACK_FONT: Font = preload("res://assets/fonts/DejaVuSans-Symbols.ttf")

const REQUIRED_CAMERA_GLYPHS: Array[int] = [
	0x21B6, # ANTICLOCKWISE TOP SEMICIRCLE ARROW
	0x21B7, # CLOCKWISE TOP SEMICIRCLE ARROW
	0x2302, # HOUSE
]

## Every non-ASCII UI symbol used by HUDs, forms, nested rows and dialogs.
const REQUIRED_UI_GLYPHS: Array[int] = [
	0x2013, # EN DASH
	0x2022, # BULLET
	0x00D7, # MULTIPLICATION SIGN
	0x00B7, # MIDDLE DOT
	0x2014, # EM DASH
	0x2039, # SINGLE LEFT-POINTING ANGLE QUOTATION MARK
	0x00A7, # SECTION SIGN
	0x203A, # SINGLE RIGHT-POINTING ANGLE QUOTATION MARK
	0x2192, # RIGHTWARDS ARROW
	0x21BB, # CLOCKWISE OPEN CIRCLE ARROW
	0x2715, # MULTIPLICATION X
	0x2605, # BLACK STAR
	0x2606, # WHITE STAR
	0x2026, # HORIZONTAL ELLIPSIS
	0x2716, # HEAVY MULTIPLICATION X
	0x2212, # MINUS SIGN
	0x00B2, # SUPERSCRIPT TWO
	0xFF0B, # FULLWIDTH PLUS SIGN
	0x2713, # CHECK MARK
]

static func get_font() -> Font:
	FONT.set_fallbacks([FALLBACK_FONT])
	return FONT


## Add the symbol font after the target font, preserving its primary glyphs and
## any existing fallback chain. This never replaces a language font.
static func add_fallback_to_font(target_font: Font) -> bool:
	if target_font == null or target_font == FONT:
		return false
	var fallbacks: Array[Font] = target_font.get_fallbacks()
	var symbol_font := get_font()
	if not fallbacks.has(symbol_font):
		fallbacks.push_front(symbol_font)
	target_font.set_fallbacks(fallbacks)
	return target_font.get_fallbacks().has(symbol_font)


## Install once at the main scene's _enter_tree boundary, before any UI child
## enters the tree. ThemeDB's default font remains the primary font.
static func install_global_fallback() -> bool:
	return add_fallback_to_font(ThemeDB.fallback_font)


static func missing_required_glyphs() -> Array[int]:
	get_font()
	var missing: Array[int] = []
	for codepoint in REQUIRED_CAMERA_GLYPHS + REQUIRED_UI_GLYPHS:
		if not FONT.has_char(codepoint) and not FALLBACK_FONT.has_char(codepoint):
			missing.append(codepoint)
	return missing


static func has_required_glyphs() -> bool:
	return missing_required_glyphs().is_empty()
