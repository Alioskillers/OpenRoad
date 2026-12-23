class_name CityDecor
extends Node3D
## Colour and life along the streets: trees, shrubs, flowers, shop awnings and
## lit signs. Everything is instanced and fades out with distance.

const TREE_KINDS := 4
## Trees nearer than this get full detail; beyond it, the light version.
const TREE_DETAIL := 45.0
const AWNINGS := ["awning_red", "awning_green", "awning_blue"]
## Street furniture: model, how often, collider size (zero for none), draw distance.
const FURNITURE := [
	["fire_hydrant", 3, Vector3(0.4, 0.8, 0.4), 70.0],
	["metal_trash_can", 4, Vector3(1.4, 0.9, 0.5), 70.0],
	["painted_wooden_bench", 4, Vector3(1.2, 0.9, 0.5), 70.0],
	["mailbox", 2, Vector3(0.55, 1.2, 0.5), 70.0],
	["parking_meter", 4, Vector3(0.15, 1.3, 0.15), 50.0],
	["utility_box_01", 1, Vector3(0.55, 1.1, 0.45), 80.0],
	["utility_box_02", 1, Vector3(0.95, 1.1, 0.45), 80.0],
	["trashbag", 2, Vector3.ZERO, 50.0],
	["bicycle_rack", 2, Vector3(1.7, 0.9, 0.5), 60.0],
	["planter_box_02", 2, Vector3(1.25, 0.45, 0.47), 60.0],
	["bus_shelter", 1, Vector3.ZERO, 130.0],
]
const NEON := [Color(1.0, 0.2, 0.55), Color(0.15, 0.85, 1.0), Color(1.0, 0.65, 0.1), Color(0.35, 1.0, 0.45)]
const SHOP_NAMES := ["CAFÉ LUMEN", "NOODLE HOUSE", "BLOOM & CO", "VINYL ALLEY", "SUNSET DINER",
	"PIXEL REPAIR", "CORNER BAKERY", "HOTEL MARLOW", "JUICE BAR", "BOOKS & BREW", "TAILOR", "PHARMACY"]

var city: City

var _rng := RandomNumberGenerator.new()


func _ready() -> void:
	_rng.seed = int(city.layout.data.seed) + 9
	_plant()
	_furnish_streets()
	_dress_shopfronts()


func _plant() -> void:
	var layout := city.layout
	var places := layout.places().values()
	var trees := {}
	var shrubs: Array[Transform3D] = []
	for bx in layout.blocks:
		for bz in layout.blocks:
			var rect := layout.block_rect(bx, bz)
			# Street trees near the kerb, between the lamp posts.
			var kerb := rect.grow(layout.data.street.sidewalk - 0.8)
			for k in 6:
				var t := (k + 1.0) / 7.0
				for point: Vector2 in [
						Vector2(kerb.position.x + kerb.size.x * t, kerb.position.y),
						Vector2(kerb.position.x + kerb.size.x * t, kerb.end.y),
						Vector2(kerb.position.x, kerb.position.y + kerb.size.y * t),
						Vector2(kerb.end.x, kerb.position.y + kerb.size.y * t)]:
					if _blocks_a_place(point, places):
						continue
					_add_tree(trees, Vector3(point.x, City.KERB, point.y), _rng.randf_range(0.8, 1.0))
					shrubs.append(_scattered(Vector3(point.x + 0.9, City.KERB, point.y), 0.55))
			# Courtyard gardens.
			var lawn := rect.grow(-layout.data.lot_depth - 2.0)
			if Vector2i(bx, bz) == layout.tower_block():
				lawn = rect.grow(-4.0)
			for i in 9:
				var at := Vector3(_rng.randf_range(lawn.position.x, lawn.end.x), City.KERB,
					_rng.randf_range(lawn.position.y, lawn.end.y))
				if Vector2i(bx, bz) == layout.tower_block() and absf(at.x - rect.get_center().x) < 15.0:
					continue
				# Keep the way out of back doors clear.
				if _near_back_door(at, places):
					continue
				if i < 3:
					_add_tree(trees, at, _rng.randf_range(0.9, 1.35))
				else:
					shrubs.append(_scattered(at, _rng.randf_range(0.8, 1.4)))
	for kind: int in trees:
		var list: Array[Transform3D] = []
		list.assign(trees[kind])
		_instances(TreeBuilder.tree(100 + kind), list, TREE_DETAIL, true)
		_instances(TreeBuilder.tree(100 + kind, true), list, 170.0, true, null, TREE_DETAIL)
	_instances(TreeBuilder.shrub(7), shrubs, 50.0, false)


func _add_tree(trees: Dictionary, at: Vector3, size: float) -> void:
	var kind := _rng.randi() % TREE_KINDS
	if not trees.has(kind):
		trees[kind] = []
	trees[kind].append(_scattered(at, size))
	city.add_trunk(at, size)


func _scattered(at: Vector3, size: float) -> Transform3D:
	return Transform3D(Basis(Vector3.UP, _rng.randf() * TAU).scaled(Vector3.ONE * size), at)


## Shop entrances stay visible and walkable.
func _blocks_a_place(point: Vector2, places: Array) -> bool:
	for lot: Dictionary in places:
		if CityLayout.footprint(lot).grow(6.0).has_point(point):
			return true
	return false


func _near_back_door(at: Vector3, places: Array) -> bool:
	for lot: Dictionary in places:
		if CityLayout.footprint(lot).grow(7.0).has_point(Vector2(at.x, at.z)):
			return true
	return false


## Furniture along the kerb, between the trees and lamp posts, and the odd
## manhole cover in the road.
func _furnish_streets() -> void:
	var layout := city.layout
	var places := layout.places().values()
	var pool := []
	for entry: Array in FURNITURE:
		for i in int(entry[1]):
			pool.append(entry)
	var found := {}  # model -> transforms
	var seen := {}
	for bx in layout.blocks:
		for bz in layout.blocks:
			var rect := layout.block_rect(bx, bz)
			var kerb := rect.grow(layout.data.street.sidewalk - 0.95)
			for t: float in [0.07, 0.215, 0.5, 0.785, 0.93]:
				# [point, the way the object's front faces: toward the road]
				for spot: Array in [
						[Vector2(kerb.position.x + kerb.size.x * t, kerb.position.y), PI],
						[Vector2(kerb.position.x + kerb.size.x * t, kerb.end.y), 0.0],
						[Vector2(kerb.position.x, kerb.position.y + kerb.size.y * t), -PI / 2],
						[Vector2(kerb.end.x, kerb.position.y + kerb.size.y * t), PI / 2]]:
					var point: Vector2 = spot[0]
					if _rng.randf() > 0.6 or _blocks_a_place(point, places):
						continue
					var entry: Array = pool[_rng.randi() % pool.size()]
					var model: String = entry[0]
					var yaw: float = spot[1]
					# Benches turn their backs to the road.
					if model == "painted_wooden_bench":
						yaw += PI
					var at := Vector3(point.x, City.KERB, point.y)
					found.get_or_add(model, []).append(Transform3D(Basis(Vector3.UP, yaw), at))
					seen[model] = entry[3]
					var size: Vector3 = entry[2]
					if size != Vector3.ZERO:
						city.add_solid(size, at + Vector3(0, size.y * 0.5, 0), yaw)
					elif model == "bus_shelter":
						city.add_solid(Vector3(3.2, 2.4, 0.15), at + Basis(Vector3.UP, yaw) * Vector3(0, 1.2, -0.6), yaw)
			found.get_or_add("water_manhole_cover", []).append(_scattered(Vector3(
				rect.position.x + _rng.randf() * rect.size.x, -0.045,
				rect.end.y + layout.data.street.sidewalk + 2.0), 1.0))
			# Clutter in the courtyard, by the back walls.
			var yard := rect.grow(-layout.data.lot_depth - 0.8)
			if Vector2i(bx, bz) != layout.tower_block():
				for i in 6:
					var at := Vector3(_rng.randf_range(yard.position.x, yard.end.x), City.KERB,
						yard.position.y if i % 2 == 0 else yard.end.y)
					if _near_back_door(at, places):
						continue
					var model: String = ["Barrel_01", "wooden_crate_01", "trashbag", "metal_trash_can",
						"exterior_aircon_unit", "cardboard_box_01"][_rng.randi() % 6]
					found.get_or_add(model, []).append(_scattered(at, 1.0))
	seen.merge({"water_manhole_cover": 45.0, "Barrel_01": 55.0, "wooden_crate_01": 55.0,
		"exterior_aircon_unit": 55.0, "cardboard_box_01": 45.0})
	for model: String in found:
		var list: Array[Transform3D] = []
		list.assign(found[model])
		var reach: float = seen.get(model, 55.0)
		_instances(Props.mesh(model), list, reach, reach > 65.0)


## Awnings, lit signs, pavement cafes and air conditioners on the buildings.
func _dress_shopfronts() -> void:
	var found := {}
	for lot in city.layout.lots:
		if not lot.place.is_empty():
			continue
		var basis := Basis(Vector3.UP, lot.yaw)
		var front: Vector3 = lot.position + Vector3(0, City.KERB, 0)
		if _rng.randf() < 0.5:
			var model: String = AWNINGS[_rng.randi() % AWNINGS.size()]
			var stretch := Vector3((lot.width - 1.0) / 3.0, 1, 1)
			found.get_or_add(model, []).append(
				Transform3D(basis.scaled_local(stretch), front + basis * Vector3(0, 2.95, 0.05)))
			if _rng.randf() < 0.5:
				_sign(SHOP_NAMES[_rng.randi() % SHOP_NAMES.size()], front + basis * Vector3(0, 3.6, 0.35),
					lot.yaw, NEON[_rng.randi() % NEON.size()])
			var out := front + basis * Vector3(lot.width * 0.28, 0, 0.75)
			match _rng.randi() % 6:
				0:
					found.get_or_add("outdoor_table_chair_set_01", []).append(
						Transform3D(basis * Basis(Vector3.UP, PI / 2), out))
					city.add_solid(Vector3(1.8, 0.8, 0.8), out + Vector3(0, 0.4, 0), lot.yaw)
				1:
					found.get_or_add("standing_chalkboard_01", []).append(Transform3D(basis, out))
				2:
					found.get_or_add("potted_plant_02", []).append(Transform3D(basis, out - basis.z * 0.3))
				3:
					var wall := out - basis.z * 0.35
					found.get_or_add("vending_machine", []).append(Transform3D(basis, wall))
					city.add_solid(Vector3(0.95, 1.9, 0.72), wall + Vector3(0, 0.95, 0), lot.yaw)
		if _rng.randf() < 0.25:
			found.get_or_add("exterior_aircon_unit", []).append(Transform3D(basis,
				front + basis * Vector3(lot.width * _rng.randf_range(-0.3, 0.3), 3.9, 0.22)))
	for model: String in found:
		var list: Array[Transform3D] = []
		list.assign(found[model])
		_instances(Props.mesh(model), list, 130.0 if model in AWNINGS else 55.0, false)


func _sign(text: String, at: Vector3, yaw: float, colour: Color) -> void:
	var label := Label3D.new()
	label.text = text
	label.font_size = 72
	label.pixel_size = 0.0065
	label.outline_size = 18
	# Brighter than white, so the glow pass picks it up like a lit sign.
	label.modulate = colour * 1.6
	label.outline_modulate = Color(0.04, 0.03, 0.06)
	label.shaded = false
	label.double_sided = false
	label.position = at
	label.rotation.y = yaw
	label.visibility_range_end = 90.0
	add_child(label)


## Instanced copies grouped into cells so each can be culled separately.
func _instances(mesh: Mesh, transforms: Array[Transform3D], range_end: float, shadows: bool,
		material: Material = null, range_begin := 0.0) -> void:
	var cell_size := city.layout.pitch / 3.0
	var cells := {}
	for transform in transforms:
		var cell := Vector2i(floori(transform.origin.x / cell_size), floori(transform.origin.z / cell_size))
		if not cells.has(cell):
			cells[cell] = []
		cells[cell].append(transform)
	for cell: Vector2i in cells:
		var centre := Vector3((cell.x + 0.5) * cell_size, 0, (cell.y + 0.5) * cell_size)
		var multi := MultiMesh.new()
		multi.transform_format = MultiMesh.TRANSFORM_3D
		multi.mesh = mesh
		multi.instance_count = cells[cell].size()
		for i in cells[cell].size():
			var transform: Transform3D = cells[cell][i]
			transform.origin -= centre
			multi.set_instance_transform(i, transform)
		var instance := MultiMeshInstance3D.new()
		instance.multimesh = multi
		instance.material_override = material
		instance.position = centre
		instance.visibility_range_begin = range_begin
		instance.visibility_range_end = range_end
		if not shadows:
			instance.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		add_child(instance)
