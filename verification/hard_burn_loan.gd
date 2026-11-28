extends "res://verification/hard_two_stages.gd"

func act():
	# Keep Loan for Burn. Cash it out when liquidity falls below the cost of the current round.
	var loan=-1
	var kept_loan=not t.kept.is_empty() and t.card_type(t.kept[0])==C.LOAN
	for i in t.hand.size():
		if t.card_type(t.hand[i])==C.LOAN:loan=i
	if loan>=0 and not kept_loan and t.remaining>maxf(7,t.deal_in*t.drain*0.55):
		var held=t.hand.pop_at(loan)
		if not t.kept.is_empty():t.hand.append(t.remove_kept(0))
		t.kept.append(held)
		return
	if kept_loan:
		for i in t.hand.size():
			if t.card_type(t.hand[i])==C.SEVERITY and t.reason(t.hand[i]).is_empty():
				var fire=t.hand.pop_at(i)
				t.settle_play(fire,false)
				return
	super.act()

func score(id:int)->float:
	if t.card_type(id)==C.LOAN:
		return 110 if t.remaining<=maxf(7,t.deal_in*t.drain*0.55) else 0
	return super.score(id)

func keep_value(id:int)->float:
	if t.card_type(id)==C.LOAN:return 1000
	return super.keep_value(id)
func run():
	t=load("res://table.gd").new()
	root.add_child(t)
	t.set_process(false)
	t.hard_mode=true
	mode=2
	output=FileAccess.open("res://verification/hard-burn-loan.jsonl",FileAccess.WRITE)
	for n in 500:
		seed(99000+n)
		t.card_rng.seed=199000+n
		t.reset()
		t.round_number=13
		t.deal_in=t.round_duration
		t.state="play"
		t.survived_visits=1
		t.deck.clear()
		t.hand.clear()
		t.kept.clear()
		t.discard.clear()
		for id in t.Catalog.STARTING_DECK:
			for j in t.Catalog.STARTING_DECK[id]: t.deck.append(id)
		# Conditional stage-two position: both prior curses traded, Kingdom copied Burn.
		t.deck.append_array([C.LOAN,C.SEVERITY,C.SEVERITY,C.SEVERITY,C.SEVERITY,t.PERMANENT_CURSE,t.PERMANENT_CURSE])
		t.owned_relics=[R.MULTIPLY]
		t.deck.shuffle()
		t.deal_next_hand()
		var high=25.0
		var factor=1
		var debt=0
		var ticks=0
		while t.state!="over" and t.survived_visits<2 and ticks<8000:
			if t.state=="shop":t.shop_click(t.EXIT_SHOP.get_center())
			if t.entrance_left>0:
				t.entrance_left=0
				t.deal_next_hand()
			t.settle_left=0
			if t.state=="play": act()
			for id in t.kept:
				if t.card_type(id)==C.LOAN: factor=maxi(factor,t.seconds_factor(id))
			high=maxf(high,t.remaining)
			debt=mini(debt,t.balance)
			if t.state=="play":
				t.settle_left=0
				t._process(0.25)
			ticks+=1
		output.store_line(JSON.stringify([n,t.survived_visits,high,factor,debt,t.round_number,ticks]))
	output.close()
	quit()

