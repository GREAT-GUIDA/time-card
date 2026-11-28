extends "res://verification/hard_two_stages.gd"

var experiment := OS.get_environment("TC_POLICY")
var approach := "bridge" if experiment.begins_with("portfolio") or experiment.begins_with("reserve-") or experiment.begins_with("wallet") else experiment
var aggressive: bool:
	get: return approach in ["cycle","engine","late","liquid","tempo","draft","tuned","combo","frugal","rush","hybrid","relic","sprint","bridge","vault","flow","meter","mature"]
var shop_style: bool:
	get: return approach in ["engine","late","liquid","tempo","draft","tuned","combo","frugal","rush","hybrid","relic","sprint","bridge","vault","flow","meter","mature"]

func score(id:int)->float:
	if (experiment.begins_with("reserve-") and experiment!="reserve-shop") or experiment.begins_with("wallet") and experiment!="wallet-shop":
		var decision=reserve_score(id)
		if decision>=0:return decision
	if experiment.begins_with("portfolio") and experiment!="portfolio-shop":
		var priority := tactical_priority(id)
		if priority>=0: return priority
	var k:int=t.card_type(id)
	var cash:float=t.remaining
	var bank:int=t.balance
	var cache:int=t.pending
	var cost:float=t.time_cost(id)
	var remaining_cost:float=t.deal_in*t.drain
	var tax:float=t.scales_cost if t.boss==t.Guest.SCALES else 0.0
	if approach=="baseline":
		if k==C.SALARY:return 68 if t.boss!=t.Guest.REAPER and (tax==0 or cash>15) else 12
		return super.score(id)
	if t.round_number==21 and cash>remaining_cost+0.1:return 0
	var power:int=t.seconds_factor(id)
	var targeted=approach in ["combo","frugal","rush","hybrid","relic","sprint","bridge","vault","flow","meter","mature"]
	if approach in ["hybrid","relic","sprint","bridge","vault","flow","meter","mature"]:
		if k==t.FUSED:
			var best=0.0
			for part in t.parts(id):
				if t.base_reason(part).is_empty():best=maxf(best,score(part))
			return best+3 if best>0 else 0
		if t.round_number<=3:return super.score(id)
		if approach in ["bridge","vault","flow","meter","mature"]:
			if t.round_number==21 and cash>=remaining_cost+0.2:return 0
			if approach in ["meter","mature"]:
				if tax>=4 and k==C.DEPOSIT and not (C.REBATE in t.hand or bank<10 and cache==0 and cash<8):return 0
				if t.boss==t.Guest.REAPER:
					var slots=t.reaper_limit-t.plays_this_round
					if slots<=1:
						if k in [C.SEARCH,C.TONY,C.QUICK_DEPOSIT,C.DEPOSIT,C.INSTALLMENT] and cash<remaining_cost+10:return 0
						if k==C.LEAP and cash>remaining_cost+4:return 56
						if k==C.DEVIL and t.hand.size()>=3:return 145
					if k==C.DEPOSIT and cache>0 and slots<=2:return 0
				if k==C.DEVIL and t.hand.size()>=3 and not t.hand.any(func(c):return t.card_type(c) in [C.FINANCING,C.SEARCH]) and cash<remaining_cost+12:return 128
				if k==C.SEARCH and t.hand.size()<=3 and cash>9+tax and bank>=15:return 100
			var before_tax=t.round_number in [9,10,11,18,19,20]
			if k==C.DEPOSIT:
				if cache>=6 and cash<38:return 0
				if before_tax and cash>remaining_cost+14 and cache<15:return 85
				if t.boss==t.Guest.SCALES and cash<remaining_cost+12 and bank>=15:return 0
			if k==C.WITHDRAW and before_tax and t.boss!=t.Guest.JUDGE and cash>remaining_cost+10 and bank<=20 and (t.kept.is_empty() or id in t.kept):return 0
			if k in [C.EXTRA_TIME,C.EQUILIBRIUM] and before_tax and t.boss!=t.Guest.REAPER and cash>remaining_cost+4 and (t.kept.is_empty() or id in t.kept):return 0
			if k==C.SEARCH and approach!="flow" and bank<8 and cash<27 and cash>remaining_cost+2:return 0
			if k==C.LOAN and bank<10 and t.round_number<19 and cash>remaining_cost+1:return 0
			if k==C.QUICK_DEPOSIT and cache>0 and bank>=20 and tax>=2:return 0
			if k==C.PLANNING and cash>60 and bank+cache<cash*0.5:return 88
		if t.round_number==21 and k in [C.DEPOSIT,C.INSTALLMENT,C.CAPITAL] and (bank>12 or t.deal_in<4):return 0
		if k==C.ADJOURN and t.round_number>=19 and t.deal_in>5:return 66
		if k==C.ENTHRALLED and cash>remaining_cost+6 and t.deal_in<1.2 and t.kept.is_empty(): return 0
	if targeted:
		var financing=0
		for card in t.hand+t.kept:
			if t.card_type(card)==C.FINANCING:financing=20*t.seconds_factor(card)
		if k==C.FINANCING:return 122
		if k==C.POCKET_WATCH and cache==0:return 125
		if k in [C.WITHDRAW,C.FLEX_WITHDRAW,C.SPLIT_WITHDRAW] and financing>bank and bank+2*cache>=financing:
			var wait=(financing-bank)*0.5
			if cash>wait*t.drain+4 and t.deal_in>wait+0.5:return 0
		if k==C.FLEX_WITHDRAW or k==C.SPLIT_WITHDRAW:return 110
		if k==C.CHECKOUT and bank==10*power:return 120
		if k==C.DEPOSIT and C.POCKET_WATCH in t.hand and cache>0 and cache<4 and cash>8:return 0
		if k==C.SEARCH and cash>6+tax and (bank>=10 or cash>14 and t.round_number>=12) and t.hand.size()<8:return 76
		if k==C.LEAP and t.boss==t.Guest.REAPER and t.deal_in>3.5:return 86
		if k==C.BULLET_TIME and t.hand.any(func(c):return t.card_type(c) in [C.FINANCING,C.FLEX_WITHDRAW,C.SPLIT_WITHDRAW,C.SEARCH]) and t.hand.size()<=4 and cash>15:return 27
	var has_out=false
	for c in t.hand+t.kept:
		if t.card_type(c) in [C.WITHDRAW,C.CHECKOUT,C.FINANCING,C.FLEX_WITHDRAW,C.SPLIT_WITHDRAW]:has_out=true
	match k:
		C.SEARCH:
			if t.bullet_multiplier>1 or cash<=cost+tax or t.hand.size()>8:return 0
			if t.round_number<=3 and cash<9 and bank<10:return 0
			if aggressive and (bank>=10 or cash>16 or cash<remaining_cost+1):return 69 if t.hand.size()<7 else 36
		C.DEPOSIT,C.INSTALLMENT,C.HANDOFF,C.CAPITAL:
			if aggressive:
				var cushion=minf(remaining_cost+2,7.5) if has_out else minf(remaining_cost+5,14)
				if t.round_number<=3 and not has_out:cushion=minf(24-(t.round_number-1)*8,remaining_cost+8)
				if t.round_number>=19 and cash<=cost+remaining_cost and not has_out:return 0
				if cash<=cost+tax+cushion or cache>maxf(10,remaining_cost*1.2) and cash<40:return 0
				if k==C.DEPOSIT and bank>32 and cash<30:return 0
				return 73 if k!=C.DEPOSIT else 60
		C.WITHDRAW,C.FLEX_WITHDRAW,C.SPLIT_WITHDRAW,C.CHECKOUT,C.FINANCING:
			if approach=="late" and t.round_number in [9,10,11,18,19,20] and cash>remaining_cost+12 and bank<25 and k==C.WITHDRAW and t.boss!=t.Guest.JUDGE:return 0
		C.LEAP:
			if aggressive and (cache<1 or cash>remaining_cost+10 or not has_out or bank>=10):return 32 if t.deal_in>0.4 else 0
		C.PLANNING:return 110 if bank+cache>2*cash+6 else 0
		C.SALARY:return 84 if tax<3 and t.round_number<21 else 0
		C.REDRAW: return 50 if t.hand.size()>2 and t.bullet_multiplier==1 else 0
		C.ENTHRALLED:return 100
		C.BULLET_TIME:return 120 if has_out and bank>=8 or t.hand.size()<=2 else 0
		C.UNEASE:return 99 if t.hand.size()==1 else 0
		C.MORTGAGE:return 71 if not t.kept.is_empty() and keep_value(t.kept[0])<80 else 0
		C.DEVIL:return 108 if t.hand.size()>=4 and (cash<17 or not has_out) else 46 if t.hand.size()>=2 else 0
		C.ADJOURN:return 48 if remaining_cost>5 and (t.round_number>=13 or t.pending<3) else 0
		C.LOAN:return 92 if bank>=10 or cash<maxf(10,remaining_cost+2) else 0
	return super.score(id)

func keep_value(id:int)->float:
	if experiment.begins_with("portfolio") and experiment!="portfolio-shop":
		var priority=keep_value_portfolio(id)
		if priority>=0:return priority
	if approach=="baseline":return super.keep_value(id)
	match t.card_type(id):
		C.SPLIT_WITHDRAW:return 155
		C.FRUIT:return 147 if t.round_number<19 else 84
		C.EQUILIBRIUM,C.DEVIL,C.FINANCING:return 140
		C.LEAP:return 91 if t.stage>=2 else 64
		C.PLANNING:return 110 if t.balance>20 else 54
		C.SEARCH:return 95 if t.balance>20 else 62
		C.ADJOURN:return 139 if t.stage>=2 else 87
	return super.keep_value(id)

func reward():
	if not shop_style:super.reward();return
	var owned=t.owned_card_types()
	var ids=owned.map(t.card_type)
	var order=[R.ADVANCE,R.EXTRA_PAGES,R.ON_PLAY,R.EXTRA_DRAW,R.BANK,R.SLOW_DRAIN,R.MULTIPLY,R.CARD_GAIN,R.DESTROY,R.RESERVE,R.FUSE]
	if C.EQUILIBRIUM in ids or C.FINANCING in ids or C.SPLIT_WITHDRAW in ids:
		order=[R.EXTRA_PAGES,R.ADVANCE,R.MULTIPLY,R.ON_PLAY,R.EXTRA_DRAW,R.SLOW_DRAIN,R.BANK,R.CARD_GAIN,R.DESTROY,R.RESERVE,R.FUSE]
	if approach in ["relic","sprint","bridge","vault","flow","meter","mature"]:
		if C.SPLIT_WITHDRAW in ids:
			order=[R.FUSE,R.EXTRA_PAGES,R.ADVANCE,R.MULTIPLY,R.ON_PLAY,R.EXTRA_DRAW,R.SLOW_DRAIN,R.BANK,R.CARD_GAIN,R.DESTROY,R.RESERVE]
		elif C.EQUILIBRIUM in ids:
			order=[R.MULTIPLY,R.EXTRA_PAGES,R.ADVANCE,R.ON_PLAY,R.EXTRA_DRAW,R.SLOW_DRAIN,R.FUSE,R.BANK,R.CARD_GAIN,R.DESTROY,R.RESERVE]
		else:
			order=[R.ADVANCE,R.EXTRA_PAGES,R.EXTRA_DRAW,R.ON_PLAY,R.MULTIPLY,R.SLOW_DRAIN,R.FUSE,R.BANK,R.CARD_GAIN,R.DESTROY,R.RESERVE]
	if experiment.begins_with("portfolio") and experiment!="portfolio-shop":
		if C.SPLIT_WITHDRAW in ids and C.LEAP in ids:
			order=[R.FUSE,R.EXTRA_PAGES,R.ADVANCE,R.ON_PLAY,R.MULTIPLY,R.EXTRA_DRAW,R.BANK,R.SLOW_DRAIN,R.CARD_GAIN,R.DESTROY,R.RESERVE]
		elif ids.count(C.FLEX_WITHDRAW)+ids.count(C.FINANCING)>=2 and (C.POCKET_WATCH in ids or C.FRUIT in ids):
			order=[R.EXTRA_PAGES,R.ADVANCE,R.BANK,R.ON_PLAY,R.EXTRA_DRAW,R.MULTIPLY,R.FUSE,R.SLOW_DRAIN,R.CARD_GAIN,R.DESTROY,R.RESERVE]
	if (experiment.begins_with("reserve-") and experiment!="reserve-shop") or experiment.begins_with("wallet") and experiment!="wallet-shop":
		if C.EQUILIBRIUM in ids:
			order=[R.MULTIPLY,R.ADVANCE,R.EXTRA_PAGES,R.CARD_GAIN,R.ON_PLAY,R.EXTRA_DRAW,R.SLOW_DRAIN,R.BANK,R.FUSE,R.DESTROY,R.RESERVE]
		elif C.FINANCING in ids or C.SPLIT_WITHDRAW in ids:
			order=[R.ADVANCE,R.EXTRA_PAGES,R.MULTIPLY,R.FUSE,R.ON_PLAY,R.EXTRA_DRAW,R.BANK,R.SLOW_DRAIN,R.CARD_GAIN,R.DESTROY,R.RESERVE]
	t.open_relic_reward()
	for r in order:
		if r not in t.relic_offers:continue
		t.chosen_relic=r
		for i in t.Relics.targets(r):
			var best=-1
			var high=-999.0
			for id in t.relic_deck():
				var k=t.card_type(id)
				var v=value(id)
				if r==R.FUSE and approach in ["relic","sprint","bridge","vault","flow","meter","mature"]:
					if i==0 and k==C.SPLIT_WITHDRAW:v=300
					if i==1 and k==C.LEAP:v=290
				elif r==R.MULTIPLY and k==C.LEAP:v=97
				elif r==R.DESTROY:v=200 if k==C.CURSE else 80 if k==C.DEPOSIT else -v
				elif r==R.EXTRA_PAGES:
					if k==C.SPLIT_WITHDRAW:v=250
					elif k in [C.FINANCING,C.EQUILIBRIUM,C.EXTRA_TIME,C.FLEX_WITHDRAW,C.LEAP]:v=155
					elif k==C.WITHDRAW:v=82
				elif r==R.MULTIPLY and k==C.LEAP:v=90
				if v>high:high=v;best=id
			t.relic_targets.append(best)
		log_events.append(t.Relics.DATA[r][0])
		t.claim_relic()
		return

func liquid_shop():
	if not shop_style:super.liquid_shop();return
	var taken=[]
	for buy in 3:
		var owned=t.owned_card_types()
		var ids=owned.map(t.card_type)
		var best=-1
		var high=-100.0
		for i in t.offers.size():
			var id:int=t.offers[i]
			if id<0:continue
			var k=t.card_type(id)
			var val=0.0
			match k:
				C.EQUILIBRIUM:val=43
				C.SPLIT_WITHDRAW:val=50 if k not in ids else 28
				C.FINANCING:val=46
				C.FLEX_WITHDRAW:val=28
				C.DEVIL:val=33
				C.CHECKOUT:val=31
				C.BULLET_TIME:val=31
				C.INSTALLMENT:val=32
				C.CAPITAL:val=23
				C.FRUIT:val=29 if k not in ids else 4
				C.POCKET_WATCH,C.SALARY:val=18
				C.LOAN:val=21
				C.EXTRA_TIME,C.INSURANCE,C.ENTHRALLED:val=21
				C.REBATE:val=19
				C.ADJOURN:val=37 if t.stage>=2 else 25
				C.SEARCH:val=27 if C.SPLIT_WITHDRAW in ids or C.FINANCING in ids else 16
				C.QUICK_DEPOSIT:val=18
				C.HANDOFF,C.TONY,C.INTEREST,C.PLANNING:val=15
			if approach in ["combo","frugal","rush","hybrid","relic","sprint","bridge","vault","flow","meter","mature"]:
				match k:
					C.FLEX_WITHDRAW:val=43 if ids.count(k)<3 else 29
					C.FINANCING:val=50
					C.POCKET_WATCH:val=25 if ids.count(k)<2 else 12
					C.SALARY:val=20 if ids.count(k)<2 else 8
					C.SEARCH:val=33 if ids.count(k)<3 and t.stage>=2 else 16
					C.CAPITAL:val=30 if C.FLEX_WITHDRAW in ids or C.FINANCING in ids else 19
					C.LOAN:val=11 if t.round_number<16 else 26
					C.TONY:val=23
					C.BULLET_TIME:val=38 if C.SPLIT_WITHDRAW in ids or C.EQUILIBRIUM in ids else 23
				if t.round_number>=19 and k in [C.SALARY,C.FRUIT,C.POCKET_WATCH,C.ENTHRALLED]:val-=9
			if approach in ["bridge","vault","flow","meter","mature"]:
				match k:
					C.INSTALLMENT:val=40 if t.remaining>=18 else 18
					C.EQUILIBRIUM:val=62
					C.BULLET_TIME:val=39 if t.balance>=10 and t.remaining>=18 else 17
					C.DEVIL:val=42
					C.ADJOURN:val=42 if t.stage>=2 else 28
					C.INSURANCE:val=26 if t.remaining<20 else 19
					C.MORTGAGE:val=23 if t.PERMANENT_CURSE in owned else 10
					C.FINANCING:val=62
					C.CHECKOUT:val=35
					C.FRUIT:val=34 if k not in ids and t.round_number<=13 else 9
					C.PLANNING:val=39 if t.balance+t.pending>30 else 18
			if approach=="sprint" and k in [C.ADJOURN,C.ENTHRALLED,C.SPLIT_WITHDRAW,C.FINANCING]:val+=8
			if val>0 and t.seconds_factor(id)>1:val+=13
			if experiment.begins_with("reserve-") or experiment.begins_with("wallet"):val=reserve_draft(id,ids,val)
			if experiment.begins_with("portfolio"):val=draft_value(id,ids,val)
			if val>high:high=val;best=i
		var threshold=t.skip_reward*0.85 if not buy else t.price*1.05
		if approach in ["combo","frugal","rush","hybrid","relic","sprint","bridge","vault","flow","meter","mature"]:
			var reserve=10 if t.stage==1 else 17
			if t.balance>=15:reserve-=4
			if buy and not experiment.begins_with("wallet") and t.balance<t.price+reserve:break
			threshold+=6 if approach=="combo" else 12 if approach=="frugal" else 2
			if t.round_number<=7 and t.remaining<18 and not buy:threshold+=8
		if approach=="liquid":threshold+=9
		if approach=="tempo":threshold-=7
		if t.remaining<12:threshold+=9
		if approach in ["hybrid","relic","sprint","bridge","vault","flow","meter","mature"] and not buy:
			if t.shop_visit<=2 and t.remaining<16:threshold+=10
			if t.round_number>=19 and high<45:threshold+=13
		if t.round_number>=19:threshold+=8
		if approach in ["bridge","vault","flow","meter","mature"]:
			var cash_after=t.remaining
			if buy and not experiment.begins_with("wallet") and cash_after< (15 if t.stage==1 else 25) and t.balance-t.price<15:break
			if t.round_number in [10,19] and not buy:
				threshold+=15 if approach in ["bridge","meter","mature"] else 25 if approach=="vault" else 6
			if not buy and t.remaining+t.balance*0.40<14:threshold+=15
		if approach in ["meter","mature"]:
			if t.round_number in [13,16] and not buy:threshold+=6
			if not buy and t.round_number==19:threshold+=7
			if buy and t.remaining-t.price<14+t.stage*2 and t.balance<20:break
			if approach=="mature" and t.round_number==4 and high<40 and t.remaining<24:threshold+=15
		if experiment.begins_with("portfolio") and t.stage==1 and buy==0 and t.remaining<17 and high<45:threshold+=12
		if experiment.begins_with("reserve-"):
			var runway=t.remaining+minf(16,t.balance*0.6)+minf(5,t.pending)
			if not buy and runway<t.round_duration*t.drain*1.8:threshold+=13
			if buy and t.remaining-t.price<(10 if t.stage==1 else 18):break
			if t.round_number==19 and high<55:threshold+=10
		if experiment.begins_with("wallet"):
			if buy:
				var keep_bank=10 if t.remaining<t.round_duration*t.drain+4 else 0
				if experiment=="wallet-spend":keep_bank=0
				if t.balance-t.price<keep_bank:break
				threshold=t.price*(0.95 if experiment=="wallet-save" else 0.7)+5
			elif t.remaining+t.balance*0.4<t.round_duration*t.drain+4:threshold+=8
		if best<0 or high<threshold or not t.can_buy_offer():break
		var target=t.PERMANENT_CURSE if t.PERMANENT_CURSE in owned else C.DEPOSIT if C.DEPOSIT in owned else -1
		if experiment.begins_with("portfolio") and t.PERMANENT_CURSE not in owned and ids.count(C.DEPOSIT)<=3 and C.WITHDRAW in owned and (C.FINANCING in ids or C.SPLIT_WITHDRAW in ids or ids.count(C.FLEX_WITHDRAW)>=2):target=C.WITHDRAW
		if (experiment.begins_with("reserve-") or experiment.begins_with("wallet")) and t.PERMANENT_CURSE not in owned and C.WITHDRAW in owned and ids.count(C.DEPOSIT)<=4 and (C.SPLIT_WITHDRAW in ids or ids.count(C.FLEX_WITHDRAW)>=2):target=C.WITHDRAW
		if target<0:break
		t.shop_click(t.offer_rect(best).get_center())
		var slot=0
		for id in t.definitions:
			if id==C.CURSE or id not in owned:continue
			if id==target:
				t.shop_click(t.replace_rect(slot).get_center())
				break
			slot+=1
		if t.shop_purchases.size()!=buy+1:break
		taken.append(t.definitions[t.bought_card].title)
	log_events.append("%d:%s"%[t.round_number-1,"+".join(taken) if taken else "跳过"])
	t.shop_click(t.EXIT_SHOP.get_center())

func draft_value(id:int,ids:Array,prior:float)->float:
	var k=t.card_type(id)
	var outlets=ids.count(C.FLEX_WITHDRAW)+ids.count(C.FINANCING)+2*ids.count(C.SPLIT_WITHDRAW)
	var sources=ids.count(C.FRUIT)+ids.count(C.POCKET_WATCH)+ids.count(C.SALARY)+ids.count(C.CAPITAL)
	var v=prior
	match k:
		C.FLEX_WITHDRAW,C.FINANCING,C.SPLIT_WITHDRAW:
			v+=16 if outlets==0 else 6 if outlets<=2 else -7
		C.POCKET_WATCH,C.FRUIT,C.SALARY:
			if outlets>0 and sources==0:v+=18
			elif sources>=2:v-=16
		C.INSTALLMENT:
			if outlets>0 and t.remaining>15:v+=13
		C.MORTGAGE:
			if ids.count(C.CURSE)>0 and outlets>0:v+=7
		C.TONY,C.SEARCH:
			if outlets>0 and sources>0:v+=8
		C.BULLET_TIME:
			if C.SPLIT_WITHDRAW in ids or C.EQUILIBRIUM in ids:v+=16
		C.CHECKOUT:
			if outlets==0:v+=5
		C.EQUILIBRIUM:v+=18
	if t.round_number==19 and k in [C.SALARY,C.FRUIT,C.CAPITAL]:v-=18
	return v

func tactical_priority(id:int)->float:
	var k=t.card_type(id)
	var left=t.deal_in*t.drain
	var cash=t.remaining
	var tax=t.scales_cost if t.boss==t.Guest.SCALES else 0
	if t.round_number==21 and cash>left+0.2:return 0
	var held=id in t.kept
	var cards=t.hand+t.kept
	var outlets=0
	for card in cards:
		if t.card_type(card) in [C.FLEX_WITHDRAW,C.FINANCING,C.CHECKOUT,C.SPLIT_WITHDRAW,C.WITHDRAW]:
			outlets+=1
	var can_wait=cash>minf(left,6*t.drain)+2
	match k:
		C.LEAP:
			# Wait for a payout only when cutting the round would actually lose it.
			if t.deal_in<5.6 and t.pending>0 and outlets>0 and t.balance<10 and cash>(10-t.balance)*0.5*t.drain+1 and t.deal_in>(10-t.balance)*0.5+0.2:return 0
			if t.deal_in>1 and t.boss==t.Guest.REAPER:return 94
		C.DEPOSIT,C.CAPITAL,C.HANDOFF,C.INSTALLMENT:
			var pay=t.time_cost(id)
			if t.round_number<=3 and experiment!="portfolio-bank":return -1
			if k==C.DEPOSIT and tax>=4 and C.REBATE not in cards:return 0
			if cash<=pay+tax+1:return 0
			if t.pending>=10 and cash<30:return 0
			if t.balance>=25 and outlets==0:return 0
			var wait=maxf(0,ceilf((10-t.balance)/2.0)-t.progress)
			if outlets>0 and cash>pay+wait*t.drain+tax+1 and t.deal_in>wait+0.3:
				return 83 if k!=C.DEPOSIT else 69
			if k==C.DEPOSIT and not can_wait:return 0
		C.SEARCH:
			if t.bullet_multiplier>1 or cash<=5+tax or t.hand.size()>=9:return 0
			if t.boss==t.Guest.REAPER and t.plays_this_round>=t.reaper_limit-1:return 0
			if t.balance>=10 and outlets==0:return 98
			if cash>left+11 and t.round_number>=10 and t.hand.size()<5:return 60
			if cash<left+1 and outlets==0 and t.hand.size()<4:return 60
			if t.balance<8 and t.pending<4 and cash<24:return 0
		C.WITHDRAW,C.FLEX_WITHDRAW,C.SPLIT_WITHDRAW:
			if C.FINANCING in cards and t.balance<20 and t.balance+2*t.pending>=20 and cash>(20-t.balance)*0.5*t.drain+1 and t.deal_in>(20-t.balance)*0.5+0.5:return 0
		C.BULLET_TIME:
			if t.bullet_multiplier==1 and t.hand.size()<=3 and (C.FINANCING in cards or C.SEARCH in cards) and cash>t.drain*2:return 20
			if t.balance>=10 and outlets>0:return 144
		C.ADJOURN:
			if cash>t.time_cost(id) and (t.round_number>=19 or tax>=2):return 77 if t.deal_in>2 else 0
		C.DEVIL:
			if t.hand.size()>=3 and (cash<18 or tax>=2 or t.boss==t.Guest.REAPER):return 132
		C.EQUILIBRIUM,C.EXTRA_TIME,C.ENTHRALLED:
			if t.round_number in [9,10,11,18,19,20] and cash>left+3 and (held or t.kept.is_empty()) and not t.hand.has(C.SEARCH):return 0
		C.INSURANCE:return 0
		C.SALARY:
			if t.round_number==21 or tax>=4:return 0
	return -1

func keep_value_portfolio(id:int)->float:
	match t.card_type(id):
		C.FINANCING:return 145 if t.balance+t.pending*2>=18 else 89
		C.SEARCH:return 122 if t.balance>=15 else 63
		C.WITHDRAW,C.CHECKOUT,C.FLEX_WITHDRAW:return 112 if t.balance+t.pending*2>=8 else 83
		C.EQUILIBRIUM:return 165
		C.INSURANCE:return 121 if t.remaining<18 else 80
		C.ADJOURN:return 150 if t.round_number>=17 else 86
		C.MORTGAGE:return 40
	return -1

func reserve_draft(id:int,ids:Array,prior:float)->float:
	var k=t.card_type(id)
	var draw_outs=ids.count(C.FINANCING)+ids.count(C.SPLIT_WITHDRAW)+ids.count(C.FLEX_WITHDRAW)
	if experiment.begins_with("wallet") and k==C.COPY and (C.FINANCING in ids or C.EQUILIBRIUM in ids or C.DEVIL in ids):return 48
	var income=ids.count(C.SALARY)+ids.count(C.FRUIT)+ids.count(C.POCKET_WATCH)
	match k:
		C.FLEX_WITHDRAW:return (55 if draw_outs<2 else 40)+6*(t.seconds_factor(id)-1)
		C.FINANCING:return 67 if t.stage==1 or t.balance>=12 else 54
		C.SPLIT_WITHDRAW:return 67 if k not in ids else 38
		C.EQUILIBRIUM:return 80
		C.LOAN:return 10 if t.stage==1 else 20
		C.ENTHRALLED:return 28 if t.round_number<=7 or t.round_number>=16 else 19
		C.INSTALLMENT:return 38 if draw_outs>0 and t.remaining>15 else 18
		C.FRUIT:return 46 if income==0 and t.round_number<=13 else 17
		C.SALARY,C.POCKET_WATCH:
			return (32 if income==0 and draw_outs>0 else 21 if income==0 else 12)*t.seconds_factor(id)
		C.DEVIL:return 55 if draw_outs>0 or C.SEARCH in ids else 32
		C.BULLET_TIME:return 47 if C.EQUILIBRIUM in ids or C.SPLIT_WITHDRAW in ids else 19
		C.INSURANCE:return 22 if t.stage==1 else 10
	return prior

func reserve_score(id:int)->float:
	var k=t.card_type(id)
	var left=t.deal_in*t.drain
	var cash=t.remaining
	var bank=t.balance
	var cache=t.pending
	var aggressive_reserve=experiment=="reserve-dry"
	if t.round_number==21 and cash>left+0.1:return 0
	if t.round_number<=3:return -1
	if experiment.begins_with("wallet"):
		var pre_shop=t.shop_follows() and t.round_number<19
		if pre_shop and k in [C.WITHDRAW,C.LOAN] and cash>left+8 and t.balance<=20 and t.boss!=t.Guest.JUDGE:return 0
		if k==C.DEVIL and (t.hand.size()<3 and cash>left+3 or id in t.kept and t.hand.size()<2 and cash>7):return 0
		if k==C.BULLET_TIME and C.SPLIT_WITHDRAW in t.hand+t.kept and bank>=10:return 148
		if t.inscription_count(id)>0 and t.inscription_relic==R.EXTRA_PAGES and cash>t.time_cost(id)+6 and t.hand.size()<6 and t.bullet_multiplier==1:return 105
		if k==C.UNEASE and ((id in t.kept and t.hand.is_empty()) or t.hand==[id]):return 120
		if k==C.COPY and not t.kept.is_empty() and id not in t.kept:
			if t.card_type(t.kept[0]) in [C.FINANCING,C.EQUILIBRIUM,C.CHECKOUT,C.EXTRA_TIME,C.DEVIL]:return 135
	var guard=t.round_number in [9,10,11,18,19,20]
	var can_save=t.kept.is_empty() or keep_value(t.kept[0])<110 or id in t.kept
	if guard and can_save and cash>left+4 and k in [C.EQUILIBRIUM,C.EXTRA_TIME,C.ENTHRALLED]:return 0
	if k==C.DEPOSIT:
		var stock=bank+cache*2
		var enough=16 if aggressive_reserve else 22
		if cash<32 and stock>=enough:return 0
		if cash>12 and stock<8 and t.deal_in>=4 and t.boss!=t.Guest.SCALES:return 77
		if t.round_number==21 and t.deal_in<5:return 0
	if k==C.SEARCH and bank>=12 and cash>6 and t.hand.size()<=4 and t.bullet_multiplier==1:return 96
	if k==C.DEVIL and t.hand.size()>=3 and cash<10:return 134
	if k==C.LEAP and t.boss==t.Guest.SCALES and t.deal_in>4 and t.remaining<7:return 112
	if k==C.WITHDRAW and guard and can_save and cash>left+6 and bank<=20 and t.boss!=t.Guest.JUDGE:return 0
	return -1

func act():
	if (not experiment.begins_with("reserve-") and not experiment.begins_with("wallet")) or experiment in ["reserve-shop","wallet-shop"] or t.round_number<=3:
		super.act()
		return
	var last_moment=t.deal_in<1.6 or (C.LEAP in t.hand and t.deal_in<=5.3)
	var before_levy=t.round_number in [9,10,11,18,19,20]
	var keep=-1
	for i in t.hand.size():
		var k=t.card_type(t.hand[i])
		if k==C.FRUIT and (last_moment or t.kept.is_empty()):
			keep=i
			break
		if before_levy and t.remaining>t.deal_in*t.drain+5 and k==C.EQUILIBRIUM and t.kept.is_empty():
			keep=i
			break
	if keep>=0 and (t.kept.is_empty() or t.card_type(t.kept[0]) not in [C.FRUIT,C.EQUILIBRIUM] and last_moment):
		t.keep_card(keep,0)
		return
	super.act()
