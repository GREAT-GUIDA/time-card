extends Node2D

signal dismissed
const L := preload("res://interface_text.gd")
var board
const Tape := preload("res://run_record.gd")
var initial := {}
var events := []
var tick := 0
var frames: Array
const SEEK_TICKS := 1200
const CACHE_LIMIT := 24
var seek_cache := {}
var cursor := 0
var clock := 0.0
var duration := 0.0
var playing := true
var label: Label
var toggle: Button
var info: Dictionary
var hud: CanvasLayer
var playback_speed := 1.0
var speed_buttons: Array[Button] = []
var allow_space_slow := true

func setup_board(dark: bool):
	board=load("res://table.tscn").instantiate()
	board.replaying=true
	add_child(board)
	board.dark_theme=dark
	board.set_process(false)
	board.set_process_input(false)
	if not initial.is_empty(): restore_initial()

func setup(data: Dictionary, summary: Dictionary, font: Font, bold: Font, dark: bool):
	frames=data.get("frames",[])
	initial=data.get("initial",{})
	events=data.get("actions",[])
	info=summary
	duration=summary.duration
	setup_board(dark)
	hud = CanvasLayer.new()
	label = Label.new()
	var bar := ColorRect.new()
	hud.layer=20
	add_child(hud)
	bar.color=board.PAPER
	bar.position=Vector2(0,640)
	bar.size=Vector2(1120,60)
	hud.add_child(bar)
	label.position=Vector2(32,13)
	label.add_theme_font_override("font",font)
	label.add_theme_font_size_override("font_size",18)
	label.add_theme_color_override("font_color",board.INK)
	bar.add_child(label)
	preload("res://paper_button.gd").make(bar,font,bold,Rect2(260,6,96,42),"Q  −10s",seek_by.bind(-10.0))
	preload("res://paper_button.gd").make(bar,font,bold,Rect2(362,6,96,42),"E  +10s",seek_by.bind(10.0))
	var speeds := [board.MANUAL_SLOW_SPEED,1.0,board.MANUAL_FAST_SPEED]
	for i in speeds.size():
		var speed: float=speeds[i]
		var button := preload("res://paper_button.gd").make(bar,font,bold,Rect2(474+i*83,6,80,42),str(speed).trim_suffix(".0")+"×",set_speed.bind(speed))
		button.toggle_mode=true
		speed_buttons.append(button)
	set_speed(1.0)
	toggle=preload("res://paper_button.gd").make(bar,font,bold,Rect2(747,6,140,42),"暂停",toggle_play)
	preload("res://paper_button.gd").make(bar,font,bold,Rect2(900,6,170,42),"返回记录",func(): dismissed.emit())
	advance(0)

func restore_initial():
	board.focus_draw_locked=false
	board.encore_limit=-1
	var split_card: Dictionary = initial.definitions[board.Card.SPLIT_WITHDRAW]
	board.split_withdraw_seconds=initial.get("split_withdraw_seconds",5 if split_card.tier==board.Catalog.Tier.C else 10)
	board.partial_checkout=initial.get("partial_checkout",false)
	board.final_drain_target=2.0 if initial.hard_mode else 1.55
	board.charge_jump_deposit=initial.get("charge_jump_deposit",false)
	restore_board(initial)
	board.shop_purchases.clear()
	board.chosen_relic=-1
	board.selected=-1
	board.price=0
	board.shop_enter_left=0
	tick=0

func restore_board(snapshot: Dictionary):
	for field in snapshot:
		if field in ["rng","state"]: continue
		var value = snapshot[field]
		board.set(field,value.duplicate(true) if value is Array or value is Dictionary else value)
	board.card_rng.state=snapshot.rng
	board.state=snapshot.state
	board.reserve_green=board.green_level()

func remember_position():
	if board.state!="play" or seek_cache.has(tick): return
	var snapshot := {"state":board.state,"rng":board.card_rng.state}
	for field in Tape.FIELDS+["round_started_in_shop","opening_left","settle_left","hand_limit_revealed","effect_left","judged_balance","focus_draw_locked","encore_limit","charge_jump_deposit","final_drain_target","partial_checkout","split_withdraw_seconds"]:
		var value = board.get(field)
		snapshot[field]=value.duplicate(true) if value is Array or value is Dictionary else value
	if seek_cache.size()>=CACHE_LIMIT: seek_cache.erase(seek_cache.keys().min())
	seek_cache[tick]=[cursor,snapshot]

func seek_by(seconds: float):
	var target := clampf(clock+seconds,0,duration)
	if target==clock: return
	var was_playing := playing
	board.replay_seeking=true
	board.clear_played_card_animations()
	board.replay_tweens.clear()
	if target<clock:
		board.reset()
		cursor=0
		if not initial.is_empty():
			restore_initial()
			var nearest := 0
			var target_tick := floori(target/Tape.STEP+0.0000001)
			for cached_tick in seek_cache:
				if cached_tick<=target_tick: nearest=maxi(nearest,cached_tick)
			if nearest>0:
				tick=nearest
				cursor=seek_cache[nearest][0]
				restore_board(seek_cache[nearest][1])
	clock=target
	playing=was_playing and target<duration
	advance(0)
	board.replay_seeking=false

func apply_action(action: Array):
	match action[1]:
		"play": board.play_card(action[2])
		"keep": board.keep_card(action[2],action[3])
		"retrieve": board.retrieve_kept(action[2])
		"offer": board.shop_click(board.displayed_offer(action[2]).get_center())
		"replace": board.shop_click(board.replace_rect(action[2]).get_center())
		"undo": board.undo_purchase()
		"leave_shop": board.shop_click(board.EXIT_SHOP.get_center())
		"relic": board.relic_click(board.relic_card_rect(action[2]).get_center())
		"target": board.relic_click(board.relic_item_rect(action[2]).get_center())
		"relic_back": board.relic_click(Vector2(218,569))
		"claim": board.claim_relic()
		"debug_time": board.remaining+=10
		"resume_checkpoint":
			if action.size()>2: board.charge_jump_deposit=action[2]
			if action.size()>3: board.final_drain_target=action[3]
			if action.size()>4: board.partial_checkout=action[4]
			if action.size()>6:
				board.split_withdraw_seconds=action[5]
				board.definitions[board.Card.SPLIT_WITHDRAW]=action[6]
			if action.size()>7: board.definitions[board.Card.LOAN]=action[7]
			board.apply_checkpoint_timing()

func run_actions(target: int, cache_positions := true):
	while true:
		while cursor<events.size() and events[cursor][0]==tick:
			apply_action(events[cursor])
			cursor+=1
		if cache_positions and tick>0 and tick%SEEK_TICKS==0: remember_position()
		if tick>=target: return
		board.simulation_tick()
		tick+=1

func calculate_history_stats(data: Dictionary, summary: Dictionary) -> Dictionary:
	initial = data.get("initial",{})
	if initial.is_empty(): return stats_from_frames(data.get("frames",[]),summary)
	if not data.has("ticks"): return {}
	events = data.get("actions",[])
	hide()
	set_process(false)
	set_process_input(false)
	setup_board(false)
	board.replay_seeking = true
	board.recorder = Tape.new()
	var target: int = data.ticks
	while true:
		var deadline := Time.get_ticks_usec()+3000
		while tick<target and Time.get_ticks_usec()<deadline:
			run_actions(mini(tick+120,target),false)
		if tick>=target: break
		await get_tree().process_frame
	run_actions(target,false)
	if cursor!=events.size() or board.recorder.plays!=summary.get("plays",{}): return {}
	if board.round_number!=summary.round or board.stage!=summary.stage or absf(board.elapsed-summary.elapsed)>0.05: return {}
	if summary.result in ["victory","death"] and (board.state!="over" or board.won!=(summary.result=="victory")): return {}
	var stats := {"top_gain":board.recorder.top_gain(board.definitions)}
	if summary.result=="victory": stats["remaining"] = board.remaining
	return stats

# Frame-based recordings expose the net timer change at a recorded play.
func stats_from_frames(recorded_frames: Array, summary: Dictionary) -> Dictionary:
	if recorded_frames.is_empty(): return {}
	var stats := Tape.new()
	var definitions := {}
	var remaining := 0.0
	var result := {}
	for i in recorded_frames.size():
		var frame: Array = recorded_frames[i]
		var changes: Dictionary = frame[1]
		definitions = changes.get("definitions",definitions)
		remaining = changes.get("remaining",remaining)
		if summary.result=="victory" and changes.get("state")=="over" and changes.get("won",true):
			result["remaining"] = remaining
		if frame.size()<4: continue
		if i==0 or i+1>=recorded_frames.size(): return {}
		if recorded_frames[i-1][0]!=frame[0] or recorded_frames[i+1][0]!=frame[0]: return {}
		var card_id: int = frame[2] & 0x3ff
		stats.plays[card_id] = int(stats.plays.get(card_id,0))+1
		var gain: float = recorded_frames[i+1][1].get("remaining",remaining)-remaining
		if gain>0:
			if not definitions.has(card_id): return {}
			stats.card_seconds[card_id] = float(stats.card_seconds.get(card_id,0.0))+gain
	if stats.plays==summary.get("plays",{}): result["top_gain"] = stats.top_gain(definitions)
	return result

func set_speed(speed: float):
	playback_speed=speed
	for i in speed_buttons.size():
		speed_buttons[i].set_pressed_no_signal(is_equal_approx(speed,[board.MANUAL_SLOW_SPEED,1.0,board.MANUAL_FAST_SPEED][i]))

func _input(event):
	if not is_instance_valid(board) or not event is InputEventKey or not event.pressed or event.echo: return
	match event.keycode:
		KEY_SPACE,KEY_A:
			if not allow_space_slow: return
			set_speed(1.0 if playback_speed==board.MANUAL_SLOW_SPEED else board.MANUAL_SLOW_SPEED)
		KEY_D: set_speed(1.0 if playback_speed==board.MANUAL_FAST_SPEED else board.MANUAL_FAST_SPEED)
		KEY_S: set_speed(1.0)
		KEY_Q: seek_by(-10.0)
		KEY_E: seek_by(10.0)
		_: return
	get_viewport().set_input_as_handled()

func toggle_play():
	if clock>=duration:
		board.reset()
		if not initial.is_empty(): restore_initial()
		cursor=0
		clock=0
		playing=true
	else: playing=not playing
	advance(0)

func advance(delta: float):
	if playing: clock=minf(duration,clock+delta*playback_speed)
	if not initial.is_empty() and (playing or board.replay_seeking):
		run_actions(floori(clock/Tape.STEP+0.0000001))
		board.update_table_visuals(delta*playback_speed)
		if board.state=="over":
			if board.death_overlay:
				board.death_age=board.DEATH_REVEAL
				board.death_overlay.modulate.a=1
				board.death_panel.queue_redraw()
			if board.victory_view: board.victory_view.set_age(1)
	while cursor<frames.size() and frames[cursor][0]<=clock:
		var frame: Array=frames[cursor]
		var terminal: bool = frame[1].get("state","")=="over"
		for field in frame[1]:
			if terminal and field=="state": continue
			if field=="purchase_count":
				board.shop_purchases.clear()
				for i in int(frame[1][field]): board.shop_purchases.append({})
			else:
				var value = frame[1][field]
				board.set(field,value.duplicate(true) if value is Array or value is Dictionary else value)
		if terminal and board.state!="over":
			var line: String=board.death_line
			board.finish_game()
			board.death_line=line
			if board.death_overlay: board.death_overlay.modulate.a=1
			if board.victory_view: board.victory_view.set_age(1.0)
			board.death_age=board.DEATH_REVEAL
		if frame.size()>2:
			var index: int=frame[3]
			if index>=0 and index<board.hand.size():
				board.animate_play(frame[2],board.card_rect(index),index)
		cursor+=1
	if playing: board.advance_replay_tweens(delta*playback_speed)
	if clock>=duration: playing=false
	board.lift.resize(board.hand.size())
	for i in board.lift.size():
		if board.lift[i]==null: board.lift[i]=0.0
	if playing and initial.is_empty(): board.update_music(delta)
	board.music.set_voices_paused(not playing)
	board.update_speed_filter(playback_speed if playing else 1.0,delta)
	board.update_encounter_fx()
	board.queue_redraw()
	var caption:=L.t("回放") if not info.partial else L.t("存档后的回放")
	if clock>=duration:
		caption=L.t({"victory":"胜利","death":"死亡","abandoned":"已放弃","restart":"重开"}.get(info.result,"回放"))
	label.text="%s     %02d:%02d  /  %02d:%02d" % [caption,int(clock)/60,int(clock)%60,int(duration)/60,int(duration)%60]
	toggle.text=L.t("重播" if clock>=duration else "暂停" if playing else "继续")
