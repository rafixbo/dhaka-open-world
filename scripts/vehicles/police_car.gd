extends Car
class_name PoliceCar
## Police car: white body, blue stripe, flashing red/blue light bar, siren.
## Chases the player when wanted >= 2 (ramming = busted on hard contact).
var _siren: AudioStreamPlayer3D = null
var _light_red: OmniLight3D = null
var _light_blue: OmniLight3D = null
var _blink: float = 0.0

func _ready() -> void:
	max_speed = 26.0
	vehicle_name_bn = "পুলিশ"
	plate_text = "পুলিশ ০১-২৩৪৫"
	super._ready()
	_siren = AudioStreamPlayer3D.new()
	_siren.name = "SirenPlayer"
	var siren_stream := load("res://audio/siren.wav") as AudioStream
	if siren_stream:
		_siren.stream = siren_stream
	add_child(_siren)
	_light_red = OmniLight3D.new()
	_light_red.light_color = Color(1, 0.1, 0.1)
	_light_red.position = Vector3(-0.3, 1.6, -0.2)
	_light_red.omni_range = 10.0
	add_child(_light_red)
	_light_blue = OmniLight3D.new()
	_light_blue.light_color = Color(0.1, 0.3, 1)
	_light_blue.position = Vector3(0.3, 1.6, -0.2)
	_light_blue.omni_range = 10.0
	add_child(_light_blue)

func _physics_process(delta: float) -> void:
	var wanted := get_tree().get_first_node_in_group("wanted") as WantedSystem
	var player := get_tree().get_first_node_in_group("player") as Node3D
	if wanted != null and player != null and wanted.stars >= 2 and not is_driven_by_player():
		auto_drive = false
		var to := player.global_position - global_position
		to.y = 0
		if to.length() > 3.0:
			var want := atan2(to.x, to.z)
			var diff := wrapf(want - rotation.y, -PI, PI)
			steer = clamp(diff * 1.5, -1.0, 1.0)
			if absf(speed) > 0.3:
				rotation.y -= steer * turn_speed * delta * signf(speed)
			speed = move_toward(speed, max_speed * 0.8, accel * delta)
			var forward := -global_transform.basis.z
			velocity = forward * speed
			move_and_slide()
			if to.length() < 2.5:
				var main := get_tree().current_scene
				if main != null and main.has_method("on_busted"):
					main.on_busted()
			_blink += delta
			var on := fmod(_blink, 0.5) < 0.25
			_light_red.light_energy = 3.0 if on else 0.0
			_light_blue.light_energy = 0.0 if on else 3.0
			if _siren.stream and not _siren.playing:
				_siren.play()
			return
	# Not chasing: behave like a normal car (traffic loop if set).
	super._physics_process(delta)
