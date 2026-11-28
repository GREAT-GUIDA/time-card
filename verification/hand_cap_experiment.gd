extends SceneTree
func _initialize():
	run.call_deferred()
func run():
	var t=load("res://verification/hand_cap_table.gd").new()
	root.add_child(t)
	t.set_process(false)
	var C=t.Card
	var basic=[]
	for id in t.Catalog.STARTING_DECK:
		for i in t.Catalog.STARTING_DECK[id]: basic.append(id)
	var sets=[
		["love", basic+[C.LOVE]],
		["interest", basic+[C.LOVE,C.INTEREST]],
		["discard2", basic+[C.REDRAW,C.REDRAW,C.INGENUITY,C.INGENUITY]],
		["discard4", basic+[C.REDRAW,C.REDRAW,C.REDRAW,C.REDRAW,C.INGENUITY,C.INGENUITY]],
		["mixed", basic+[C.LOVE,C.REDRAW,C.REDRAW,C.INGENUITY,C.INGENUITY]],
		["thin", [C.REDRAW,C.REDRAW,C.INGENUITY,C.INGENUITY]]
	]
	var output=FileAccess.open(OS.get_environment("TEMP")+"/tc_caps_optimized.csv",FileAccess.WRITE)
	output.store_line("deck,cap,policy,seed,plays,gain,hand,kept,redraws,searches,peak")
	for spec in sets:
		for cap in [4,6,8,10,999]:
			for policy in [1]:
				for trial in 300:
					t.experiment_cap=cap
					t.hand.clear()
					t.kept.clear()
					t.discard.clear()
					t.deck.assign(spec[1])
					t.card_rng.seed=1001+trial
					for i in range(t.deck.size()-1,0,-1):
						var j=t.card_rng.randi_range(0,i)
						var x=t.deck[j]
						t.deck[j]=t.deck[i]
						t.deck[i]=x
					var starters=[C.LOVE,C.SEARCH] if spec[0] in ["love","interest","mixed"] else [C.REDRAW,C.SEARCH]
					for id in starters:
						if t.deck.has(id):
							t.deck.erase(id)
							t.hand.append(id)
					t.draw_cards(4-t.hand.size())
					t.remaining=10000
					t.balance=50
					t.pending=0
					t.visitor=-1
					t.round_number=1
					t.deal_in=8
					t.plays_this_round=0
					t.bullet_multiplier=1.0
					var plays=0
					var redraws=0
					var searches=0
					var peak=t.hand.size()
					while plays<300:
						# Keep one inert card outside the hand whenever possible.
						if t.kept.is_empty():
							for id in [C.DEPOSIT,C.WITHDRAW,C.LEAP]:
								if t.hand.has(id):
									t.hand.erase(id)
									t.kept.append(id)
									break
						var pick=-1
						for id in [C.INTEREST,C.LOVE,C.SEARCH,C.REDRAW]:
							if not t.hand.has(id): continue
							if id==C.SEARCH:
								var space=cap-(t.hand.size()-1)
								if space<=1 or (policy==1 and t.hand.has(C.REDRAW) and (space<3 or t.hand.size()>=8)): continue
							pick=id
							break
						if pick<0: break
						t.hand.erase(pick)
						t.settle_play(pick,true)
						plays+=1
						if pick==C.REDRAW: redraws+=1
						if pick==C.SEARCH: searches+=1
						peak=maxi(peak,t.hand.size())
					output.store_csv_line(PackedStringArray([spec[0],cap,policy,trial,plays,t.remaining-10000,t.hand.size(),t.kept.size(),redraws,searches,peak]))
				await process_frame
	output.close()
	t.queue_free()
	await process_frame
	print("CAP EXPERIMENT DONE")
	quit()




