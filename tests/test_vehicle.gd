extends "res://tests/case.gd"

## A flat floor with one car standing on it.
func _car(kind := "impala"):
	var floor_body := StaticBody3D.new()
	var shape := CollisionShape3D.new()
	var box := BoxShape3D.new()
	box.size = Vector3(600, 1, 600)
	shape.shape = box
	shape.position.y = -0.5
	floor_body.add_child(shape)
	add(floor_body)
	var car = load("res://src/vehicles/car.gd").create(kind, Color.RED)
	car.position.y = 0.1
	add(car)
	car.scripted = true
	await physics_frames(60)
	car.start()
	return car

func test_every_car_rests_upright_accelerates_and_brakes() -> void:
	for kind: String in load("res://src/vehicles/car.gd").specs():
		var car = await _car(kind)
		check(absf(car.position.y) < 0.15, "%s rests at %.2f m" % [kind, car.position.y])
		car.throttle_input = 1.0
		await physics_frames(240)
		var speed: float = car.forward_speed()
		check(speed > 12.0, "%s only reached %.1f m/s in 4 s" % [kind, speed])
		check(car.global_basis.y.y > 0.95, "%s tipped while accelerating" % kind)
		car.throttle_input = 0.0
		car.brake_input = 1.0
		var start: float = car.position.z
		for i in 600:
			await physics_frames(1)
			if car.forward_speed() < 1.0:
				break
		var distance: float = car.position.z - start
		check(distance < speed * speed / 9.0, "%s needed %.0f m to stop from %.0f m/s" % [kind, distance, speed])
		check(car.health > 99.0, "%s took damage from normal driving: %.0f" % [kind, car.health])
		cleanup()
		_nodes.clear()

func test_a_parked_car_shows_its_wheels_at_the_corners() -> void:
	var car = load("res://src/vehicles/car.gd").create("impala", Color.RED)
	car.freeze = true
	add(car)
	await physics_frames(10)
	var wheels: Array = car.find_children("wheel_*", "MeshInstance3D", true, false)
	check(wheels.size() == 4, "found %d wheels" % wheels.size())
	for wheel: Node3D in wheels:
		var at: Vector3 = car.to_local(wheel.global_position)
		check(absf(at.x) > 0.5 and absf(at.z) > 0.8, "%s is at %s" % [wheel.name, at])

func test_steering_turns_left_and_right() -> void:
	for direction in [1.0, -1.0]:
		var car = await _car()
		car.throttle_input = 0.6
		car.steer_input = direction
		await physics_frames(150)
		# Facing +Z, the driver's left is +X.
		check(car.position.x * direction > 1.0, "steer %s moved x to %.1f" % [direction, car.position.x])
		check(car.global_basis.y.y > 0.9, "tipped in a turn")
		cleanup()
		_nodes.clear()

func test_reverse() -> void:
	var car = await _car()
	car.brake_input = 1.0
	await physics_frames(120)
	check(car.forward_speed() < -2.0, "did not reverse: %.1f" % car.forward_speed())

func test_fuel_is_used_and_an_empty_tank_stops_the_engine() -> void:
	var car = await _car()
	var before: float = car.fuel
	car.throttle_input = 1.0
	await physics_frames(60)
	check(car.fuel < before, "no fuel used")
	car.fuel = 0.0
	car.throttle_input = 0.0
	car.place(Vector3(0, 0.05, 0), 0.0)
	await physics_frames(30)
	car.throttle_input = 1.0
	await physics_frames(90)
	check(car.linear_velocity.length() < 0.5, "drove with an empty tank")
	car.refuel(1000.0)
	check(is_equal_approx(car.fuel_fraction(), 1.0), "overfilled or not filled")

func test_hitting_a_wall_damages_the_car() -> void:
	var car = await _car()
	var wall := StaticBody3D.new()
	var shape := CollisionShape3D.new()
	var box := BoxShape3D.new()
	box.size = Vector3(10, 3, 1)
	shape.shape = box
	wall.add_child(shape)
	wall.position = Vector3(0, 1.5, 30)
	add(wall)
	car.throttle_input = 1.0
	await physics_frames(300)
	check(car.health < 80.0, "crash left condition at %.0f" % car.health)

func test_james_gets_in_drives_and_gets_out() -> void:
	var city = load("res://src/world/city/city.gd").new()
	add(city)
	var player = load("res://src/player/player.gd").new()
	add(player)
	var rig = load("res://src/player/follow_camera.gd").new()
	rig.target = player
	add(rig)
	var fleet = load("res://src/vehicles/fleet.gd").new()
	fleet.city = city
	fleet.player = player
	fleet.rig = rig
	add(fleet)
	check(fleet.cars.size() <= 25, "over the vehicle budget: %d" % fleet.cars.size())
	await physics_frames(10)
	for car in fleet.cars.slice(0, 4):
		player.global_position = car.door_point()
		check(fleet.nearest(player.global_position, 1.8) == car, "cannot reach the " + car.kind)
	var car = fleet.cars[0]
	fleet.enter(car)
	car.scripted = true
	car.throttle_input = 1.0
	await physics_frames(90)
	check(player.driving and not player.visible, "James is not in the car")
	check(not fleet.leave(), "got out of a moving car")
	car.throttle_input = 0.0
	car.handbrake_input = true
	await physics_frames(240)
	check(fleet.leave(), "could not get out of a stopped car")
	await physics_frames(60)
	check(not player.driving and player.visible and player.is_on_floor(), "James is not back on his feet")
	check(car.position.y < 0.3 and car.linear_velocity.length() < 1.0, "getting out flung the car")
	check(player.global_position.distance_to(car.global_position) < 4.0, "got out far from the car: player %s car %s speed %.1f" % [player.global_position, car.global_position, car.linear_velocity.length()])

func test_driving_and_walking_may_share_keys() -> void:
	var router = tree.root.get_node("InputRouter")
	router.rebind("accelerate", "kb", ["key", KEY_UP])
	router.rebind("accelerate", "kb", ["key", KEY_W])
	check(router.binding("move_forward", "kb") == ["key", KEY_W], "walking lost its key")
	router.reset_bindings()

func test_ramming_a_parked_car_does_not_launch_either_one() -> void:
	for speed_up in [50, 130, 260]:
		var car = await _car()
		var other = load("res://src/vehicles/car.gd").create("porsche_930", Color.BLUE)
		other.position = Vector3(0, 0.1, 4.0 + speed_up * 0.12)
		add(other)
		car.throttle_input = 1.0
		var highest := 0.0
		for i in speed_up + 240:
			await physics_frames(1)
			highest = maxf(highest, maxf(car.position.y, other.position.y))
		check(highest < 0.8, "after %d ticks of run-up a car rose %.1f m" % [speed_up, highest])
		cleanup()
		_nodes.clear()

func test_cars_fit_the_pumps_and_the_repair_bay() -> void:
	var city = load("res://src/world/city/city.gd").new()
	add(city)
	var player = load("res://src/player/player.gd").new()
	add(player)
	var rig = load("res://src/player/follow_camera.gd").new()
	rig.target = player
	add(rig)
	var fleet = load("res://src/vehicles/fleet.gd").new()
	fleet.city = city
	fleet.player = player
	fleet.rig = rig
	add(fleet)
	var car = fleet.cars[2]  # the pickup, the longest but one
	player.global_position = car.door_point()
	fleet.enter(car)
	car.scripted = true
	var yaw: float = city.interiors["gas"].global_rotation.y + PI / 2
	var spots: Array = fleet.pump_points() + [fleet.repair_point()]
	for i in spots.size():
		# Beside the pump, on the street side of it.
		var side := Vector3(0, 0, 1.9).rotated(Vector3.UP, city.interiors["gas"].global_rotation.y)
		var at: Vector3 = spots[i] + (side if i < 2 else Vector3.ZERO)
		car.fuel = 10.0
		car.health = 50.0
		car.place(at + Vector3.UP * 0.25, yaw)
		await physics_frames(150)
		check(car.position.distance_to(at) < 1.0, "spot %d is blocked: car pushed %.1f m" % [i, car.position.distance_to(at)])
		check(car.global_basis.y.y > 0.97, "spot %d: car is not level" % i)
		if i < 2:
			check(car.fuel > 15.0, "pump %d did not refuel (%.0f L)" % [i, car.fuel])
		else:
			check(car.health > 65.0, "auto shop did not repair (%.0f)" % car.health)
