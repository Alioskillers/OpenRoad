class_name Interior
extends Node3D
## An enterable ground floor: walls, glazed storefront, front and back doors and
## furniture. Local space matches a building lot: front face on z=0, inside is -Z.

const HEIGHT := 3.4
const WALL := 0.25
const DOOR_WIDTH := 1.4
## Both doors share this x, so there is always a straight way through.
const DOOR_X := 0.0
const PROPS := "res://assets/third_party/props/%s/%s.gltf"
const MATERIALS := "res://assets/third_party/materials/%s/%s.jpg"

const LOOKS := {
	"house": {"outside": "Bricks090", "inside": Color(0.86, 0.8, 0.68), "floor": "PavingStones128"},
	"market": {"outside": "PaintedPlaster017", "inside": Color(0.9, 0.92, 0.9), "floor": "PavingStones128"},
	"gas": {"outside": "PaintedPlaster017", "inside": Color(0.92, 0.9, 0.84), "floor": "Concrete034"},
	"auto": {"outside": "Concrete034", "inside": Color(0.66, 0.68, 0.7), "floor": "Concrete034"},
	"guns": {"outside": "Bricks090", "inside": Color(0.52, 0.55, 0.45), "floor": "Concrete034"},
	"jewelry": {"outside": "Concrete034", "inside": Color(0.93, 0.89, 0.8), "floor": "PavingStones128"},
	"bank": {"outside": "Concrete034", "inside": Color(0.9, 0.86, 0.76), "floor": "PavingStones128"},
	"tower": {"outside": "Concrete034", "inside": Color(0.8, 0.82, 0.86), "floor": "PavingStones128"},
}

var id := ""
var title := ""
var width := 16.0
var depth := 12.0

static var _materials := {}


static func create(place: Dictionary, lot_width: float, lot_depth: float) -> Interior:
	var interior := Interior.new()
	interior.id = place.id
	interior.title = place.name
	interior.width = lot_width
	# The station shop sits behind its forecourt.
	interior.depth = 8.0 if place.id == "gas" else (lot_depth if place.id == "tower" else 12.0)
	return interior


## Local z of the front wall.
func front_z() -> float:
	return -8.0 if id == "gas" else 0.0


func _ready() -> void:
	var look: Dictionary = LOOKS[id]
	var front := front_z()
	var back := front - depth
	var outside := _textured(look.outside, 2.0, Color.WHITE)
	var inside := _flat(look.inside, 0.85)
	var floor_material := _textured(look.floor, 1.6, Color(0.75, 0.73, 0.7))

	_box(Vector3(width, 0.04, depth), Vector3(0, 0.17, front - depth * 0.5), floor_material, false)
	_box(Vector3(width, 0.2, depth), Vector3(0, HEIGHT + 0.1, front - depth * 0.5), inside, true)
	for side in [-1.0, 1.0]:
		var x: float = side * (width * 0.5 - WALL * 0.5)
		_wall(Vector3(WALL, HEIGHT, depth), Vector3(x, HEIGHT * 0.5, front - depth * 0.5), outside, inside,
			Vector3(-side, 0, 0))
	_front_wall(front, outside, inside)
	_back_wall(back, outside, inside)
	for z in [front - WALL * 0.5, back + WALL * 0.5]:
		var door := SwingDoor.new()
		door.width = DOOR_WIDTH
		door.position = Vector3(DOOR_X, 0.19, z)
		add_child(door)
	_sign(front)
	_back_sign(back)
	var lamp_x := width * 0.22
	for x in [-lamp_x, lamp_x]:
		var lamp := OmniLight3D.new()
		lamp.position = Vector3(x, HEIGHT - 0.5, front - depth * 0.5)
		lamp.omni_range = maxf(width, depth) * 0.75
		lamp.light_energy = 1.1
		lamp.light_color = Color(1.0, 0.93, 0.82)
		lamp.distance_fade_enabled = true
		lamp.distance_fade_begin = 30.0
		lamp.distance_fade_length = 15.0
		add_child(lamp)
		_box(Vector3(1.2, 0.05, 0.3), Vector3(x, HEIGHT - 0.03, front - depth * 0.5), _glow(), false)
	call("_furnish_" + id, front, back)


## Points just outside each door and in the middle of the room, in world space.
func front_entry() -> Vector3:
	return to_global(Vector3(DOOR_X, 0.2, front_z() + 2.5))


func back_exit() -> Vector3:
	return to_global(Vector3(DOOR_X, 0.2, front_z() - depth - 2.5))


func centre() -> Vector3:
	return to_global(Vector3(DOOR_X, 0.2, front_z() - depth * 0.5))


# --- shell --------------------------------------------------------------------

func _front_wall(z: float, outside: Material, inside: Material) -> void:
	var half := width * 0.5
	var glass := _flat(Color(0.6, 0.75, 0.82, 0.18), 0.05)
	glass.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	glass.metallic_specular = 0.9
	var frame := _flat(Color(0.12, 0.12, 0.13), 0.4)
	frame.metallic = 0.7
	var centre_z := z - WALL * 0.5
	for side in [-1.0, 1.0]:
		var inner := DOOR_WIDTH * 0.5
		var span := half - inner
		var middle: float = side * (inner + span * 0.5)
		if id == "auto" and side > 0.0:
			# Open vehicle bay.
			_wall(Vector3(0.6, HEIGHT, WALL), Vector3(half - 0.3, HEIGHT * 0.5, centre_z), outside, inside, Vector3(0, 0, -1))
			_wall(Vector3(0.6, HEIGHT, WALL), Vector3(inner + 0.3, HEIGHT * 0.5, centre_z), outside, inside, Vector3(0, 0, -1))
			continue
		# Plinth, window, then the band above it.
		_wall(Vector3(span, 0.7, WALL), Vector3(middle, 0.35, centre_z), outside, inside, Vector3(0, 0, -1))
		_wall(Vector3(span, HEIGHT - 2.7, WALL), Vector3(middle, 2.7 + (HEIGHT - 2.7) * 0.5, centre_z), outside, inside, Vector3(0, 0, -1))
		_box(Vector3(span, 2.0, 0.04), Vector3(middle, 1.7, centre_z), glass, true)
		var panes := maxi(1, int(span / 1.8))
		for i in panes + 1:
			var x: float = side * (inner + span * i / panes)
			x = clampf(x, -half + 0.06, half - 0.06)
			_box(Vector3(0.1, 2.0, WALL * 0.7), Vector3(x, 1.7, centre_z), frame, false)
	_box(Vector3(DOOR_WIDTH, HEIGHT - 2.49, WALL), Vector3(DOOR_X, 2.49 + (HEIGHT - 2.49) * 0.5, centre_z), outside, true)


func _back_wall(z: float, outside: Material, inside: Material) -> void:
	var centre_z := z + WALL * 0.5
	var span := width * 0.5 - DOOR_WIDTH * 0.5
	for side in [-1.0, 1.0]:
		var middle: float = side * (DOOR_WIDTH * 0.5 + span * 0.5)
		_wall(Vector3(span, HEIGHT, WALL), Vector3(middle, HEIGHT * 0.5, centre_z), outside, inside, Vector3(0, 0, 1))
	_box(Vector3(DOOR_WIDTH, HEIGHT - 2.49, WALL), Vector3(DOOR_X, 2.49 + (HEIGHT - 2.49) * 0.5, centre_z), outside, true)


## A wall with a separate interior finish on the side given by inward.
func _wall(size: Vector3, at: Vector3, outside: Material, inside: Material, inward: Vector3) -> void:
	_box(size, at, outside, true)
	var skin := size
	var offset := inward * (WALL * 0.5 + 0.006)
	if absf(inward.x) > 0.5:
		skin.x = 0.01
	else:
		skin.z = 0.01
	_box(skin, at + offset, inside, false)


func _sign(front: float) -> void:
	var band := _flat(Color(0.08, 0.09, 0.11), 0.5)
	_box(Vector3(minf(width - 1.0, 9.0), 0.55, 0.1), Vector3(0, 3.05, front + 0.05), band, false)
	_label(title.to_upper(), Vector3(0, 3.05, front + 0.11), 0.0, 0.0055)


func _back_sign(back: float) -> void:
	_label("%s — staff entrance" % title, Vector3(0, 2.75, back - 0.02), PI, 0.0032)


func _label(text: String, at: Vector3, yaw: float, pixel: float) -> void:
	var label := Label3D.new()
	label.text = text
	label.font_size = 64
	label.pixel_size = pixel
	label.outline_size = 8
	label.position = at
	label.rotation.y = yaw
	label.visibility_range_end = 90.0
	add_child(label)


# --- furniture ----------------------------------------------------------------

func _furnish_house(front: float, back: float) -> void:
	var wood := _flat(Color(0.36, 0.24, 0.15), 0.6)
	_prop("Sofa_01", Vector3(-3.6, 0.19, front - 3.6), 180.0)
	_prop("CoffeeTable_01", Vector3(-3.6, 0.19, front - 2.3), 0.0)
	_box(Vector3(1.6, 0.5, 0.45), Vector3(-3.6, 0.44, front - 0.7), wood, true)
	_prop("Television_01", Vector3(-3.6, 0.69, front - 0.7), 180.0)
	_box(Vector3(3.2, 0.02, 2.4), Vector3(-3.6, 0.2, front - 2.6), _flat(Color(0.35, 0.12, 0.1), 1.0), false)
	_prop("GothicBed_01", Vector3(3.8, 0.19, back + 1.6), 0.0)
	_box(Vector3(0.15, HEIGHT, 4.0), Vector3(1.6, HEIGHT * 0.5, back + 2.2), _flat(Color(0.86, 0.8, 0.68), 0.9), true)
	_counter(Vector3(4.2, 0, front - 2.2), Vector3(2.6, 0.95, 0.7), wood)
	_prop("metal_office_desk", Vector3(-4.0, 0.19, back + 0.8), 0.0)
	_prop("potted_plant_01", Vector3(width * 0.5 - 0.8, 0.19, front - 0.8), 0.0)


func _furnish_market(front: float, back: float) -> void:
	_counter(Vector3(width * 0.5 - 2.0, 0, front - 2.2), Vector3(2.4, 1.0, 0.8), _flat(Color(0.2, 0.35, 0.3), 0.5))
	_prop("CashRegister_01", Vector3(width * 0.5 - 2.0, 1.19, front - 2.2), 0.0)
	for x in [-6.0, -3.0, 2.6]:
		_goods_shelf(Vector3(x, 0, front - depth * 0.55), 5.0)
	for i in 3:
		_goods_shelf(Vector3(-6.0 + i * 1.8, 0, back + 0.6), 1.6, PI / 2)


func _furnish_gas(front: float, back: float) -> void:
	_counter(Vector3(width * 0.3, 0, front - 2.0), Vector3(3.0, 1.0, 0.8), _flat(Color(0.75, 0.3, 0.12), 0.5))
	_prop("CashRegister_01", Vector3(width * 0.3, 1.19, front - 2.0), 0.0)
	for x in [-9.0, -6.0, -3.0]:
		_goods_shelf(Vector3(x, 0, (front + back) * 0.5), 3.2)
	# Forecourt: canopy, pumps and price sign.
	var white := _flat(Color(0.88, 0.88, 0.86), 0.5)
	var red := _flat(Color(0.75, 0.16, 0.12), 0.45)
	_box(Vector3(20, 0.35, 6.4), Vector3(0, 4.3, -3.6), white, false)
	_box(Vector3(20.05, 0.12, 6.45), Vector3(0, 4.3, -3.6), red, false)
	for x in [-8.0, 8.0]:
		_box(Vector3(0.3, 4.2, 0.3), Vector3(x, 2.1, -3.6), white, true)
	for x in [-5.0, 5.0]:
		_box(Vector3(2.0, 0.16, 0.9), Vector3(x, 0.23, -3.6), _flat(Color(0.6, 0.6, 0.58), 0.9), true)
		_box(Vector3(0.75, 1.5, 0.45), Vector3(x, 1.05, -3.6), red, true)
		_box(Vector3(0.55, 0.35, 0.47), Vector3(x, 1.5, -3.6), _flat(Color(0.05, 0.07, 0.08), 0.1), false)


func _furnish_auto(_front: float, back: float) -> void:
	var yellow := _flat(Color(0.85, 0.62, 0.08), 0.5)
	for x in [3.0, 7.0]:
		_box(Vector3(0.25, 2.4, 0.35), Vector3(x, 1.39, -6.0), yellow, true)
	for i in 3:
		for j in 3:
			_prop("old_tyre", Vector3(-width * 0.5 + 1.0 + i * 0.8, 0.29 + j * 0.17, back + 1.0), 0.0, Vector3(90, 0, 0))
	for i in 3:
		_prop("metal_tool_chest", Vector3(-7.0 + i * 1.2, 0.19, -0.9), 180.0)
	_prop("metal_office_desk", Vector3(-width * 0.5 + 1.6, 0.19, -4.0), 90.0)
	_prop("Barrel_01", Vector3(width * 0.5 - 1.0, 0.19, back + 1.0), 0.0)


func _furnish_guns(front: float, back: float) -> void:
	var steel := _flat(Color(0.1, 0.11, 0.12), 0.35)
	steel.metallic = 0.8
	var wood := _flat(Color(0.3, 0.2, 0.12), 0.6)
	_counter(Vector3(-3.6, 0, front - depth * 0.55), Vector3(4.0, 1.0, 0.8), wood)
	_counter(Vector3(3.6, 0, front - depth * 0.55), Vector3(4.0, 1.0, 0.8), wood)
	# Wall racks of long guns, as simple silhouettes.
	for i in 14:
		var x := -width * 0.5 + 1.0 + i * 0.9
		if absf(x) < 1.2:
			continue
		_box(Vector3(0.08, 1.1, 0.06), Vector3(x, 1.7, back + 0.32), steel, false)
		_box(Vector3(0.12, 0.4, 0.07), Vector3(x, 1.0, back + 0.32), wood, false)
	for x in [-5.0, 5.0]:
		_prop("wooden_crate_01", Vector3(x, 0.19, front - 1.2), 0.0)


func _furnish_jewelry(front: float, back: float) -> void:
	var stone := _flat(Color(0.08, 0.08, 0.1), 0.2)
	for x in [-3.8, 3.8]:
		for i in 3:
			_display_case(Vector3(x, 0, front - 2.5 - i * 2.6), stone)
	_counter(Vector3(-3.6, 0, back + 1.4), Vector3(3.0, 1.0, 0.7), stone)
	_prop("potted_plant_01", Vector3(width * 0.5 - 0.8, 0.19, front - 0.8), 0.0)
	_box(Vector3(2.0, 2.2, 0.5), Vector3(4.0, 1.29, back + 0.5), _flat(Color(0.3, 0.32, 0.35), 0.3), true)


func _furnish_bank(front: float, back: float) -> void:
	var marble := _flat(Color(0.82, 0.78, 0.7), 0.15)
	var brass := _flat(Color(0.75, 0.58, 0.25), 0.25)
	brass.metallic = 0.9
	var teller_z := front - depth * 0.55
	for side in [-1.0, 1.0]:
		var x: float = side * (width * 0.25 + 0.7)
		var span := width * 0.5 - 1.8
		_box(Vector3(span, 1.1, 0.7), Vector3(x, 0.74, teller_z), marble, true)
		for i in int(span / 0.5):
			_box(Vector3(0.03, 1.0, 0.03), Vector3(x - span * 0.5 + i * 0.5, 1.8, teller_z), brass, false)
	# Vault door on the back wall.
	var steel := _flat(Color(0.55, 0.57, 0.6), 0.3)
	steel.metallic = 0.95
	_cylinder(1.25, 0.3, Vector3(-width * 0.28, 1.45, back + 0.4), steel)
	_cylinder(0.3, 0.12, Vector3(-width * 0.28, 1.45, back + 0.6), brass)
	for x in [-width * 0.5 + 1.4, width * 0.5 - 1.4]:
		_box(Vector3(0.5, HEIGHT, 0.5), Vector3(x, HEIGHT * 0.5, front - 2.0), marble, true)
	_prop("metal_office_desk", Vector3(width * 0.3, 0.19, back + 1.5), 0.0)


func _furnish_tower(front: float, back: float) -> void:
	var marble := _flat(Color(0.14, 0.15, 0.18), 0.1)
	_counter(Vector3(-5.0, 0, front - depth * 0.5), Vector3(4.0, 1.05, 1.0), marble)
	# Lift doors.
	var steel := _flat(Color(0.6, 0.62, 0.66), 0.25)
	steel.metallic = 0.9
	for x in [4.0, 6.6]:
		_box(Vector3(1.6, 2.5, 0.08), Vector3(x, 1.44, back + 0.32), steel, false)
		_box(Vector3(0.03, 2.5, 0.1), Vector3(x, 1.44, back + 0.33), marble, false)
	for x in [-6.0, 6.0]:
		_prop("Sofa_01", Vector3(x, 0.19, front - 3.0), 180.0)
		_prop("potted_plant_01", Vector3(x * 1.45, 0.19, front - 1.2), 0.0)


func _counter(at: Vector3, size: Vector3, material: Material) -> void:
	_box(size, at + Vector3(0, 0.19 + size.y * 0.5 - 0.03, 0), material, true)
	_box(Vector3(size.x + 0.08, 0.05, size.z + 0.08), at + Vector3(0, 0.19 + size.y - 0.03, 0),
		_flat(Color(0.7, 0.68, 0.62), 0.2), false)


func _goods_shelf(at: Vector3, length: float, yaw := 0.0) -> void:
	var holder := Node3D.new()
	holder.position = at
	holder.rotation.y = yaw
	add_child(holder)
	var metal := _flat(Color(0.75, 0.76, 0.78), 0.4)
	_box(Vector3(0.08, 1.8, length), Vector3(0, 1.09, 0), metal, true, holder)
	var rng := RandomNumberGenerator.new()
	rng.seed = hash(at)
	for level in 3:
		var y := 0.45 + level * 0.52
		_box(Vector3(0.7, 0.04, length), Vector3(0, y, 0), metal, false, holder)
		for side in [-0.2, 0.2]:
			var z := -length * 0.5 + 0.15
			while z < length * 0.5 - 0.15:
				var tall := rng.randf_range(0.18, 0.36)
				var colour := Color.from_hsv(rng.randf(), 0.6, 0.75).to_html(false)
				_box(Vector3(0.22, tall, 0.18), Vector3(side, y + 0.02 + tall * 0.5, z), _flat(Color(colour), 0.6), false, holder)
				z += 0.26
	var body := StaticBody3D.new()
	var collider := CollisionShape3D.new()
	var shape := BoxShape3D.new()
	shape.size = Vector3(0.7, 1.8, length)
	collider.shape = shape
	collider.position.y = 1.09
	body.add_child(collider)
	holder.add_child(body)


func _display_case(at: Vector3, base: Material) -> void:
	_box(Vector3(1.6, 0.8, 0.8), at + Vector3(0, 0.59, 0), base, true)
	var glass := _flat(Color(0.8, 0.9, 1.0, 0.18), 0.02)
	glass.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	_box(Vector3(1.6, 0.35, 0.8), at + Vector3(0, 1.17, 0), glass, true)
	var gold := _flat(Color(1.0, 0.76, 0.3), 0.2)
	gold.metallic = 1.0
	for i in 5:
		_box(Vector3(0.1, 0.07, 0.1), at + Vector3(-0.55 + i * 0.28, 1.04, 0), gold, false)


# --- primitives ---------------------------------------------------------------

func _box(size: Vector3, at: Vector3, material: Material, solid: bool, parent: Node3D = null) -> void:
	var mesh := MeshInstance3D.new()
	var box := BoxMesh.new()
	box.size = size
	mesh.mesh = box
	mesh.material_override = material
	mesh.position = at
	if size.length() < 1.5:
		mesh.visibility_range_end = 45.0
	else:
		mesh.visibility_range_end = 220.0
	(parent if parent else self).add_child(mesh)
	if solid:
		var body := StaticBody3D.new()
		body.position = at
		var collider := CollisionShape3D.new()
		var shape := BoxShape3D.new()
		shape.size = size
		collider.shape = shape
		body.add_child(collider)
		(parent if parent else self).add_child(body)


func _cylinder(radius: float, thickness: float, at: Vector3, material: Material) -> void:
	var mesh := MeshInstance3D.new()
	var cylinder := CylinderMesh.new()
	cylinder.top_radius = radius
	cylinder.bottom_radius = radius
	cylinder.height = thickness
	mesh.mesh = cylinder
	mesh.material_override = material
	mesh.position = at
	mesh.rotation.x = PI / 2
	add_child(mesh)


func _prop(prop: String, at: Vector3, yaw_degrees: float, degrees := Vector3.ZERO) -> void:
	var visual: Node3D = (load(PROPS % [prop, prop]) as PackedScene).instantiate()
	var holder := StaticBody3D.new()
	holder.position = at
	holder.rotation_degrees = Vector3(degrees.x, yaw_degrees, degrees.z)
	holder.add_child(visual)
	add_child(holder)
	for mesh: MeshInstance3D in visual.find_children("*", "MeshInstance3D", true, false):
		mesh.visibility_range_end = 40.0
		var box := BuildingFactory._relative(mesh, holder) * mesh.mesh.get_aabb()
		var collider := CollisionShape3D.new()
		var shape := BoxShape3D.new()
		shape.size = box.size
		collider.shape = shape
		collider.position = box.get_center()
		holder.add_child(collider)


static func _flat(colour: Color, roughness: float) -> StandardMaterial3D:
	var key := "%s/%s" % [colour.to_html(), roughness]
	if not _materials.has(key):
		var material := StandardMaterial3D.new()
		material.albedo_color = colour
		material.roughness = roughness
		_materials[key] = material
	return _materials[key]


static func _glow() -> StandardMaterial3D:
	var material := _flat(Color(1.0, 0.97, 0.9), 1.0)
	material.emission_enabled = true
	material.emission = Color(1.0, 0.95, 0.85)
	material.emission_energy_multiplier = 2.0
	return material


static func _textured(name: String, metres: float, tint: Color) -> StandardMaterial3D:
	var key := "%s/%s/%s" % [name, metres, tint]
	if not _materials.has(key):
		var material := StandardMaterial3D.new()
		material.albedo_texture = load(MATERIALS % [name, "Color"])
		material.albedo_color = tint
		material.normal_enabled = true
		material.normal_texture = load(MATERIALS % [name, "NormalGL"])
		material.roughness_texture = load(MATERIALS % [name, "Roughness"])
		material.uv1_triplanar = true
		material.uv1_world_triplanar = true
		material.uv1_scale = Vector3.ONE / metres
		_materials[key] = material
	return _materials[key]
