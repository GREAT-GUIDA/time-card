extends Node2D

const L := preload("res://interface_text.gd")
const Catalog := preload("res://card_catalog.gd")
const Relics := preload("res://relic_catalog.gd")
const Game := preload("res://table.tscn")
const Records := preload("res://run_record.gd")
const Checkpoint := preload("res://run_checkpoint.gd")
const PAPER := Color("#f5f3e9")
const INK := Color("#1c302c")
const GREEN := Color("#215f4f")
const FAINT := Color("#b9c1ad")
const FIELD := Color("#e6eadb")
const Face := preload("res://card_face.gd")
const ALBUM_COLUMNS := 5
const ALBUM_ROW_HEIGHT := 263
var album_scroll: ScrollContainer
var album_surface: Node2D
var album_lift := PackedFloat32Array()
var show_stats := false
var album_picks := {}
var album_plays := {}
var confirmation: ColorRect
var confirmation_fade: Tween
var confirmation_closing := false
var history_layer: CanvasLayer
var player
var album_hover := -1
var album_ids := Catalog.album_order()
var relic_ids := Relics.available_ids()

var profile := preload("res://profile.gd").new()
var game
var saved_run := Checkpoint.read()
var screen := "home"
var difficulty_cards: Array[BaseButton] = []
var difficulty_tween: Tween
var leaving_difficulty := false
var spread := 0.0
var title_progress := 0.0
var title_opacity := 1.0
var ui := Control.new()
var font := SystemFont.new()
var bold := SystemFont.new()
var clock := 0.0
var drift := Vector2.ZERO
var music_sample := AudioStreamPlayer.new()
var sample_fade: Tween
var night := CanvasLayer.new()

func _ready():
	Input.use_accumulated_input = false
	font.font_names = PackedStringArray(["Microsoft YaHei UI","sans-serif"])
	bold.font_names = font.font_names
	bold.font_weight = 700
	add_child(ui)
	ui.mouse_filter = Control.MOUSE_FILTER_IGNORE
	L.english = profile.setting("language","zh")=="en"
	music_sample.bus = "Music"
	music_sample.stream = preload("res://audio/music/track_5.ogg")
	add_child(music_sample)
	SoundDesk.volume("Music",music_volume())
	SoundDesk.volume("Effects",profile.setting("effects_volume",65))
	night.layer = 100
	add_child(night)
	var filter := ColorRect.new()
	filter.mouse_filter = Control.MOUSE_FILTER_IGNORE
	filter.material = ShaderMaterial.new()
	filter.material.shader = preload("res://night_palette.gdshader")
	var capture := BackBufferCopy.new()
	capture.copy_mode = BackBufferCopy.COPY_MODE_VIEWPORT
	night.add_child(capture)
	night.add_child(filter)
	filter.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	night.visible = profile.setting("dark",false)
	show_opening_letter()
	build()

func show_opening_letter():
	var layer := CanvasLayer.new()
	layer.layer = 110
	add_child(layer)
	var cover := TextureRect.new()
	cover.texture = preload("res://letter_splash.png")
	cover.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	cover.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_COVERED
	layer.add_child(cover)
	cover.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	set_process_unhandled_key_input(false)
	await RenderingServer.frame_post_draw
	var window := get_window()
	if OS.has_feature("windows") and window.size.x<=64 and window.size.y<=64:
		window.borderless = false
		window.size = window.content_scale_size
		window.move_to_center()
	if profile.setting("fullscreen",false): set_fullscreen(true)
	await RenderingServer.frame_post_draw
	var fade := create_tween()
	fade.tween_interval(0.5)
	fade.tween_property(cover,"modulate:a",0.0,0.85).set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_IN_OUT)
	fade.tween_callback(layer.queue_free)
	fade.tween_callback(set_process_unhandled_key_input.bind(true))

func _process(delta):
	profile.flush()
	if screen=="game": return
	if is_instance_valid(player):
		player.advance(delta)
		return
	if screen in ["album","relic_album"]: update_album_hover(delta)
	clock += delta
	drift = drift.lerp((get_local_mouse_position()-Vector2(560,350))/560,1-exp(-4*delta))
	queue_redraw()

func _exit_tree():
	profile.flush()

func music_volume() -> float:
	return profile.setting("music_volume",profile.setting("volume",100))

func displayed_music_volume() -> float:
	return 0.0 if profile.setting("muted",false) else music_volume()

func set_fullscreen(on: bool):
	DisplayServer.window_set_mode(DisplayServer.WINDOW_MODE_FULLSCREEN if on else DisplayServer.WINDOW_MODE_WINDOWED)

func begin(hard_mode := false):
	music_sample.stop()
	var restoring := not is_instance_valid(game) and not saved_run.is_empty()
	if hard_mode and not restoring and not profile.hard_unlocked:
		open("difficulty")
		return
	if not is_instance_valid(game):
		game = Game.instantiate()
		game.recorder = Records.new()
		game.hard_mode = hard_mode
		game.hard_available = profile.hard_unlocked
		add_child(game)
		game.cards_visible.connect(profile.observe)
		game.relics_visible.connect(profile.observe_relics)
		game.mute_changed.connect(func(value): profile.configure("muted",value))
		game.menu_requested.connect(return_home)
		game.run_abandoned.connect(return_home.bind(true))
		game.difficulty_requested.connect(return_home.bind(true,"difficulty"))
		game.checkpoint_reached.connect(func(where: String): Checkpoint.write(game,where))
		game.run_finished.connect(on_run_finished)
	game.music.muted = profile.setting("muted",false)
	game.dark_theme = night.visible
	game.allow_space_slow = profile.setting("allow_slow",true)
	if not game.allow_space_slow and game.manual_speed==game.MANUAL_SLOW_SPEED: game.manual_speed = 1.0
	game.show()
	game.process_mode = Node.PROCESS_MODE_INHERIT
	if restoring:
		Checkpoint.restore(game,saved_run)
		saved_run = {}
	else:
		game.resume_game()
	screen = "game"
	ui.hide()
	queue_redraw()

func on_run_finished():
	game.recorder.finish(game,"victory" if game.won else "death")
	if game.won and not game.hard_mode:
		profile.unlock_hard()
		game.hard_available = true
	Checkpoint.clear()

func return_home(abandon := false, destination := "home"):
	if abandon and not game.recorder.finished: game.recorder.finish(game,"abandoned")
	game.suspend_to_menu()
	if abandon or game.state=="over":
		Checkpoint.clear()
		saved_run = {}
	else:
		saved_run = Checkpoint.read()
	game.queue_free()
	game = null
	open(destination)

func open(destination: String):
	music_sample.stop()
	var from_home := screen=="home" and destination=="difficulty"
	var to_home := screen=="difficulty" and destination=="home"
	if from_home:
		var buttons := ui.get_children()
		for i in buttons.size():
			var old := buttons[i] as Button
			if old==null: continue
			if old.has_meta("reveal"): old.get_meta("reveal").kill()
			old.reparent(self)
			old.disabled = true
			old.mouse_filter = Control.MOUSE_FILTER_IGNORE
			var exit := old.create_tween().set_parallel(true)
			exit.tween_property(old,"modulate:a",0.0,0.10).set_delay(0.025*i)
			exit.tween_property(old,"position:x",old.position.x-12,0.16).set_delay(0.025*i)
			exit.chain().tween_callback(old.queue_free)
	screen = destination
	build()
	if to_home:
		for i in ui.get_child_count():
			var home_button := ui.get_child(i) as Button
			home_button.set_meta("reveal",reveal_menu_button(home_button,0.035*i))

func reveal_menu_button(control: Button, delay: float):
	var x := control.position.x
	control.position.x += 12
	control.modulate.a = 0.0
	var tween := control.create_tween().set_parallel(true).set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_OUT)
	tween.tween_property(control,"position:x",x,0.19).set_delay(delay)
	tween.tween_property(control,"modulate:a",1.0,0.14).set_delay(delay)
	return tween

func button(r: Rect2,title: String,action: Callable,primary := false) -> Button:
	return preload("res://paper_button.gd").make(ui,font,bold,r,title,action,primary)

func build():
	difficulty_cards.clear()
	album_lift.resize(relic_ids.size() if screen=="relic_album" else album_ids.size())
	album_lift.fill(0)
	album_hover = -1
	for child in ui.get_children():
		ui.remove_child(child)
		child.queue_free()
	ui.show()
	if screen=="home":
		if is_instance_valid(game) or not saved_run.is_empty():
			var hard: bool = game.hard_mode if is_instance_valid(game) else saved_run.hard_mode
			button(Rect2(76,389,339,62),"继续困难模式    →" if hard else "继续游戏    →",begin,true)
		else:
			button(Rect2(76,389,339,62),"开始游戏    →",open.bind("difficulty"),true)
		button(Rect2(76,467,188,46),"卡牌图鉴",open.bind("album"))
		button(Rect2(276,467,139,46),"设置",open.bind("settings"))
	elif screen=="difficulty":
		build_difficulty()
	else:
		button(Rect2(908,46,150,42),"←   主界面",open.bind("home"))
		if screen=="settings":
			build_settings()
		elif screen in ["album","relic_album"]:
			if screen=="album":
				refresh_stats()
				var toggle := button(Rect2(870,138,188,42),"统计 · 开" if show_stats else "统计 · 关",toggle_stats)
				toggle.toggle_mode = true
				toggle.set_pressed_no_signal(show_stats)
			archive_tabs()
			build_album_scroll()
		elif screen=="records":
			archive_tabs()
			build_history()
	queue_redraw()

func archive_tabs():
	var tabs := [["album","卡牌图鉴"],["records","游戏记录"]]
	if has_seen_available_relic(): tabs.append(["relic_album","遗物图鉴"])
	for i in tabs.size():
		var tab: Array = tabs[i]
		var control := button(Rect2(270+i*163,46,150,42),tab[1],open.bind(tab[0]))
		if tab[0]==screen:
			control.add_theme_stylebox_override("normal",preload("res://paper_button.gd").box(FIELD,GREEN))
			control.mouse_filter=Control.MOUSE_FILTER_IGNORE
			control.focus_mode=Control.FOCUS_NONE

func build_difficulty():
	leaving_difficulty = false
	spread = 0.0
	title_progress = 0.0
	title_opacity = 1.0
	var back := button(Rect2(76,389,150,46),"←   主界面",leave_difficulty)
	back.set_meta("reveal",reveal_menu_button(back,0.17))
	difficulty_tween = create_tween().set_parallel(true).set_trans(Tween.TRANS_CUBIC).set_ease(Tween.EASE_OUT)
	difficulty_tween.tween_property(self,"spread",1.0,0.30)
	difficulty_tween.tween_property(self,"title_progress",1.0,0.40).set_trans(Tween.TRANS_LINEAR)
	for i in 2:
		var card := preload("res://difficulty_card.gd").new()
		card.setup(i==1,font,bold)
		card.set_locked(i==1 and not profile.hard_unlocked)
		ui.add_child(card)
		difficulty_cards.append(card)
		card.position = Vector2(782,369)-card.size/2
		card.rotation = -0.12 if i==0 else 0.12
		card.modulate.a = 0
		card.pressed.connect(leave_difficulty.bind(i))
		difficulty_tween.tween_property(card,"position",Vector2(536+i*250,213),0.30)
		difficulty_tween.tween_property(card,"rotation",0.0,0.30)
		difficulty_tween.tween_property(card,"modulate:a",1.0,0.12)

func leave_difficulty(choice_index := -1):
	if leaving_difficulty or (choice_index==1 and not profile.hard_unlocked): return
	leaving_difficulty = true
	difficulty_tween.kill()
	difficulty_tween = create_tween().set_parallel(true).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_IN_OUT)
	var back := ui.get_child(0) as Button
	var reveal: Tween = back.get_meta("reveal")
	reveal.kill()
	back.disabled = true
	difficulty_tween.tween_property(back,"position:x",back.position.x-12,0.16)
	difficulty_tween.tween_property(back,"modulate:a",0.0,0.12)
	if choice_index<0:
		difficulty_tween.tween_property(self,"spread",0.0,0.23)
		difficulty_tween.tween_property(self,"title_progress",0.0,0.34).set_trans(Tween.TRANS_LINEAR)
	else:
		difficulty_tween.tween_property(self,"title_opacity",0.0,0.23)
	if choice_index>=0: SoundDesk.cue("paper")
	for i in difficulty_cards.size():
		var card := difficulty_cards[i]
		card.disabled = true
		var target := card.position+Vector2.UP*92 if i==choice_index else Vector2(782,369)-card.size/2
		difficulty_tween.tween_property(card,"position",target,0.23)
		difficulty_tween.tween_property(card,"modulate:a",0.0,0.17)
	if choice_index>=0: difficulty_tween.chain().tween_callback(begin.bind(choice_index==1))
	else: difficulty_tween.chain().tween_callback(open.bind("home"))

func has_seen_available_relic() -> bool:
	return relic_ids.any(func(id): return profile.seen_relics.has(id))

func scroll_style(color: Color) -> StyleBoxFlat:
	var style := StyleBoxFlat.new()
	style.bg_color = color
	return style

func build_album_scroll():
	album_scroll = preload("res://album_scroll.gd").new()
	album_scroll.position = Vector2(60,199)
	album_scroll.size = Vector2(1000,424)
	album_scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	ui.add_child(album_scroll)
	var bar := album_scroll.get_v_scroll_bar()
	bar.custom_minimum_size.x = 10
	bar.add_theme_stylebox_override("scroll",scroll_style(FIELD))
	for key in ["grabber","grabber_highlight","grabber_pressed"]:
		bar.add_theme_stylebox_override(key,scroll_style(FAINT if key=="grabber" else GREEN))
	var content := Control.new()
	var last := album_rect(album_lift.size()-1)
	content.custom_minimum_size = Vector2(975,last.end.y+12)
	content.mouse_filter = Control.MOUSE_FILTER_IGNORE
	album_scroll.add_child(content)
	album_surface = Node2D.new()
	content.add_child(album_surface)
	album_surface.draw.connect(draw_relic_album if screen=="relic_album" else draw_album_cards)

func _unhandled_key_input(event):
	if not event.pressed or event.echo: return
	if is_instance_valid(history_layer):
		if event.keycode==KEY_ESCAPE: close_history_detail()
		return
	if event.keycode in [KEY_F4,KEY_F5]:
		var unlock: bool = event.keycode==KEY_F5
		if unlock:
			profile.observe(Catalog.CARDS.keys())
			profile.observe_relics(relic_ids)
			profile.unlock_hard()
			profile.flush()
		else:
			profile.reset_unlocks()
		if is_instance_valid(game):
			game.hard_available = unlock
			if is_instance_valid(game.victory_view): game.victory_view.set_hard_available(unlock)
		if screen=="difficulty" and not leaving_difficulty:
			difficulty_cards[1].set_locked(not unlock)
		elif screen=="relic_album" and not unlock:
			open("album")
		elif screen=="album":
			var scroll := album_scroll.scroll_vertical
			build()
			album_scroll.set_deferred("scroll_vertical",scroll)
		elif screen=="relic_album":
			album_surface.queue_redraw()
		queue_redraw()
		get_viewport().set_input_as_handled()
		return
	if screen=="game": return
	if event.keycode==KEY_ESCAPE:
		if screen=="home": get_tree().quit()
		elif screen=="difficulty": leave_difficulty()
		else: open("home")
	elif event.keycode==KEY_ENTER and screen=="home" and get_viewport().gui_get_focus_owner()==null:
		if is_instance_valid(game) or not saved_run.is_empty(): begin()
		else: open("difficulty")
	else: return
	get_viewport().set_input_as_handled()

func words(pos: Vector2, value: String, size_px: int, col := INK, heavy := false):
	draw_string(bold if heavy else font,pos,L.t(value),HORIZONTAL_ALIGNMENT_LEFT,-1,size_px,col)

func _draw():
	if screen=="game" or is_instance_valid(player): return
	draw_rect(Rect2(0,0,1120,700),PAPER)
	draw_line(Vector2(60,638),Vector2(1060,638),FAINT)
	words(Vector2(61,667),"made by 初悦",13,Color("#677569"))
	words(Vector2(988,667),"for Divank",13,Color("#677569"))
	match screen:
		"home","difficulty": draw_home()
		"records": header("游戏记录")
		"album": draw_album()
		"relic_album": header("遗物图鉴")
		"settings":
			header("设置")
			draw_rect(Rect2(62,208,507,390),FIELD)
			draw_rect(Rect2(588,208,470,390),Color("#edece2"))
			words(Vector2(86,252),"声音",25,GREEN,true)
			words(Vector2(613,252),"显示",25,GREEN,true)
			for i in 2:
				var y := 300+82*i
				words(Vector2(86,y),["音乐音量","音效音量"][i],17)
				words(Vector2(486,y),"%d%%" % (displayed_music_volume() if i==0 else profile.setting("effects_volume",65)),16,GREEN)
			draw_line(Vector2(86,439),Vector2(544,439),FAINT)
			words(Vector2(86,484),"操作",24,GREEN,true)
			words(Vector2(86,551),"允许空格减速",18)
			for i in 3: words(Vector2(614,321+i*103),["语言","配色","显示模式"][i],18)
	if screen=="difficulty" and title_opacity<1.0:
		draw_rect(Rect2(0,0,1120,700),Color(PAPER,1.0-title_opacity))

func build_settings():
	for i in 2:
		var slider := preload("res://volume_slider.gd").new()
		slider.position = Vector2(81,303+82*i)
		slider.size = Vector2(465,42)
		slider.value = displayed_music_volume() if i==0 else profile.setting("effects_volume",65)
		ui.add_child(slider)
		slider.value_changed.connect(change_volume.bind(i))
		slider.drag_ended.connect(preview_volume.bind(i))
	var allow: bool = profile.setting("allow_slow",true)
	choice(Vector2(339,519),["关","开"],int(allow),func(index): profile.configure("allow_slow",index==1); build())
	choice(Vector2(798,289),["中文","English"],int(L.english),func(index): L.english = index==1; profile.configure("language","en" if L.english else "zh"); build())
	choice(Vector2(798,392),["亮色","暗色"],int(night.visible),func(index): night.visible = index==1; profile.configure("dark",night.visible); build())
	var full := DisplayServer.window_get_mode()==DisplayServer.WINDOW_MODE_FULLSCREEN
	choice(Vector2(798,495),["窗口","全屏"],int(full),func(index): set_fullscreen(index==1); profile.configure("fullscreen",index==1); build())


func preview_volume(changed: bool,index: int):
	if not changed: return
	if index==1:
		SoundDesk.cue("paper")
		return
	if sample_fade: sample_fade.kill()
	music_sample.volume_db = -30
	music_sample.play(15.0)
	sample_fade = create_tween()
	sample_fade.tween_property(music_sample,"volume_db",-4.0,0.12)
	sample_fade.tween_interval(1.0)
	sample_fade.tween_property(music_sample,"volume_db",-45.0,0.32)
	sample_fade.tween_callback(music_sample.stop)

func change_volume(value: float,index: int):
	SoundDesk.volume("Music" if index==0 else "Effects",value)
	profile.configure("music_volume" if index==0 else "effects_volume",int(value))
	if index==0 and value>0 and profile.setting("muted",false): profile.configure("muted",false)

func choice(pos: Vector2,items: Array,selected_index: int,choose: Callable):
	for i in items.size():
		var b := button(Rect2(pos+Vector2(i*99,0),Vector2(99,46)),items[i],choose.bind(i),i==selected_index)
		b.add_theme_font_size_override("font_size",16)
		for state in ["normal","hover","pressed","focus"]:
			var style := b.get_theme_stylebox(state)
			style.content_margin_left = 6
			style.content_margin_right = 6

func header(title: String):
	words(Vector2(61,74),"TIME CARD",18,GREEN,true)
	draw_line(Vector2(60,105),Vector2(1060,105),FAINT)
	words(Vector2(60,184),title,49,INK,true)

func draw_home():
	words(Vector2(75,89),"TIME  /  CARD",23,GREEN,true)
	draw_line(Vector2(76,114),Vector2(1044,114),FAINT)
	var progress := title_progress if screen=="difficulty" else 0.0
	var opacity := title_opacity if screen=="difficulty" else 1.0
	var home_alpha := 1.0-smoothstep(0.0,0.52,progress)
	var choice_alpha := smoothstep(0.44,1.0,progress)
	if home_alpha*opacity>0.001:
		var offset := Vector2.UP*(1.0-home_alpha)*9
		words(Vector2(69,293)+offset,"时间牌桌",76,Color(INK,home_alpha*opacity),true)
		words(Vector2(78,341)+offset,"用手牌存取时间，在倒计时中坚持更久。",19,Color(GREEN,home_alpha*opacity))
	if choice_alpha*opacity>0.001:
		var y := 293+10*(1.0-choice_alpha)-8*(1.0-opacity)
		words(Vector2(69,y),"选择难度",48 if L.english else 68,Color(INK,choice_alpha*opacity),true)
	draw_rect(Rect2(505,139,541,468),FIELD)
	for i in 53:
		var x := 516+i*10
		draw_line(Vector2(x,596),Vector2(x,586 if i%5==0 else 592),FAINT)
	var center := Vector2(782,369)+drift.limit_length(1)*5
	var back_scale := 1.0-spread if screen=="difficulty" else 1.0
	if back_scale<0.01: return
	for i in 3:
		var shift := [Vector2(-67,11),Vector2(62,9),Vector2(0,-1)][i] as Vector2
		var angle := [-0.23,0.21,-0.045][i] as float
		draw_set_transform(center+shift*back_scale,angle+sin(clock*0.5)*0.006,Vector2(back_scale,1))
		var r := Rect2(-104,-153,208,306)
		var pigment: Color = [Color("#bacdc0"),Color("#ecc29b"),GREEN][i]
		draw_rect(Rect2(r.position+Vector2(4,5),r.size),Color(INK,0.12))
		draw_rect(r,pigment)
		draw_rect(r,INK,false,1.5,true)
		draw_rect(r.grow(-9),Color(PAPER,0.65),false,1,true)
		if i<2:
			for j in 14:
				var y := -124+j*19
				draw_line(Vector2(-88,y),Vector2(88,y),Color(INK,0.15))
		else:
			words(Vector2(-77,-111),"T",19,PAPER,true)
			draw_arc(Vector2.ZERO,70,0,TAU,96,Color("#9db498"),1,true)
			for j in 60:
				var n := Vector2.UP.rotated(j*TAU/60)
				draw_line(n*73,n*(80 if j%5==0 else 76),Color("#aec4a5"),1,true)
			draw_line(Vector2(-35,-48),Vector2(35,-48),PAPER,3,true)
			draw_line(Vector2(-35,48),Vector2(35,48),PAPER,3,true)
			for side in [-1,1]:
				draw_polyline(PackedVector2Array([Vector2(side*30,-44),Vector2(side*28,-31),Vector2(side*3,-3),Vector2(side*3,3),Vector2(side*28,31),Vector2(side*30,44)]),PAPER,2,true)
			var pulse := (1+sin(clock*0.7))*0.5
			var top := -25.0-pulse*6
			draw_colored_polygon(PackedVector2Array([Vector2(top+4,top),Vector2(-top-4,top),Vector2(0,-4)]),Color("#dfc986"))
			draw_colored_polygon(PackedVector2Array([Vector2(-27,42),Vector2(27,42),Vector2(0,26-pulse*5)]),Color("#dfc986"))
			draw_dashed_line(Vector2(0,3),Vector2(0,23),Color("#dfc986"),1,3)
			words(Vector2(45,129),"TC",14,PAPER,true)
	draw_set_transform(Vector2.ZERO,0,Vector2.ONE)

func draw_album():
	header("卡牌图鉴")
	var discovered := album_ids.filter(func(id): return profile.seen.has(id)).size()
	words(Vector2(350,181),L.t("已见 %d / %d") % [discovered,album_ids.size()],18,GREEN)

func draw_album_cards():
	for slot in album_ids.size():
		var id: int = album_ids[slot]
		var card: Dictionary = Catalog.CARDS[id]
		var known := profile.seen.has(id)
		var r := album_rect(slot)
		r.position.y -= album_lift[slot]
		Face.art(album_surface,font,r,id,card,"%02d" % (slot+1),slot==album_hover,false,false,false,Face.base_seconds(id)/8.0)
		if not show_stats:
			Face.body(album_surface,font,r,card.title if known else "未知",card.description if known else "？",Face.INK)
			continue
		album_surface.draw_rect(r.grow(-1),Color(0.97,0.96,0.91,0.42))
		var start := r.position+Vector2(13,139)
		album_surface.draw_string(bold,start,L.t(card.title if known else "未知"),HORIZONTAL_ALIGNMENT_LEFT,r.size.x-26,21,INK)
		album_surface.draw_line(start+Vector2(0,10),start+Vector2(r.size.x-26,10),FAINT)
		for row in 2:
			var y := start+Vector2(0,38+row*31)
			album_surface.draw_string(font,y,L.t("选取次数" if row==0 else "打出次数"),HORIZONTAL_ALIGNMENT_LEFT,88,15,INK)
			album_surface.draw_string(bold,y,str((album_picks if row==0 else album_plays).get(id,0)),HORIZONTAL_ALIGNMENT_RIGHT,r.size.x-26,21,GREEN)


func draw_relic_album():
	for slot in relic_ids.size():
		var id: int = relic_ids[slot]
		var item: Array = Relics.DATA[id]
		var r := album_rect(slot)
		r.position.y -= album_lift[slot]
		var ink := GREEN if slot==album_hover else INK
		album_surface.draw_rect(Rect2(r.position+Vector2(2,3),r.size),Color("#d2d2c6"))
		album_surface.draw_rect(r,Color("#fffdf5"))
		album_surface.draw_rect(r,ink,false,2 if slot==album_hover else 1)
		var seal := Rect2(r.position+Vector2(14,14),Vector2(41,41))
		album_surface.draw_rect(seal,FIELD)
		Relics.draw_icon(album_surface,id,seal.get_center(),GREEN)
		album_surface.draw_string(bold,r.position+Vector2(68,43),Relics.display_name(id),HORIZONTAL_ALIGNMENT_LEFT,-1,21,INK)
		var effect := "获得等同于下一阶段前四个回合总时长的时间。" if id==Relics.Id.ADVANCE else str(item[1])
		if not profile.seen_relics.has(id): effect = "？"
		album_surface.draw_multiline_string(font,r.position+Vector2(16,86),L.t(effect),HORIZONTAL_ALIGNMENT_LEFT,r.size.x-32,16,-1,INK)

func album_rect(slot: int) -> Rect2:
	if screen=="relic_album":
		return Rect2(3+(slot%3)*328,19+floori(float(slot)/3)*157,312,137)
	return Rect2(3+(slot%ALBUM_COLUMNS)*200,19+floori(float(slot)/ALBUM_COLUMNS)*ALBUM_ROW_HEIGHT,168,231)

func update_album_hover(delta: float):
	var mouse := album_surface.get_local_mouse_position()
	var inside := album_scroll.get_global_rect().has_point(get_global_mouse_position())
	var previous := album_hover
	album_hover = -1
	for slot in album_lift.size() if inside else 0:
		var hitbox := album_rect(slot)
		hitbox.position.y -= album_lift[slot]
		hitbox.size.y += album_lift[slot]
		if hitbox.has_point(mouse): album_hover = slot
	var changed := previous!=album_hover
	for slot in album_lift.size():
		var target := Face.HOVER_LIFT if album_hover==slot else 0.0
		if album_lift[slot]==target: continue
		album_lift[slot] = target if absf(target-album_lift[slot])<0.05 else lerpf(album_lift[slot],target,1-exp(-24*delta))
		changed = true
	if changed: album_surface.queue_redraw()

func toggle_stats():
	show_stats = not show_stats
	var offset := album_scroll.scroll_vertical
	build()
	album_scroll.set_deferred("scroll_vertical",offset)

func refresh_stats():
	album_picks.clear()
	album_plays.clear()
	var rows := Records.list_runs()
	var current: Dictionary = saved_run.get("recording",{})
	if not current.is_empty() and not rows.any(func(row): return row.id==current.id):
		rows.append(current)
	for row in rows:
		for id in row.picks: album_picks[id]=int(album_picks.get(id,0))+int(row.picks[id])
		for id in row.plays: album_plays[id]=int(album_plays.get(id,0))+int(row.plays[id])

func history_label(parent: Control, pos: Vector2, value: String, size_px: int, color: Color, heavy := false) -> Label:
	var item := Label.new()
	item.position = pos
	item.mouse_filter = Control.MOUSE_FILTER_IGNORE
	item.text = L.t(value)
	item.add_theme_font_override("font",bold if heavy else font)
	item.add_theme_font_size_override("font_size",size_px)
	item.add_theme_color_override("font_color",color)
	parent.add_child(item)
	return item

func history_time(info: Dictionary) -> String:
	var value := "%.1f s" % info.elapsed
	if info.result=="victory" and info.has("remaining"): value += " + %.1f s" % info.remaining
	return value

func show_history_gain(stat: Control, card: Dictionary):
	if card.is_empty():
		history_label(stat,Vector2(4,15),"—",16,GREEN)
		return
	var mark := Node2D.new()
	mark.position = Vector2(21,23)
	stat.add_child(mark)
	mark.draw.connect(Face.draw_icon.bind(mark,Vector2.ZERO,22,card.icon,Color.BLACK))
	history_label(stat,Vector2(49,12),card.title,18,GREEN,true)

func calculate_history_stats(pending: Array):
	for entry in pending:
		var stat: Control = entry[0]
		if not is_instance_valid(stat) or not stat.is_inside_tree(): return
		var info: Dictionary = entry[1]
		var time_label: Label = entry[2]
		var data = Records.read(Records.DIR+info.id+".run")
		if data is Dictionary:
			var replay := preload("res://record_player.gd").new()
			stat.add_child(replay)
			var computed: Dictionary = await replay.calculate_history_stats(data,info)
			replay.queue_free()
			if not stat.is_inside_tree(): return
			if not computed.is_empty() and FileAccess.file_exists(Records.DIR+info.id+".info"):
				info.merge(computed)
				Records.store(Records.DIR+info.id+".info",info)
		time_label.text = history_time(info)
		if not entry[3]: show_history_gain(stat,info.get("top_gain",{}))

func build_history():
	var rows := Records.list_runs()
	if rows.is_empty():
		history_label(ui,Vector2(64,238),"还没有已结束的游戏",22,GREEN)
		return
	var scroll := preload("res://album_scroll.gd").new()
	scroll.position=Vector2(60,215)
	scroll.size=Vector2(1000,404)
	scroll.horizontal_scroll_mode=ScrollContainer.SCROLL_MODE_DISABLED
	ui.add_child(scroll)
	var content := Control.new()
	content.custom_minimum_size=Vector2(978,rows.size()*80)
	scroll.add_child(content)
	var pending := []
	for i in rows.size():
		var info: Dictionary = rows[i]
		var y := i*80
		var line := ColorRect.new()
		line.color=FAINT
		line.position=Vector2(0,y)
		line.size=Vector2(975,1)
		content.add_child(line)
		var result := str({"victory":"胜利","death":"死亡","restart":"重开","abandoned":"已放弃"}.get(info.result,""))
		history_label(content,Vector2(8,y+9),L.t(result)+"  ·  "+L.t("困难模式" if info.hard else "普通模式"),19,GREEN,true)
		history_label(content,Vector2(8,y+40),info.date,14,INK)
		history_label(content,Vector2(215,y+10),L.t("阶段 %02d   /   第 %d 回合") % [info.stage,info.round],18,INK)
		var time_label := history_label(content,Vector2(215,y+40),history_time(info),15,GREEN)
		var stat := Control.new()
		stat.position = Vector2(425,y+17)
		stat.size = Vector2(220,46)
		stat.mouse_filter = Control.MOUSE_FILTER_IGNORE
		content.add_child(stat)
		var has_gain := info.has("top_gain")
		if has_gain: show_history_gain(stat,info.top_gain)
		if not has_gain or (info.result=="victory" and not info.has("remaining")):
			pending.append([stat,info,time_label,has_gain])
		preload("res://paper_button.gd").make(content,font,bold,Rect2(650,y+18,148,42),"查看卡组",history_detail.bind(info,false))
		preload("res://paper_button.gd").make(content,font,bold,Rect2(808,y+18,122,42),"回放",history_detail.bind(info,true),true)
		var remove := preload("res://paper_button.gd").make(content,font,bold,Rect2(940,y+22,34,34),"×",confirm_history_delete.bind(info,scroll))
		remove.accessibility_name = L.t("删除")
		for state in ["normal","hover","pressed"]:
			remove.add_theme_stylebox_override(state,StyleBoxEmpty.new())
		remove.add_theme_font_size_override("font_size",24)
		remove.add_theme_color_override("font_color",Color("#737c73"))
		remove.add_theme_color_override("font_hover_color",Color("#984637"))
		var focus := remove.get_theme_stylebox("focus") as StyleBoxFlat
		focus.content_margin_left = 0
		focus.content_margin_right = 0
		remove.size = Vector2(34,34)
	if not pending.is_empty(): calculate_history_stats.call_deferred(pending)

func confirm_history_delete(info: Dictionary, scroll: ScrollContainer):
	if is_instance_valid(history_layer): return
	history_layer = CanvasLayer.new()
	history_layer.layer = 12
	add_child(history_layer)
	var scrim := ColorRect.new()
	confirmation = scrim
	ui.process_mode = Node.PROCESS_MODE_DISABLED
	scrim.color = Color("#172822a8")
	history_layer.add_child(scrim)
	scrim.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	var panel := Panel.new()
	panel.position = Vector2(354,272)
	panel.size = Vector2(412,156)
	panel.add_theme_stylebox_override("panel",preload("res://paper_button.gd").box(PAPER,INK))
	scrim.add_child(panel)
	var prompt := history_label(panel,Vector2(25,22),"删除这条记录及其回放？",20,INK,true)
	preload("res://paper_button.gd").make(panel,font,bold,Rect2(168,90,100,40),"取消",close_history_detail).grab_focus()
	preload("res://paper_button.gd").make(panel,font,bold,Rect2(282,90,105,40),"删除",func():
		if confirmation_closing: return
		var error := Records.delete_run(info.id)
		if error!=OK:
			prompt.text = L.t("删除记录失败，请重试。")
			return
		var offset := scroll.scroll_vertical
		await dismiss_confirmation()
		build()
		for child in ui.get_children():
			if child is ScrollContainer: child.set_deferred("scroll_vertical",offset)
	,true)
	scrim.modulate.a = 0.0
	confirmation_fade = scrim.create_tween().set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_OUT)
	confirmation_fade.tween_property(scrim,"modulate:a",1.0,0.12)

func dismiss_confirmation():
	confirmation_closing = true
	confirmation_fade.kill()
	confirmation_fade = confirmation.create_tween().set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_IN)
	confirmation_fade.tween_property(confirmation,"modulate:a",0.0,0.10)
	await confirmation_fade.finished
	history_layer.queue_free()
	history_layer = null
	confirmation = null
	confirmation_closing = false
	ui.process_mode = Node.PROCESS_MODE_INHERIT

func history_detail(info: Dictionary, watch: bool):
	if is_instance_valid(history_layer): return
	var data = Records.read(Records.DIR+info.id+".run")
	if not data is Dictionary: return
	history_layer = CanvasLayer.new()
	history_layer.layer=12
	add_child(history_layer)
	if watch:
		player=preload("res://record_player.gd").new()
		player.allow_space_slow=profile.setting("allow_slow",true)
		history_layer.add_child(player)
		player.setup(data,info,font,bold,night.visible)
		player.dismissed.connect(close_history_detail)
	else:
		var popup := preload("res://deck_popup.gd").new()
		history_layer.add_child(popup)
		popup.setup(font,bold,data.get("entries_en",data.entries) if L.english else data.entries,data.relics,data.advance)
		popup.dismissed.connect(close_history_detail)
	ui.hide()

func close_history_detail():
	if is_instance_valid(confirmation):
		if not confirmation_closing: dismiss_confirmation()
		return
	if is_instance_valid(history_layer): history_layer.queue_free()
	history_layer=null
	player=null
	ui.show()
	queue_redraw()
