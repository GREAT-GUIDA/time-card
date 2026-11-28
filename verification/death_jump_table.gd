extends "res://table.gd"
func resolve_card_effect(played_card:int,effect:int,recycle_redraw:bool,preview:bool):
	if card_type(effect)==Card.LEAP:
		add_cache(10)
		deal_in=maxf(0,deal_in-10)
		return
	super.resolve_card_effect(played_card,effect,recycle_redraw,preview)

