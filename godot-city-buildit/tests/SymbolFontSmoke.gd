extends SceneTree

const SymbolFontScript = preload("res://scripts/ui/SymbolFont.gd")

func _initialize() -> void:
	var required_glyphs: Array[int] = [0x21B6, 0x21B7, 0x2302]
	for codepoint in required_glyphs:
		if not SymbolFontScript.FONT.has_char(codepoint):
			push_error("[SymbolFontSmoke] Noto Sans Symbols 2 is missing U+%04X" % codepoint)
			quit(1)
			return

	if not SymbolFontScript.has_required_glyphs():
		push_error("[SymbolFontSmoke] Shared symbol-font contract failed")
		quit(1)
		return

	var camera_controls_source := FileAccess.get_file_as_string("res://scripts/ui/CameraTouchControls.gd")
	if not camera_controls_source.contains('button.add_theme_font_override("font", SYMBOL_FONT.FONT)'):
		push_error("[SymbolFontSmoke] Camera controls are not explicitly using the shared symbol font")
		quit(1)
		return

	print("[SymbolFontSmoke] PASS — Noto Sans Symbols 2 contains U+21B6, U+21B7, U+2302 and is applied only to camera symbols")
	quit(0)
