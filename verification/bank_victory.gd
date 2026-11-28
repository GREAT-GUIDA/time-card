extends "res://verification/hard_victory_replay.gd"

func draft(id:int)->float:
	var k=t.card_type(id)
	if k in [C.EQUILIBRIUM,C.DEVIL,C.SEVERITY,C.LOAN,C.UNSUBSCRIBE]:return -10000
	var weight=super.draft(id)
	match k:
		C.SPLIT_WITHDRAW:return 196
		C.FINANCING:return 147
		C.FRUIT:return 128 if k not in t.owned_card_types() else 55
		C.JACKPOT:return 126
		C.PLANNING:return 117
		C.BULLET_TIME:return 135
		C.LIGHTSPEED:return 115
	return weight

func priority(id:int,held:bool)->float:
	var k=t.card_type(id)
	if k==C.JACKPOT:return 150 if t.balance>=15 else 0
	if k==C.PLANNING:return 160 if t.balance+t.pending>2*t.remaining+10 else 0
	if k==C.BULLET_TIME and t.balance>=5 and C.SPLIT_WITHDRAW in t.hand+t.kept:return 210
	if k==C.DEPOSIT and t.death_phase<2 and t.remaining>t.deal_in*t.drain+12 and t.pending<25:return 82
	return super.priority(id,held)
