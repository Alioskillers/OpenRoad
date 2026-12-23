class_name CharacterModel
extends Node3D
## A rigged human built by tools/build_characters.py, with clip playback.

const LOOPING := ["idle", "walk", "run", "sprint", "crouch_idle", "crouch_walk", "jump_air",
	"talk", "drive", "sit", "kneel_work", "pistol_idle"]
## Ground speed in m/s at which each locomotion clip looks planted at 1x.
const CLIP_SPEED := {"walk": 1.5, "run": 3.8, "sprint": 6.2, "crouch_walk": 1.3}

var player: AnimationPlayer
var current := ""


static func create(id: String) -> CharacterModel:
	var model := CharacterModel.new()
	var scene: PackedScene = load("res://assets/processed/characters/%s.glb" % id)
	var body: Node3D = scene.instantiate()
	body.rotation.y = PI  # glTF faces +Z, Godot forward is -Z
	model.add_child(body)
	model.player = body.find_children("*", "AnimationPlayer", true, false)[0]
	for clip in LOOPING:
		if model.player.has_animation(clip):
			model.player.get_animation(clip).loop_mode = Animation.LOOP_LINEAR
	model._fix_materials(body)
	model.play("idle")
	return model


func play(clip: String, blend := 0.2, speed := 1.0) -> void:
	player.speed_scale = speed
	if clip == current:
		return
	current = clip
	player.play(clip, blend)


## Picks a playback rate that matches the feet to the actual ground speed.
func play_locomotion(clip: String, ground_speed: float) -> void:
	var rate := 1.0
	if CLIP_SPEED.has(clip):
		rate = clampf(ground_speed / CLIP_SPEED[clip], 0.6, 1.5)
	play(clip, 0.2, rate)


func _fix_materials(body: Node) -> void:
	# Alpha-blended hair and lashes sort badly; cut-out transparency is stable.
	for mesh: MeshInstance3D in body.find_children("*", "MeshInstance3D", true, false):
		for i in mesh.mesh.get_surface_count():
			var material := mesh.mesh.surface_get_material(i) as BaseMaterial3D
			if material == null or material.transparency == BaseMaterial3D.TRANSPARENCY_DISABLED:
				continue
			material.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA_SCISSOR
			material.alpha_scissor_threshold = 0.4
			material.cull_mode = BaseMaterial3D.CULL_DISABLED
