extends CanvasLayer

var lens := ShaderMaterial.new()

func _ready():
	# Sample the finished frame, including the night palette and the visitor border.
	layer = 101
	var capture := BackBufferCopy.new()
	capture.copy_mode = BackBufferCopy.COPY_MODE_VIEWPORT
	add_child(capture)
	var glass := ColorRect.new()
	glass.mouse_filter = Control.MOUSE_FILTER_IGNORE
	lens.shader = preload("res://edge_lens.gdshader")
	glass.material = lens
	add_child(glass)
	glass.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	hide()

func set_amount(amount: float, speed_filter: float):
	visible = maxf(amount,absf(speed_filter))>0.002
	if visible:
		lens.set_shader_parameter("amount",amount)
		lens.set_shader_parameter("speed_filter",speed_filter)
