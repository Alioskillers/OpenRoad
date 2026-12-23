class_name TestYard
extends Node3D
## Milestone 1 playground: a street corner with a kerb, stairs, a ramp, a low
## passage to crouch through and loose props.

const MATERIALS := "res://assets/third_party/materials/%s/%s.jpg"
const PROPS := "res://assets/third_party/props/%s/%s.gltf"
## Some files hold two variants side by side: [node name part to drop, sideways offset of the kept one]
const VARIANTS := {"fire_hydrant": ["_aged", -0.3], "metal_trash_can": ["_rust", 0.5]}

var sun := DirectionalLight3D.new()
var environment := Environment.new()

var _cache := {}


func _ready() -> void:
	_build_sky()
	_build_ground()
	_build_structures()
	_build_props()


func pbr(name: String, metres_per_tile: float, tint := Color.WHITE) -> StandardMaterial3D:
	var key := "%s/%s/%s" % [name, metres_per_tile, tint]
	if _cache.has(key):
		return _cache[key]
	var material := StandardMaterial3D.new()
	material.albedo_texture = load(MATERIALS % [name, "Color"])
	material.albedo_color = tint
	material.normal_enabled = true
	material.normal_texture = load(MATERIALS % [name, "NormalGL"])
	material.roughness_texture = load(MATERIALS % [name, "Roughness"])
	if ResourceLoader.exists(MATERIALS % [name, "AmbientOcclusion"]):
		material.ao_enabled = true
		material.ao_texture = load(MATERIALS % [name, "AmbientOcclusion"])
	material.uv1_triplanar = true
	material.uv1_world_triplanar = true
	material.uv1_scale = Vector3.ONE / metres_per_tile
	material.texture_filter = BaseMaterial3D.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS_ANISOTROPIC
	_cache[key] = material
	return material


func box(size: Vector3, position_: Vector3, material: Material, degrees := Vector3.ZERO) -> StaticBody3D:
	var body := StaticBody3D.new()
	body.position = position_
	body.rotation_degrees = degrees
	var mesh := MeshInstance3D.new()
	var shape_mesh := BoxMesh.new()
	shape_mesh.size = size
	mesh.mesh = shape_mesh
	mesh.material_override = material
	body.add_child(mesh)
	var collider := CollisionShape3D.new()
	var shape := BoxShape3D.new()
	shape.size = size
	collider.shape = shape
	body.add_child(collider)
	add_child(body)
	return body


func _build_sky() -> void:
	var panorama := PanoramaSkyMaterial.new()
	panorama.panorama = load("res://assets/third_party/sky/day.hdr")
	var sky := Sky.new()
	sky.sky_material = panorama
	environment.background_mode = Environment.BG_SKY
	environment.sky = sky
	environment.ambient_light_source = Environment.AMBIENT_SOURCE_SKY
	environment.ambient_light_energy = 0.8
	environment.reflected_light_source = Environment.REFLECTION_SOURCE_SKY
	environment.tonemap_mode = Environment.TONE_MAPPER_AGX
	environment.tonemap_exposure = 1.1
	environment.ssao_enabled = true
	environment.ssao_radius = 0.8
	environment.glow_enabled = true
	environment.glow_intensity = 0.3
	environment.fog_enabled = true
	environment.fog_density = 0.0015
	environment.fog_light_color = Color(0.72, 0.78, 0.86)
	environment.fog_sky_affect = 0.0
	var world := WorldEnvironment.new()
	world.environment = environment
	add_child(world)
	sun.rotation_degrees = Vector3(-42, -35, 0)
	sun.light_color = Color(1.0, 0.95, 0.86)
	sun.light_energy = 1.6
	sun.shadow_enabled = true
	sun.directional_shadow_max_distance = 80.0
	sun.shadow_blur = 1.2
	add_child(sun)


func _build_ground() -> void:
	box(Vector3(120, 1, 120), Vector3(0, -0.5, 0), pbr("Asphalt026C", 4.0, Color(0.8, 0.8, 0.82)))
	# Pavement with a kerb James can step onto.
	box(Vector3(60, 0.16, 8), Vector3(0, 0.08, -10), pbr("PavingStones128", 1.6, Color(0.66, 0.64, 0.62)))
	box(Vector3(60, 0.18, 0.2), Vector3(0, 0.09, -5.9), pbr("Concrete034", 1.5, Color(0.75, 0.75, 0.75)))
	var paint := StandardMaterial3D.new()
	paint.albedo_color = Color(0.85, 0.83, 0.75)
	paint.roughness = 0.7
	for i in range(-9, 10):
		var line := MeshInstance3D.new()
		var quad := BoxMesh.new()
		quad.size = Vector3(2.0, 0.005, 0.14)
		line.mesh = quad
		line.material_override = paint
		line.position = Vector3(i * 4.0, 0.003, 0.0)
		add_child(line)


func _build_structures() -> void:
	var brick := pbr("Bricks090", 2.0)
	var plaster := pbr("PaintedPlaster017", 3.0, Color(0.93, 0.87, 0.76))
	var concrete := pbr("Concrete034", 2.0)
	# Street wall with building volumes behind the pavement.
	box(Vector3(14, 6, 1), Vector3(-16, 3, -14.5), brick)
	box(Vector3(12, 8, 1), Vector3(-2, 4, -14.5), plaster)
	box(Vector3(16, 5, 1), Vector3(13, 2.5, -14.5), brick)
	# Stairs up to a platform.
	for i in 8:
		box(Vector3(2.5, 0.2 * (i + 1), 0.35), Vector3(10, 0.1 * (i + 1), 8 + i * 0.35), concrete)
	box(Vector3(2.5, 1.6, 3), Vector3(10, 0.8, 12.3), concrete)
	# Ramp.
	box(Vector3(3, 0.2, 6), Vector3(-10, 0.85, 9), concrete, Vector3(-17, 0, 0))
	# Low passage: 1.4 m clear, too low to stand in.
	box(Vector3(0.3, 1.4, 3), Vector3(-1.2, 0.7, 10), brick)
	box(Vector3(0.3, 1.4, 3), Vector3(1.2, 0.7, 10), brick)
	box(Vector3(2.7, 0.25, 3), Vector3(0, 1.525, 10), concrete)


func _build_props() -> void:
	for x in [-18.0, -6.0, 6.0, 18.0]:
		_prop("street_lamp_01", Vector3(x, 0.16, -6.8), 0.0, false)
	_prop("fire_hydrant", Vector3(3.0, 0.16, -7.0), 20.0, false)
	_prop("painted_wooden_bench", Vector3(-4.0, 0.16, -13.2), 0.0, false)
	_prop("planter_box_01", Vector3(1.5, 0.16, -13.4), 0.0, false)
	for i in 3:
		_prop("concrete_road_barrier", Vector3(17.0, 0.0, 3.0 + i * 2.2), 90.0, false)
	_prop("metal_trash_can", Vector3(-8.0, 0.17, -12.0), 0.0, true, 9.0)
	for i in 3:
		_prop("wooden_crate_01", Vector3(5.0 + i * 0.9, 0.05, 4.0), i * 17.0, true, 8.0)
	_prop("wooden_crate_01", Vector3(5.45, 0.75, 4.0), 8.0, true, 8.0)
	_prop("Barrel_01", Vector3(-5.0, 0.02, 4.0), 0.0, true, 25.0)
	_prop("Barrel_01", Vector3(-6.0, 0.02, 4.6), 40.0, true, 25.0)


func _prop(id: String, at: Vector3, yaw_degrees: float, loose: bool, mass := 10.0) -> void:
	var scene: PackedScene = load(PROPS % [id, id])
	var visual: Node3D = scene.instantiate()
	var body: PhysicsBody3D = RigidBody3D.new() if loose else StaticBody3D.new()
	if body is RigidBody3D:
		body.mass = mass
	body.position = at
	body.rotation_degrees.y = yaw_degrees
	body.add_child(visual)
	if VARIANTS.has(id):
		for extra in visual.find_children("*%s*" % VARIANTS[id][0], "MeshInstance3D", true, false):
			extra.free()
		visual.position.x = -VARIANTS[id][1]
	for mesh: MeshInstance3D in visual.find_children("*", "MeshInstance3D", true, false):
		var collider := CollisionShape3D.new()
		collider.shape = mesh.mesh.create_convex_shape()
		var relative := mesh.transform
		var parent := mesh.get_parent() as Node3D
		while parent and parent != body:
			relative = parent.transform * relative
			parent = parent.get_parent() as Node3D
		collider.transform = relative
		body.add_child(collider)
	add_child(body)
