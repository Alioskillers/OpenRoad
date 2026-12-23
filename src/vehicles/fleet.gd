class_name Fleet
extends Node3D
## Every parked car in the city, James getting in and out, and the services:
## fuel at the station pumps and repairs outside the auto shop.

const COLOURS := [Color(0.52, 0.03, 0.02), Color(0.03, 0.12, 0.38), Color(0.75, 0.76, 0.78),
	Color(0.02, 0.02, 0.025), Color(0.85, 0.55, 0.03), Color(0.04, 0.24, 0.15), Color(0.55, 0.57, 0.6),
	Color(0.9, 0.9, 0.88)]
const PARKED := 20
## One of each class waits outside James's house.
const AT_HOME := ["impala", "porsche_930", "silverado", "express_van"]
## Kept off the street until the police arrive.
const RESERVED := ["police_caprice"]
## Cars further than this from James are frozen: they cost no physics time.
const AWAKE_DISTANCE := 45.0
const LITRES_PER_SECOND := 6.0
const REPAIR_PER_SECOND := 12.0

var city: City
var player: Player
var rig: FollowCamera

var cars: Array[Car] = []
var current: Car
## What the HUD shows: an action prompt, or a service in progress.
var message := ""

var _driver: CharacterModel
var _timer := 0.0


func _ready() -> void:
	_driver = CharacterModel.create("james")
	_driver.visible = false
	add_child(_driver)
	_park_cars()


## Adds a car standing on the road. yaw 0 points it toward +Z.
func spawn(kind: String, at: Vector3, yaw: float, colour: Color) -> Car:
	var car := Car.create(kind, colour)
	car.position = at
	car.rotation.y = yaw
	car.freeze = true
	add_child(car)
	cars.append(car)
	return car


func nearest(to: Vector3, reach: float) -> Car:
	var best: Car = null
	var best_distance := reach
	for car in cars:
		var distance := minf(to.distance_to(car.door_point()),
			to.distance_to(car.global_position) - car.spec.width * 0.5)
		if distance < best_distance:
			best_distance = distance
			best = car
	return best


func enter(car: Car) -> void:
	current = car
	car.start()
	player.set_driving(true)
	_driver.reparent(car, false)
	_driver.position = Vector3(0.38, car.spec.seat_height, car.spec.seat_z)
	_driver.rotation = Vector3(0, PI, 0)
	_driver.scale = Vector3.ONE * float(car.spec.driver_scale)
	_driver.visible = true
	_driver.play("drive", 0.0)
	rig.follow_car(car)


## Returns false if James cannot get out here or the car is still moving.
func leave(force := false) -> bool:
	if current == null:
		return true
	if not force and current.linear_velocity.length() > 3.0:
		return false
	var spot := _exit_spot(current)
	if spot == Vector3.INF:
		if not force:
			return false
		spot = current.global_position + Vector3.UP * 2.0
	current.stop()
	_driver.reparent(self, false)
	_driver.visible = false
	player.global_position = spot
	player.velocity = Vector3.ZERO
	player.rotation.y = current.global_rotation.y + PI
	player.set_driving(false)
	player.reset_physics_interpolation()
	rig.follow_car(null)
	current = null
	return true


func _unhandled_input(event: InputEvent) -> void:
	if not event.is_action_pressed("interact"):
		return
	if current:
		leave()
	else:
		var car := nearest(player.global_position, 1.8)
		if car:
			enter(car)


func _physics_process(delta: float) -> void:
	message = ""
	if current:
		player.global_position = current.global_position
		_serve(current, delta)
	else:
		var car := nearest(player.global_position, 1.8)
		if car:
			message = "%s  Get in the %s" % [InputRouter.prompt("interact"), car.spec.name]
	_timer -= delta
	if _timer <= 0.0:
		_timer = 0.3
		for car in cars:
			if car != current:
				var far := car.global_position.distance_to(player.global_position) > AWAKE_DISTANCE
				# Only freeze a car that has come to rest on its wheels.
				car.freeze = far and car.linear_velocity.length() < 0.3


## Where the pumps stand and where repairs happen.
func pump_points() -> Array[Vector3]:
	var station: Interior = city.interiors["gas"]
	return [station.to_global(Vector3(-5, 0, -3.6)), station.to_global(Vector3(5, 0, -3.6))]


func repair_point() -> Vector3:
	return (city.interiors["auto"] as Interior).to_global(Vector3(6.5, 0, 3.0))


func _serve(car: Car, delta: float) -> void:
	var stopped := car.linear_velocity.length() < 0.6
	for pump in pump_points():
		if _flat_distance(car.global_position, pump) < 3.4:
			if not stopped:
				message = "Stop to refuel"
			elif car.fuel_fraction() < 0.995:
				car.refuel(LITRES_PER_SECOND * delta)
				message = "Refuelling  %d%%" % int(car.fuel_fraction() * 100)
			else:
				message = "Tank full"
			return
	if _flat_distance(car.global_position, repair_point()) < 4.5:
		if not stopped:
			message = "Stop to repair"
		elif car.health < 99.5:
			car.repair(REPAIR_PER_SECOND * delta)
			message = "Repairing  %d%%" % int(car.health)
		else:
			message = "No damage to repair"
	elif car.fuel <= 0.0:
		message = "Out of fuel"
	elif car.health <= 0.0:
		message = "The engine is wrecked"


static func _flat_distance(a: Vector3, b: Vector3) -> float:
	return Vector2(a.x - b.x, a.z - b.z).length()


## A clear place to stand: driver's side first, then the other sides.
func _exit_spot(car: Car) -> Vector3:
	var side: float = car.spec.width * 0.5 + 0.7
	var end: float = car.spec.length * 0.5 + 0.8
	var shape := CapsuleShape3D.new()
	shape.radius = Player.RADIUS
	shape.height = Player.STAND_HEIGHT - 0.2
	var space := get_world_3d().direct_space_state
	for offset: Vector3 in [Vector3(side, 0, 0), Vector3(-side, 0, 0), Vector3(0, 0, -end), Vector3(0, 0, end)]:
		var at := car.to_global(offset)
		var ray := PhysicsRayQueryParameters3D.create(at + Vector3.UP * 2.0, at + Vector3.DOWN * 3.0, 1,
			[car.get_rid()])
		var ground := space.intersect_ray(ray)
		if ground.is_empty() or ground.position.y > car.global_position.y + 0.8:
			continue
		var query := PhysicsShapeQueryParameters3D.new()
		query.shape = shape
		query.transform = Transform3D(Basis.IDENTITY, ground.position + Vector3.UP * (Player.STAND_HEIGHT * 0.5 + 0.05))
		query.exclude = [player.get_rid()]
		if space.intersect_shape(query, 1).is_empty():
			return ground.position + Vector3.UP * 0.05
	return Vector3.INF


func _park_cars() -> void:
	var layout := city.layout
	var rng := RandomNumberGenerator.new()
	rng.seed = int(layout.data.seed) + 21
	var home: Vector3 = city.arrival("house").origin
	var kerb: float = layout.data.street.asphalt * 0.5 - 1.15
	# One of each near home, along the street outside the front door.
	var road: float = layout.line(6)
	for i in AT_HOME.size():
		spawn(AT_HOME[i], Vector3(home.x - 4.0 + i * 8.0, 0.1, road - kerb), PI / 2, COLOURS[i])
	# Every other model gets parked somewhere before any repeats.
	var kinds := Car.specs().keys().filter(
		func(kind: String) -> bool: return not kind in AT_HOME and not kind in RESERVED)
	# The rest are scattered along other streets.
	var taken := []
	while taken.size() < PARKED:
		var line := rng.randi_range(1, layout.blocks - 1)
		var segment := rng.randi_range(1, layout.blocks - 2)
		if line == 6 or taken.has(Vector2i(line, segment)) or layout.road(line) != layout.data.street:
			continue
		taken.append(Vector2i(line, segment))
		var along := layout.line(segment) + rng.randf_range(16.0, layout.pitch - 16.0)
		var side := -1.0 if rng.randf() < 0.5 else 1.0
		var across := layout.line(line) + side * kerb
		var east_west := rng.randf() < 0.5
		var at := Vector3(along, 0.1, across) if east_west else Vector3(across, 0.1, along)
		var yaw := (PI / 2 if east_west else 0.0) + (PI if side > 0.0 else 0.0)
		spawn(kinds[(taken.size() - 1) % kinds.size()], at, yaw, COLOURS[rng.randi() % COLOURS.size()])
