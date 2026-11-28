extends SceneTree

const Tape := preload("res://run_record.gd")
const Catalog := preload("res://card_catalog.gd")

func _initialize():
    run.call_deferred()

func run():
    var source_id := "1795788146492-1024179"
    var source: Variant = Tape.read(Tape.DIR + source_id + ".run")
    if source == null:
        printerr("source replay missing")
        quit(1)
        return
    var initial: Dictionary = source.initial.duplicate(true)
    initial["split_withdraw_seconds"] = 10

    var player = load("res://record_player.gd").new()
    root.add_child(player)
    player.initial = initial
    player.events = source.actions
    player.setup_board(false)
    var board = player.board
    player.run_actions(source.ticks, false)
    if not board.won:
        printerr("current-rule replay failed at round ", board.round_number)
        quit(1)
        return

    var id := "%d-%d" % [int(Time.get_unix_time_from_system() * 1000), Time.get_ticks_usec()]
    var run_data := {"format": Tape.FORMAT, "initial": initial, "actions": source.actions, "ticks": source.ticks, "entries": board.deck_entries(board.pre_removal_deck if not board.pre_removal_deck.is_empty() else board.current_deck_counts()), "relics": board.owned_relics, "advance": board.claimed_advance}
    var info := {"id": id, "date": Time.get_datetime_string_from_system(false, true), "hard": true, "stage": board.stage, "round": board.round_number, "result": "victory", "elapsed": board.elapsed, "duration": source.ticks * Tape.STEP, "plays": {}, "picks": {}, "partial": false, "remaining": board.remaining}
    DirAccess.make_dir_recursive_absolute(Tape.DIR)
    if not Tape.store(Tape.DIR + id + ".run", run_data) or not Tape.store(Tape.DIR + id + ".info", info):
        printerr("could not save replay")
        quit(1)
        return
    print("INSTALLED_CURRENT ", id, " round=", board.round_number, " remaining=", board.remaining)
    quit(0)
