shader_type canvas_item;
render_mode unshaded;
uniform sampler2D scene : hint_screen_texture, repeat_disable, filter_nearest;
void fragment(){
	vec3 c = texture(scene, SCREEN_UV).rgb;
	float y = dot(c, vec3(.2126,.7152,.0722));
	vec3 ink = vec3(.067,.087,.092);
	vec3 paper = vec3(.93,.93,.89);
	float level = pow(clamp((.995-y)/.88,0.,1.),1.24);
	float chroma = max(c.r,max(c.g,c.b))-min(c.r,min(c.g,c.b));
	vec3 accents = (c-vec3(y))*mix(.26,.90,smoothstep(.04,.24,chroma));
	COLOR = vec4(clamp(mix(ink,paper,level)+accents,0.,1.),1.);
}
