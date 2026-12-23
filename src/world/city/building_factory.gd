class_name BuildingFactory
extends RefCounted
## Composes facade modules from the city kit into building meshes. Pieces that
## share a material are merged, and each distinct building is built only once.

const KIT := "res://assets/third_party/city/%s.gltf"
const MODULE := 2.0
const FLOOR := 3.0

const STYLES := {
	"brick": {"ground": "Metal_FirstFloor_Window", "front": "Brick_Window_Square_Single",
		"back": "Brick_Window_Square_Single", "blank": "Brick_Plain_3", "cornice": "Cornice_Trim_Center"},
	"trim": {"ground": "Trim_FirstFloor_Window_001", "front": "Trim_Window",
		"back": "Trim_Window", "blank": "Trim_Plain_3", "cornice": "Cornice_Trim_Center"},
	"ornate": {"ground": "Trim_FirstFloor_Window_001", "front": "Brick_Window_Trim",
		"back": "Brick_Window_Square_Single", "blank": "Brick_Plain_3", "cornice": "Cornice_Brick_Center"},
	"glass": {"ground": "Metal_FirstFloor_Window", "front": "Metal_FullWindow",
		"back": "Metal_Window_Half", "blank": "Metal_Plain_3", "cornice": "Cornice_Metal_Center"},
}

var materials := {}
var _modules := {}
var _buildings := {}
var _roof_material := StandardMaterial3D.new()


func _init() -> void:
	_roof_material.albedo_color = Color(0.2, 0.2, 0.21)
	_roof_material.roughness = 0.95


## A building whose ground line is y=0, front face on z=0 and body toward -Z.
## With skip_ground the lowest floor is left open for a hand-built interior.
func building(style: String, width: float, depth: float, floors: int, skip_ground := 0.0) -> ArrayMesh:
	var key := "%s/%s/%s/%d/%s" % [style, width, depth, floors, skip_ground]
	if _buildings.has(key):
		return _buildings[key]
	var spec: Dictionary = STYLES[style]
	var tools := {}
	var columns := int(width / MODULE)
	var rows := int(depth / MODULE)
	var base := skip_ground
	for level in floors:
		var ground := level == 0 and skip_ground == 0.0
		var y := base + level * FLOOR
		for i in columns:
			var x := -width * 0.5 + MODULE * (i + 0.5)
			var front: String = spec.ground if ground else spec.front
			_append(tools, front, Transform3D(Basis.IDENTITY, Vector3(x, y, 0)))
			var back: String = spec.blank if level == 0 else spec.back
			_append(tools, back, Transform3D(Basis(Vector3.UP, PI), Vector3(x, y, -depth)))
		for i in rows:
			var z := -MODULE * (i + 0.5)
			# Party walls are mostly blank, with an occasional column of windows.
			var side_piece: String = spec.back if level > 0 and i % 3 == 1 else spec.blank
			_append(tools, side_piece, Transform3D(Basis(Vector3.UP, PI / 2), Vector3(width * 0.5, y, z)))
			_append(tools, side_piece, Transform3D(Basis(Vector3.UP, -PI / 2), Vector3(-width * 0.5, y, z)))
	var top := base + floors * FLOOR
	for i in columns:
		var x := -width * 0.5 + MODULE * (i + 0.5)
		_append(tools, spec.cornice, Transform3D(Basis.IDENTITY, Vector3(x, top, 0)))
		_append(tools, spec.cornice, Transform3D(Basis(Vector3.UP, PI), Vector3(x, top, -depth)))
	for i in rows:
		var z := -MODULE * (i + 0.5)
		_append(tools, spec.cornice, Transform3D(Basis(Vector3.UP, PI / 2), Vector3(width * 0.5, top, z)))
		_append(tools, spec.cornice, Transform3D(Basis(Vector3.UP, -PI / 2), Vector3(-width * 0.5, top, z)))
	var roof := PlaneMesh.new()
	roof.size = Vector2(width, depth)
	_append_mesh(tools, roof, 0, _roof_material, Transform3D(Basis.IDENTITY, Vector3(0, top + 0.6, -depth * 0.5)))
	var mesh := _commit(tools)
	_buildings[key] = mesh
	return mesh


## One of the kit's ready-made buildings, recentred to the same convention.
func prebuilt(name: String) -> Dictionary:
	var key := "prebuilt/" + name
	if not _buildings.has(key):
		var tools := {}
		var scene: Node3D = (load(KIT % name) as PackedScene).instantiate()
		var bounds := AABB()
		for node: MeshInstance3D in scene.find_children("*", "MeshInstance3D", true, false):
			var transform := _relative(node, scene)
			var box := transform * node.mesh.get_aabb()
			bounds = box if bounds.size == Vector3.ZERO else bounds.merge(box)
		var recentre := Vector3(-bounds.get_center().x, 0, -0.35)
		for node: MeshInstance3D in scene.find_children("*", "MeshInstance3D", true, false):
			var transform := _relative(node, scene).translated(recentre)
			for surface in node.mesh.get_surface_count():
				_append_mesh(tools, node.mesh, surface, _canonical(node.mesh.surface_get_material(surface)), transform)
		scene.free()
		_buildings[key] = {"mesh": _commit(tools), "width": bounds.size.x, "height": bounds.size.y,
			"depth": bounds.size.z}
	return _buildings[key]


func material(name: String) -> Material:
	return materials.get(name)


func _commit(tools: Dictionary) -> ArrayMesh:
	var importer := ImporterMesh.new()
	for surface_material: Material in tools:
		var tool: SurfaceTool = tools[surface_material]
		tool.index()
		var arrays := tool.commit_to_arrays()
		# The kit's extra vertex channels only feed its paid shader.
		for channel in [Mesh.ARRAY_COLOR, Mesh.ARRAY_CUSTOM0, Mesh.ARRAY_CUSTOM1,
				Mesh.ARRAY_CUSTOM2, Mesh.ARRAY_CUSTOM3]:
			arrays[channel] = null
		importer.add_surface(Mesh.PRIMITIVE_TRIANGLES, arrays, [], {}, surface_material)
	# Gives distant buildings automatically simplified geometry.
	importer.generate_lods(60.0, 25.0, [])
	return importer.get_mesh()


func _append(tools: Dictionary, module: String, transform: Transform3D) -> void:
	if not _modules.has(module):
		var scene: Node3D = (load(KIT % module) as PackedScene).instantiate()
		var parts: Array = []
		for node: MeshInstance3D in scene.find_children("*", "MeshInstance3D", true, false):
			for surface in node.mesh.get_surface_count():
				parts.append([node.mesh, surface, _canonical(node.mesh.surface_get_material(surface)),
					_relative(node, scene)])
		scene.free()
		_modules[module] = parts
	for part: Array in _modules[module]:
		_append_mesh(tools, part[0], part[1], part[2], transform * (part[3] as Transform3D))


func _append_mesh(tools: Dictionary, mesh: Mesh, surface: int, surface_material: Material,
		transform: Transform3D) -> void:
	if not tools.has(surface_material):
		var tool := SurfaceTool.new()
		tool.begin(Mesh.PRIMITIVE_TRIANGLES)
		tools[surface_material] = tool
	(tools[surface_material] as SurfaceTool).append_from(mesh, surface, transform)


## Every module file carries its own copy of each material; share one per name.
func _canonical(source: Material) -> Material:
	var name := source.resource_name
	if not materials.has(name):
		var copy := source.duplicate() as BaseMaterial3D
		# Vertex colours are wear masks for the kit's paid shader, not tints.
		copy.vertex_color_use_as_albedo = false
		copy.texture_filter = BaseMaterial3D.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS_ANISOTROPIC
		_polish(copy, name)
		materials[name] = copy
	return materials[name]


## Window materials mirror the sky; masonry gets a little more colour.
static func _polish(material: BaseMaterial3D, name: String) -> void:
	if name.begins_with("MI_FakeInterior"):
		# Rooms seen through reflective glass.
		material.metallic = 0.55
		material.roughness = 0.08
		material.albedo_color = Color(0.45, 0.62, 0.85) if material.albedo_texture == null \
			else Color(0.86, 0.9, 0.95)
		if material.albedo_texture == null:
			material.albedo_color = Color(0.34, 0.4, 0.46)
			material.metallic = 0.85
	elif name == "MI_Glass":
		material.albedo_color = Color(0.16, 0.2, 0.25, 0.55)
		material.metallic = 0.8
		material.roughness = 0.05
	elif name.begins_with("MI_RedBrick"):
		# Photographed brickwork in place of the kit's painted texture.
		_photo(material, "Bricks097", 2.2, Color(1.05, 0.98, 0.95) if name == "MI_RedBrick" else Color(1.35, 1.25, 1.15))
	elif name == "MI_Concrete":
		_photo(material, "Concrete042A", 3.0, Color(1.1, 1.08, 1.04))


## World-space projection, so bricks keep the same size on every piece.
static func _photo(material: BaseMaterial3D, set_name: String, metres: float, tint: Color) -> void:
	var path := "res://assets/third_party/materials/%s/%s.jpg"
	material.albedo_texture = load(path % [set_name, "Color"])
	material.albedo_color = tint
	material.normal_enabled = true
	material.normal_scale = 1.0
	material.normal_texture = load(path % [set_name, "NormalGL"])
	material.roughness = 1.0
	material.roughness_texture = load(path % [set_name, "Roughness"])
	material.metallic = 0.0
	material.metallic_texture = null
	material.ao_enabled = false
	material.uv1_triplanar = true
	material.uv1_world_triplanar = true
	material.uv1_scale = Vector3.ONE / metres


## A tinted copy of a masonry material, shared between all buildings using it.
func tinted(source: Material, tint: Color) -> Material:
	var key := "%s/%s" % [source.resource_name, tint.to_html()]
	if not materials.has(key):
		var copy := source.duplicate() as BaseMaterial3D
		copy.albedo_color = copy.albedo_color * tint
		materials[key] = copy
	return materials[key]


static func _relative(node: Node3D, root: Node) -> Transform3D:
	var transform := node.transform
	var parent := node.get_parent()
	while parent != root and parent is Node3D:
		transform = (parent as Node3D).transform * transform
		parent = parent.get_parent()
	return transform
