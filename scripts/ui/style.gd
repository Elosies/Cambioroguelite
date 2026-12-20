extends RefCounted
class_name UiStyle
## Shared look for menus and HUD: terminal-style mono font, dark panels, blood-red accents.

const ACCENT := Color(0.85, 0.12, 0.1)
const TEXT := Color(0.88, 0.85, 0.78)
const DIM := Color(0.55, 0.53, 0.5)
const GOOD := Color(0.55, 0.85, 0.45)

const MENU_STYLE_BLOODLINE := "bloodline"
const MENU_STYLE_LEDGER := "ledger"
const MENU_STYLE_TICKET := "ticket"
const MENU_STYLE_BLACK_GLASS := "black_glass"

const MENU_STYLES := {
	MENU_STYLE_BLOODLINE: {
		"panel": "res://assets/panels/menu_bloodline.svg",
		"title_color": Color(0.85, 0.12, 0.1),
		"title_size": 84,
		"demo_color": Color(1.0, 0.9, 0.2),
		"demo_size": 24,
		"tagline_color": Color(0.62, 0.59, 0.55),
		"tagline_size": 20,
		"heading_color": Color(0.88, 0.3, 0.25),
		"heading_size": 26,
		"body_color": Color(0.88, 0.85, 0.78),
		"body_size": 18,
	},
	MENU_STYLE_LEDGER: {
		"panel": "res://assets/panels/menu_ledger.svg",
		"title_color": Color(0.9, 0.82, 0.68),
		"title_size": 76,
		"demo_color": Color(0.77, 0.3, 0.26),
		"demo_size": 18,
		"tagline_color": Color(0.68, 0.62, 0.54),
		"tagline_size": 18,
		"heading_color": Color(0.88, 0.42, 0.34),
		"heading_size": 21,
		"body_color": Color(0.83, 0.78, 0.69),
		"body_size": 16,
	},
	MENU_STYLE_TICKET: {
		"panel": "res://assets/panels/menu_ticket.svg",
		"title_color": Color(0.88, 0.14, 0.12),
		"title_size": 88,
		"demo_color": Color(0.96, 0.72, 0.55),
		"demo_size": 24,
		"tagline_color": Color(0.82, 0.43, 0.36),
		"tagline_size": 18,
		"heading_color": Color(0.96, 0.86, 0.76),
		"heading_size": 30,
		"body_color": Color(0.88, 0.82, 0.74),
		"body_size": 18,
	},
	MENU_STYLE_BLACK_GLASS: {
		"panel": "res://assets/panels/menu_black_glass.svg",
		"title_color": Color(0.91, 0.85, 0.79),
		"title_size": 78,
		"demo_color": Color(0.78, 0.28, 0.25),
		"demo_size": 20,
		"tagline_color": Color(0.62, 0.68, 0.68),
		"tagline_size": 18,
		"heading_color": Color(0.85, 0.78, 0.73),
		"heading_size": 25,
		"body_color": Color(0.73, 0.78, 0.78),
		"body_size": 17,
	},
}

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


static func apply_menu_style(menu: Control, style_name: String) -> void:
	if not MENU_STYLES.has(style_name):
		push_error("Unknown menu style: %s" % style_name)
		return
	var style: Dictionary = MENU_STYLES[style_name]
	var texture := load(style.panel) as Texture2D
	if texture == null:
		push_error("Could not load menu panel texture: %s" % style.panel)
		return

	var panel_style := StyleBoxTexture.new()
	panel_style.texture = texture
	panel_style.texture_margin_left = 28
	panel_style.texture_margin_top = 28
	panel_style.texture_margin_right = 28
	panel_style.texture_margin_bottom = 28
	panel_style.set_content_margin_all(20)
	for path in ["Margin/Col/ModePanel", "Margin/Col/SoloPanel", "Margin/Col/CharPanel"]:
		var panel := menu.get_node_or_null(path) as PanelContainer
		if panel != null:
			panel.add_theme_stylebox_override("panel", panel_style)

	_set_label_style(menu, "Margin/Col/Title", style.title_color, style.title_size, 3)
	_set_label_style(menu, "Margin/Col/Demo", style.demo_color, style.demo_size, 2)
	_set_label_style(menu, "Margin/Col/Tagline", style.tagline_color, style.tagline_size, 3)
	for path in [
		"Margin/Col/ModePanel/V/Blurb",
		"Margin/Col/SoloPanel/V/Heading",
		"Margin/Col/SoloPanel/V/SeedLabel",
		"Margin/Col/SoloPanel/V/SoloStats",
		"Margin/Col/CharPanel/V/Heading",
		"Margin/Col/CharPanel/V/CharDesc",
		"Margin/Col/CharPanel/V/WhoLabel",
		"Margin/Col/CharPanel/V/HatLabel",
	]:
		_set_label_style(menu, path, style.body_color, style.body_size, 2)
	for path in [
		"Margin/Col/SoloPanel/V/Heading",
		"Margin/Col/CharPanel/V/Heading",
	]:
		_set_label_style(menu, path, style.heading_color, style.heading_size, 3)


static func _set_label_style(menu: Control, path: String, color: Color, size: int, outline: int) -> void:
	var label := menu.get_node_or_null(path) as Label
	if label == null:
		return
	label.add_theme_color_override("font_color", color)
	label.add_theme_color_override("font_outline_color", Color(0.02, 0.01, 0.01, 0.9))
	label.add_theme_font_size_override("font_size", size)
	label.add_theme_constant_override("outline_size", outline)


## The shared theme lives in res://ui/theme.tres so it can be edited in the Godot editor.
static func theme() -> Theme:
	return load("res://ui/theme.tres")


## Hooks up a button placed in a scene: click sound, then the callback.
static func wire(b: Button, on_press: Callable) -> void:
	b.pressed.connect(func():
		Sfx.play("click")
		on_press.call())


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
	b.custom_minimum_size.y = 44
	b.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
	b.add_theme_font_size_override("font_size", size)
	b.pressed.connect(func():
		Sfx.play("click")
		on_press.call())
	return b
