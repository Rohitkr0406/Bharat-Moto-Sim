extends SceneTree

# Exercise actual session construction and restart, including the config swap
# when the bike enters the tree. Both controllers must use the same drivetrain.
func _initialize() -> void:
	call_deferred("run")

func run() -> void:
	var main = load("res://scenes/Main.tscn").instantiate()
	root.add_child(main)
	await process_frame
	var ok: bool = main._native_bike
	for native in [true, false]:
		if not native:
			main._native_bike = false
		main._start_session(LessonManager.get_free_roam_lesson_index(), "DaldaliGali")
		var deadline := Time.get_ticks_msec() + 60000
		while not main._session_active or main._loading_in_progress:
			if Time.get_ticks_msec() > deadline:
				quit(1)
				return
			await process_frame
		for i in 45:
			await process_frame
		for restart in [false, true]:
			if restart:
				main._restart_session()
				await physics_frame
			ok = ok and main._input.bike_body == main._bike and main._bike.use_native == native
			ok = ok and main._bike.drivetrain.use_native == native
			ok = ok and main._bike.drivetrain.config == main._bike.config
		main._teardown_session()
		for i in 5:
			await process_frame
	print("N8 session start and restart parity ",ok)
	quit(0 if ok else 1)
