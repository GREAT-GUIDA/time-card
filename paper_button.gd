extends RefCounted

const L := preload("res://interface_text.gd")
const GREEN := Color("#215f4f")
const PAPER := Color("#f5f3e9")
const FAINT := Color("#b9c1ad")
const INK := Color("#1c302c")

static func box(fill: Color, edge: Color) -> StyleBoxFlat:
	var style := StyleBoxFlat.new()
	style.bg_color = fill
	style.border_color = edge
	style.set_border_width_all(1)
	style.content_margin_left = 18
	style.content_margin_right = 16
	return style

static func make(parent: Node,font: Font,bold: Font,r: Rect2, title: String, action: Callable, primary := false) -> Button:
	var b := Button.new()
	b.position = r.position
	b.size = r.size
	b.text = L.t(title)
	b.mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND
	b.add_theme_font_override("font",bold if primary else font)
	b.add_theme_font_size_override("font_size",22 if primary else 17)
	for state in ["normal","hover","pressed","focus"]:
		var fill := GREEN if primary else PAPER
		var edge := GREEN if primary else FAINT
		if state=="hover": fill = Color("#31745d") if primary else Color("#e2e8d9")
		if state=="pressed": fill = Color("#1a4439") if primary else Color("#d2dfcd")
		var style := box(fill,edge)
		if state=="focus":
			style.draw_center = false
			style.border_color = Color("#9db977")
			style.set_border_width_all(2)
		b.add_theme_stylebox_override(state,style)
	for key in ["font_color","font_hover_color","font_pressed_color","font_focus_color"]:
		b.add_theme_color_override(key,PAPER if primary else INK)
	b.button_down.connect(SoundDesk.cue.bind("click"))
	b.pressed.connect(action)
	parent.add_child(b)
	return b

