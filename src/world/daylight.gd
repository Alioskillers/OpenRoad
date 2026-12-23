class_name Daylight
extends Node3D
## Sky, sun and post-processing shared by every outdoor scene.

var sun := DirectionalLight3D.new()
var environment := Environment.new()


func _ready() -> void:
	var panorama := PanoramaSkyMaterial.new()
	panorama.panorama = load("res://assets/third_party/sky/qwantani_afternoon_puresky.hdr")
	var sky := Sky.new()
	sky.sky_material = panorama
	environment.background_mode = Environment.BG_SKY
	environment.sky = sky
	environment.background_energy_multiplier = 1.1
	environment.ambient_light_source = Environment.AMBIENT_SOURCE_SKY
	environment.ambient_light_energy = 0.95
	environment.reflected_light_source = Environment.REFLECTION_SOURCE_SKY
	# ACES keeps contrast and colour where AgX washed them out.
	environment.tonemap_mode = Environment.TONE_MAPPER_ACES
	environment.tonemap_exposure = 1.0
	environment.tonemap_white = 6.0
	environment.adjustment_enabled = true
	environment.adjustment_saturation = 0.98
	environment.adjustment_contrast = 1.08
	environment.ssao_enabled = true
	environment.ssao_radius = 1.0
	environment.ssao_intensity = 2.2
	environment.ssr_enabled = false
	environment.glow_enabled = true
	environment.glow_intensity = 0.45
	environment.glow_bloom = 0.04
	environment.glow_hdr_threshold = 1.1
	environment.fog_enabled = true
	environment.fog_density = 0.00035
	environment.fog_light_color = Color(0.86, 0.78, 0.68)
	environment.fog_sun_scatter = 0.25
	environment.fog_sky_affect = 0.0
	var world := WorldEnvironment.new()
	world.environment = environment
	add_child(world)
	sun.rotation_degrees = Vector3(-38, -35, 0)
	sun.light_color = Color(1.0, 0.89, 0.72)
	sun.light_energy = 2.1
	sun.shadow_enabled = true
	sun.directional_shadow_max_distance = 80.0
	# Two shadow cascades instead of four: far fewer triangles to draw.
	sun.directional_shadow_mode = DirectionalLight3D.SHADOW_PARALLEL_2_SPLITS
	sun.directional_shadow_split_1 = 0.2
	sun.shadow_blur = 1.0
	add_child(sun)
