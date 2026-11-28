extends "res://verification/bank_portfolio.gd"

func prize():
	var owned=t.owned_card_types()
	var ids=owned.map(t.card_type)
	if R.FUSE in t.relic_offers and C.SPLIT_WITHDRAW in ids:
		for partner in [C.BULLET_TIME,C.JUMP,C.JACKPOT,C.ADJOURN,C.LEAP]:
			if partner not in ids:continue
			t.relic_click(t.relic_card_rect(t.relic_offers.find(R.FUSE)).get_center())
			for card in [C.SPLIT_WITHDRAW,partner]:
				var types=t.relic_target_types()
				t.relic_click(t.relic_item_rect(types.map(t.card_type).find(card)).get_center())
			t.relic_click(Vector2(820,569))
			history.append(["fusion",partner])
			return
	super.prize()

func priority(id:int,held:bool)->float:
	if t.card_type(id)==t.FUSED and C.SPLIT_WITHDRAW in t.parts(id).map(t.card_type):
		if t.death_phase==t.Death.DENIAL and t.remaining>t.deal_in*t.drain+2:return 0
		return 190 if t.balance>=5 else 12
	return super.priority(id,held)
