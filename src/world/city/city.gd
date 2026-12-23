class_name City
extends Node3D
## Builds the whole city from CityLayout.
##
## Level of detail: near buildings use full kit geometry (with automatic mesh
## simplification further out). Beyond HLOD_DISTANCE each 2 x 2 group of blocks
## is swapped for one mesh of textured boxes. Hidden buildings are skipped by
## occlusion culling.

const HLOD_DISTANCE := 200.0
const HLOD_BLOCKS := 2
const KERB := 0.16
## Facade paint colours, applied to masonry so neighbours differ.
const PAINTS := [Color(1, 1, 1), Color(1.08, 0.96, 0.86), Color(0.9, 0.96, 1.02), Color(1.1, 1.05, 0.93),
	Color(0.93, 0.98, 0.93), Color(1.08, 0.92, 0.88), Color(0.86, 0.84, 0.84), Color(1.14, 1.13, 1.1)]

var layout: CityLayout
var interiors := {}  # id -> Interior

var _factory := BuildingFactory.new()
var _chunks := {}  # Vector2i -> {hlod: MeshInstance3D, boxes: Array, details: Array}
var _solids := StaticBody3D.new()
var _rng := RandomNumberGenerator.new()


func _ready() -> void:
	layout = CityLayout.load_from()
	_rng.seed = int(layout.data.seed) + 1
	add_child(Daylight.new())
	add_child(_solids)
	_build_ground()
	_make_chunks()
	for lot in layout.lots:
		if lot.place.is_empty():
			_build_lot(lot)
		else:
			_build_place(lot)
	_build_place(layout.tower_lot())
	_finish_chunks()
	_build_street_furniture()
	var decor := CityDecor.new()
	decor.city = self
	add_child(decor)


## A spot on the pavement in front of each place, facing its door.
func arrival(id: String) -> Transform3D:
	var interior: Interior = interiors[id]
	var at := interior.front_entry() + interior.global_basis.z * 1.0
	return Transform3D(Basis(Vector3.UP, interior.global_rotation.y), at)


## Solid trunk for a tree planted by the decor pass.
func add_trunk(at: Vector3, size: float) -> void:
	_collider(Vector3(0.45, 3.0, 0.45) * Vector3(size, 1.0, size), at + Vector3(0, 1.5, 0))


# --- ground and roads ---------------------------------------------------------

func _build_ground() -> void:
	var extent := layout.half_extent + 30.0
	var asphalt := Interior._textured("Asphalt026C", 4.0, Color(0.55, 0.57, 0.63))
	# Slightly glossy, so the road catches the sun and reflects the city.
	asphalt.roughness = 0.62
	_slab(Vector3(extent * 2, 1.0, extent * 2), Vector3(0, -0.5, 0), asphalt)
	var paving := Interior._textured("PavingStones136", 2.4, Color(0.66, 0.69, 0.74))
	var courtyard := Interior._textured("Grass004", 2.5, Color(0.9, 0.92, 0.85))
	for bx in layout.blocks:
		for bz in layout.blocks:
			var rect := layout.block_rect(bx, bz)
			# Pavement reaches from the buildings to the kerb on all four sides.
			var west: float = layout.road(bx).sidewalk
			var east: float = layout.road(bx + 1).sidewalk
			var north: float = layout.road(bz).sidewalk
			var south: float = layout.road(bz + 1).sidewalk
			var outer := Rect2(rect.position - Vector2(west, north), rect.size + Vector2(west + east, north + south))
			_slab(Vector3(outer.size.x, KERB, outer.size.y),
				Vector3(outer.get_center().x, KERB * 0.5, outer.get_center().y), paving)
			var inner := rect.grow(-layout.data.lot_depth)
			_box_mesh(Vector3(inner.size.x, 0.01, inner.size.y),
				Vector3(inner.get_center().x, KERB + 0.006, inner.get_center().y), courtyard)
	# Invisible walls at the city limits.
	for side in [-1.0, 1.0]:
		_collider(Vector3(2, 20, extent * 2), Vector3(side * extent, 10, 0))
		_collider(Vector3(extent * 2, 20, 2), Vector3(0, 10, side * extent))
	_build_markings()


func _build_markings() -> void:
	var white: Array[Transform3D] = []
	var yellow: Array[Transform3D] = []
	for i in layout.blocks + 1:
		var at := layout.line(i)
		var wide: bool = layout.road(i).asphalt > layout.data.street.asphalt
		for j in layout.blocks:
			var start := layout.line(j) + layout.road_half_width(j)
			var end := layout.line(j + 1) - layout.road_half_width(j + 1)
			var along := start + 4.0
			while along < end - 3.0:
				for axis in 2:
					var turn := Basis(Vector3.UP, 0.0 if axis == 0 else PI / 2)
					var point := Vector3(at, 0.006, along) if axis == 0 else Vector3(along, 0.006, at)
					if wide:
						yellow.append(Transform3D(turn.scaled_local(Vector3(1, 1, 2.0)), point))
						for lane in [-3.5, 3.5]:
							white.append(Transform3D(turn, point + turn.x * lane))
					else:
						white.append(Transform3D(turn, point))
				along += 6.0
			# Zebra crossings at both ends of every street segment.
			for along_end in [start + 1.2, end - 1.2]:
				var asphalt: float = layout.road(i).asphalt
				var x := -asphalt * 0.5 + 0.6
				while x < asphalt * 0.5 - 0.3:
					white.append(Transform3D(Basis.IDENTITY.scaled(Vector3(3.2, 1, 0.8)), Vector3(at + x, 0.007, along_end)))
					white.append(Transform3D(Basis(Vector3.UP, PI / 2).scaled_local(Vector3(3.2, 1, 0.8)), Vector3(along_end, 0.007, at + x)))
					x += 1.2
	var stripe := BoxMesh.new()
	stripe.size = Vector3(0.15, 0.004, 3.0)
	_multimesh(stripe, Interior._flat(Color(0.82, 0.81, 0.76), 0.7), white, 250.0)
	_multimesh(stripe, Interior._flat(Color(0.85, 0.65, 0.1), 0.7), yellow, 250.0)


# --- buildings ----------------------------------------------------------------

func _make_chunks() -> void:
	var count := int(ceil(layout.blocks / float(HLOD_BLOCKS)))
	for cx in count:
		for cz in count:
			var node := MeshInstance3D.new()
			var size := layout.pitch * HLOD_BLOCKS
			node.position = Vector3(cx * size - layout.half_extent + size * 0.5, 0,
				cz * size - layout.half_extent + size * 0.5)
			node.visibility_range_begin = HLOD_DISTANCE
			add_child(node)
			_chunks[Vector2i(cx, cz)] = {"hlod": node, "boxes": [], "details": []}


func _build_lot(lot: Dictionary) -> void:
	var district: String = lot.district
	var transform := Transform3D(Basis(Vector3.UP, lot.yaw), lot.position + Vector3(0, KERB, 0))
	var width: float = lot.width
	var depth := 12.0
	var height := 0.0
	var mesh: ArrayMesh
	var tint := 0.0

	var ready_made := {10.0: "", 12.0: "Building_Small_1", 16.0: "Building_Medium_2_001"}
	var prebuilt_name: String = ready_made.get(width, "")
	if prebuilt_name != "" and district != "outskirts" and _rng.randf() < 0.3:
		var info := _factory.prebuilt(prebuilt_name)
		mesh = info.mesh
		height = info.height
		# Stretch slightly so it fills its lot exactly.
		transform.basis = transform.basis.scaled_local(Vector3(width / info.width, 1, 1))
		tint = 1.0
	else:
		var style: String
		var floors: int
		match district:
			"downtown":
				style = ["glass", "trim", "glass", "ornate"][_rng.randi() % 4]
				floors = [7, 9, 12, 15][_rng.randi() % 4]
			"midtown":
				style = ["brick", "ornate", "trim", "brick"][_rng.randi() % 4]
				floors = [4, 5, 7][_rng.randi() % 3]
			_:
				style = ["brick", "trim", "brick"][_rng.randi() % 3]
				floors = [2, 3, 3][_rng.randi() % 3]
		mesh = _factory.building(style, width, depth, floors)
		height = floors * BuildingFactory.FLOOR + 1.0
		tint = {"brick": 0.0, "ornate": 1.0, "trim": 2.0, "glass": 3.0}[style]
	_place_building(mesh, transform, lot, width, depth, height, tint, 0.0)


func _build_place(lot: Dictionary) -> void:
	var interior := Interior.create(lot.place, lot.width, lot.depth)
	interior.position = lot.position
	interior.rotation.y = lot.yaw
	add_child(interior)
	interiors[interior.id] = interior
	# Upper floors sit on top of the hand-built ground floor.
	var floors := 2
	var style := "brick"
	match interior.id:
		"tower":
			floors = int(layout.data.tower.floors)
			style = "glass"
		"bank":
			floors = 4
			style = "ornate"
		"jewelry":
			floors = 3
			style = "ornate"
		"house":
			floors = 1
		"market", "guns":
			floors = 3
		"gas", "auto":
			floors = 0
	var front := interior.front_z()
	var transform := Transform3D(Basis(Vector3.UP, lot.yaw),
		lot.position + Basis(Vector3.UP, lot.yaw) * Vector3(0, 0, front))
	var top := Interior.HEIGHT + 0.2
	if floors > 0:
		var width: float = floorf(lot.width / BuildingFactory.MODULE) * BuildingFactory.MODULE
		var mesh := _factory.building(style, width, interior.depth, floors, top)
		_place_building(mesh, transform, lot, width, interior.depth,
			top + floors * BuildingFactory.FLOOR + 1.0, {"brick": 0.0, "ornate": 1.0, "glass": 3.0}[style], top)


func _place_building(mesh: ArrayMesh, transform: Transform3D, lot: Dictionary, width: float,
		depth: float, height: float, tint: float, collide_from: float) -> void:
	var size: float = layout.pitch * HLOD_BLOCKS
	var block: Vector2i = lot.block
	var chunk: Dictionary = _chunks[Vector2i(block.x / HLOD_BLOCKS, block.y / HLOD_BLOCKS)]
	var instance := MeshInstance3D.new()
	instance.mesh = mesh
	instance.transform = transform
	var paint: Color = PAINTS[_rng.randi() % PAINTS.size()]
	for surface in mesh.get_surface_count():
		var source := mesh.surface_get_material(surface)
		var name := source.resource_name
		if paint != Color.WHITE and (name.begins_with("MI_Trim") or name.begins_with("MI_RedBrick")
				or name == "MI_Concrete"):
			instance.set_surface_override_material(surface, _factory.tinted(source, paint))
	# The detailed facade would cost millions of triangles in the shadow passes;
	# a plain box inside it casts practically the same shadow.
	instance.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(instance)
	chunk.details.append(instance)

	var yaw := Basis(Vector3.UP, transform.basis.get_euler().y)
	var centre := transform.origin + yaw * Vector3(0, 0, -depth * 0.5)
	var solid_height := height - collide_from
	var middle := centre + Vector3(0, collide_from + solid_height * 0.5, 0)
	var collider := _collider(Vector3(width, solid_height, depth), middle)
	collider.basis = yaw
	var occluder := OccluderInstance3D.new()
	var box := BoxOccluder3D.new()
	box.size = Vector3(width - 0.8, solid_height - 1.0, depth - 0.8)
	occluder.occluder = box
	occluder.position = middle
	occluder.basis = yaw
	add_child(occluder)
	var proxy := MeshInstance3D.new()
	var shade := BoxMesh.new()
	shade.size = Vector3(width - 0.3, solid_height, depth - 0.3)
	proxy.mesh = shade
	proxy.position = middle
	proxy.basis = yaw
	proxy.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_SHADOWS_ONLY
	proxy.visibility_range_end = 220.0
	add_child(proxy)
	chunk.boxes.append([Transform3D(yaw, centre - (chunk.hlod as Node3D).position
		+ Vector3(0, height * 0.5, 0)), Vector3(width, height, depth), tint])


## Merges each chunk's buildings into one cheap mesh for the distance.
func _finish_chunks() -> void:
	var material := StandardMaterial3D.new()
	material.albedo_texture = _window_texture()
	material.vertex_color_use_as_albedo = true
	material.roughness = 0.45
	material.metallic = 0.2
	material.uv1_triplanar = true
	material.uv1_scale = Vector3(0.5, 1.0 / 3.0, 0.5)
	var colours := [Color(0.55, 0.3, 0.22), Color(0.66, 0.46, 0.3), Color(0.72, 0.62, 0.42), Color(0.22, 0.36, 0.52)]
	for chunk: Dictionary in _chunks.values():
		if chunk.boxes.is_empty():
			continue
		var tool := SurfaceTool.new()
		tool.begin(Mesh.PRIMITIVE_TRIANGLES)
		for entry: Array in chunk.boxes:
			var box := BoxMesh.new()
			box.size = entry[1]
			var arrays := box.get_mesh_arrays()
			var vertices: PackedVector3Array = arrays[Mesh.ARRAY_VERTEX]
			var normals: PackedVector3Array = arrays[Mesh.ARRAY_NORMAL]
			var transform: Transform3D = entry[0]
			for index: int in arrays[Mesh.ARRAY_INDEX]:
				tool.set_color(colours[int(entry[2])])
				tool.set_normal(transform.basis * normals[index])
				tool.add_vertex(transform * vertices[index])
		tool.index()
		var mesh := tool.commit()
		mesh.surface_set_material(0, material)
		(chunk.hlod as MeshInstance3D).mesh = mesh
		# Link only once the stand-in has a mesh: full detail shows while it is hidden.
		for instance: MeshInstance3D in chunk.details:
			instance.visibility_parent = instance.get_path_to(chunk.hlod)


func _window_texture() -> ImageTexture:
	var image := Image.create_empty(64, 96, false, Image.FORMAT_RGB8)
	image.fill(Color(1, 1, 1))
	image.fill_rect(Rect2i(14, 22, 36, 52), Color(0.32, 0.36, 0.44))
	image.generate_mipmaps()
	return ImageTexture.create_from_image(image)


# --- street furniture ---------------------------------------------------------

func _build_street_furniture() -> void:
	var poles: Array[Transform3D] = []
	var heads: Array[Transform3D] = []
	var signals: Array[Transform3D] = []
	var lenses: Array[Array] = [[], [], []]
	for bx in layout.blocks:
		for bz in layout.blocks:
			var rect := layout.block_rect(bx, bz)
			var kerb_gap: float = layout.data.street.sidewalk - 0.5
			var outer := rect.grow(kerb_gap)
			for k in 4:
				var t := (k + 0.5) / 4.0
				for point in [
						[Vector2(outer.position.x + outer.size.x * t, outer.position.y), 0.0],
						[Vector2(outer.position.x + outer.size.x * t, outer.end.y), PI],
						[Vector2(outer.position.x, outer.position.y + outer.size.y * t), PI / 2],
						[Vector2(outer.end.x, outer.position.y + outer.size.y * t), -PI / 2]]:
					var at := Vector3(point[0].x, KERB, point[0].y)
					var turn := Basis(Vector3.UP, point[1])
					poles.append(Transform3D(turn, at + Vector3(0, 2.5, 0)))
					heads.append(Transform3D(turn, at + Vector3(0, 5.0, 0) + turn * Vector3(0, 0, -0.45)))
					_collider(Vector3(0.18, 5.0, 0.18), at + Vector3(0, 2.5, 0))
	# Traffic lights at every junction with an avenue.
	for i in layout.blocks + 1:
		for j in layout.blocks + 1:
			if layout.road(i) != layout.data.avenue and layout.road(j) != layout.data.avenue:
				continue
			for corner in [Vector2(-1, -1), Vector2(1, -1), Vector2(1, 1), Vector2(-1, 1)]:
				var at := Vector3(layout.line(i) + corner.x * (layout.road(i).asphalt * 0.5 + 0.6), KERB,
					layout.line(j) + corner.y * (layout.road(j).asphalt * 0.5 + 0.6))
				if absf(at.x) > layout.half_extent or absf(at.z) > layout.half_extent:
					continue
				var turn := Basis(Vector3.UP, atan2(corner.x, corner.y) - PI / 4)
				signals.append(Transform3D(turn, at + Vector3(0, 3.55, 0)))
				poles.append(Transform3D(Basis.IDENTITY.scaled(Vector3(1.2, 0.68, 1.2)), at + Vector3(0, 1.7, 0)))
				for lamp in 3:
					lenses[lamp].append(Transform3D(turn, at + Vector3(0, 3.85 - lamp * 0.3, 0) + turn.z * 0.17))
				_collider(Vector3(0.25, 3.4, 0.25), at + Vector3(0, 1.7, 0))
	var metal := Interior._flat(Color(0.12, 0.13, 0.15), 0.45)
	var pole := CylinderMesh.new()
	pole.top_radius = 0.06
	pole.bottom_radius = 0.09
	pole.height = 5.0
	pole.radial_segments = 8
	pole.rings = 0
	_multimesh(pole, metal, poles, 260.0)
	var head := BoxMesh.new()
	head.size = Vector3(0.3, 0.14, 1.0)
	_multimesh(head, metal, heads, 260.0)
	var housing := BoxMesh.new()
	housing.size = Vector3(0.34, 0.96, 0.3)
	_multimesh(housing, metal, signals, 200.0)
	var lens := BoxMesh.new()
	lens.size = Vector3(0.18, 0.18, 0.05)
	var colours := [Color(0.8, 0.08, 0.05), Color(0.35, 0.25, 0.02), Color(0.03, 0.25, 0.08)]
	for lamp in 3:
		var list: Array[Transform3D] = []
		list.assign(lenses[lamp])
		_multimesh(lens, Interior._flat(colours[lamp], 0.3), list, 120.0)


# --- helpers ------------------------------------------------------------------

## Instanced copies, grouped by block-sized cells so they can be culled.
func _multimesh(mesh: Mesh, material: Material, transforms: Array[Transform3D], range_end: float) -> void:
	var cells := {}
	for transform in transforms:
		var cell := Vector2i(floori(transform.origin.x / layout.pitch), floori(transform.origin.z / layout.pitch))
		if not cells.has(cell):
			cells[cell] = []
		cells[cell].append(transform)
	for cell: Vector2i in cells:
		var centre := Vector3((cell.x + 0.5) * layout.pitch, 0, (cell.y + 0.5) * layout.pitch)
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
		instance.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		add_child(instance)


func _slab(size: Vector3, at: Vector3, material: Material) -> void:
	_box_mesh(size, at, material)
	_collider(size, at)


func _box_mesh(size: Vector3, at: Vector3, material: Material) -> void:
	var mesh := MeshInstance3D.new()
	var box := BoxMesh.new()
	box.size = size
	mesh.mesh = box
	mesh.material_override = material
	mesh.position = at
	mesh.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(mesh)


func _collider(size: Vector3, at: Vector3) -> CollisionShape3D:
	var collider := CollisionShape3D.new()
	var shape := BoxShape3D.new()
	shape.size = size
	collider.shape = shape
	collider.position = at
	_solids.add_child(collider)
	return collider
