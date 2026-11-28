extends "res://verification/hard_victory_replay.gd"

func draft(id:int)->float:
	var k=t.card_type(id)
	if k in [C.EQUILIBRIUM,C.DEVIL]:return -9999
	if t.round_number>=pivot:
		match k:
			C.SPLIT_WITHDRAW:return 180
			C.FINANCING:return 145
			C.PLANNING:return 145
			C.JACKPOT:return 138
			C.FRUIT:return 125 if k not in t.owned_card_types() else 15
			C.SEVERITY:return 125
	return super.draft(id)

func priority(id:int,held:bool)->float:
	var k=t.card_type(id)
	if t.round_number>=pivot:
		if k==C.JACKPOT:return 171 if t.balance>=16 else 0
		if k==C.PLANNING:return 180 if t.balance+t.pending>2*t.remaining+8 else 0
		if k==C.BULLET_TIME and C.SPLIT_WITHDRAW in t.hand+t.kept and t.balance>10:return 200
	return super.priority(id,held)
