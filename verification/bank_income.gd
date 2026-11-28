extends "res://verification/bank_fusion_trial.gd"

func priority(id:int,held:bool)->float:
	var k=t.card_type(id)
	if k==C.UNSUBSCRIBE and t.round_number>=23:return 0
	if k==C.LOAN or k==C.ENTHRALLED:return 0
	if k==C.SEVERITY:return 0
	if k==C.BULLET_TIME and t.balance>=5 and C.SPLIT_WITHDRAW in (t.hand+t.kept).map(t.card_type):return 255
	return super.priority(id,held)

func draft(id:int)->float:
	var k=t.card_type(id)
	if t.round_number>=23:
		if k in [C.UNSUBSCRIBE,C.LOAN,C.SEVERITY,C.ENTHRALLED,C.EXTRA_TIME]:return -600
		if k==C.BULLET_TIME:return 190
		if k==C.ADJOURN:return 151
	return super.draft(id)
