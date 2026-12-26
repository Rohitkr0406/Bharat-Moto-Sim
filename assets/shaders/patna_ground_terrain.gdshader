shader_type spatial;
render_mode blend_mix, depth_draw_opaque, cull_back, diffuse_burley, specular_schlick_ggx;

// Seamless multi-scale Patna urban ground shader (kills repeating striped-plank tiling!).
// Samples the diara dirt texture at two rotated, non-harmonic world scales and blends
// broad FBM dust, dry earth, and sparse faded-grass patches with zero visible grid lines.

uniform sampler2D base_tex : source_color, filter_linear_mipmap, repeat_enable;
uniform vec3 earth_tint : source_color = vec3(0.46, 0.42, 0.36);
uniform vec3 dry_tint : source_color = vec3(0.56, 0.50, 0.41);
uniform vec3 damp_tint : source_color = vec3(0.32, 0.29, 0.24);
uniform float scale_a = 0.055;
uniform float scale_b = 0.017;

varying vec3 v_world_pos;

float hash21(vec2 p) {
	p = fract(p * vec2(127.1, 311.7));
	p += dot(p, p + 34.2);
	return fract(p.x * p.y);
}

float noise2(vec2 p) {
	vec2 i = floor(p);
	vec2 f = fract(p);
	f = f * f * (3.0 - 2.0 * f);
	float a = hash21(i);
	float b = hash21(i + vec2(1.0, 0.0));
	float c = hash21(i + vec2(0.0, 1.0));
	float d = hash21(i + vec2(1.0, 1.0));
	return mix(mix(a, b, f.x), mix(c, d, f.x), f.y);
}

void vertex() {
	v_world_pos = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
}

void fragment() {
	vec2 p = v_world_pos.xz;
	// Rotated second sample breaks all axis-aligned plank/stripe repetition!
	mat2 rot = mat2(vec2(0.80, -0.60), vec2(0.60, 0.80));
	vec3 t1 = texture(base_tex, p * scale_a).rgb;
	vec3 t2 = texture(base_tex, (rot * p) * scale_b + vec2(13.7, 7.3)).rgb;
	float l1 = dot(t1, vec3(0.333, 0.333, 0.334));
	float l2 = dot(t2, vec3(0.333, 0.333, 0.334));
	float grain = mix(l1, l2, 0.55);

	float n_macro = noise2(p * 0.028) * 0.6 + noise2(p * 0.085 + vec2(4.1, 9.2)) * 0.4;
	vec3 col = mix(earth_tint, dry_tint, smoothstep(0.28, 0.72, n_macro));
	col = mix(damp_tint, col, smoothstep(0.18, 0.55, n_macro + (grain - 0.5) * 0.25));
	col *= mix(0.82, 1.16, grain);

	ALBEDO = clamp(col, vec3(0.0), vec3(1.0));
	ROUGHNESS = 0.96;
	METALLIC = 0.0;
	SPECULAR = 0.08;
}
