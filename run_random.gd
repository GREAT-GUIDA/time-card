extends RefCounted

static func shuffle(pile: Array, rng: RandomNumberGenerator):
	for i in range(pile.size()-1,0,-1):
		var j := rng.randi_range(0,i)
		var card = pile[i]
		pile[i] = pile[j]
		pile[j] = card
