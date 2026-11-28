extends SubViewport

func _ready():
	size = Vector2i(640,200)
	transparent_bg = true
	render_target_update_mode = SubViewport.UPDATE_WHEN_VISIBLE
	var film := ColorRect.new()
	var material_foil := ShaderMaterial.new()
	material_foil.shader = preload("res://card_foil.gdshader")
	film.material = material_foil
	film.size = size
	add_child(film)

func draw_print(surface: Node2D, rect: Rect2, accent: Color, factor: int, hovered: bool, foil_style := 0, shop := false):
	var art := rect
	if shop:
		art = Rect2(rect.end-Vector2(rect.size.x*0.30,40),Vector2(rect.size.x*0.30,40))
	if foil_style==0:
		var tint := Color.from_hsv(fposmod(accent.h+0.035,1.0),accent.s*0.72,minf(1.0,accent.v+0.13))
		var light := accent.lerp(tint,0.36 if factor<4 else 0.48)
		surface.draw_rect(art,accent)
		surface.draw_texture_rect_region(get_texture(),art,Rect2(8,0,304,200),light)
		return
	var tilt := 0.0
	if hovered:
		tilt = clampf((surface.get_local_mouse_position().x-rect.get_center().x)/rect.size.x,-0.5,0.5)
	var region := Rect2(foil_style*320+8+tilt*12,0,304,200)
	var opacity := (0.78 if factor<4 else 1.0)*(1.0 if hovered else 0.87)
	surface.draw_texture_rect_region(get_texture(),art,region,Color(1,1,1,opacity))
