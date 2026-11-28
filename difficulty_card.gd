extends BaseButton

const Face := preload("res://card_face.gd")
const L := preload("res://interface_text.gd")
const Catalog := preload("res://card_catalog.gd")
const CARD_SIZE := Vector2(226,312)
var hard := false
var locked := false
var font: Font
var bold: Font
var lift := 0.0

func setup(is_hard: bool, normal_font: Font, bold_font: Font):
	hard = is_hard
	font = normal_font
	bold = bold_font
	size = CARD_SIZE
	pivot_offset = size/2
	mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND
	accessibility_name = L.t("困难模式" if hard else "普通模式")

func set_locked(value: bool):
	locked = value
	disabled = locked
	focus_mode = Control.FOCUS_NONE if locked else Control.FOCUS_ALL
	mouse_default_cursor_shape = Control.CURSOR_ARROW if locked else Control.CURSOR_POINTING_HAND
	self_modulate.a = 0.56 if locked else 1.0
	queue_redraw()

func _process(delta: float):
	var target := 1.0 if not disabled and (is_hovered() or has_focus()) else 0.0
	lift = lerpf(lift,target,1-exp(-20*delta))
	queue_redraw()

func _draw():
	var accent: Color = Catalog.CARDS[Catalog.Id.CURSE].color if hard else Color("#bed3bf")
	var r := Rect2(Vector2(0,-8*lift),size)
	var ink := Face.INK
	draw_rect(Rect2(Vector2(3,4),size),Color(ink,0.13))
	draw_rect(r,Color("#fffdf5"))
	draw_rect(r,Face.MINT if has_focus() else ink,false,2 if lift>0.2 else 1,true)
	var art := Rect2(r.position+Vector2(7,7),Vector2(size.x-14,115))
	draw_rect(art,accent)
	var c := art.get_center()
	draw_circle(c,26,ink,true,-1,true)
	if hard:
		Face.draw_icon(self,c,24,Catalog.CARDS[Catalog.Id.CURSE].icon,accent)
	else:
		draw_line(c+Vector2(-10,-13),c+Vector2(10,-13),accent,2,true)
		draw_line(c+Vector2(-10,13),c+Vector2(10,13),accent,2,true)
		for side in [-1,1]:
			draw_polyline(PackedVector2Array([c+Vector2(8*side,-12),c+Vector2(8*side,-8),c+Vector2(1*side,0),c+Vector2(8*side,8),c+Vector2(8*side,12)]),accent,2,true)
	var p := r.position+Vector2(14,0)
	draw_string(bold,p+Vector2(0,166),L.t("困难模式" if hard else "普通模式"),HORIZONTAL_ALIGNMENT_LEFT,-1,29,ink)
	var width := size.x-28
	if locked:
		draw_multiline_string(font,p+Vector2(0,202),L.t("通关普通模式后解锁"),HORIZONTAL_ALIGNMENT_LEFT,width,16,-1,ink)
		return
	var rules := [
		L.t("时间消耗率增长更快"),
		L.t("每阶段开始时，在卡组中加入 2 张诅咒"),
		L.t("Boss 战每回合开始时，失去 20% 剩余时间"),
		L.t("卡池中出现新的卡牌")
	] if hard else [
		L.t("常规的游戏体验，"),
		L.t("时间消耗率随阶段增长"),
		L.t("手牌数量没有上限")
	]
	var paragraph := TextParagraph.new()
	paragraph.width = width
	for text_size in range(16,9,-1):
		paragraph.clear()
		paragraph.add_string("\n".join(rules),font,text_size,"en" if L.english else "zh")
		if paragraph.get_size().y<=119: break
	paragraph.draw(get_canvas_item(),p+Vector2(0,181),ink)
