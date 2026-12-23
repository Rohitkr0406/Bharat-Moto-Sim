shader_type spatial;
render_mode cull_disabled;

uniform vec4 albedo_color : source_color = vec4(1.0, 1.0, 1.0, 1.0);
uniform sampler2D albedo_tex : source_color, hint_default_white, repeat_enable;
uniform float sway_strength = 0.14;
uniform float sway_speed = 1.6;
uniform float roughness_val = 0.84;

void vertex() {
	vec3 wpos = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
	float h_mask = clamp((VERTEX.y + 0.5) * 0.5, 0.0, 1.0);
	float wave = sin(TIME * sway_speed + wpos.x * 0.45 + wpos.z * 0.35);
	float wave2 = cos(TIME * (sway_speed * 0.75) + wpos.z * 0.52);
	VERTEX.x += wave * sway_strength * h_mask;
	VERTEX.z += wave2 * (sway_strength * 0.65) * h_mask;
}

void fragment() {
	vec4 tex = texture(albedo_tex, UV);
	ALBEDO = tex.rgb * albedo_color.rgb * COLOR.rgb;
	ROUGHNESS = roughness_val;
	METALLIC = 0.0;
}
