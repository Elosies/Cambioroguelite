extends RefCounted
class_name UiStyle
## Shared look for menus and HUD: terminal-style mono font, dark panels, blood-red accents.

const ACCENT := Color(0.85, 0.12, 0.1)
const TEXT := Color(0.88, 0.85, 0.78)
const DIM := Color(0.55, 0.53, 0.5)
const GOOD := Color(0.55, 0.85, 0.45)

static var _font: Font


static func font() -> Font:
	if _font == null:
		var f := SystemFont.new()
		f.font_names = PackedStringArray(["Consolas", "Lucida Console", "Courier New", "monospace"])
		f.antialiasing = TextServer.FONT_ANTIALIASING_NONE
		_font = f
	return _font


static func box(bg: Color, border: Color = Color(0, 0, 0, 0), width: int = 0, pad: int = 10) -> StyleBoxFlat:
	var s := StyleBoxFlat.new()
	s.bg_color = bg
	s.border_color = border
	s.set_border_width_all(width)
	s.set_content_margin_all(pad)
	return s


static func theme() -> Theme:
	var t := Theme.new()
	t.default_font = font()
	t.default_font_size = 18
	t.set_color("font_color", "Label", TEXT)
	for cls in ["Button", "LineEdit"]:
		t.set_color("font_color", cls, TEXT)
	t.set_color("font_hover_color", "Button", Color.WHITE)
	t.set_color("font_disabled_color", "Button", Color(0.4, 0.38, 0.36))
	t.set_stylebox("normal", "Button", box(Color(0.08, 0.07, 0.07, 0.95), Color(0.35, 0.1, 0.08), 2, 8))
	t.set_stylebox("hover", "Button", box(Color(0.18, 0.05, 0.04, 0.95), ACCENT, 2, 8))
	t.set_stylebox("pressed", "Button", box(Color(0.3, 0.05, 0.04, 0.95), ACCENT, 2, 8))
	t.set_stylebox("disabled", "Button", box(Color(0.05, 0.05, 0.05, 0.8), Color(0.15, 0.15, 0.15), 2, 8))
	t.set_stylebox("focus", "Button", box(Color(0, 0, 0, 0), Color(0.6, 0.2, 0.15), 1, 8))
	t.set_stylebox("normal", "LineEdit", box(Color(0.03, 0.03, 0.03, 0.95), Color(0.3, 0.28, 0.25), 2, 8))
	t.set_stylebox("focus", "LineEdit", box(Color(0, 0, 0, 0), ACCENT, 2, 8))
	t.set_stylebox("panel", "PanelContainer", box(Color(0.03, 0.03, 0.03, 0.88), Color(0.25, 0.08, 0.06), 2, 18))
	t.set_stylebox("panel", "ScrollContainer", box(Color(0, 0, 0, 0.4), Color(0.15, 0.15, 0.15), 1, 6))
	return t


static func label(text: String, size: int = 18, color: Color = TEXT) -> Label:
	var l := Label.new()
	l.text = text
	l.add_theme_font_size_override("font_size", size)
	l.add_theme_color_override("font_color", color)
	l.add_theme_color_override("font_outline_color", Color.BLACK)
	l.add_theme_constant_override("outline_size", 6)
	l.mouse_filter = Control.MOUSE_FILTER_IGNORE
	return l


static func button(text: String, on_press: Callable, size: int = 18) -> Button:
	var b := Button.new()
	b.text = text
	b.add_theme_font_size_override("font_size", size)
	b.pressed.connect(func():
		Sfx.play("click")
		on_press.call())
	return b
