extends "res://tests/case.gd"

func spawn(at: Vector3) -> Node:
	add(load("res://src/world/test_yard.gd").new())
	var player = load("res://src/player/player.gd").new()
	player.position = at
	add(player)
	return player

func test_character_has_every_clip() -> void:
	var model = load("res://src/player/character_model.gd").create("james")
	add(model)
	for clip in ["idle", "walk", "run", "sprint", "crouch_idle", "crouch_walk", "jump_start",
			"jump_air", "jump_land", "drive", "pistol_aim", "punch_jab", "death"]:
		check(model.player.has_animation(clip), "missing clip " + clip)

func test_speeds() -> void:
	var p = load("res://src/player/player.gd")
	check(p.speed_for(0.0, false, false, false) == 0.0, "no input should not move")
	check(p.speed_for(0.3, false, false, false) == p.WALK_SPEED, "light stick tilt walks")
	check(p.speed_for(1.0, false, false, false) == p.RUN_SPEED, "full tilt runs")
	check(p.speed_for(1.0, true, false, false) == p.SPRINT_SPEED, "sprint")
	check(p.speed_for(1.0, false, true, false) == p.CROUCH_SPEED, "crouch")

func test_runs_and_steps_onto_the_kerb() -> void:
	var player = spawn(Vector3(0, 0.05, -3))
	player.scripted = true
	player.scripted_move = Vector2(0, -1)
	await physics_frames(100)
	check(player.global_position.z < -7.0, "did not reach pavement, z=%.2f" % player.global_position.z)
	check(absf(player.global_position.y - 0.16) < 0.05, "not standing on pavement, y=%.2f" % player.global_position.y)

func test_jump() -> void:
	var player = spawn(Vector3(0, 0.05, 2))
	await physics_frames(20)
	Input.action_press("jump")
	var highest := 0.0
	for i in 60:
		await physics_frames(1)
		highest = maxf(highest, player.global_position.y)
	Input.action_release("jump")
	check(highest > 0.7 and highest < 1.6, "jump height %.2f" % highest)
	check(player.is_on_floor(), "did not land")

func test_cannot_stand_up_in_low_passage() -> void:
	var player = spawn(Vector3(0, 0.05, 6.5))
	player.scripted = true
	player.set_crouching(true)
	player.scripted_move = Vector2(0, 1)
	for i in 240:
		await physics_frames(1)
		if player.global_position.z >= 10.0:
			break
	player.scripted_move = Vector2.ZERO
	await physics_frames(5)
	check(absf(player.global_position.z - 10.0) < 0.6, "did not get into passage, z=%.2f" % player.global_position.z)
	player.set_crouching(false)
	check(player.crouching, "stood up through the ceiling")
