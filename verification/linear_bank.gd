extends "res://verification/bank_fusion_trial.gd"

func draft(id:int)->float:
	var k=t.card_type(id)
	if k in [C.EQUILIBRIUM,C.BULLET_TIME,C.JACKPOT,C.SEVERITY,C.ENVY,C.MERCY,C.DEATH_KNELL,C.LOAN]:return -99999
	if t.round_number>=pivot:
		if k==C.JUMP:return 172+t.seconds_factor(id)*6
		if k==C.ADJOURN:return 121
		if k==C.FRUIT and k not in t.owned_card_types():return 128
	return super.draft(id)

func priority(id:int,held:bool)->float:
	var k=t.card_type(id)
	if k==t.FUSED and t.death_phase==t.Death.DENIAL:return 0
	if t.death_phase==t.Death.ACCEPT and k in [C.SEARCH,C.FINANCING] and t.hand.size()<7:return 110
	if k==C.ADJOURN and t.round_number>24 and t.deal_in>t.round_duration*0.6:return 70
	return super.priority(id,held)
