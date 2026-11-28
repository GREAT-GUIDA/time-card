extends "res://verification/hard_victory_replay.gd"

func draft(id:int)->float:
	if t.card_type(id)==C.EQUILIBRIUM:return -10000
	return super.draft(id)

func priority(id:int,held:bool)->float:
	if t.card_type(id)==C.EQUILIBRIUM:return 0
	if t.round_number>=pivot and branch>0:
		var k=t.card_type(id)
		if k==C.DEVIL and t.death_phase!=t.Death.ACCEPT:
			if t.death_phase==t.Death.DENIAL and t.remaining>t.deal_in*t.drain+12:return 0
			var others=t.hand.size()-int(not held)
			if others>=2 and t.remaining<t.deal_in*t.drain+12:return 180
			if others>=3 and (not held or others>=5):return 120
		if k==C.SEVERITY and not t.kept.is_empty() and target_power(t.kept[0])>0 and t.seconds_factor(t.kept[0])<65536:return 255
	return super.priority(id,held)

func keep_value(id:int)->float:
	if t.round_number>=pivot and branch>0 and t.card_type(id) in [C.DEVIL,C.LOAN] and C.SEVERITY in t.current_deck_counts().keys().map(t.card_type):return 300*t.seconds_factor(id)
	return super.keep_value(id)
