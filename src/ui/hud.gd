class_name Hud
extends CanvasLayer
## Controls hint and performance overlay. Prompts follow the active device.

var city: City
var player: Player
var fleet: Fleet

var _car := Label.new()
var _prompt := Label.new()
var _was_driving := false

var _where := Label.new()
var _hint := Label.new()
var _stats := Label.new()
var _timer := 0.0


func _ready() -> void:
	for label: Label in [_hint, _stats, _where, _car, _prompt]:
		label.add_theme_font_size_override("font_size", 20)
		label.add_theme_color_override("font_outline_color", Color(0, 0, 0, 0.8))
		label.add_theme_constant_override("outline_size", 6)
		add_child(label)
	_hint.set_anchors_and_offsets_preset(Control.PRESET_BOTTOM_LEFT, Control.PRESET_MODE_MINSIZE, 28)
	_hint.grow_vertical = Control.GROW_DIRECTION_BEGIN
	_stats.position = Vector2(28, 60)
	_car.set_anchors_and_offsets_preset(Control.PRESET_BOTTOM_RIGHT, Control.PRESET_MODE_MINSIZE, 28)
	_car.grow_horizontal = Control.GROW_DIRECTION_BEGIN
	_car.grow_vertical = Control.GROW_DIRECTION_BEGIN
	_car.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	_car.add_theme_font_size_override("font_size", 28)
	_prompt.set_anchors_and_offsets_preset(Control.PRESET_CENTER_BOTTOM, Control.PRESET_MODE_MINSIZE, 150)
	_prompt.grow_horizontal = Control.GROW_DIRECTION_BOTH
	_prompt.add_theme_font_size_override("font_size", 26)
	_where.position = Vector2(28, 20)
	_stats.visible = false
	InputRouter.device_changed.connect(func(_d: int) -> void: refresh())
	InputRouter.bindings_changed.connect(refresh)
	refresh()


func refresh() -> void:
	var on_pad := InputRouter.device != InputRouter.Device.KEYBOARD
	var move := "Left stick" if on_pad else "WASD"
	var look := "Right stick" if on_pad else "Mouse"
	var rows := [
		"%s  Move      %s  Look" % [move, look],
		"%s  Sprint    %s  Jump    %s  Crouch" % [
			InputRouter.prompt("sprint"), InputRouter.prompt("jump"), InputRouter.prompt("crouch")],
		"%s  Menu      %s  Performance" % [
			InputRouter.prompt("pause"), InputRouter.prompt("debug_stats")],
	]
	if fleet and fleet.current:
		rows = [
			"%s  Accelerate      %s  Brake / reverse      %s  Steer" % [InputRouter.prompt("accelerate"),
				InputRouter.prompt("brake"), "Left stick" if on_pad else "A D"],
			"%s  Handbrake      %s  Get out      %s  Look" % [InputRouter.prompt("handbrake"),
				InputRouter.prompt("interact"), look],
			rows[2],
		]
	_hint.text = "\n".join(rows)


func _unhandled_input(event: InputEvent) -> void:
	if event.is_action_pressed("debug_stats"):
		_stats.visible = not _stats.visible


func _process(delta: float) -> void:
	_show_location()
	_show_car()
	_timer -= delta
	if _timer > 0.0 or not _stats.visible:
		return
	_timer = 0.25
	_stats.text = "%d FPS\n%.0f MB memory\n%.0f MB video memory\n%d draw calls\n%.2f M triangles\n%s" % [
		Engine.get_frames_per_second(),
		OS.get_static_memory_usage() / 1048576.0,
		Performance.get_monitor(Performance.RENDER_VIDEO_MEM_USED) / 1048576.0,
		Performance.get_monitor(Performance.RENDER_TOTAL_DRAW_CALLS_IN_FRAME),
		Performance.get_monitor(Performance.RENDER_TOTAL_PRIMITIVES_IN_FRAME) / 1000000.0,
		InputRouter.joypad_summary(),
	]


func _show_car() -> void:
	if fleet == null:
		return
	var car := fleet.current
	if (car != null) != _was_driving:
		_was_driving = car != null
		refresh()
	_prompt.text = fleet.message
	_car.text = "" if car == null else "%s\n%d km/h\nFuel  %d%%\nCondition  %d%%" % [
		car.spec.name, roundi(car.speed_kmh()), ceili(car.fuel_fraction() * 100), ceili(car.health)]


## Names the building James is in.
func _show_location() -> void:
	_where.text = ""
	if city == null:
		return
	for interior: Interior in city.interiors.values():
		var local := interior.to_local(player.global_position)
		if absf(local.x) < interior.width * 0.5 and local.z < interior.front_z() \
				and local.z > interior.front_z() - interior.depth and local.y < Interior.HEIGHT:
			_where.text = interior.title
