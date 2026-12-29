shader_type spatial;
render_mode cull_back, diffuse_burley, specular_schlick_ggx;

// Shared Patna modular building material with per-instance rolling-shutter atlas swap
// driven by MultiMesh INSTANCE_CUSTOM.x (8 designs in a 2x4 atlas, zero extra draw calls).

uniform sampler2D trim_albedo : source_color, filter_linear_mipmap, repeat_enable;
uniform sampler2D trim_normal : hint_normal, filter_linear_mipmap, repeat_enable;
uniform sampler2D trim_orm : hint_default_white, filter_linear_mipmap, repeat_enable;
uniform sampler2D shutter_atlas : source_color, filter_linear_mipmap, repeat_disable;
uniform float normal_scale : hint_range(0.0, 2.0) = 0.55;
uniform float ao_light_affect : hint_range(0.0, 1.0) = 0.60;

varying flat float v_shutter_idx;

vec3 srgb_to_lin(vec3 c) {
	vec3 lo = c / 12.92;
	vec3 hi = pow(max((c + vec3(0.055)) / 1.055, vec3(0.0)), vec3(2.4));
	return mix(hi, lo, vec3(lessThanEqual(c, vec3(0.04045))));
}

void vertex() {
	// Zero denotes existing baked geometry. Streamed cells use one mesh
	// per sign row and retain the same plaster colours and UV offsets.
	if (INSTANCE_CUSTOM.y > 0.5) {
		float tint = round(INSTANCE_CUSTOM.y) - 1.0;
		if (UV.y < 0.498) {
			COLOR.rgb *= tint < 0.5 ? vec3(0.97,0.94,0.86) :
				(tint < 1.5 ? vec3(0.93,0.78,0.50) : vec3(0.86,0.65,0.56));
		} else if (UV.y > 0.50 && (UV.y <= 0.680 || UV.y >= 0.820)) {
			UV.x = fract(UV.x + tint * 0.3333);
		}
	}
	v_shutter_idx = floor(clamp(INSTANCE_CUSTOM.x, 0.0, 0.9999) * 8.0);
}

void fragment() {
	vec3 orm = texture(trim_orm, UV).rgb;
	vec3 nrm = texture(trim_normal, UV).rgb;
	vec3 base_rgb = texture(trim_albedo, UV).rgb;
	float rough = orm.g;
	float metal = orm.b;
	float ao = orm.r;

	// Only Band 3 (BAND_SHUTTER in Godot top-down UV: [0.685, 0.815]) swaps to the 8-design atlas.
	if (UV.y > 0.680 && UV.y < 0.820) {
		float su = clamp(UV.x, 0.006, 0.994);
		float sv = clamp((UV.y - 0.685) / 0.130, 0.012, 0.988);
		float col = mod(v_shutter_idx, 2.0);
		float row = floor(v_shutter_idx * 0.5);
		vec2 sh_uv = vec2((col + su) * 0.5, (row + sv) * 0.25);
		base_rgb = texture(shutter_atlas, sh_uv).rgb;
		// Slightly matte on painted/rusty steel; keep corrugated normal relief from trim sheet.
		rough = mix(rough, 0.72, 0.45);
		metal = mix(metal, 0.28, 0.35);
	}

	ALBEDO = base_rgb * srgb_to_lin(max(COLOR.rgb, vec3(0.0)));
	NORMAL_MAP = nrm;
	NORMAL_MAP_DEPTH = normal_scale;
	AO = ao;
	AO_LIGHT_AFFECT = ao_light_affect;
	ROUGHNESS = rough;
	METALLIC = metal;
}
