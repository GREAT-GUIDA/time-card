extends SceneTree

const C = preload("res://card_catalog.gd").Id
const R = preload("res://relic_catalog.gd").Id
var t
var mode: int
var log_events: Array
var peak: float
var max_plays: int
var bank_peak: int
var cache_peak: int
var base_seed := 83000
var output
var values = {C.EQUILIBRIUM:100,C.DEVIL:99,C.FINANCING:98,C.INSTALLMENT:94,C.SPLIT_WITHDRAW:96,C.FLEX_WITHDRAW:83,C.CHECKOUT:87,C.POCKET_WATCH:82,C.REBATE:80,C.FRUIT:81,C.CAPITAL:83,C.BULLET_TIME:86,C.EXTRA_TIME:74,C.HANDOFF:65,C.QUICK_DEPOSIT:60,C.LOAN:66,C.TONY:60,C.INTEREST:65,C.INSURANCE:70,C.REDRAW:51,C.PLANNING:84,C.INGENUITY:50}
func _initialize(): run.call_deferred()
func value(id:int)->float:
	var k=t.card_type(id)
	var v=values.get(k,20)
	if mode==2:
		match k:
			C.SEVERITY:v=120
			C.JACKPOT:v=96
			C.PLANNING:v=103
			C.BULLET_TIME:v=104
			C.ADJOURN,C.LOAN,C.REWIND:v=96
			C.FRUIT:v=98 if C.FRUIT not in t.owned_card_types().map(t.card_type) else 65
	return v+20*(t.seconds_factor(id)-1)
func shop():
	if mode in [3,4]:
		liquid_shop()
		return
	var name = "跳过"
	var offered=t.offers.duplicate()
	var best=offered[0]
	for id in offered:
		if value(id)>value(best): best=id
	var owned=t.owned_card_types()
	var target=t.PERMANENT_CURSE if owned.has(t.PERMANENT_CURSE) else C.DEPOSIT
	var buy_threshold = (91 if t.shop_visit<4 else 96) if mode==2 else (76 if t.shop_visit<4 else 88)
	if t.remaining<t.round_duration*t.drain and t.balance<15: buy_threshold+=10
	if mode and value(best)>=buy_threshold and owned.has(target):
		t.shop_click(t.offer_rect(offered.find(best)).get_center())
		var slot=0
		for id in t.definitions:
			if id==C.CURSE or not owned.has(id): continue
			if id==target:
				t.shop_click(t.replace_rect(slot).get_center())
				break
			slot+=1
		if not t.shop_purchases.is_empty(): name=t.definitions[best].title+("×2" if t.seconds_factor(best)>1 else "")
	log_events.append("%d:%s" % [t.round_number-1,name])
	t.shop_click(t.EXIT_SHOP.get_center())
func liquid_shop():
	var taken=[]
	for purchase in 2:
		var owned=t.owned_card_types()
		var best=-1
		var rank=0
		for i in t.offers.size():
			var id=t.offers[i]
			if id<0:continue
			var v=0
			match t.card_type(id):
				C.SPLIT_WITHDRAW:v=140
				C.EQUILIBRIUM:v=135
				C.DEVIL:v=129
				C.FINANCING:v=120
				C.LOAN:v=118
				C.ADJOURN:v=113
				C.CHECKOUT:v=111
				C.FLEX_WITHDRAW:v=105
				C.FRUIT:v=105 if C.FRUIT not in owned and t.balance<25 else 0
				C.INSTALLMENT:v=98
				C.EXTRA_TIME:v=96
			if v and t.seconds_factor(id)>1:v+=12
			if v>rank:
				rank=v
				best=i
		var safe=t.remaining+minf(t.balance,10)
		var threshold=95 if t.shop_visit<3 else 108
		if safe<16:threshold+=18
		if purchase:threshold+=6
		if best<0 or rank<threshold or t.remaining<t.price+5:break
		var target=t.PERMANENT_CURSE if t.PERMANENT_CURSE in owned else C.DEPOSIT
		if target not in owned:break
		t.shop_click(t.offer_rect(best).get_center())
		var slot=0
		for id in t.definitions:
			if id==C.CURSE or id not in owned:continue
			if id==target:
				t.shop_click(t.replace_rect(slot).get_center())
				break
			slot+=1
		if t.shop_purchases.size()!=purchase+1:break
		taken.append(t.definitions[t.bought_card].title)
	log_events.append("%d:%s" % [t.round_number-1,"+".join(taken) if taken else "跳过"])
	t.shop_click(t.EXIT_SHOP.get_center())
func reward():
	t.open_relic_reward()
	for id in [R.ADVANCE,R.EXTRA_DRAW,R.ON_PLAY,R.BANK,R.EXTRA_PAGES,R.SLOW_DRAIN,R.CARD_GAIN,R.DESTROY,R.MULTIPLY,R.RESERVE,R.FUSE]:
		if id not in t.relic_offers: continue
		t.chosen_relic=id
		for j in t.Relics.targets(id):
			var a=t.relic_deck()
			var best=a[0]
			for k in a:
				if id==R.DESTROY and t.card_type(k)==C.CURSE: best=k
				elif id!=R.DESTROY and value(k)>value(best): best=k
			t.relic_targets.append(best)
		log_events.append(t.Relics.DATA[id][0])
		t.claim_relic()
		return
func score(id:int)->float:
	var k=t.card_type(id)
	var cash=t.remaining
	var b=t.balance
	var p=t.pending
	var has_out=false
	for a in t.hand+t.kept:
		if t.card_type(a) in [C.WITHDRAW,C.CHECKOUT,C.SPLIT_WITHDRAW,C.FLEX_WITHDRAW,C.FINANCING]: has_out=true
	if mode==4 and t.round_number<=3 and t.time_cost(id)>0:
		var cash_floor=t.deal_in+(3-t.round_number)*8+0.05
		if cash-t.time_cost(id)<cash_floor:
			# Commit the opening deposit only against an already visible withdrawal.
			var wait=maxf(0,ceilf((10-b)/2.0)-t.progress)
			if k!=C.DEPOSIT or not has_out or b+2*(p+5)<10 or t.deal_in<=wait+0.6 or cash-5<=wait+0.6:return 0
	var boss_tax=t.scales_cost if t.boss==t.Guest.SCALES else 0
	if mode in [2,3,4]:
		match k:
			C.SEVERITY: return 110 if not t.kept.is_empty() and t.card_type(t.kept[0]) in [C.LOAN,C.EXTRA_TIME,C.HANDOFF,C.REBATE,C.FINANCING,C.EQUILIBRIUM,C.CHECKOUT,C.FLEX_WITHDRAW] else 0
			C.ADJOURN:return 43 if t.deal_in>2 else 0
			C.REWIND:return 38 if t.deal_in<1.4 and (p>0 or t.bullet_multiplier>1 or cash<2) else 0
			C.JACKPOT:return 94 if b>=10 and (cash>13 or not has_out) else 0
	if k==C.LEAP and C.FRUIT in t.hand and C.FRUIT not in t.kept and mode==2: return 0
	match k:
		C.CHECKOUT: return 112 if b==10*t.seconds_factor(id) else 88
		C.FINANCING,C.SPLIT_WITHDRAW,C.FLEX_WITHDRAW: return 99
		C.WITHDRAW: return 90
		C.LOAN: return 87 if b>=0 or cash<10 else 0
		C.BULLET_TIME: return 120 if b>=10 or t.hand.size()<3 else 0
		C.DEPOSIT,C.CAPITAL,C.HANDOFF,C.INSTALLMENT:
			var cost=t.time_cost(id)
			if cash-cost-boss_tax<minf(t.deal_in,5)*t.drain+1 and not (has_out and b>=8 and p>0): return 0
			if mode in [3,4]:
				var safe_rounds=2-(t.round_number-1)%3
				var until_shop=(t.deal_in+safe_rounds*t.round_duration)*t.drain
				var liquid=cash+minf(b+2*p,10) if has_out else cash
				if not has_out and p>=5 and liquid-cost<until_shop+1:return 0
				if not has_out and cash-cost < t.deal_in*t.drain+minf(7,t.round_duration):return 0
			var cushion = minf(t.deal_in*t.drain+4,16) if not has_out else minf(t.deal_in*t.drain,6)+1
			if cash-cost-boss_tax<cushion and not (has_out and b>=8): return 0
			if p>12 and cash<35: return 0
			return 79 if k!=C.DEPOSIT else 55
		C.LEAP:
			if t.deal_in<0.8: return 0
			if has_out and b<10 and p>0 and t.deal_in>(10-b)*0.5 and cash>(10-b)*0.5*t.drain+1: return 0
			return 20
		C.SEARCH: return 28 if cash>5+boss_tax and ((not has_out and b>=10) or cash>32 or (cash<t.deal_in*t.drain and t.hand.size()<=3)) and t.hand.size()<6 and t.bullet_multiplier==1 else 0
		C.QUICK_DEPOSIT,C.ACCELERATE: return 92
		C.POCKET_WATCH: return 105 if p==0 else 0
		C.EQUILIBRIUM,C.EXTRA_TIME: return 97
		C.REBATE: return 58 if t.rebate_payout()>boss_tax+2 else 0
		C.INTEREST: return 94 if t.interest_payout(id)>2 else 0
		C.DEVIL: return 95 if t.hand.size()>=3 and (cash<19 or not has_out) else 33 if t.hand.size()>=2 else 0
		C.PLANNING: return 101 if (b+p-2*cash)>15 else 0
		C.TONY: return 56 if t.boss!=t.Guest.REAPER else 30
		C.REDRAW: return 15 if t.hand.size()>2 else 0
	return 0
func keep_value(id:int)->float:
	match t.card_type(id):
		C.FRUIT:return 125
		C.SPLIT_WITHDRAW,C.FINANCING:return 117
		C.DEVIL,C.EQUILIBRIUM:return 105
		C.WITHDRAW,C.FLEX_WITHDRAW,C.CHECKOUT:return 95
		C.INSURANCE:return 90
		C.SEARCH,C.REBATE:return 52
		C.DEPOSIT:return 45
	return 30
func act():
	var best=0.0
	var index=-1
	for i in t.hand.size():
		var s=score(t.hand[i])
		if s>best and t.reason(t.hand[i]).is_empty():
			best=s
			index=i
	if not t.kept.is_empty() and t.hand.size()<10:
		var s=score(t.kept[0])
		if s>best and t.reason(t.kept[0],true,0).is_empty() and (t.card_type(t.kept[0])!=C.SEARCH or t.hand.size()<5):
			t.hand.append(t.remove_kept(0))
			return
	if index>=0:
		var id=t.hand.pop_at(index)
		var ends=t.settle_play(id,false)
		max_plays=maxi(max_plays,t.plays_this_round)
		if t.remaining<=0:t.resolve_exhaustion()
		if ends and t.state=="play":
			t.deal_in=0
			t.end_round()
		return
	var target=-1
	var high=keep_value(t.kept[0]) if not t.kept.is_empty() else 0.0
	for i in t.hand.size():
		var v=keep_value(t.hand[i])
		if v>high:
			high=v
			target=i
	if target>=0:
		var a=t.hand.pop_at(target)
		if not t.kept.is_empty():t.hand.append(t.remove_kept(0))
		t.kept.append(a)
func run():
	t=load("res://table.gd").new()
	root.add_child(t)
	t.set_process(false)
	t.hard_mode=true
	var holdout=OS.get_cmdline_user_args().has("holdout")
	var opening_control=holdout or OS.get_cmdline_user_args().has("opening")
	if holdout:base_seed=85000
	output=FileAccess.open("res://verification/hard-holdout.jsonl" if holdout else "res://verification/hard-opening.jsonl" if opening_control else "res://verification/hard-two-stage.jsonl",FileAccess.WRITE)
	for policy in ([4] if opening_control else range(4)):
		mode=policy
		for n in 500:
			var key=base_seed+n
			seed(key)
			t.card_rng.seed=key+45678
			t.reset()
			t.state="play"
			t.settle_left=0
			t.entrance_left=0
			peak=t.remaining
			max_plays=0
			bank_peak=0
			cache_peak=0
			log_events=[]
			var visited=[]
			var marks=[]
			var last=0
			var ticks=0
			while t.survived_visits<2 and t.state!="over" and ticks<8000:
				if t.state=="shop":shop()
				if t.state=="defeat":reward()
				if t.entrance_left>0:
					t.entrance_left=0
					t.deal_next_hand()
				if t.round_number!=last:
					last=t.round_number
					marks.append([last,snappedf(t.remaining,0.1),t.balance,t.pending])
					if t.boss>=0:visited.append(t.visitor_name(t.boss))
				t.settle_left=0
				var old_plays=t.plays_this_round
				if t.state=="play":act()
				peak=maxf(t.remaining,peak)
				bank_peak=maxi(t.balance,bank_peak)
				cache_peak=maxi(t.pending,cache_peak)
				if t.state=="play":
					t.settle_left=0
					t.manual_speed=0.2 if mode in [3,4] and t.plays_this_round>old_plays else 1.0
					t._process(0.25)
				ticks+=1
			output.store_line(JSON.stringify([mode,key,t.survived_visits,t.round_number,snappedf(t.remaining,0.1),snappedf(peak,0.1),max_plays,log_events,visited,marks,ticks,bank_peak,cache_peak]))
		output.flush()
	output.close()
	quit()
