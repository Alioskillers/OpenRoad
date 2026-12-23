extends Node3D
## Assembles the scene, applies display settings and runs the benchmark when
## started with: -- --bench [output folder]

## Internal 3D widths for the "sharper picture" setting, on and off.
const SHARP_WIDTH := 2304.0
const SMOOTH_WIDTH := 1728.0

## Set by the benchmark to override the setting; 0 means follow the setting.
var render_width := 0.0

var city := City.new()
var player := Player.new()
var rig := FollowCamera.new()
var hud := Hud.new()
var menu := PauseMenu.new()
var fleet := Fleet.new()


func _ready() -> void:
	add_child(city)
	add_child(player)
	rig.target = player
	add_child(rig)
	fleet.city = city
	fleet.player = player
	fleet.rig = rig
	add_child(fleet)
	add_child(hud)
	hud.fleet = fleet
	menu.city = city
	menu.travel.connect(travel_to)
	add_child(menu)
	hud.city = city
	hud.player = player
	# Start at home.
	var home: Interior = city.interiors["house"]
	place_player(home.centre(), home.global_rotation.y)
	get_window().size_changed.connect(_apply_render_scale)
	Settings.changed.connect(_apply_window_mode)
	Settings.changed.connect(_apply_render_scale)
	var args := OS.get_cmdline_user_args()
	if args.has("--bench"):
		var folder := args[args.find("--bench") + 1] if args.size() > args.find("--bench") + 1 else "user://"
		var bench := Benchmark.new()
		bench.main = self
		bench.folder = folder
		add_child(bench)
	else:
		_apply_window_mode()
		Input.mouse_mode = Input.MOUSE_MODE_CAPTURED
	_apply_render_scale()


func travel_to(id: String) -> void:
	var spot := city.arrival(id)
	place_player(spot.origin, spot.basis.get_euler().y)


## Teleports James, with the camera behind him. yaw 0 looks toward -Z.
func place_player(at: Vector3, yaw: float) -> void:
	fleet.leave(true)
	player.global_position = at
	player.velocity = Vector3.ZERO
	player.rotation.y = yaw
	player.reset_physics_interpolation()
	rig.yaw = yaw
	rig.pitch = -0.18
	rig.snap()


func _notification(what: int) -> void:
	if what == NOTIFICATION_APPLICATION_FOCUS_OUT and not OS.get_cmdline_user_args().has("--bench"):
		if not get_tree().paused:
			menu.toggle()


func _apply_window_mode() -> void:
	var mode := Window.MODE_FULLSCREEN if Settings.get_value("fullscreen") else Window.MODE_WINDOWED
	if get_window().mode != mode:
		get_window().mode = mode


## Renders 3D at a fixed internal width and upscales with MetalFX; UI stays native.
func _apply_render_scale() -> void:
	var viewport := get_viewport()
	var width := render_width if render_width > 0.0 else (SHARP_WIDTH if Settings.get_value("sharp") else SMOOTH_WIDTH)
	var scale_ := clampf(width / maxf(1.0, get_window().size.x), 0.5, 1.0)
	var metal := RenderingServer.get_current_rendering_driver_name() == "metal"
	viewport.scaling_3d_mode = Viewport.SCALING_3D_MODE_METALFX_TEMPORAL if metal \
		else Viewport.SCALING_3D_MODE_FSR2
	viewport.scaling_3d_scale = scale_
