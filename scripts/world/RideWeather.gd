extends Node3D

# Visual only. Keep tyre grip and braking independent of this effect.
const PERIOD := 360.0
var bike: MotorcycleBody
var drops: GPUParticles3D
var headlight: SpotLight3D
var sun: DirectionalLight3D
var env: Environment
var elapsed := 0.0
var next_light_update := 0.0

func setup(target: MotorcycleBody, rain: bool, cycle: bool) -> void:
	process_mode = Node.PROCESS_MODE_PAUSABLE
	bike = target
	if cycle:
		var lights := get_parent().find_children("*","DirectionalLight3D",true,false)
		var skies := get_parent().find_children("*","WorldEnvironment",true,false)
		if not lights.is_empty() and not skies.is_empty():
			sun = lights[0]
			env = skies[0].environment
			env.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
			headlight = SpotLight3D.new()
			headlight.spot_range = 36.0
			headlight.spot_angle = 25
			headlight.spot_attenuation = 1.4
			headlight.light_color = Color("fff0c6")
			bike.add_child(headlight)
			headlight.position = Vector3(0,0.85,-1.12)
			headlight.rotation_degrees.x = -8
	if rain:
		drops = GPUParticles3D.new()
		drops.amount = 1200 if WorldBuilder.quality_preset == "high" else 600
		drops.lifetime = 0.85
		drops.visibility_aabb = AABB(Vector3(-16,-16,-16),Vector3(32,24,32))
		drops.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		var particle := ParticleProcessMaterial.new()
		particle.emission_shape = ParticleProcessMaterial.EMISSION_SHAPE_BOX
		particle.emission_box_extents = Vector3(10,0.5,10)
		particle.direction = Vector3(0.07,-1,0)
		particle.spread = 2
		particle.initial_velocity_min = 13
		particle.initial_velocity_max = 17
		drops.process_material = particle
		var streak := QuadMesh.new()
		streak.size = Vector2(0.012,0.28)
		var mat := StandardMaterial3D.new()
		mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
		mat.billboard_mode = BaseMaterial3D.BILLBOARD_FIXED_Y
		mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
		mat.albedo_color = Color(0.78,0.87,1,0.45)
		streak.material = mat
		drops.draw_pass_1 = streak
		add_child(drops)

func _process(delta: float) -> void:
	if drops and is_instance_valid(bike):
		drops.global_position = bike.global_position + Vector3.UP*9 + bike.linear_velocity*0.44
	if not sun:
		return
	elapsed += delta
	if elapsed < next_light_update:
		return
	next_light_update = elapsed+0.2
	var phase := elapsed*TAU/PERIOD
	var day := smoothstep(-0.6,0.7,cos(phase))
	var twilight := 4*day*(1-day)
	sun.rotation_degrees = Vector3(-18-34*day,-40+65*sin(phase),0)
	sun.light_energy = 0.22+1.24*day
	sun.light_color = Color("7999dd").lerp(Color("fff4e7"),day).lerp(Color("ff9858"),twilight)
	headlight.light_energy = (1-day)*4
	env.ambient_light_color = Color("99b4e1").lerp(Color("fff5ea"),day)
	env.ambient_light_energy = 0.55+0.05*day
	env.background_energy_multiplier = 0.065+0.935*day
	env.fog_light_color = Color("152543").lerp(Color("c5d2de"),day).lerp(Color("bd7760"),twilight)
