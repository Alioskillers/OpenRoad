class_name CityLayout
extends RefCounted
## Pure description of the city, computed from data/city.json: road lines, blocks
## and building lots. Meshes, the map and (later) the road graph all derive from it.

## Yaw that turns a building's front (local +Z) toward each side of a block.
const FACING := {"south": 0.0, "north": PI, "east": PI / 2.0, "west": -PI / 2.0}
const WIDTHS := [10.0, 12.0, 16.0]
const ALLEY := 5.0

var data: Dictionary
var blocks: int
var pitch: float
var half_extent: float
## Each lot: {position: front-centre Vector3, yaw, width, depth, block: Vector2i, district, place}
var lots: Array[Dictionary] = []


static func load_from(path := "res://data/city.json") -> CityLayout:
	var layout := CityLayout.new()
	layout.data = JSON.parse_string(FileAccess.get_file_as_string(path))
	layout.blocks = int(layout.data.blocks)
	layout.pitch = layout.data.block_pitch
	layout.half_extent = layout.blocks * layout.pitch * 0.5
	layout._make_lots()
	return layout


## Position of road line i (0..blocks) along either axis.
func line(i: int) -> float:
	return i * pitch - half_extent


func road(i: int) -> Dictionary:
	for avenue in data.avenue_lines:
		if int(avenue) == i:
			return data.avenue
	return data.street


## Kerb-to-building distance from the centre of road line i.
func road_half_width(i: int) -> float:
	var spec := road(i)
	return spec.asphalt * 0.5 + spec.sidewalk


## Buildable ground of a block, sidewalks excluded.
func block_rect(bx: int, bz: int) -> Rect2:
	var start := Vector2(line(bx) + road_half_width(bx), line(bz) + road_half_width(bz))
	var end := Vector2(line(bx + 1) - road_half_width(bx + 1), line(bz + 1) - road_half_width(bz + 1))
	return Rect2(start, end - start)


func district(bx: int, bz: int) -> String:
	var ring := maxf(absf(bx + 0.5 - blocks * 0.5), absf(bz + 0.5 - blocks * 0.5))
	if ring <= 1.6:
		return "downtown"
	if ring <= 3.1:
		return "midtown"
	return "outskirts"


func tower_block() -> Vector2i:
	return Vector2i(int(data.tower.block[0]), int(data.tower.block[1]))


func tower_lot() -> Dictionary:
	var rect := block_rect(tower_block().x, tower_block().y)
	var size: float = data.tower.size
	var centre := rect.get_center()
	return {
		"position": Vector3(centre.x, 0.0, centre.y + size * 0.5), "yaw": 0.0,
		"width": size, "depth": size, "block": tower_block(), "district": "downtown",
		"place": {"id": "tower", "name": "Aldercrest Tower"},
	}


## World-space rectangle a lot covers on the ground.
static func footprint(lot: Dictionary) -> Rect2:
	var basis := Basis(Vector3.UP, lot.yaw)
	var front: Vector3 = lot.position
	var a: Vector3 = front + basis * Vector3(-lot.width * 0.5, 0, 0)
	var b: Vector3 = front + basis * Vector3(lot.width * 0.5, 0, -lot.depth)
	return Rect2(Vector2(minf(a.x, b.x), minf(a.z, b.z)), Vector2(absf(a.x - b.x), absf(a.z - b.z)))


## Every enterable location including the tower, by id.
func places() -> Dictionary:
	var found := {"tower": tower_lot()}
	for lot in lots:
		if not lot.place.is_empty():
			found[lot.place.id] = lot
	return found


func _make_lots() -> void:
	var rng := RandomNumberGenerator.new()
	rng.seed = int(data.seed)
	for bx in blocks:
		for bz in blocks:
			if Vector2i(bx, bz) == tower_block():
				continue
			_fill_block(bx, bz, rng)


func _fill_block(bx: int, bz: int, rng: RandomNumberGenerator) -> void:
	var rect := block_rect(bx, bz)
	var depth: float = data.lot_depth
	for side: String in FACING:
		var horizontal: bool = side == "south" or side == "north"
		# North and south rows own the corners; east and west rows fit between them.
		var start := rect.position.x if horizontal else rect.position.y + depth
		var end := rect.end.x if horizontal else rect.end.y - depth
		var place := {}
		var width := 0.0
		for candidate: Dictionary in data.places:
			if int(candidate.block[0]) == bx and int(candidate.block[1]) == bz and candidate.side == side:
				place = candidate
				width = candidate.width
		if not place.is_empty():
			var middle := (start + end) * 0.5
			_add_lot(rect, side, middle, width, bx, bz, place)
			_fill_run(rect, side, start, middle - width * 0.5, bx, bz, rng)
			_fill_run(rect, side, middle + width * 0.5, end, bx, bz, rng)
		elif side == "east":
			# An alley into the courtyard, so back doors can be reached.
			var middle := (start + end) * 0.5
			_fill_run(rect, side, start, middle - ALLEY * 0.5, bx, bz, rng)
			_fill_run(rect, side, middle + ALLEY * 0.5, end, bx, bz, rng)
		else:
			_fill_run(rect, side, start, end, bx, bz, rng)


func _fill_run(rect: Rect2, side: String, start: float, end: float, bx: int, bz: int,
		rng: RandomNumberGenerator) -> void:
	var cursor := start
	while end - cursor >= WIDTHS[0]:
		var width: float = WIDTHS[rng.randi() % WIDTHS.size()]
		if width > end - cursor:
			width = WIDTHS[0]
		_add_lot(rect, side, cursor + width * 0.5, width, bx, bz, {})
		cursor += width


func _add_lot(rect: Rect2, side: String, along: float, width: float, bx: int, bz: int,
		place: Dictionary) -> void:
	var at := Vector3.ZERO
	match side:
		"south":
			at = Vector3(along, 0, rect.end.y)
		"north":
			at = Vector3(along, 0, rect.position.y)
		"east":
			at = Vector3(rect.end.x, 0, along)
		"west":
			at = Vector3(rect.position.x, 0, along)
	lots.append({
		"position": at, "yaw": FACING[side], "width": width, "depth": float(data.lot_depth),
		"block": Vector2i(bx, bz), "district": district(bx, bz), "place": place,
	})
