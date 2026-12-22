shader_type spatial;
// The base's placeholder hero is a cartoon character: bright blue armour and saturated cloth. Until
// the real hero lands this shader only changes the surface - the same textures, pulled toward
// weathered iron: desaturated, darkened and tinted a little cool so it sits in the night village
// instead of on top of it. No geometry, rig or node name is touched.
render_mode blend_mix, cull_back, depth_draw_opaque;

uniform sampler2D albedo_tex : source_color, filter_linear_mipmap;
uniform float desaturate : hint_range(0.0, 1.0) = 0.72;
uniform float darken : hint_range(0.0, 1.0) = 0.78;
uniform vec3 iron_tint : source_color = vec3(0.78, 0.80, 0.84);
uniform float rough = 0.88;
uniform float metal : hint_range(0.0, 1.0) = 0.15;

void fragment() {
	vec4 t = texture(albedo_tex, UV);
	float l = dot(t.rgb, vec3(0.299, 0.587, 0.114));
	vec3 iron = mix(t.rgb, vec3(l), desaturate) * iron_tint * darken;
	ALBEDO = iron;
	ROUGHNESS = rough;
	METALLIC = metal;
	SPECULAR = 0.35;
}
