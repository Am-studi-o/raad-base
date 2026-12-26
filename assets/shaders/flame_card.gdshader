// A connected flame body under the sparks: billboarded quad, animated value noise, additive.
shader_type spatial;
render_mode blend_add, unshaded, cull_disabled, depth_draw_never, shadows_disabled;

uniform vec4 col_hot : source_color = vec4(1.0, 0.70, 0.24, 1.0);
uniform vec4 col_mid : source_color = vec4(1.0, 0.45, 0.07, 1.0);
uniform vec4 col_cold : source_color = vec4(0.62, 0.08, 0.02, 1.0);
uniform float strength = 0.38;
// Review captures need the flame at a fixed moment: -1 means live TIME, anything else pins it.
uniform float time_pin = -1.0;

float hash21(vec2 p) {
	return fract(sin(dot(p, vec2(127.1, 311.7))) * 43758.5453);
}

float vnoise(vec2 p) {
	vec2 i = floor(p);
	vec2 f = fract(p);
	f = f * f * (3.0 - 2.0 * f);
	float a = hash21(i);
	float b = hash21(i + vec2(1.0, 0.0));
	float c = hash21(i + vec2(0.0, 1.0));
	float d = hash21(i + vec2(1.0, 1.0));
	return mix(mix(a, b, f.x), mix(c, d, f.x), f.y);
}

void fragment() {
	vec2 uv = UV;
	float t_now = (time_pin >= 0.0) ? time_pin : TIME;
	float rise = t_now * 1.7;
	float n = vnoise(vec2(uv.x * 5.0, uv.y * 4.0 - rise));
	float n2 = vnoise(vec2(uv.x * 11.0 + 3.7, uv.y * 9.0 - rise * 2.1));
	float flick = 0.72 + 0.55 * n * n2;
	float body = smoothstep(0.02, 0.30, uv.y) * (1.0 - smoothstep(0.45, 1.0, uv.y));
	float width = 1.0 - abs(uv.x - 0.5) * 2.0;
	width = smoothstep(0.0, 0.55, width + (n - 0.5) * 0.35);
	float a = body * width * flick;
	vec3 c = mix(col_mid.rgb, col_hot.rgb, clamp(n * 1.35, 0.0, 1.0));
	c = mix(col_cold.rgb, c, clamp(uv.y * 2.4, 0.0, 1.0));
	ALBEDO = c;
	ALPHA = clamp(a, 0.0, 1.0) * strength;
}
