extends "res://verification/bank_fixed_income.gd"

func prize():
	if t.Relics.Id.BANK in t.relic_offers and (t.remaining>t.round_duration*t.drain or R.ADVANCE not in t.relic_offers):
		t.relic_click(t.relic_card_rect(t.relic_offers.find(R.BANK)).get_center())
		history.append(["bank speed"])
		return
	super.prize()

func buy():
	if t.shop_purchases.size()>0 and t.remaining<t.price+minf(t.round_duration*t.drain,30):
		t.shop_click(t.EXIT_SHOP.get_center())
		return
	super.buy()

func draft(id:int)->float:
	var w=super.draft(id)
	if w<0:return w
	match t.card_type(id):
		C.FRUIT:return 162 if C.FRUIT not in t.owned_card_types() else 25
		C.JUMP:return 165
		C.CAPITAL:return 115
		C.ADJOURN:return 145 if t.stage>1 else 85
	return w

func priority(id:int,held:bool)->float:
	var k=t.card_type(id)
	if k==C.DEPOSIT and t.balance>15 and t.pending>5 and t.remaining<t.round_duration*t.drain:return 0
	if k==C.CAPITAL and t.remaining>17 and t.pending<8:return 89
	return super.priority(id,held)
