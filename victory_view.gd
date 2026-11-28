extends Node2D

signal action_selected(action: String)
const ButtonStyle := preload("res://paper_button.gd")
const L := preload("res://interface_text.gd")
const Death := preload("res://death_encounter.gd")
const PAPER := Color("#f5f3eb")
const INK := Color("#232c31")
const MUTED := Color("#526061")
var font: Font
var stats: String
var hard := false
var progress := 0.0
var controls := Node2D.new()
var challenge_button: Button

func setup(normal: Font,bold: Font,elapsed: float,round_number: int,hard_mode: bool):
	font = normal
	hard = hard_mode
	stats = L.t("困难模式" if hard else "普通模式")+"    /    "+L.t("已坚持 %.1f 秒    /    第 %d 回合") % [elapsed,round_number]
	add_child(controls)
	var actions := ["重开","查看卡组","主界面"] if hard else ["主界面","查看卡组","重开","挑战困难模式"]
	var widths := [150,172,200] if hard else [136,152,122,204]
	var row_width := 12.0*(actions.size()-1)
	for width in widths: row_width += width
	var x := (1120.0-row_width)/2
	for i in actions.size():
		var title: String = actions[i]
		var button := ButtonStyle.make(controls,font,bold,Rect2(x,516,widths[i],50),title,action_selected.emit.bind(title),i==actions.size()-1)
		if title=="挑战困难模式": challenge_button = button
		x += widths[i]+12
	set_age(0)

func set_hard_available(available: bool):
	if challenge_button:
		challenge_button.disabled = not available
		challenge_button.mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND if available else Control.CURSOR_ARROW

func set_age(age: float):
	progress = smoothstep(0.0,0.78,age)
	controls.visible = progress>0.04
	controls.modulate.a = progress
	controls.position.y = 9*(1-progress)
	queue_redraw()

func _draw():
	var accent: Color = Death.COLORS[Death.ACCEPT]
	var origin := Vector2(560,273)
	draw_arc(origin,79,PI,TAU,90,accent,2,true)
	var span := 480.0
	draw_line(origin-Vector2(span,0),origin+Vector2(span,0),accent,2,true)
	for i in 5:
		draw_circle(origin+Vector2((i-2)*26,33),3,Death.COLORS[i],true,-1,true)
	draw_string(font,Vector2(0,383),L.t("你超越了时间"),HORIZONTAL_ALIGNMENT_CENTER,1120,49,Color(INK,progress))
	draw_string(font,Vector2(0,437),stats,HORIZONTAL_ALIGNMENT_CENTER,1120,17,Color(MUTED,progress))
	var note := L.t("你通关了，感谢你的游玩！" if hard else "困难模式中有更多内容和挑战！")
	draw_string(font,Vector2(80,652),note,HORIZONTAL_ALIGNMENT_RIGHT,960,15,Color(MUTED,0.82*progress))
