extends SceneTree

func _initialize():
    run.call_deferred()

func run():
    var t=load("res://table.tscn").instantiate()
    root.add_child(t)
    t.set_process(false)
    t.reset()
    t.hand=[t.Card.SEARCH,t.Card.CURSE]
    t.balance=0
    t.remaining=6
    var before=t.remaining
    var ok=t.time_blocked_hand_count()==0
    t.remaining=4
    ok=ok and t.time_blocked_hand_count()==2
    t.resolve_card_effect(t.Card.UNSUBSCRIBE,t.Card.UNSUBSCRIBE,false,true)
    ok=ok and is_equal_approx(t.remaining,14)
    print("after ",t.remaining," expected=14")
    t.hand=[t.Card.WITHDRAW,t.Card.SPLIT_WITHDRAW]
    t.balance=0
    t.remaining=20
    ok=ok and t.time_blocked_hand_count()==0
    print("second count=",t.time_blocked_hand_count())
    print("unsubscribe time-only check: ",ok)
    quit(0 if ok else 1)
