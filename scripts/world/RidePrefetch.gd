extends Node
## Bounded asynchronous reads while the garage is interactive. No timer or
## readiness gate on Ride Now. The normal scene loaders still work on a miss.
const PATHS := [
	"res://scenes/worlds/daldali_slice.scn",
	"res://assets/textures/modular/patna_glass_sign.png",
	"res://assets/textures/modular/patna_glass_sign_emit.png",
	"res://assets/textures/modular/patna_shutter_atlas.png",
	"res://assets/textures/modular/patna_trim_albedo.png",
	"res://assets/textures/modular/patna_trim_normal.png",
	"res://assets/textures/modular/patna_trim_orm.png",
	"res://assets/textures/pbr/asphalt_normal.png",
	"res://assets/textures/pbr/concrete_clean.png",
	"res://assets/textures/pbr/concrete_normal.png",
	"res://assets/textures/pbr/contact_shadow.png",
	"res://assets/textures/pbr/facade_apartment.png",
	"res://assets/textures/pbr/facade_apartment_normal.png",
	"res://assets/textures/pbr/foliage_leaf.png",
	"res://assets/textures/pbr/foliage_normal.png",
	"res://assets/textures/pbr/grass_mottled.png",
	"res://assets/textures/pbr/grass_normal.png",
	"res://assets/textures/pbr/median_by_stripe.png",
	"res://assets/textures/pbr/sand_diara.png",
	"res://assets/textures/pbr/sand_normal.png",
	"res://assets/textures/pbr/water_normal.png",
	"res://assets/textures/hdri/kloofendal_48d_puresky_1k.hdr",
	"res://assets/audio/ambient_gali.wav",
	"res://assets/audio/ambient_highway.wav",
	"res://assets/audio/bike_horn.wav",
	"res://assets/audio/city_ambience.wav",
	"res://assets/audio/clutch_bite_rumble.wav",
	"res://assets/audio/engine_high.wav",
	"res://assets/audio/engine_idle.wav",
	"res://assets/audio/engine_mid.wav",
	"res://assets/audio/engine_stall.wav",
	"res://assets/audio/ganga_breeze.wav",
	"res://assets/audio/gear_clunk.wav",
	"res://assets/audio/gravel_crunch.wav",
	"res://assets/audio/indicator_click.wav",
	"res://assets/audio/kick_crank_fail.wav",
	"res://assets/audio/kick_crank_start.wav",
	"res://assets/audio/starter_crank.wav",
	"res://assets/audio/tire_skid.wav",
	"res://assets/models/props/bougainvillea_bush.glb",
	"res://assets/models/props/bunting_festoon.glb",
	"res://assets/models/props/chai_stall.glb",
	"res://assets/models/props/flex_board_coaching.glb",
	"res://assets/models/props/neem_tree.glb",
	"res://assets/models/props/palm_tree.glb",
	"res://assets/models/props/ped_kurta.glb",
	"res://assets/models/props/ped_saree.glb",
	"res://assets/models/props/ped_shirt.glb",
	"res://assets/models/props/ped_student.glb",
	"res://assets/models/props/pedestrian.glb",
	"res://assets/models/props/peepal_tree.glb",
	"res://assets/models/props/pigeon_bird.glb",
	"res://assets/models/props/plastic_chairs_table.glb",
	"res://assets/models/props/pothole_patch.glb",
	"res://assets/models/props/rto_arch.glb",
	"res://assets/models/props/rto_cone.glb",
	"res://assets/models/props/rto_sensor_pole.glb",
	"res://assets/models/props/shopfront_gali.glb",
	"res://assets/models/props/sitting_cow.glb",
	"res://assets/models/props/speed_breaker.glb",
	"res://assets/models/props/stray_cow.glb",
	"res://assets/models/props/stray_dog.glb",
	"res://assets/models/props/street_light_modern.glb",
	"res://assets/models/props/traffic_signal.glb",
	"res://assets/models/props/vegetable_thela.glb",
	"res://assets/models/props/wooden_ganga_boat.glb",
	"res://assets/models/vehicles/auto_rickshaw.glb",
	"res://assets/models/vehicles/e_rickshaw.glb",
	"res://assets/models/vehicles/fleet/auto_rickshaw_0.glb",
	"res://assets/models/vehicles/fleet/city_scooter_0.glb",
	"res://assets/models/vehicles/fleet/classic_scooter_0.glb",
	"res://assets/models/vehicles/fleet/commuter_0.glb",
	"res://assets/models/vehicles/fleet/cruiser_0.glb",
	"res://assets/models/vehicles/fleet/cycle_rickshaw_0.glb",
	"res://assets/models/vehicles/fleet/e_rickshaw_0.glb",
	"res://assets/models/vehicles/fleet/hatch_0.glb",
	"res://assets/models/vehicles/fleet/indian_bus_0.glb",
	"res://assets/models/vehicles/fleet/indian_truck_0.glb",
	"res://assets/models/vehicles/fleet/palette.png",
	"res://assets/models/vehicles/fleet/sedan_0.glb",
	"res://assets/models/vehicles/fleet/sport_0.glb",
	"res://assets/models/vehicles/fleet/suv_0.glb",
	"res://assets/models/vehicles/fleet/vintage_0.glb",
	"res://assets/models/vehicles/indian_bus.glb",
	"res://assets/models/vehicles/indian_car.glb",
	"res://assets/models/vehicles/indian_truck.glb",
	"res://assets/models/vehicles/moving_scooter_with_rider.glb",
	"res://assets/models/vehicles/parked_scooter.glb",
	"res://assets/textures/asphalt_road.png",
	"res://assets/textures/decals/oil_patch.png",
	"res://assets/textures/decals/paan_stain.png",
	"res://assets/textures/decals/puddle_grime.png",
	"res://assets/textures/gali_cobble_dust.png",
	"res://assets/textures/rto_figure8_sign.png",
]
var pending: Array[String] = []
var retained: Array[Resource] = []
var cursor := 0
var paths: Array = PATHS.duplicate()
var start := Time.get_ticks_msec()
var warm := false

func _ready() -> void:
	name = "RidePrefetch"
	for key in PatnaModularKit.mesh_keys():
		paths.insert(7,PatnaModularKit.MOD_DIR+key+".glb")

func _process(_delta: float) -> void:
	for i in range(pending.size()-1,-1,-1):
		var path := pending[i]
		if ResourceLoader.load_threaded_get_status(path) == ResourceLoader.THREAD_LOAD_IN_PROGRESS:
			continue
		var resource := ResourceLoader.load_threaded_get(path)
		if resource:
			retained.append(resource)
		pending.remove_at(i)
	if cursor>=48 and not warm and not get_parent()._session_active:
		warm = true
		_prime_pipelines()
	while pending.size()<8 and cursor<paths.size():
		var path: String = paths[cursor]
		cursor += 1
		if not ResourceLoader.has_cached(path) and ResourceLoader.exists(path):
			if ResourceLoader.load_threaded_request(path)==OK:
				pending.append(path)
	if pending.is_empty() and cursor==paths.size():
		print("PERF garage prefetch_ms=",Time.get_ticks_msec()-start)
		set_process(false)


# Render representative mesh and material combinations once in an isolated
# target. No gameplay logic or traffic runs in the preview world.
func _prime_pipelines() -> void:
	var vp := SubViewport.new()
	vp.own_world_3d = true
	vp.size = Vector2i(64,64)
	vp.render_target_update_mode = SubViewport.UPDATE_ONCE
	add_child(vp)
	var camera := Camera3D.new()
	camera.position = Vector3(0,1.5,8)
	vp.add_child(camera)
	var light := DirectionalLight3D.new()
	light.shadow_enabled = true
	vp.add_child(light)
	PatnaModularKit.ensure_loaded()
	for key in ["patna_shopfront_a","patna_upper_window_a_lod1"]:
		var mm := MultiMesh.new()
		mm.transform_format = MultiMesh.TRANSFORM_3D
		mm.use_colors = true
		mm.use_custom_data = true
		mm.mesh = PatnaModularKit.get_variant_mesh(key,-1)
		mm.instance_count = 1
		mm.set_instance_transform(0,Transform3D.IDENTITY)
		var item := MultiMeshInstance3D.new()
		item.multimesh = mm
		vp.add_child(item)
	for mat in PatnaMapBuilder._create_materials().values():
		if mat is Material:
			var sample := MeshInstance3D.new()
			sample.mesh = BoxMesh.new()
			sample.material_override = mat
			vp.add_child(sample)
	var slice := load(paths[0]) as PackedScene
	if slice:
		var street := slice.instantiate() as Node3D
		street.process_mode = Node.PROCESS_MODE_DISABLED
		vp.add_child(street)
		street.position = camera.position-PatnaRoadGraph.get_spawn_transform(Vector3.ZERO,"daldali_park","daldali_kabiraj").origin-Vector3.UP
	print("PERF garage prime_ms=",Time.get_ticks_msec()-start)
	await RenderingServer.frame_post_draw
	vp.queue_free()
	print("PERF garage drawn_ms=",Time.get_ticks_msec()-start)
