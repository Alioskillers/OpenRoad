class_name Car
extends VehicleBody3D
## One drivable car: suspension and engine, fuel, crash damage, smoke and sound.
## The model comes from tools/build_vehicles.py and faces +Z.

signal crashed(severity: float)

const MODEL := "res://assets/processed/vehicles/%s.glb"
const SPECS := "res://data/vehicles.json"
const REST := 0.18
const STIFFNESS := 45.0
## Speed change in one physics tick above which it counts as a crash (m/s).
const CRASH_DELTA := 2.5

static var _specs := {}
static var _paints := {}
static var _engine_loop: AudioStreamWAV

var kind := "saloon"
var spec: Dictionary
var fuel := 0.0
var health := 100.0
var paint := Color(0.5, 0.04, 0.03)
## True while James is at the wheel.
var driven := false
## Tests drive with these instead of the input map.
var scripted := false
var throttle_input := 0.0
var brake_input := 0.0
var steer_input := 0.0
var handbrake_input := false

var _last_velocity := Vector3.ZERO
var _smoke: CPUParticles3D
var _engine := AudioStreamPlayer3D.new()


static func specs() -> Dictionary:
	if _specs.is_empty():
		_specs = JSON.parse_string(FileAccess.get_file_as_string(SPECS))
	return _specs


static func create(car_kind: String, colour: Color) -> Car:
	var car := Car.new()
	car.kind = car_kind
	car.spec = specs()[car_kind]
	car.paint = colour
	car.fuel = car.spec.tank_litres * 0.6
	return car


func _ready() -> void:
	mass = spec.mass
	center_of_mass_mode = RigidBody3D.CENTER_OF_MASS_MODE_CUSTOM
	center_of_mass = Vector3(0, spec.clearance + 0.15, 0)
	can_sleep = true
	_build_model()
	_build_collision()
	_build_smoke()
	_engine.stream = _engine_stream()
	_engine.unit_size = 6.0
	_engine.max_distance = 60.0
	add_child(_engine)


func forward_speed() -> float:
	return linear_velocity.dot(global_basis.z)


func speed_kmh() -> float:
	return linear_velocity.length() * 3.6


func fuel_fraction() -> float:
	return fuel / spec.tank_litres


## Where James stands to get in: beside the driver's door.
func door_point() -> Vector3:
	return to_global(Vector3(spec.width * 0.5 + 0.55, 0.3, spec.seat_z))


func start() -> void:
	driven = true
	freeze = false
	sleeping = false
	_last_velocity = linear_velocity
	_engine.play()


func stop() -> void:
	driven = false
	throttle_input = 0.0
	brake_input = 0.0
	steer_input = 0.0
	_engine.stop()


## Moves the car without the jump being mistaken for a crash.
func place(at: Vector3, yaw: float) -> void:
	global_transform = Transform3D(Basis(Vector3.UP, yaw), at)
	linear_velocity = Vector3.ZERO
	angular_velocity = Vector3.ZERO
	_last_velocity = Vector3.ZERO
	reset_physics_interpolation()


func _physics_process(delta: float) -> void:
	_check_crash()
	if driven and not scripted:
		throttle_input = Input.get_action_strength("accelerate")
		brake_input = Input.get_action_strength("brake")
		steer_input = Input.get_axis("move_right", "move_left")
		handbrake_input = Input.is_action_pressed("handbrake")

	var speed := forward_speed()
	var running := driven and fuel > 0.0 and health > 0.0
	# A battered engine loses power.
	var power: float = spec.engine * clampf(health / 60.0, 0.35, 1.0)
	var top: float = spec.top_speed_kmh / 3.6
	var drive := 0.0
	var stopping := 0.0
	if not driven:
		stopping = spec.brake
	elif throttle_input > 0.0:
		if speed < -1.0:
			stopping = spec.brake * throttle_input
		elif running:
			drive = power * throttle_input * clampf(1.0 - pow(maxf(speed, 0.0) / top, 2.0), 0.0, 1.0)
	elif brake_input > 0.0:
		if speed > 1.0:
			stopping = spec.brake * brake_input
		elif running and speed > -8.0:
			drive = -power * 0.5 * brake_input
	else:
		stopping = spec.brake * 0.06  # engine braking
	engine_force = drive
	brake = maxf(stopping, spec.brake if handbrake_input and driven else 0.0)
	for wheel: VehicleWheel3D in find_children("*", "VehicleWheel3D", false, false):
		if not wheel.use_as_steering:
			# A locked rear axle lets the tail slide out.
			wheel.wheel_friction_slip = 1.2 if handbrake_input and driven else 3.2

	# Less steering lock at speed keeps the car controllable.
	var lock: float = spec.steer / (1.0 + absf(speed) / 16.0)
	steering = move_toward(steering, steer_input * lock, delta * 2.2)

	if running:
		var load_ := 0.15 + absf(drive) / float(spec.engine)
		fuel = maxf(0.0, fuel - spec.litres_per_minute / 60.0 * load_ * delta)
		var rpm := fmod(absf(speed), 11.0) / 11.0 * 0.6 + mini(int(absf(speed) / 11.0), 4) * 0.2
		_engine.pitch_scale = 0.75 + rpm + throttle_input * 0.15
		_engine.volume_db = -14.0 + throttle_input * 6.0
	elif driven:
		_engine.volume_db = -60.0


func damage(amount: float) -> void:
	health = clampf(health - amount, 0.0, 100.0)
	_smoke.emitting = health < 40.0


func repair(amount: float) -> void:
	damage(-amount)


func refuel(litres: float) -> void:
	fuel = minf(spec.tank_litres, fuel + litres)


func _check_crash() -> void:
	if freeze:
		return
	var change := (linear_velocity - _last_velocity).length()
	_last_velocity = linear_velocity
	if change > CRASH_DELTA:
		var severity := change - CRASH_DELTA
		damage(severity * 6.0)
		if driven:
			InputRouter.rumble(0.4, clampf(severity / 8.0, 0.2, 1.0), 0.25)
		crashed.emit(severity)


func _build_model() -> void:
	var model: Node3D = (load(MODEL % kind) as PackedScene).instantiate()
	for mesh: MeshInstance3D in model.find_children("*", "MeshInstance3D", true, false):
		mesh.visibility_range_end = 180.0
		for i in mesh.mesh.get_surface_count():
			var material := mesh.mesh.surface_get_material(i)
			if material.resource_name == "paint":
				mesh.set_surface_override_material(i, _paint(material, paint))
	var radius: float = spec.wheel_radius
	var sag := 9.8 / (4.0 * STIFFNESS)
	for end in ["f", "r"]:
		for hand in ["l", "r"]:
			var visual: Node3D = model.find_child("wheel_%s%s" % [end, hand], true, false)
			var wheel := VehicleWheel3D.new()
			wheel.position = visual.position + Vector3(0, REST - sag, 0)
			wheel.wheel_radius = radius
			wheel.wheel_rest_length = REST
			wheel.suspension_travel = 0.2
			wheel.suspension_stiffness = STIFFNESS
			wheel.suspension_max_force = spec.mass * 30.0
			wheel.damping_compression = 3.5
			wheel.damping_relaxation = 4.5
			wheel.wheel_friction_slip = 3.2
			wheel.wheel_roll_influence = 0.25
			wheel.use_as_steering = end == "f"
			wheel.use_as_traction = end == "r"
			visual.get_parent().remove_child(visual)
			visual.owner = null
			visual.position = Vector3.ZERO
			wheel.add_child(visual)
			add_child(wheel)
	add_child(model)


func _paint(source: Material, colour: Color) -> Material:
	var key := colour.to_html()
	if not _paints.has(key):
		var copy := source.duplicate() as BaseMaterial3D
		copy.albedo_color = colour
		copy.clearcoat_enabled = true
		copy.clearcoat = 0.6
		_paints[key] = copy
	return _paints[key]


func _build_collision() -> void:
	var belt: float = spec.belt[spec.belt.size() / 2][1]
	var roof := 0.0
	for point: Array in spec.cabin:
		roof = maxf(roof, point[1])
	var floor_height: float = spec.clearance + 0.08
	_box(Vector3(spec.width, belt - floor_height, spec.length), Vector3(0, (belt + floor_height) * 0.5, 0))
	var first: float = spec.cabin[0][0]
	var last: float = spec.cabin[spec.cabin.size() - 1][0]
	_box(Vector3(spec.width * 0.75, roof - belt, spec.length * (last - first) * 0.75),
		Vector3(0, (roof + belt) * 0.5, spec.length * (0.5 - (first + last) * 0.5)))


func _box(size: Vector3, at: Vector3) -> void:
	var shape := BoxShape3D.new()
	shape.size = size
	var collider := CollisionShape3D.new()
	collider.shape = shape
	collider.position = at
	add_child(collider)


func _build_smoke() -> void:
	_smoke = CPUParticles3D.new()
	_smoke.position = Vector3(0, 1.0, spec.length * 0.38)
	_smoke.emitting = false
	_smoke.amount = 24
	_smoke.lifetime = 1.8
	_smoke.direction = Vector3.UP
	_smoke.spread = 20.0
	_smoke.gravity = Vector3(0, 0.6, 0)
	_smoke.initial_velocity_min = 0.5
	_smoke.initial_velocity_max = 1.1
	_smoke.scale_amount_min = 0.5
	_smoke.scale_amount_max = 1.4
	_smoke.local_coords = false
	var puff := SphereMesh.new()
	puff.radius = 0.18
	puff.height = 0.36
	puff.radial_segments = 8
	puff.rings = 4
	var material := StandardMaterial3D.new()
	material.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	material.albedo_color = Color(0.2, 0.2, 0.2, 0.35)
	material.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	puff.material = material
	_smoke.mesh = puff
	add_child(_smoke)


## A short seamless engine note, generated so no recording is needed.
static func _engine_stream() -> AudioStreamWAV:
	if _engine_loop != null:
		return _engine_loop
	const RATE := 22050
	const BASE := 50.0  # Hz; the loop holds whole cycles, so it has no click
	var samples := int(RATE / BASE) * 10
	var data := PackedByteArray()
	data.resize(samples * 2)
	var rng := RandomNumberGenerator.new()
	rng.seed = 4
	for i in samples:
		var phase := TAU * 10.0 * i / samples
		var value := sin(phase) * 0.45 + sin(phase * 2.0 + 0.7) * 0.3 + sin(phase * 3.0) * 0.12 \
			+ sin(phase * 0.5) * 0.2 + rng.randf_range(-0.06, 0.06)
		data.encode_s16(i * 2, int(clampf(value * 0.6, -1.0, 1.0) * 32767))
	_engine_loop = AudioStreamWAV.new()
	_engine_loop.format = AudioStreamWAV.FORMAT_16_BITS
	_engine_loop.mix_rate = RATE
	_engine_loop.data = data
	_engine_loop.loop_mode = AudioStreamWAV.LOOP_FORWARD
	_engine_loop.loop_end = samples
	return _engine_loop
