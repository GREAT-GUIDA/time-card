extends "res://verification/bank_fixed_income.gd"

func buy():
	var reserve=t.round_duration*t.drain
	if not t.shop_purchases.is_empty() and t.remaining-t.price<reserve+7 or t.remaining+t.balance*0.4<reserve*0.85:
		t.shop_click(t.EXIT_SHOP.get_center())
		return
	super.buy()

func priority(id:int,held:bool)->float:
	var score_value=super.priority(id,held)
	if score_value<=0:return 0
	var k=t.card_type(id)
	if k==C.DEPOSIT and t.remaining<8+t.deal_in*t.drain and t.balance+2*t.pending>=12:return 0
	if k==C.LEAP or k==C.JUMP:
		if t.balance<10 and C.WITHDRAW in t.hand and t.balance+2*t.pending>=10 and t.deal_in>(10-t.balance)*0.5+0.3 and t.remaining>(10-t.balance)*t.drain*0.5+0.7:return 0
	if k==C.ADJOURN:return 75 if t.deal_in>4 else 0
	return score_value
