extends "res://verification/hard_two_stages.gd"

var improved := OS.get_cmdline_user_args().has("improved")
var large := OS.get_cmdline_user_args().has("large")

var prune := OS.get_cmdline_user_args().has("prune")
var discard_build := false
var fruit_bank := OS.get_cmdline_user_args().has("fruit-bank")
var fruit_ticks := 0
var light_triggers := 0

func act():
	if fruit_bank and t.death_phase<t.Death.BARGAIN and C.FRUIT in t.hand and C.FRUIT not in t.kept:
		var index=t.hand.find(C.FRUIT)
		var fruit=t.hand.pop_at(index)
		if not t.kept.is_empty():t.hand.append(t.remove_kept(0))
		t.kept.append(fruit)
		return
	super.act()

func score(id:int)->float:
	var k=t.card_type(id)
	if improved:
		var phase=t.death_phase
		if OS.get_cmdline_user_args().has("save-light") and k==C.LIGHTSPEED and phase==t.Death.DENIAL and t.remaining>t.deal_in*t.drain+1:return 0
		if k==C.LIGHTSPEED and phase!=t.Death.ACCEPT:return 175 if t.plays_this_round==0 else 92
		if OS.get_cmdline_user_args().has("bank-cash") and phase==t.Death.DENIAL:
			match k:
				C.EXTRA_TIME,C.WITHDRAW:return 165
				C.CHECKOUT:return 160 if t.current_deck_counts().get(id,0)>1 or t.balance==10*t.seconds_factor(id) else 0
				C.REBATE:return 155 if t.rebate_payout()>0 else 0
				C.JACKPOT:return 120 if t.balance>=40 and t.current_deck_counts().get(id,0)>1 else 0
				C.SEARCH:return 115 if t.hand.size()<6 and t.current_deck_counts().get(id,0)>1 else 0
			if t.remaining>t.deal_in*t.drain+1:return 0
		if OS.get_cmdline_user_args().has("bank-prune") and phase==t.Death.DENIAL:
			# Keep Jump and all withdrawal outlets. Remove slow cache investments before Bargain.
			match k:
				C.CAPITAL,C.INSTALLMENT,C.REBATE,C.EXTRA_TIME:return 165
				C.SEARCH:return 145 if t.hand.size()<7 and t.current_deck_counts().get(id,0)>1 else 0
				C.JACKPOT:return 140 if t.balance>0 and t.current_deck_counts().get(id,0)>1 else 0
			if t.remaining>t.deal_in*t.drain+1:return 0
		if prune and not OS.get_cmdline_user_args().has("cycle-only") and phase==t.Death.DENIAL:
			match k:
				C.CURSE,C.DEPOSIT,C.WITHDRAW,C.EXTRA_TIME:return 170
				C.MORTGAGE,C.TONY:return 155 if discard_build else 0
				C.DEVIL:
					if discard_build and t.current_deck_counts().get(id,0)>1:return 125
				C.SEARCH:
					if t.hand.size()<7 and t.current_deck_counts().get(id,0)>2:return 132
		if prune and not OS.get_cmdline_user_args().has("prune-only") and discard_build and phase in [t.Death.ANGER,t.Death.BARGAIN,t.Death.SORROW]:
			match k:
				C.SEARCH:return 155 if t.hand.size()<=7 else 0
				C.REDRAW:return 148 if t.hand.size()>=3 else 0
				C.DEVIL:return 0 if t.hand.size()<3 or C.REDRAW in t.hand or C.SEARCH in t.hand else 80
				C.INGENUITY:return 0
		if phase==t.Death.ACCEPT:
			match k:
				C.JUMP,C.LEAP:return 150 if t.deal_in>0 else 0
				C.ADJOURN:return 140
				C.SEARCH,C.REDRAW:return 85 if t.deal_in*t.drain>12 else 0
				C.FINANCING,C.FLEX_WITHDRAW,C.SPLIT_WITHDRAW:return 100
				_:return 0
		if phase==t.Death.DENIAL and t.remaining>t.deal_in*t.drain+1:return 0
		match k:
			C.BULLET_TIME:
				for other in t.hand+t.kept:
					if t.card_type(other) in [C.EQUILIBRIUM,C.DEVIL]:return 155
				return 0
			C.EQUILIBRIUM:return 145
			C.INGENUITY:return 0
			C.DEVIL:
				if C.ADJOURN in t.hand and t.deal_in*t.drain>80:return 30
				return 128 if t.hand.size()>=3 else 0
			C.JUMP,C.LEAP:return 135 if t.deal_in>0 else 0
			C.ADJOURN:return 112 if t.deal_in>2 else 0
			C.FINANCING,C.SPLIT_WITHDRAW:return 138
			C.SEARCH:return 120 if t.hand.size()<7 and t.bullet_multiplier==1 and t.remaining>15 else 0
			C.DEPOSIT,C.CAPITAL,C.HANDOFF:return 0 if phase>=t.Death.BARGAIN else super.score(id)
	if k==C.CURSE:return 0
	if t.death_phase==t.Death.DENIAL and t.remaining>t.deal_in*t.drain+1:return 0
	if k==C.ADJOURN:return 110 if t.deal_in>2 else 0
	if k in [C.JUMP,C.LEAP]:return 98 if t.deal_in>1 else 0
	if k==C.LOAN:return 85
	if k==C.EQUILIBRIUM:return 130
	if k==C.DEVIL:return 82 if t.hand.size()>1 else 0
	if k==C.BULLET_TIME:return 118 if t.hand.size()>1 else 0
	return super.score(id)
func keep_value(id:int)->float:
	match t.card_type(id):
		C.ADJOURN:return 140
		C.EQUILIBRIUM:return 130
		C.DEVIL:return 100
	return super.keep_value(id)
func run():
	t=load("res://table.gd").new()
	root.add_child(t)
	t.set_process(false)
	t.hard_mode=true
	mode=4
	var u=t.DOUBLE_SECONDS
	var decks=[
		[C.FINANCING,C.CAPITAL+u,C.SPLIT_WITHDRAW,C.JACKPOT,C.WITHDRAW+u,C.CHECKOUT+u],
		[C.DEVIL+u,C.INGENUITY+u,C.REDRAW,C.DEVIL,C.SEARCH,C.INGENUITY],
		[C.ADJOURN,C.ADJOURN,C.LEAP+u,C.LEAP+u,C.SEARCH,C.REDRAW],
		[C.EQUILIBRIUM,C.EQUILIBRIUM,C.BULLET_TIME,C.LOAN+u,C.EXTRA_TIME+u,C.SEARCH]]
	var extras=[[C.FINANCING,C.QUICK_DEPOSIT,C.FLEX_WITHDRAW+u,C.REBATE,C.INSTALLMENT,C.SEARCH],[C.DEVIL,C.INGENUITY,C.MORTGAGE,C.REDRAW,C.TONY,C.SEARCH],[C.ADJOURN,C.LEAP,C.FLEX_WITHDRAW,C.TONY,C.SEARCH,C.UNEASE],[C.EQUILIBRIUM,C.BULLET_TIME,C.LOAN,C.FINANCING,C.TONY,C.REDRAW]]
	var replacements=[[C.FINANCING,C.JACKPOT,C.CHECKOUT,C.FLEX_WITHDRAW],[C.DEVIL,C.INGENUITY,C.REDRAW,C.SEARCH],[C.LEAP,C.SEARCH,C.REDRAW,C.FLEX_WITHDRAW],[C.SEARCH,C.LOAN,C.EXTRA_TIME,C.FINANCING]]
	for mult in [2,12,40]:
		for group in ([0] if OS.get_cmdline_user_args().has("jump") else range(decks.size())):
			if (OS.get_cmdline_user_args().has("cycle-only") or OS.get_cmdline_user_args().has("prune-only")) and (group!=1 or mult!=2):continue
			if OS.get_cmdline_user_args().has("slow-cycle") and group!=1:continue
			discard_build=group==1
			var longest=0
			fruit_ticks=0
			light_triggers=0
			var outcomes=[0,0,0,0,0,0]
			for n in 32:
				seed(83000+n)
				t.card_rng.seed=83000+n
				t.reset()
				t.round_number=t.FINAL_FIRST+t.DEATH_START-1
				t.survived_visits=3
				t.visitor=t.Guest.DEATH
				t.state="play"
				t.opening_left=0
				t.hand.clear()
				t.kept.clear()
				t.discard.clear()
				t.owned_relics.assign([R.EXTRA_DRAW,R.SLOW_DRAIN,R.CARD_GAIN])
				t.deck.assign([C.DEPOSIT,C.WITHDRAW,C.SEARCH,C.EXTRA_TIME,t.PERMANENT_CURSE,t.PERMANENT_CURSE,t.PERMANENT_CURSE,t.PERMANENT_CURSE])
				if OS.get_cmdline_user_args().has("clean"):
					t.deck.resize(4)
					t.deck.append_array(replacements[group])
				t.deck.append_array(decks[group])
				if large:t.deck.append_array(extras[group])
				if OS.get_cmdline_user_args().has("jump"): t.deck[0]=C.JUMP
				if fruit_bank:
					t.deck[t.deck.find(C.WITHDRAW)]=C.LIGHTSPEED
					t.deck[t.deck.find(C.INSTALLMENT)]=C.FRUIT
				for card in t.deck:t.definitions[card]=t.definitions[t.card_type(card)]
				t.RunRandom.shuffle(t.deck,t.card_rng)
				t.deal_in=t.round_duration
				t.remaining=mult*t.round_duration*t.drain
				t.pending=40
				t.balance=800 if OS.get_cmdline_user_args().has("bank800") else 80
				t.entrance_left=0
				t.deal_next_hand()
				for tick in 8000:
					if t.state=="over" or t.state=="defeat":break
					if t.entrance_left>0:
						t.entrance_left=0
						t.deal_next_hand()
					var was_first=t.plays_this_round==0
					var had_light=C.LIGHTSPEED in t.hand+t.kept
					var old_round=t.round_number
					var held_fruit=C.FRUIT in t.kept
					act()
					if was_first and had_light and C.LIGHTSPEED not in t.hand+t.kept and t.plays_this_round==1:light_triggers+=1
					longest=maxi(longest,t.plays_this_round)
					if t.state=="play":
						t.settle_left=0
						if OS.get_cmdline_user_args().has("slow-cycle"):
							t.manual_speed=0.2 if t.death_phase in [t.Death.ANGER,t.Death.BARGAIN,t.Death.SORROW] and t.remaining<2500 and not t.hand.is_empty() else 1.0
						t._process(0.25)
					if held_fruit and old_round!=t.round_number:fruit_ticks+=1
				if t.state not in ["defeat","over"]:
					push_error("timeout")
					quit(1)
					return
				outcomes[5 if t.state=="defeat" else t.death_phase]+=1
			print("RESULT ",mult," ",group," ",outcomes," longest ",longest," fruit ",fruit_ticks," light ",light_triggers)
	quit()



