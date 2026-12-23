shader_type spatial;
render_mode cull_back, specular_schlick_ggx;

uniform sampler2D water_normal : hint_normal, repeat_enable, filter_linear_mipmap;
uniform vec4 shallow_color : source_color = vec4(0.05, 0.30, 0.35, 1.0);
uniform vec4 deep_color : source_color = vec4(0.24, 0.26, 0.18, 1.0);
uniform vec4 sky_tint : source_color = vec4(0.76, 0.84, 0.96, 1.0);
uniform float uv_scale = 0.028;
uniform float speed_a = 0.022;
uniform float speed_b = 0.017;
uniform float normal_strength = 0.42;
uniform float depth_blend_end = 260.0;

varying vec3 world_pos;

void vertex() {
	world_pos = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
}

void fragment() {
	vec2 uv1 = world_pos.xz * uv_scale + vec2(TIME * speed_a, TIME * speed_a * 0.42);
	vec2 uv2 = world_pos.xz * (uv_scale * 1.65) + vec2(-TIME * speed_b * 0.7, TIME * speed_b);
	vec3 n1 = texture(water_normal, uv1).rgb;
	vec3 n2 = texture(water_normal, uv2).rgb;
	NORMAL_MAP = mix(n1, n2, 0.5);
	NORMAL_MAP_DEPTH = normal_strength;

	// Smooth near-bank teal -> silty olive main channel transition north of Marine Drive
	float t_depth = clamp((-world_pos.z - 20.0) / depth_blend_end, 0.0, 1.0);
	vec3 base_col = mix(shallow_color.rgb, deep_color.rgb, smoothstep(0.0, 1.0, t_depth));

	// Fresnel reflection picking up golden sky shimmer at grazing angles
	float ndv = clamp(dot(normalize(NORMAL), normalize(VIEW)), 0.0, 1.0);
	float fresnel = pow(1.0 - ndv, 3.2);
	ALBEDO = mix(base_col, sky_tint.rgb, fresnel * 0.52);
	METALLIC = 0.24;
	ROUGHNESS = mix(0.06, 0.14, t_depth);
	SPECULAR = 0.78;
}
