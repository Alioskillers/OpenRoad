class_name Daylight
extends Node3D
## Sky, sun and post-processing shared by every outdoor scene.

var sun := DirectionalLight3D.new()
var environment := Environment.new()


func _ready() -> void:
	var panorama := PanoramaSkyMaterial.new()
	panorama.panorama = load("res://assets/third_party/sky/day.hdr")
	var sky := Sky.new()
	sky.sky_material = panorama
	environment.background_mode = Environment.BG_SKY
	environment.sky = sky
	environment.ambient_light_source = Environment.AMBIENT_SOURCE_SKY
	environment.ambient_light_energy = 0.9
	environment.reflected_light_source = Environment.REFLECTION_SOURCE_SKY
	environment.tonemap_mode = Environment.TONE_MAPPER_AGX
	environment.tonemap_exposure = 1.15
	environment.ssao_enabled = true
	environment.ssao_radius = 0.8
	environment.glow_enabled = true
	environment.glow_intensity = 0.3
	environment.fog_enabled = true
	environment.fog_density = 0.0009
	environment.fog_light_color = Color(0.72, 0.78, 0.86)
	environment.fog_sky_affect = 0.0
	var world := WorldEnvironment.new()
	world.environment = environment
	add_child(world)
	sun.rotation_degrees = Vector3(-48, -35, 0)
	sun.light_color = Color(1.0, 0.95, 0.86)
	sun.light_energy = 1.6
	sun.shadow_enabled = true
	sun.directional_shadow_max_distance = 90.0
	sun.shadow_blur = 1.2
	add_child(sun)
