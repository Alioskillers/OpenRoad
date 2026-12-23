class_name TreeBuilder
extends RefCounted
## Builds trees and shrubs from photographed bark and leaves: a tapered trunk and
## branches, with each leaf a small cut-out card.

const TEXTURES := "res://assets/third_party/materials/%s/%s.jpg"
const LEAF := 0.27

static var _bark: StandardMaterial3D
static var _leaves: StandardMaterial3D


## A street tree about 6.5 m tall. The same seed always gives the same tree.
## The distant version keeps the shape with a quarter of the leaves, each larger.
static func tree(seed_value: int, distant := false) -> ArrayMesh:
	var rng := RandomNumberGenerator.new()
	rng.seed = seed_value
	var wood := SurfaceTool.new()
	wood.begin(Mesh.PRIMITIVE_TRIANGLES)
	_limb(wood, Vector3.ZERO, Vector3(0, 3.0, 0), 0.19, 0.12)
	var crown := Vector3(0, 4.6, 0)
	var radii := Vector3(rng.randf_range(1.7, 2.2), rng.randf_range(1.6, 2.0), rng.randf_range(1.7, 2.2))
	for i in 7:
		var angle := TAU * i / 7.0 + rng.randf() * 0.5
		var tip := crown + Vector3(cos(angle) * radii.x * 0.65, rng.randf_range(-0.6, 1.1), sin(angle) * radii.z * 0.65)
		var fork := rng.randf_range(2.4, 3.0)
		if not distant:
			_limb(wood, Vector3(0, fork, 0), tip, 0.08, 0.02)
	_limb(wood, Vector3(0, 3.0, 0), crown + Vector3(0, radii.y * 0.6, 0), 0.12, 0.02)
	var mesh := wood.commit()
	mesh.surface_set_material(0, bark_material())
	_foliage(mesh, seed_value, crown, radii, 95, 6 if distant else 22, 2.0 if distant else 1.12)
	return mesh


static func shrub(seed_value: int) -> ArrayMesh:
	var mesh := ArrayMesh.new()
	_foliage(mesh, seed_value, Vector3(0, 0.45, 0), Vector3(0.65, 0.5, 0.65), 18, 18, 1.15)
	return mesh


static func _foliage(mesh: ArrayMesh, seed_value: int, centre: Vector3, radii: Vector3,
		clusters: int, per_cluster: int, scale: float) -> void:
	var rng := RandomNumberGenerator.new()
	rng.seed = seed_value
	var leaves := SurfaceTool.new()
	leaves.begin(Mesh.PRIMITIVE_TRIANGLES)
	for c in clusters:
		# Each cluster has its own seed, so both detail levels place it identically.
		rng.seed = seed_value * 1000 + c
		var direction := Vector3(rng.randfn(), rng.randfn(), rng.randfn()).normalized()
		# Clusters favour the outside of the crown, leaving gaps the sky shows through.
		var middle := centre + direction * radii * pow(rng.randf(), 0.35)
		for i in per_cluster:
			var at := middle + Vector3(rng.randfn(), rng.randfn(), rng.randfn()) * 0.17
			var tile := Vector2(rng.randi() % 3, rng.randi() % 3) / 3.0
			var basis := Basis.from_euler(Vector3(rng.randf_range(-0.9, 0.9), rng.randf() * TAU, rng.randf_range(-0.9, 0.9)))
			var half_width := basis.x * LEAF * scale * 0.4
			var half_length := basis.z * LEAF * scale * 0.5
			var corners := [at - half_width - half_length, at + half_width - half_length,
				at + half_width + half_length, at - half_width + half_length]
			var uvs := [Vector2(0, 0), Vector2(1, 0), Vector2(1, 1), Vector2(0, 1)]
			# Normals point out of the crown so the whole tree shades as one volume.
			var normal := ((at - centre) / radii).normalized().lerp(Vector3.UP, 0.25).normalized()
			for index in [0, 1, 2, 0, 2, 3]:
				leaves.set_normal(normal)
				leaves.set_uv(tile + uvs[index] / 3.0)
				leaves.add_vertex(corners[index])
	leaves.commit(mesh)
	mesh.surface_set_material(mesh.get_surface_count() - 1, leaf_material())


static func _limb(tool: SurfaceTool, from: Vector3, to: Vector3, start: float, end: float) -> void:
	const SIDES := 7
	var axis := (to - from).normalized()
	var side := axis.cross(Vector3.FORWARD).normalized()
	for i in SIDES:
		var a := side.rotated(axis, TAU * i / SIDES)
		var b := side.rotated(axis, TAU * (i + 1) / SIDES)
		var length := from.distance_to(to)
		var u0 := float(i) / SIDES
		var u1 := float(i + 1) / SIDES
		for vertex: Array in [[from + a * start, a, Vector2(u0, 0)], [to + a * end, a, Vector2(u0, length)],
				[to + b * end, b, Vector2(u1, length)], [from + a * start, a, Vector2(u0, 0)],
				[to + b * end, b, Vector2(u1, length)], [from + b * start, b, Vector2(u1, 0)]]:
			tool.set_normal(vertex[1])
			tool.set_uv(vertex[2])
			tool.add_vertex(vertex[0])


static func bark_material() -> StandardMaterial3D:
	if _bark == null:
		_bark = StandardMaterial3D.new()
		_bark.albedo_texture = load(TEXTURES % ["Bark012", "Color"])
		_bark.normal_enabled = true
		_bark.normal_texture = load(TEXTURES % ["Bark012", "NormalGL"])
		_bark.roughness = 0.95
		_bark.cull_mode = BaseMaterial3D.CULL_DISABLED
		_bark.texture_filter = BaseMaterial3D.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS_ANISOTROPIC
	return _bark


static func leaf_material() -> StandardMaterial3D:
	if _leaves == null:
		var colour := _image("Color")
		var opacity := _image("Opacity")
		for y in colour.get_height():
			for x in colour.get_width():
				var pixel := colour.get_pixel(x, y)
				pixel.a = opacity.get_pixel(x, y).r
				colour.set_pixel(x, y, pixel)
		colour.generate_mipmaps()
		_leaves = StandardMaterial3D.new()
		_leaves.albedo_texture = ImageTexture.create_from_image(colour)
		_leaves.albedo_color = Color(0.82, 0.85, 0.72)
		_leaves.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA_SCISSOR
		_leaves.alpha_scissor_threshold = 0.35
		_leaves.cull_mode = BaseMaterial3D.CULL_DISABLED
		_leaves.roughness = 0.7
		_leaves.backlight_enabled = true
		_leaves.backlight = Color(0.3, 0.4, 0.1)
		_leaves.texture_filter = BaseMaterial3D.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS_ANISOTROPIC
	return _leaves


static func _image(map: String) -> Image:
	var image: Image = (load(TEXTURES % ["LeafSet024", map]) as Texture2D).get_image()
	if image.is_compressed():
		image.decompress()
	image.resize(768, 768)
	image.convert(Image.FORMAT_RGBA8)
	return image
