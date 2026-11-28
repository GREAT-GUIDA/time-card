extends SceneTree

const Tape := preload("res://run_record.gd")
const Fields := preload("res://run_checkpoint.gd").FIELDS

func _initialize():
	verify.call_deferred()

func verify():
	var board = load("res://table.tscn").instantiate()
	board.replaying=true
	board.recorder=Tape.new()
	root.add_child(board)
	board.hard_mode=true
	board.card_rng.seed=71623
	board.reset()
	board.remaining=1000
	board.resume_game()
	board.set_process(false)
	board.keep_card(0)
	board.retrieve_kept(0)
	board.play_card(board.hand.find(board.Card.DEPOSIT))
	while board.state!="shop":
		board.manual_speed=0.2 if board.round_number==2 else 2.0
		board._process(0.05)
	while board.shop_enter_left>0: board._process(0.05)
	board.shop_click(board.displayed_offer(1).get_center())
	board.shop_click(board.replace_rect(0).get_center())
	board.undo_purchase()
	board.shop_click(board.displayed_offer(0).get_center())
	board.shop_click(board.replace_rect(0).get_center())
	board.shop_click(board.EXIT_SHOP.get_center())
	while board.state!="relic":
		if board.state=="shop" and board.shop_enter_left<=0:
			board.shop_click(board.EXIT_SHOP.get_center())
		if board.state=="over":
			printerr("Test did not reach the relic reward")
			quit(1)
			return
		board._process(0.1)
	board.relic_click(board.relic_card_rect(0).get_center())
	while board.state=="relic":
		if board.relic_targets.size()<board.Relics.targets(board.chosen_relic):
			board.relic_click(board.relic_item_rect(0).get_center())
		else:
			board.relic_click(Vector2(820,569))
	for i in 30: board._process(0.05)
	var tape=bytes_to_var(var_to_bytes(board.recorder.snapshot()))
	var summary={"duration":tape.tick*Tape.STEP,"partial":false,"result":"abandoned"}
	for speed in [0.2,1.0,2.0]:
		var player=load("res://record_player.gd").new()
		root.add_child(player)
		player.setup(tape,summary,board.font,board.font,false)
		player.set_speed(speed)
		while player.playing: player.advance(0.079)
		var finish_clock: float=player.clock
		var ten_back: float=maxf(0.0,finish_clock-10)
		player.seek_by(-10)
		if player.playing or not is_equal_approx(player.clock,ten_back) or player.playback_speed!=speed:
			printerr("Backward seek changed pause, speed or position")
			quit(1)
			return
		player.seek_by(10)
		player.seek_by(-finish_clock-10)
		player.playing=true
		player.seek_by(10)
		if not player.playing or player.playback_speed!=speed:
			printerr("Forward seek interrupted playback")
			quit(1)
			return
		player.seek_by(finish_clock)
		for field in Fields+["state"]:
			if player.board.get(field)!=board.get(field):
				printerr("Replay mismatch at ",speed," / ",field)
				quit(1)
				return
		if player.board.card_rng.state!=board.card_rng.state or player.cursor!=tape.actions.size():
			printerr("Replay RNG or action count mismatch")
			quit(1)
			return
		player.queue_free()
		await process_frame
	print("Replay matched all fields and RNG at three speeds, actions=",tape.actions.size())
	board.queue_free()
	await process_frame
	quit()
