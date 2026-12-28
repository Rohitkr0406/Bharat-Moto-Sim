shader_type spatial;
render_mode blend_mix, depth_draw_opaque, cull_back, diffuse_burley, specular_schlick_ggx;

// Warm neutral Patna gali splat-blended road shader (Vulkan Mobile friendly!).
// Fixes the blue sky-tinted midnight asphalt and bakes routine dust, shoulder mud,
// damp patches, and aggregate wear directly into the surface (reserving live Godot
// Decal nodes strictly for <= 6 hero puddles/paan/oil patches per chunk mesh).

uniform sampler2D asphalt_albedo : source_color, filter_linear_mipmap, repeat_enable;
uniform sampler2D asphalt_normal : hint_normal, filter_linear_mipmap, repeat_enable;
uniform sampler2D dust_albedo : source_color, filter_linear_mipmap, repeat_enable;
uniform vec3 asphalt_tint : source_color = vec3(0.58, 0.55, 0.51); // warm neutral charcoal-grey (NO blue tint!)
uniform vec3 dust_tint : source_color = vec3(0.54, 0.50, 0.44); // muted Patna grey-taupe dust (no orange sand!)
uniform vec3 mud_tint : source_color = vec3(0.24, 0.21, 0.17);
uniform float uv_scale = 0.26;
uniform float shoulder_width = 0.26; // fraction of UV.x from edge blended to dust/mud
uniform float normal_strength = 0.32;
uniform float base_roughness = 0.89;
uniform float dusk_lift = 0.0; // subtle readability lift at dusk so potholes & pedestrians pop cleanly
uniform bool use_kerb_map = false;
uniform sampler2D kerb_dist_tex : hint_default_white, filter_linear, repeat_disable;
uniform vec4 kerb_bounds = vec4(0.0, 0.0, 1.0, 1.0); // min_x, min_z, size_x, size_z

varying vec3 v_world_pos;

float hash21(vec2 p) {
	p = fract(p * vec2(123.34, 456.21));
	p += dot(p, p + 45.32);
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

float fbm(vec2 p) {
	float v = 0.0;
	v += 0.50 * noise2(p);
	v += 0.30 * noise2(p * 2.13);
	v += 0.20 * noise2(p * 4.71);
	return v;
}

void vertex() {
	v_world_pos = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
}

void fragment() {
	vec2 wuv = v_world_pos.xz * uv_scale;
	vec3 a_tex = texture(asphalt_albedo, wuv).rgb;
	// Neutralize any blue cast from source asphalt texture -> warm sun-baked charcoal grey
	float a_lum = dot(a_tex, vec3(0.333, 0.333, 0.334));
	vec3 a_col = mix(vec3(a_lum), a_tex, 0.15) * asphalt_tint * 2.05;

	vec3 d_tex = texture(dust_albedo, wuv * 0.65).rgb;
	float d_lum = dot(d_tex, vec3(0.333, 0.333, 0.334));
	vec3 d_col = mix(vec3(d_lum), d_tex, 0.22) * dust_tint * 1.45;

	// Edge dust/mud blend driven by baked kerb distance map (unified roads) or UV.x (strips)
	float edge_d = min(UV.x, 1.0 - UV.x);
	if (use_kerb_map) {
		vec2 k_uv = clamp((v_world_pos.xz - kerb_bounds.xy) / max(kerb_bounds.zw, vec2(1.0)), vec2(0.0), vec2(1.0));
		edge_d = texture(kerb_dist_tex, k_uv).r * 0.5;
	}
	float n_edge = fbm(v_world_pos.xz * 0.28);
	float dust_mask = smoothstep(shoulder_width + 0.02, 0.02, edge_d + (n_edge - 0.5) * 0.09);

	// Subtle patchy dust scattered in tire ruts + darker damp drain-side streaks
	float n_patch = fbm(v_world_pos.xz * 0.16 + vec2(11.3, 7.1));
	float grime_patch = smoothstep(0.58, 0.80, n_patch) * 0.11;
	vec3 col = mix(a_col, d_col, clamp(dust_mask * 0.70 + grime_patch, 0.0, 0.78));

	// Occasional damp darker mud spots near the concrete drain edge
	float n_damp = fbm(v_world_pos.xz * 0.42 + vec2(3.7, 19.4));
	float damp_mask = smoothstep(0.14, 0.01, edge_d) * smoothstep(0.54, 0.74, n_damp);
	col = mix(col, mud_tint, damp_mask * 0.52);

	// Asphalt repair patches & hairline cracks (world-space so no two roads look identical, zero decals!)
	vec2 patch_cell = floor(v_world_pos.xz * 0.14);
	float patch_rng = hash21(patch_cell + vec2(5.2, 1.3));
	vec2 patch_uv = fract(v_world_pos.xz * 0.14);
	float patch_box = step(0.18, patch_uv.x) * step(patch_uv.x, 0.82) * step(0.15, patch_uv.y) * step(patch_uv.y, 0.85);
	float patch_mask = step(0.80, patch_rng) * patch_box * smoothstep(0.06, 0.22, edge_d);
	col = mix(col, a_col * 0.72, patch_mask * 0.55);

	float n_crack = abs(fbm(v_world_pos.xz * 0.72 + vec2(n_patch * 1.4, -n_edge * 1.2)) - 0.5);
	float crack_mask = (1.0 - smoothstep(0.004, 0.022, n_crack)) * smoothstep(0.45, 0.75, n_patch) * (1.0 - dust_mask * 0.7);
	col *= (1.0 - crack_mask * 0.42);

	// Subtle center tire-track wear brightening (helps rider read lane & dusk contrast!)
	float track = smoothstep(0.28, 0.06, abs(edge_d - 0.34));
	col *= (1.0 + track * 0.09);

	// Keep dusk readability lift gently neutral-warm so potholes & silhouettes never crush black
	col += vec3(0.032, 0.028, 0.024) * dusk_lift;

	ALBEDO = clamp(col, vec3(0.0), vec3(1.0));
	ROUGHNESS = clamp(mix(base_roughness, 0.95, dust_mask) - damp_mask * 0.42, 0.40, 0.98);
	METALLIC = 0.0;
	SPECULAR = mix(0.24, 0.48, damp_mask); // low specular kills blue sky mirror glare!
	NORMAL_MAP = texture(asphalt_normal, wuv).rgb;
	NORMAL_MAP_DEPTH = normal_strength;
}
