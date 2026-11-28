extends "res://verification/bank_capacity_driver.gd"

const CORE := [C.DEPOSIT, C.WITHDRAW, C.SEARCH, C.EXTRA_TIME, C.CHECKOUT, C.SPLIT_WITHDRAW, C.FINANCING, C.QUICK_DEPOSIT, C.ACCELERATE, C.UNEASE]
const TRANSITION := [C.DEPOSIT, C.WITHDRAW, C.SEARCH, C.EXTRA_TIME, C.JUMP, C.CHECKOUT, C.INSTALLMENT, C.SPLIT_WITHDRAW, C.FLEX_WITHDRAW, C.FINANCING]

func draft(id:int)->float:
    var k=t.card_type(id)
    var factor=t.seconds_factor(id)
    var v=super.draft(id)
    if k in TRANSITION:
        v=maxf(v,82.0)
    if factor>1 and k in CORE:
        var maturity=0.0
        if t.stage>=3:maturity=28.0
        elif t.stage>=2:maturity=8.0
        var engine=t.owned_card_types().map(t.card_type)
        var ready=(C.SPLIT_WITHDRAW in engine or C.FINANCING in engine) and (C.QUICK_DEPOSIT in engine or C.ACCELERATE in engine)
        v=115.0+maturity+(35.0 if ready else -20.0)+22.0*log(float(factor))/log(2.0)
    if t.stage<=2 and k in [C.CAPITAL,C.ADJOURN,C.COPY]:v-=20
    return v

func buy():
    var best=-1
    var weight=-INF
    for i in t.offers.size():
        if t.offers[i]<0:continue
        var w=draft(t.offers[i])
        if w>weight:
            weight=w
            best=i
    var owned=t.owned_card_types()
    var target=-1
    var worst=INF
    var slot=0
    for id in t.definitions:
        if id==C.CURSE or id not in owned:continue
        var w=draft(id)
        if w<worst:
            worst=w
            target=slot
        slot+=1
    var need=48.0+minf(24,t.skip_reward*0.25)
    if t.price>0:need+=maxf(5,t.price*0.25)
    if best<0 or target<0 or weight<need or weight<=worst+3:
        t.shop_click(t.EXIT_SHOP.get_center())
        return
    var picked=t.offers[best]
    t.shop_click(t.displayed_offer(best).get_center())
    t.shop_click(t.replace_rect(target).get_center())
    if t.selected>=0:t.shop_click(t.EXIT_SHOP.get_center())
    else:history.append([t.round_number,t.definitions[picked].title,t.seconds_factor(picked)])

func priority(id:int,held:bool)->float:
    var k=t.card_type(id)
    var factor=t.seconds_factor(id)
    if k==C.UNEASE:
        if not held and t.hand.size()==1:return 240
        if held and t.hand.is_empty():return 250
        return 0
    if factor>1 and k in CORE:
        if t.stage<=2 and t.remaining>t.deal_in*t.drain+8:return 0
        return 180+20*log(float(factor))/log(2.0)
    if k==C.SPLIT_WITHDRAW and not held and t.kept.is_empty() and t.hand.size()>=3:return 190
    return super.priority(id,held)
