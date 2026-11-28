extends "res://verification/bank_death_search.gd"

func _initialize():
    run.call_deferred()

func run():
    var source = Tape.read(Tape.DIR + "1795788146492-1024179.run")
    var initial: Dictionary = source.initial.duplicate(true)
    initial["split_withdraw_seconds"] = 10
    var player=load("res://record_player.gd").new()
    root.add_child(player)
    player.initial=initial
    player.events=source.actions
    player.setup_board(false)
    var board=player.board
    player.run_actions(30000,false)
    if board.state=="over":
        printerr("branch died before search at round ",board.round_number)
        quit(1)
        return
    t=board
    t.replaying=true
    branch=1
    pivot=22
    print("BRANCH_START round=",t.round_number," remaining=",t.remaining," bank=",t.balance," cache=",t.pending)
    await solve_final()
    print("BRANCH_RESULT won=",t.won," round=",t.round_number," state=",t.state," remaining=",t.remaining)
    quit(0 if t.won else 1)
