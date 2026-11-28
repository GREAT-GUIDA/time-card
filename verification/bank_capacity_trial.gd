extends "res://verification/bank_capacity_control.gd"

func draft(id:int)->float:
	var w=super.draft(id)
	if w<0:return w
	var ids=t.owned_card_types().map(t.card_type)
	var free=C.FRUIT in ids or C.POCKET_WATCH in ids or C.CAPITAL in ids or C.SALARY in ids
	match t.card_type(id):
		C.FRUIT:return 145 if C.FRUIT not in ids else 40
		C.CAPITAL:return 152 if t.remaining>22 else 92
		C.QUICK_DEPOSIT:return 140 if free and C.QUICK_DEPOSIT not in ids else 86
		C.ACCELERATE:return 160 if C.CAPITAL in ids or C.FRUIT in ids else 82
		C.SALARY:return 118 if t.remaining+t.balance*0.5>19 else 69
		C.INTEREST:return 129 if t.balance>=24 else 63
		C.JUMP:return 116 if t.stage>=2 else 90
	return w

func priority(id:int,held:bool)->float:
	var k=t.card_type(id)
	var out=t.hand.any(func(c):return t.required_balance(c)>0)
	match k:
		C.SALARY:return 105 if t.death_phase<2 else 0
		C.POCKET_WATCH:return 159 if t.pending==0 and t.death_phase<2 else 0
		C.CAPITAL:return 122 if t.death_phase<2 and t.remaining>16+minf(12,t.deal_in*t.drain) and t.pending<35 else 0
		C.QUICK_DEPOSIT,C.ACCELERATE:return 155 if t.pending>0 and (t.balance<20 and out or t.pending>=8 or t.deal_in<2) else 0
		C.INTEREST:return 144 if t.balance>=20 and t.death_phase<2 else 0
		C.JUMP:return 40 if t.deal_in>5 and t.remaining>13 else 0
		C.DEPOSIT:
			if t.remaining<12 and t.pending+t.balance>5:return 0
	return super.priority(id,held)

func fixture(kind:String):
	t.round_number=37
	t.survived_visits=3
	t.visitor=t.Guest.DEATH
	t.remaining=400
	t.balance=60
	t.pending=20
	t.deal_in=t.round_duration
	t.hand.clear()
	t.deck.clear()
	t.discard.clear()
	t.kept.clear()
	t.owned_relics.assign([R.EXTRA_DRAW,R.BANK,R.SLOW_DRAIN])
	var cards=[C.CAPITAL,C.CAPITAL,C.SALARY,C.FRUIT,C.QUICK_DEPOSIT,C.ACCELERATE,C.FINANCING,C.FINANCING,C.FLEX_WITHDRAW,C.CHECKOUT,C.LIGHTSPEED,C.ADJOURN,C.JUMP,C.SEARCH,t.PERMANENT_CURSE,t.PERMANENT_CURSE]
	if kind=="fixture_stock":t.balance=400
	if kind=="fixture_cash":t.remaining=740
	if kind=="fixture_basic":
		cards.assign([C.DEPOSIT,C.DEPOSIT,C.DEPOSIT,C.DEPOSIT,C.DEPOSIT,C.DEPOSIT,C.FINANCING,C.FINANCING,C.FLEX_WITHDRAW,C.CHECKOUT,C.LIGHTSPEED,C.ADJOURN,C.JUMP,C.SEARCH,t.PERMANENT_CURSE,t.PERMANENT_CURSE])
	t.deck.assign(cards)
	t.RunRandom.shuffle(t.deck,t.card_rng)
	t.deal_next_hand()
