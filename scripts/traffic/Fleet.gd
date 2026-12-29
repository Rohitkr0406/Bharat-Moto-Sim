class_name Fleet
extends RefCounted

const DIR := "res://assets/models/vehicles/fleet/"
static var catalog: Dictionary = JSON.parse_string(FileAccess.get_file_as_string(DIR + "catalog.json"))
static var paints: Array[ShaderMaterial] = []

static func paint(index: int) -> ShaderMaterial:
	if paints.is_empty():
		var shader := Shader.new()
		shader.code = """
shader_type spatial;
uniform sampler2D palette : source_color, filter_nearest;
uniform float paint_id;
void fragment() {
	float slot = floor(UV.x * 16.0);
	if (slot == 5.0) { slot = paint_id; }
	ALBEDO = texture(palette, vec2((slot+0.5)/16.0,0.5)).rgb;
	ROUGHNESS = 0.55;
}
"""
		for slot in [5,7,8,14,11]:
			var mat := ShaderMaterial.new()
			mat.shader = shader
			mat.set_shader_parameter("palette", preload("res://assets/models/vehicles/fleet/palette.png"))
			mat.set_shader_parameter("paint_id", float(slot))
			paints.append(mat)
	return paints[index % paints.size()]

static func add_models(agent: Node3D, id: String, base: PackedScene) -> void:
	for lod in 3:
		var scene := base if lod == 0 else load(DIR + catalog[id].model + "_%d.glb" % lod) as PackedScene
		var instance := scene.instantiate()
		agent.add_child(instance)
		for mesh: MeshInstance3D in instance.find_children("*","MeshInstance3D",true,false):
			mesh.material_override = paint(agent.get_instance_id())
			mesh.visibility_range_begin = [0,25,68][lod]
			mesh.visibility_range_end = [25,68,0][lod]
			if lod > 0:
				mesh.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF

static func pick(tier: String, counts: Dictionary, roll: float) -> String:
	var total := 0.0
	var eligible: Array[String] = []
	for id in catalog:
		var spec: Dictionary = catalog[id]
		if tier in spec.tiers:
			if not counts.has(id):
				return id
			eligible.append(id)
			total += spec.weight
	var draw := roll * total
	for id in eligible:
		draw -= catalog[id].weight
		if draw <= 0:
			return id
	return eligible.back()
