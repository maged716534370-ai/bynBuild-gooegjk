class_name EnvironmentSystem
extends Node3D
## Day/night cycle, procedural sky, sun shadows, drifting clouds, wind, dust, fog and rain.
## Quality-aware (reads Settings.effective_quality).

signal weather_changed(name: String)

const DAY_LENGTH := 900.0     # seconds for 24 in-game hours
var hour := 8.0
var weather := "clear"        # clear | dust | rain | fog
var sun: DirectionalLight3D
var env: Environment
var sky_mat: ProceduralSkyMaterial
var world_env: WorldEnvironment
var rain: CPUParticles3D
var dust: CPUParticles3D
var wind_snd: AudioStreamPlayer
var rain_snd: AudioStreamPlayer
var clouds: Array = []
var follow: Node3D = null
var _w_timer := 60.0
var _fog_target := 0.0006
var _rain_target := 0.0
var _dust_target := 0.0
var _wind_target := -22.0

func _ready() -> void:
	sky_mat = ProceduralSkyMaterial.new()
	sky_mat.sky_curve = 0.2
	var sky := Sky.new()
	sky.sky_material = sky_mat
	env = Environment.new()
	env.background_mode = Environment.BG_SKY
	env.sky = sky
	env.ambient_light_source = Environment.AMBIENT_SOURCE_SKY
	env.reflected_light_source = Environment.REFLECTION_SOURCE_SKY
	env.tonemap_mode = Environment.TONE_MAPPER_FILMIC
	env.fog_enabled = true
	env.fog_light_color = Color(0.78, 0.72, 0.62)
	env.fog_density = _fog_target
	env.adjustment_enabled = true            # color grading
	env.adjustment_saturation = 1.08
	env.adjustment_contrast = 1.06
	world_env = WorldEnvironment.new()
	world_env.environment = env
	add_child(world_env)
	sun = DirectionalLight3D.new()
	sun.shadow_enabled = true
	sun.directional_shadow_mode = DirectionalLight3D.SHADOW_PARALLEL_2_SPLITS
	add_child(sun)
	_build_clouds()
	_build_particles()
	wind_snd = AudioBank.make_loop("wind", -22.0)
	rain_snd = AudioBank.make_loop("rain", -80.0)
	add_child(wind_snd)
	add_child(rain_snd)
	wind_snd.play()
	rain_snd.play()
	Settings.changed.connect(apply_quality)
	apply_quality()
	_update_sun()

func apply_quality() -> void:
	var q := Settings.effective_quality
	sun.shadow_enabled = q >= 1
	sun.directional_shadow_max_distance = [30.0, 70.0, 140.0][q]
	sun.directional_shadow_mode = DirectionalLight3D.SHADOW_PARALLEL_2_SPLITS if q < 2 else DirectionalLight3D.SHADOW_PARALLEL_4_SPLITS
	env.glow_enabled = q >= 2          # bloom
	env.glow_intensity = 0.6
	env.fog_enabled = q >= 1 or weather != "clear"
	for c in clouds:
		c.visible = q >= 1
	if rain:
		rain.amount = [120, 260, 450][q]
	if dust:
		dust.amount = [40, 100, 180][q]

func _build_clouds() -> void:
	var rng := RandomNumberGenerator.new()
	rng.seed = 21
	var m := MeshKit.color_mat(Color(1, 1, 1, 0.85), 1.0)
	m.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	m.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	for i in 14:
		var mi := MeshInstance3D.new()
		var sm := SphereMesh.new()
		sm.radius = rng.randf_range(25.0, 50.0)
		sm.height = sm.radius * 0.5
		sm.radial_segments = 10
		sm.rings = 4
		mi.mesh = sm
		mi.material_override = m
		mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		mi.position = Vector3(rng.randf_range(-400, 400), rng.randf_range(160, 230), rng.randf_range(-400, 400))
		add_child(mi)
		clouds.append(mi)

func _build_particles() -> void:
	rain = CPUParticles3D.new()
	rain.emitting = false
	rain.lifetime = 0.9
	rain.amount = 260
	rain.emission_shape = CPUParticles3D.EMISSION_SHAPE_BOX
	rain.emission_box_extents = Vector3(18, 0.2, 18)
	rain.direction = Vector3(0, -1, 0)
	rain.spread = 3.0
	rain.initial_velocity_min = 22.0
	rain.initial_velocity_max = 28.0
	rain.gravity = Vector3(-2, -10, 0)
	var rm := BoxMesh.new()
	rm.size = Vector3(0.012, 0.5, 0.012)
	rain.mesh = rm
	var rmat := MeshKit.color_mat(Color(0.75, 0.82, 0.9, 0.5), 0.2)
	rmat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	rmat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	rain.material_override = rmat
	rain.local_coords = false
	add_child(rain)
	dust = CPUParticles3D.new()
	dust.emitting = false
	dust.lifetime = 3.0
	dust.amount = 100
	dust.emission_shape = CPUParticles3D.EMISSION_SHAPE_BOX
	dust.emission_box_extents = Vector3(16, 3, 16)
	dust.direction = Vector3(1, 0.1, 0.3)
	dust.spread = 25.0
	dust.initial_velocity_min = 6.0
	dust.initial_velocity_max = 10.0
	dust.gravity = Vector3.ZERO
	var dm := SphereMesh.new()
	dm.radius = 0.04
	dm.height = 0.08
	dm.radial_segments = 4
	dm.rings = 2
	dust.mesh = dm
	var dmat := MeshKit.color_mat(Color(0.75, 0.62, 0.42, 0.6), 1.0)
	dmat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	dmat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	dust.material_override = dmat
	dust.local_coords = false
	add_child(dust)

func set_weather(w: String) -> void:
	weather = w
	match w:
		"clear":
			_fog_target = 0.0006; _rain_target = 0.0; _dust_target = 0.0; _wind_target = -24.0
		"dust":
			_fog_target = 0.012; _rain_target = 0.0; _dust_target = 1.0; _wind_target = -8.0
		"rain":
			_fog_target = 0.004; _rain_target = 1.0; _dust_target = 0.0; _wind_target = -16.0
		"fog":
			_fog_target = 0.02; _rain_target = 0.0; _dust_target = 0.0; _wind_target = -30.0
	rain.emitting = _rain_target > 0.0
	dust.emitting = _dust_target > 0.0
	weather_changed.emit(w)

func _process(delta: float) -> void:
	hour = fmod(hour + delta * 24.0 / DAY_LENGTH, 24.0)
	_update_sun()
	_w_timer -= delta
	if _w_timer <= 0.0:
		_w_timer = randf_range(90.0, 200.0)
		var opts := ["clear", "clear", "dust", "rain", "fog"]
		set_weather(opts[randi() % opts.size()])
	env.fog_density = lerpf(env.fog_density, _fog_target, delta * 0.4)
	rain_snd.volume_db = lerpf(rain_snd.volume_db, -8.0 if _rain_target > 0.0 else -80.0, delta * 0.6)
	wind_snd.volume_db = lerpf(wind_snd.volume_db, _wind_target, delta * 0.5)
	if follow:
		var p := follow.global_position
		rain.global_position = p + Vector3(0, 14, 0)
		dust.global_position = p + Vector3(-8, 2, 0)
	var wind := 3.0 if weather == "dust" else 1.2
	for c in clouds:
		c.position.x += delta * wind
		if c.position.x > 420.0:
			c.position.x = -420.0

func _update_sun() -> void:
	var elev := (hour - 6.0) / 12.0 * PI          # 0 at 06:00, PI/2 at noon, PI at 18:00
	sun.rotation = Vector3(-elev, deg_to_rad(-35.0), 0.0)
	var h := sin(elev)                            # sun height -1..1
	var day := clampf(h * 3.0, 0.0, 1.0)
	sun.visible = h > -0.05
	sun.light_energy = clampf(h, 0.0, 1.0) * 1.3
	var warm := 1.0 - clampf(absf(h) * 3.0, 0.0, 1.0)
	sun.light_color = Color(1, 0.95, 0.88).lerp(Color(1.0, 0.55, 0.25), warm)
	var grey := 0.35 if weather in ["rain", "fog"] else 0.0
	var top_day := Color(0.28, 0.5, 0.85).lerp(Color(0.55, 0.58, 0.62), grey)
	var hor_day := Color(0.75, 0.8, 0.85).lerp(Color(0.62, 0.64, 0.66), grey)
	var top_night := Color(0.02, 0.03, 0.08)
	var hor_night := Color(0.06, 0.07, 0.12)
	sky_mat.sky_top_color = top_night.lerp(top_day, day)
	sky_mat.sky_horizon_color = (hor_night.lerp(hor_day, day)).lerp(Color(0.95, 0.55, 0.3), warm * 0.6)
	sky_mat.ground_horizon_color = sky_mat.sky_horizon_color
	sky_mat.ground_bottom_color = Color(0.15, 0.12, 0.1).lerp(Color(0.02, 0.02, 0.03), 1.0 - day)
	env.ambient_light_energy = lerpf(0.25, 1.0, day)
	env.fog_light_color = Color(0.78, 0.72, 0.62).lerp(Color(0.05, 0.06, 0.1), 1.0 - day)

func clock_text() -> String:
	var hh := int(hour)
	var mm := int((hour - hh) * 60.0)
	return "%02d:%02d" % [hh, mm]
