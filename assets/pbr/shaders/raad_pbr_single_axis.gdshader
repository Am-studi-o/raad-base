// Raad - PBR building material, single-axis projection (cheapest).
// Godot 4.x spatial shader. No UVs and no tangents needed on the mesh.
// One texture sample per map per fragment. Looks the same as full triplanar
// on flat-faced geometry (walls, roofs, boxes), which is what the village uses.
//
// Maps come from /downloads/raad_pbr_textures/<type>/<asset>/:
//   <asset>_diffuse.jpg    -> albedo_tex      (sRGB)
//   <asset>_normal_gl.jpg  -> normal_tex      (Import Type: Normal Map)
//   <asset>_roughness.jpg  -> roughness_tex   (sRGB off)
//   <asset>_ao.jpg         -> ao_tex          (sRGB off)

shader_type spatial;
render_mode blend_mix, depth_draw_opaque, cull_back, diffuse_burley, specular_schlick_ggx;

uniform sampler2D albedo_tex : source_color, filter_linear_mipmap, repeat_enable;
uniform sampler2D normal_tex : hint_normal, filter_linear_mipmap, repeat_enable;
uniform sampler2D roughness_tex : filter_linear_mipmap, repeat_enable;
uniform sampler2D ao_tex : filter_linear_mipmap, repeat_enable;

uniform vec3 tint : source_color = vec3(1.0, 1.0, 1.0);
uniform float tile_scale = 0.4;                      // 1 / metres covered by one tile
uniform float normal_strength : hint_range(0.0, 2.0) = 1.0;
uniform float rough_low : hint_range(0.0, 1.0) = 0.55;
uniform float rough_high : hint_range(0.0, 1.0) = 0.95;
uniform float rough_variation : hint_range(0.0, 1.0) = 0.4;
uniform float macro_scale = 0.35;                    // size of the roughness patches
uniform float ao_strength : hint_range(0.0, 1.0) = 0.8;
uniform float metallic : hint_range(0.0, 1.0) = 0.0;
uniform float grime : hint_range(0.0, 0.3) = 0.10;
uniform float saturation : hint_range(0.0, 1.5) = 1.0;   // 1 = untouched; roofs sit near 0.85

varying vec3 v_world;
varying vec3 v_wn;
varying vec2 v_uv;
varying vec3 v_t;
varying vec3 v_b;

float hash21(vec2 p) {
	p = fract(p * vec2(123.34, 456.21));
	p += dot(p, p + 45.32);
	return fract(p.x * p.y);
}

void vertex() {
	v_world = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
	vec3 n = normalize((MODEL_MATRIX * vec4(NORMAL, 0.0)).xyz);
	v_wn = n;
	vec3 a = abs(n);
	// Pick the dominant axis per vertex, with a right-handed frame per face.
	if (a.y >= a.x && a.y >= a.z) {
		if (n.y >= 0.0) { v_uv = vec2( v_world.x, -v_world.z); v_t = vec3(1.0, 0.0, 0.0); v_b = vec3(0.0, 0.0, -1.0); }
		else            { v_uv = vec2( v_world.x,  v_world.z); v_t = vec3(1.0, 0.0, 0.0); v_b = vec3(0.0, 0.0,  1.0); }
	} else if (a.x >= a.z) {
		if (n.x >= 0.0) { v_uv = vec2(-v_world.z,  v_world.y); v_t = vec3(0.0, 0.0, -1.0); v_b = vec3(0.0, 1.0, 0.0); }
		else            { v_uv = vec2( v_world.z,  v_world.y); v_t = vec3(0.0, 0.0,  1.0); v_b = vec3(0.0, 1.0, 0.0); }
	} else {
		if (n.z >= 0.0) { v_uv = vec2( v_world.x,  v_world.y); v_t = vec3(1.0, 0.0, 0.0); v_b = vec3(0.0, 1.0, 0.0); }
		else            { v_uv = vec2(-v_world.x,  v_world.y); v_t = vec3(-1.0, 0.0, 0.0); v_b = vec3(0.0, 1.0, 0.0); }
	}
}

void fragment() {
	vec2 uv = v_uv * tile_scale;

	vec3 base = texture(albedo_tex, uv).rgb * tint;
	vec3 nrm = texture(normal_tex, uv).xyz * 2.0 - 1.0;
	nrm.xy *= normal_strength;
	float r = texture(roughness_tex, uv).r;
	float ao = texture(ao_tex, uv).r;

	// Macro variation so stone is not one flat gloss level everywhere.
	float h = hash21(floor(v_world.xz * macro_scale) + floor(v_world.y * macro_scale * 1.7));
	r = clamp(mix(r, mix(rough_low, rough_high, h), rough_variation), 0.05, 1.0);
	base *= 1.0 - grime * (1.0 - h);

	vec3 wn = normalize(v_t * nrm.x + v_b * nrm.y + v_wn * nrm.z);

	// one dial for the sets that come out too hot: pull the albedo toward its own luminance
	float lum = dot(base, vec3(0.2126, 0.7152, 0.0722));
	base = mix(vec3(lum), base, saturation);

	ALBEDO = base;
	ROUGHNESS = r;
	METALLIC = metallic;
	AO = mix(1.0, ao, ao_strength);
	AO_LIGHT_AFFECT = 0.0;
	NORMAL = normalize((VIEW_MATRIX * vec4(wn, 0.0)).xyz);
}
