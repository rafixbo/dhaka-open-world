extends CharacterBody3D
class_name Vehicle
## Arcade vehicle base — custom CharacterBody-style physics, NOT VehicleBody3D
## wheel complexity. Steering + speed + brake, works for player-driven and
## traffic (traffic sets auto_drive + a waypoint path).
## Detailed mesh is built by each subclass in _build_visuals().

signal horn_pressed

@export var max_speed: float = 22.0      # m/s (~80 km/h)
@export var accel: float = 12.0
@export var brake_force: float = 30.0
@export var turn_speed: float = 1.9
@export var vehicle_name_bn: String = "গাড়ি"
@export var plate_text: String = "ঢাকা মেট্রো-গ ১২-৩৪৫৬"

var speed: float = 0.0
var steer: float = 0.0
var driver: Node = null
var auto_drive: bool = false
var path: Array[Vector3] = []
var path_index: int = 0
var headlights_on: bool = false
# v2: touch brake held state, set by main.gd from the Brake button
# (button_down / button_up). v1 only read the keyboard brake action, so the
# touch Brake button did nothing.
var brake_touch: bool = false
var _horn_player: AudioStreamPlayer3D = null
var _engine_player: AudioStreamPlayer3D = null
var _headlight_l: SpotLight3D = null
var _headlight_r: SpotLight3D = null
var _plate: Label3D = null

func _ready() -> void:
	add_to_group("vehicles")
	_build_visuals()
	_add_plate()
	_horn_player = AudioStreamPlayer3D.new()
	_horn_player.name = "HornPlayer"
	add_child(_horn_player)
	_engine_player = AudioStreamPlayer3D.new()
	_engine_player.name = "EnginePlayer"
	add_child(_engine_player)

func _build_visuals() -> void:
	pass  # subclasses override

func set_driver(p: Node) -> void:
	driver = p

func clear_driver() -> void:
	driver = null
	speed = 0.0

func is_driven_by_player() -> bool:
	return driver != null and driver.is_in_group("player")

func horn() -> void:
	horn_pressed.emit()
	if _horn_player and _horn_player.stream:
		_horn_player.play()

func set_headlights(on: bool) -> void:
	headlights_on = on
	if _headlight_l:
		_headlight_l.visible = on
	if _headlight_r:
		_headlight_r.visible = on

func _mat(color: Color, metallic: float = 0.1) -> StandardMaterial3D:
	var m := StandardMaterial3D.new()
	m.albedo_color = color
	m.metallic = metallic
	m.roughness = 0.45
	return m

func _box(parent: Node3D, size: Vector3, pos: Vector3, color: Color, node_name: String = "") -> MeshInstance3D:
	var mi := MeshInstance3D.new()
	var bm := BoxMesh.new()
	bm.size = size
	mi.mesh = bm
	mi.position = pos
	mi.material_override = _mat(color)
	if node_name != "":
		mi.name = node_name
	parent.add_child(mi)
	return mi

func _cyl(parent: Node3D, radius: float, height: float, pos: Vector3, color: Color, node_name: String = "") -> MeshInstance3D:
	var mi := MeshInstance3D.new()
	var cm := CylinderMesh.new()
	cm.top_radius = radius
	cm.bottom_radius = radius
	cm.height = height
	mi.mesh = cm
	mi.position = pos
	mi.material_override = _mat(color, 0.4)
	if node_name != "":
		mi.name = node_name
	parent.add_child(mi)
	return mi

func _wheel(parent: Node3D, pos: Vector3, radius: float = 0.34) -> MeshInstance3D:
	var w := _cyl(parent, radius, 0.22, pos, Color(0.08, 0.08, 0.09), "Wheel")
	w.rotation.z = PI / 2.0
	# Hubcap.
	var hub := _cyl(parent, radius * 0.45, 0.24, pos, Color(0.75, 0.75, 0.78), "Hub")
	hub.rotation.z = PI / 2.0
	return w

func _add_headlights(parent: Node3D, z_front: float, x_off: float, y: float) -> void:
	for sx in [-1.0, 1.0]:
		var lamp := SpotLight3D.new()
		lamp.position = Vector3(sx * x_off, y, z_front)
		lamp.rotation_degrees = Vector3(-8, 0, 0)
		lamp.light_color = Color(1.0, 0.95, 0.75)
		lamp.light_energy = 2.5
		lamp.spot_range = 22.0
		lamp.spot_angle = 32.0
		lamp.visible = false
		parent.add_child(lamp)
		if sx < 0:
			_headlight_l = lamp
		else:
			_headlight_r = lamp
		# Lamp glass.
		_box(parent, Vector3(0.28, 0.14, 0.05), Vector3(sx * x_off, y, z_front + 0.02), Color(1.0, 0.98, 0.80), "Headlamp")

func _add_plate() -> void:
	_plate = Label3D.new()
	_plate.text = plate_text
	_plate.font_size = 96
	_plate.pixel_size = 0.004
	_plate.position = Vector3(0, 0.55, -1.85)
	_plate.rotation.y = PI
	_plate.modulate = Color(0.1, 0.1, 0.1)
	_plate.outline_size = 8
	_plate.outline_modulate = Color(1, 1, 1)
	add_child(_plate)

func _physics_process(delta: float) -> void:
	var throttle := 0.0
	var steering := 0.0
	var braking := false
	if is_driven_by_player():
		var p := driver as Player
		throttle = Input.get_axis("move_back", "move_forward")
		if p.move_input.length() > 0.05:
			throttle = -p.move_input.y
			steering = p.move_input.x
		else:
			steering = Input.get_axis("move_left", "move_right")
		braking = Input.is_action_pressed("brake") or brake_touch
		if Input.is_action_just_pressed("horn"):
			horn()
	elif auto_drive:
		throttle = 0.55
		if path.is_empty():
			throttle = 0.0
		else:
			var target: Vector3 = path[path_index]
			var to := target - global_position
			to.y = 0
			if to.length() < 4.0:
				path_index = (path_index + 1) % path.size()
			else:
				var want := atan2(to.x, to.z)
				var diff := wrapf(want - rotation.y, -PI, PI)
				steering = clamp(diff * 1.5, -1.0, 1.0)
	# Steering.
	steer = move_toward(steer, steering, 4.0 * delta)
	if absf(speed) > 0.3:
		rotation.y -= steer * turn_speed * delta * signf(speed) * clampf(absf(speed) / 8.0, 0.3, 1.0)
	# Speed.
	if braking:
		speed = move_toward(speed, 0.0, brake_force * delta)
	elif throttle != 0.0:
		speed = move_toward(speed, throttle * max_speed, accel * delta)
	else:
		speed = move_toward(speed, 0.0, 6.0 * delta)
	var forward := -global_transform.basis.z
	velocity = forward * speed
	velocity.y = -0.5 if is_on_floor() else velocity.y - 22.0 * delta
	move_and_slide()
	# v2 safety net (v1: vehicles fell through the void with the player).
	if global_position.y < -10.0:
		global_position = Vector3(global_position.x, 0.5, global_position.z)
		velocity = Vector3.ZERO
		speed = 0.0
	# Engine sound pitch follows speed (if a stream is assigned by main).
	if _engine_player and _engine_player.stream:
		_engine_player.pitch_scale = 0.7 + absf(speed) / max_speed * 0.9
		if not _engine_player.playing and absf(speed) > 1.0:
			_engine_player.play()

func speed_kmh() -> float:
	return absf(speed) * 3.6
