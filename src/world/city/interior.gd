class_name Interior
extends Node3D
## An enterable ground floor: walls, glazed storefront, front and back doors and
## furniture. Local space matches a building lot: front face on z=0, inside is -Z.

const HEIGHT := 3.4
const WALL := 0.25
const DOOR_WIDTH := 1.4
## Both doors share this x, so there is always a straight way through.
const DOOR_X := 0.0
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
	var ceiling := _flat(Color(0.93, 0.92, 0.89), 0.9)
	ceiling.emission_enabled = true
	ceiling.emission = Color(0.2, 0.19, 0.17)
	_box(Vector3(width, 0.2, depth), Vector3(0, HEIGHT + 0.1, front - depth * 0.5), ceiling, true)
	_trim(front, back)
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
	_furnish()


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
# Yaw 0 faces the street (+Z), 180 faces the back wall, 90 faces +X, -90 faces -X.

const FLOOR_Y := 0.19
## Shelf tops of the "gondola" model.
const SHELVES := [0.16, 0.57, 0.98, 1.39]
## [model, width along a shelf]
const GROCERIES := [["long_life_food", 0.54], ["russian_food_cans_01", 0.17], ["oil_tin", 0.14],
	["long_life_food", 0.54], ["jug_01", 0.3], ["cigarette_pack", 0.09], ["russian_food_cans_01", 0.17]]
const HOUSEHOLD := [["bleach_bottle", 0.11], ["all_purpose_cleaner", 0.18], ["multi_cleaner_bottle", 0.11],
	["plastic_bottle_gallon", 0.19], ["cleaner_tin_01", 0.11]]
const MOTORING := [["oil_tin", 0.14], ["lubricant_spray", 0.09], ["spray_paint_bottles", 0.19],
	["plastic_bottle_gallon", 0.19]]

var _goods := {}  # model -> transforms, drawn together once the room is built
var _rng := RandomNumberGenerator.new()


func _put(prop: String, x: float, z: float, yaw := 0.0, solid := true, y := FLOOR_Y,
		size := Vector3.ONE) -> void:
	Props.put(self, prop, Vector3(x, y, z), yaw, solid, 45.0, size)


## A small object resting on a surface at height y.
func _item(prop: String, x: float, y: float, z: float, yaw := 0.0, scale_ := 1.0) -> void:
	_goods.get_or_add(prop, []).append(
		Transform3D(Basis(Vector3.UP, deg_to_rad(yaw)).scaled(Vector3.ONE * scale_), Vector3(x, y, z)))


## Flat against the back wall, a side wall (side -1 or 1) or the front glass.
func _on_back(prop: String, x: float, back: float, solid := true, y := FLOOR_Y) -> void:
	_put(prop, x, back + WALL + 0.02 - Props.bounds(prop).position.z, 0.0, solid, y)


func _on_side(prop: String, side: float, z: float, solid := true, y := FLOOR_Y) -> void:
	var x: float = side * (width * 0.5 - WALL - 0.02 + Props.bounds(prop).position.z)
	_put(prop, x, z, -90.0 * side, solid, y)


func _on_front(prop: String, x: float, front: float, solid := true, y := FLOOR_Y) -> void:
	_put(prop, x, front - WALL - 0.02 + Props.bounds(prop).position.z, 180.0, solid, y)


## A run of stocked shelf units along the room's depth.
func _aisle(x: float, z: float, units: int, products: Array) -> void:
	for i in units:
		var middle := z + (i - (units - 1) * 0.5) * 1.22
		_put("gondola", x, middle, 90.0)
		for face in [-1.0, 1.0]:
			for level: float in SHELVES:
				_stock(x + face * 0.22, FLOOR_Y + level, middle, products)


func _stock(x: float, y: float, middle: float, products: Array) -> void:
	var product: Array = products[_rng.randi() % products.size()]
	var space: float = product[1]
	var count := int(1.14 / space)
	for i in count:
		var z := middle + (i - (count - 1) * 0.5) * space
		_item(product[0], x, y, z, 90.0 + _rng.randf_range(-8.0, 8.0))


func _ceiling_lights(front: float) -> void:
	for x in [-width * 0.28, width * 0.28]:
		for z in [front - depth * 0.3, front - depth * 0.72]:
			_put("mounted_fluorescent_lights", x, z, 0.0, false, HEIGHT - 0.05)


func _cameras(back: float) -> void:
	for side in [-1.0, 1.0]:
		_put("security_camera_01", side * (width * 0.5 - 0.6), back + 0.6, -35.0 * side, false, 2.75)


func _furnish() -> void:
	_rng.seed = hash(id)
	call("_furnish_" + id, front_z(), front_z() - depth)
	for prop: String in _goods:
		Props.scatter(self, prop, _goods[prop], 32.0)
	_goods.clear()


func _furnish_house(front: float, back: float) -> void:
	# Living room.
	_put("rug", -3.4, front - 2.9, 0.0, false)
	_put("Sofa_01", -3.4, front - 4.1, 0.0)
	_put("CoffeeTable_01", -3.4, front - 2.7, 0.0)
	_item("fancy_picture_frame_01", -5.66, 1.55, front - 3.2, 90.0)
	_on_front("ClassicConsole_01", -3.4, front)
	_put("Television_01", -3.4, front - 0.62, 180.0, false, FLOOR_Y + 0.95)
	_put("modern_arm_chair_01", -5.0, front - 2.6, 70.0)
	_put("modern_ceiling_lamp_01", -3.4, front - 2.7, 0.0, false, HEIGHT - 0.95)
	_item("boombox", -4.0, FLOOR_Y + 0.52, front - 2.7, 15.0, 0.7)
	_item("ceramic_vase_01", -2.9, FLOOR_Y + 0.52, front - 2.6)
	# Kitchen and table.
	_on_side("kitchen_unit", 1.0, front - 2.6)
	_on_side("electric_stove", 1.0, front - 4.2)
	_item("vintage_electric_kettle", 5.45, FLOOR_Y + 0.91, front - 1.8, -90.0)
	_item("vintage_microwave", 5.4, FLOOR_Y + 0.91, front - 2.9, -90.0, 0.55)
	_put("dining_table", 2.7, front - 3.2, 90.0, true, FLOOR_Y, Vector3(0.75, 1, 0.75))
	_put("dining_chair_02", 1.75, front - 3.2, 90.0)
	_put("dining_chair_02", 3.65, front - 3.2, -90.0)
	_item("jug_01", 2.7, FLOOR_Y + 0.88, front - 3.0)
	_item("food_apple_01", 2.65, FLOOR_Y + 0.88, front - 3.5)
	_item("food_apple_01", 2.8, FLOOR_Y + 0.88, front - 3.56, 40.0)
	# Bedroom behind a partition.
	_box(Vector3(0.15, HEIGHT, 4.0), Vector3(1.6, HEIGHT * 0.5, back + 2.2), _flat(Color(0.86, 0.8, 0.68), 0.9), true)
	_on_back("GothicBed_01", 3.6, back)
	_on_back("painted_wooden_nightstand", 5.0, back)
	_on_side("GothicCabinet_01", 1.0, back + 3.4)
	_item("wall_clock", 3.6, 2.3, back + 0.3)
	# Desk.
	_on_back("metal_office_desk", -4.0, back)
	_put("mid_century_lounge_chair", -4.0, back + 1.7, 180.0, true, FLOOR_Y, Vector3.ONE * 0.85)
	_item("classic_laptop", -4.2, FLOOR_Y + 0.79, back + 0.75, 0.0, 0.7)
	_item("desk_lamp_arm_01", -3.3, FLOOR_Y + 0.79, back + 0.65, -30.0, 0.8)
	_on_back("painted_wooden_cabinet", -1.9, back)
	_item("potted_plant_04", -1.9, FLOOR_Y + 1.18, back + 0.55)
	_item("throw_pillows_01", -3.4, FLOOR_Y + 0.42, front - 4.2, 0.0, 0.75)
	_put("ceiling_fan", -1.8, front - 7.0, 0.0, false, HEIGHT - 0.52)
	for z in [front - 5.4, front - 7.4]:
		_item("fancy_picture_frame_01", -width * 0.5 + 0.34, 1.6, z, 90.0, 1.3)
	_item("fancy_picture_frame_01", -0.4 - 1.7, 1.75, back + 0.34, 0.0, 1.2)
	_on_side("ClassicConsole_01", -1.0, front - 6.4)
	_item("ceramic_vase_01", -width * 0.5 + 0.55, FLOOR_Y + 0.95, front - 6.1)
	_item("marble_bust_01", -width * 0.5 + 0.55, FLOOR_Y + 0.95, front - 6.8, 90.0, 0.8)
	_put("cardboard_box_01", 5.2, back + 4.9, 15.0)
	_put("potted_plant_02", width * 0.5 - 0.8, front - 0.8)
	_put("potted_plant_01", -width * 0.5 + 0.7, back + 4.6)


func _furnish_market(front: float, back: float) -> void:
	_aisle(-6.3, front - 5.8, 4, GROCERIES)
	_aisle(-3.6, front - 5.8, 4, HOUSEHOLD)
	_aisle(2.7, front - 5.8, 4, GROCERIES)
	for i in 4:
		_on_back("drinks_fridge", -7.9 + i * 1.34, back)
	_on_back("drinks_fridge", -2.2, back)
	_wall_shelves(-1.0, front - 6.4, 6, HOUSEHOLD)
	_wall_shelves(1.0, front - 8.6, 3, GROCERIES)
	_aisle(5.0, front - 7.6, 2, MOTORING)
	for x in [-5.0, -2.2, 1.6]:
		_put("wooden_crate_01", x, front - 1.0, 0.0)
		for i in 10:
			_item("food_apple_01" if x < 0.0 else "lemon", x - 0.32 + (i % 5) * 0.16, FLOOR_Y + 0.34,
				front - 1.1 + (i / 5) * 0.2, i * 61.0)
	# Fresh food on two tables at the back.
	for x in [3.0, 5.3]:
		_put("shop_counter", x, back + 1.3, 0.0)
		for i in 14:
			var at := Vector3(x - 0.85 + (i % 7) * 0.28, FLOOR_Y + 1.03, back + 1.1 + (i / 7) * 0.34)
			if x < 4.0:
				_item("food_apple_01" if i % 7 < 4 else "lemon", at.x, at.y, at.z, i * 47.0)
			else:
				_item("croissant", at.x, at.y, at.z, i * 23.0)
	# Checkout.
	_put("shop_counter", 6.2, front - 3.2, -90.0)
	_put("CashRegister_01", 6.2, front - 3.6, 90.0, false, FLOOR_Y + 1.03)
	_item("cigarette_pack", 6.1, FLOOR_Y + 1.03, front - 2.6, 90.0)
	_on_side("vending_machine", 1.0, front - 2.2)
	_on_side("atm", -1.0, front - 1.4)
	_put("WetFloorSign_01", 1.6, front - 8.6, 30.0, false)
	_put("korean_fire_extinguisher_01", width * 0.5 - 0.5, back + 2.5, -90.0, false)
	_put("cardboard_box_01", 7.8, back + 0.8, 20.0)
	_put("cardboard_box_01", 7.2, back + 0.7, -12.0)
	_put("hand_truck", 8.2, back + 1.8, -90.0, false)
	_ceiling_lights(front)
	_cameras(back)


func _furnish_gas(front: float, back: float) -> void:
	_aisle(-7.5, (front + back) * 0.5, 3, GROCERIES)
	_aisle(-4.5, (front + back) * 0.5, 3, MOTORING)
	for i in 4:
		_on_back("drinks_fridge", -13.6 + i * 1.34, back)
	_wall_shelves(-1.0, (front + back) * 0.5, 4, GROCERIES)
	_aisle(3.6, (front + back) * 0.5 - 0.6, 2, GROCERIES)
	for x in [2.4, 3.5]:
		_put("potted_plant_04", x, front - 0.7, 0.0, false, FLOOR_Y, Vector3.ONE * 2.0)
	_put("shop_counter", 8.0, front - 2.4, 0.0)
	_put("shop_counter", 10.05, front - 2.4, 0.0)
	_put("CashRegister_01", 8.2, front - 2.4, 180.0, false, FLOOR_Y + 1.03)
	for i in 8:
		_item("cigarette_pack", 9.3 + i * 0.12, FLOOR_Y + 1.03, front - 2.3)
	_on_back("painted_wooden_cabinet", 8.0, back)
	_item("vintage_electric_kettle", 7.7, FLOOR_Y + 1.18, back + 0.55)
	_item("jug_01", 8.3, FLOOR_Y + 1.18, back + 0.55)
	_on_back("vending_machine", 12.0, back)
	_on_side("gondola", 1.0, front - 4.0)
	for level: float in SHELVES:
		_stock(width * 0.5 - 0.65, FLOOR_Y + level, front - 4.0, MOTORING)
	_put("metal_jerrycan", 13.6, front - 1.2, 40.0, false)
	_put("korean_fire_extinguisher_01", 6.6, back + 0.6, 0.0, false)
	_ceiling_lights(front)
	_cameras(back)
	# Forecourt.
	Props.put(self, "forecourt_canopy", Vector3(0, 0.16, -3.6), 0.0, false, 220.0)
	for x in [-8.0, 8.0]:
		_solid(Vector3(0.36, 4.1, 0.36), Vector3(x, 2.2, -3.6))
	for x in [-5.0, 5.0]:
		Props.put(self, "pump_island", Vector3(x, 0.16, -3.6), 0.0, false, 90.0)
		_solid(Vector3(2.3, 0.3, 0.95), Vector3(x, 0.26, -3.6))
		Props.put(self, "fuel_pump", Vector3(x, 0.3, -3.6), 0.0, true, 110.0)
	Props.put(self, "price_sign", Vector3(-13.5, 0.16, -1.2), 0.0, true, 150.0)
	Props.put(self, "metal_trash_can", Vector3(12.8, 0.16, -7.4), 0.0, true, 60.0, Vector3.ONE * 0.8)
	Props.put(self, "vending_machine", Vector3(-12.0, 0.16, -7.55), 0.0, true, 80.0)


func _furnish_auto(front: float, back: float) -> void:
	# A customer's car up on the lift.
	_put("car_lift", 5.8, -6.0, 0.0, false)
	for x in [4.25, 7.35]:
		_solid(Vector3(0.3, 2.8, 0.35), Vector3(x, 1.6, -6.0))
	var car: Node3D = (load(Car.MODEL % "impala") as PackedScene).instantiate()
	car.position = Vector3(5.8, 1.32, -6.0)
	add_child(car)
	for mesh_: MeshInstance3D in car.find_children("*", "MeshInstance3D", true, false):
		mesh_.visibility_range_end = 45.0
	_on_back("old_military_compressor", 9.6, back)
	_on_back("drill_press_01", 8.0, back)
	# Work benches.
	for x in [2.4, 4.45]:
		_on_back("shop_counter", x, back)
	_item("bench_vice_01", 1.8, FLOOR_Y + 1.03, back + 0.7)
	_item("metal_toolbox", 3.2, FLOOR_Y + 1.03, back + 0.6, 10.0)
	_item("crowbar_01", 4.4, FLOOR_Y + 1.03, back + 0.7, 70.0)
	_item("lubricant_spray", 4.9, FLOOR_Y + 1.03, back + 0.5)
	_item("oil_tin", 5.15, FLOOR_Y + 1.03, back + 0.55, 30.0)
	# A second job waiting on the floor.
	var waiting: Node3D = (load(Car.MODEL % "silverado") as PackedScene).instantiate()
	waiting.position = Vector3(-4.4, FLOOR_Y, -6.6)
	waiting.rotation_degrees.y = 90.0
	add_child(waiting)
	for mesh_: MeshInstance3D in waiting.find_children("*", "MeshInstance3D", true, false):
		mesh_.visibility_range_end = 45.0
	_solid(Vector3(5.2, 1.5, 2.0), Vector3(-4.4, 0.95, -6.6))
	_wall_shelves(1.0, -8.0, 3, MOTORING)
	for x in [-5.6, -3.6, -1.9]:
		_on_back("shop_counter", x, back)
		_item("metal_toolbox", x - 0.4, FLOOR_Y + 1.03, back + 0.6, 12.0)
		_item("spray_paint_bottles", x + 0.4, FLOOR_Y + 1.03, back + 0.55)
		_item("rusted_wheel_rim_01", x + 0.05, FLOOR_Y + 1.03, back + 0.6, 8.0)
	_put("metal_tool_chest", 2.6, -8.4, 200.0)
	_put("tool_cart", 3.2, -3.6, 20.0)
	_put("WetFloorSign_01", 2.2, -5.4, -25.0, false)
	_put("tool_cart", 8.6, -5.2, 75.0)
	for i in 3:
		_on_front("metal_tool_chest", -7.0 + i * 1.2, front)
	for i in 3:
		for j in 4:
			_item("old_tyre", -width * 0.5 + 0.9 + i * 0.72, FLOOR_Y + j * 0.17, back + 0.9, j * 31.0)
	_solid(Vector3(2.2, 0.7, 0.7), Vector3(-width * 0.5 + 1.6, 0.55, back + 0.9))
	# The old_tyre model stands upright; lay the stack flat.
	for i in _goods["old_tyre"].size():
		var flat_: Transform3D = _goods["old_tyre"][i]
		flat_.basis = flat_.basis * Basis(Vector3.RIGHT, PI / 2)
		flat_.origin.y += 0.08
		_goods["old_tyre"][i] = flat_
	_put("rusted_wheel_rim_01", -6.4, back + 0.7, 0.0, false)
	_put("rusted_wheel_rim_01", -5.9, back + 0.8, 25.0, false)
	_put("Barrel_01", width * 0.5 - 0.7, -2.0)
	_put("Barrel_01", width * 0.5 - 0.75, -2.8, 80.0)
	_put("metal_jerrycan", 2.0, -1.0, 15.0, false)
	_put("portable_generator", 9.4, -8.6, -90.0)
	_put("hand_truck", -3.0, back + 0.6, 0.0, false)
	_put("korean_fire_extinguisher_01", 1.2, back + 0.6, 0.0, false)
	# Office corner.
	_on_side("metal_office_desk", -1.0, -4.0)
	_put("mid_century_lounge_chair", -width * 0.5 + 1.9, -4.0, -90.0, true, FLOOR_Y, Vector3.ONE * 0.85)
	_item("classic_laptop", -width * 0.5 + 0.8, FLOOR_Y + 0.79, -4.0, 90.0, 0.7)
	_item("wall_clock", -width * 0.5 + 0.3, 2.3, -4.0, 90.0)
	_ceiling_lights(front)


func _furnish_guns(front: float, back: float) -> void:
	var counter_z := front - depth * 0.55
	for x in [-4.6, -2.55, 2.55, 4.6]:
		_put("shop_counter", x, counter_z, 0.0)
	var top := FLOOR_Y + 1.03
	for x in [-5.0, -3.6, -2.2, 2.2, 3.6, 5.0]:
		_item("service_pistol", x, top, counter_z + 0.1, 25.0)
		_item("ammo_box", x + 0.45, top, counter_z - 0.05, 80.0)
	_item("binoculars", -4.2, top, counter_z, 160.0)
	_item("hatchet", 4.3, top, counter_z + 0.1, 70.0)
	_put("CashRegister_01", 1.95, counter_z - 0.05, 0.0, false, top)
	for x in [-5.0, -2.35, 2.35, 5.0]:
		_on_back("gun_rack", x, back)
		for level in 4:
			_item("bolt_action_rifle_7_62", x, FLOOR_Y + 0.8 + level * 0.4, back + WALL + 0.24, 0.0)
	for side in [-1.0, 1.0]:
		_put("wooden_military_crate", side * 5.4, front - 1.0, 0.0)
		_put("wooden_crate_01", side * 5.4, front - 1.0, 12.0, false, FLOOR_Y + 0.46)
		_on_side("painted_wooden_cabinet", side, front - 3.4)
		_item("ammo_box", side * 6.4, FLOOR_Y + 1.18, front - 3.2, 90.0 * side)
		_item("medical_box", side * 6.4, FLOOR_Y + 1.18, front - 3.7, 90.0 * side)
	for side in [-1.0, 1.0]:
		_on_side("gun_rack", side, front - 6.6)
		for level in 4:
			_item("bolt_action_rifle_7_62", side * (width * 0.5 - WALL - 0.24), FLOOR_Y + 0.8 + level * 0.4,
				front - 6.6, -90.0 * side)
		_on_side("gun_rack", side, front - 9.3)
		for level in 4:
			var blade := "machete" if level % 2 == 0 else "baseball_bat"
			var turn := Basis(Vector3.RIGHT, PI / 2)  # upright model laid along the wall
			_goods.get_or_add(blade, []).append(Transform3D(turn,
				Vector3(side * (width * 0.5 - WALL - 0.24), FLOOR_Y + 0.88 + level * 0.4, front - 9.75)))
		_put("shop_counter", side * 3.6, front - 3.2, 0.0)
		for i in 5:
			_item("ammo_box", side * 3.6 - 0.7 + i * 0.35, FLOOR_Y + 1.03, front - 3.2, 90.0)
	_put("standing_chalkboard_01", 1.7, front - 1.2, -20.0, false)
	_item("baseball_bat", -6.5, FLOOR_Y, front - 2.0)
	_ceiling_lights(front)
	_cameras(back)


func _furnish_jewelry(front: float, back: float) -> void:
	for x in [-3.8, 3.8]:
		for i in 3:
			_put("display_case", x, front - 2.5 - i * 2.6, 90.0)
	for side in [-1.0, 1.0]:
		for i in 2:
			_on_side("display_case", side, front - 3.6 - i * 4.2)
		_put("marble_bust_01", side * 1.7, front - 1.0, 180.0 - 30.0 * side, false, FLOOR_Y + 0.62)
		_put("painted_wooden_nightstand", side * 1.7, front - 1.0, 0.0)
	_put("rug", 0.0, front - 5.0, 90.0, false, FLOOR_Y, Vector3(1.8, 1, 0.55))
	_put("shop_counter", -3.6, back + 1.6, 0.0)
	_put("CashRegister_01", -3.9, back + 1.55, 0.0, false, FLOOR_Y + 1.03)
	_put("vault_door", 3.8, back + WALL + 0.14, 0.0, false, FLOOR_Y, Vector3.ONE * 0.65)
	_solid(Vector3(2.1, 2.2, 0.35), Vector3(3.8, 1.3, back + WALL + 0.18))
	_item("marble_bust_01", -1.7, FLOOR_Y + 1.03, back + 1.6)
	_put("modern_arm_chair_01", width * 0.5 - 1.0, front - 1.4, -120.0)
	_put("potted_plant_02", -width * 0.5 + 0.8, front - 0.9)
	_put("potted_plant_01", width * 0.5 - 0.8, back + 3.0)
	_put("Chandelier_01", 0.0, front - 3.5, 0.0, false, HEIGHT - 0.8)
	_put("Chandelier_01", 0.0, front - 8.5, 0.0, false, HEIGHT - 0.8)
	for side in [-1.0, 1.0]:
		_item("fancy_picture_frame_01", side * (width * 0.5 - 0.29), 1.8, front - 6.0, -90.0 * side)
	_cameras(back)


func _furnish_bank(front: float, back: float) -> void:
	var teller_z := front - depth * 0.55
	for side in [-1.0, 1.0]:
		for i in 5:
			_put("teller_counter", side * (2.0 + i * 2.06), teller_z, 0.0)
		for i in 3:
			_put("rope_barrier", side * 2.4, teller_z + 1.4 + i * 1.65, 90.0, false)
		_put("painted_wooden_bench", side * (width * 0.5 - 0.7), front - 4.6, -90.0 * side, true, FLOOR_Y,
			Vector3(1.6, 1, 1))
		_put("potted_plant_02", side * (width * 0.5 - 0.9), front - 0.9)
		_put("Chandelier_01", side * 5.0, front - 3.2, 0.0, false, HEIGHT - 0.8)
		_item("fancy_picture_frame_01", side * (width * 0.5 - 0.29), 1.9, front - 4.6, -90.0 * side, 1.6)
	for i in 3:
		_on_side("atm", -1.0, front - 1.6 - i * 0.85)
	for side in [-1.0, 1.0]:
		var x: float = side * 6.6
		_put("rug", x, front - 2.6, 0.0, false)
		_put("CoffeeTable_01", x, front - 2.6, 0.0)
		_item("ceramic_vase_01", x, FLOOR_Y + 0.52, front - 2.6)
		_put("modern_arm_chair_01", x - 1.6, front - 2.6, 90.0)
		_put("modern_arm_chair_01", x + 1.6, front - 2.6, -90.0)
		_put("potted_plant_01", side * 1.5, front - 0.9)
		for i in 3:
			_item("fancy_picture_frame_01", side * (3.6 + i * 2.6), 2.35, back + 0.3, 0.0, 1.3)
	var marble := _flat(Color(0.82, 0.78, 0.7), 0.15)
	for x in [-width * 0.5 + 2.2, width * 0.5 - 2.2]:
		_column(Vector3(x, 0, front - 2.0), marble)
	_put("vault_door", -width * 0.28, back + WALL + 0.14, 0.0, false, FLOOR_Y, Vector3.ONE * 0.9)
	_solid(Vector3(3.0, 3.0, 0.35), Vector3(-width * 0.28, 1.6, back + WALL + 0.18))
	for x in [3.0, 6.5]:
		_put("metal_office_desk", x, back + 2.0, 180.0)
		_put("mid_century_lounge_chair", x, back + 1.0, 0.0, true, FLOOR_Y, Vector3.ONE * 0.85)
		_item("classic_laptop", x - 0.3, FLOOR_Y + 0.79, back + 1.9, 180.0, 0.7)
		_item("desk_lamp_arm_01", x + 0.65, FLOOR_Y + 0.79, back + 2.1, 140.0, 0.8)
	_item("wall_clock", 0.0, 2.95, back + 0.3, 0.0, 1.5)
	_on_back("ClassicConsole_01", 9.6, back)
	_item("marble_bust_01", 9.6, FLOOR_Y + 0.95, back + 0.6)
	_cameras(back)


func _furnish_tower(front: float, back: float) -> void:
	_put("reception_desk", -5.5, front - depth * 0.5, 0.0)
	_put("mid_century_lounge_chair", -5.5, front - depth * 0.5 - 1.2, 0.0, false, FLOOR_Y, Vector3.ONE * 0.85)
	_item("classic_laptop", -6.0, FLOOR_Y + 1.12, front - depth * 0.5 - 0.2, 180.0, 0.6)
	for x in [3.6, 6.1, 8.6]:
		_put("lift_doors", x, back + WALL + 0.02, 0.0, false)
	for side in [-1.0, 1.0]:
		var x: float = side * 6.6
		_put("rug", x, front - 3.4, 0.0, false)
		_put("sofa_03", x, front - 4.6, 0.0)
		_put("CoffeeTable_01", x, front - 3.0, 0.0)
		_put("modern_arm_chair_01", x - side * 1.9, front - 2.9, -80.0 * side)
		_item("ceramic_vase_01", x, FLOOR_Y + 0.52, front - 3.0)
		_put("potted_plant_02", side * (width * 0.5 - 0.9), front - 1.0)
		_put("potted_plant_01", side * (width * 0.5 - 0.8), back + 1.0)
		_put("Chandelier_01", x, front - 3.4, 0.0, false, HEIGHT - 0.8, Vector3(1.3, 1, 1.3))
		_item("fancy_picture_frame_01", side * (width * 0.5 - 0.29), 1.9, front - 8.0, -90.0 * side, 2.0)
	for side in [-1.0, 1.0]:
		var x: float = side * 6.6
		_put("rug", x, front - 11.0, 0.0, false)
		_put("CoffeeTable_01", x, front - 11.0, 0.0)
		_put("mid_century_lounge_chair", x - 1.6, front - 11.0, 90.0)
		_put("mid_century_lounge_chair", x + 1.6, front - 11.0, -90.0)
		_column(Vector3(side * 2.8, 0, front - 4.5), _flat(Color(0.75, 0.75, 0.78), 0.15))
		_column(Vector3(side * 2.8, 0, front - 11.5), _flat(Color(0.75, 0.75, 0.78), 0.15))
		for z in [front - 5.5, front - 11.0]:
			_put("planter_box_02", side * (width * 0.5 - 0.7), z, 90.0)
			_put("potted_plant_02", side * (width * 0.5 - 0.7), z, z * 40.0, false, FLOOR_Y + 0.35,
				Vector3.ONE * 0.8)
	_on_back("ClassicConsole_01", -4.0, back)
	_item("marble_bust_01", -4.0, FLOOR_Y + 0.95, back + 0.6)
	_item("wall_clock", -4.0, 2.4, back + 0.3, 0.0, 1.4)
	for x in [2.0, 3.8]:
		_put("rope_barrier", x, back + 3.0, 0.0, false)
	_cameras(back)


## Skirting along every wall, with wood panelling in the smarter rooms.
func _trim(front: float, back: float) -> void:
	var dark_wood := _textured("Wood049", 1.0, Color(0.55, 0.42, 0.32))
	var skirting := _flat(Color(0.12, 0.1, 0.09), 0.5)
	var panelled := id in ["house", "jewelry", "bank", "tower"]
	var half := width * 0.5 - WALL - 0.01
	var runs := [[Vector3(-half, 0, front - depth * 0.5), Vector2(0.03, depth - WALL * 2)],
		[Vector3(half, 0, front - depth * 0.5), Vector2(0.03, depth - WALL * 2)]]
	for side in [-1.0, 1.0]:
		var span := half - DOOR_WIDTH * 0.5
		runs.append([Vector3(side * (DOOR_WIDTH * 0.5 + span * 0.5), 0, back + WALL + 0.02), Vector2(span, 0.03)])
	for run: Array in runs:
		var at: Vector3 = run[0]
		var size: Vector2 = run[1]
		if panelled:
			_box(Vector3(size.x, 0.95, size.y), at + Vector3(0, FLOOR_Y + 0.475, 0), dark_wood, false)
			_box(Vector3(size.x + 0.03, 0.05, size.y + 0.03), at + Vector3(0, FLOOR_Y + 0.975, 0), skirting, false)
		_box(Vector3(size.x + 0.02, 0.12, size.y + 0.02), at + Vector3(0, FLOOR_Y + 0.06, 0), skirting, false)


## Stocked shelf units backed against a side wall.
func _wall_shelves(side: float, z: float, units: int, products: Array) -> void:
	var x: float = side * (width * 0.5 - WALL - 0.46)
	for i in units:
		var middle := z + (i - (units - 1) * 0.5) * 1.22
		_put("gondola", x, middle, -90.0 * side)
		for level: float in SHELVES:
			_stock(x - side * 0.22, FLOOR_Y + level, middle, products)


func _column(at: Vector3, material: Material) -> void:
	for part: Array in [[0.3, 0.16, 0.08], [0.2, HEIGHT - 0.3, HEIGHT * 0.5], [0.3, 0.14, HEIGHT - 0.07]]:
		var shape := CylinderMesh.new()
		shape.top_radius = part[0]
		shape.bottom_radius = part[0]
		shape.height = part[1]
		var mesh_ := MeshInstance3D.new()
		mesh_.mesh = shape
		mesh_.material_override = material
		mesh_.position = at + Vector3(0, part[2], 0)
		mesh_.visibility_range_end = 45.0
		add_child(mesh_)
	_solid(Vector3(0.45, HEIGHT, 0.45), at + Vector3(0, HEIGHT * 0.5, 0))


## An invisible collider.
func _solid(size: Vector3, at: Vector3) -> void:
	var shape := BoxShape3D.new()
	shape.size = size
	var collider := CollisionShape3D.new()
	collider.shape = shape
	var body := StaticBody3D.new()
	body.position = at
	body.add_child(collider)
	add_child(body)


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
