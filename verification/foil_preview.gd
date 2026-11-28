extends SceneTree

var table
const STYLES := ["斜向棋盘格","圆角多边形"]

func _initialize():
	call_deferred("open_preview")

func open_preview():
	root.size = Vector2i(1120,698)
	root.title = "闪卡预览 · 1 斜向棋盘格   2 圆角多边形"
	table = load("res://table.tscn").instantiate()
	root.add_child(table)
	table.reset()
	table.set_process(false)
	table.set_process_input(false)
	table.state = "play"
	table.opening_left = 0
	table.hand = [table.Card.WITHDRAW,table.Card.WITHDRAW+table.DOUBLE_SECONDS,table.Card.WITHDRAW+2*table.DOUBLE_SECONDS]
	table.balance = 80
	table.lift.assign([0.0,0.0,0.0])
	table.slide_from.clear()

func _process(delta):
	if is_instance_valid(table):
		for i in STYLES.size():
			if Input.is_key_pressed(KEY_1+i):
				table.foil_style = i
				root.title = "闪卡预览 · %s   |   1 斜向棋盘格   2 圆角多边形" % STYLES[i]
		var mouse = table.get_local_mouse_position()
		table.hover = -1
		for i in table.hand.size():
			var over = table.displayed_card_rect(i).has_point(mouse)
			if over: table.hover = i
			table.lift[i] = move_toward(table.lift[i],1.0 if over else 0.0,delta*8)
		table.queue_redraw()
	return false
