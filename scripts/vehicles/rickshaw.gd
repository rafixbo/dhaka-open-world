extends Vehicle
class_name Rickshaw
## Cycle-rickshaw — slow, colourful canopy, pedalling driver figure,
## bell sound (generated bell tone, res://audio/bell.wav).
var _driver_parts: Dictionary = {}
var _pedal_phase: float = 0.0
var _bell_player: AudioStreamPlayer3D = null

func _ready() -> void:
	max_speed = 5.0
	accel = 5.0
	vehicle_name_bn = "রিকশা"
	plate_text = "ঢাকা রিকশা ৭৮-৯০১২"
	super._ready()
	_bell_player = AudioStreamPlayer3D.new()
	_bell_player.name = "BellPlayer"
	var bell := load("res://audio/bell.wav") as AudioStream
	if bell:
		_bell_player.stream = bell
	add_child(_bell_player)

func _build_visuals() -> void:
	var rng := RandomNumberGenerator.new()
	rng.seed = 42
	var canopy_colors: Array[Color] = [Color(0.9, 0.15, 0.35), Color(0.1, 0.6, 0.8), Color(0.95, 0.6, 0.05), Color(0.5, 0.2, 0.7)]
	var canopy: Color = canopy_colors[rng.randi_range(0, canopy_colors.size() - 1)]
	# Passenger bench + canopy (rear).
	_box(self, Vector3(1.1, 0.12, 0.9), Vector3(0, 0.75, 0.9), Color(0.3, 0.15, 0.1), "Bench")
	_box(self, Vector3(1.1, 0.5, 0.12), Vector3(0, 1.05, 1.3), canopy, "BenchBack")
	_box(self, Vector3(1.2, 0.08, 1.1), Vector3(0, 1.85, 0.9), canopy, "CanopyRoof")
	_box(self, Vector3(0.06, 0.8, 0.06), Vector3(-0.55, 1.45, 1.3), Color(0.2, 0.2, 0.2), "CanopyPoleL")
	_box(self, Vector3(0.06, 0.8, 0.06), Vector3(0.55, 1.45, 1.3), Color(0.2, 0.2, 0.2), "CanopyPoleR")
	# Driver seat + handlebars (front).
	_box(self, Vector3(0.5, 0.1, 0.45), Vector3(0, 0.85, -0.35), Color(0.15, 0.15, 0.16), "DriverSeat")
	_box(self, Vector3(0.7, 0.05, 0.05), Vector3(0, 1.0, -0.95), Color(0.7, 0.7, 0.72), "Handlebar")
	# Frame + wheels: big rear wheels, front wheel.
	_box(self, Vector3(0.08, 0.08, 2.2), Vector3(0, 0.55, 0.2), Color(0.15, 0.15, 0.16), "Frame")
	var wl := _cyl(self, 0.42, 0.05, Vector3(-0.58, 0.42, 0.9), Color(0.1, 0.1, 0.1), "WheelL")
	wl.rotation.z = PI / 2.0
	var wr := _cyl(self, 0.42, 0.05, Vector3(0.58, 0.42, 0.9), Color(0.1, 0.1, 0.1), "WheelR")
	wr.rotation.z = PI / 2.0
	var wf := _cyl(self, 0.42, 0.05, Vector3(0, 0.42, -1.1), Color(0.1, 0.1, 0.1), "WheelF")
	wf.rotation.z = PI / 2.0
	# Pedalling driver figure (rickshaw-puller vest).
	var driver_root := Node3D.new()
	driver_root.name = "DriverFigure"
	driver_root.position = Vector3(0, 0.85, -0.35)
	add_child(driver_root)
	var prng := RandomNumberGenerator.new()
	prng.seed = 99
	_driver_parts = HumanBody.build(driver_root, "rickshaw_vest", 0.95, 1.0, prng)
	var col := CollisionShape3D.new()
	var shape := BoxShape3D.new()
	shape.size = Vector3(1.2, 1.6, 2.6)
	col.shape = shape
	col.position = Vector3(0, 0.9, 0.2)
	add_child(col)

func horn() -> void:
	# Rickshaw bell, not a car horn.
	if _bell_player and _bell_player.stream:
		_bell_player.play()
	horn_pressed.emit()

func _physics_process(delta: float) -> void:
	super._physics_process(delta)
	if not _driver_parts.is_empty() and absf(speed) > 0.3:
		_pedal_phase += delta * absf(speed) * 2.0
		HumanBody.animate(_driver_parts, "walk", _pedal_phase, 0.6)
