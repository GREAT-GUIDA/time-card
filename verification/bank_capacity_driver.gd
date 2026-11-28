extends "res://verification/stage_two_policy.gd"

const Tape = preload("res://run_record.gd")
var variant := 0
var branch := 0
var pivot := 22
var policy_rng := RandomNumberGenerator.new()
var draft_bias := {}
var play_bias := {}
var preserve := 0.0
var final_exchange := -1
var tail := false
var tail_style := 0
var history := []

func branching()->bool:
	return branch>0 and t.round_number>=pivot
var actions_round := 0
var last_round := 0

func draft(id:int)->float:
	var factor=t.seconds_factor(id)
	var k=t.card_type(id)
	var v=0.0
	match k:
		C.EQUILIBRIUM: v=180
		C.SEVERITY: v=126
		C.DEVIL: v=116
		C.LOAN: v=116
		C.REDRAW: v=77
		C.INGENUITY: v=85
		C.EXTRA_TIME: v=94
		C.BULLET_TIME: v=107
		C.COPY: v=83
		C.MERCY: v=73
		C.JUMP: v=111
		C.UNSUBSCRIBE: v=113
		C.SEARCH: v=84
		C.MADNESS: v=67
		C.ADJOURN: v=104
		C.FINANCING: v=110
		C.SPLIT_WITHDRAW: v=122
		C.FLEX_WITHDRAW: v=88
		C.LIGHTSPEED: v=99
		C.CHECKOUT: v=88
		C.INSTALLMENT: v=96
		C.ENTHRALLED: v=83
		C.POCKET_WATCH: v=83
		C.FRUIT: v=86
		C.TONY: v=79
		C.PLANNING: v=68
		C.CAPITAL: v=68
		C.INSURANCE: v=70
		C.UNEASE: v=76
		C.REBATE: v=70
		C.LEAP: v=75
		C.SALARY: v=60
		C.HANDOFF: v=55
		C.WITHDRAW: v=40
		C.DEPOSIT: v=35
		C.CURSE: v=-20
	var ids=t.current_deck_counts().keys().map(t.card_type)
	if k==C.SEVERITY:
		if C.EXTRA_TIME in ids or C.LOAN in ids or C.DEVIL in ids or C.UNSUBSCRIBE in ids: v+=45
	if k==C.REDRAW and (C.INGENUITY in ids or R.ON_PLAY in t.owned_relics):v+=45
	if k==C.INGENUITY and (C.DEVIL in ids or C.REDRAW in ids):v+=38
	if k==C.FRUIT and C.FRUIT in ids:v-=48
	if k==C.BULLET_TIME and C.EQUILIBRIUM in ids:v+=26
	if variant==1 and k in [C.SEARCH,C.DEVIL,C.INGENUITY,C.REDRAW,C.UNSUBSCRIBE]:v+=16
	if variant==2 and k in [C.SEVERITY,C.EXTRA_TIME,C.LOAN,C.MADNESS,C.JUMP]:v+=16
	if branching():
		v+=draft_bias.get(k,0.0)
		if k in [C.EQUILIBRIUM,C.BULLET_TIME]:v+=30
		if k==C.FRUIT and t.stage>=3:v-=45
	return v+26*log(float(factor))/log(2.0)

func buy():
	var best=-1
	var weight=-INF
	for i in t.offers.size():
		var id=t.offers[i]
		if id<0:continue
		var w=draft(id)
		if w>weight:
			weight=w
			best=i
	var owned=t.owned_card_types()
	var candidates=[]
	var worst=INF
	var target=-1
	var slot=0
	for id in t.definitions:
		if id==C.CURSE or id not in owned:continue
		var w=draft(id)
		if t.card_type(id)==C.WITHDRAW and t.balance>=15:w+=12
		candidates.append([w,slot])
		if w<worst:
			worst=w
			target=slot
		slot+=1
	if final_exchange>=0 and t.round_number==37:
		candidates.sort_custom(func(a,b):return a[0]<b[0])
		var rolls=final_exchange if t.price==0 else int(final_exchange/8)
		target=candidates[(rolls%8)%candidates.size()][1]
		if t.price>0 and int(final_exchange/64)%2==1:
			t.shop_click(t.EXIT_SHOP.get_center())
			return
	var need=72.0+minf(28,t.skip_reward*0.4)
	if t.remaining<12 or t.boss>=0 and t.remaining<t.round_duration*t.drain:need+=15
	if t.price>0:need+=maxf(5,t.price*0.4)
	if best<0 or weight<need or weight<=worst+5 or t.remaining<t.price+(0 if t.price==0 else minf(50,8+t.round_duration*t.drain*0.4)):
		t.shop_click(t.EXIT_SHOP.get_center())
		return
	var picked=t.offers[best]
	t.shop_click(t.displayed_offer(best).get_center())
	t.shop_click(t.replace_rect(target).get_center())
	if t.selected>=0:t.shop_click(t.EXIT_SHOP.get_center())
	else:history.append([t.round_number,t.definitions[picked].title,t.seconds_factor(picked)])

func prize():
	var ids=t.owned_card_types().map(t.card_type)
	var order=[R.ADVANCE,R.EXTRA_PAGES,R.MULTIPLY,R.EXTRA_DRAW,R.CARD_GAIN,R.ON_PLAY,R.SLOW_DRAIN,R.BANK,R.DESTROY,R.RESERVE,R.FUSE]
	if branching() and C.BULLET_TIME in ids:order.push_front(R.MULTIPLY)
	if C.EQUILIBRIUM in ids or C.SEVERITY in ids and C.LOAN in ids:order.push_front(R.MULTIPLY)
	if C.REDRAW in ids or (C.EXTRA_TIME in ids and t.stage>=2):order.push_front(R.EXTRA_PAGES)
	for r in order:
		if r not in t.relic_offers:continue
		t.relic_click(t.relic_card_rect(t.relic_offers.find(r)).get_center())
		for j in t.Relics.targets(r):
			var types=t.relic_target_types()
			var best=-1
			var rank=-INF
			for i in types.size():
				var k=t.card_type(types[i])
				var w=draft(types[i])
				if r==R.DESTROY:w=-w
				if r==R.EXTRA_PAGES and k in [C.REDRAW,C.SPLIT_WITHDRAW,C.SEARCH]:w+=85
				if r==R.MULTIPLY and k==C.EQUILIBRIUM:w+=100
				if w>rank:
					best=i
					rank=w
			t.relic_click(t.relic_item_rect(best).get_center())
		if t.state=="relic":t.relic_click(Vector2(820,569))
		history.append([t.round_number,t.Relics.DATA[r][0]])
		return

func target_power(id:int)->float:
	match t.card_type(id):
		C.DEVIL,C.UNSUBSCRIBE:return 120*t.seconds_factor(id)
		C.LOAN,C.INGENUITY,C.INSURANCE:return 100*t.seconds_factor(id)
		C.EXTRA_TIME,C.ENTHRALLED:return 85*t.seconds_factor(id)
		C.JUMP:return 68*t.seconds_factor(id)
	return 0

func priority(id:int,held:bool)->float:
	var k=t.card_type(id)
	var cash=t.remaining
	var need=t.deal_in*t.drain
	var factor=t.seconds_factor(id)
	var tax=t.scales_cost if t.boss==t.Guest.SCALES else 0
	if tail and t.death_phase>=0:
		if t.death_phase==t.Death.ACCEPT:
			if k in [C.JUMP,C.LEAP,C.ADJOURN]:return 199
			if k==C.FINANCING:return 139
			if k in [C.SEARCH,C.REDRAW,C.UNEASE] and t.hand.size()<9:return 101
		else:
			if k==C.BULLET_TIME:
				var poison=t.hand.any(func(card):return t.card_type(card)==C.EQUILIBRIUM)
				if poison or not t.kept.is_empty() and t.card_type(t.kept[0])==C.EQUILIBRIUM:return 240
				if cash>need+15:return 0
			if k==C.EQUILIBRIUM:
				if t.death_phase==t.Death.DENIAL and cash>need+10:return 0
				if t.bullet_multiplier>=2 or t.stage_round==14:return 190
				if cash>need+3 and held:return 0
			if k in [C.SEARCH,C.FINANCING] and t.bullet_multiplier==1 and t.hand.size()<=7:return 157
			if k==C.CURSE and t.death_phase==t.Death.DENIAL and cash>need+10:return 132
	if branching() and t.death_phase==t.Death.ACCEPT and k in [C.SEARCH,C.REDRAW,C.UNEASE,C.FINANCING] and cash<need*2.7 and t.hand.size()<8:return 82
	if branching() and t.death_phase==t.Death.DENIAL:
		if k==C.EQUILIBRIUM and cash>maxf(5,need+3) and t.hand.count(id)<2:return 0
		if k in [C.DEPOSIT,C.WITHDRAW,C.CURSE] and cash>need+15:return 105
	if branching() and t.death_phase>=0 and t.death_phase<t.Death.ACCEPT:
		if k==C.EQUILIBRIUM and cash>need+3 and t.death_phase in [t.Death.DENIAL,t.Death.ANGER] and held:return 0
		if k==C.UNEASE and t.hand.size()==1:return 157
	if t.death_phase==t.Death.ACCEPT:
		return 150 if k==C.JUMP or k==C.LEAP or k==C.ADJOURN else 0
	if t.death_phase==t.Death.DENIAL:
		if cash>need+15 and k in [C.EQUILIBRIUM,C.SEVERITY,C.BULLET_TIME,C.DEVIL,C.UNSUBSCRIBE,C.REDRAW,C.LOAN] and t.seconds_factor(id)<1024:return 0
		if k in [C.DEPOSIT,C.WITHDRAW,C.CURSE] and cash>need+60:return 62
	if actions_round>800:return 0
	match k:
		C.JUMP:return 42 if t.deal_in>0.6 else 22
		C.EQUILIBRIUM:return 124
		C.UNSUBSCRIBE:return 116 if t.blocked_hand_count()>0 else 0
		C.EXTRA_TIME,C.LOAN,C.ENTHRALLED:return 113
		C.DEVIL:
			if t.hand.size()<2 and cash>need+1:return 0
			return 69 if t.hand.size()>=2 else 0
		C.SEVERITY:return 157 if not t.kept.is_empty() and target_power(t.kept[0])>0 and t.seconds_factor(t.kept[0])<65536 else 0
		C.BULLET_TIME:return 149 if t.hand.any(func(a):return t.card_type(a) in [C.EQUILIBRIUM,C.DEVIL,C.EXTRA_TIME,C.LOAN,C.UNSUBSCRIBE,C.WITHDRAW,C.FINANCING,C.CHECKOUT]) else 29
		C.COPY:return 140 if not held and not t.kept.is_empty() and t.card_type(t.kept[0]) in [C.EQUILIBRIUM,C.DEVIL,C.LOAN,C.EXTRA_TIME,C.JUMP,C.UNSUBSCRIBE,C.BULLET_TIME] else 0
		C.SEARCH:
			if t.bullet_multiplier>1 or t.hand.size()>7 or cash<=t.time_cost(id)+tax+1:return 0
			return 109 if cash>13 or t.balance>=10 else super.score(id)
		C.MADNESS:return 132 if not t.kept.is_empty() and t.time_cost(t.kept[0])>0 else 0
		C.FINANCING,C.SPLIT_WITHDRAW,C.FLEX_WITHDRAW,C.LIGHTSPEED:return 127
		C.ADJOURN:return 35 if t.deal_in>=2 else 0
		C.REDRAW:return 48 if t.hand.size()>=3 and t.bullet_multiplier<=1 else 0
		C.MERCY:return 125
		C.TONY:return 99 if tax<3 else 19
		C.UNEASE:return 119 if t.hand.size()<=1 else 0
		C.INGENUITY:return 0
		C.FRUIT:return 0
		C.DEPOSIT,C.HANDOFF,C.CAPITAL,C.INSTALLMENT:
			if t.death_phase>=t.Death.BARGAIN or t.balance+t.pending*2>100:return 0
		C.PLANNING:return 128 if t.balance+t.pending>2*cash+15 else 0
	if t.round_number>21 and k==C.LEAP:return 31
	return super.score(id)

func move():
	if t.hand_is_settling() or t.entrance_left>0:return
	var high=0.0
	var index=-1
	var reserve=false
	var has_burn=t.hand.any(func(x):return t.card_type(x)==C.SEVERITY)
	if branching() and t.death_phase<0 and t.remaining>minf(t.deal_in*t.drain+10,50) and C.SEVERITY in t.current_deck_counts().keys().map(t.card_type):
		has_burn=true
	if has_burn:
		var strength=target_power(t.kept[0]) if not t.kept.is_empty() else 0
		for i in t.hand.size():
			if target_power(t.hand[i])>strength:
				strength=target_power(t.hand[i])
				index=i
		if index>=0:
			t.keep_card(index,0)
			return
	for i in t.hand.size():
		var s=priority(t.hand[i],false)
		if branching() and s>0:s+=play_bias.get(t.card_type(t.hand[i]),0.0)
		if s>high and t.reason(t.hand[i]).is_empty():
			high=s
			index=i
	if not t.kept.is_empty() and t.hand.size()<10:
		var v=priority(t.kept[0],true)
		if branching() and v>0:
			v+=play_bias.get(t.card_type(t.kept[0]),0.0)
			if has_burn and target_power(t.kept[0])>0 and t.remaining>t.deal_in*t.drain+10:v=0
			if t.card_type(t.kept[0])==C.EQUILIBRIUM and t.remaining>t.deal_in*t.drain+4 and t.stage>=3 and t.death_phase!=t.Death.SORROW and t.death_phase!=t.Death.BARGAIN:v=0
		if v>high and v>0 and t.reason(t.kept[0],true,0).is_empty():
			reserve=true
	if reserve:
		t.retrieve_kept(t.single_slot)
	elif index>=0:
		t.play_card(index,false)
		actions_round+=1
	else:
		var keep=-1
		var rank=keep_value(t.kept[0]) if not t.kept.is_empty() else 0
		for i in t.hand.size():
			var v=keep_value(t.hand[i])
			if tail and t.card_type(t.hand[i])==C.BULLET_TIME:v=180
			if tail and t.card_type(t.hand[i])==C.EQUILIBRIUM:v=185
			if tail and not t.kept.is_empty() and t.card_type(t.kept[0]) in [C.BULLET_TIME,C.EQUILIBRIUM]:rank=maxf(rank,180)
			if v>rank:
				rank=v
				keep=i
		if keep>=0:t.keep_card(keep,0)

func set_style(style:int):
	policy_rng.seed=style
	for k in C.values():
		draft_bias[k]=policy_rng.randf_range(-32,32)
		play_bias[k]=policy_rng.randf_range(-24,24)
	preserve=policy_rng.randf_range(0.5,1.5)

func run():
	var args=OS.get_cmdline_user_args()
	var seeds=args[0].split(",")
	var tag=args[1]
	var export_one=args.size()>3 and args[3]=="install"
	variant=int(args[2])
	mode=4
	approach="bridge"
	experiment="reserve-full"
	var best_round=0
	var best_elapsed=0.0
	for token in seeds:
		var config=token.split(":")
		var key=int(config[0])
		branch=int(config[1]) if config.size()>1 else 0
		pivot=int(config[2]) if config.size()>2 else 22
		set_style(branch)
		final_exchange=int(config[5]) if config.size()>5 else -1
		tail=false
		tail_style=0
		t=load("res://table.tscn").instantiate()
		if args.size()>4 and args[4]=="bulk":t.set_script(load("res://verification/bank_capacity_payout.gd"))
		t.hard_mode=true
		t.replaying=true
		root.add_child(t)
		t.set_process(false)
		t.card_rng.seed=key+45678
		t.recorder=Tape.new()
		t.reset()
		t.resume_game()
		if args.size()>3 and (args[3].begins_with("fixture") or args[3].begins_with("stage")):fixture(args[3])
		history=[]
		last_round=0
		while t.state!="over" and t.recorder.tick<800000:
			if last_round!=t.round_number:
				actions_round=0
				last_round=t.round_number
				if args.size()>3 and args[3]=="trace" and last_round>=37:
					print("OFFERS ",t.offers," DECK ",t.deck," DIS ",t.discard)
					print("ROUND ",last_round," time ",t.remaining," bank ",t.balance," kept ",t.kept," draw ",t.hand)
				if config.size()>4 and last_round==int(config[4]):
					tail_style=int(config[3])
					set_style(tail_style)
					tail=true
			if args.size()>4 and args[4]=="solve" and t.round_number>=(int(args[5]) if args.size()>5 else 37) and t.state=="play":
				await solve_final()
				break
			if t.state=="shop" and t.shop_enter_left<=0:buy()
			elif t.state=="relic":prize()
			elif t.state=="play":move()
			var stride=18 if t.state=="play" and not t.hand.is_empty() else 32
			if branching():stride=maxi(2,roundi(stride*preserve))
			for j in stride:
				if t.state=="over":break
				t.simulation_tick()
			if t.recorder.tick%384<stride:
				t.clear_played_card_animations()
				await process_frame
		if t.state=="over" and (t.round_number>best_round or t.round_number==best_round and t.elapsed>best_elapsed or t.won):
			best_round=t.round_number
			best_elapsed=t.elapsed
			print("BEST ",tag," seed=",token," round=",best_round," won=",t.won," elapsed=",t.elapsed," cards=",history)
		if export_one and t.state=="over":
			t.recorder.finish(t,"victory" if t.won else "death")
			print("INSTALLED ",ProjectSettings.globalize_path(Tape.DIR+t.recorder.id)," actions=",t.recorder.actions.size())
			var player=load("res://record_player.gd").new()
			root.add_child(player)
			var path=Tape.DIR+t.recorder.id
			player.setup(Tape.read(path+".run"),Tape.read(path+".info"),t.font,t.font,false)
			while player.playing:player.advance(0.5)
			for field in preload("res://run_checkpoint.gd").FIELDS+["death_line","state"]:
				if player.board.get(field)!=t.get(field):
					printerr("MISMATCH ",field)
					quit(1)
					return
			print("VERIFIED ",player.board.card_rng.state==t.card_rng.state)
			player.queue_free()
		print("RESULT ",JSON.stringify([key,t.round_number,t.won,t.balance,t.pending,t.deal_in,t.recorder.plays,history]))
		var win=t.won
		t.queue_free()
		await process_frame
		if win and export_one:break
	quit()

func solve_final():
	pass

func fixture(_kind:String):
	pass
