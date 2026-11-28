extends "res://verification/bank_capacity_driver.gd"

const EXCLUDED=[C.UNSUBSCRIBE,C.EQUILIBRIUM,C.BULLET_TIME,C.JACKPOT,C.SEVERITY,C.MERCY,C.ENVY,C.LOAN,C.DEVIL,C.COPY,C.INGENUITY,C.ENTHRALLED,C.PLANNING,C.REBATE,C.INSURANCE,C.EXTRA_TIME,C.REDRAW,C.SPLIT_WITHDRAW]

func draft(id:int)->float:
	var k=t.card_type(id)
	if k in EXCLUDED or t.seconds_factor(id)>1:return -99999
	match k:
		C.FINANCING:return 151
		C.JUMP:return 142
		C.CHECKOUT:return 124
		C.ADJOURN:return 149 if t.stage>=2 else 93
		C.FRUIT:return 127 if k not in t.owned_card_types() else 40
		C.LIGHTSPEED:return 130
		C.FLEX_WITHDRAW:return 114
		C.POCKET_WATCH:return 99
		C.MADNESS:return 123 if C.ADJOURN in t.owned_card_types() else 40
	return super.draft(id)

func priority(id:int,held:bool)->float:
	var k=t.card_type(id)
	if k in EXCLUDED or k==t.FUSED:return 0
	if k==C.ADJOURN and t.round_number>=13:return 72 if t.deal_in>3 else 0
	if k==C.SEARCH and t.hand.size()<=5 and t.remaining>8 and t.balance>=10:return 111
	if k==C.JUMP:return 35
	if k==C.DEPOSIT and t.pending<7 and t.balance<30 and t.remaining>t.time_cost(id)+t.deal_in*t.drain+3:return 84
	return super.priority(id,held)
