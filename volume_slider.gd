extends HSlider



func _ready():
	mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND
	for key in ["slider","grabber_area","grabber_area_highlight"]:
		add_theme_stylebox_override(key,StyleBoxEmpty.new())
	for key in ["grabber","grabber_highlight","grabber_disabled"]:
		add_theme_icon_override(key,ImageTexture.create_from_image(Image.create_empty(1,1,false,Image.FORMAT_RGBA8)))
	value_changed.connect(func(_v): queue_redraw())
	focus_entered.connect(queue_redraw)
	focus_exited.connect(queue_redraw)

func _draw():
	var width := size.x-16
	var y := floorf(size.y/2)
	var x := 8+ratio*width
	draw_rect(Rect2(8,y-2,width,4),Color("#c0c8ba"))
	if x>8: draw_rect(Rect2(8,y-2,x-8,4),Color("#215f4f"))
	for i in 11:
		var tick := 8+width*i/10
		draw_line(Vector2(tick,y+6),Vector2(tick,y+9),Color("#a4b09e"))
	draw_rect(Rect2(x-5,y-9,10,17),Color("#215f4f"))
	if has_focus(): draw_rect(Rect2(x-8,y-12,16,23),Color("#73977a"),false,1)
