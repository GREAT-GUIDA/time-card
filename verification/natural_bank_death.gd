extends "res://verification/bank_fixed_income.gd"

const EXTRA=["round_started_in_shop","opening_left","settle_left","defeat_left","state","death_line","price","selected","shop_enter_left","chosen_relic","relic_targets"]
const FIELDS=preload("res://run_checkpoint.gd").FIELDS+EXTRA
var solver_rng=RandomNumberGenerator.new()

func position_snapshot()->Dictionary:
	var snap={"rng":t.card_rng.state,"tick":t.recorder.tick,"actions":t.recorder.actions.duplicate(),"plays":t.recorder.plays.duplicate()}
	for f in FIELDS:
		var v=t.get(f)
		snap[f]=v.duplicate(true) if v is Array or v is Dictionary else v
	return snap

func restore_position(snap):
	if is_instance_valid(t.death_overlay):
		t.death_overlay.free()
		t.death_overlay=null
		t.death_panel=null
	for f in FIELDS:
		var v=snap[f]
		t.set(f,v.duplicate(true) if v is Array or v is Dictionary else v)
	t.card_rng.state=snap.rng
	t.recorder.tick=snap.tick
	t.recorder.actions=snap.actions.duplicate()
	t.recorder.plays=snap.plays.duplicate()
	t.lift.clear()
	t.slide_from.clear()
	t.slide_left=0
	t.clear_played_card_animations()

func decide(weights:Dictionary, hold:int, deny:float, save:float):
	if t.entrance_left>0 or t.hand_is_settling():return
	var phase=t.death_phase
	var need=t.deal_in*t.drain
	var held=-1 if t.kept.is_empty() else t.card_type(t.kept[0])
	var unease=false
	var power=0
	for id in t.hand+t.kept:
		if t.card_type(id) in [C.SPLIT_WITHDRAW,C.FINANCING,C.CHECKOUT,C.WITHDRAW] and t.balance>=5:power+=1
		if t.card_type(id)==C.UNEASE:unease=true
	# Carry a multiplier or a full round's payout over an empty draw.
	if held!=hold and t.remaining>need*save and (phase!=t.Death.ACCEPT):
		for i in t.hand.size():
			if t.card_type(t.hand[i])==hold and (hold!=C.BULLET_TIME or power==0):
				t.keep_card(i,0)
				return
	var best=-1
	var high=0.0
	for i in t.hand.size()+mini(t.kept.size(),1):
		var is_held=i==t.hand.size()
		var id=t.kept[0] if is_held else t.hand[i]
		if is_held and t.hand.size()>=10:continue
		if not t.reason(id,is_held,0).is_empty():continue
		var k=t.card_type(id)
		var s=0.0
		if phase==t.Death.ACCEPT:
			if k in [C.LEAP,C.JUMP,C.ADJOURN]:s=150
			elif k in [C.SEARCH,C.FINANCING,C.REDRAW] and t.hand.size()<9:s=65
			elif k==C.UNEASE and t.hand.size()==1:s=90
		else:
			if k==C.EQUILIBRIUM:s=120
			elif k==C.BULLET_TIME:s=175 if power>0 else 0
			elif k in [C.FINANCING,C.SEARCH,C.REDRAW]:s=135 if t.bullet_multiplier==1 and t.hand.size()<8 else 10
			elif k==C.UNEASE:s=130 if t.hand.size()<=1 else (33 if phase==0 else 0)
			elif k in [C.EXTRA_TIME,C.CHECKOUT,C.LIGHTSPEED,C.WITHDRAW,C.LOAN,C.FLEX_WITHDRAW,C.SPLIT_WITHDRAW,C.ENTHRALLED]:s=66
			elif k in [C.JUMP,C.LEAP,C.ADJOURN]:s=40
			elif k==C.INSTALLMENT:s=132 if t.bullet_multiplier==1 and t.hand.size()<8 else 5
			elif k==C.DEVIL:s=80 if t.hand.size()>1 else 0
			elif k==C.PLANNING:s=186 if t.balance+t.pending>2*t.remaining else 0
			elif k==C.JACKPOT:s=143 if t.balance>=10 else 0
			elif k==C.TONY:s=130
			elif phase==0:s=60
			if phase==0 and k in [C.SPLIT_WITHDRAW,C.BULLET_TIME,C.SEARCH,C.FINANCING,C.JUMP] and t.remaining>need*deny:
				s=0
			if k==hold and t.remaining>need*save and (k!=C.BULLET_TIME or power==0) and (k!=C.EQUILIBRIUM or t.bullet_multiplier<=1) and (is_held or held<0):
				s=0
		if t.bullet_multiplier==1 and t.hand.size()<8 and k in [C.FINANCING,C.SEARCH,C.INSTALLMENT] and phase!=0:
			s=215 if weights[k]>-14 else s
		if unease and t.bullet_multiplier==1:
			if k==C.UNEASE:
				s=250 if t.hand.size()==int(not is_held) else 0
			elif not is_held and s==0 and k not in [C.EQUILIBRIUM,C.BULLET_TIME,C.JUMP,C.LEAP,C.ADJOURN] and t.hand.size()<=6 and t.remaining>t.time_cost(id)+3:s=65
		if s>0:s+=weights[k]
		if s>high:
			high=s
			best=i
	if best==t.hand.size():t.retrieve_kept(t.single_slot)
	elif best>=0:t.play_card(best,false)

func solve_final():
	var start=position_snapshot()
	var beam=[start]
	var best=start
	var best_rank=-INF
	solver_rng.seed=4311
	for n in range(t.round_number,47):
		var options=[]
		var seen={}
		for parent in beam:
			for attempt in 25:
				restore_position(parent)
				actions_round=0
				var weights={}
				for k in C.values():weights[k]=solver_rng.randf_range(-36,36)
				var hold=[C.SPLIT_WITHDRAW,C.BULLET_TIME,C.FINANCING,C.JUMP,-1][solver_rng.randi_range(0,4)]
				var deny=solver_rng.randf_range(0.65,2.8)
				var save=solver_rng.randf_range(0.6,2.1)
				var stride=solver_rng.randi_range(8,36)
				while t.state=="play" and t.round_number==n:
					if attempt==0:move()
					else:decide(weights,hold,deny,save)
					for j in stride:
						t.simulation_tick()
						if t.state!="play" or t.round_number!=n:break
				if t.won:
					while t.state!="over":t.simulation_tick()
					print("SOLVED ",t.round_number," cash=",t.remaining)
					return
				var rank=n*1000000.0+t.elapsed
				if t.state=="over":
					if rank>best_rank:
						best_rank=rank
						best=position_snapshot()
					continue
				var sig=hash([t.card_rng.state,t.deck,t.kept,t.hand,t.discard,t.balance,roundi(t.remaining)])
				if seen.has(sig):continue
				seen[sig]=true
				var score=t.remaining
				if t.kept.size():
					if t.card_type(t.kept[0])==C.EQUILIBRIUM:score+=100
					if t.card_type(t.kept[0])==C.BULLET_TIME:score+=90
				if n<39:score+=t.current_deck_counts().get(C.EQUILIBRIUM,0)*95
				options.append([score,position_snapshot()])
			await process_frame
		if options.is_empty():break
		options.sort_custom(func(a,b):return a[0]>b[0])
		beam.clear()
		for i in mini(12,options.size()):beam.append(options[i][1])
		for i in mini(8,maxi(0,options.size()-12)):
			beam.append(options.pop_at(solver_rng.randi_range(12,options.size()-1))[1])
		print("SEARCH ",n," candidates=",options.size()," next cash=",beam[0].remaining)
	restore_position(best)
