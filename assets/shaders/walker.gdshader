shader_type spatial;
render_mode cull_disabled;

// Stock pedestrians have opaque, double-sided, non-metallic materials.
void fragment() {
    ALBEDO = COLOR.rgb;
    ROUGHNESS = COLOR.a;
}
