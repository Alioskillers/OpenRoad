class_name Benchmark
extends Node
## Drives James around the yard, records frame times and saves screenshots.

## [seconds, stick, sprint, camera yaw degrees]
const ROUTE := [
	[3.0, Vector2.ZERO, false, 0.0],
	[2.0, Vector2(0, -1), false, 0.0],
	[2.0, Vector2(1, 0), false, 30.0],
	[3.0, Vector2(0, -1), true, 90.0],
	[3.0, Vector2(0, -1), true, 200.0],
	[3.0, Vector2(0, -0.4), false, 320.0],
]

var main: Node3D
var folder := "user://"

var _step := 0
var _time := 0.0
var _total := 0.0
var _frames: Array[float] = []
var _last_usec := 0
var _shots := 0
var _draws := 0.0
var _triangles := 0.0
var _peak_triangles := 0.0
var _hidden := 0.0  # seconds the window could not be drawn
var _ignore := 0  # frames disturbed by saving a screenshot


func _ready() -> void:
	# Optional overrides for tuning: --lod <pixels> --shadows <metres>
	var args := OS.get_cmdline_user_args()
	if args.has("--width"):
		main.render_width = float(args[args.find("--width") + 1])
		main._apply_render_scale()
	if args.has("--no-ssr"):
		for world: WorldEnvironment in main.find_children("*", "WorldEnvironment", true, false):
			world.environment.ssr_enabled = false
	# Single effects off, to see what each costs: --off ssao|glow|fog|shadows
	if args.has("--off"):
		var effect: String = args[args.find("--off") + 1]
		for world: WorldEnvironment in main.find_children("*", "WorldEnvironment", true, false):
			if effect != "shadows":
				world.environment.set(effect + "_enabled", false)
		if effect == "shadows":
			for sun: DirectionalLight3D in main.find_children("*", "DirectionalLight3D", true, false):
				sun.shadow_enabled = false
	if args.has("--lod"):
		get_viewport().mesh_lod_threshold = float(args[args.find("--lod") + 1])
	if args.has("--shadows"):
		for sun: DirectionalLight3D in main.find_children("*", "DirectionalLight3D", true, false):
			sun.directional_shadow_max_distance = float(args[args.find("--shadows") + 1])
	DisplayServer.window_set_vsync_mode(DisplayServer.VSYNC_DISABLED)
	get_window().mode = Window.MODE_FULLSCREEN
	get_window().always_on_top = true  # macOS stops drawing covered windows
	main.player.scripted = true
	# Start on the avenue, looking across downtown.
	main.place_player(Vector3(2.0, 0.1, 150.0), 0.0)


func _process(delta: float) -> void:
	# A covered window is not rendered, so its "frames" would be fiction: wait.
	if not DisplayServer.window_can_draw():
		main.player.scripted_move = Vector2.ZERO
		_hidden += delta
		_ignore = 4
		if _hidden > 90.0:
			print("BENCH FAILED: the game window stayed covered")
			get_tree().quit(1)
		return
	var now := Time.get_ticks_usec()
	_ignore -= 1
	if _total > 2.0 and _last_usec > 0 and _ignore <= 0:  # skip shader warm-up
		var ms := (now - _last_usec) / 1000.0
		_frames.append(ms)
		_draws += Performance.get_monitor(Performance.RENDER_TOTAL_DRAW_CALLS_IN_FRAME)
		var triangles := Performance.get_monitor(Performance.RENDER_TOTAL_PRIMITIVES_IN_FRAME)
		_triangles += triangles
		_peak_triangles = maxf(_peak_triangles, triangles)
		if ms > 25.0:
			print("SLOW %.0f ms at %.2f s (step %d)" % [ms, _total, _step])
	_last_usec = now
	_time += delta
	_total += delta
	var step: Array = ROUTE[_step]
	main.player.scripted_move = step[1]
	main.player.scripted_sprint = step[2]
	main.rig.yaw = lerp_angle(main.rig.yaw, deg_to_rad(step[3]), 1.0 - exp(-4.0 * delta))
	if _time >= step[0]:
		_time = 0.0
		_capture()
		_step += 1
		_ignore = 4
		if _step >= ROUTE.size():
			_report()
			set_process(false)
			get_tree().quit()


func _capture() -> void:
	_shots += 1
	get_viewport().get_texture().get_image().save_png("%s/shot_%d.png" % [folder, _shots])


func _report() -> void:
	_frames.sort()
	var sum := 0.0
	for ms in _frames:
		sum += ms
	var worst := _frames.slice(int(_frames.size() * 0.99))
	var worst_sum := 0.0
	for ms in worst:
		worst_sum += ms
	var report := {
		"seconds_window_hidden": snappedf(_hidden, 0.1),
		"window": [get_window().size.x, get_window().size.y],
		"render_scale": get_viewport().scaling_3d_scale,
		"driver": RenderingServer.get_current_rendering_driver_name(),
		"frames": _frames.size(),
		"average_fps": snappedf(1000.0 * _frames.size() / sum, 0.1),
		"one_percent_low_fps": snappedf(1000.0 * worst.size() / worst_sum, 0.1),
		"static_memory_mb": snappedf(OS.get_static_memory_usage() / 1048576.0, 1),
		"video_memory_mb": snappedf(Performance.get_monitor(Performance.RENDER_VIDEO_MEM_USED) / 1048576.0, 1),
		"average_draw_calls": roundi(_draws / _frames.size()),
		"average_triangles": roundi(_triangles / _frames.size()),
		"peak_triangles": roundi(_peak_triangles),
	}
	var file := FileAccess.open("%s/bench.json" % folder, FileAccess.WRITE)
	file.store_string(JSON.stringify(report, "\t"))
	print("BENCH ", JSON.stringify(report))
