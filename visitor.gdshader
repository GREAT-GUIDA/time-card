shader_type canvas_item;
uniform int visitor;
uniform float t;
uniform float impact = 0.0;
uniform float strength = 1.0;
uniform vec4 ink : source_color;

float stroke(float distance_to_line, float width) {
	return 1.0 - smoothstep(width, width + 1.1, abs(distance_to_line));
}

float segment(vec2 p, vec2 a, vec2 b, float width) {
	vec2 axis = b-a;
	return stroke(length(p-a-axis*clamp(dot(p-a,axis)/dot(axis,axis),0.0,1.0)),width);
}

float clockwork(vec2 p) {
	vec2 q = p-vec2(34.0,24.0);
	float radius = length(q);
	float angle = atan(q.y,q.x);
	float tick = abs(fract(angle*9.5493+0.5)-0.5)*radius/9.5493;
	float marks = stroke(tick,0.75)*stroke(radius-101.0,4.0);
	float sweep = mod(t*0.9-angle,6.28318);
	return 0.42*stroke(radius-109.0,0.65)+marks*(0.45+0.55*exp(-sweep*2.5))
		+stroke(radius-93.0,0.7)*exp(-sweep*1.4);
}

float feather(vec2 p) {
	float lane = floor(p.x/91.0);
	vec2 q = vec2(mod(p.x,91.0)-45.5, mod(p.y-t*6.0+lane*53.0,154.0)-77.0);
	q.x += q.y*0.45+sin(t*0.45+lane)*3.0;
	float shape = max(0.0,1.0-pow(abs(q.y)/23.0,2.0));
	float edge = 6.5*shape;
	float vane = stroke(mod(q.y-abs(q.x)*1.4,6.0)-3.0,0.45);
	return step(abs(q.y),23.0)*(stroke(q.x,0.65)+step(abs(q.x),edge)*vane*0.7);
}

float balance(vec2 p) {
	vec2 q = p-vec2(87.0,32.0);
	float tilt = sin(t*0.8)*0.11;
	float beam = segment(q,vec2(-42.0,-42.0*tilt),vec2(42.0,42.0*tilt),0.85);
	float pivot = stroke(length(q)-3.0,0.7);
	q.y -= sign(q.x)*36.0*tilt;
	q.x = abs(q.x)-36.0;
	float chain = segment(vec2(abs(q.x),q.y),vec2(0.0,0.0),vec2(12.0,21.0),0.55);
	float pan = segment(q,vec2(-12.0,21.0),vec2(12.0,21.0),0.8)
		+stroke(length(q-vec2(0.0,12.0))-15.0,0.9)*step(21.0,q.y);
	return max(max(beam,pivot),max(chain,pan));
}

float seal(vec2 p) {
	float row = floor((p.y+t*3.0)/108.0);
	vec2 q = vec2(p.x-17.0-mod(row,2.0)*8.0,mod(p.y+t*3.0,108.0)-54.0);
	q = mat2(vec2(0.993,0.119),vec2(-0.119,0.993))*q;
	float rim = max(abs(q.x),abs(q.y)*0.79);
	float cut = segment(q,vec2(-6.0,-7.0),vec2(5.0,-7.0),0.8)
		+segment(q,vec2(-3.0,-6.0),vec2(-3.0,6.0),0.9)
		+segment(q,vec2(5.0,-2.0),vec2(5.0,8.0),0.9)
		+segment(q,vec2(-6.0,4.0),vec2(1.0,4.0),0.8);
	return (stroke(rim-11.0,1.0)+0.45*stroke(rim-14.0,0.65)+cut)
		*(0.80+0.20*sin(q.x*2.1+q.y*1.8));
}

float lamplight(vec2 p) {
	vec2 q = p-vec2(37.0+3.0*sin(t*0.7),42.0);
	float flame = exp(-length(q*vec2(0.85,1.1))/16.0)*(0.85+0.15*sin(t*2.3));
	float hood = segment(vec2(abs(q.x),q.y),vec2(0.0,-16.0),vec2(10.0,-9.0),1.0);
	float cage = segment(vec2(abs(q.x),q.y),vec2(9.0,-8.0),vec2(6.0,12.0),0.8)
		+segment(q,vec2(-6.0,12.0),vec2(6.0,12.0),0.8);
	float speck = length(vec2(mod(p.x+sin(p.y*0.05+t)*4.0,39.0)-19.5,
		mod(p.y+t*8.0+floor(p.x/39.0)*63.0,89.0)-44.5));
	return flame+max(hood,cage)*0.7+0.4*exp(-speck*0.8);
}

void fragment() {
	vec2 pos = UV*vec2(1120.0,700.0);
	vec2 edge = min(pos,vec2(1120.0,700.0)-pos);
	// Fade from the very first pixel; combine both axes smoothly at the corners.
	float side = pow(max(0.0,1.0-edge.x/122.0),1.55);
	float rim = pow(max(0.0,1.0-edge.y/112.0),1.55);
	float margin = side+rim-side*rim;
	float crown = 1.0-smoothstep(16.0,66.0,edge.y);
	vec2 corner = UV.x<0.5 ? pos : vec2(1120.0,700.0)-pos;
	float detail;
	float border_detail = 0.0;
	if(visitor==0) {
		detail=clockwork(edge/1.55);
	} else if(visitor==1) {
		border_detail=feather(vec2(edge.y/1.8+35.0,pos.x/1.7));
		detail=feather(vec2(45.5+(edge.x-30.0)/1.8,corner.y/1.55));
	} else if(visitor==2) {
		vec2 beam = (corner-vec2(230.0,11.0))/1.7+vec2(87.0,32.0);
		detail=balance(beam);
		// Hanging links continue the scale down the side of the table.
		vec2 link = vec2(edge.x-22.0,mod(corner.y+t*2.0,25.0)-12.5);
		float chain = stroke(length(link*vec2(1.0,0.52))-7.6,1.05);
		detail=max(detail,0.65*chain);
	} else if(visitor==3) {
		border_detail=seal(vec2(edge.y+15.0,pos.x)/1.35);
		detail=seal(vec2(edge.x,corner.y)/1.7);
	} else if(visitor==4) {
		vec2 top_lamp = vec2(mod(pos.x+80.0,285.0)-142.5,edge.y-6.0);
		border_detail=lamplight(top_lamp/1.4+vec2(37.0,42.0));
		vec2 lantern = vec2(edge.x-30.0,mod(corner.y+37.0,216.0)-108.0);
		detail=lamplight(lantern/1.9+vec2(37.0,42.0));
	} else {
		float u=edge.x<edge.y ? pos.y : pos.x;
		float v=min(edge.x,edge.y);
		if(visitor==5) {
			float fold=abs(fract((u+t*1.7)/82.0)-0.5)*36.0;
			detail=stroke(v-12.0-fold,1.0)+0.42*stroke(v-18.0-fold,0.7);
		} else if(visitor==6) {
			float slash=mod(u+v*1.9-t*31.0,42.0);
			detail=stroke(slash-12.0,1.4)*exp(-v/43.0);
		} else if(visitor==7) {
			vec2 q=vec2(mod(u,64.0)-32.0,v-21.0);
			detail=stroke(length(q*vec2(0.64,1.0))-14.0,1.1);
		} else if(visitor==8) {
			vec2 q=vec2(mod(u+t*3.0,27.0)-13.5,mod(v-t*7.0+floor(u/27.0)*7.0,41.0)-20.5);
			detail=segment(q,vec2(1,-5),vec2(-2,5),0.8);
		} else {
			float wave=sin(u*0.009+t*0.22)*5.0;
			detail=stroke(v-18.0-wave,0.9)+0.50*stroke(v-25.0-wave,0.6);
		}

	}
	float ornament = max(detail*sqrt(margin),border_detail*crown*0.50*smoothstep(48.0,92.0,edge.x));
	// The impression presses inward from the outer edge, carrying its own ornament.
	float inset = min(edge.x,edge.y);
	float impression = stroke(inset - (6.0 + 32.0*impact),1.2);
	float catchlight = impact * margin * (0.38*impression + 0.65*ornament);
	COLOR = vec4(ink.rgb,strength*clamp(0.17*margin + 0.77*ornament + catchlight,0.0,1.0));
}
