extends "res://verification/bank_capacity_trial.gd"
func priority(id:int,held:bool)->float:
	var k=t.card_type(id)
	if t.death_phase==t.Death.DENIAL:
		if k in [C.FINANCING,C.FLEX_WITHDRAW,C.CHECKOUT,C.SEARCH,C.LIGHTSPEED] and t.remaining>t.deal_in*t.drain+8:return 0
		if k==C.ADJOURN and t.remaining>t.deal_in*0.5+1 and t.deal_in>8:return 230
		if k in [C.QUICK_DEPOSIT,C.ACCELERATE,C.CAPITAL] and t.balance>100:return 0
	return super.priority(id,held)
func fixture(kind:String):
	super.fixture(kind)
	if kind.begins_with("stage"):
		t.round_number=31
		t.survived_visits=3
		t.visitor=-1
		t.deal_in=t.round_duration
		if kind=="stage_basic":
			for pile in [t.hand,t.deck]:
				for i in pile.size():
					if pile[i] in [C.CAPITAL,C.SALARY,C.FRUIT,C.QUICK_DEPOSIT,C.ACCELERATE]:pile[i]=C.DEPOSIT

	if kind=="fixture_out":
		for pile in [t.hand,t.deck]:
			for i in pile.size():
				if pile[i]==C.SALARY:pile[i]=C.FINANCING
				elif pile[i]==C.QUICK_DEPOSIT:pile[i]=C.CHECKOUT
