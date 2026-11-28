extends RefCounted

const L := preload("res://interface_text.gd")
const Card := preload("res://card_catalog.gd").Id
const Tier := preload("res://card_catalog.gd").Tier
const INK := Color("#232c31")
const ICON_ATLAS := preload("res://card_icons.svg")
const ICON_CELL := 64
const ICON_COLUMNS := 8
const CORAL := Color("#ab392a")
const MINT := Color("#176650")
const INSCRIPTION_INK := Color("#166244")
const HOVER_LIFT := 15.0

static func base_seconds(id: int, split_withdraw_seconds := 10, loan_seconds := 15) -> float:
	match id:
		Card.LOAN: return loan_seconds
		Card.HANDOFF, Card.INSURANCE, Card.ENTHRALLED: return 10
		Card.ADV_DEPOSIT: return 10
		Card.ADV_WITHDRAW, Card.FINANCING, Card.IPO: return 20
		Card.LIGHTSPEED, Card.JUMP: return 10
		Card.SPLIT_WITHDRAW: return split_withdraw_seconds
		Card.DEPOSIT, Card.DEATH_KNELL, Card.UNSUBSCRIBE: return 5
		Card.WITHDRAW, Card.NEUTRALIZE, Card.POCKET_WATCH, Card.INSTALLMENT: return 10
		Card.LOVE, Card.SEARCH, Card.EXTRA_TIME, Card.CURSE: return 5
		Card.CAPITAL: return 15
		Card.FLEX_WITHDRAW: return 5
		Card.INGENUITY: return 15
		Card.UNEASE: return 5
		Card.FRUIT: return 10
		Card.CHECKOUT: return 10
		Card.QUICK_DEPOSIT, Card.LEAP: return 5
	return 0

static func art(surface: Node2D,font: Font,r: Rect2,id: int,definition: Dictionary,tag: String,active: bool,blocked: bool,highlight: bool,antialias: bool,fraction: float, print_art := Callable()) -> Vector2:
	var accent: Color = definition.color
	var face_ink := Color("#687071") if blocked else INK
	var outline := (CORAL if blocked else MINT) if active else INK
	var c := frame(surface,font,r,accent,tag,face_ink,outline,3 if active else 1,highlight,antialias,print_art)
	var radius := minf(25,(r.size.x-12)*0.32)
	if id not in [Card.REDRAW, Card.JACKPOT, Card.MORTGAGE]:
		var ring_color := INK
		surface.draw_arc(c,radius+4,0,TAU,60,accent.darkened(0.22),2,true)
		if fraction>0:
			surface.draw_arc(c,radius+4,-PI/2,-PI/2+TAU*minf(1,fraction),60,ring_color,3,true)
	draw_icon(surface,c,radius,definition.icon,accent)
	draw_corner_mark(surface,r.position+Vector2(r.size.x-17,95),id,definition,active)
	if id==Card.CURSE:
		var crack_ink := Color(INK,0.09)
		surface.draw_polyline(PackedVector2Array([r.position+Vector2(20,7),r.position+Vector2(25,16),r.position+Vector2(22,24)]),crack_ink,1,true)
	return c

static func draw_corner_mark(surface: CanvasItem, c: Vector2, id: int, definition: Dictionary, active: bool):
	if id in preload("res://card_catalog.gd").CURSE_MARKED:
		draw_curse_mark(surface,c,4.5,Color(INK,0.70 if active else 0.42))
		return
	if id==Card.SEARCH or definition.get("tier",Tier.BASIC)!=Tier.C: return
	var points := PackedVector2Array([c+Vector2(0,-4.5),c+Vector2(3.5,0),c+Vector2(0,4.5),c+Vector2(-3.5,0),c+Vector2(0,-4.5)])
	surface.draw_polyline(points,Color(INK,0.78 if active else 0.56),1.5,true)

static func draw_curse_mark(surface: CanvasItem, center: Vector2, radius: float, color: Color):
	var extent := radius*0.72
	surface.draw_line(center-Vector2(extent,extent),center+Vector2(extent,extent),color,1.6,true)
	surface.draw_line(center+Vector2(extent,-extent),center+Vector2(-extent,extent),color,1.6,true)

static func draw_icon(surface: CanvasItem,center: Vector2,radius: float,cell: int,color: Color):
	var source := Rect2((cell%ICON_COLUMNS)*ICON_CELL,floori(float(cell)/ICON_COLUMNS)*ICON_CELL,ICON_CELL,ICON_CELL)
	var side := radius*1.40
	surface.draw_texture_rect_region(ICON_ATLAS,Rect2(center-Vector2.ONE*side/2,Vector2.ONE*side),source,color)

static func frame(surface: Node2D,font: Font,r: Rect2,accent: Color,tag: String,face_ink: Color,outline: Color,stroke: int,highlight := false, antialias := false, print_art := Callable()) -> Vector2:
	var p := r.position
	if not highlight:
		surface.draw_rect(Rect2(p+Vector2(2,3),r.size),Color("#d2d2c6"))
	surface.draw_rect(r,Color("#fffdf5"))
	surface.draw_rect(r,outline,false,stroke,antialias)
	var art := Rect2(p+Vector2(6,6),Vector2(r.size.x-12,101))
	surface.draw_rect(art,accent)
	if print_art.is_valid(): print_art.call(surface,art)
	surface.draw_string(font,p+Vector2(11,25),L.t(tag),HORIZONTAL_ALIGNMENT_LEFT,-1,13,face_ink)
	var c := art.get_center()+Vector2(0,6)
	var radius := minf(25,art.size.x*0.32)
	surface.draw_circle(c,radius,INK,true,-1,true)
	return c

# Keep Chinese clauses together when they fit. Spaces within quantities are typographic.
static var quantity := RegEx.create_from_string(r"([0-9]+) (秒|张|倍|次|回合)")
static func wrap_description(text: String,font: Font,width: float,font_size: int) -> String:
	if L.english: return text
	text = quantity.sub(text,"$1\u00a0$2",true)
	var lines := PackedStringArray()
	for block in text.split("\n"):
		var line := ""
		# The condition and payout on Interest also form separate phrases.
		var phrases := block.replace("存款免费存入","存款\u200b免费存入").replace("，","，\u200b").split("\u200b",false)
		for clause in phrases:
			if not line.is_empty() and font.get_string_size(line+clause,HORIZONTAL_ALIGNMENT_LEFT,-1,font_size).x>width:
				lines.append(line)
				line = ""
			line += clause
		lines.append(line)
	return "\n".join(lines)

static var digits := RegEx.create_from_string(r"\d+")

static func draw_changed_numbers(surface: Node2D, paragraph: TextParagraph, wrapped: String, original: String, origin: Vector2, ink := INSCRIPTION_INK):
	var current := digits.search_all(wrapped)
	var initial := digits.search_all(original)
	if current.size()!=initial.size(): return
	var server := TextServerManager.get_primary_interface()
	var top := origin.y
	for line in paragraph.get_line_count():
		var rid := paragraph.get_line_rid(line)
		var bounds := paragraph.get_line_range(line)
		var baseline := Vector2(origin.x,top+paragraph.get_line_ascent(line))
		for i in current.size():
			var number := current[i]
			if number.get_string()==initial[i].get_string() or number.get_end()<=bounds.x or number.get_start()>=bounds.y: continue
			for span in server.shaped_text_get_selection(rid,number.get_start(),number.get_end()):
				server.shaped_text_draw(rid,surface.get_canvas_item(),baseline,span.x,span.y,ink)
		top += paragraph.get_line_size(line).y+paragraph.line_spacing

static func draw_inactive_effects(surface: Node2D,paragraph: TextParagraph,text: String,wrapped: String,ranges: Array,origin: Vector2):
	# Clause wrapping inserts newlines and substitutes nonbreaking spaces. Map
	# source boundaries to the shaped paragraph before selecting individual lines.
	var positions := PackedInt32Array()
	var index := 0
	for i in text.length():
		while wrapped[index]=="\n" and text[i]!="\n": index += 1
		positions.append(index)
		index += 1
	positions.append(index)
	var server := TextServerManager.get_primary_interface()
	var top := origin.y
	for line in paragraph.get_line_count():
		var rid := paragraph.get_line_rid(line)
		var bounds := paragraph.get_line_range(line)
		var ascent := paragraph.get_line_ascent(line)
		var height := paragraph.get_line_size(line).y
		for region: Vector2i in ranges:
			var first := maxi(bounds.x,positions[region.x])
			var last := mini(bounds.y,positions[region.y])
			if first>=last: continue
			for span in server.shaped_text_get_selection(rid,first,last):
				var rect := Rect2(origin.x+span.x,top,span.y-span.x,height)
				surface.draw_rect(rect,Color("#fffdf57a"))
				var start := rect.position+Vector2(0,ascent*0.64)
				surface.draw_line(start,start+Vector2(rect.size.x,0),Color("#838985"),1,true)
		top += height+paragraph.line_spacing

static func body(surface: Node2D,font: Font,r: Rect2,title: String,description: String,ink: Color,extra := "",original := "",enhanced := false,inactive := []):
	var p := r.position
	title = L.t(title)
	description = L.t(description)
	extra = L.t(extra)
	var title_size := clampi(int(r.size.x/4.8),14,27)
	var title_ink := INSCRIPTION_INK if enhanced else ink
	var title_width := maxf(1,r.size.x-12)
	if L.english and r.size.x<120 and font.get_string_size(title,HORIZONTAL_ALIGNMENT_LEFT,-1,title_size).x>title_width:
		var heading := TextParagraph.new()
		heading.width = title_width
		heading.break_flags = TextServer.BREAK_MANDATORY | TextServer.BREAK_WORD_BOUND
		for px in range(title_size,0,-1):
			heading.clear()
			heading.add_string(title,font,px,"en")
			if heading.get_size().y<=36 and heading.get_size().x<=title_width: break
		heading.draw(surface.get_canvas_item(),p+Vector2(6,147-heading.get_size().y),title_ink)
	else:
		while title_size>1 and font.get_string_size(title,HORIZONTAL_ALIGNMENT_LEFT,-1,title_size).x>r.size.x-14:
			title_size-=1
		surface.draw_string(font,p+Vector2(9,144),title,HORIZONTAL_ALIGNMENT_LEFT,-1,title_size,title_ink)
	var inset := minf(9, r.size.x * 0.08)
	var width := maxf(1, r.size.x - 2 * inset)
	var paragraph := TextParagraph.new()
	paragraph.width = width
	paragraph.break_flags = TextServer.BREAK_MANDATORY | TextServer.BREAK_WORD_BOUND | TextServer.BREAK_ADAPTIVE
	var body_size := 14
	paragraph.add_string(wrap_description(description,font,width,body_size),font,body_size,"en" if L.english else "zh")
	# Keep the entire effect above the status strip, including on crowded hands.
	while (paragraph.get_size().y > (46 if extra.is_empty() else 31) or paragraph.get_size().x > width) and body_size > 1:
		body_size -= 1
		paragraph.clear()
		paragraph.add_string(wrap_description(description,font,width,body_size),font,body_size,"en" if L.english else "zh")
	paragraph.draw(surface.get_canvas_item(),p+Vector2(inset,149),ink)
	if not original.is_empty() and description!=original:
		draw_changed_numbers(surface,paragraph,wrap_description(description,font,width,body_size),original,p+Vector2(inset,149))
	if not inactive.is_empty():
		draw_inactive_effects(surface,paragraph,description,wrap_description(description,font,width,body_size),inactive,p+Vector2(inset,149))
	if not extra.is_empty():
		var text_size := 14
		while text_size>1 and font.get_string_size(extra,HORIZONTAL_ALIGNMENT_LEFT,-1,text_size).x>width:
			text_size -= 1
		surface.draw_string(font,p+Vector2(inset, minf(193,149+paragraph.get_size().y+text_size)),extra,HORIZONTAL_ALIGNMENT_LEFT,width,text_size,INSCRIPTION_INK)

