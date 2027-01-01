extends SceneTree

## Desktop-only inspector for the Daldali free-roam map (not part of the APK gameplay).
##   godot --path . -s res://tools/map_viewer.gd
##   godot --path . -s res://tools/map_viewer.gd -- --export=C:/some/folder   (top-view tiles)
## Move WASD, down/up Q/E, look: hold right mouse, speed: wheel, Shift fast,
## T top view, P print position, F12 screenshot, Esc quit.

const COLS := 4
const ROWS := 3
const X0 := -520.0
const Z0 := -320.0
const TILE_W := 255.0
const TILE_H := 215.0
const PX_PER_M := 6.0

var _cam: Camera3D
var _origin: Vector3
var _speed := 30.0
var _top := false
var _yaw := 0.0
var _pitch := -0.6


func _init() -> void:
	call_deferred("_run")


func _wait(n: int) -> void:
	for i: int in range(n):
		await process_frame


func _all_nodes() -> Array[Node]:
	var out: Array[Node] = []
	var stack: Array[Node] = [root]
	while not stack.is_empty():
		var n: Node = stack.pop_back()
		stack.append_array(n.get_children())
		out.append(n)
	return out


# Show only the most detailed LOD that exists for each batch, at any distance, without fog or UI.
func _prepare_for_inspection() -> void:
	var lods: Dictionary = {}
	for n: Node in _all_nodes():
		if n is CanvasLayer:
			(n as CanvasLayer).visible = false
		elif n is WorldEnvironment and (n as WorldEnvironment).environment != null:
			(n as WorldEnvironment).environment.fog_enabled = false
			var env := (n as WorldEnvironment).environment
			env.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
			env.ambient_light_color = Color.WHITE
			env.ambient_light_energy = 1.3
			env.adjustment_brightness = 1.25
		elif n is GeometryInstance3D:
			var g := n as GeometryInstance3D
			g.visibility_range_begin = 0.0
			g.visibility_range_end = 0.0
			var nm := str(g.name)
			if nm.length() > 3 and nm.substr(nm.length() - 3, 2) == "_L":
				var key := "%d/%s" % [g.get_parent().get_instance_id(), nm.left(-3)]
				if not lods.has(key):
					lods[key] = []
				(lods[key] as Array).append(g)
	for key: String in lods:
		var list: Array = lods[key]
		list.sort_custom(func(a: Node, b: Node) -> bool: return str(a.name) < str(b.name))
		for i: int in range(list.size()):
			(list[i] as GeometryInstance3D).visible = i == 0


func _run() -> void:
	await _wait(3)
	var main: Node = load("res://scenes/Main.tscn").instantiate()
	root.add_child(main)
	await _wait(5)
	var lessons = load("res://tools/LessonManager.gd")
	var idx := -1
	for i: int in range(lessons.LESSONS.size()):
		if str(lessons.LESSONS[i].get("id", "")) == "FREE_ROAM":
			idx = i
	main._start_session(idx, "DaldaliGali")
	while main._loading_in_progress:
		await process_frame
	await _wait(20)
	_origin = load("res://tools/WorldBuilder.gd").FREE_ROAM_DALDALI_ORIGIN
	main.get("_bike").process_mode = Node.PROCESS_MODE_DISABLED
	_prepare_for_inspection()
	for arg: String in OS.get_cmdline_user_args():
		if arg.begins_with("--export="):
			await _export(arg.trim_prefix("--export="))
			quit()
			return
	_cam = Camera3D.new()
	_cam.far = 3000.0
	root.add_child(_cam)
	_cam.position = _origin + Vector3(0.0, 60.0, 60.0)
	_cam.current = true
	process_frame.connect(_move)
	root.window_input.connect(_on_input)


func _export(dir: String) -> void:
	DirAccess.make_dir_recursive_absolute(dir)
	var vp := SubViewport.new()
	vp.world_3d = root.world_3d
	vp.render_target_update_mode = SubViewport.UPDATE_ALWAYS
	root.add_child(vp)
	var cam := Camera3D.new()
	cam.projection = Camera3D.PROJECTION_ORTHOGONAL
	cam.far = 2000.0
	cam.rotation_degrees = Vector3(-90.0, 0.0, 0.0)
	vp.add_child(cam)
	cam.current = true
	var shots: Array = [["overview", X0 + TILE_W * COLS * 0.5, Z0 + TILE_H * ROWS * 0.5, TILE_W * COLS, TILE_H * ROWS, 2.0]]
	for r: int in range(ROWS):
		for c: int in range(COLS):
			shots.append(["%s%d" % ["ABC"[r], c + 1], X0 + TILE_W * (c + 0.5), Z0 + TILE_H * (r + 0.5), TILE_W, TILE_H, PX_PER_M])
	for s: Array in shots:
		var scale: float = s[5]
		vp.size = Vector2i(int(float(s[3]) * scale), int(float(s[4]) * scale))
		cam.size = float(s[4])
		cam.position = _origin + Vector3(s[1], 600.0, s[2])
		await _wait(6)
		vp.get_texture().get_image().save_png(dir.path_join(str(s[0]) + ".png"))
		print("saved ", s[0])


func _on_input(ev: InputEvent) -> void:
	if ev is InputEventMouseMotion and Input.is_mouse_button_pressed(MOUSE_BUTTON_RIGHT):
		var mm := ev as InputEventMouseMotion
		_yaw -= mm.relative.x * 0.004
		_pitch = clampf(_pitch - mm.relative.y * 0.004, -1.55, 1.55)
	elif ev is InputEventMouseButton and ev.pressed:
		if ev.button_index == MOUSE_BUTTON_WHEEL_UP:
			_speed = minf(_speed * 1.25, 300.0)
		elif ev.button_index == MOUSE_BUTTON_WHEEL_DOWN:
			_speed = maxf(_speed / 1.25, 2.0)
	elif ev is InputEventKey and ev.pressed and not ev.echo:
		match (ev as InputEventKey).keycode:
			KEY_ESCAPE:
				quit()
			KEY_T:
				_top = not _top
				if _top:
					_pitch = -1.5707
					_yaw = 0.0
					_cam.position.y = 150.0
			KEY_P:
				var p := _cam.position - _origin
				print("map position x=%.0f z=%.0f height=%.0f" % [p.x, p.z, p.y])
			KEY_F12:
				var file := "user://shot_%d.png" % Time.get_ticks_msec()
				root.get_viewport().get_texture().get_image().save_png(file)
				print("screenshot: ", ProjectSettings.globalize_path(file))


func _move() -> void:
	_cam.rotation = Vector3(_pitch, _yaw, 0.0)
	var dt := root.get_process_delta_time()
	var dir := Vector3.ZERO
	var fwd := Vector3(-sin(_yaw), 0.0, -cos(_yaw))
	var right := Vector3(cos(_yaw), 0.0, -sin(_yaw))
	if Input.is_physical_key_pressed(KEY_W):
		dir += fwd
	if Input.is_physical_key_pressed(KEY_S):
		dir -= fwd
	if Input.is_physical_key_pressed(KEY_D):
		dir += right
	if Input.is_physical_key_pressed(KEY_A):
		dir -= right
	if Input.is_physical_key_pressed(KEY_E):
		dir += Vector3.UP
	if Input.is_physical_key_pressed(KEY_Q):
		dir += Vector3.DOWN
	var fast := 3.0 if Input.is_physical_key_pressed(KEY_SHIFT) else 1.0
	_cam.position += dir * _speed * fast * dt
