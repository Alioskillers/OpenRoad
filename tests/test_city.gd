extends "res://tests/case.gd"

func test_lots_do_not_overlap_each_other_or_roads() -> void:
	var layout = load("res://src/world/city/city_layout.gd").load_from()
	check(layout.half_extent >= 450.0, "city is smaller than 900 m")
	check(layout.lots.size() > 1000, "only %d buildings" % layout.lots.size())
	var by_block := {}
	for lot in layout.lots:
		var area: Rect2 = layout.footprint(lot)
		var block: Rect2 = layout.block_rect(lot.block.x, lot.block.y)
		check(block.grow(0.01).encloses(area), "lot leaves its block at %s" % lot.position)
		for other: Rect2 in by_block.get(lot.block, []):
			check(not other.grow(-0.01).intersects(area), "lots overlap at %s" % lot.position)
		by_block[lot.block] = by_block.get(lot.block, []) + [area]

func test_all_places_exist() -> void:
	var places: Dictionary = load("res://src/world/city/city_layout.gd").load_from().places()
	for id in ["house", "tower", "market", "gas", "auto", "guns", "jewelry", "bank"]:
		check(places.has(id), "missing " + id)

## Walks James in through each front door and out of each back door.
func test_every_interior_has_working_front_and_back_doors() -> void:
	var city = load("res://src/world/city/city.gd").new()
	add(city)
	var player = load("res://src/player/player.gd").new()
	add(player)
	player.scripted = true
	for id: String in city.interiors:
		var interior = city.interiors[id]
		var inward: Vector3 = -interior.global_basis.z
		player.global_position = interior.front_entry()
		player.velocity = Vector3.ZERO
		player.view_yaw = interior.global_rotation.y
		player.scripted_move = Vector2(0, -1)
		var goal: float = (interior.back_exit() - interior.front_entry()).length() - 0.5
		var travelled := 0.0
		var entered := false
		for i in 600:
			await physics_frames(1)
			travelled = (player.global_position - interior.front_entry()).dot(inward)
			entered = entered or player.global_position.distance_to(interior.centre()) < 1.5
			if travelled >= goal:
				break
		player.scripted_move = Vector2.ZERO
		check(entered, "%s: never reached the middle of the room" % id)
		check(travelled >= goal, "%s: stopped %.1f m in, of %.1f" % [id, travelled, goal])
