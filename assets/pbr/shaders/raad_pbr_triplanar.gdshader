// Raad - PBR material projected from world position on all three axes, blended per fragment.
// The props (bags, carts, hay, fences, benches) carry no uv1 at all, so a texture sampled with the
// mesh UV reads a single texel and the whole piece becomes one flat colour. Projecting from world
// position gives real grain on geometry that has no UVs, and the three-way blend keeps the grain
// continuous across the corners where a single-axis projection would smear.
shader_type spatial;
render_mode blend_mix, depth_draw_opaque, cull_back, diffuse_burley, specular_schlick_ggx;

uniform sampler2D albedo_tex : source_color, filter_linear_mipmap, repeat_enable;
uniform sampler2D normal_tex : hint_normal, filter_linear_mipmap, repeat_enable;
uniform sampler2D roughness_tex : filter_linear_mipmap, repeat_enable;
uniform sampler2D ao_tex : filter_linear_mipmap, repeat_enable;

uniform vec3 tint : source_color = vec3(1.0, 1.0, 1.0);
uniform float tile_scale = 0.5;
uniform float normal_strength : hint_range(0.0, 2.0) = 1.0;
uniform float rough_low : hint_range(0.0, 1.0) = 0.80;
uniform float rough_high : hint_range(0.0, 1.0) = 1.0;
uniform float rough_variation : hint_range(0.0, 1.0) = 0.2;
uniform float macro_scale = 0.35;
uniform float ao_strength : hint_range(0.0, 1.0) = 0.8;
uniform float metallic : hint_range(0.0, 1.0) = 0.0;
uniform float specular_amount : hint_range(0.0, 1.0) = 0.15;
uniform float grime : hint_range(0.0, 0.3) = 0.10;
uniform float blend_sharpness : hint_range(1.0, 16.0) = 6.0;

varying vec3 v_world;
varying vec3 v_wn;

float hash21(vec2 p) {
	p = fract(p * vec2(123.34, 456.21));
	p += dot(p, p + 45.32);
	return fract(p.x * p.y);
}

void vertex() {
	v_world = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
	v_wn = normalize((MODEL_MATRIX * vec4(NORMAL, 0.0)).xyz);
}

void fragment() {
	vec3 n = normalize(v_wn);
	vec3 w = pow(abs(n), vec3(blend_sharpness));
	w /= (w.x + w.y + w.z);

	vec2 uv_x = v_world.zy * tile_scale;
	vec2 uv_y = v_world.xz * tile_scale;
	vec2 uv_z = v_world.xy * tile_scale;

	vec3 base = (texture(albedo_tex, uv_x).rgb * w.x
		+ texture(albedo_tex, uv_y).rgb * w.y
		+ texture(albedo_tex, uv_z).rgb * w.z) * tint;

	vec3 nr = texture(normal_tex, uv_x).xyz * w.x
		+ texture(normal_tex, uv_y).xyz * w.y
		+ texture(normal_tex, uv_z).xyz * w.z;
	nr = nr * 2.0 - 1.0;
	nr.xy *= normal_strength;

	float r = texture(roughness_tex, uv_y).r;
	float ao = texture(ao_tex, uv_y).r;

	float h = hash21(floor(v_world.xz * macro_scale) + floor(v_world.y * macro_scale * 1.7));
	r = clamp(mix(r, mix(rough_low, rough_high, h), rough_variation), 0.05, 1.0);
	base *= 1.0 - grime * (1.0 - h);

	vec3 wn = normalize(n + vec3(nr.x, 0.0, nr.y) * 0.35);

	ALBEDO = base;
	ROUGHNESS = r;
	METALLIC = metallic;
	SPECULAR = specular_amount;
	AO = mix(1.0, ao, ao_strength);
	AO_LIGHT_AFFECT = 0.0;
	NORMAL = normalize((VIEW_MATRIX * vec4(wn, 0.0)).xyz);
}
