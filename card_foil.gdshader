shader_type canvas_item;
render_mode unshaded, blend_disabled;

// Distance to a regular polygon with circular fillets at its vertices.
float rounded_ngon(vec2 p, float n, float radius, float rounding, float angle) {
	float half_sector = PI / n;
	float a = mod(atan(p.y,p.x) + angle + half_sector, 2.0*half_sector) - half_sector;
	vec2 folded = length(p)*vec2(cos(a), abs(sin(a)));
	vec2 edge = folded - vec2(radius*cos(half_sector),0.0);
	edge.y = max(edge.y-radius*sin(half_sector),0.0);
	return (edge.y > 0.0 ? length(edge) : edge.x) - rounding;
}

// A seamless, hand-spaced scatter. Each mark keeps its orientation as the sheet moves.
float mark(vec2 p, vec2 center, float sides, float radius, float angle) {
	vec2 tile = vec2(120.0,88.0);
	vec2 q = mod(p-center+tile*0.5,tile)-tile*0.5;
	return sides==0.0 ? length(q)-radius : rounded_ngon(q,sides,radius-1.6,1.6,angle);
}

void fragment() {
	float style = floor(UV.x*2.0);
	vec2 p = vec2(fract(UV.x*2.0)*160.0, UV.y*100.0);
	p -= vec2(6.0,-6.0)*TIME;
	float opacity;
	if (style < 1.0) {
		float angle = radians(24.0);
		vec2 cell = vec2(dot(p, vec2(cos(angle), sin(angle))),
				dot(p, vec2(-sin(angle), cos(angle)))) / 24.0;
		vec2 parity = sin(PI*cell);
		vec2 aa = max(fwidth(parity),vec2(0.001));
		vec2 sign_mask = smoothstep(-aa*0.5,aa*0.5,parity);
		opacity = mix(sign_mask.x,1.0-sign_mask.x,sign_mask.y);
	} else {
		float d = mark(p,vec2(9,12),3.0,10.0,0.20);
		d = min(d,mark(p,vec2(29,7),0.0,4.0,0.0));
		d = min(d,mark(p,vec2(58,16),4.0,11.0,0.40));
		d = min(d,mark(p,vec2(90,8),3.0,6.5,1.1));
		d = min(d,mark(p,vec2(109,31),0.0,8.0,0.0));
		d = min(d,mark(p,vec2(21,43),4.0,7.0,0.91));
		d = min(d,mark(p,vec2(48,51),3.0,10.0,1.7));
		d = min(d,mark(p,vec2(80,34),0.0,5.5,0.0));
		d = min(d,mark(p,vec2(88,60),4.0,9.0,0.13));
		d = min(d,mark(p,vec2(114,68),3.0,8.0,2.4));
		d = min(d,mark(p,vec2(17,76),0.0,7.0,0.0));
		d = min(d,mark(p,vec2(57,78),4.0,5.8,1.2));
		opacity = 0.35*(1.0-smoothstep(-0.45,0.45,d));
	}
	if (style < 1.0) {
		COLOR = vec4(vec3(1.0),opacity);
	} else {
		COLOR = vec4(vec3(1.0,0.99,0.96)*opacity,opacity);
	}
}
