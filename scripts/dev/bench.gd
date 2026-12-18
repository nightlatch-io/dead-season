extends RefCounted
## Dev benchmark: `devshot.sh <dir> --tutorial --bench[=Low,Balanced,High]`.
## Starts a new game, stands at a few homestead spots at noon in clear
## weather and, for each preset, records GPU render time and frame time over
## a few seconds (vsync off). Prints one BENCH line per preset and saves a
## screenshot per preset into the shots folder. Settings are changed in
## memory only, never saved.

# [player position, camera distance]: by the barn, the lane, the water tower,
# and a wide look over the yard round the farmhouse
const SPOTS := [[Vector3(-22, 0, 14), 24.0], [Vector3(-2, 0, 36), 24.0], [Vector3(20, 0, 10), 24.0], [Vector3(0, 0, 4), 38.0]]
const SECONDS_PER_SPOT := 4.0


static func run(sh: Node, main: Node, arg: String) -> void:
	var presets: PackedStringArray = PackedStringArray(["Low", "Balanced", "Medium", "High", "Ultra"])
	if arg.contains("="):
		presets = arg.get_slice("=", 1).split(",", false)
	main.new_game("mara")
	await sh.wait(3.0)
	var game: Node = sh.get_tree().get_first_node_in_group("game_world")
	Narrator.stop()
	DisplayServer.window_set_vsync_mode(DisplayServer.VSYNC_DISABLED)
	Engine.max_fps = 0
	var vp := sh.get_viewport()
	RenderingServer.viewport_set_measure_render_time(vp.get_viewport_rid(), true)
	var saved := Settings.data.duplicate()
	for p in presets:
		if not Settings.PRESETS.has(p):
			print("BENCH unknown preset ", p)
			continue
		Settings.apply_preset(p)
		for a in OS.get_cmdline_user_args():
			if a.begins_with("--set="):   # --set=film_grain:0,painterly:0 overrides after the preset
				for kv in a.get_slice("=", 1).split(",", false):
					var v: Variant = str_to_var(kv.get_slice(":", 1))
					Settings.data[kv.get_slice(":", 0)] = v if v != null else kv.get_slice(":", 1)
				Settings.changed.emit()
		var gpu: Array[float] = []
		var frame: Array[float] = []
		for i in SPOTS.size():
			GameState.set_time(GameState.day, 11.0 * 60)
			GameState.set_weather("clear")
			game.local_player.global_position = SPOTS[i][0]
			game.cam_dist = float(SPOTS[i][1])
			# keep the walkers off the player so the run is the same every time
			for z in sh.get_tree().get_nodes_in_group("zombies"):
				(z as Node3D).global_position += Vector3(0, -200, 0)
			await sh.wait(1.5)   # let shadows, GI and streaming settle
			var t_end := Time.get_ticks_msec() + int(SECONDS_PER_SPOT * 1000.0)
			var last := Time.get_ticks_usec()
			while Time.get_ticks_msec() < t_end:
				await RenderingServer.frame_post_draw
				var now := Time.get_ticks_usec()
				frame.append(float(now - last) / 1000.0)
				last = now
				gpu.append(RenderingServer.viewport_get_measured_render_time_gpu(vp.get_viewport_rid()))
			await sh.shot("bench_%s%s_%d" % [p.to_lower(), _tag(), i])
		frame.sort()
		gpu.sort()
		var fa := _avg(frame)
		print("BENCH %s: frames=%d avg_frame=%.2fms (%.0f fps) p95_frame=%.2fms avg_gpu=%.2fms p95_gpu=%.2fms" % [
			p, frame.size(), fa, 1000.0 / maxf(fa, 0.001), frame[int(frame.size() * 0.95)], _avg(gpu), gpu[int(gpu.size() * 0.95)]])
	Settings.data = saved
	Settings.changed.emit()


static func _avg(a: Array[float]) -> float:
	var s := 0.0
	for v in a:
		s += v
	return s / maxf(1.0, float(a.size()))


static func _tag() -> String:
	for a in OS.get_cmdline_user_args():
		if a.begins_with("--tag="):
			return "_" + a.get_slice("=", 1)
	return ""
