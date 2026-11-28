extends "res://verification/bank_reserve_trial.gd"

func move():
	if t.hand_is_settling() or t.entrance_left>0:return
	if t.round_number>=pivot and C.MADNESS in t.hand and not t.kept.any(func(x):return t.card_type(x)==C.ADJOURN):
		for i in t.hand.size():
			if t.card_type(t.hand[i])==C.ADJOURN and t.time_cost(t.hand[i])>0:
				t.keep_card(i,0)
				return
	super.move()

func draft(id:int)->float:
	var v=super.draft(id)
	if v<0:return v
	if t.round_number>=pivot:
		match t.card_type(id):
			C.ADJOURN:return 180
			C.MADNESS:return 162 if C.ADJOURN in t.owned_card_types() else 65
	return v

func priority(id:int,held:bool)->float:
	var v=super.priority(id,held)
	if v<=0:return 0
	if t.card_type(id)==C.MADNESS and not t.kept.is_empty() and t.card_type(t.kept[0])==C.ADJOURN:return 200
	return v
