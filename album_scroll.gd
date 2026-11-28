extends ScrollContainer

const WHEEL_STEP := 76.0
const EASE_SECONDS := 0.22

var motion: Tween
var destination := 0.0

func _input(event):
	if not is_visible_in_tree(): return
	if event is InputEventPanGesture or event is InputEventScreenTouch:
		stop_motion()
		return
	if not event is InputEventMouseButton or not event.pressed: return
	if event.button_index==MOUSE_BUTTON_LEFT:
		stop_motion()
		return
	if event.button_index not in [MOUSE_BUTTON_WHEEL_UP,MOUSE_BUTTON_WHEEL_DOWN]: return
	if not Rect2(Vector2.ZERO,size).has_point(make_input_local(event).position): return
	var bar := get_v_scroll_bar()
	var direction := 1 if event.button_index==MOUSE_BUTTON_WHEEL_DOWN else -1
	var continuing := motion and motion.is_running() and signf(destination-bar.value)==direction
	var start := destination if continuing else bar.value
	stop_motion()
	destination = clampf(start+direction*WHEEL_STEP*event.factor,bar.min_value,bar.max_value-bar.page)
	if not is_equal_approx(bar.value,destination):
		motion = create_tween().set_trans(Tween.TRANS_CUBIC).set_ease(Tween.EASE_OUT)
		motion.tween_property(bar,"value",destination,EASE_SECONDS)
	get_viewport().set_input_as_handled()

func stop_motion():
	if motion:
		motion.kill()
		motion = null
