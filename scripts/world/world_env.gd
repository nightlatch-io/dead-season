class_name WorldEnv
extends Node3D
## Day/night cycle, seasonal look (snow, foliage tint, fog), weather
## particles and all render settings that live on the Environment.

var env: Environment
var we: WorldEnvironment
var sun: DirectionalLight3D
var sky_mat: ProceduralSkyMaterial
var rain: GPUParticles3D
var snow: GPUParticles3D
var follow: Node3D
var _wet := 0.0
var _snow := 0.0
var _flicker_t := 0.0
var _lights_on := false


func _ready() -> void:
	env = Environment.new()
	env.background_mode = Environment.BG_SKY
	sky_mat = ProceduralSkyMaterial.new()
	sky_mat.sky_curve = 0.12
	sky_mat.ground_curve = 0.05
	var sky := Sky.new()
	sky.sky_material = sky_mat
	env.sky = sky
	env.ambient_light_source = Environment.AMBIENT_SOURCE_SKY
	env.reflected_light_source = Environment.REFLECTION_SOURCE_SKY
	env.tonemap_mode = Environment.TONE_MAPPER_FILMIC
	env.tonemap_white = 6.0
	env.glow_intensity = 0.6
	env.glow_strength = 0.9
	env.glow_bloom = 0.08
	env.glow_hdr_threshold = 0.9
	env.glow_blend_mode = Environment.GLOW_BLEND_MODE_SOFTLIGHT
	env.fog_enabled = true
	env.fog_mode = Environment.FOG_MODE_DEPTH
	env.fog_depth_begin = 20.0
	env.fog_depth_end = 110.0
	env.fog_depth_curve = 1.6
	env.fog_sky_affect = 0.6
	env.fog_aerial_perspective = 0.4
	env.volumetric_fog_density = 0.012
	env.volumetric_fog_length = 80.0
	env.volumetric_fog_detail_spread = 1.5
	env.volumetric_fog_ambient_inject = 0.4
	env.ssao_radius = 1.6
	env.ssao_intensity = 2.4
	env.ssao_power = 1.6
	env.ssil_radius = 4.0
	env.ssil_intensity = 0.8
	env.sdfgi_use_occlusion = true
	we = WorldEnvironment.new()
	we.environment = env
	var cam_attr := CameraAttributesPractical.new()
	we.camera_attributes = cam_attr
	add_child(we)
	sun = DirectionalLight3D.new()
	sun.shadow_enabled = true
	sun.directional_shadow_mode = DirectionalLight3D.SHADOW_PARALLEL_4_SPLITS
	sun.directional_shadow_max_distance = 90.0
	add_child(sun)
	rain = _weather_particles(false)
	snow = _weather_particles(true)
	add_child(rain)
	add_child(snow)
	apply_settings()
	Settings.changed.connect(apply_settings)


func apply_settings() -> void:
	Settings.apply_environment(env)
	var q := int(Settings.get_val("shadows", 3))
	sun.shadow_enabled = q > 0
	sun.directional_shadow_mode = DirectionalLight3D.SHADOW_PARALLEL_2_SPLITS if q <= 2 else DirectionalLight3D.SHADOW_PARALLEL_4_SPLITS
	# Soft sun shadows are filtered with per-pixel rotated samples. Without TAA
	# to average them out, a wide penumbra shows that rotation as a fine
	# diagonal crawl, so the sun is a point source (crisp, clean edges) unless
	# TAA is on to smooth a softer one.
	var taa := bool(Settings.get_val("taa", false))
	sun.light_angular_distance = 0.6 if taa else 0.0
	sun.shadow_blur = 1.2 if taa else 0.7
	# the far shadow split is barely seen from the game's camera height
	sun.directional_shadow_max_distance = 70.0 if q <= 2 else 90.0
	var cam_attr: CameraAttributesPractical = we.camera_attributes
	cam_attr.dof_blur_far_enabled = bool(Settings.get_val("dof", true))
	cam_attr.dof_blur_far_distance = 55.0
	cam_attr.dof_blur_far_transition = 25.0
	cam_attr.dof_blur_amount = 0.06
	var dens := float(Settings.get_val("particles", 1.0))
	rain.amount = maxi(50, int(1400 * dens))
	snow.amount = maxi(50, int(1100 * dens))


func _weather_particles(is_snow: bool) -> GPUParticles3D:
	var p := GPUParticles3D.new()
	p.lifetime = 2.2 if not is_snow else 6.0
	p.visibility_aabb = AABB(Vector3(-40, -30, -40), Vector3(80, 60, 80))
	p.emitting = false
	var pm := ParticleProcessMaterial.new()
	pm.emission_shape = ParticleProcessMaterial.EMISSION_SHAPE_BOX
	pm.emission_box_extents = Vector3(30, 1, 30)
	pm.direction = Vector3(0.15, -1, 0.05)
	pm.spread = 4 if not is_snow else 25
	pm.initial_velocity_min = 18 if not is_snow else 1.5
	pm.initial_velocity_max = 24 if not is_snow else 3.0
	pm.gravity = Vector3(0, -9.8, 0) if not is_snow else Vector3(0.4, -0.6, 0.1)
	if is_snow:
		pm.turbulence_enabled = true
		pm.turbulence_noise_strength = 1.2
		pm.turbulence_noise_scale = 3.0
	p.process_material = pm
	var mesh := QuadMesh.new()
	mesh.size = Vector2(0.03, 0.7) if not is_snow else Vector2(0.09, 0.09)
	var m := StandardMaterial3D.new()
	m.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	m.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	m.albedo_color = Color(0.7, 0.75, 0.85, 0.35) if not is_snow else Color(0.95, 0.97, 1.0, 0.9)
	m.billboard_mode = BaseMaterial3D.BILLBOARD_FIXED_Y if not is_snow else BaseMaterial3D.BILLBOARD_ENABLED
	if is_snow:
		m.albedo_texture = Props._soft_dot()
	mesh.material = m
	p.draw_pass_1 = mesh
	p.position.y = 22
	return p


func _process(delta: float) -> void:
	var h := GameState.hour()
	var s := GameState.season()
	var dawn_h := float(s.get("dawn", 6))
	var dusk_h := float(s.get("dusk", 19))
	var day := GameState.daylight()
	# --- sun / moon
	var p := clampf((h - dawn_h) / maxf(0.1, dusk_h - dawn_h), 0.0, 1.0)
	var elev := lerpf(14.0, 58.0, sin(p * PI)) if day > 0.0 else 38.0
	var az := lerpf(-70.0, 70.0, p) if day > 0.0 else 150.0
	var golden := 1.0 - absf(sin(p * PI))
	var sun_col := Color(1.0, 0.96, 0.9).lerp(Color(1.0, 0.6, 0.38), golden * 0.8)
	var moon_col := Color(0.45, 0.55, 0.85)
	sun.light_color = moon_col.lerp(sun_col, day)
	var energy := lerpf(0.42, 1.15, day)
	var cloud := 1.0
	match GameState.weather:
		"overcast": cloud = 0.6
		"rain": cloud = 0.45
		"fog": cloud = 0.6
		"snow": cloud = 0.55
		"blizzard": cloud = 0.35
	sun.light_energy = lerpf(sun.light_energy, energy * lerpf(1.0, cloud, day), clampf(delta * 2.0, 0, 1))
	var target_rot := Vector3(deg_to_rad(-elev), deg_to_rad(az + 20.0), 0)
	sun.rotation = sun.rotation.lerp(target_rot, clampf(delta * 1.5, 0, 1))
	# --- sky and ambient
	var night_top := Color(0.04, 0.06, 0.11)
	var day_top := Color(0.26, 0.33, 0.42).lerp(Color(0.32, 0.33, 0.35), 1.0 - cloud)
	var dusk_hz := Color(0.75, 0.38, 0.2)
	sky_mat.sky_top_color = night_top.lerp(day_top, day)
	sky_mat.sky_horizon_color = Color(0.05, 0.06, 0.09).lerp(Color(0.6, 0.55, 0.48).lerp(dusk_hz, golden * 0.8), day)
	sky_mat.ground_horizon_color = sky_mat.sky_horizon_color.darkened(0.3)
	sky_mat.ground_bottom_color = Color(0.03, 0.03, 0.03)
	env.ambient_light_energy = lerpf(0.6, 0.8, day)
	env.ambient_light_sky_contribution = 0.85
	# --- fog
	var fog := float(s.get("fog", 0.03))
	if GameState.weather == "fog":
		fog *= 2.6
	elif GameState.weather in ["rain", "snow"]:
		fog *= 1.5
	elif GameState.weather == "blizzard":
		fog *= 3.0
	# Depth fog starts just past the focus point so the playfield stays clear
	# and the distance dissolves; thicker weather pulls the far edge in.
	env.fog_density = lerpf(env.fog_density, clampf(fog * 10.0, 0.2, 0.85), clampf(delta, 0, 1))
	env.fog_depth_begin = lerpf(env.fog_depth_begin, 36.0 - fog * 110.0, clampf(delta, 0, 1))
	env.fog_depth_end = lerpf(env.fog_depth_end, 40.0 + 2.2 / maxf(fog, 0.005), clampf(delta, 0, 1))
	env.fog_light_color = Color(0.05, 0.06, 0.1).lerp(Color(0.48, 0.53, 0.58).lerp(Color(0.7, 0.56, 0.46), golden * 0.35), day)
	env.fog_light_energy = 1.0
	env.volumetric_fog_albedo = Color(0.6, 0.6, 0.65)
	env.volumetric_fog_emission = Color(0.0, 0.0, 0.0)
	env.volumetric_fog_density = fog * 0.12
	# --- season: snow, foliage, wet
	var target_snow := float(s.get("snow", 0.0))
	if GameState.weather in ["snow", "blizzard"]:
		target_snow = max(target_snow, 0.45)
	if s.get("id") == "winter":
		target_snow = clampf(0.55 + 0.15 * GameState.day_of_season(), 0, 1)
	_snow = move_toward(_snow, target_snow, delta * 0.05)
	RenderingServer.global_shader_parameter_set("snow_amount", _snow)
	var target_wet := 1.0 if GameState.weather == "rain" else 0.0
	_wet = move_toward(_wet, target_wet, delta * 0.08)
	RenderingServer.global_shader_parameter_set("wetness", _wet)
	RenderingServer.global_shader_parameter_set("foliage_tint", Content.color(s.get("foliage", "#5a7a2a")))
	# --- weather particles follow the camera focus
	if follow and is_instance_valid(follow):
		rain.global_position = follow.global_position + Vector3(0, 22, 0)
		snow.global_position = follow.global_position + Vector3(0, 18, 0)
	rain.emitting = GameState.weather == "rain"
	snow.emitting = GameState.weather in ["snow", "blizzard"]
	snow.speed_scale = 2.5 if GameState.weather == "blizzard" else 1.0
	# --- night lights and flicker
	var want_on := day < 0.6
	if want_on != _lights_on:
		_lights_on = want_on
		for l in get_tree().get_nodes_in_group("night_light"):
			l.visible = want_on
	_flicker_t -= delta
	if _flicker_t <= 0.0:
		_flicker_t = 0.08
		for l in get_tree().get_nodes_in_group("flicker"):
			if l is Light3D:
				if not l.has_meta("base"):
					l.set_meta("base", l.light_energy)
				l.light_energy = float(l.get_meta("base")) * randf_range(0.75, 1.1)
