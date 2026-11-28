extends "res://verification/bank_victory.gd"

func draft(id:int)->float:
	var k=t.card_type(id)
	if k in [C.EQUILIBRIUM,C.DEVIL,C.UNSUBSCRIBE,C.LOAN]:return -10000
	if t.round_number<pivot and k not in [C.SEVERITY,C.PLANNING,C.JACKPOT]:return super.draft(id) if k==C.SPLIT_WITHDRAW else baseline(id)
	if k==C.SEVERITY:return 130
	if k==C.PLANNING:return 160
	if k==C.JACKPOT:return 141
	return super.draft(id)

func baseline(id:int)->float:
	match t.card_type(id):
		C.FINANCING:return 110
		C.FRUIT:return 85
		C.LIGHTSPEED:return 99
		C.BULLET_TIME:return 107
	return super.draft(id)

func target_power(id:int)->float:
	match t.card_type(id):
		C.FRUIT,C.POCKET_WATCH,C.JUMP,C.CAPITAL:return 90*t.seconds_factor(id)
	return 0

func priority(id:int,held:bool)->float:
	match t.card_type(id):
		C.SEVERITY:return 210 if not t.kept.is_empty() and target_power(t.kept[0])>0 and t.seconds_factor(t.kept[0])<4096 else 0
		C.REBATE:return 190 if t.rebate_payout()>8 else 0
		C.PLANNING:return 170 if t.balance+t.pending>2*t.remaining+10 or (t.remaining>100 and t.pending<5 and t.death_phase<2 and t.round_number<36) else 0
	return super.priority(id,held)
