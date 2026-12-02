extends CharacterBody3D
class_name RailwayTrain
## Ground-level Bangladesh Railway train on a simple loop
## (Kamalapur -> Tejgaon -> Airport -> Tongi, approx polyline).
## Same boarding idea as the metro; stops 20 s at each station.
## STUB level: loop + stops work; no interior, no ticket system.

const STATIONS: Array = [
	["কমলাপুর", 23.7310, 90.4260],
	["তেজগাঁও", 23.7600, 90.3970],
	["বিমানবন্দর", 23.8450, 90.4080],
	["টঙ্গী", 23.8900, 90.4000],
]
const STOP_TIME := 20.0
const SPEED := 11.0

var _points: Array[Vector3] = []
var _seg: int = 0
var _direction: int = 1
var _moving: bool = true
var _stop_timer: float = 0.0

func _ready() -> void:
	add_to_group("railway")
	for s in STATIONS:
		_points.append(DhakaCoords.latlon_to_vec3(float(s[1]), float(s[2]), 0.2))
	for i in range(4):
		var z := -float(i) * 11.0
		var body := MeshInstance3D.new()
		var bm := BoxMesh.new()
		bm.size = Vector3(2.8, 2.6, 10.0)
		body.mesh = bm
		body.position = Vector3(0, 1.3, z)
		var m := StandardMaterial3D.new()
		m.albedo_color = Color(0.15, 0.45, 0.25) if i % 2 == 0 else Color(0.85, 0.85, 0.80)
		body.material_override = m
		add_child(body)
	var col := CollisionShape3D.new()
	var shape := BoxShape3D.new()
	shape.size = Vector3(3.0, 3.0, 44.0)
	col.shape = shape
	col.position = Vector3(0, 1.5, -16.5)
	add_child(col)
	global_position = _points[0]

func _physics_process(delta: float) -> void:
	if _points.size() < 2:
		return
	if _moving:
		var target_idx := _seg + _direction
		if target_idx < 0 or target_idx >= _points.size():
			_direction = -_direction
			target_idx = _seg + _direction
		var target: Vector3 = _points[target_idx]
		var to := target - global_position
		to.y = 0
		if to.length() < 1.0:
			_seg = target_idx
			_moving = false
			_stop_timer = STOP_TIME
		else:
			var dir := to.normalized()
			rotation.y = atan2(dir.x, dir.z)
			global_position += dir * SPEED * delta
	else:
		_stop_timer -= delta
		if _stop_timer <= 0.0:
			_moving = true
