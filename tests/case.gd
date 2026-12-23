extends RefCounted
## Base class for tests.

var tree: SceneTree
var problems: Array[String] = []
var _nodes: Array[Node] = []

func check(condition: bool, message: String) -> void:
	if not condition:
		problems.append(message)

func add(node: Node) -> Node:
	tree.root.add_child(node)
	_nodes.append(node)
	return node

func physics_frames(count: int) -> void:
	for i in count:
		await tree.physics_frame

func cleanup() -> void:
	for node in _nodes:
		node.free()
