class_name Player
extends CharacterBody3D
## James on foot: walk, run, sprint, jump and crouch, relative to the camera.

signal landed(fall_speed: float)

enum State { IDLE, WALK, RUN, SPRINT, CROUCH, JUMP, LAND }

const WALK_SPEED := 1.6
const RUN_SPEED := 4.0
const SPRINT_SPEED := 6.8
const CROUCH_SPEED := 1.4
const JUMP_VELOCITY := 4.6
const ACCELERATION := 14.0
const AIR_ACCELERATION := 2.5
const TURN_RATE := 12.0
const STAND_HEIGHT := 1.8
const CROUCH_HEIGHT := 1.2
const RADIUS := 0.32
const STEP_HEIGHT := 0.35

var state := State.IDLE
var crouching := false
## James is in a car: hidden, without collision, moved by the Fleet.
var driving := false
## Set by the camera every frame: the yaw that "forward" refers to.
var view_yaw := 0.0
## Tests and benchmarks drive the player with these instead of the input map.
var scripted := false
var scripted_move := Vector2.ZERO
var scripted_sprint := false

var model: CharacterModel
var _shape := CapsuleShape3D.new()
var _collider := CollisionShape3D.new()
var _land_time := 0.0
var _was_on_floor := true
var _fall_speed := 0.0


func _ready() -> void:
	_shape.radius = RADIUS
	_shape.height = STAND_HEIGHT
	_collider.shape = _shape
	_collider.position.y = STAND_HEIGHT * 0.5
	add_child(_collider)
	model = CharacterModel.create("james")
	add_child(model)
	floor_snap_length = STEP_HEIGHT
	floor_max_angle = deg_to_rad(50.0)


func _unhandled_input(event: InputEvent) -> void:
	if event.is_action_pressed("crouch") and not driving:
		set_crouching(not crouching)


func set_driving(value: bool) -> void:
	if value:
		set_crouching(false)
	driving = value
	visible = not value
	if value:
		_collider.disabled = true
		set_physics_process(false)
		return
	# Physics sees a teleport as a very fast movement that would fling the car,
	# so James only becomes solid again once he has arrived beside it.
	for i in 2:
		await get_tree().physics_frame
	if not driving:
		_collider.disabled = false
		set_physics_process(true)


func set_crouching(value: bool) -> void:
	if value == crouching or (not value and not _can_stand()):
		return
	crouching = value
	var height := CROUCH_HEIGHT if crouching else STAND_HEIGHT
	_shape.height = height
	_collider.position.y = height * 0.5


func _physics_process(delta: float) -> void:
	var stick := scripted_move if scripted else Input.get_vector(
		"move_left", "move_right", "move_forward", "move_back")
	var sprinting := scripted_sprint if scripted else Input.is_action_pressed("sprint")
	var direction := Vector3(stick.x, 0.0, stick.y).rotated(Vector3.UP, view_yaw)
	var amount := minf(stick.length(), 1.0)
	if amount > 0.01:
		direction = direction.normalized()

	if sprinting and crouching and amount > 0.5:
		set_crouching(false)
	var target_speed := speed_for(amount, sprinting, crouching,
		not scripted and Input.is_action_pressed("walk"))

	var grounded := is_on_floor()
	var rate := ACCELERATION if grounded else AIR_ACCELERATION
	var horizontal := Vector3(velocity.x, 0.0, velocity.z).move_toward(
		direction * target_speed, rate * delta)
	velocity.x = horizontal.x
	velocity.z = horizontal.z

	if not grounded:
		velocity += get_gravity() * delta
		_fall_speed = maxf(_fall_speed, -velocity.y)
	var jumped := false
	if grounded and not scripted and Input.is_action_just_pressed("jump"):
		if crouching:
			set_crouching(false)
		else:
			velocity.y = JUMP_VELOCITY
			jumped = true

	if amount > 0.01:
		rotation.y = lerp_angle(rotation.y, atan2(-direction.x, -direction.z), 1.0 - exp(-TURN_RATE * delta))

	if grounded and not jumped and horizontal.length() > 0.1:
		_step_up(horizontal * delta)
	move_and_slide()
	_push_props()
	_update_state(delta, jumped)


static func speed_for(amount: float, sprinting: bool, crouched: bool, walking: bool) -> float:
	if amount <= 0.01:
		return 0.0
	if crouched:
		return CROUCH_SPEED * amount
	if sprinting:
		return SPRINT_SPEED
	if walking or amount < 0.55:
		return WALK_SPEED
	return RUN_SPEED


func _update_state(delta: float, jumped: bool) -> void:
	var on_floor := is_on_floor() and not jumped
	var speed := Vector2(velocity.x, velocity.z).length()
	if on_floor and not _was_on_floor:
		if _fall_speed > 3.0:
			_land_time = 0.22
			InputRouter.rumble(0.2, clampf(_fall_speed / 14.0, 0.1, 1.0), 0.18)
		landed.emit(_fall_speed)
		_fall_speed = 0.0
	_was_on_floor = on_floor
	_land_time = maxf(0.0, _land_time - delta)

	if not on_floor and (jumped or _fall_speed > 2.0):
		state = State.JUMP
		model.play("jump_air" if velocity.y < 2.0 else "jump_start", 0.12)
	elif _land_time > 0.0 and speed < 1.0:
		state = State.LAND
		model.play("jump_land", 0.08, 1.6)
	elif crouching:
		state = State.CROUCH
		if speed > 0.2:
			model.play_locomotion("crouch_walk", speed)
		else:
			model.play("crouch_idle")
	elif speed < 0.2:
		state = State.IDLE
		model.play("idle")
	elif speed < 2.4:
		state = State.WALK
		model.play_locomotion("walk", speed)
	elif speed < 5.2:
		state = State.RUN
		model.play_locomotion("run", speed)
	else:
		state = State.SPRINT
		model.play_locomotion("sprint", speed)


func _can_stand() -> bool:
	var query := PhysicsShapeQueryParameters3D.new()
	var probe := CapsuleShape3D.new()
	probe.radius = RADIUS * 0.95
	probe.height = STAND_HEIGHT - 0.1
	query.shape = probe
	query.transform = Transform3D(Basis.IDENTITY, global_position + Vector3.UP * (STAND_HEIGHT * 0.5 + 0.05))
	query.exclude = [get_rid()]
	return get_world_3d().direct_space_state.intersect_shape(query, 1).is_empty()


## Lets James walk up kerbs and stairs instead of stopping at them.
func _step_up(motion: Vector3) -> void:
	var from := global_transform
	if not test_move(from, motion):
		return
	var lift := Vector3.UP * STEP_HEIGHT
	if test_move(from, lift):
		return
	var raised := from.translated(lift)
	var ahead := motion.normalized() * maxf(motion.length(), RADIUS * 0.5)
	if test_move(raised, ahead):
		return
	var collision := KinematicCollision3D.new()
	if test_move(raised.translated(ahead), -lift, collision):
		if collision.get_normal().angle_to(Vector3.UP) <= floor_max_angle:
			global_position += lift + collision.get_travel()


func _push_props() -> void:
	for i in get_slide_collision_count():
		var hit := get_slide_collision(i)
		var body := hit.get_collider() as RigidBody3D
		if body:
			var push := -hit.get_normal()
			push.y = 0.0
			body.apply_impulse(push * minf(body.mass, 20.0) * 0.12, hit.get_position() - body.global_position)
