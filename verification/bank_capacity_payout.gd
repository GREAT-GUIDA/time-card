extends "res://table.gd"

func required_balance(card:int)->int:
	if card_type(card)==Card.CHECKOUT:return 1
	return super.required_balance(card)

func resolve_card_effect(played_card:int,effect:int,recycle:bool,preview:bool):
	if card_type(effect)==Card.CHECKOUT:
		var paid=mini(balance,50)
		balance-=paid
		gain_time(paid,played_card)
		return
	super.resolve_card_effect(played_card,effect,recycle,preview)
