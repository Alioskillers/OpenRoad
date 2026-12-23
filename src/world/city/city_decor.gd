class_name CityDecor
extends Node3D
## Colour and life along the streets: trees, shrubs, flowers, shop awnings and
## lit signs. Everything is instanced and fades out with distance.

const NATURE := "res://assets/third_party/nature/%s.gltf"
const AWNINGS := [Color(0.85, 0.12, 0.1), Color(0.05, 0.45, 0.42), Color(0.95, 0.66, 0.08),
	Color(0.12, 0.25, 0.7), Color(0.55, 0.1, 0.45), Color(0.1, 0.5, 0.18)]
const NEON := [Color(1.0, 0.2, 0.55), Color(0.15, 0.85, 1.0), Color(1.0, 0.65, 0.1), Color(0.35, 1.0, 0.45)]
const SHOP_NAMES := ["CAFÉ LUMEN", "NOODLE HOUSE", "BLOOM & CO", "VINYL ALLEY", "SUNSET DINER",
	"PIXEL REPAIR", "CORNER BAKERY", "HOTEL MARLOW", "JUICE BAR", "BOOKS & BREW", "TAILOR", "PHARMACY"]

var city: City

var _rng := RandomNumberGenerator.new()


func _ready() -> void:
	_rng.seed = int(city.layout.data.seed) + 9
	_plant()
	_dress_shopfronts()


func _plant() -> void:
	var layout := city.layout
	var places := layout.places().values()
	var trees := {}
	var shrubs: Array[Transform3D] = []
	var flowers: Array[Transform3D] = []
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
					_add_tree(trees, Vector3(point.x, City.KERB, point.y), _rng.randf_range(0.6, 0.85))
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
					_add_tree(trees, at, _rng.randf_range(0.8, 1.2))
				elif i < 6:
					shrubs.append(_scattered(at, 1.1))
				else:
					flowers.append(_scattered(at, 0.45))
	for name: String in trees:
		var list: Array[Transform3D] = []
		list.assign(trees[name])
		_instances(_merged(name), list, 170.0, true)
	_instances(_merged("Bush_Common_Flowers"), shrubs, 70.0, false)
	_instances(_merged("Flower_3_Group"), flowers, 70.0, false)


func _add_tree(trees: Dictionary, at: Vector3, size: float) -> void:
	var name := "CommonTree_%d" % (1 + _rng.randi() % 5)
	if not trees.has(name):
		trees[name] = []
	trees[name].append(_scattered(at, size))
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


func _merged(name: String) -> Mesh:
	var scene: Node3D = (load(NATURE % name) as PackedScene).instantiate()
	var source: MeshInstance3D = scene.find_children("*", "MeshInstance3D", true, false)[0]
	var mesh := source.mesh
	for surface in mesh.get_surface_count():
		var material := mesh.surface_get_material(surface) as BaseMaterial3D
		if material and material.transparency != BaseMaterial3D.TRANSPARENCY_DISABLED:
			material.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA_SCISSOR
			material.alpha_scissor_threshold = 0.5
			material.cull_mode = BaseMaterial3D.CULL_DISABLED
			# Light passing through leaves keeps the shaded side from going black.
			material.backlight_enabled = true
			material.backlight = Color(0.25, 0.35, 0.05)
	scene.free()
	return mesh


func _dress_shopfronts() -> void:
	var awnings: Array[Array] = []
	awnings.resize(AWNINGS.size())
	for i in awnings.size():
		awnings[i] = []
	for lot in city.layout.lots:
		if not lot.place.is_empty() or _rng.randf() > 0.55:
			continue
		var basis := Basis(Vector3.UP, lot.yaw)
		var front: Vector3 = lot.position + Vector3(0, City.KERB, 0)
		var colour := _rng.randi() % AWNINGS.size()
		var width: float = lot.width - 1.0
		var tilt := basis * Basis(Vector3.RIGHT, 0.32)
		awnings[colour].append(Transform3D(tilt.scaled_local(Vector3(width, 1, 1)), front + basis * Vector3(0, 3.0, 0.75)))
		if _rng.randf() < 0.5:
			_sign(SHOP_NAMES[_rng.randi() % SHOP_NAMES.size()], front + basis * Vector3(0, 3.55, 0.55),
				lot.yaw, NEON[_rng.randi() % NEON.size()])
	var cloth := BoxMesh.new()
	cloth.size = Vector3(1.0, 0.07, 1.5)
	for i in AWNINGS.size():
		var list: Array[Transform3D] = []
		list.assign(awnings[i])
		_instances(cloth, list, 160.0, false, Interior._flat(AWNINGS[i], 0.45))


func _sign(text: String, at: Vector3, yaw: float, colour: Color) -> void:
	var label := Label3D.new()
	label.text = text
	label.font_size = 72
	label.pixel_size = 0.0065
	label.outline_size = 18
	# Brighter than white, so the glow pass picks it up like a lit sign.
	label.modulate = colour * 2.2
	label.outline_modulate = Color(0.04, 0.03, 0.06)
	label.shaded = false
	label.double_sided = false
	label.position = at
	label.rotation.y = yaw
	label.visibility_range_end = 90.0
	add_child(label)


## Instanced copies grouped into cells so each can be culled separately.
func _instances(mesh: Mesh, transforms: Array[Transform3D], range_end: float, shadows: bool,
		material: Material = null) -> void:
	var cell_size := city.layout.pitch * 0.5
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
		instance.visibility_range_end = range_end
		if not shadows:
			instance.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		add_child(instance)
