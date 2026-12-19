class_name pixelThemeHelper
extends RefCounted

# Shared medieval iron-and-gold pixel UI palette and widget builders for menus and hub screens.

# --- Color Palette ---
const colBgDark: Color = Color(0.06, 0.08, 0.11, 1.0)
const colPanelBg: Color = Color(0.09, 0.11, 0.16, 0.94)
const colCardBg: Color = Color(0.11, 0.14, 0.20, 0.95)
const colPanelBorder: Color = Color(0.46, 0.52, 0.62, 0.92)
const colGold: Color = Color(0.96, 0.80, 0.30, 1.0)
const colGoldDark: Color = Color(0.62, 0.48, 0.16, 1.0)
const colCyan: Color = Color(0.32, 0.86, 1.0, 1.0)
const colEmerald: Color = Color(0.28, 0.82, 0.42, 1.0)
const colCrimson: Color = Color(0.88, 0.26, 0.26, 1.0)
const colPurple: Color = Color(0.76, 0.42, 1.0, 1.0)
const colMuted: Color = Color(0.70, 0.75, 0.84, 1.0)

# --- Shared Widget & StyleBox Builders ---

static func makeLabel(textStr: String, fontSize: int, color: Color) -> Label:
	var lbl: Label = Label.new()
	lbl.text = textStr
	lbl.add_theme_font_size_override("font_size", fontSize)
	lbl.add_theme_color_override("font_color", color)
	return lbl

static func makePanelStyle(bg: Color, border: Color, borderWidth: int = 2, pad: int = 10) -> StyleBoxFlat:
	var sb: StyleBoxFlat = StyleBoxFlat.new()
	sb.bg_color = bg
	sb.border_color = border
	sb.set_border_width_all(borderWidth)
	sb.set_corner_radius_all(3)
	sb.content_margin_left = pad
	sb.content_margin_right = pad
	sb.content_margin_top = pad
	sb.content_margin_bottom = pad
	return sb

static func makeButtonStyle(bg: Color, border: Color, borderWidth: int = 2, padH: int = 10, padV: int = 6) -> StyleBoxFlat:
	var sb: StyleBoxFlat = StyleBoxFlat.new()
	sb.bg_color = bg
	sb.border_color = border
	sb.set_border_width_all(borderWidth)
	sb.set_corner_radius_all(3)
	sb.content_margin_left = padH
	sb.content_margin_right = padH
	sb.content_margin_top = padV
	sb.content_margin_bottom = padV
	return sb

static func makeActionButton(labelText: String, minSize: Vector2, bgColor: Color, borderColor: Color, fontSize: int, padH: int = 10, padV: int = 6) -> Button:
	var btn: Button = Button.new()
	btn.text = labelText
	btn.custom_minimum_size = minSize
	btn.add_theme_font_size_override("font_size", fontSize)
	btn.add_theme_color_override("font_color", Color.WHITE)
	btn.add_theme_color_override("font_hover_color", colGold)
	btn.add_theme_stylebox_override("normal", makeButtonStyle(bgColor, borderColor, 2, padH, padV))
	btn.add_theme_stylebox_override("hover", makeButtonStyle(bgColor.lightened(0.14), colGold, 2, padH, padV))
	btn.add_theme_stylebox_override("pressed", makeButtonStyle(bgColor.darkened(0.16), colGold, 2, padH, padV))
	btn.add_theme_stylebox_override("disabled", makeButtonStyle(Color(0.12, 0.13, 0.16, 0.72), Color(0.28, 0.30, 0.36, 0.72), 1, padH, padV))
	return btn
