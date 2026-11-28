extends RefCounted

# Each visitor's seal unfolds behind its card. The same geometry comes apart on exit.
static func insignia(canvas: Node2D, kind: String, center: Vector2, spread: float, opacity: float, pigment: Color):
	if opacity<0.005: return
	var ink := Color(pigment,opacity)
	var wash := Color(pigment,opacity*0.16)
	for side: float in [-1.0,1.0]:
		var pivot := center+Vector2(side*(89+spread*52),0)
		var axis := Vector2(side,0)
		match kind:
			"clock": # A split escapement. The outer teeth rotate past the stationary inner scale.
				var start := -1.10 if side>0 else PI-1.10
				for track in 2:
					var r := 138.0+track*13+spread*13
					canvas.draw_arc(center,r,start+0.16*spread,start+2.06+0.16*spread,56,ink,1,true)
				for i in 17:
					var ray := Vector2.from_angle(start+i*0.125+0.16*spread)
					canvas.draw_line(center+ray*(145+13*spread),center+ray*(153+13*spread+int(i%4==0)*6),ink,1.5,true)
			"reaper": # Swept quills have a solid leading edge and a hollow shaft.
				for i in 4:
					var root := pivot-axis*(32+i*5)+Vector2.DOWN*(44-i*16)
					var tip := root+axis*(74+(3-i)*13+spread*24)+Vector2.UP*(24+i*16)
					var heel := root+axis*39+Vector2.DOWN*(8+i*2)
					canvas.draw_colored_polygon(PackedVector2Array([root,tip,heel]),wash)
					canvas.draw_polyline(PackedVector2Array([root,tip,heel]),ink,1.6,true)
			"scales": # The pans travel in opposite directions as the beam settles.
				var pin := pivot+axis*32+Vector2.UP*(46+side*(1-spread)*27)
				var bowl := pin+Vector2.DOWN*70
				canvas.draw_line(center+Vector2.UP*46,pin,ink,2,true)
				canvas.draw_circle(pin,3,ink,true,-1,true)
				for end: float in [-1.0,1.0]:
					canvas.draw_line(pin,bowl+Vector2(end*30,0),ink,1,true)
				canvas.draw_line(bowl-Vector2(30,0),bowl+Vector2(30,0),ink,1.6,true)
				canvas.draw_arc(bowl-Vector2(0,19),36,0.56,PI-0.56,24,ink,2,true)
			"judge": # Nested stamp corners register, then shear away like a broken impression.
				for i in 3:
					var x := 106.0+i*10+spread*18
					var h := 83.0+i*8
					for v: float in [-1.0,1.0]:
						var corner := center+Vector2(side*x,v*h)
						canvas.draw_polyline(PackedVector2Array([corner-axis*(20+i*3),corner,corner-Vector2(0,v*(15+i*3))]),ink,2,true)
				for i in 5:
					var q := pivot+axis*16+Vector2(0,i*7-14)
					canvas.draw_line(q,q+axis*(10 if i%2==0 else 17),ink,2,true)
			"watch": # A pair of hanging lanterns; the halos are printed arcs rather than bloom.
				var lamp := pivot+axis*14+Vector2(0,side*15)
				var offset := Vector2(14,0)
				canvas.draw_line(lamp-Vector2(0,95),lamp-Vector2(0,22),ink,1,true)
				canvas.draw_polyline(PackedVector2Array([lamp-Vector2(0,22),lamp+offset-Vector2(0,9),lamp+offset*0.68+Vector2(0,18),lamp-offset*0.68+Vector2(0,18),lamp-offset-Vector2(0,9),lamp-Vector2(0,22)]),ink,1.7,true)
				canvas.draw_circle(lamp,6,wash,true,-1,true)
				canvas.draw_line(lamp-Vector2(0,5),lamp+Vector2(0,6),ink,2,true)
				for i in 3:
					canvas.draw_arc(lamp,23+i*10+spread*6,0.24,PI-0.24,22,Color(ink,opacity*(1-i*0.23)),1,true)

# Sample the card's own flight path so the ink trails taper out behind the moving card.
static func flight_trail(canvas: Node2D, start: Vector2, end: Vector2, arch: float, flight: float, ink: Color):
	if flight<=0 or flight>=1: return
	var alpha := sin(PI*flight)
	for strand in 2:
		var points := PackedVector2Array()
		var colors := PackedColorArray()
		for i in 15:
			var along := i/14.0
			var u := maxf(0,flight-(1-along)*(0.31+strand*0.09))
			var p := start.lerp(end,u)
			p.y += -arch*sin(PI*u)+(strand-0.5)*(18+12*(1-along))
			points.append(p)
			colors.append(Color(ink,along*alpha*(0.72-0.22*strand)))
		canvas.draw_polyline_colors(points,colors,2.0-strand,true)

static func final_horizon(canvas: Node2D,center: Vector2,release: float,colors: Array):
	# Five phase-coloured fragments resolve into the victory horizon.
	var fade := sin(PI*release)
	for i in colors.size():
		var angle := PI+(i+0.5)*PI/colors.size()
		var from := center+Vector2.from_angle(angle)*(82+46*sin(PI*release))
		var to := Vector2(508+i*26,306)
		var pos := from.lerp(to,smoothstep(0.28,1.0,release))
		canvas.draw_arc(center,82+46*sin(PI*release),angle-0.22*(1-release),angle+0.22*(1-release),18,Color(colors[i],fade*0.8),2,true)
		canvas.draw_circle(pos,2+fade,Color(colors[i],smoothstep(0.02,0.32,release)),true,-1,true)
