extends Control

signal dismissed
const Face := preload("res://card_face.gd")
const L := preload("res://interface_text.gd")
const Relics := preload("res://relic_catalog.gd")
const INK := Face.INK
const MUTED := Color("#526061")
var font: Font
var cards: Array
var relics: Array
var columns := 3
var advance_seconds := 0
var closing := false
var fade: Tween
var scroll := preload("res://album_scroll.gd").new()
var surface := Node2D.new()
var foil_atlas := preload("res://card_print.gd").new()
var hover := -1
var lift := PackedFloat32Array()

func close():
	if closing: return
	closing = true
	if fade: fade.kill()
	mouse_filter = Control.MOUSE_FILTER_STOP
	for child in get_children():
		if child is Control: child.mouse_filter = Control.MOUSE_FILTER_IGNORE
	fade = create_tween().set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_IN)
	fade.tween_property(self,"modulate:a",0.0,0.10)
	fade.tween_callback(queue_free)


func setup(normal: Font, bold: Font, entries: Array, owned: Array, advance: int):
	modulate.a = 0.0
	fade = create_tween().set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_OUT)
	fade.tween_property(self,"modulate:a",1.0,0.12)
	font = normal
	for entry in entries:
		for copy in int(entry.count): cards.append(entry)
	relics = owned.duplicate()
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	advance_seconds = advance
	columns = 5 if relics.is_empty() else 3
	lift.resize(cards.size())
	add_child(foil_atlas)
	scroll.position = Vector2(115,161)
	scroll.size = Vector2(890 if relics.is_empty() else 562,406)
	scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	add_child(scroll)
	var bar := scroll.get_v_scroll_bar()
	bar.custom_minimum_size.x = 8
	for key in ["scroll","grabber","grabber_highlight","grabber_pressed"]:
		var style := StyleBoxFlat.new()
		style.bg_color = Color("#dce0d3") if key=="scroll" else Color("#889e90")
		bar.add_theme_stylebox_override(key,style)
	var sheet := Control.new()
	sheet.custom_minimum_size = Vector2(columns*176-4,ceili(float(cards.size())/columns)*248+6)
	sheet.mouse_filter = Control.MOUSE_FILTER_IGNORE
	scroll.add_child(sheet)
	sheet.add_child(surface)
	surface.draw.connect(draw_deck)
	preload("res://paper_button.gd").make(self,font,bold,Rect2(890,89,110,42),"关闭",dismissed.emit).grab_focus()

func card_rect(slot: int) -> Rect2:
	return Rect2(4+(slot%columns)*176,Face.HOVER_LIFT+3+floori(float(slot)/columns)*248,168,231)

func _process(delta: float):
	if closing or not surface.is_inside_tree(): return
	var previous := hover
	hover = -1
	if get_viewport().gui_get_hovered_control()==scroll:
		var mouse := surface.get_local_mouse_position()
		for i in cards.size():
			var hitbox := card_rect(i)
			hitbox.position.y -= lift[i]
			hitbox.size.y += lift[i]
			if hitbox.has_point(mouse):
				hover = i
				break
	var changed := previous!=hover
	for i in cards.size():
		var target := Face.HOVER_LIFT if i==hover else 0.0
		if lift[i]==target: continue
		lift[i] = target if absf(target-lift[i])<0.05 else lerpf(lift[i],target,1-exp(-24*delta))
		changed = true
	if changed: surface.queue_redraw()

func draw_deck():
	for i in cards.size():
		var card: Dictionary = cards[i]
		var r := card_rect(i)
		r.position.y -= lift[i]
		var active := i==hover
		var print_art := foil_atlas.draw_print.bind(card.definition.color,card.get("seconds_factor",1),active) if card.enhanced else Callable()
		Face.art(surface,font,r,card.id,card.definition,"",active,false,false,false,card.fraction,print_art)
		Face.body(surface,font,r,card.definition.title,card.description,INK,card.extra,card.original,card.enhanced,card.inactive)
		if card.get("dimmed",false): surface.draw_rect(r,Color("f5f3eb60"))

func _draw():
	draw_rect(Rect2(Vector2.ZERO,size),Color("#172822a8"))
	draw_rect(Rect2(88,65,944,530),Color("#f5f3eb"))
	draw_rect(Rect2(88,65,944,530),INK,false,1)
	draw_string(font,Vector2(119,122),L.t("卡组"),HORIZONTAL_ALIGNMENT_LEFT,-1,29,INK)
	draw_string(font,Vector2(236,120),L.t("共 %d 张") % cards.size(),HORIZONTAL_ALIGNMENT_LEFT,-1,17,MUTED)
	draw_line(Vector2(119,145),Vector2(1000,145),Color("#b9c1ad"))
	if relics.is_empty(): return
	draw_line(Vector2(703,163),Vector2(703,565),Color("#b9c1ad"))
	draw_string(font,Vector2(728,188),L.t("遗物"),HORIZONTAL_ALIGNMENT_LEFT,-1,21,INK)
	for i in relics.size():
		var data: Array = Relics.DATA[relics[i]]
		var y := 201+i*110
		draw_rect(Rect2(729,y,38,38),Color("#dee5d8"))
		Relics.draw_icon(self,relics[i],Vector2(748,y+19),INK)
		draw_string(font,Vector2(781,y+26),Relics.display_name(relics[i]),HORIZONTAL_ALIGNMENT_LEFT,-1,18,INK)
		var effect := L.t(data[1])
		if relics[i]==Relics.Id.ADVANCE: effect = effect % advance_seconds
		draw_multiline_string(font,Vector2(729,y+60),effect,HORIZONTAL_ALIGNMENT_LEFT,270,16,-1,MUTED)
