shader_type canvas_item;
render_mode unshaded;
uniform sampler2D scene : hint_screen_texture, repeat_disable, filter_linear;
uniform float amount = 0.0;
uniform float speed_filter = 0.0;

// Three radial lens coefficients, all sampling inward to keep the corners filled.
void fragment() {
	vec2 p = SCREEN_UV - 0.5;
	vec2 normalized = p * 2.0;
	float edge = smoothstep(0.43, 0.98, max(abs(normalized.x), abs(normalized.y)));
	vec2 bend = p * dot(normalized, normalized) * edge * amount;
	vec2 uv = SCREEN_UV;
	vec3 color = vec3(texture(scene, uv - bend * 0.013).r,
		texture(scene, uv - bend * 0.0075).g,
		texture(scene, uv - bend * 0.002).b);
	float rim = smoothstep(0.18, 1.15, length(normalized));
	float light = dot(color, vec3(0.2126, 0.7152, 0.0722));
	vec3 cool = mix(color, vec3(light), 0.18) * vec3(0.92, 0.98, 1.0);
	cool = mix(cool, vec3(0.32, 0.49, 0.58), 0.12 * rim);
	vec3 warm = clamp(mix(vec3(light), color, 1.12) * vec3(1.03, 1.0, 0.94), 0.0, 1.0);
	warm = mix(warm, vec3(0.82, 0.61, 0.36), 0.09 * rim);
	vec3 tint = speed_filter < 0.0 ? cool : warm;
	COLOR = vec4(mix(color, tint, abs(speed_filter) * (0.55 + 0.45 * rim)), 1.0);
}
