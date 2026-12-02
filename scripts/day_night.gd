extends Node3D
class_name DayNight
## Real sky, not flat colour: ProceduralSkyMaterial + sun/moon,
## moving clouds, sunrise/sunset colours (Dhaka evening sky), stars at
## night, weather (clear / cloudy / rain / morning fog-haze), street +
## building-window + car-headlight lights at night, metro/train lights.
## Phone-safe: ProceduralSkyMaterial, no volumetric clouds.
## Time also drives crowd/traffic (NPCSpawner + TrafficSpawner read hour_of_day).

signal hour_changed(hour: float)

const DAY_LENGTH_SEC := 600.0  # full 24 h in 10 min (tunable; debug keys change time)
var hour_of_day: float = 8.0   # start: warm morning
var weather: String = "পরিষ্কার"  # পরিষ্কার / মেঘলা / বৃষ্টি / কুয়াশা
var weather_kind: String = "clear"
var _sun: DirectionalLight3D = null
var _moon: DirectionalLight3D = null
var _sky: WorldEnvironment = null
var _sky_mat: ProceduralSkyMaterial = null
var _stars: Array[MeshInstance3D] = []
var _clouds: Array[MeshInstance3D] = []
var _rain: GPUParticles3D = null
var _rain_sound: AudioStreamPlayer = null
var _street_lights: Array[OmniLight3D] = []
var _time_scale: float = 1.0
var _weather_timer: float = 0.0

func _ready() -> void:
	add_to_group("day_night")
	_sky = WorldEnvironment.new()
	_sky.name = "WorldEnvironment"
	var env := Environment.new()
	env.background_mode = Environment.BG_SKY
	env.ambient_light_source = Environment.AMBIENT_SOURCE_SKY
	env.ambient_light_energy = 0.6
	env.tonemap_mode = Environment.TONE_MAPPER_ACES
	env.fog_enabled = true
	env.fog_light_color = Color(0.8, 0.85, 0.9)
	env.fog_density = 0.001
	var sky := Sky.new()
	_sky_mat = ProceduralSkyMaterial.new()
	sky.sky_material = _sky_mat
	env.sky = sky
	_sky.environment = env
	add_child(_sky)
	_sun = DirectionalLight3D.new()
	_sun.name = "Sun"
	_sun.shadow_enabled = true
	_sun.light_energy = 1.1
	add_child(_sun)
	_moon = DirectionalLight3D.new()
	_moon.name = "Moon"
	_moon.light_color = Color(0.7, 0.8, 1.0)
	_moon.light_energy = 0.0
	_moon.shadow_enabled = false
	add_child(_moon)
	_build_stars()
	_build_clouds()
	_build_rain()
	_build_street_lights.call_deferred()
	_apply_time()

func _build_stars() -> void:
	var rng := RandomNumberGenerator.new()
	rng.seed = 20261202
	var mat := StandardMaterial3D.new()
	mat.albedo_color = Color(1, 1, 1)
	mat.emission_enabled = true
	mat.emission = Color(1, 1, 1)
	mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	for i in range(220):
		var s := MeshInstance3D.new()
		var sm := SphereMesh.new()
		sm.radius = 1.2
		sm.height = 2.4
		s.mesh = sm
		s.material_override = mat
		var a := rng.randf() * TAU
		var e := rng.randf_range(0.25, 1.4)
		var r := 800.0
		s.position = Vector3(cos(a) * cos(e) * r, sin(e) * r, sin(a) * cos(e) * r)
		s.visible = false
		add_child(s)
		_stars.append(s)

func _build_clouds() -> void:
	# Flat white puffs drifting across the sky — cheap, phone-safe.
	var mat := StandardMaterial3D.new()
	mat.albedo_color = Color(1, 1, 1, 0.85)
	mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	var rng := RandomNumberGenerator.new()
	rng.seed = 99
	for i in range(24):
		var c := MeshInstance3D.new()
		var cm := BoxMesh.new()
		cm.size = Vector3(rng.randf_range(40, 90), 4, rng.randf_range(15, 30))
		c.mesh = cm
		c.material_override = mat
		c.position = Vector3(rng.randf_range(-500, 500), rng.randf_range(90, 160), rng.randf_range(-500, 500))
		add_child(c)
		_clouds.append(c)

func _build_rain() -> void:
	_rain = GPUParticles3D.new()
	_rain.name = "Rain"
	_rain.amount = 1500
	_rain.lifetime = 0.8
	_rain.emitting = false
	var pm := ParticleProcessMaterial.new()
	pm.direction = Vector3(0, -1, 0)
	pm.spread = 8.0
	pm.initial_velocity_min = 28.0
	pm.initial_velocity_max = 36.0
	pm.gravity = Vector3(0, -9.8, 0)
	pm.emission_shape = ParticleProcessMaterial.EMISSION_SHAPE_BOX
	pm.emission_box_extents = Vector3(60, 1, 60)
	_rain.process_material = pm
	var dm := ParticleProcessMaterial.new()
	var mesh := QuadMesh.new()
	mesh.size = Vector2(0.06, 0.6)
	var dmat := StandardMaterial3D.new()
	dmat.albedo_color = Color(0.7, 0.8, 1.0, 0.5)
	dmat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	mesh.material = dmat
	_rain.draw_pass_1 = mesh
	add_child(_rain)
	_rain_sound = AudioStreamPlayer.new()
	var rain_stream := load("res://audio/rain.wav") as AudioStream
	if rain_stream:
		_rain_sound.stream = rain_stream
	add_child(_rain_sound)

func _build_street_lights() -> void:
	# Street lights along the test road loop; at night they turn on.
	# (When the real map lands, map_loader adds its own; these cover the loop.)
	var spawner := get_tree().get_first_node_in_group("traffic_spawner") as TrafficSpawner
	var pts: Array[Vector3] = []
	if spawner != null:
		pts = spawner.test_road_points()
	for i in range(0, pts.size(), 2):
		var p: Vector3 = pts[i]
		var pole := MeshInstance3D.new()
		var pm := BoxMesh.new()
		pm.size = Vector3(0.2, 6.0, 0.2)
		pole.mesh = pm
		var pmat := StandardMaterial3D.new()
		pmat.albedo_color = Color(0.15, 0.15, 0.16)
		pole.material_override = pmat
		pole.position = p + Vector3(4.0, 3.0, 0)
		add_child(pole)
		var lamp := OmniLight3D.new()
		lamp.position = p + Vector3(4.0, 6.0, 0)
		lamp.light_color = Color(1.0, 0.8, 0.45)
		lamp.light_energy = 0.0
		lamp.omni_range = 18.0
		lamp.omni_attenuation = 1.2
		add_child(lamp)
		_street_lights.append(lamp)

func set_time(hour: float) -> void:
	hour_of_day = fmod(hour, 24.0)
	_apply_time()

func set_weather(kind: String) -> void:
	weather_kind = kind
	match kind:
		"cloudy":
			weather = "মেঘলা"
		"rain":
			weather = "বৃষ্টি"
		"fog":
			weather = "কুয়াশা"
		_:
			weather = "পরিষ্কার"
	_apply_time()

func _apply_time() -> void:
	var t := hour_of_day / 24.0
	var sun_angle := (t - 0.25) * TAU  # 06:00 sunrise, 18:00 sunset
	var sun_elev := sin(sun_angle)
	var is_day := sun_elev > -0.05
	var dusk := clampf(1.0 - absf(sun_elev) * 4.0, 0.0, 1.0) if sun_elev > -0.1 else 0.0
	# Sun position / colour: warm morning, harsh white midday, golden evening.
	_sun.rotation = Vector3(-sun_angle, 0.6, 0.0)
	if sun_elev > 0.5:
		_sun.light_color = Color(1.0, 0.98, 0.92)
		_sun.light_energy = 1.25
	elif sun_elev > 0.0:
		_sun.light_color = Color(1.0, 0.75, 0.45)  # golden
		_sun.light_energy = 0.9
	else:
		_sun.light_energy = 0.0
	_moon.light_energy = 0.25 if not is_day else 0.0
	_moon.rotation = Vector3(-sun_angle + PI, -0.6, 0.0)
	# Sky colours.
	var env := _sky.environment
	if is_day:
		var top := Color(0.25, 0.5, 0.85)
		var horizon := Color(0.65, 0.8, 0.95)
		if dusk > 0.2:
			# Dhaka evening: orange-pink horizon.
			top = top.lerp(Color(0.45, 0.25, 0.45), dusk * 0.7)
			horizon = horizon.lerp(Color(1.0, 0.55, 0.25), dusk)
		_sky_mat.sky_top_color = top
		_sky_mat.sky_horizon_color = horizon
		_sky_mat.ground_bottom_color = Color(0.25, 0.2, 0.15)
		_sky_mat.ground_horizon_color = horizon
		_sky_mat.sun_angle_max = 30.0
		_sky_mat.sun_curve = 0.06
		env.ambient_light_energy = 0.7
		env.fog_density = 0.001
	else:
		_sky_mat.sky_top_color = Color(0.02, 0.03, 0.08)
		_sky_mat.sky_horizon_color = Color(0.08, 0.09, 0.18)
		_sky_mat.ground_bottom_color = Color(0.01, 0.01, 0.02)
		_sky_mat.ground_horizon_color = Color(0.05, 0.05, 0.10)
		env.ambient_light_energy = 0.18
		env.fog_density = 0.002
	for s in _stars:
		s.visible = not is_day
	# Weather.
	match weather_kind:
		"cloudy":
			env.fog_density = 0.003
			_sky_mat.sky_top_color = _sky_mat.sky_top_color.darkened(0.25)
		"rain":
			env.fog_density = 0.006
			_sun.light_energy *= 0.5
			_rain.emitting = true
			_rain.visible = true
			if _rain_sound.stream and not _rain_sound.playing:
				_rain_sound.play()
		"fog":
			# Dhaka winter morning haze.
			env.fog_density = 0.012
			_sky_mat.sky_horizon_color = Color(0.85, 0.85, 0.82)
		_:
			_rain.emitting = false
			_rain.visible = false
			if _rain_sound.playing:
				_rain_sound.stop()
	# Night lights: street lights + vehicle headlights + train lights.
	var night := not is_day
	for lamp in _street_lights:
		lamp.light_energy = 2.0 if night else 0.0
	for v in get_tree().get_nodes_in_group("vehicles"):
		(v as Vehicle).set_headlights(night)

func _process(delta: float) -> void:
	hour_of_day = fmod(hour_of_day + delta * _time_scale * 24.0 / DAY_LENGTH_SEC, 24.0)
	hour_changed.emit(hour_of_day)
	_weather_timer -= delta
	if _weather_timer <= 0.0:
		_weather_timer = 120.0
		# Slow weather drift: mostly clear, sometimes cloudy/rain/fog in morning.
		var roll := randf()
		if hour_of_day >= 5.0 and hour_of_day < 9.0 and roll < 0.25:
			set_weather("fog")
		elif roll < 0.15:
			set_weather("cloudy")
		elif roll < 0.22:
			set_weather("rain")
		else:
			set_weather("clear")
	_apply_time()
	# Clouds drift; rain follows the player.
	for c in _clouds:
		c.position.x += delta * 2.0
		if c.position.x > 550.0:
			c.position.x = -550.0
	var player := get_tree().get_first_node_in_group("player") as Node3D
	if player != null:
		_rain.global_position = player.global_position + Vector3(0, 25, 0)
		for s in _stars:
			s.global_position = player.global_position + (s.position - player.global_position).normalized() * 800.0 if false else s.position
