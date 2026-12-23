class_name SwingDoor
extends Node3D
## A hinged door that opens away from whoever approaches and closes behind them.
## Local space: the doorway is centred on the origin and faces +Z.

const HEIGHT := 2.3
const OPEN_ANGLE := deg_to_rad(105.0)

var width := 1.4

var _leaf := AnimatableBody3D.new()
var _sensor := Area3D.new()
var _angle := 0.0
var _target := 0.0


func _ready() -> void:
	_leaf.position = Vector3(-width * 0.5, 0, 0)  # hinge
	_leaf.sync_to_physics = false
	add_child(_leaf)
	var visual: Node3D = (load("res://assets/third_party/city/Door_1.gltf") as PackedScene).instantiate()
	# The kit door is 1 m wide and hinged at its right edge.
	visual.scale = Vector3(width, HEIGHT / 2.2, 1.0)
	visual.position.x = width
	_leaf.add_child(visual)
	var collider := CollisionShape3D.new()
	var shape := BoxShape3D.new()
	shape.size = Vector3(width, HEIGHT, 0.08)
	collider.shape = shape
	collider.position = Vector3(width * 0.5, HEIGHT * 0.5, 0)
	_leaf.add_child(collider)

	var area_shape := CollisionShape3D.new()
	var box := BoxShape3D.new()
	box.size = Vector3(width + 1.0, HEIGHT, 3.6)
	area_shape.shape = box
	area_shape.position.y = HEIGHT * 0.5
	_sensor.add_child(area_shape)
	add_child(_sensor)
	_sensor.body_entered.connect(_on_body_entered)
	_sensor.body_exited.connect(func(_body: Node3D) -> void:
		if not _sensor.get_overlapping_bodies().any(func(b: Node3D) -> bool: return b is Player):
			_target = 0.0
			set_physics_process(true))
	set_physics_process(false)


func _on_body_entered(body: Node3D) -> void:
	if not body is Player:
		return
	if is_zero_approx(_angle):
		_target = OPEN_ANGLE * signf(to_local(body.global_position).z)
	set_physics_process(true)
	# While open it must not shove the player around.
	_leaf.add_collision_exception_with(body)


func _physics_process(delta: float) -> void:
	_angle = move_toward(_angle, _target, delta * 6.0)
	_leaf.rotation.y = _angle
	if is_equal_approx(_angle, _target):
		set_physics_process(false)
