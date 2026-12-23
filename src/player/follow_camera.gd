class_name FollowCamera
extends Node3D
## Third-person orbit camera with wall avoidance.

const DISTANCE := 3.6
const SHOULDER := 0.35
const PITCH_MIN := -1.2
const PITCH_MAX := 0.9

var target: Player
var yaw := 0.0
var pitch := -0.18

var camera := Camera3D.new()
var _arm := SpringArm3D.new()


func _ready() -> void:
	physics_interpolation_mode = Node.PHYSICS_INTERPOLATION_MODE_OFF
	var probe := SphereShape3D.new()
	probe.radius = 0.22
	_arm.shape = probe
	_arm.spring_length = DISTANCE
	_arm.margin = 0.05
	_arm.add_excluded_object(target.get_rid())
	add_child(_arm)
	camera.fov = 68.0
	camera.near = 0.1
	camera.far = 1500.0
	camera.h_offset = SHOULDER
	_arm.add_child(camera)
	camera.make_current()
	yaw = target.rotation.y
	global_position = _anchor()


func _unhandled_input(event: InputEvent) -> void:
	if event is InputEventMouseMotion and Input.mouse_mode == Input.MOUSE_MODE_CAPTURED:
		var sensitivity: float = Settings.get_value("mouse_sensitivity")
		turn(-event.relative.x * sensitivity, -event.relative.y * sensitivity)
	elif event.is_action_pressed("camera_reset"):
		yaw = target.rotation.y
		pitch = -0.18


func turn(yaw_delta: float, pitch_delta: float) -> void:
	if Settings.get_value("invert_y"):
		pitch_delta = -pitch_delta
	yaw = wrapf(yaw + yaw_delta, -PI, PI)
	pitch = clampf(pitch + pitch_delta, PITCH_MIN, PITCH_MAX)


func _process(delta: float) -> void:
	var look := Input.get_vector("look_left", "look_right", "look_up", "look_down")
	if look != Vector2.ZERO:
		# Squared response gives fine control near the centre of the stick.
		var shaped := look * look.length()
		var speed: float = Settings.get_value("stick_sensitivity") * delta
		turn(-shaped.x * speed, -shaped.y * speed * 0.7)
	global_position = global_position.lerp(_anchor(), 1.0 - exp(-18.0 * delta))
	rotation = Vector3(pitch, yaw, 0.0)
	target.view_yaw = yaw


func _anchor() -> Vector3:
	var height := 1.15 if target.crouching else 1.55
	return target.get_global_transform_interpolated().origin + Vector3.UP * height
