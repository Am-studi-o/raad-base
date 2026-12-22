shader_type spatial;
render_mode blend_mix, cull_disabled, specular_schlick_ggx, depth_draw_opaque;

// Animated water from the 40-frame CC0 wave set, packed as one 8x5 atlas: one texture, one draw
// call, no per-frame upload. The frame is picked from TIME, the pattern tiles across the surface.
uniform sampler2D waves : filter_linear, repeat_disable;
uniform vec2 atlas_cells = vec2(8.0, 5.0);
uniform float fps = 11.0;
uniform float tile = 5.0;
uniform float ripple = 0.9;
uniform vec3 deep_color : source_color = vec3(0.045, 0.080, 0.100);
uniform vec3 shallow_color : source_color = vec3(0.150, 0.235, 0.255);
uniform float rim = 0.55;

float wave(vec2 uv, float frame) {
	vec2 cell = vec2(mod(frame, atlas_cells.x), floor(frame / atlas_cells.x));
	vec2 local = fract(uv);
	return texture(waves, (cell + local) / atlas_cells).r;
}

void fragment() {
	float frame = mod(floor(TIME * fps), 40.0);
	vec2 uv = UV * tile + vec2(TIME * 0.015, TIME * 0.010);
	float w = wave(uv, frame);
	float wx = wave(uv + vec2(0.004, 0.0), frame) - w;
	float wy = wave(uv + vec2(0.0, 0.004), frame) - w;

	ALBEDO = mix(deep_color, shallow_color, w);
	ROUGHNESS = mix(0.06, 0.22, w);
	METALLIC = 0.0;
	SPECULAR = 0.75;
	NORMAL_MAP = normalize(vec3(-wx * ripple * 8.0, -wy * ripple * 8.0, 1.0)) * 0.5 + 0.5;
	NORMAL_MAP_DEPTH = 1.0;
	float fres = pow(1.0 - clamp(dot(normalize(NORMAL), normalize(VIEW)), 0.0, 1.0), 3.0);
	EMISSION = mix(shallow_color * 0.28, vec3(0.30, 0.40, 0.46), w) * (0.35 + fres * rim);
}
