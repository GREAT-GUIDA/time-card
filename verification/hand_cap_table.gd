extends "res://table.gd"
var experiment_cap := 999
func draw_cards(count: int):
	super.draw_cards(mini(count,maxi(0,experiment_cap-hand.size())))
