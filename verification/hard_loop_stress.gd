extends SceneTree
const C=preload("res://card_catalog.gd").Id
func _initialize(): run.call_deferred()
func run():
	var t=load("res://table.gd").new()
	root.add_child(t)
	t.set_process(false)
	t.hard_mode=true
	var out=FileAccess.open("res://verification/hard-loop-stress.jsonl",FileAccess.WRITE)
	for n in 2000:
		seed(90000+n)
		t.card_rng.seed=100000+n
		t.reset()
		t.round_number=13
		t.visitor=-1
		t.state="play"
		t.inscription_relic=t.Relic.EXTRA_PAGES
		t.owned_relics=[t.Relic.EXTRA_PAGES]
		var redraw=C.REDRAW|t.INSCRIBED
		t.definitions[redraw]=t.definitions[C.REDRAW]
		t.hand=[redraw,C.INGENUITY]
		t.deck.clear()
		t.discard.clear()
		t.kept.clear()
		for id in t.Catalog.STARTING_DECK:
			for i in t.Catalog.STARTING_DECK[id]: t.deck.append(id)
		t.deck.append_array([t.PERMANENT_CURSE,t.PERMANENT_CURSE])
		t.deck.shuffle()
		if n>=1000:
			t.deck.erase(C.DEPOSIT)
			t.kept=[C.DEPOSIT]
		t.draw_cards(8 if n>=1000 else 2)
		t.remaining=25
		var peak=25.0
		var chain=0
		var hits=0
		while chain<1000:
			var id=redraw if t.hand.has(redraw) else C.SEARCH
			if not t.hand.has(id) or not t.reason(id).is_empty(): break
			if id==redraw and t.hand.has(C.INGENUITY):hits+=1
			t.hand.erase(id)
			t.settle_play(id,true)
			peak=maxf(t.remaining,peak)
			chain+=1
		out.store_line(JSON.stringify([chain,peak,hits,10 if n>=1000 else 4]))
	out.close()
	t.round_number=13
	t.balance=50
	t.pending=0
	t.remaining=25
	t.hand=[C.SPLIT_WITHDRAW|t.INSCRIBED]
	var id=t.hand[0]
	var plays=0
	while t.hand.has(id) and t.reason(id).is_empty():
		t.hand.erase(id)
		t.settle_play(id,true)
		plays+=1
	print("SPLIT ",[plays,t.remaining,t.balance,t.hand.size(),t.reason(id)])
	quit()
