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
var _ignore := 0  # frames disturbed by saving a screenshot


func _ready() -> void:
	DisplayServer.window_set_vsync_mode(DisplayServer.VSYNC_DISABLED)
	get_window().mode = Window.MODE_FULLSCREEN
	main.player.scripted = true


func _process(delta: float) -> void:
	var now := Time.get_ticks_usec()
	_ignore -= 1
	if _total > 2.0 and _last_usec > 0 and _ignore <= 0:  # skip shader warm-up
		var ms := (now - _last_usec) / 1000.0
		_frames.append(ms)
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
		"window": [get_window().size.x, get_window().size.y],
		"render_scale": get_viewport().scaling_3d_scale,
		"driver": RenderingServer.get_current_rendering_driver_name(),
		"frames": _frames.size(),
		"average_fps": snappedf(1000.0 * _frames.size() / sum, 0.1),
		"one_percent_low_fps": snappedf(1000.0 * worst.size() / worst_sum, 0.1),
		"static_memory_mb": snappedf(OS.get_static_memory_usage() / 1048576.0, 1),
		"video_memory_mb": snappedf(Performance.get_monitor(Performance.RENDER_VIDEO_MEM_USED) / 1048576.0, 1),
		"draw_calls": Performance.get_monitor(Performance.RENDER_TOTAL_DRAW_CALLS_IN_FRAME),
		"triangles": Performance.get_monitor(Performance.RENDER_TOTAL_PRIMITIVES_IN_FRAME),
	}
	var file := FileAccess.open("%s/bench.json" % folder, FileAccess.WRITE)
	file.store_string(JSON.stringify(report, "\t"))
	print("BENCH ", JSON.stringify(report))
