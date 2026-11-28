extends RefCounted

enum { DENIAL, ANGER, BARGAIN, SORROW, ACCEPT }
const NAMES := ["否认","愤怒","协商","抑郁","接纳"]
const RULES := ["你打出的牌会被永久移除。","回合结束时，失去50%剩余时间。","银行不再处理缓存。","所有抽牌效果永久减 1。","你无法再获得时间。"]
const COLORS := [Color("#745c90"),Color("#ae5041"),Color("#9b7635"),Color("#456487"),Color("#427768")]
const EPITAPH := "故事的最后，时间追上了你。"

static func glyph(canvas: Node2D, c: Vector2, phase: int, ink: Color):
	match phase:
		DENIAL:
			for side in [-1,1]:
				var x := float(side)
				canvas.draw_polyline(PackedVector2Array([c+Vector2(2*x,-14),c+Vector2(13*x,-12),c+Vector2(13*x,12),c+Vector2(3*x,14),c+Vector2(6*x,2),c+Vector2(x,-1),c+Vector2(2*x,-14)]),ink,1.8,true)
		ANGER:
			canvas.draw_colored_polygon(PackedVector2Array([c+Vector2(6,-17),c+Vector2(-12,2),c+Vector2(-2,2),c+Vector2(-6,17),c+Vector2(13,-4),c+Vector2(3,-4)]),ink)
		BARGAIN:
			for side in [-1,1]:
				canvas.draw_arc(c+Vector2(6*side,0),9,-PI,PI,36,ink,2,true)
		SORROW:
			for i in 3:
				canvas.draw_line(c+Vector2(-11+10*i,-12+i*2),c+Vector2(-15+10*i,8+i*2),ink,2,true)
		ACCEPT:
			canvas.draw_arc(c,11,PI,TAU,32,ink,2,true)
			canvas.draw_line(c+Vector2(-16,3),c+Vector2(16,3),ink,2,true)
