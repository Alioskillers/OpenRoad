class_name Props
extends RefCounted
## The furnishing models built by tools/build_props.py. Each is a single mesh
## standing on y = 0 with its front toward +Z.

const PATH := "res://assets/processed/props/%s.glb"

static var _meshes := {}


static func mesh(prop: String) -> Mesh:
	if not _meshes.has(prop):
		var scene: Node3D = (load(PATH % prop) as PackedScene).instantiate()
		var found := scene.find_children("*", "MeshInstance3D", true, false)
		_meshes[prop] = (found[0] as MeshInstance3D).mesh
		scene.free()
	return _meshes[prop]


static func bounds(prop: String) -> AABB:
	return mesh(prop).get_aabb()


## Adds one object. Solid ones get a box collider matching their bounds.
static func put(parent: Node3D, prop: String, at: Vector3, yaw := 0.0, solid := false,
		seen := 40.0, size := Vector3.ONE) -> MeshInstance3D:
	var instance := MeshInstance3D.new()
	instance.mesh = mesh(prop)
	instance.position = at
	instance.rotation_degrees.y = yaw
	instance.scale = size
	instance.visibility_range_end = seen
	parent.add_child(instance)
	if solid:
		var box := bounds(prop)
		var shape := BoxShape3D.new()
		shape.size = box.size * size
		var collider := CollisionShape3D.new()
		collider.shape = shape
		collider.position = box.get_center() * size
		var body := StaticBody3D.new()
		body.position = at
		body.rotation_degrees.y = yaw
		body.add_child(collider)
		parent.add_child(body)
	return instance


## Many copies of one object, drawn together.
static func scatter(parent: Node3D, prop: String, transforms: Array, seen: float) -> void:
	if transforms.is_empty():
		return
	var centre := Vector3.ZERO
	for transform: Transform3D in transforms:
		centre += transform.origin / transforms.size()
	var multi := MultiMesh.new()
	multi.transform_format = MultiMesh.TRANSFORM_3D
	multi.mesh = mesh(prop)
	multi.instance_count = transforms.size()
	for i in transforms.size():
		var local: Transform3D = transforms[i]
		local.origin -= centre
		multi.set_instance_transform(i, local)
	var instance := MultiMeshInstance3D.new()
	instance.multimesh = multi
	instance.position = centre
	instance.visibility_range_end = seen
	instance.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	parent.add_child(instance)
