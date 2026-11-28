extends Node2D

const L := preload("res://interface_text.gd")
var dark_theme := false
var allow_space_slow := true
const Catalog := preload("res://card_catalog.gd")
const Card := Catalog.Id
const CARD_GLOW := preload("res://card_glow.tres")
const Clock := preload("res://round_clock.gd")
const QUICK_DEPOSIT_SECONDS := 5
const Shop := preload("res://shop_offers.gd")
const RunRandom := preload("res://run_random.gd")

const PAPER = Color("#f5f3eb")
const INK = Color("#232c31")
const MUTED = Color("#526061")
const Relics := preload("res://relic_catalog.gd")
const Relic := Relics.Id
signal menu_requested
signal run_abandoned
signal difficulty_requested
signal checkpoint_reached(screen: String)
signal run_finished
signal cards_visible(cards: Array)
signal relics_visible(relics: Array)
signal mute_changed(value: bool)

func report_visible_cards(cards: Array):
	var visible_ids := []
	for card in cards:
		var id := card_type(card)
		if Catalog.CARDS.has(id): visible_ids.append(id)
	cards_visible.emit(visible_ids)

const PAUSE_ACTIONS := {"回到游戏":Rect2(359,361,402,49),"主界面":Rect2(359,422,128,41),"重开":Rect2(496,422,128,41),"放弃游戏":Rect2(633,422,128,41)}
const DEATH_ACTIONS := {"主界面":Rect2(251,464,194,50),"查看卡组":Rect2(462,464,194,50),"重开":Rect2(673,464,195,50)}
var pressed_action := ""

func modal_mouse(event: InputEventMouseButton):
	var pos: Vector2 = make_input_local(event).position
	var hit_action := ""
	for action in DEATH_ACTIONS:
		if DEATH_ACTIONS[action].has_point(pos): hit_action = action
	if event.pressed:
		pressed_action = hit_action
		if hit_action!="": play_cue("click")
	else:
		var activate := hit_action!="" and hit_action==pressed_action
		pressed_action = ""
		if activate: activate_action(hit_action)
	get_viewport().set_input_as_handled()

var recorder: RefCounted
const Tape := preload("res://run_record.gd")
var replaying := false
var charge_jump_deposit := true
var replay_seeking := false

func play_cue(key: String):
	if not replay_seeking: SoundDesk.cue(key)

var tick_budget := 0.0
var replay_tweens: Array[Tween] = []

func activate_action(action: String):
	if replaying: return
	match action:
		"挑战困难模式":
			if state=="over" and won and not hard_mode and hard_available:
				hard_mode = true
				reset()
				resume_game()
		"回到游戏": resume_game()
		"查看卡组": open_deck_popup()
		"主界面": menu_requested.emit()
		"放弃游戏":
			if state=="pause": run_abandoned.emit()
		"重开":
			if hard_mode and not hard_available:
				difficulty_requested.emit()
				return
			reset()
			resume_game()

const Face := preload("res://card_face.gd")
const FUSED := 1000
# Bits 0–9 identify the card, 10–11 count Enthralled plays, 12–13 store its discount, 14 an inscription,
# 15 a permanent curse, 16–31 seconds doublings, 32 onward the time added by Death Knell.
const INSCRIBED := 1 << 14
const PERMANENT_CURSE := Card.CURSE | (1 << 15)
# Curses have no discount. Reuse a transient bit stripped by deck_id() so
# the shop groups these copies with ordinary permanent curses, including undo.
const STAGE_OPENING_CURSE := PERMANENT_CURSE | (1 << 12)
const FREE_PLAY := 1 << 31
const DOUBLE_SECONDS := 1 << 16
const CURSE_GAIN_UNIT := 1 << 32
const ENTHRALLED_PLAY := 1 << 10
var mercy_stacks := 0

func seconds_factor(id: int) -> int:
	return 1 << ((id >> 16) & 0x7fff) if id>=0 else 1

func temporary_curse(id: int) -> bool:
	return card_type(id)==Card.CURSE and (id & (1 << 15))==0

const INSCRIPTION_INK := Color("#166244")

func deck_id(card: int) -> int:
	return card & ~(3 << 12) if card >= 0 else card

const CARD_TYPE_MASK := 0x3FF

func enthralled_plays(id: int) -> int:
	return (id >> 10) & 3

func card_type(card: int) -> int:
	return card & CARD_TYPE_MASK if card>=0 else card

func discount_steps(card: int) -> int:
	return (card >> 12) & 3

func discounted_card(id: int, steps: int) -> int:
	return deck_id(id) | (clampi(steps,0,2) << 12)

var claimed_advance := 0
var owned_relics: Array = []
var relic_offers: Array = []
var chosen_relic := -1
var relic_targets: Array = []
var inscription_relic := -1
var components: Array = []
var definitions := Catalog.CARDS.duplicate()
var moving_slot := 0
var single_slot := 0

var font := SystemFont.new()
var hand: Array = []
const HARD_HAND_LIMIT := 10
const HAND_LIMIT_PULSE := 0.62
var hand_limit_revealed := false
var hand_limit_feedback := 0.0
var return_slot_reserved := false
const KEEP_SLOT := Rect2(900,386,168,231)
var kept: Array = []
var deck: Array = []
var undrawn_curses := 0
var discard: Array = []
const INITIAL_REMAINING := 25.0
const OPENING_DEPOSIT := 5
var remaining := INITIAL_REMAINING
var elapsed := 0.0
var bullet_multiplier := 1.0
var queued_salary := 0
var queued_tony_draws := 0
var pending := 0
var balance := 0
var progress := 0.0
const INITIAL_ROUND_SECONDS := 8
const FIRST_STAGE_ROUNDS := 12
const LATER_STAGE_ROUNDS := 9
const BOSS_ROUNDS := 3
const FINAL_STAGE := 4
const FINAL_FIRST := FIRST_STAGE_ROUNDS+(FINAL_STAGE-2)*LATER_STAGE_ROUNDS+1
const DEATH_START := LATER_STAGE_ROUNDS-BOSS_ROUNDS+1
const SHOP_INTERVAL := 3
# Shops open after a completed interval, strictly before the final encounter.
const LAST_SHOP_VISIT := floori((FINAL_FIRST+DEATH_START-2)/float(SHOP_INTERVAL))
const PHASE_ROUNDS := 2
const Death := preload("res://death_encounter.gd")
var death_phase: int:
	get: return floori((stage_round-DEATH_START)/float(PHASE_ROUNDS)) if boss==Guest.DEATH else -1
var entrance_duration: float:
	get: return (4.2 if death_phase==0 else 3.0) if boss==Guest.DEATH else ENTRANCE_SECONDS
const DEATH_REVEAL := 0.36
var death_age := 0.0
var death_overlay: CanvasGroup
var death_panel: Node2D
var pre_removal_deck := {}
var deck_layer := CanvasLayer.new()
var deck_popup: Control
var victory_view: Node2D
var victory_age := 0.0
var defeat_left := 0.0
var defeat_duration: float:
	get: return 3.2 if boss==Guest.DEATH else 1.45
var round_duration: float:
	get: return duration_for_round(round_number)

func duration_for_round(number: int) -> float:
	var shops := floori((number-1)/3.0)
	if number<=FIRST_STAGE_ROUNDS:
		return INITIAL_ROUND_SECONDS+2*shops
	var later_rounds := mini(number,FINAL_FIRST+DEATH_START-1)-FIRST_STAGE_ROUNDS-1
	var completed_blocks := floori(later_rounds/3.0)
	return roundf(17.5*pow(2.18,completed_blocks*3.0/LATER_STAGE_ROUNDS))

var round_number := 1
var round_started_in_shop := false
enum Guest { CLOCK, REAPER, SCALES, JUDGE, WATCH, DEATH }
const CLOCK_DRAIN_MULTIPLIER := 1.5
const BOSS_OPENING_LOSS := 0.20
const STAGE_SPEED_GROWTH := 1.80
const FINAL_STAGE_DRAIN := 1.50
const HARD_FINAL_STAGE_DRAIN := 1.90
var hard_mode := false
var hard_available := false
const MANUAL_SLOW_SPEED := 0.2
const MANUAL_FAST_SPEED := 2.0
var manual_speed := 1.0
var speed_filter := 0.0
const VISITOR_IDS := ["clock","reaper","scales","judge","watch"]
const VISITOR_COPY := preload("res://visitor_copy.json")
const VISITOR_ICONS := [preload("res://visitor_icons/clock.png"), preload("res://visitor_icons/reaper.png"), preload("res://visitor_icons/scales.png"), preload("res://visitor_icons/judge.png"), preload("res://visitor_icons/watch.png")]
const INKS := [Color("#996116"),Color("#5a4979"),Color("#94622b"),Color("#9d4039"),Color("#354c75")]
var visitor := -1
var cache_added_this_round := 0
var focus_draw_locked := false
var encore_limit := -1
var plays_this_round := 0
const ENTRANCE_SECONDS := 1.15
const VISITOR_SEAT := Vector2(904,82)
var entrance_left := 0.0
var effect_left := 0.0
var judged_balance := 0
var visitor_order: Array = []
var survived_visits := 0
var won: bool:
	get: return survived_visits==FINAL_STAGE
var death_line := ""
const EncounterArt := preload("res://encounter_art.gd")
var edge_lens := preload("res://edge_lens.gd").new()
var visitor_fx := ColorRect.new()
var fx_material := ShaderMaterial.new()
var stage: int:
	get: return 1 if round_number<=FIRST_STAGE_ROUNDS else mini(FINAL_STAGE,2+floori((round_number-FIRST_STAGE_ROUNDS-1)/float(LATER_STAGE_ROUNDS)))
var stage_length: int:
	get: return DEATH_START-1+Death.NAMES.size()*PHASE_ROUNDS if stage==FINAL_STAGE else FIRST_STAGE_ROUNDS if stage==1 else LATER_STAGE_ROUNDS
var first_stage_round: int:
	get: return 1 if stage==1 else FIRST_STAGE_ROUNDS+1+(stage-2)*LATER_STAGE_ROUNDS
var boss_start: int:
	get: return DEATH_START if stage==FINAL_STAGE else stage_length-BOSS_ROUNDS+1
var stage_round: int:
	get: return round_number-first_stage_round+1
var world_speed: float:
	get:
		return pow(STAGE_SPEED_GROWTH,stage-1)
var reaper_limit: int:
	get: return stage+2
var curse_count: int:
	get: return stage+1
var scales_cost: float:
	get: return pow(2.0,stage)

func visitor_name(kind: int) -> String:
	return "死亡" if kind==Guest.DEATH else str(VISITOR_COPY.data[VISITOR_IDS[kind]].name)

func visitor_rule(kind: int) -> String:
	if kind==Guest.DEATH: return Death.EPITAPH
	return L.t(VISITOR_COPY.data[VISITOR_IDS[kind]].rule).format({
		"limit": reaper_limit, "curses": curse_count, "cost": "%.0f" % scales_cost,
		"clock_drain": CLOCK_DRAIN_MULTIPLIER
	})

var boss: int:
	get: return visitor if stage_round>=boss_start else -1
var loan_seconds: int:
	get: return definitions[Card.LOAN].get("seconds",10) # Older replay snapshots used 10 seconds.
var split_withdraw_seconds := 10
var partial_checkout := true

func checkout_amount(card: int) -> int:
	var cap := 10*seconds_factor(card)
	return clampi(balance,0,cap) if partial_checkout else cap

var final_drain_target := 0.0:
	get:
		if final_drain_target>0: return final_drain_target
		return HARD_FINAL_STAGE_DRAIN if hard_mode else FINAL_STAGE_DRAIN

var drain: float:
	get:
		var stage_drain := pow(final_drain_target, float(stage-1)/(FINAL_STAGE-1))
		return stage_drain*(CLOCK_DRAIN_MULTIPLIER if boss==Guest.CLOCK else 1.0)*(0.9 if Relic.SLOW_DRAIN in owned_relics else 1.0)

var offers: Array = []
var selected := -1
var shop_lift := PackedFloat32Array([0,0,0])
var bought_card := -1
var exchange_age := 1.0
var purchase_origin := Vector2.ZERO
var shop_purchases: Array[Dictionary] = []
var price := 0
const SHOP_PRICE_STEPS := [5,8,15,25]
var shop_price_step := 5

func shop_price_increase(entry_time: float) -> int:
	var floor_seconds: int = SHOP_PRICE_STEPS[stage-1]
	return roundi(lerpf(floor_seconds,maxf(floor_seconds,entry_time*0.25),0.5))
var shop_visit: int:
	get:
		return maxi(1,floori((round_number-1)/float(SHOP_INTERVAL)))
var skip_reward: int:
	get:
		return 10 + 5*(shop_visit-1)
const SHOP_PANEL := Rect2(92,57,936,586)
const UNDO_PURCHASE := Rect2(508,565,184,52)
const EXIT_SHOP := Rect2(712,565,280,52)
var deal_in := float(INITIAL_ROUND_SECONDS)
var cursor_shape := Input.CURSOR_ARROW
var pause_controls := Node2D.new()
var state_before_pause := "play"
var screen_transition: CanvasLayer
var state := "ready":
	set(value):
		if value in ["pause", "shop"] and manual_speed > 1.0:
			manual_speed = 1.0
		if state!=value and (state in ["pause","shop","relic"] or value in ["pause","relic"]): begin_screen_transition()
		state = value
		pause_controls.visible = value=="pause"
		if pause_controls.visible:
			for button in pause_controls.get_children():
				button.text = L.t(button.get_meta("caption"))
const PREVIEW_CARD := Vector2(805,202)
const RESULT_CARD := Vector2(252,187)
var encounter_hover := 0.0
var hover_location := Vector2.INF
var hover := -1
const HOLD_MS := 200
const UP_DRAG := 22.0
var press_started_ms := 0
var pressed := -1
var origin := Vector2.ZERO
var lift: Array = []
var slide_from: Array[Rect2] = []
var slide_left := 0.0
const ANIMATION_SPEED := 1.5
const SLIDE_SECONDS := 0.18
var note := ""
var note_time := 0.0
var bank_change := Vector2i.ZERO
var bank_feedback := Vector2.ZERO
var flash := 0.0
const PANEL := Color("#e6e7dc")
const MINT := Color("#176650")
const CORAL := Color("#ab392a")
var dock_anim := 0.0
var dock_from := Vector2.ZERO
var time_change := 0.0
var danger_heat := 0.0
var reserve_green := 0.0
var change_age := 0.0
var shake := 0.0
var shake_index := -1
const DEAL_SETTLE_MS := 240
const OPENING_HOLD := 1.40
var opening_left := 0.0
var settle_left := 0.0

func hand_is_settling() -> bool:
	return opening_left>0 or settle_left > 0
var cover := Rect2(300,175,520,350)
var music := preload("res://music.gd").new()

var foil_style := 0
var foil_atlas := preload("res://card_print.gd").new()

func draw_card_print(surface: Node2D, rect: Rect2, id: int, hovered: bool, shop := false):
	if is_enhanced(id):
		foil_atlas.draw_print(surface,rect,definitions[card_type(id)].color,seconds_factor(id),hovered,foil_style,shop)

func _ready():
	add_child(foil_atlas)
	add_child(music)
	font.font_names = PackedStringArray(["Microsoft YaHei UI","Noto Sans CJK SC","PingFang SC","sans-serif"])
	add_child(pause_controls)
	pause_controls.hide()
	var bold := SystemFont.new()
	bold.font_names = font.font_names
	bold.font_weight = 700
	for action in PAUSE_ACTIONS:
		var b := preload("res://paper_button.gd").make(pause_controls,font,bold,PAUSE_ACTIONS[action],action,activate_action.bind(action),action=="回到游戏")
		b.set_meta("caption",action)
		if action=="放弃游戏":
			for key in ["normal","hover","pressed"]:
				var style := b.get_theme_stylebox(key) as StyleBoxFlat
				style.border_color = Color("#d2c7bc")
				style.bg_color = PAPER if key=="normal" else Color("#efe4dc")
			b.add_theme_font_size_override("font_size",15)
			for key in ["font_color","font_hover_color","font_pressed_color","font_focus_color"]:
				b.add_theme_color_override(key,Color("#88483f"))
	visibility_changed.connect(func(): if not is_visible_in_tree(): set_table_cursor(Input.CURSOR_ARROW))
	fx_material.shader = preload("res://visitor.gdshader")
	var fx_layer := CanvasLayer.new()
	var board_layer := get_canvas_layer_node()
	fx_layer.layer = board_layer.layer+1 if board_layer else 1
	add_child(fx_layer)
	fx_layer.add_child(visitor_fx)
	add_child(edge_lens)
	deck_layer.layer = 8
	add_child(deck_layer)
	visitor_fx.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	visitor_fx.mouse_filter = Control.MOUSE_FILTER_IGNORE
	visitor_fx.material = fx_material
	visitor_fx.hide()
	reset()

func finish_game():
	pressed_action = ""
	if state=="over": return
	clear_played_card_animations()
	if won:
		victory_view = preload("res://victory_view.gd").new()
		add_child(victory_view)
		var bold: Font = pause_controls.get_child(0).get_theme_font("font")
		victory_view.setup(font,bold,elapsed,round_number,hard_mode)
		victory_view.set_hard_available(hard_available)
		victory_view.action_selected.connect(activate_action)
	else:
		play_cue("end")
		remaining=0
		death_age = 0.0
		death_overlay = CanvasGroup.new()
		death_overlay.modulate.a = 0
		add_child(death_overlay)
		death_panel = Node2D.new()
		death_overlay.add_child(death_panel)
		death_panel.draw.connect(draw_death_panel)
		var lines: Array = VISITOR_COPY.data["death" if boss<0 or boss==Guest.DEATH else VISITOR_IDS[boss]].lines
		death_line = lines[card_rng.randi_range(0,lines.size()-1)]
	state="over"
	if not replaying: run_finished.emit()
	pressed=-1
	visitor_fx.hide()

func clear_played_card_animations():
	for ghost in get_tree().get_nodes_in_group("spent_cards"):
		if ghost.get_parent()!=self: continue
		ghost.hide()
		ghost.queue_free()

func reset():
	if recorder:
		if state not in ["ready","over"] and not recorder.finished: recorder.finish(self,"restart")
		recorder.start()
	round_started_in_shop = false
	hand_limit_revealed = false
	hand_limit_feedback = 0.0
	return_slot_reserved = false
	bullet_multiplier = 1.0
	queued_tony_draws = 0
	queued_salary = 0
	close_deck_popup()
	if is_instance_valid(victory_view):
		victory_view.hide()
		victory_view.queue_free()
		victory_view = null
	pre_removal_deck.clear()
	edge_lens.hide()
	if is_instance_valid(death_panel):
		death_overlay.hide()
		death_overlay.queue_free()
		death_overlay = null
		death_panel = null
	pressed_action = ""
	manual_speed = 1.0
	speed_filter = 0.0
	clear_played_card_animations()
	single_slot = 0
	owned_relics.clear()
	claimed_advance = 0
	relic_targets.clear()
	components.clear()
	definitions = Catalog.CARDS.duplicate()
	definitions[PERMANENT_CURSE] = definitions[Card.CURSE]
	mercy_stacks = 0
	inscription_relic = -1
	remaining = INITIAL_REMAINING
	elapsed = 0
	pending = 0
	balance = 0
	progress = 0
	visitor = -1
	focus_draw_locked = false
	encore_limit = -1
	plays_this_round = 0
	cache_added_this_round = 0
	add_cache(OPENING_DEPOSIT)
	survived_visits = 0
	visitor_order = range(VISITOR_IDS.size())
	RunRandom.shuffle(visitor_order,card_rng)
	undrawn_curses = 0
	victory_age = 0
	defeat_left = 0
	entrance_left = 0
	effect_left = 0
	visitor_fx.hide()
	round_number = 1
	deal_in = round_duration
	hand.clear()
	slide_from.clear()
	kept.clear()
	hand.append(Card.DEPOSIT) # Reserve one deposit for the opening hand.
	deck.clear()
	for basic_card in Catalog.STARTING_DECK:
		var copies: int = Catalog.STARTING_DECK[basic_card] - int(basic_card==Card.DEPOSIT)
		for i in copies: deck.append(basic_card)
	if hard_mode: deck.append_array([PERMANENT_CURSE,PERMANENT_CURSE])
	RunRandom.shuffle(deck,card_rng)
	draw_cards(3)
	while not valid_opening_deck():
		RunRandom.shuffle(deck,card_rng)
	RunRandom.shuffle(hand,card_rng)
	discard.clear()
	lift.clear()
	pressed = -1
	bank_feedback = Vector2.ZERO
	flash = 0
	dock_anim = 0
	danger_heat = 0
	reserve_green = green_level()
	change_age = 0
	shake = 0
	tick_budget = 0
	settle_left = 0
	opening_left = 0.0
	note_time = 0
	state = "ready"

func valid_opening_deck() -> bool:
	# Draws pop from the back, so indices 0 and 1 are the bottom two.
	if deck[0]==Card.WITHDRAW and deck[1]==Card.WITHDRAW: return false
	if hand.count(Card.DEPOSIT)>=2: return true
	var count := opening_draw_count()
	var next := deck.size()-count
	if not deck.slice(next).has(Card.DEPOSIT): return false
	# Search is the opening deck's only extra draw. Allow either decision
	# without changing the order of the deck once the player sees the hand.
	if Card.SEARCH in hand:
		return deck.slice(next-4,next).has(Card.DEPOSIT)
	return true

func put_in_discard(card_id: int):
	if not temporary_curse(card_id): discard.append(card_id)

func discard_cards(cards: Array, preview := false):
	for id in cards:
		gain_time(direct_gain(15*trigger_units(id,Card.INGENUITY)), -1 if preview else id)
		put_in_discard(id)

var card_rng := RandomNumberGenerator.new()

func phase_draw_count(count: int) -> int:
	return maxi(0,count-1) if death_phase>=Death.SORROW else count

func draw_cards(count: int):
	if focus_draw_locked or bullet_multiplier>1.0: return
	count = phase_draw_count(count)
	for i in count:
		if hard_mode and hand.size()>=HARD_HAND_LIMIT-int(return_slot_reserved):
			if not deck.is_empty() or not discard.is_empty() or undrawn_curses>0:
				hand_limit_feedback = HAND_LIMIT_PULSE
			break
		# Sample the temporary curses as if shuffled among the remaining draw cards.
		if undrawn_curses>0 and card_rng.randi_range(0,deck.size()+undrawn_curses-1)<undrawn_curses:
			undrawn_curses -= 1
			hand.append(Card.CURSE)
			continue
		if deck.is_empty():
			deck.assign(discard)
			discard.clear()
			RunRandom.shuffle(deck,card_rng)
		if deck.is_empty(): break
		hand.append(deck.pop_back())

func opening_draw_count() -> int:
	return 5 if Relic.EXTRA_DRAW in owned_relics else 4

func deal_next_hand():
	if boss_opening_loss_applies(stage_round):
		var loss := remaining*BOSS_OPENING_LOSS
		remaining -= loss
		show_change(-loss)
	if queued_salary>0: add_cache(queued_salary)
	play_cue("deal")
	if boss==Guest.JUDGE:
		judged_balance = balance
		if balance>0: balance = floori(balance*0.5)
		effect_left = 1.45
	if boss==Guest.WATCH:
		effect_left = 1.2
		undrawn_curses += curse_count
		RunRandom.shuffle(deck,card_rng)
	pressed = -1
	hover = -1
	settle_left = DEAL_SETTLE_MS / 1000.0
	var deferred_curses := 0
	if hard_mode and stage>1 and stage_round==1:
		deferred_curses = deck.count(STAGE_OPENING_CURSE)
		for i in deferred_curses: deck.erase(STAGE_OPENING_CURSE)
	if remaining<=deal_in*drain:
		var saved_deck := deck.duplicate()
		var saved_discard := discard.duplicate()
		var saved_hand := hand.duplicate()
		var saved_curses := undrawn_curses
		var saved_feedback := hand_limit_feedback
		draw_round_hand()
		if opening_hand_doomed():
			deck = saved_deck
			discard = saved_discard
			hand = saved_hand
			undrawn_curses = saved_curses
			hand_limit_feedback = saved_feedback
			if round_number==2:
				# Preserve opening deposit positions and the original bottom pair.
				var movable := []
				for i in range(2,deck.size()):
					if deck[i]!=Card.DEPOSIT: movable.append(deck[i])
				RunRandom.shuffle(movable,card_rng)
				for i in range(2,deck.size()):
					if deck[i]!=Card.DEPOSIT: deck[i] = movable.pop_back()
			else:
				RunRandom.shuffle(deck,card_rng)
			draw_round_hand()
	else:
		draw_round_hand()
	queued_tony_draws = 0
	queued_salary = 0
	for i in deferred_curses:
		deck.insert(card_rng.randi_range(0,deck.size()),PERMANENT_CURSE)
	checkpoint_play_start()

func draw_round_hand():
	draw_cards(opening_draw_count())
	for i in queued_tony_draws:
		draw_cards(4)

func opening_hand_doomed() -> bool:
	if opening_resources_insufficient(): return true
	return not opening_escape_possible({},[96],0)

func opening_resources_insufficient() -> bool:
	# Give the player optimistic resources. Unknown combos may still save the hand.
	var available := remaining
	var bank := maxf(0.0,balance)+2.0*pending
	var withdrawals := 0.0
	var gain_factor := (1.0+0.05*mercy_stacks)*bullet_multiplier
	for card in hand+kept:
		if card_type(card)==FUSED or inscription_count(card)>0: return false
		if Relic.ON_PLAY in owned_relics: available += gain_factor
		for part in parts(card):
			var unit := seconds_factor(part)
			match card_type(part):
				Card.WITHDRAW: withdrawals += 10*unit
				Card.LOAN: available += (loan_seconds*unit+5*int(unit>1))*gain_factor
				Card.EXTRA_TIME: available += direct_gain(5*unit)*gain_factor
				Card.INSURANCE: available += direct_gain(10*unit)*gain_factor
				Card.LEAP: available += 5*unit*drain
				Card.DEPOSIT, Card.HANDOFF: bank += 20*unit
				Card.CAPITAL: bank += 60*unit
				Card.CURSE: available += direct_gain((part >> 32)*unit)*gain_factor
				Card.FRUIT, Card.TONY, Card.SALARY, Card.QUICK_DEPOSIT, Card.ACCELERATE: pass
				_: return false
	available += minf(withdrawals,maxf(0,bank))*gain_factor
	# Leave close calls to the player, including exact-boundary wins.
	var required := deal_in*drain
	return available+1.0<required and not is_equal_approx(available,required)

# Use the real card resolver on private piles. A budget cutoff is inconclusive.
const OPENING_PREVIEW_FIELDS := [
	"hand","kept","deck","discard","focus_draw_locked","encore_limit","plays_this_round","remaining","deal_in","balance",
	"cache_added_this_round","pending","progress","single_slot","queued_salary",
	"queued_tony_draws","bullet_multiplier","mercy_stacks","undrawn_curses",
	"hand_limit_feedback","return_slot_reserved"
]

func opening_snapshot() -> Array:
	var snapshot := [card_rng.state]
	for field in OPENING_PREVIEW_FIELDS:
		var value = get(field)
		snapshot.append(value.duplicate() if value is Array else value)
	return snapshot

func restore_opening_snapshot(snapshot: Array):
	card_rng.state = snapshot[0]
	for i in OPENING_PREVIEW_FIELDS.size():
		var value = snapshot[i+1]
		set(OPENING_PREVIEW_FIELDS[i],value.duplicate() if value is Array else value)

func opening_escape_possible(seen: Dictionary,budget: Array,depth: int) -> bool:
	if remaining+1.0>=deal_in*drain: return true
	if opening_resources_insufficient(): return false
	if depth>=16 or budget[0]<=0: return true
	var snapshot := opening_snapshot()
	var key := var_to_str(snapshot)
	if seen.has(key): return false
	seen[key] = true
	budget[0] -= 1
	var candidates := {}
	for card in hand:
		if candidates.has(card): continue
		candidates[card] = true
		# Waiting a fraction of a bank tick can change these payouts or costs.
		for part in parts(card):
			if card_type(part) in [Card.REWIND,Card.PLANNING,Card.UNSUBSCRIBE]: return true
		if not reason(card).is_empty(): continue
		hand.erase(card)
		var ends := settle_play(card,true)
		if remaining<=0: resolve_exhaustion(true)
		var safe := remaining>0 and (ends or opening_escape_possible(seen,budget,depth+1))
		restore_opening_snapshot(snapshot)
		if safe: return true
	# Moving a card to reserve may enable Copy or make Unease the last card.
	for i in hand.size():
		if hand.find(hand[i])!=i: continue
		for slot in (2 if Relic.RESERVE in owned_relics else 1):
			var index := kept_index(slot)
			if index<0:
				if kept.is_empty(): single_slot = slot
				kept.insert(mini(slot,kept.size()),hand.pop_at(i))
			else:
				var previous = kept[index]
				kept[index] = hand[i]
				hand[i] = previous
			var safe := opening_escape_possible(seen,budget,depth+1)
			restore_opening_snapshot(snapshot)
			if safe: return true
	for i in kept.size():
		hand.append(remove_kept(i))
		var safe := opening_escape_possible(seen,budget,depth+1)
		restore_opening_snapshot(snapshot)
		if safe: return true
	# Waiting can unlock a withdrawal or trigger insurance before the next bank tick.
	var wait := remaining/drain
	var processes := pending>0 and death_phase<Death.BARGAIN
	var speed := 1.6 if Relic.BANK in owned_relics else 1.0
	var bank_wait := (1.0-progress)/speed
	var tick := processes and bank_wait<=wait
	if tick: wait = bank_wait
	deal_in -= wait
	remaining = maxf(0,remaining-wait*drain) if tick else 0.0
	if tick:
		progress = 0
		pending -= 1
		balance += 2
	elif processes:
		progress += wait*speed
	if remaining<=0: resolve_exhaustion(true)
	var safe := remaining>0 and opening_escape_possible(seen,budget,depth+1)
	restore_opening_snapshot(snapshot)
	return safe

func apply_checkpoint_timing():
	settle_left=0
	shop_enter_left=0
	opening_left=OPENING_HOLD if state=="play" and entrance_left==0 else 0.0

func checkpoint_play_start():
	if not round_started_in_shop:
		checkpoint_reached.emit("play")

func slot_rect(slot: int) -> Rect2:
	if Relic.RESERVE in owned_relics: return Rect2(766+slot*154,386,146,231)
	return KEEP_SLOT

func slot_at(pos: Vector2) -> int:
	for slot in (2 if Relic.RESERVE in owned_relics else 1):
		if slot_rect(slot).has_point(pos): return slot
	return -1

func kept_index(slot: int) -> int:
	if slot<0 or kept.is_empty(): return -1
	if kept.size()==1: return 0 if slot==single_slot else -1
	return slot

func remove_kept(index: int) -> int:
	single_slot = 1-index if kept.size()==2 else 0
	return kept.pop_at(index)

func keep_card(i: int, slot := -1):
	play_cue("hold")
	if slot<0:
		slot = 0
		if Relic.RESERVE in owned_relics:
			slot = 1-single_slot if kept.size()==1 else 1 if kept.size()==2 else 0
	var index := kept_index(slot)
	var old_dock := kept_rect(slot)
	moving_slot = slot
	dock_from = displayed_card_rect(i).position
	dock_anim = 1
	start_slide(i)
	if index<0:
		if kept.is_empty(): single_slot = slot
		kept.insert(mini(slot,kept.size()),hand.pop_at(i))
		if i<lift.size(): lift.remove_at(i)
	else:
		var old_card: int = kept[index]
		kept[index] = hand[i]
		hand[i] = old_card
		slide_from.insert(i,old_dock)
		if i<lift.size(): lift[i] = 0

	if recorder: recorder.action("keep",[i,slot])

func kept_rect(slot := 0) -> Rect2:
	var dock := slot_rect(slot)
	if slot!=moving_slot: return dock
	dock.position=dock.position.lerp(dock_from,dock_anim*dock_anim)
	return dock

func green_level() -> float:
	var extra_rounds := maxi(0,ceili(remaining / (round_duration*drain))-2)
	return float(extra_rounds)/(extra_rounds+3)

var slow_visual := 0.0
var visitor_margin := 0.0

func update_music(delta: float):
	var music_state := "victory" if state=="over" and won else state
	music.tick(delta, music_state, boss >= 0, remaining <= 1.0, boss == Guest.DEATH)

func begin_screen_transition():
	if replaying: return
	if not is_inside_tree(): return
	if is_instance_valid(screen_transition): screen_transition.queue_free()
	screen_transition = CanvasLayer.new()
	screen_transition.layer = 100
	var previous := TextureRect.new()
	previous.texture = ImageTexture.create_from_image(get_viewport().get_texture().get_image())
	previous.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	previous.mouse_filter = Control.MOUSE_FILTER_STOP
	screen_transition.add_child(previous)
	add_child(screen_transition)
	previous.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	var layer := screen_transition
	var tween := create_tween().set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_IN_OUT)
	tween.tween_property(previous,"modulate:a",0.0,0.12)
	tween.tween_callback(layer.queue_free)

func _process(delta):
	if is_instance_valid(screen_transition):
		update_music(delta)
		queue_redraw()
		return
	if is_instance_valid(deck_popup):
		update_music(delta)
		return
	if state=="over" and won:
		victory_age = minf(1.0,victory_age+delta)
		if is_instance_valid(victory_view): victory_view.set_age(victory_age)
	elif state=="over" and is_instance_valid(death_panel):
		death_age = minf(DEATH_REVEAL,death_age+delta)
		var reveal := smoothstep(0.06,DEATH_REVEAL,death_age)
		death_panel.position.y = 14*(1-reveal)
		death_overlay.modulate.a = reveal
		death_panel.queue_redraw()
	if state in ["play","shop","relic","defeat"]:
		var speed := manual_speed if state=="play" and not hand_is_settling() and entrance_left<=0 else 1.0
		tick_budget += delta*speed
		while tick_budget>=Tape.STEP and state!="over" and not is_instance_valid(screen_transition):
			tick_budget -= Tape.STEP
			simulation_tick()
	update_table_visuals(delta)

func simulation_tick():
	const delta := Tape.STEP
	if recorder: recorder.tick += 1
	if state=="shop": shop_enter_left=maxf(0,shop_enter_left-delta)
	if state=="defeat":
		defeat_left = maxf(0,defeat_left-delta)
		if defeat_left==0:
			if won: finish_game()
			else: open_relic_reward()
	elif state=="play" and opening_left>0:
		opening_left = maxf(0.0,opening_left-delta)
	elif state == "play" and entrance_left > 0:
		entrance_left = maxf(0,entrance_left-delta)
		if entrance_left == 0: deal_next_hand()
	elif state=="play" and settle_left>0:
		settle_left=maxf(0,settle_left-delta)
	elif state == "play":
		effect_left = maxf(0,effect_left-delta)
		var clock_delta := delta
		var clock_budget := clock_delta*world_speed*drain
		var near_exhaustion := clock_budget > maxf(remaining-1.0,0.0)
		var limited := near_exhaustion and not has_effective_card()
		var dt := minf(Clock.remaining_clock_step(clock_budget,remaining,drain,limited),
				Clock.round_clock_step(clock_delta,deal_in,world_speed))
		remaining -= dt*drain
		elapsed += dt
		deal_in -= dt
		if pending > 0 and death_phase<Death.BARGAIN:
			progress += dt*(1.6 if Relic.BANK in owned_relics else 1.0)
			while progress >= 1 and pending > 0:
				progress -= 1
				pending -= 1
				balance += 2
				flash = 1
			if pending == 0: progress = 0
		if deal_in<=0 and stage_round==stage_length and boss==Guest.DEATH:
			end_round()
		elif remaining <= 0:
			resolve_exhaustion()
		elif deal_in <= 0:
			end_round()

func update_table_visuals(delta: float):
	if not replaying:
		update_speed_filter(manual_speed,delta)
		update_encounter_fx()
	var target_fx := clampf(1.0-remaining,0,1) if state=="play" else 0.0
	slow_visual = lerpf(slow_visual,target_fx,1.0-exp(-10*delta))
	var framing := 1.0 if boss>=0 and state in ["play","pause","defeat"] else 0.0
	visitor_margin = lerpf(visitor_margin,framing,1.0-exp(-7.0*delta))
	var zoom := (1.0-0.045*visitor_margin)*(1.0+0.025*slow_visual)
	scale = Vector2.ONE*zoom
	position = Vector2(560,350)*(1.0-zoom)
	modulate = Color.WHITE.lerp(Color("#eef1fa"),slow_visual)
	var animation_delta := float(delta) * ANIMATION_SPEED
	if state=="play": hand_limit_feedback = maxf(0.0,hand_limit_feedback-delta)
	slide_left = maxf(0,slide_left-animation_delta)
	update_encounter_hover(delta)
	hover = hit(get_local_mouse_position()) if state == "play" and not hand_is_settling() else -1
	update_card_cursor()
	while lift.size() < hand.size(): lift.append(0.0 if hand_is_settling() else -12.0)
	for i in hand.size():
		lift[i] = lerpf(lift[i], Face.HOVER_LIFT if i == hover else 0, 1-exp(-16*animation_delta))
	bank_feedback.x = maxf(0,bank_feedback.x-animation_delta)
	bank_feedback.y = maxf(0,bank_feedback.y-animation_delta)
	flash = maxf(0, flash-animation_delta*3)
	dock_anim = maxf(0,dock_anim-animation_delta*5)
	if state == "play":
		reserve_green = lerpf(reserve_green,green_level(),1.0-exp(-2.0*animation_delta))
		var target := 0.12 if remaining <= round_duration*drain else 0.0
		danger_heat = move_toward(danger_heat,target,0.15*animation_delta)
	change_age = maxf(0,change_age-animation_delta*0.8)
	shake = maxf(0,shake-animation_delta*3)
	if state=="shop":
		exchange_age = minf(1,exchange_age+delta)
		for i in offers.size():
			var height := 6.0 if selected==i else 2.5 if offers[i]>=0 and can_buy_offer() and offer_rect(i).has_point(get_local_mouse_position()) else 0.0
			shop_lift[i] = lerpf(shop_lift[i],height,1-exp(-22*delta))
	note_time -= delta
	update_music(delta)
	queue_redraw()

# These envelopes follow the existing animation clocks and never advance gameplay.
func update_speed_filter(speed: float, delta: float):
	var target := signf(speed-1.0) if state=="play" else 0.0
	speed_filter = move_toward(speed_filter,target,delta*4.5)

func update_encounter_fx():
	var fighting := boss>=0 and state=="play"
	var departing := state=="defeat" and boss>=0
	var danger := 0.0
	if state=="play" and entrance_left<=0:
		danger = 0.42*smoothstep(0.0,1.0,1.0-remaining)
	elif state=="over" and not won:
		danger = 0.42*(1.0-smoothstep(0,0.18,death_age))
	var impact := 0.0
	var border := 1.0
	if departing:
		var t := 1.0-defeat_left/defeat_duration
		impact = smoothstep(0.44,0.70,t)*(1.0-smoothstep(0.70,0.96,t))
		border = 1.0-smoothstep(0.56,0.96,t)
	elif fighting and entrance_left>0:
		var t := 1.0-entrance_left/entrance_duration
		var beat := 0.32 if boss==Guest.DEATH else 0.18
		impact = 0.75*smoothstep(beat-0.11,beat,t)*(1.0-smoothstep(beat,beat+0.24,t))
		border = smoothstep(0,0.7,entrance_duration-entrance_left)
	elif fighting and effect_left>0:
		match boss:
			Guest.REAPER:
				if plays_this_round>=reaper_limit: impact = 0.42*sin(PI*clampf(effect_left/0.42,0,1))
			Guest.JUDGE:
				if judged_balance>0: impact = 0.38*pow(sin(PI*clampf(effect_left/1.45,0,1)),3)
			Guest.SCALES: impact = 0.23*pow(sin(PI*clampf(effect_left/0.75,0,1)),2)
			Guest.WATCH: impact = 0.28*pow(sin(PI*clampf(effect_left/1.2,0,1)),2)
	if fighting and boss==Guest.DEATH and entrance_left<=0 and (stage_round-DEATH_START)%2==1:
		border *= smoothstep(0,0.55,deal_in/world_speed)
	visitor_fx.visible = (fighting or departing) and border>0.002
	if visitor_fx.visible:
		fx_material.set_shader_parameter("visitor",5+death_phase if boss==Guest.DEATH else boss)
		fx_material.set_shader_parameter("t",elapsed+defeat_duration-defeat_left if departing else elapsed)
		fx_material.set_shader_parameter("ink",Death.COLORS[death_phase] if boss==Guest.DEATH else INKS[boss])
		fx_material.set_shader_parameter("strength",border)
		fx_material.set_shader_parameter("impact",impact)
	edge_lens.set_amount(maxf(impact,danger),speed_filter if state=="play" else 0.0)

func end_round():
	var before_discard := remaining
	var cache_before := pending
	for id in hand: put_in_discard(id)
	hand.clear()
	slide_from.clear()
	for i in kept.size():
		var id: int = kept[i]
		if card_type(id)==Card.HANDOFF or (card_type(id)==FUSED and components.map(card_type).has(Card.HANDOFF)):
			kept[i] = discounted_card(id,discount_steps(id)+1)
		add_cache(fruit_seconds()*trigger_units(id,Card.FRUIT))
	if pending>cache_before:
		bank_change.x = pending-cache_before
		bank_feedback.x = 1.0
	bullet_multiplier = 1.0
	if death_phase==Death.ANGER:
		remaining *= 0.5
	show_change(remaining-before_discard)
	if stage==FINAL_STAGE and stage_round==3: visitor = Guest.DEATH
	elif stage!=FINAL_STAGE and stage_round==boss_start-4: visitor = visitor_order[survived_visits]
	if stage_round==stage_length:
		if boss==Guest.WATCH: clear_watch_curses()
		survived_visits += 1
		clear_played_card_animations()
		pressed = -1
		defeat_left = defeat_duration
		state = "defeat"
		visitor_fx.hide()
		return
	advance_round()

func clear_watch_curses():
	undrawn_curses = 0
	for pile in [deck,discard,hand]:
		for i in range(pile.size()-1,-1,-1):
			if temporary_curse(pile[i]): pile.remove_at(i)
	for index in range(kept.size()-1,-1,-1):
		if temporary_curse(kept[index]): remove_kept(index)

func open_relic_reward():
	var basics := 0
	for card in deck+discard+hand+kept:
		if card_type(card) in [Card.DEPOSIT,Card.WITHDRAW]: basics += 1
	relic_offers = Relics.draw_three(owned_relics,card_rng,hard_mode and basics>=3)
	relics_visible.emit(relic_offers)
	if Relic.LOVE_LETTER in relic_offers: report_visible_cards([Card.LOVE])
	chosen_relic = -1
	relic_targets.clear()
	state = "relic"
	checkpoint_reached.emit("relic")

func shop_follows() -> bool:
	return round_number%SHOP_INTERVAL==0 and (stage!=FINAL_STAGE or stage_round<DEATH_START)

func advance_round():
	hand_limit_revealed = false
	hand_limit_feedback = 0.0
	focus_draw_locked = false
	encore_limit = -1
	plays_this_round = 0
	cache_added_this_round = 0
	
	var visit := shop_follows()
	round_started_in_shop = visit
	var previous_stage := stage
	round_number += 1
	if hard_mode and stage!=previous_stage:
		for i in 2:
			deck.insert(card_rng.randi_range(0,deck.size()),STAGE_OPENING_CURSE)
	deal_in += round_duration
	if visit:
		open_shop()
	elif boss==Guest.DEATH and (stage_round-DEATH_START)%PHASE_ROUNDS==0:
		entrance_left = entrance_duration
		checkpoint_play_start()
	else:
		deal_next_hand()
	pressed = -1
	lift.clear()

func capture_pre_removal_deck():
	pre_removal_deck = current_deck_counts()

func current_deck_counts() -> Dictionary:
	var counts := {}
	for card in deck+discard+hand+kept:
		var id := deck_id(card)
		if not temporary_curse(id): counts[id] = int(counts.get(id,0))+1
	return counts

func deck_entries(counts: Dictionary) -> Array:
	var entries := []
	var by_id := {}
	for id in definitions:
		if counts.has(id):
			var base := card_type(id)
			entries.append({"id":base,"count":counts[id],"definition":definitions[base],
				"description":combat_description(id) if state!="over" else card_description(id),"original":original_description(id),"extra":inscription_label(id),"enhanced":is_enhanced(id),
				"seconds_factor":seconds_factor(id),
				"inactive":inactive_effect_ranges(id,false) if state!="over" else [],
				"fraction":(fruit_seconds() if base==Card.FRUIT else Face.base_seconds(base,split_withdraw_seconds,loan_seconds))*seconds_factor(id)/round_duration})
			by_id[id] = entries.back()
	if state=="play":
		var ordered := []
		for card in hand+kept:
			var id := deck_id(card)
			if not by_id.has(id): continue
			var held: Dictionary = by_id[id].duplicate()
			held.count = 1
			ordered.append(held)
			by_id[id].count -= 1
		for entry in entries:
			if entry.count>0:
				entry.dimmed = true
				ordered.append(entry)
		return ordered
	return entries

func message(s: String):
	note = s
	note_time = 1.8

func has_effective_card() -> bool:
	for k in hand:
		if play_has_effect(k,false): return true
	for i in kept.size():
		if play_has_effect(kept[i],true,i): return true
	return false

func play_has_effect(card_id: int, after_retrieval: bool, slot := 0) -> bool:
	if not reason(card_id,after_retrieval,slot).is_empty(): return false
	if Relic.ON_PLAY in owned_relics and death_phase!=Death.ACCEPT: return true
	if inscription_count(card_id)>0: return true
	var effect := reserve_target(after_retrieval,slot) if card_type(card_id)==Card.COPY else card_id
	if inscription_count(effect)>0: return true
	if card_type(effect)==FUSED:
		for part in parts(effect):
			if card_type(part)!=Card.COPY and play_has_effect(part,after_retrieval,slot): return true
		return components.map(card_type).has(Card.COPY) and effect!=reserve_target(after_retrieval,slot)
	match card_type(effect):
		Card.REDRAW, Card.DEVIL: return hand.size() > int(not after_retrieval)
		Card.REWIND: return round_refill()>0
		Card.REBATE: return rebate_payout()>0
		Card.POCKET_WATCH: return pending==0
		Card.JACKPOT: return balance != 0
		Card.CURSE: return effect>=CURSE_GAIN_UNIT and death_phase!=Death.ACCEPT
		Card.DEATH_KNELL: return hand.any(func(id): return card_type(id)==Card.CURSE)
		Card.UNSUBSCRIBE: return death_phase!=Death.ACCEPT and time_blocked_hand_count()>0
		Card.FRUIT, Card.INSURANCE, Card.INGENUITY: return false
	return true

func parts(card_id: int) -> Array:
	if card_type(card_id)!=FUSED: return [card_id & ~INSCRIBED] if card_id>=0 else [card_id]
	var effects := components.duplicate()
	for i in effects.size():
		effects[i] += card_id & 0x7fff0000
		effects[i] |= card_id & FREE_PLAY
		if card_type(effects[i])==Card.ENTHRALLED: effects[i] += enthralled_plays(card_id)*ENTHRALLED_PLAY
		if card_type(effects[i])==Card.HANDOFF: effects[i] = discounted_card(effects[i],discount_steps(card_id))
	return effects

func trigger_units(id: int, kind: int) -> int:
	var units := 0
	for part in parts(id):
		if card_type(part)==kind: units += seconds_factor(part)
	return units

func inscription_count(card: int) -> int:
	if card < 0: return 0
	var inherited := int(definitions[FUSED].get("inscriptions",0)) if card_type(card)==FUSED else 0
	return inherited + int((card & INSCRIBED)!=0)

func inscription_label(card: int) -> String:
	var count := inscription_count(card)
	if count==0: return ""
	if inscription_relic==Relic.DEPOSIT_STAMP:
		return scaled_seconds_text(L.t(Relics.INSCRIPTIONS[inscription_relic]),deposit_stamp_units(card))
	var text := phase_draw_text(L.t(Relics.INSCRIPTIONS[inscription_relic]))
	return text if count==1 else "%s ×%d" % [text,count]

func deposit_stamp_units(card: int) -> int:
	var inherited := int(definitions[FUSED].get("stamp_units",0)) if card_type(card)==FUSED else 0
	return (inherited + int((card & INSCRIBED)!=0))*seconds_factor(card)

func apply_inscription(card: int):
	if inscription_relic==Relic.DEPOSIT_STAMP:
		add_cache(10*deposit_stamp_units(card))
		return
	for i in inscription_count(card):
		if inscription_relic==Relic.EXTRA_PAGES: draw_cards(2)

func add_cache(seconds: int):
	pending += seconds
	cache_added_this_round += seconds

func rebate_payout() -> float:
	return 0.0 if death_phase==Death.ACCEPT else direct_gain(cache_added_this_round*0.5)

func round_refill() -> float:
	return maxf(0.0,round_duration-deal_in)

func gain_time(amount: float, source_card := -1) -> float:
	if death_phase==Death.ACCEPT: return 0.0
	var gain := amount*(1.0+0.05*mercy_stacks)*bullet_multiplier
	remaining += gain
	if recorder and source_card>=0 and gain>0:
		var base := card_type(source_card)
		recorder.card_seconds[base] = float(recorder.card_seconds.get(base,0.0))+gain
	return gain

func direct_gain(seconds: float) -> float:
	return seconds*1.4 if Relic.CARD_GAIN in owned_relics else seconds

func reserve_target(after_retrieval: bool, slot: int) -> int:
	var index := 1 if after_retrieval and slot==0 else 0
	return kept[index] if index<kept.size() else -1

const MAX_INTEREST := 10

func interest_payout(effect := Card.INTEREST) -> int:
	var unit := seconds_factor(effect)
	return mini(MAX_INTEREST*unit, floori(balance / (10.0*unit)) * 2*unit)

func bonus_ready(effect: int, other_cards: int) -> bool:
	if card_type(effect)==Card.HANDOFF: return discount_steps(effect)>0
	match card_type(effect):
		Card.EXTRA_TIME: return true
		Card.DEATH_KNELL: return hand.any(func(id): return card_type(id)==Card.CURSE)
		Card.UNSUBSCRIBE: return death_phase!=Death.ACCEPT and time_blocked_hand_count()>0
		Card.INTEREST: return interest_payout(effect) == MAX_INTEREST*seconds_factor(effect)
		Card.UNEASE: return other_cards == 0
		Card.CHECKOUT: return balance>0 and balance==checkout_amount(effect)
		Card.REBATE: return rebate_payout()>0
		Card.POCKET_WATCH: return pending == 0
	return false

func condition_highlight(card_id: int, slot := -1, hand_index := -1) -> bool:
	if state != "play": return false
	if Card.EXTRA_TIME in parts(card_id).map(card_type): return death_phase!=Death.ACCEPT
	var in_reserve := slot >= 0
	var effects := parts(card_id)
	var types := effects.map(card_type)
	if in_reserve and types.has(Card.FRUIT): return true
	if types.has(Card.INGENUITY) and pressed >= 0 and pressed < hand.size() and pressed != hand_index:
		var source: int = hand[pressed]
		if reason(source).is_empty():
			var actions := parts(source).map(card_type)
			if actions.has(Card.COPY) and not kept.is_empty(): actions = actions + parts(kept[0]).map(card_type)
			if in_reserve and slot == 0 and actions.has(Card.MORTGAGE): return true
			if not in_reserve and (actions.has(Card.DEVIL) or actions.has(Card.REDRAW)): return true
	var other_cards := hand.size() if in_reserve else hand.size()-1
	for effect in effects:
		if not reason(effect,in_reserve,slot).is_empty(): continue
		if card_type(effect) == Card.COPY:
			var target := reserve_target(in_reserve,slot)
			for copied in parts(target):
				if reason(copied,in_reserve,slot).is_empty() and bonus_ready(copied,other_cards): return true
		elif bonus_ready(effect,other_cards): return true
	return false

func time_cost(card_id: int) -> float:
	if card_id & FREE_PLAY: return 0
	var unit := seconds_factor(card_id)
	match card_type(card_id):
		Card.HANDOFF: return (10-5*discount_steps(card_id))*unit
		Card.DEPOSIT, Card.ADV_DEPOSIT: return 5*unit
		Card.SEARCH, Card.CURSE: return 5*unit
		Card.INSTALLMENT: return 10*unit
		Card.JUMP: return 10*unit if charge_jump_deposit else 0
		Card.CAPITAL: return 15*unit
		Card.IPO: return 20*unit
		Card.ADJOURN: return deal_in * 0.5
	return 0

func cache_to_process(card_id: int) -> int:
	return QUICK_DEPOSIT_SECONDS*seconds_factor(card_id) if card_type(card_id)==Card.QUICK_DEPOSIT else ceili(pending / 2.0)

func required_balance(card_id: int) -> int:
	var unit := seconds_factor(card_id)
	match card_type(card_id):
		Card.FINANCING: return 20*unit
		Card.LIGHTSPEED, Card.WITHDRAW, Card.NEUTRALIZE, Card.INTEREST: return 10*unit
		Card.ADV_WITHDRAW: return 1
		Card.CHECKOUT: return 1 if partial_checkout else 10*unit
		Card.SPLIT_WITHDRAW: return split_withdraw_seconds*unit
		Card.FLEX_WITHDRAW: return 5*unit
	return 0

func reason(card_id: int, after_retrieval := false, slot := 0) -> String:
	if encore_limit>=0 and plays_this_round>=encore_limit: return "本回合已满"
	if boss==Guest.REAPER and plays_this_round>=reaper_limit: return "本回合已满"
	var blocked := base_reason(card_id,after_retrieval,slot)
	if blocked.is_empty() and boss==Guest.SCALES and not survives_scales(card_id,after_retrieval,slot):
		return "时间不足"
	return blocked

# Preview on private piles using the same effect order and random draws as a real play.
func survives_scales(card_id: int, from_reserve: bool, slot: int) -> bool:
	var piles := [hand,kept,deck,discard]
	var saved_focus := focus_draw_locked
	var saved_encore := encore_limit
	var saved_plays := plays_this_round
	var saved_remaining := remaining
	var saved_deal_in := deal_in
	var saved_balance := balance
	var saved_cache_added := cache_added_this_round
	var saved_pending := pending
	var saved_progress := progress
	var saved_slot := single_slot
	var saved_rng := card_rng.state
	var saved_salary := queued_salary
	var saved_next_draw := queued_tony_draws
	var saved_bullet_multiplier := bullet_multiplier
	var saved_mercy := mercy_stacks
	var saved_curses := undrawn_curses
	var saved_hand_feedback := hand_limit_feedback
	var saved_return_slot := return_slot_reserved
	hand = hand.duplicate()
	kept = kept.duplicate()
	deck = deck.duplicate()
	discard = discard.duplicate()
	if from_reserve:
		kept.remove_at(slot)
	else:
		hand.erase(card_id)
	settle_play(card_id,true)
	var survives := remaining>0
	focus_draw_locked = saved_focus
	encore_limit = saved_encore
	plays_this_round = saved_plays
	hand = piles[0]
	kept = piles[1]
	deck = piles[2]
	discard = piles[3]
	remaining = saved_remaining
	deal_in = saved_deal_in
	balance = saved_balance
	cache_added_this_round = saved_cache_added
	pending = saved_pending
	progress = saved_progress
	single_slot = saved_slot
	card_rng.state = saved_rng
	queued_salary = saved_salary
	queued_tony_draws = saved_next_draw
	bullet_multiplier = saved_bullet_multiplier
	mercy_stacks = saved_mercy
	undrawn_curses = saved_curses
	hand_limit_feedback = saved_hand_feedback
	return_slot_reserved = saved_return_slot
	return survives

func base_reason(card_id: int, after_retrieval := false, slot := 0) -> String:
	card_id = card_id & ~INSCRIBED if card_id>=0 else card_id
	if card_type(card_id)==FUSED:
		for part in parts(card_id):
			if base_reason(part,after_retrieval,slot).is_empty(): return ""
		return "条件不足"
	var target := reserve_target(after_retrieval,slot)
	if card_type(card_id) in [Card.MADNESS,Card.MORTGAGE,Card.COPY,Card.SEVERITY,Card.ROLL_CALL,Card.STAND_IN] and target<0: return "保留格为空"
	if card_type(card_id)==Card.SEVERITY and not has_printed_seconds(target): return "条件不足"
	if card_type(card_id)==Card.COPY:
		if Card.COPY in parts(target).map(card_type): return "无法复制自身"
		return base_reason(target,after_retrieval,slot)
	if death_phase>=Death.BARGAIN and card_type(card_id) in [Card.QUICK_DEPOSIT,Card.ACCELERATE]: return "银行暂停处理"
	var cost := time_cost(card_id)
	if cost > 0 and remaining <= cost: return "剩余时间不足"
	var needed := required_balance(card_id)
	if needed>0 and balance<needed: return "存款不足"
	if card_type(card_id)==Card.QUICK_DEPOSIT and pending < cache_to_process(card_id): return "缓存不足"
	if card_type(card_id)==Card.ACCELERATE and pending == 0: return "缓存不足"
	return ""

func play_card(hand_index: int, sound_play := true):
	if state != "play" or hand_index < 0 or hand_index >= hand.size(): return
	var card_id: int = hand[hand_index]
	var blocked := reason(card_id)
	if blocked != "":
		shake = 1
		shake_index = hand_index
		message(blocked)
		return
	if recorder:
		var base := card_type(card_id)
		recorder.action("play",[hand_index])
		recorder.plays[base]=int(recorder.plays.get(base,0))+1
	if sound_play: play_cue("paper")
	animate_play(card_id,displayed_card_rect(hand_index),hand_index)
	var bank_before := Vector2i(pending,balance)
	var before := remaining
	var plays_before := plays_this_round
	start_slide(hand_index)
	hand.remove_at(hand_index)
	if hand_index < lift.size(): lift.remove_at(hand_index)
	var ends_round := settle_play(card_id,false)
	if boss==Guest.SCALES: effect_left = 0.75
	elif boss==Guest.REAPER: effect_left = 0.42
	var change := Vector2i(pending,balance)-bank_before
	for account in 2:
		if change[account] != 0:
			bank_change[account] = change[account]
			bank_feedback[account] = 1.0
	show_change(remaining-before+(scales_cost*(plays_this_round-plays_before) if boss==Guest.SCALES else 0.0))
	if remaining<=0: resolve_exhaustion()
	if ends_round and state=="play":
		deal_in = 0
		end_round()

func balance_resources(source_card := -1):
	var total := remaining+balance+pending
	var new_cache := maxi(0,floori((total+1)/3))
	balance = floori((total+2)/3) if total>=0 else ceili(total)
	var time_share := total-new_cache-balance
	if time_share<=remaining: remaining = time_share
	else: gain_time(time_share-remaining,source_card)
	cache_added_this_round += maxi(0,new_cache-pending)
	pending = new_cache
	if pending==0: progress = 0

func resolve_exhaustion(preview := false):
	var before := remaining
	for pile in [hand,kept]:
		var i := 0
		while remaining<=0 and i<pile.size():
			var card: int = pile[i]
			var copies := trigger_units(card,Card.INSURANCE)
			if copies==0:
				i += 1
				continue
			gain_time(direct_gain(10*copies), -1 if preview else card)
			if is_same(pile,hand):
				if not preview: start_slide(i)
				hand.remove_at(i)
				if not preview:
					if i<lift.size(): lift.remove_at(i)
					if pressed==i: pressed = -1
					elif pressed>i: pressed -= 1
			else:
				remove_kept(i)
			discard_cards([card],preview)
			if not preview: play_cue("paper")
	if preview: return
	show_change(remaining-before)
	if remaining<=0: finish_game()

func settle_play(card_id: int, preview: bool) -> bool:
	plays_this_round += 1
	var ends_round := resolve_play(card_id,preview)
	if Relic.ON_PLAY in owned_relics: gain_time(1)
	if boss==Guest.SCALES: remaining -= scales_cost
	return ends_round

func resolve_play(card_id: int, preview: bool) -> bool:
	var returned := false
	var discarded := false
	var ends_round := false
	var uses_enthralled := false
	var turns_to_curse := false
	var destroyed := false
	for part in parts(card_id):
		if not base_reason(part).is_empty(): continue
		var copied: bool = card_type(part)==Card.COPY
		var target: int = kept[0] if copied else part
		for effect in parts(target):
			if not base_reason(effect).is_empty(): continue
			if not copied and card_type(effect)==Card.SPLIT_WITHDRAW and death_phase!=Death.DENIAL:
				return_slot_reserved = true
			resolve_card_effect(card_id,effect,card_type(card_id)!=FUSED and card_type(target)!=FUSED and death_phase!=Death.DENIAL,preview)
			if not copied:
				if card_type(effect) in [Card.STAND_IN,Card.MADNESS]: turns_to_curse = true
				if card_type(effect)==Card.ENTHRALLED:
					uses_enthralled = true
					turns_to_curse = turns_to_curse or enthralled_plays(effect)>=2
				if card_type(effect)==Card.FERVOR: destroyed = true
			returned = returned or (card_type(effect)==Card.SPLIT_WITHDRAW and not copied)
			discarded = discarded or (card_type(effect)==Card.REDRAW and card_type(card_id)!=FUSED and card_type(target)!=FUSED)
			ends_round = ends_round or card_type(effect)==Card.ADJOURN
		if copied: apply_inscription(target)
	apply_inscription(card_id)
	return_slot_reserved = false
	if death_phase!=Death.DENIAL and not destroyed:
		if turns_to_curse:
			put_in_discard(PERMANENT_CURSE)
			return ends_round or deal_in<=0
		if uses_enthralled:
			card_id += ENTHRALLED_PLAY
			if not preview: definitions[deck_id(card_id)] = definitions[card_type(card_id)]
		if returned:
			if hard_mode and hand.size()>=HARD_HAND_LIMIT:
				# A preceding fused effect can fill the hand before Split Withdrawal resolves.
				deck.append(hand.pop_back())
				hand_limit_feedback = HAND_LIMIT_PULSE
			hand.append(deck_id(card_id))
		elif not discarded: put_in_discard(deck_id(card_id))
	return ends_round or deal_in<=0

func resolve_card_effect(played_card: int, effect: int, recycle_redraw: bool, preview: bool):
	remaining -= time_cost(effect)
	var source_card := -1 if preview else played_card
	var unit := seconds_factor(effect)
	match card_type(effect):
		Card.UNSUBSCRIBE:
			gain_time(direct_gain(5*unit*time_blocked_hand_count()),source_card)
		Card.ROLL_CALL:
			gather_held_names()
		Card.ENCORE:
			if definitions[Card.ENCORE].tier==Catalog.Tier.B:
				draw_cards(4)
				focus_draw_locked = true
			else: # Historical Encore replays.
				draw_cards(6)
				if encore_limit<0: encore_limit = plays_this_round+1
		Card.ADV_DEPOSIT:
			add_cache(10*unit)
		Card.ADV_WITHDRAW:
			var amount := mini(balance,20*unit)
			balance -= amount
			gain_time(amount,source_card)
		Card.IPO:
			add_cache(20*unit)
			gather_from_piles(is_withdrawal_card)
		Card.DEATH_KNELL:
			for i in hand.size():
				if card_type(hand[i])==Card.CURSE:
					hand[i] += 5*unit*CURSE_GAIN_UNIT
					if not preview: definitions[deck_id(hand[i])] = definitions[Card.CURSE]
		Card.STAND_IN:
			var duplicate_id: int = kept[0]
			if temporary_curse(duplicate_id): duplicate_id |= PERMANENT_CURSE
			deck.insert(card_rng.randi_range(0,deck.size()),duplicate_id)
			if not preview: definitions[deck_id(duplicate_id)] = definitions[card_type(duplicate_id)]
		Card.ENVY:
			for i in hand.size():
				var rolled := Shop.draw_offer(shop_visit,LAST_SHOP_VISIT,[card_type(hand[i])],card_rng,hard_mode,definitions)
				hand[i] = roll_shop_seconds(rolled,preview)
			deck.insert(card_rng.randi_range(0,deck.size()),PERMANENT_CURSE)
			if not preview: animate_curse_added()
		Card.REWIND:
			var refill := round_refill()
			deal_in += refill
			gain_time(direct_gain(refill*drain*0.5),source_card)
		Card.ENTHRALLED:
			gain_time(direct_gain(10*unit),source_card)
		Card.LEAP:
			deal_in = maxf(0,deal_in-5*unit)
		Card.DEPOSIT:
			add_cache(5*unit)
		Card.HANDOFF:
			add_cache(10*unit)
		Card.MADNESS:
			kept[0] |= FREE_PLAY
			if not preview: definitions[deck_id(kept[0])] = definitions[card_type(kept[0])]
		Card.JUMP:
			add_cache(10*unit)
			deal_in = maxf(0,deal_in-10*unit)
		Card.LOAN:
			balance -= loan_seconds*unit
			gain_time(loan_seconds*unit,source_card)
		Card.LIGHTSPEED, Card.WITHDRAW:
			if card_type(effect)==Card.LIGHTSPEED and plays_this_round==1: add_cache(10*unit)
			balance -= 10*unit
			gain_time(10*unit,source_card)
		Card.FINANCING:
			balance -= 20*unit
			gain_time(20*unit,source_card)
			draw_cards(4)
		Card.SEARCH:
			draw_cards(4)
		Card.BULLET_TIME:
			bullet_multiplier *= 2.0
		Card.LOVE:
			gain_time(direct_gain(5*unit),source_card)
			draw_cards(2)
		Card.EXTRA_TIME:
			gain_time(direct_gain(5*unit),source_card)
		Card.QUICK_DEPOSIT, Card.ACCELERATE:
			var units := cache_to_process(effect)
			pending -= units
			balance += units*2
			if pending == 0: progress = 0
		Card.INTEREST:
			add_cache(interest_payout(effect))
		Card.REDRAW:
			var redraw_count := hand.size()
			if recycle_redraw: put_in_discard(deck_id(played_card))
			var discarded_hand := hand.duplicate()
			hand.clear()
			discard_cards(discarded_hand,preview)
			if not preview:
				slide_from.clear()
				lift.clear()
			draw_cards(redraw_count)
		Card.SPLIT_WITHDRAW, Card.FLEX_WITHDRAW:
			var amount := required_balance(effect)
			balance -= amount
			gain_time(amount,source_card)
			draw_cards(1)
		Card.NEUTRALIZE:
			balance -= 10*unit
			add_cache(10*unit)
		Card.JACKPOT:
			if card_rng.randi_range(0,1)==0:
				balance *= 2
			else:
				balance = floori(balance / 2.0)
		Card.UNEASE:
			if bonus_ready(effect,hand.size()):
				gain_time(direct_gain(5*unit),source_card)
				draw_cards(4)
		Card.INSTALLMENT:
			add_cache(10*unit)
			draw_cards(2)
		Card.CAPITAL:
			add_cache(30*unit)
		Card.SALARY:
			queued_salary += 5*unit
		Card.TONY:
			queued_tony_draws += 1
		Card.PLANNING:
			balance_resources(source_card)
		Card.DEVIL:
			gain_time(direct_gain(5*unit*hand.size()),source_card)
			var discarded_hand := hand.duplicate()
			hand.clear()
			discard_cards(discarded_hand,preview)
			if not preview:
				slide_from.clear()
				lift.clear()
		Card.MORTGAGE:
			discard_cards([remove_kept(0)],preview)
			if not preview: dock_anim = 0
			draw_cards(2)
		Card.CURSE:
			if effect>=CURSE_GAIN_UNIT: gain_time(direct_gain((effect >> 32)*unit),source_card)
		Card.REBATE:
			gain_time(rebate_payout(),source_card)
		Card.CHECKOUT:
			var bonus := direct_gain(10*unit) if bonus_ready(effect,hand.size()) else 0.0
			var withdrawn := checkout_amount(effect)
			balance -= withdrawn
			gain_time(withdrawn+bonus,source_card)
		Card.POCKET_WATCH:
			if bonus_ready(effect,hand.size()): add_cache(10*unit)
		Card.SEVERITY, Card.MERCY, Card.EQUILIBRIUM:
			match card_type(effect):
				Card.SEVERITY:
					kept[0] += DOUBLE_SECONDS
					if not preview:
						definitions[deck_id(kept[0])] = definitions[card_type(kept[0])]
				Card.MERCY:
					mercy_stacks += 1
				Card.EQUILIBRIUM:
					gain_time(direct_gain(round_duration*drain),source_card)
			deck.insert(card_rng.randi_range(0,deck.size()),PERMANENT_CURSE)
			if not preview: animate_curse_added()

var checking_unsubscribe := false

func time_blocked_hand_count() -> int:
	var blocked := 0
	for id in hand:
		var why := reason(id)
		if why in ["剩余时间不足", "时间不足"]: blocked += 1
	return blocked

func blocked_hand_count() -> int:
	var blocked := 0
	var legal := {}
	for id in hand:
		if not base_reason(id).is_empty(): blocked += 1
		else: legal[id] = int(legal.get(id,0))+1
	if boss!=Guest.SCALES or checking_unsubscribe: return blocked
	# A lethal-play preview may itself resolve another Unsubscribe.
	checking_unsubscribe = true
	for id in legal:
		if not survives_scales(id,false,0): blocked += legal[id]
	checking_unsubscribe = false
	return blocked

func gather_held_names():
	var names := kept.map(card_type)
	gather_from_piles(func(id): return card_type(id) in names)
	if Card.CURSE in names:
		var count := undrawn_curses
		if hard_mode: count = mini(count,maxi(0,HARD_HAND_LIMIT-int(return_slot_reserved)-hand.size()))
		if count<undrawn_curses: hand_limit_feedback = HAND_LIMIT_PULSE
		for i in count: hand.append(Card.CURSE)
		undrawn_curses -= count

func is_withdrawal_card(id: int) -> bool:
	for effect in parts(id):
		if card_type(effect) in Catalog.WITHDRAWAL_CARDS: return true
	return false

func gather_from_piles(matches: Callable):
	for pile in [deck,discard]:
		for i in range(pile.size()-1,-1,-1):
			if not matches.call(pile[i]): continue
			if hard_mode and hand.size()>=HARD_HAND_LIMIT-int(return_slot_reserved):
				hand_limit_feedback = HAND_LIMIT_PULSE
				return
			hand.append(pile.pop_at(i))

func card_tween(node: Node, speed := 1.0) -> Tween:
	var tween := node.create_tween().set_parallel(true).set_speed_scale(speed)
	if replaying:
		tween.pause()
		replay_tweens.append(tween)
	return tween

func advance_replay_tweens(delta: float):
	for i in range(replay_tweens.size()-1,-1,-1):
		var tween := replay_tweens[i]
		if not tween.is_valid() or not tween.custom_step(delta):
			replay_tweens.remove_at(i)

func animate_curse_added():
	if replay_seeking: return
	var token := Node2D.new()
	add_child(token)
	token.add_to_group("spent_cards")
	token.position = Vector2(590,408)
	token.draw.connect(Face.draw_curse_mark.bind(token,Vector2.ZERO,6.0,Color("#786980")))
	var tween := card_tween(token)
	tween.tween_property(token,"position",Vector2(618,351),0.34).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_OUT)
	tween.tween_property(token,"modulate:a",0.0,0.16).set_delay(0.18)
	tween.chain().tween_callback(token.queue_free)

func start_slide(removed: int):
	var survivors: Array[Rect2] = []
	for i in hand.size():
		if i != removed: survivors.append(card_rect(i))
	slide_from = survivors
	slide_left = SLIDE_SECONDS

func card_rect(i: int) -> Rect2:
	var w := minf(168, ((698.0 if Relic.RESERVE in owned_relics else 808.0)-10*(hand.size()-1))/maxi(1,hand.size()))
	var target := Rect2(48+i*(w+10),386,w,231)
	if i < slide_from.size() and slide_left > 0:
		var weight := pow(slide_left/SLIDE_SECONDS,3)
		return Rect2(target.position.lerp(slide_from[i].position,weight),target.size.lerp(slide_from[i].size,weight))
	return target

func displayed_card_rect(i: int) -> Rect2:
	var r := card_rect(i)
	if opening_left>0:
		var age := OPENING_HOLD-opening_left
		var dealt := smoothstep(0.06+0.07*i,0.51+0.07*i,age)
		r.position = Vector2(48+i*3,412).lerp(r.position,dealt)
	var ms_left := settle_left * 1000
	if ms_left > 0:
		var delay_ms := 50.0 * i / maxi(hand.size()-1,1)
		var t := clampf((DEAL_SETTLE_MS-ms_left-delay_ms)/(DEAL_SETTLE_MS-50.0),0,1)
		r.position += Vector2(6,16) * pow(1.0-t,2)
	if i<lift.size(): r.position.y -= lift[i]
	if pressed==i: r.position += get_local_mouse_position()-origin
	if shake>0 and shake_index==i: r.position.x += sin(shake*30)*7*shake
	if pressed==i and slot_at(get_local_mouse_position())>=0:
		r.position=r.position.lerp(slot_rect(slot_at(get_local_mouse_position())).position,0.55)
	return r

func hit(pos: Vector2) -> int:
	for i in range(hand.size()-1,-1,-1):
		if displayed_card_rect(i).has_point(pos): return i
	return -1

func update_card_cursor():
	var point := false
	if state=="play" and entrance_left<=0 and not hand_is_settling():
		var index := kept_index(slot_at(get_local_mouse_position()))
		if index>=0:
			point = reason(kept[index],true,index).is_empty()
		elif hover>=0:
			point = reason(hand[hover]).is_empty()
	elif state=="shop":
		point = not shop_purchases.is_empty() and UNDO_PURCHASE.has_point(get_local_mouse_position())
	elif state=="over" and not won and death_age>=DEATH_REVEAL:
		for rect: Rect2 in DEATH_ACTIONS.values():
			if rect.has_point(get_local_mouse_position()): point = true
	set_table_cursor(Input.CURSOR_POINTING_HAND if point else Input.CURSOR_ARROW)

func set_table_cursor(shape: Input.CursorShape):
	if cursor_shape!=shape:
		cursor_shape = shape
		Input.set_default_cursor_shape(shape)

func is_held() -> bool:
	return Time.get_ticks_msec()-press_started_ms >= HOLD_MS

func cancel_drop(pos: Vector2) -> bool:
	var dy := pos.y-origin.y
	return dy > -UP_DRAG if is_held() else dy >= 32

func open_deck_popup():
	if is_instance_valid(deck_popup): return
	pressed = -1
	set_table_cursor(Input.CURSOR_ARROW)
	var counts := pre_removal_deck if state=="over" and won else current_deck_counts()
	deck_popup = preload("res://deck_popup.gd").new()
	deck_layer.add_child(deck_popup)
	deck_popup.setup(font,pause_controls.get_child(0).get_theme_font("font"),deck_entries(counts),owned_relics,claimed_advance)
	deck_popup.dismissed.connect(close_deck_popup)
	edge_lens.hide()

func close_deck_popup():
	if not is_instance_valid(deck_popup): return
	if deck_popup.closing: return
	deck_popup.close()
	deck_popup.tree_exited.connect(func(): deck_popup = null)

func _input(e):
	if replaying: return
	if is_instance_valid(screen_transition):
		get_viewport().set_input_as_handled()
		return
	if is_instance_valid(deck_popup):
		if e is InputEventKey and e.keycode in [KEY_TAB,KEY_ESCAPE]:
			if e.pressed and not e.echo: close_deck_popup()
			get_viewport().set_input_as_handled()
		return
	if e is InputEventKey and e.keycode==KEY_TAB and (state in ["play","shop","relic"] or (state=="over" and (won or death_age>=DEATH_REVEAL))):
		if e.pressed and not e.echo: open_deck_popup()
		get_viewport().set_input_as_handled()
		return
	if OS.is_debug_build() and state=="play" and e is InputEventKey and e.keycode==KEY_F6 and e.pressed and not e.echo:
		get_viewport().set_input_as_handled()
		if recorder: recorder.action("debug_time")
		remaining += 10
		show_change(10)
		return
	if e is InputEventKey and e.pressed and not e.echo and e.keycode == KEY_M:
		music.toggle_mute()
		mute_changed.emit(music.muted)
		message("音乐已静音" if music.muted else "音乐已开启")
		return
	if state=="over" and not won and death_age<DEATH_REVEAL: return
	if e is InputEventKey and e.keycode==KEY_ESCAPE and e.pressed and not e.echo and state in ["play","shop","pause"]:
		if state=="pause":
			resume_game()
		else:
			state_before_pause = state
			pressed_action = ""
			pressed = -1
			state = "pause"
		get_viewport().set_input_as_handled()
		return
	if state=="pause" and e is InputEventMouseButton: return
	if state=="play" and hand_is_settling():
		if e is InputEventMouseButton or (e is InputEventKey and e.keycode>=KEY_1 and e.keycode<=KEY_9):
			get_viewport().set_input_as_handled()
			return
	if state=="over" and not won and e is InputEventMouseButton and e.button_index==MOUSE_BUTTON_LEFT:
		modal_mouse(e)
		return
	if entrance_left > 0 and state == "play" and not (e is InputEventKey and e.keycode in [KEY_ESCAPE, KEY_SPACE, KEY_A, KEY_S, KEY_D]): return
	if state=="defeat": return
	if state=="relic":
		if e is InputEventMouseButton and e.button_index==MOUSE_BUTTON_LEFT and e.pressed: relic_click(make_input_local(e).position)
		return
	if state == "shop":
		if e is InputEventMouseButton and e.button_index == MOUSE_BUTTON_LEFT and e.pressed:
			shop_click(make_input_local(e).position)
		return
	if e is InputEventKey and e.pressed and not e.echo:
		if e.keycode in [KEY_SPACE, KEY_A] and state == "play" and allow_space_slow:
			manual_speed = 1.0 if manual_speed==MANUAL_SLOW_SPEED else MANUAL_SLOW_SPEED
		elif e.keycode == KEY_S and state=="play":
			manual_speed = 1.0
		elif e.keycode == KEY_D and state=="play":
			manual_speed = 1.0 if manual_speed==MANUAL_FAST_SPEED else MANUAL_FAST_SPEED
		elif e.keycode == KEY_SPACE and state in ["ready","over"]: resume_game()
		elif pressed < 0 and e.keycode >= KEY_1 and e.keycode <= KEY_9: play_card(e.keycode-KEY_1)
	if e is InputEventMouseButton and e.button_index == MOUSE_BUTTON_RIGHT:
		if e.pressed and state == "play" and pressed < 0:
			var pos: Vector2 = make_input_local(e).position
			if kept_index(slot_at(pos))>=0:
				retrieve_kept(slot_at(pos))
			else:
				var index := hit(pos)
				if index >= 0: keep_card(index)
		return
	if e is InputEventMouseButton and e.button_index == MOUSE_BUTTON_LEFT:
		var pos: Vector2 = make_input_local(e).position
		if e.pressed:
			if state != "play":
				if state=="ready" and cover.has_point(pos): resume_game()
			elif kept_index(slot_at(pos))>=0:
				retrieve_kept(slot_at(pos))
			else:
				pressed = hit(pos)
				if pressed>=0 and reason(hand[pressed]).is_empty(): play_cue("paper")
				press_started_ms = Time.get_ticks_msec()
				origin = pos
		elif pressed >= 0:
			var i := pressed
			if slot_at(pos)>=0:
				keep_card(i,slot_at(pos))
			elif not cancel_drop(pos):
				play_card(i,false)
			pressed = -1

func retrieve_kept(slot := 0):
	if hard_mode and hand.size()>=HARD_HAND_LIMIT:
		hand_limit_feedback = HAND_LIMIT_PULSE
		return
	play_cue("hold")
	start_slide(-1)
	hand.append(remove_kept(kept_index(slot)))
	slide_from.append(kept_rect(slot))
	if recorder: recorder.action("retrieve",[slot])

func suspend_to_menu():
	edge_lens.hide()
	hide()
	process_mode = Node.PROCESS_MODE_DISABLED
	visitor_fx.hide()
	music.set_voices_paused(true)

func resume_game():
	if state == "over":
		activate_action("重开")
		return
	if state=="ready":
		opening_left = OPENING_HOLD
		if recorder: recorder.begin(self,"play")
		checkpoint_play_start()
	state = state_before_pause if state=="pause" else "play"

func label(x,y,s,size,color=INK,surface: Node2D=self):
	surface.draw_string(font, Vector2(x,y), L.t(str(s)), HORIZONTAL_ALIGNMENT_LEFT,-1,size,color)

func show_change(amount: float):
	if amount != 0:
		time_change = amount
		change_age = 1

func scrim(color: Color) -> Color:
	return Color(Color.WHITE,color.a) if dark_theme else color

func tile(r: Rect2,c: Color):
	draw_rect(r,c)

const DISPLAY_LIMIT := 999999

func time_readout(with_unit := false) -> String:
	if remaining>DISPLAY_LIMIT: return L.t("永恒")
	if with_unit: return L.t("%.1f 秒") % remaining
	var value := ceilf(remaining*10)/10 if state=="play" and remaining<=1.0 else remaining
	var text := "%05.1f" % value
	return text if font.get_string_size(text,HORIZONTAL_ALIGNMENT_LEFT,-1,68).x<=315 else "%.0f" % value

func bank_readout(value: int, padded := true) -> String:
	if value>DISPLAY_LIMIT: return L.t("无限")
	return "%02d" % value if padded else str(value)

func fitted_readout(pos: Vector2, text: String, width: float, size_px: int, ink := INK, align := HORIZONTAL_ALIGNMENT_LEFT, surface: Node2D=self):
	var measured := font.get_string_size(text,HORIZONTAL_ALIGNMENT_LEFT,-1,size_px).x
	if measured>width:
		size_px = maxi(1,floori(size_px*width/measured))
		while size_px>1 and font.get_string_size(text,HORIZONTAL_ALIGNMENT_LEFT,-1,size_px).x>width:
			size_px -= 1
	surface.draw_string(font,pos,text,align,width,size_px,ink)

func caption(pos: Vector2,s: String,size: int,c: Color,width: float):
	draw_multiline_string(font,pos,L.t(s),HORIZONTAL_ALIGNMENT_LEFT,width,size,2,c)

func offer_description(text: String, width: float) -> TextParagraph:
	var paragraph := TextParagraph.new()
	paragraph.break_flags = TextServer.BREAK_MANDATORY | TextServer.BREAK_WORD_BOUND | TextServer.BREAK_ADAPTIVE
	paragraph.width = width
	paragraph.add_string(L.t(text),font,16,"en" if L.english else "zh")
	return paragraph

func shop_description(text: String, width: float, font_size := 16, render_at := Vector2.INF, ink := INK, original := "", max_height := 65.0) -> TextParagraph:
	var paragraph := TextParagraph.new()
	paragraph.break_flags = TextServer.BREAK_MANDATORY | TextServer.BREAK_WORD_BOUND | TextServer.BREAK_ADAPTIVE
	paragraph.width = width
	var wrapped := Face.wrap_description(L.t(text),font,width,font_size)
	paragraph.add_string(wrapped,font,font_size,"en" if L.english else "zh")
	if paragraph.get_size().y>max_height and font_size>8:
		return shop_description(text,width,font_size-1,render_at,ink,original,max_height)
	if render_at!=Vector2.INF:
		paragraph.draw(get_canvas_item(),render_at,ink)
		if not original.is_empty():
			Face.draw_changed_numbers(self,paragraph,wrapped,original,render_at,Color(INSCRIPTION_INK,ink.a))
	return paragraph

func rate_caption() -> String:
	var caption := ""
	if not is_equal_approx(world_speed,1.0): caption += "   "+L.t("流速 ×%.2f") % world_speed
	if not is_equal_approx(drain,1.0): caption += "   "+L.t("消耗 ×%.2f") % drain
	return caption

func boss_opening_loss_applies(local_round: int) -> bool:
	return hard_mode and visitor>=0 and local_round>boss_start and local_round<=stage_length

func reserve_bar_seconds() -> float:
	var at_boundary := maxf(0.0,remaining-deal_in*drain)
	var retained := 0.5 if death_phase==Death.ANGER else 1.0
	if boss_opening_loss_applies(stage_round+1):
		retained *= 1.0-BOSS_OPENING_LOSS
	return remaining-at_boundary*(1.0-retained)

func _draw():
	if state=="play" and entrance_left<=0:
		report_visible_cards(hand+kept)
	elif state=="shop":
		report_visible_cards(offers+owned_card_types())
	tile(Rect2(-48,-32,1216,764),PAPER)
	var danger := remaining <= deal_in*drain
	var drag := pressed >= 0 and get_local_mouse_position().distance_to(origin)>12
	label(48,36,L.t("阶段 %02d") % stage,24)
	label(48,61,L.t("第 %d 回合") % round_number + rate_caption(),16,MUTED)
	label(306,43,"时间牌桌",26)
	if stage==FINAL_STAGE and stage_round>=4: label(584,43,L.t("死亡   ·   ")+L.t(Death.NAMES[death_phase]) if death_phase>=0 else "死亡将至",18)
	elif round_number>SHOP_INTERVAL: label(584,43,L.t("距商店 %.1f 秒") % (deal_in+(2-(round_number-1)%3)*round_duration),18)
	label(856,43,L.t("已坚持 %.1f 秒") % elapsed,18)
	draw_line(Vector2(48,73),Vector2(1072,73),INK,1)
	var clock_rect := Rect2(48,85,352,225)
	var safe_tint := Color("#e0eddc").lerp(Color("#b0dcb9"),reserve_green)
	var tint := safe_tint.lerp(Color("#f3b9a9"),danger_heat)
	if change_age>0:
		tint = tint.lerp(Color("#ffc1a9") if time_change<0 else Color("#9ce2b8"),sin(PI*change_age)*0.025)
	tile(clock_rect,tint)
	label(70,121,"剩余时间",19,MINT.lerp(CORAL,danger_heat))
	var predicted_time := reserve_bar_seconds()
	var predicted_loss := remaining-predicted_time
	if predicted_loss>0:
		var seconds := ("%.1f" % predicted_loss).trim_suffix(".0")
		fitted_readout(Vector2(175,121),L.t("回合结束时失去 %s 秒") % seconds,198,16,CORAL,HORIZONTAL_ALIGNMENT_RIGHT)
	if death_phase>=Death.SORROW and stage_round<stage_length:
		var next_draw := phase_draw_count(opening_draw_count())+queued_tony_draws*phase_draw_count(4)
		draw_string(font,Vector2(175,145 if predicted_loss>0 else 121),L.t("下回合发 %d 张") % next_draw,HORIZONTAL_ALIGNMENT_RIGHT,198,16,MUTED)
	var last_second := state == "play" and remaining <= 1.0
	var time_text := time_readout()
	label(67,208,time_text,68,INK)
	var deal_color := Color("#aa480c") if danger else MINT
	var reserve_color := Color("#f7af68") if danger else Color("#a8d2b0")
	var track := Rect2(74,286,300,5)
	var deal_width := track.size.x*clampf(deal_in/round_duration,0,1)
	var reserve_width := track.size.x*clampf(predicted_time/(round_duration*drain),0,1)
	tile(track,Color("#cdd3c5"))
	tile(Rect2(track.position,Vector2(reserve_width,5)),reserve_color)
	tile(Rect2(track.position,Vector2(deal_width,5)),deal_color)
	if reserve_width<deal_width or danger: tile(Rect2(track.position,Vector2(reserve_width,5)),reserve_color)
	var current_width := track.size.x*clampf(remaining/(round_duration*drain),0,1)
	if current_width>reserve_width:
		tile(Rect2(track.position+Vector2(reserve_width,0),Vector2(current_width-reserve_width,track.size.y)),Color("#d4d98e"))
	var remaining_cost := deal_in*drain
	var countdown := L.t("距离商店  %.1f 秒") % remaining_cost if shop_follows() else L.t("下次发牌  %.1f 秒") % remaining_cost
	if boss==Guest.DEATH and (stage_round-DEATH_START)%2==1 and stage_round<stage_length:
		countdown = L.t("%s  %.1f 秒后开始") % [L.t(Death.NAMES[death_phase+1]),remaining_cost]
	if boss>=0 and stage_round==stage_length: countdown = L.t("%.1f 秒后打败Boss") % remaining_cost
	fitted_readout(Vector2(74,275),countdown,175 if round_number>=4 else 300,18 if shop_follows() else 16,INK if shop_follows() or stage_round==stage_length else MUTED)
	if round_number >= 4: draw_string(font,Vector2(219,275),L.t("每回合 %.1f 秒") % (round_duration*drain),HORIZONTAL_ALIGNMENT_RIGHT,155,15,MUTED)
	if change_age>0:
		var change_text := L.t("%+d 秒") % roundi(time_change) if is_equal_approx(time_change,roundf(time_change)) else L.t("%+.1f 秒") % time_change
		var beside := font.get_string_size(time_text,HORIZONTAL_ALIGNMENT_LEFT,-1,68).x<207 and font.get_string_size(change_text,HORIZONTAL_ALIGNMENT_LEFT,-1,22).x<108
		fitted_readout(Vector2(283,175+12*change_age) if beside else Vector2(74,240),change_text,108 if beside else 300,22,MINT if time_change>0 else CORAL)
	var inset := 186 if boss>=0 else 0
	tile(Rect2(417,85,655-inset,225),Color("#eaeade"))
	label(445,127,"时间银行",27)
	var frozen := death_phase>=Death.BARGAIN
	var rule := L.t("每处理1秒缓存，获得2秒存款")
	var bank_title_end := 445+font.get_string_size(L.t("时间银行"),HORIZONTAL_ALIGNMENT_LEFT,-1,27).x
	var rule_pos := Vector2(maxf(759-inset,bank_title_end+16),124)
	var rule_ink := Color(MUTED,0.62) if frozen else MUTED
	draw_string(font,rule_pos,rule,HORIZONTAL_ALIGNMENT_LEFT,-1,17,rule_ink)
	if frozen:
		var start := rule_pos+Vector2(0,-6)
		draw_line(start,start+Vector2(font.get_string_size(rule,HORIZONTAL_ALIGNMENT_LEFT,-1,17).x,0),rule_ink,1.2,true)
	draw_line(Vector2(445,145),Vector2(1044-inset,145),Color("#c7cabb"),1)
	label(446,190,"缓存区",18,MUTED)
	var cache_text := bank_readout(pending)
	var savings_text := bank_readout(balance)
	var bar_x := 627-inset*0.38
	var bar_width := 160-inset*0.5
	var savings_x := 846.0-inset
	var right := 1044.0-inset
	var extra := maxf(0,442+font.get_string_size(cache_text,HORIZONTAL_ALIGNMENT_LEFT,-1,68).x+12-bar_x)
	var savings_room := clampf(font.get_string_size(savings_text,HORIZONTAL_ALIGNMENT_LEFT,-1,68).x,98,198)
	var shift := minf(extra,right-savings_x-savings_room)
	savings_x += shift
	bar_x += shift
	var compact := minf(extra-shift,bar_width-32)
	bar_x += compact
	bar_width -= compact
	var cache_width := bar_x-442-12
	var savings_width := right-savings_x
	label(savings_x+4,190,"存款区",18,MUTED)
	fitted_readout(Vector2(442,272),cache_text,cache_width,68)
	fitted_readout(Vector2(savings_x,272),savings_text,savings_width,68)
	tile(Rect2(bar_x,227,bar_width,5),Color(Color("#c2c7b7"),0.30 if frozen else 1.0))
	if pending>0: tile(Rect2(bar_x,227,bar_width*progress,5),Color(MINT,0.24 if frozen else 1.0))
	for account in 2:
		var strength := bank_feedback[account]
		if strength > 0:
			var amount := bank_change[account]
			var color := MINT if amount > 0 else CORAL
			var x := 442.0 if account==0 else savings_x
			fitted_readout(Vector2(x,291+strength*5),"%+d" % amount,cache_width if account==0 else savings_width,20,Color(color,minf(1,strength*4)))
	if state=="play" and boss>=0 and boss!=Guest.DEATH and entrance_left<=0: paint_visitor_effect(savings_x,savings_width)
	if flash>0 and bank_feedback.y<=0: label(savings_x,291+flash*5,"+2",20,MINT)
	if boss==Guest.DEATH and state=="play" and entrance_left<=0:
		phase_face(VISITOR_SEAT,death_phase,L.t("%d / 2 回合") % (1+(stage_round-DEATH_START)%2),encounter_hover)
	elif boss>=0 and boss!=Guest.DEATH and state not in ["shop","defeat"] and entrance_left<=0:
		var footer := L.t("本回合已出 %d / %d") % [plays_this_round,reaper_limit] if boss==Guest.REAPER else ""
		event_face(VISITOR_SEAT,boss,visitor_name(boss),visitor_rule(boss),L.t("访客   %d / 3") % (stage_round-boss_start+1),footer,self,encounter_hover if state=="play" else 0.0)
	var divider := slot_rect(0).position.x-20
	if hard_mode and hand.size()>=HARD_HAND_LIMIT-2: hand_limit_revealed = true
	var show_hand_limit := hard_mode and hand_limit_revealed
	var pulse := clampf(hand_limit_feedback/HAND_LIMIT_PULSE,0,1)
	if pulse>0:
		var area := Rect2(40,327,divider-47,301)
		tile(area,Color(CORAL,0.10*pulse))
		draw_rect(area,Color(CORAL,0.78*pulse),false,2,true)
	label(48,359,"手牌",24)
	if show_hand_limit:
		label(121,357,"%d/%d" % [hand.size(),HARD_HAND_LIMIT],16,MUTED.lerp(CORAL,0.15*pulse))
	if bullet_multiplier>1.0: label(360,64,L.t("获时 ×%.0f · 禁抽") % bullet_multiplier,15,MINT)
	var relic_names := PackedStringArray()
	for relic in owned_relics: relic_names.append(Relics.display_name(relic))
	var relic_x := 185 if show_hand_limit else 123
	fitted_readout(Vector2(relic_x,356),"  ·  ".join(relic_names), (480 if boss==Guest.WATCH else 568)-relic_x,14,MUTED)
	fitted_readout(Vector2(579,357),L.t("牌堆 %02d    弃牌 %02d") % [deck.size(),discard.size()],divider-589,17,MUTED)
	draw_line(Vector2(divider,336),Vector2(divider,624),Color("#c2c6bb"),1)
	label(divider+20,359,"保留格",22)
	# Draw light beneath all faces so it cannot wash over neighboring cards.
	for i in hand.size():
		if condition_highlight(hand[i],-1,i):
			draw_style_box(CARD_GLOW,displayed_card_rect(i))
	for slot in (2 if Relic.RESERVE in owned_relics else 1):
		var index := kept_index(slot)
		if index>=0 and condition_highlight(kept[index],index):
			draw_style_box(CARD_GLOW,kept_rect(slot))

	for slot in (2 if Relic.RESERVE in owned_relics else 1):
		var r := slot_rect(slot)
		var index := kept_index(slot)
		if index>=0:
			var blocked := reason(kept[index],true,index)
			card_face(kept_rect(slot),kept[index],"已保留","点击取回" if blocked.is_empty() else blocked,false,not blocked.is_empty(),self,condition_highlight(kept[index],index))
		else:
			var inside := drag and r.has_point(get_local_mouse_position())
			tile(r,Color("#cee6d5") if inside else Color("#e9ebe1"))
			var corners := [r.position,Vector2(r.end.x,r.position.y),r.end,Vector2(r.position.x,r.end.y)]
			for i in 4: draw_dashed_line(corners[i],corners[(i+1)%4],MINT if inside else MUTED,2,7)
			var c := r.get_center()
			draw_line(c-Vector2(12,0),c+Vector2(12,0),MINT,2)
			draw_line(c-Vector2(0,12),c+Vector2(0,12),MINT,2)
			fitted_readout(c+Vector2(-r.size.x/2+5,44),L.t("松开保留" if inside else "保留到下次发牌"),r.size.x-10,16,MUTED,HORIZONTAL_ALIGNMENT_CENTER)
	for i in hand.size():
		if i!=pressed: paint_card(i)
	if pressed>=0: paint_card(pressed)
	draw_line(Vector2(48,639),Vector2(1072,639),INK,1)
	if pressed >= 0:
		var pos := get_local_mouse_position()
		if slot_at(pos)>=0:
			label(48,674,"松开保留" if kept_index(slot_at(pos))<0 else "松开替换",18,MINT)
		elif is_held():
			label(48,674,"上拖出牌，松开取消" if cancel_drop(pos) else "松开出牌",18,MUTED)
		else:
			label(48,674,"下拖取消出牌",18,MUTED)
	elif last_second:
		label(48,674,"抓紧时间",18,CORAL)
	else:
		var controls := L.t("点击出牌 / 右键保留 / Esc 暂停") + L.t(" / Tab 卡组")
		if stage>=2: controls += L.t(" / D 加速")
		label(48,674,controls,16,MUTED)
	if note_time>0: label(701,674,note,17,MUTED)
	if state=="play" and opening_left>0:
		var reveal := smoothstep(0.0,0.40,OPENING_HOLD-opening_left)
		tile(Rect2(0,0,1120,700),Color(PAPER,1.0-reveal))
	if state=="defeat":
		paint_defeat()
		return
	if state=="play" and entrance_left>0:
		if boss==Guest.DEATH: paint_death_entrance()
		else: paint_entrance()
		return
	if state=="relic":
		paint_relics()
		return
	if state=="shop":
		paint_shop()
		return
	if state=="over":
		paint_result()
		return
	if state=="pause":
		if state_before_pause=="shop": paint_shop()
		paint_pause()
		return
	if state=="ready":
		tile(Rect2(0,0,1120,700),scrim(Color(0.03,0.06,0.1,0.84)))
		tile(cover,PANEL)
		tile(Rect2(300,175,520,6),MINT)
		label(341,255,"TIME CARD",22,MINT)
		label(337,330,"时间牌桌",52)
		label(341,389,"用手牌存取时间，在倒计时中坚持更久。",19)
		label(341,478,"点击或按空格   /   开始游戏",20,MINT)

func draw_modal_actions(primary: String,surface: Node2D=self):
	var actions := DEATH_ACTIONS
	for action in actions:
		var r: Rect2 = actions[action]
		var hovered := r.has_point(surface.get_local_mouse_position())
		var main: bool = action==primary
		var fill := MINT if main else PAPER
		if hovered: fill = fill.darkened(0.12) if main else fill.lerp(MINT,0.10)
		if hovered and pressed_action==action: fill = fill.darkened(0.10)
		surface.draw_rect(r,fill)
		surface.draw_rect(r,MINT if main or hovered else Color("#aab6aa"),false,1)
		var shortcut := ""
		if main: shortcut = "空格"
		elif action=="查看卡组": shortcut = "Tab"
		var ink := PAPER if main else INK
		label(r.position.x+18,r.get_center().y+7,action,20 if main else 18,ink,surface)
		if shortcut!="":
			surface.draw_string(font,r.position+Vector2(0,r.size.y/2+5),L.t(shortcut),HORIZONTAL_ALIGNMENT_RIGHT,r.size.x-17,14,Color(ink,0.78))

func paint_pause():
	tile(Rect2(-48,-32,1216,764),scrim(Color(INK,0.60)))
	var panel := Rect2(331,200,458,289)
	tile(Rect2(panel.position+Vector2(3,4),panel.size),Color(INK,0.18))
	tile(panel,PAPER)
	draw_rect(panel,INK,false,1)
	label(359,253,"已暂停",33)
	fitted_readout(Vector2(544,249),L.t("困难模式" if hard_mode else "普通模式"),217,18,MUTED,HORIZONTAL_ALIGNMENT_RIGHT)
	draw_line(Vector2(359,269),Vector2(761,269),Color("#b6bdae"),1)
	label(359,301,"剩余时间",15,MUTED)
	fitted_readout(Vector2(359,340),time_readout(true),196,32,MINT)
	fitted_readout(Vector2(563,337),L.t("阶段 %02d   /   第 %d 回合") % [stage,round_number],198,17,MUTED,HORIZONTAL_ALIGNMENT_RIGHT)

func paint_card(i: int):
	var r := displayed_card_rect(i)
	var k: int = hand[i]
	card_face(r,k,"%02d" % (i+1),reason(k),hover==i or pressed==i,not reason(k).is_empty(),self,condition_highlight(k,-1,i))

func card_seconds(card_id: int) -> float:
	match card_type(card_id):
		Card.CHECKOUT: return checkout_amount(card_id)+(10*seconds_factor(card_id) if bonus_ready(card_id,hand.size()) else 0)
		Card.REWIND: return round_refill()
		Card.ADJOURN: return deal_in*0.5
		Card.LEAP: return minf(5*seconds_factor(card_id),deal_in)
		Card.REBATE: return rebate_payout()
		Card.DEVIL: return 5*seconds_factor(card_id)*maxi(0,hand.size()-1)
		Card.COPY:
			if not kept.is_empty() and Card.COPY not in parts(kept[0]).map(card_type): return card_seconds(kept[0])
		Card.QUICK_DEPOSIT, Card.ACCELERATE: return cache_to_process(card_id)
		Card.INTEREST: return interest_payout(card_id)
		Card.EQUILIBRIUM: return round_duration*drain
	return (fruit_seconds() if card_type(card_id)==Card.FRUIT else Face.base_seconds(card_type(card_id),split_withdraw_seconds,loan_seconds))*seconds_factor(card_id)

func animate_play(k: int,r: Rect2,index: int):
	if replay_seeking: return
	var ghost := Node2D.new()
	add_child(ghost)
	ghost.add_to_group("spent_cards")
	ghost.position = r.position
	var local_rect := Rect2(Vector2.ZERO,r.size)
	var lit := condition_highlight(k,-1,index)
	if lit: ghost.draw.connect(ghost.draw_style_box.bind(CARD_GLOW,local_rect))
	ghost.draw.connect(card_face.bind(local_rect,k,"%02d" % (index+1),"",false,false,ghost,lit))
	var tween := card_tween(ghost,ANIMATION_SPEED)
	tween.tween_property(ghost,"position:y",r.position.y-60,0.24).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_OUT)
	tween.tween_property(ghost,"modulate:a",0.0,0.24)
	tween.chain().tween_callback(ghost.queue_free)

static var printed_seconds := RegEx.create_from_string(r"[0-9]+(?=\s*(?:秒|s\b))|(?<=[取付存加减])\d+")

func has_printed_seconds(id: int) -> bool:
	for part in parts(id):
		if printed_seconds.search(definitions[card_type(part)].description): return true
	return inscription_relic==Relic.DEPOSIT_STAMP and inscription_count(id)>0

func fruit_seconds() -> int:
	return 10+5*(stage-1)

func scaled_seconds_text(text: String, factor: int) -> String:
	if factor==1: return text
	var matches := printed_seconds.search_all(text)
	matches.reverse()
	for result in matches:
		text = text.left(result.get_start()) + str(result.get_string().to_int()*factor) + text.substr(result.get_end())
	return text

func original_description(id: int, compact := false) -> String:
	if seconds_factor(id)==1 and discount_steps(id)==0 and card_type(id)!=FUSED: return ""
	return card_description(id,compact,true)

func is_enhanced(id: int) -> bool:
	if id<0: return false
	if card_type(id)==FUSED: return true
	if card_type(id)==Card.CURSE and id>=CURSE_GAIN_UNIT: return true
	if id & FREE_PLAY: return true
	if card_type(id)==Card.HANDOFF and discount_steps(id)>0: return true
	if card_type(id)==Card.FRUIT and stage>1: return true
	if inscription_count(id)>0: return true
	for part in parts(id):
		if seconds_factor(part)>1: return true
	return false

# Match only gain wording on cards whose resolution actually credits remaining time.
static var gain_words := RegEx.create_from_string(r"(?i)(?:额外)?获得\s*\d+\s*秒|取出\s*\d+\s*秒(?:存款)?|[取加]\d+(?:秒)?|获得补足时间的一半|(?:withdraw|take|borrow|gain)\s+\d+s(?: each| more)?|\+\d+s(?: each)?|gain half the time restored")

func inactive_effect_ranges(id: int, compact: bool) -> Array[Vector2i]:
	var ranges: Array[Vector2i] = []
	if death_phase<Death.BARGAIN: return ranges
	var offset := 0
	for part in parts(id):
		var text := card_description(part,compact)
		var kind := card_type(part)
		var phrase := ""
		if kind in [Card.QUICK_DEPOSIT,Card.ACCELERATE]:
			phrase = text
		elif death_phase==Death.ACCEPT:
			match kind:
				Card.REBATE: phrase = text
				Card.MERCY,Card.EQUILIBRIUM: phrase = text.get_slice("\n",0)
				Card.BULLET_TIME: phrase = ("Double gains" if compact else "Double time gains") if L.english else ("获时翻倍" if compact else "本回合获得时间翻倍")
				Card.CURSE,Card.UNSUBSCRIBE,Card.ENTHRALLED,Card.REWIND,Card.WITHDRAW,Card.LOAN,Card.FINANCING,Card.SPLIT_WITHDRAW,Card.FLEX_WITHDRAW,Card.UNEASE,Card.EXTRA_TIME,Card.LOVE,Card.DEVIL,Card.INGENUITY,Card.CHECKOUT,Card.INSURANCE:
					for hit in gain_words.search_all(text):
						ranges.append(Vector2i(offset+hit.get_start(),offset+hit.get_end()))
		if not phrase.is_empty() and text.begins_with(phrase):
			ranges.append(Vector2i(offset,offset+phrase.length()))
		offset += text.length()+1
	return ranges

func combat_description(id: int, compact := false) -> String:
	var text := card_description(id,compact)
	if death_phase==Death.DENIAL and not parts(id).any(func(part): return card_type(part)==Card.FERVOR):
		return text+"\n"+L.t("打出后销毁此牌")
	return text

static var draw_amount := RegEx.create_from_string(r"(?i)(?:抽|draw)\s*(\d+)")

func phase_draw_text(text: String) -> String:
	if death_phase<Death.SORROW or state=="over": return text
	var hits := draw_amount.search_all(text)
	hits.reverse()
	for hit in hits:
		var amount := phase_draw_count(hit.get_string(1).to_int())
		text = text.left(hit.get_start(1))+str(amount)+text.substr(hit.get_end(1))
	return text

func card_description(id: int, compact := false, original := false) -> String:
	var base := card_type(id)
	if base==FUSED:
		var lines := PackedStringArray()
		for part in parts(id):
			lines.append(card_description(part,compact,original))
		return "\n".join(lines)
	var text: String = definitions[base].compact if compact else definitions[base].description
	if base == Card.COPY and not compact and Relic.RESERVE in owned_relics:
		if L.english: return "Play a copy of the first held card."
		text = text.replace("保留格","第一个保留格")
	if base==Card.SEVERITY and not compact and Relic.RESERVE in owned_relics:
		return L.t(text).replace("your held card","your first held card").replace("保留牌","第一张保留牌")
	text = phase_draw_text(L.t(text))
	if base==Card.FRUIT: text = text.replace("10",str(fruit_seconds()))
	if base==Card.CURSE and id>=CURSE_GAIN_UNIT:
		text += "\n"+L.t("获得 %d 秒") % (id >> 32)
	if death_phase>=Death.SORROW and state!="over" and base==Card.REDRAW:
		text = L.t("弃牌少抽1") if compact else L.t("弃掉其他手牌，抽牌数比弃牌数少 1 张")
	if death_phase==Death.DENIAL and base==Card.SPLIT_WITHDRAW:
		text = text.replace("\n此牌回手","").replace("回手","").replace("\nReturn this to hand.","").replace(", return","")
	if base==Card.ENTHRALLED: text = text.replace("3",str(3-enthralled_plays(id)))
	if original: return text
	text = scaled_seconds_text(text,seconds_factor(id))
	if id & FREE_PLAY:
		text += "\n"+("No time cost" if L.english else "打出耗时为 0")
	if base==Card.HANDOFF:
		var cost := str(int(time_cost(id)))
		var full := str(10*seconds_factor(id))
		text = text.replace("Pay "+full,"Pay "+cost) if L.english else text.replace("付"+full+"秒","付"+cost+"秒").replace("支付 "+full+" 秒","支付 "+cost+" 秒")
	return text

func card_face(r: Rect2,card_id: int,tag: String,status: String,active: bool,blocked := false, surface: Node2D = null, highlight := false):
	if surface == null: surface = self
	var p := r.position
	var definition: Dictionary = definitions[card_type(card_id)]
	var accent: Color = definition.color
	var face_ink := Color("#687071") if blocked else INK
	var print_art := draw_card_print.bind(card_id,active or r.has_point(surface.get_local_mouse_position())) if is_enhanced(card_id) else Callable()
	var c := Face.art(surface,font,r,card_type(card_id),definition,tag,active,blocked,highlight,entrance_left>0,card_seconds(card_id)/round_duration,print_art)
	var small := r.size.x<120
	var body := combat_description(card_id,small)
	Face.body(surface,font,r,definition.title,body,face_ink,inscription_label(card_id),original_description(card_id,small),is_enhanced(card_id),inactive_effect_ranges(card_id,small))
	if blocked:
		surface.draw_rect(r.grow(1),Color(PAPER,0.32))
		var bar := Rect2(p+Vector2(1,196),Vector2(r.size.x-2,34))
		fitted_readout(bar.position+Vector2(2,23),L.t("不可出" if small and status!="时间不足" else status),bar.size.x-4,14,Color("#52565a"),HORIZONTAL_ALIGNMENT_CENTER,surface)
	elif status!="":
		surface.draw_line(p+Vector2(9,198),p+Vector2(r.size.x-9,198),accent,2)
		surface.draw_string(font,p+Vector2(9,219),L.t("暂不可用" if small and status!="点击取回" else status),HORIZONTAL_ALIGNMENT_LEFT,-1,12,MUTED)


	if surface==self and state=="play" and boss==Guest.REAPER:
		var ink: Color = INKS[boss]
		var available := maxi(0,reaper_limit-plays_this_round)
		var segment_width := minf(10,(r.size.x-14)/5)
		var marks := mini(reaper_limit,5)
		if reaper_limit>marks:
			surface.draw_string(font,p+Vector2(2,19),str(available),HORIZONTAL_ALIGNMENT_RIGHT,r.size.x-10,13,ink)
		for j in (marks if marks==reaper_limit else 0):
			var mark := Rect2(r.end.x-7-(marks-j)*(segment_width+2),p.y+12,segment_width,3)
			var tip := mark.position+Vector2(0,5)
			var shape := PackedVector2Array([tip,tip+Vector2(3,-5),tip+Vector2(segment_width,-7),tip+Vector2(segment_width-3,-2)])
			surface.draw_colored_polygon(shape,ink if j<available else Color(ink,0.20))
		if available==0:
			draw_reaper_seal(surface,r,c,ink)
		if effect_left>0 and available<marks and marks==reaper_limit:
			var mark_x := r.end.x-7-(marks-available)*(segment_width+2)
			surface.draw_line(Vector2(mark_x,p.y+12),Vector2(mark_x+segment_width,p.y+12-7*(1-effect_left/0.42)),Color(ink,effect_left/0.42),2,true)

# Paired wings close over the artwork; the title, rules and reserve interaction stay readable.
func draw_reaper_seal(surface: Node2D,r: Rect2,center: Vector2,ink: Color):
	var close := smoothstep(0.0,0.25,0.42-effect_left)
	if close<0.01: return
	for side in [-1.0,1.0]:
		var span := (r.size.x*0.5-8.0)*float(side)
		var root := center+Vector2(span,-13)
		for i in 3:
			var offset := Vector2(-span*0.09*i,5.0*i)
			var base := root+offset
			var tip := base.lerp(center+Vector2(span*0.12*i,4+5*i),close)
			var fin := PackedVector2Array([base,base+Vector2(0,6),tip])
			surface.draw_colored_polygon(fin,Color(ink,0.94-i*0.13))
	if close>0.01:
		var pin := PackedVector2Array([Vector2(0,-7),Vector2(5,0),Vector2(0,7),Vector2(-5,0)])
		for j in pin.size(): pin[j]=center+Vector2(0,4)+pin[j]*close
		surface.draw_colored_polygon(pin,ink)
		surface.draw_line(center+Vector2(0,1),center+Vector2(0,7),Color(PAPER,close),1.5,true)

const SHOP_ENTER_DURATION := 0.18
var shop_enter_left := 0.0

func roll_shop_seconds(id: int, preview := false) -> int:
	if not has_printed_seconds(id): return id
	var doublings := Shop.roll_doublings(definitions[id].tier,stage,maxi(0,floori(float(stage_round-1)/SHOP_INTERVAL)),card_rng)
	var result := id+doublings*DOUBLE_SECONDS
	if doublings>0 and not preview: definitions[result] = definitions[id]
	return result

func open_shop():
	shop_enter_left = SHOP_ENTER_DURATION
	shop_price_step = shop_price_increase(remaining)
	shop_purchases.clear()
	state = "shop"
	offers.clear()
	for slot in 3:
		offers.append(Shop.draw_offer(shop_visit,LAST_SHOP_VISIT,offers,card_rng,hard_mode,definitions))
	for i in offers.size():
		offers[i] = roll_shop_seconds(offers[i])
	RunRandom.shuffle(offers,card_rng)
	price = 0
	selected = -1
	bought_card = -1
	exchange_age = 1
	shop_lift.fill(0)
	checkpoint_reached.emit("shop")

func previewing() -> bool:
	return visitor>=0 and stage_round in [boss_start-3,boss_start]

func offer_rect(i: int) -> Rect2:
	if previewing(): return Rect2(128+i*212,193,200,141)
	return Rect2(128+i*294,193,276,141)

func displayed_offer(i: int) -> Rect2:
	var r := offer_rect(i)
	r.position.y -= shop_lift[i]
	return r

func replace_rect(k: int) -> Rect2:
	var stride := 128 if previewing() else 174
	return Rect2(128+(k%5)*stride,399+floori(k/5.0)*35,stride-9,31)

func can_buy_offer() -> bool:
	return remaining>price

func undo_purchase():
	if shop_purchases.is_empty(): return
	var purchase: Dictionary = shop_purchases.pop_back()
	if recorder:
		var base := card_type(purchase.offer)
		recorder.picks[base]=maxi(0,int(recorder.picks.get(base,0))-1)
	purchase.pile[purchase.index] = purchase.original
	offers[purchase.slot] = purchase.offer
	price = purchase.cost
	remaining += price
	show_change(price)
	selected = -1
	bought_card = -1
	exchange_age = 1
	note_time = 0
	play_cue("click")
	if recorder: recorder.action("undo")

func shop_click(pos: Vector2):
	if state != "shop" or shop_enter_left>0: return
	if UNDO_PURCHASE.has_point(pos):
		undo_purchase()
		return
	if EXIT_SHOP.has_point(pos):
		if recorder: recorder.action("leave_shop")
		var skipped := shop_purchases.is_empty()
		shop_purchases.clear()
		if skipped:
			show_change(gain_time(skip_reward))
		deck.append_array(discard)
		discard.clear()
		RunRandom.shuffle(deck,card_rng)
		if stage_round==boss_start:
			if death_phase==Death.DENIAL: capture_pre_removal_deck()
			entrance_left = entrance_duration
			checkpoint_play_start()
		else:
			deal_next_hand()
		state = "play"
		note_time = 0
		return
	for i in offers.size():
		if offers[i]>=0 and displayed_offer(i).has_point(pos):
			if not can_buy_offer():
				message("剩余时间不足")
				return
			play_cue("click")
			selected = i
			if recorder: recorder.action("offer",[i])
			note_time = 0
			return
	if selected < 0: return
	var owned := owned_card_types()
	var slot := 0
	for k in definitions:
		if k==Card.CURSE: continue
		if not owned.has(k): continue
		var r := replace_rect(slot)
		slot+=1
		if not r.has_point(pos): continue
		for pile in [deck,discard,kept]:
			var index: int = pile.map(deck_id).find(k)
			if index < 0: continue
			play_cue("hold")
			bought_card = offers[selected]
			if recorder:
				var base := card_type(bought_card)
				recorder.picks[base]=int(recorder.picks.get(base,0))+1
			purchase_origin = displayed_offer(selected).get_center()
			exchange_age = 0
			shop_lift[selected] = 0
			shop_purchases.append({"pile":pile,"index":index,"original":pile[index],
				"slot":selected,"offer":bought_card,"cost":price})
			pile[index] = bought_card
			remaining -= price
			show_change(-price)
			offers[selected] = -1
			selected = -1
			price += shop_price_step
			if recorder: recorder.action("replace",[slot-1])
			return

func paint_shop():
	var offset := pow(shop_enter_left/SHOP_ENTER_DURATION,3)
	tile(Rect2(0,0,1120,700),scrim(Color(0.09,0.12,0.11,0.42*(1-offset))))
	draw_set_transform(Vector2(0,24*offset),0,Vector2.ONE)
	tile(SHOP_PANEL,PAPER)
	draw_rect(SHOP_PANEL,INK,false,1)
	var mouse := get_local_mouse_position() if state=="shop" else Vector2.INF
	label(128,104,"换牌商店",32)
	label(130,132,L.t("阶段 %d") % stage + rate_caption(),15,MUTED)
	var cache_text := bank_readout(pending,false) if pending>DISPLAY_LIMIT else L.t("%d 秒") % pending
	var savings_text := bank_readout(balance,false) if balance>DISPLAY_LIMIT else L.t("%d 秒") % balance
	label(548,91,"剩余时间",15,MUTED)
	label(724,91,"存款区",15,MUTED)
	label(899,91,"缓存区",15,MUTED)
	fitted_readout(Vector2(548,126),time_readout(true),158,26,MINT)
	fitted_readout(Vector2(724,126),savings_text,156,26,INK)
	fitted_readout(Vector2(899,126),cache_text,93,26,MUTED)
	draw_line(Vector2(128,143),Vector2(992,143),INK,1)
	label(128,178,"选择新牌",20)
	fitted_readout(Vector2(405,177),L.t("每换一张加价 %d 秒") % shop_price_step,345 if previewing() else 585,16,MUTED)
	if previewing(): paint_preview()
	for i in offers.size():
		var r := displayed_offer(i)
		var p := r.position
		var k: int = offers[i]
		if k<0:
			var empty := offer_rect(i)
			tile(empty,PANEL)
			draw_string(font,empty.position+Vector2(0,77),L.t("已换取"),HORIZONTAL_ALIGNMENT_CENTER,empty.size.x,17,MUTED)
			continue
		var definition: Dictionary = definitions[k]
		if shop_lift[i]>0.1:
			tile(Rect2(offer_rect(i).position+Vector2(1,2),r.size),Color(INK,0.12))
		tile(r,definition.color)
		draw_card_print(self,r,k,shop_lift[i]>0.1,true)
		Face.draw_corner_mark(self,r.end-Vector2(11,9),card_type(k),definition,selected==i or r.has_point(mouse))
		var text_ink := INK if can_buy_offer() else Color(INK,0.46)
		if selected==i or (can_buy_offer() and r.has_point(mouse)):
			draw_rect(r,MINT if selected==i else INK,false,2)
		var body_top := 67.0 if previewing() else 76.0
		var cost_text := L.t("免费") if price==0 else L.t("%d 秒") % price
		var compact_selected := selected==i and previewing()
		var row_end := r.end.x-(34 if compact_selected else 76 if selected==i else 12)
		var multiplier := L.t("秒数 ×%d") % seconds_factor(k)
		var cost_width := row_end-p.x-16
		if seconds_factor(k)>1:
			var multiplier_width := font.get_string_size(multiplier,HORIZONTAL_ALIGNMENT_LEFT,-1,13).x
			cost_width -= multiplier_width+8
			label(row_end-multiplier_width,p.y+24,multiplier,13,Color(INSCRIPTION_INK,text_ink.a))
		fitted_readout(p+Vector2(16,25),cost_text,cost_width,17,text_ink)
		if compact_selected:
			draw_polyline(PackedVector2Array([r.position+Vector2(r.size.x-25,20),r.position+Vector2(r.size.x-21,24),r.position+Vector2(r.size.x-14,16)]),MINT,2,true)
		elif selected==i: label(r.end.x-69,p.y+25,"已选中",16,text_ink)
		fitted_readout(p+Vector2(14,body_top-9),L.t(definition.title),r.size.x-28,30,Color(INSCRIPTION_INK,text_ink.a) if is_enhanced(k) else text_ink)
		shop_description(card_description(k),r.size.x-32,16,p+Vector2(16,body_top),text_ink,original_description(k))
	label(128,385,L.t("换入「%s」，选择要换出的牌") % L.t(definitions[offers[selected]].title) if selected>=0 else "当前牌组",21)
	var slot := 0
	var owned := owned_card_types()
	var incoming_target := Vector2.ZERO
	for k in definitions:
		if k==Card.CURSE: continue
		var count := owned.count(k)
		if count==0: continue
		var r := replace_rect(slot)
		slot+=1
		var target := selected>=0 and r.has_point(mouse)
		var fill := PANEL
		if k==bought_card:
			incoming_target = r.get_center()
			fill = PANEL.lerp(definitions[k].color,0.8*(1-smoothstep(0.26,0.78,exchange_age)))
		tile(r,fill.lerp(definitions[offers[selected]].color,0.42) if target else fill)
		if target: draw_rect(r,MINT,false,2)
		tile(Rect2(r.position,Vector2(5,r.size.y)),definitions[k].color)
		draw_owned_row(r,k,count)
	if bought_card>=0 and exchange_age<0.32:
		var t := smoothstep(0,0.32,exchange_age)
		var center := purchase_origin.lerp(incoming_target,t)-Vector2(0,18*sin(PI*t))
		var badge := Rect2(center-Vector2(47,15),Vector2(94,30))
		var opacity := 1.0-smoothstep(0.78,1,t)
		tile(badge,Color(INK,opacity))
		draw_string(font,center+Vector2(-47,6),L.t(definitions[bought_card].title),HORIZONTAL_ALIGNMENT_CENTER,94,16,Color(definitions[bought_card].color,opacity))
	draw_line(Vector2(128,542),Vector2(992,542),INK,1)
	label(128,596,L.t("下回合时长    %.0f 秒 → %.0f 秒") % [duration_for_round(round_number-1),round_duration],18)
	if note_time>0: label(484 if previewing() else 663,385,note,17,MUTED)
	var undo_enabled := not shop_purchases.is_empty()
	if undo_enabled and UNDO_PURCHASE.has_point(mouse): tile(UNDO_PURCHASE,PANEL)
	var undo_ink := MINT if undo_enabled else Color(MUTED,0.45)
	draw_rect(UNDO_PURCHASE,undo_ink,false,1)
	draw_string(font,UNDO_PURCHASE.position+Vector2(0,33),L.t("撤销购买"),HORIZONTAL_ALIGNMENT_CENTER,UNDO_PURCHASE.size.x,18,undo_ink)
	var imminent := stage_round==boss_start and previewing()
	var button_color := CORAL if imminent else MINT
	tile(EXIT_SHOP,button_color.lightened(0.12) if EXIT_SHOP.has_point(mouse) else button_color)
	var action := L.t("跳过选牌，获得 %d 秒时间") % skip_reward if shop_purchases.is_empty() else L.t("进入Boss战" if imminent else "离开并发牌")
	var action_size := mini(19,floori(19*217.0/maxf(1,font.get_string_size(action,HORIZONTAL_ALIGNMENT_LEFT,-1,19).x)))
	label(732,598,action,action_size,PAPER)
	draw_line(Vector2(958,591),Vector2(975,591),PAPER,1.5,true)
	draw_polyline(PackedVector2Array([Vector2(969,585),Vector2(975,591),Vector2(969,597)]),PAPER,1.5,true)
	draw_set_transform(Vector2.ZERO,0,Vector2.ONE)

func update_encounter_hover(delta: float):
	var anchor := Vector2.INF
	var surface: Node2D = self
	if state=="play" and boss>=0 and entrance_left<=0:
		anchor = VISITOR_SEAT
	elif state=="shop" and previewing():
		anchor = PREVIEW_CARD
	elif state=="over" and not won and death_age>=DEATH_REVEAL and is_instance_valid(death_panel):
		anchor = RESULT_CARD
		surface = death_panel
	if anchor!=hover_location:
		encounter_hover = 0
		hover_location = anchor
	if anchor==Vector2.INF: return
	var area := Rect2(anchor,KEEP_SLOT.size).expand(anchor+Vector2.UP*6*encounter_hover)
	var target := 1.0 if area.has_point(surface.get_local_mouse_position()) else 0.0
	encounter_hover = lerpf(encounter_hover,target,1-exp(-20*delta))

func encounter_card_rect(pos: Vector2,hover_amount: float,surface: Node2D) -> Rect2:
	if hover_amount>0.01:
		surface.draw_rect(Rect2(pos+Vector2(2,3),KEEP_SLOT.size),Color(INK,0.13*hover_amount))
	return Rect2(pos+Vector2.UP*6*hover_amount,KEEP_SLOT.size)

func event_face(pos: Vector2,kind: int,title: String,body: String,tag: String,footer := "",surface: Node2D=self,hover_amount := 0.0):
	var r := encounter_card_rect(pos,hover_amount,surface)
	pos = r.position
	var accent: Color = Color("#ccc8cf") if kind==Guest.DEATH else INKS[kind if kind>=0 else Guest.CLOCK].lerp(PAPER,0.62)
	var center := Face.frame(surface,font,r,accent,tag,INK,INK.lerp(accent.darkened(0.45),hover_amount),1+roundi(2*hover_amount),false,entrance_left>0)
	if kind>=0 and kind!=Guest.DEATH:
		surface.draw_texture_rect(VISITOR_ICONS[kind],Rect2(center-Vector2(15,15),Vector2(30,30)),false,accent)
	else:
		surface.draw_polyline(PackedVector2Array([center+Vector2(-13,-15),center+Vector2(13,-15),center+Vector2(-13,15),center+Vector2(13,15),center+Vector2(-13,-15)]),accent,2,true)
	fitted_readout(pos+Vector2(9,144),L.t(title),r.size.x-18,27,INK,HORIZONTAL_ALIGNMENT_LEFT,surface)
	var paragraph := shop_description(body,r.size.x-18,16,Vector2.INF,INK,"",44 if not footer.is_empty() else 73) if L.english else offer_description(body,r.size.x-18)
	paragraph.draw(surface.get_canvas_item(),pos+Vector2(9,152),INK)
	if not footer.is_empty():
		surface.draw_line(pos+Vector2(9,198),pos+Vector2(r.size.x-9,198),accent,2)
		label(pos.x+9,pos.y+219,footer,12,MUTED,surface)

func paint_preview():
	var first := first_stage_round+boss_start-1
	var imminent := stage_round==boss_start
	var header := Rect2(805,156,168,33)
	if imminent:
		tile(header,CORAL)
	fitted_readout(Vector2(811,180),L.t("你不可避免的结局") if visitor==Guest.DEATH else L.t("第%d回合的访客：") % first,header.size.x-12,19 if imminent else 17,PAPER if imminent else MUTED)
	event_face(PREVIEW_CARD,visitor,visitor_name(visitor),visitor_rule(visitor),"","",self,encounter_hover)

func paint_entrance():
	var t := 1.0-entrance_left/ENTRANCE_SECONDS
	var flight := smoothstep(0.46,0.98,t)
	var reveal := smoothstep(0,0.2,t)
	var veil := reveal*(1.0-flight)
	tile(Rect2(0,0,1120,700),scrim(Color(INK,0.31*veil)))
	var center := Vector2(560,331).lerp(VISITOR_SEAT+KEEP_SLOT.size/2,flight)
	center.y += (1.0-reveal)*24.0-sin(PI*flight)*39.0
	var size_factor := lerpf(1.13,1.0,flight)
	var angle := deg_to_rad(-4.0*(1.0-reveal)+3.0*sin(PI*flight))
	EncounterArt.flight_trail(self,Vector2(560,331),VISITOR_SEAT+KEEP_SLOT.size/2,39,flight,INKS[boss])
	EncounterArt.insignia(self,VISITOR_IDS[boss],center,smoothstep(0,0.46,t),veil*0.94,INKS[boss])
	var reveal_scale := Vector2(lerpf(0.06,1.0,reveal),lerpf(0.92,1.0,reveal))
	draw_set_transform(center,angle,reveal_scale*size_factor)
	var corner := -KEEP_SLOT.size/2
	var ink: Color = INKS[boss]
	for axis in [Vector2(-1,-1),Vector2(1,-1),Vector2(-1,1),Vector2(1,1)]:
		var pin: Vector2 = axis*(KEEP_SLOT.size/2+Vector2.ONE*(6.0+8.0*(1.0-reveal)))
		draw_line(pin,pin-Vector2(axis.x*13,0),Color(PAPER,veil),2,true)
		draw_line(pin,pin-Vector2(0,axis.y*13),Color(ink,veil),2,true)
	event_face(corner,boss,visitor_name(boss),visitor_rule(boss),"访客   1 / 3")
	draw_set_transform(Vector2.ZERO,0,Vector2.ONE)

func paint_visitor_effect(savings_x: float, savings_width: float):
	var ink: Color = INKS[boss]
	match boss:
		Guest.CLOCK:
			fitted_readout(Vector2(235,145 if reserve_bar_seconds()<remaining else 122),L.t("消耗 ×%s") % CLOCK_DRAIN_MULTIPLIER,138,17,ink,HORIZONTAL_ALIGNMENT_RIGHT)
			for i in 8:
				var intensity := pow(1.0-fposmod(elapsed*2.0-float(i)/8,1.0),3)
				tile(Rect2(72+9*i,224,6,3),Color(ink,0.18+0.72*intensity))
		Guest.SCALES:
			label(267,145 if reserve_bar_seconds()<remaining else 122,L.t("出牌 −%.0f 秒") % scales_cost,16,ink)
			if effect_left>0:
				var t := 1.0-effect_left/0.75
				var line_y := 151 if reserve_bar_seconds()<remaining else 131
				draw_line(Vector2(264,line_y),Vector2(357,line_y),Color(ink,1.0-t),1,true)
				label(315,216-16*t,"−%.0f" % scales_cost,20,Color(ink,1.0-t))
		Guest.JUDGE:
			fitted_readout(Vector2(savings_x,166),L.t("回合初 ½"),savings_width,15,ink,HORIZONTAL_ALIGNMENT_RIGHT)
			if effect_left>0:
				var t := 1.0-effect_left/1.45
				var alpha := 1.0-smoothstep(0.7,1,t)
				var origin := Vector2(savings_x,287)
				var width := minf(150,savings_width)
				var cut := width*smoothstep(0.03,0.42,t)
				tile(Rect2(origin,Vector2(width,3)),Color(ink,alpha*0.18))
				tile(Rect2(origin,Vector2(width-cut*0.5,3)),Color(ink,alpha*0.75))
				var fall := smoothstep(0.18,0.58,t)
				if fall>0 and fall<1:
					tile(Rect2(origin+Vector2(width/2,8*fall),Vector2(width/2,2)),Color(ink,alpha*(1.0-fall)*0.52))
				draw_line(origin+Vector2(width/2,-3),origin+Vector2(width/2,6),Color(ink,alpha),1)
				if judged_balance>0: fitted_readout(Vector2(savings_x,308-5*t),"−%d" % ceili(judged_balance*0.5),savings_width,19,Color(ink,alpha),HORIZONTAL_ALIGNMENT_RIGHT)
		Guest.WATCH:
			var pile := Vector2(557,341)
			draw_rect(Rect2(pile-Vector2(3,3),Vector2(13,18)),Color(ink,0.52),false,1)
			draw_rect(Rect2(pile,Vector2(13,18)),ink)
			label(pile.x+2,pile.y+13,"×",13,PAPER)
			if effect_left>0:
				label(493,356,L.t("诅咒 +%d") % curse_count,15,Color(ink,smoothstep(0,0.35,effect_left)))
				for i in mini(curse_count,4):
					var t := clampf((1.2-effect_left-i*0.1)/0.85,0,1)
					var end := pile+Vector2(6,9)
					var pos := end+Vector2(26,-43)*(1.0-smoothstep(0,1,t))
					var alpha := sin(PI*t)
					tile(Rect2(pos-Vector2(7,10),Vector2(14,19)),Color(ink,alpha))
					label(pos.x-5,pos.y+4,"×",13,Color(PAPER,alpha))

func paint_result():
	if won:
		tile(Rect2(-40,-30,1200,760),PAPER)
		return
	tile(Rect2(-48,-32,1216,764),scrim(Color(INK,0.74*smoothstep(0,0.23,death_age))))

func draw_death_panel():
	death_panel.draw_rect(Rect2(213,148,694,393),PAPER)
	var accent := Color("#945949")
	death_panel.draw_rect(Rect2(213,148,694,4),accent)
	death_panel.draw_rect(Rect2(238,174,197,257),Color("#e6e5d9"))
	event_face(RESULT_CARD,boss,VISITOR_COPY.data.death.title,death_line,visitor_name(boss) if boss>=0 else "结算","",death_panel,encounter_hover)
	label(471,242,"本局已坚持",20,MUTED,death_panel)
	label(467,314,L.t("%.1f 秒") % elapsed,55,INK,death_panel)
	death_panel.draw_line(Vector2(471,340),Vector2(868,340),Color("#bbc0b5"))
	label(471,379,L.t("阶段 %02d   /   第 %d 回合") % [stage,round_number],20,INK,death_panel)

	death_panel.draw_line(Vector2(251,445),Vector2(868,445),Color("#bbc0b5"))
	draw_modal_actions("重开",death_panel)

func advance_reward() -> int:
	var total := 0
	for offset in range(1,5): total += int(duration_for_round(first_stage_round+stage_length-1+offset))
	return total

func relic_card_rect(index: int) -> Rect2:
	return Rect2(128+index*293,282,278,185)

func draw_owned_row(r: Rect2,id: int,count: int):
	var extra := inscription_label(id)
	var title := L.t(definitions[id].title)
	if seconds_factor(id)>1:
		var multiplier := L.t("秒数 ×%d") % seconds_factor(id)
		extra = multiplier if extra.is_empty() else multiplier+" · "+extra
	var name_line := "%s  ×%d" % [title,count]
	if card_type(id)==Card.ENTHRALLED and enthralled_plays(id)>0:
		var uses_left := L.t("剩 %d 次") % (3-enthralled_plays(id))
		extra = uses_left if extra.is_empty() else uses_left+" · "+extra
	var title_ink := INSCRIPTION_INK if is_enhanced(id) else INK
	if extra.is_empty():
		fitted_readout(Vector2(r.position.x+12,r.get_center().y+7),name_line,r.size.x-17,17,title_ink)
	else:
		fitted_readout(Vector2(r.position.x+12,r.get_center().y),name_line,r.size.x-17,15,title_ink)
		var detail_size := 12
		while detail_size>6 and font.get_string_size(extra,HORIZONTAL_ALIGNMENT_LEFT,-1,detail_size).x>r.size.x-15:
			detail_size -= 1
		label(r.position.x+12,r.get_center().y+13,extra,detail_size,INSCRIPTION_INK)

func owned_card_types() -> Array:
	var cards := (deck+discard+kept).map(deck_id)
	cards = cards.filter(func(id): return not temporary_curse(id))
	return cards

func relic_deck() -> Array:
	var cards := owned_card_types()
	for id in relic_targets: cards.erase(id)
	cards.sort()
	return cards

func relic_target_types() -> Array:
	var types: Array = []
	for id in relic_deck():
		if not types.has(id): types.append(id)
	return types

func relic_item_rect(index: int) -> Rect2:
	return Rect2(128+(index%5)*175,244+floori(index/5.0)*48,165,40)

func relic_click(pos: Vector2):
	if is_instance_valid(screen_transition): return
	if chosen_relic<0:
		for i in relic_offers.size():
			if relic_card_rect(i).has_point(pos):
				begin_screen_transition()
				chosen_relic = relic_offers[i]
				if recorder: recorder.action("relic",[i])
				if Relics.targets(chosen_relic)==0: claim_relic()
				return
		return
	if Rect2(128,545,180,48).has_point(pos):
		begin_screen_transition()
		if recorder: recorder.action("relic_back")
		relic_targets.clear()
		chosen_relic = -1
		return
	var types := relic_target_types()
	var required := Relics.targets(chosen_relic)
	if relic_targets.size()==required:
		if Rect2(732,545,248,48).has_point(pos):
			if recorder: recorder.action("claim")
			claim_relic()
		return
	for i in types.size():
		if relic_item_rect(i).has_point(pos):
			relic_targets.append(types[i])
			if recorder: recorder.action("target",[i])
			return

func claim_relic():
	var id := chosen_relic
	if state!="relic" or not relic_offers.has(id) or owned_relics.has(id): return
	if Relics.targets(id)!=relic_targets.size(): return
	match id:
		Relic.LIFE:
			for pile in [deck,discard,hand,kept]:
				for i in pile.size():
					var base := card_type(pile[i])
					if base not in [Card.DEPOSIT,Card.WITHDRAW]: continue
					var upgraded := Card.ADV_DEPOSIT if base==Card.DEPOSIT else Card.ADV_WITHDRAW
					pile[i] = (pile[i] & ~CARD_TYPE_MASK) | upgraded
					definitions[deck_id(pile[i])] = definitions[upgraded]
		Relic.LOVE_LETTER:
			deck.append(Card.LOVE)
		Relic.ADVANCE:
			var bonus := advance_reward()
			claimed_advance = bonus
			show_change(gain_time(bonus))
		Relic.EXTRA_PAGES, Relic.DEPOSIT_STAMP:
			var target: int = relic_targets[0]
			if inscription_relic>=0 or not owned_card_types().has(target): return
			for pile in [deck,discard,kept]:
				var index: int = pile.map(deck_id).find(target)
				if index>=0:
					pile[index] |= INSCRIBED
					definitions[target | INSCRIBED] = definitions[target]
					inscription_relic = id
					break
		Relic.MULTIPLY:
			for i in 3: deck.append(relic_targets[0])
		Relic.DESTROY, Relic.FUSE:
			for target in relic_targets:
				for pile in [deck,discard,kept]:
					var index: int = pile.map(deck_id).find(target)
					if index>=0:
						if is_same(pile,kept): remove_kept(index)
						else: pile.remove_at(index)
						break
			if id==Relic.FUSE:
				var inherited := inscription_count(relic_targets[0])+inscription_count(relic_targets[1])
				components = relic_targets.map(func(target): return deck_id(target) & ~INSCRIBED)
				var a: Dictionary = definitions[card_type(components[0])]
				var b: Dictionary = definitions[card_type(components[1])]
				var stamp_units := deposit_stamp_units(relic_targets[0])+deposit_stamp_units(relic_targets[1])
				definitions[FUSED] = {"inscriptions":inherited,"stamp_units":stamp_units,"title":"融合","color":a.color.lerp(b.color,0.5),"icon":32}
				deck.append(FUSED)
	owned_relics.append(id)
	relic_targets.clear()
	chosen_relic = -1
	visitor = -1
	if won: finish_game()
	else: advance_round()

func paint_relics():
	tile(Rect2(0,0,1120,700),scrim(Color(INK,0.45)))
	var panel := Rect2(92,176,936,334) if chosen_relic<0 else SHOP_PANEL
	tile(panel,PAPER)
	draw_rect(panel,INK,false,1)
	var mouse := get_local_mouse_position()
	label(128,panel.position.y+60,"选择遗物" if chosen_relic<0 else Relics.display_name(chosen_relic),34)
	draw_line(Vector2(128,panel.position.y+83),Vector2(992,panel.position.y+83),INK,1)
	if chosen_relic<0:
		for i in relic_offers.size():
			var id: int = relic_offers[i]
			var item: Array = Relics.DATA[id]
			var r := relic_card_rect(i)
			var active := r.has_point(mouse)
			tile(r,Color("#e3ebdc") if active else PANEL)
			draw_rect(r,MINT if active else MUTED,false,2 if active else 1)
			var p := r.position
			draw_circle(p+Vector2(39,44),21,INK,true,-1,true)
			Relics.draw_icon(self,id,p+Vector2(39,44),PAPER)
			var title := Relics.display_name(id)
			var title_size := 28
			while font.get_string_size(title,HORIZONTAL_ALIGNMENT_LEFT,-1,title_size).x > r.size.x-36:
				title_size -= 1
			label(p.x+18,p.y+110,title,title_size)
			caption(p+Vector2(18,145),L.t(item[1]) % advance_reward() if id==Relic.ADVANCE else item[1],16,MUTED,r.size.x-36)
		return
	var required := Relics.targets(chosen_relic)
	var picked := PackedStringArray()
	for id in relic_targets: picked.append(L.t(definitions[id].title))
	var prompt := L.t("选择 %d 张牌") % required
	if chosen_relic==Relic.FUSE: prompt = "依次选择两张牌，融合后按此顺序结算可用效果"
	label(128,201,prompt,21)
	var cards := relic_deck()
	var types := relic_target_types()
	for i in types.size():
		var id: int = types[i]
		var r := relic_item_rect(i)
		tile(r,definitions[id].color if r.has_point(mouse) and picked.size()<required else PANEL)
		tile(Rect2(r.position,Vector2(4,r.size.y)),definitions[id].color)
		draw_owned_row(r,id,cards.count(id))
	label(128,516," → ".join(picked),20,MINT)
	tile(Rect2(128,545,180,48),PANEL)
	label(149,577,"重新选择",18)
	tile(Rect2(732,545,248,48),MINT if picked.size()==required else PANEL)
	label(799,577,"确认领取",18,PAPER if picked.size()==required else MUTED)

func phase_face(pos: Vector2, phase: int, footer: String,hover_amount := 0.0):
	var r := encounter_card_rect(pos,hover_amount,self)
	pos = r.position
	var accent: Color = Death.COLORS[phase].lerp(PAPER,0.58)
	var c := Face.frame(self,font,r,accent,"死亡",INK,INK.lerp(accent.darkened(0.45),hover_amount),1+roundi(2*hover_amount),false,entrance_left>0)
	Death.glyph(self,c,phase,accent)
	fitted_readout(pos+Vector2(9,144),L.t(Death.NAMES[phase]),r.size.x-18,28)
	var paragraph := shop_description(Death.RULES[phase],r.size.x-18,16,Vector2.INF,INK,"",48) if L.english else offer_description(Death.RULES[phase],r.size.x-18)
	paragraph.draw(get_canvas_item(),pos+Vector2(9,151),INK)
	draw_line(pos+Vector2(10,201),pos+Vector2(158,201),accent,1)
	label(pos.x+10,pos.y+221,footer,14,MUTED)

func paint_death_entrance():
	var t := 1.0-entrance_left/entrance_duration
	var opening := death_phase==Death.DENIAL
	var delay := 0.22 if opening else 0.0
	var reveal := smoothstep(delay,delay+0.22,t)
	var fly := smoothstep(0.72,1.0,t)
	var veil := smoothstep(0,0.10,t)*(1.0-fly)
	var ink: Color = Death.COLORS[death_phase]
	tile(Rect2(-40,-28,1200,756),Color(PAPER,veil))
	if opening and t<delay:
		var open := smoothstep(0,0.10,t)*(1.0-smoothstep(0.16,delay,t))
		draw_set_transform(Vector2(560,349),0,Vector2(maxf(open,0.001),1))
		event_face(-KEEP_SLOT.size/2,Guest.DEATH,"死亡",Death.EPITAPH,"")
		draw_set_transform(Vector2.ZERO,0,Vector2.ONE)
	draw_line(Vector2(80,184),Vector2(80+960*reveal,184),Color(ink,0.55*veil),1,true)
	label(80,165,"死亡",34,Color(INK,reveal*veil))
	fitted_readout(Vector2(580,164),L.t(Death.EPITAPH),460,17,Color(ink,reveal*veil),HORIZONTAL_ALIGNMENT_RIGHT)
	EncounterArt.flight_trail(self,Vector2(186+death_phase*187,353),VISITOR_SEAT+KEEP_SLOT.size/2,32,fly,ink)
	# Set the travelling card above its neighbours as it leaves the row.
	var order := [0,1,2,3,4]
	order.erase(death_phase)
	order.append(death_phase)
	for i: int in order:
		var appear := smoothstep(delay+0.023*i,delay+0.18+0.023*i,t)
		if appear<=0: continue
		var active := i==death_phase
		var center := Vector2(186+i*187,353 if active else 364)
		center.y += (1.0-appear)*36
		var zoom := 1.0 if active else 0.91
		var angle := 0.0
		if active:
			center = center.lerp(VISITOR_SEAT+KEEP_SLOT.size/2,fly)
			center.y -= 32.0*sin(PI*fly)
			angle = -0.065*sin(PI*fly)
		else:
			zoom *= 1.0-smoothstep(0.70,0.85,t)
		if zoom<0.01: continue
		draw_set_transform(center,angle,Vector2(maxf(appear,0.01)*zoom,zoom))
		phase_face(-KEEP_SLOT.size/2,i,"2 回合")
		if i<death_phase:
			var fade := smoothstep(0.08,0.34,t) if i==death_phase-1 else 1.0
			draw_rect(Rect2(-KEEP_SLOT.size/2-Vector2.ONE,KEEP_SLOT.size+Vector2(4,5)),Color(PAPER,0.32*fade))
		draw_set_transform(Vector2.ZERO,0,Vector2.ONE)
		if active and fly<=0.001:
			draw_line(center+Vector2(-23,135),center+Vector2(23,135),Color(ink,appear),3,true)

func paint_defeat():
	var t := 1.0-defeat_left/defeat_duration
	var final := boss==Guest.DEATH
	var ink: Color = Death.COLORS[Death.ACCEPT] if final else INKS[boss]
	var lift_up := smoothstep(0,0.38,t)
	var close := smoothstep(0.44,0.78,t)
	var center := VISITOR_SEAT+KEEP_SLOT.size/2
	center = center.lerp(Vector2(560,350) if final else center+Vector2(-116,12),lift_up)
	tile(Rect2(-40,-30,1200,760),Color(PAPER,smoothstep(0,0.42,t)*0.98 if final else sin(PI*t)*0.30))
	if not final:
		var imprint := smoothstep(0,0.24,t)*(1.0-smoothstep(0.62,0.97,t))
		EncounterArt.insignia(self,VISITOR_IDS[boss],center,0.25+smoothstep(0.38,0.94,t),imprint,ink)
	if close<0.999:
		draw_set_transform(center,-0.04*sin(PI*lift_up),Vector2(1.0-close,1.0+0.06*lift_up))
		if close>0.15:
			var back := Rect2(-KEEP_SLOT.size/2,KEEP_SLOT.size)
			tile(back,ink.lerp(PAPER,0.35))
			draw_rect(back.grow(-7),PAPER,false,1,true)
			draw_arc(Vector2.ZERO,21,0,TAU,48,PAPER,2,true)
			draw_line(Vector2(-15,0),Vector2(15,0),PAPER,1,true)
		elif final: phase_face(-KEEP_SLOT.size/2,Death.ACCEPT,"2 / 2 回合")
		else: event_face(-KEEP_SLOT.size/2,boss,visitor_name(boss),visitor_rule(boss),"")
		draw_set_transform(Vector2.ZERO,0,Vector2.ONE)
	var release := smoothstep(0.44,1,t)
	if release<=0: return
	if final:
		center = center.lerp(Vector2(560,273),release)
		EncounterArt.final_horizon(self,center,release,Death.COLORS)
		var spread := 480.0*release
		draw_line(center-Vector2(spread,0),center+Vector2(spread,0),ink,2,true)
		draw_arc(center,20+59*release,PI,TAU,80,Color(ink,release),2,true)
	else:
		for i in 12:
			var dir := Vector2.from_angle(i*TAU/12)
			var p := center+dir*(20+78*release)
			draw_line(p,p+dir*(4+13*(1-release)),Color(ink,1.0-smoothstep(0.64,1,release)),2.5,true)
