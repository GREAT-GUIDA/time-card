extends SceneTree

func _initialize():
	run.call_deferred()

func run():
	var table = load("res://table.tscn").instantiate()
	root.add_child(table)
	table.set_process(false)
	table.state = "play"
	var card = table.Card
	table.remaining = 50
	table.kept = [card.BULLET_TIME]
	table.hand = [card.MERCY, card.MERCY, card.BULLET_TIME, card.COPY, card.EXTRA_TIME]
	for i in 5:
		table.play_card(0)
	assert(is_equal_approx(table.remaining,72.0)) # 50 + 5 × 1.10 × 2 × 2
	table.draw_cards(4)
	assert(table.hand.is_empty())
	table.end_round()
	assert(table.hand.size()==4 and table.bullet_multiplier==1.0 and table.mercy_stacks==2)

	table.reset()
	table.state = "play"
	table.visitor = table.Guest.SCALES
	table.round_number = 10
	table.hand = [card.BULLET_TIME]
	assert(table.reason(card.BULLET_TIME).is_empty() and table.bullet_multiplier==1.0)
	table.play_card(0)
	assert(table.bullet_multiplier==2.0)

	table.reset()
	table.state = "play"
	table.kept = [card.ADJOURN]
	table.hand = [card.SEVERITY]
	table.play_card(0)
	table.retrieve_kept()
	var before = table.remaining
	table.play_card(0)
	assert(table.round_number==2 and is_equal_approx(table.remaining,before-4.0))
	print("PASS: stacked card effects")
	quit()
