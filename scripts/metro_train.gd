extends CharacterBody3D
class_name MetroTrain
## Elevated MRT-6: Uttara North -> Mirpur -> Farmgate -> Dhaka University -> Motijheel.
## Straight-ish polyline waypoints in Dhaka lat/lon, converted with DhakaCoords
## (same origin 23.81 / 90.41 as the map). Stops 15 s at each station, loops.
## Player boards by walking onto the platform area (Area3D "BoardArea");
## while aboard, the player is carried (parented to the train).

const STATIONS: Array = [
	["উত্তরা উত্তর", 23.8750, 90.3790],
	["মিরপুর ১০", 23.8060, 90.3680],
	["ফার্মগেট", 23.7560, 90.3890],
	["ঢাকা বিশ্ববিদ্যালয়", 23.7330, 90.3950],
	["মতিঝিল", 23.7230, 90.4170],
]
const STOP_TIME := 15.0
const SPEED := 14.0
const TRACK_HEIGHT := 12.0

var station_index: int = 0
var moving: bool = true
var stop_timer: float = 0.0
var direction: int = 1
var _points: Array[Vector3] = []
var _seg: int = 0
var _seg_t: float = 0.0
var _board_area: Area3D = null
var _rider: Node3D = null
var _station_labels: Array[Label3D] = []

func _ready() -> void:
	add_to_group("metro")
	for s in STATIONS:
		_points.append(DhakaCoords.latlon_to_vec3(float(s[1]), float(s[2]), TRACK_HEIGHT))
	_build_visuals()
	_build_stations()
	global_position = _points[0]
	_board_area = get_node_or_null("BoardArea") as Area3D
	if _board_area:
		_board_area.body_entered.connect(_on_board_area_body_entered)
		_board_area.body_exited.connect(_on_board_area_body_exited)

func _build_visuals() -> void:
	var green := Color(0.05, 0.55, 0.25)
	var silver := Color(0.85, 0.86, 0.88)
	# 3 coaches.
	for i in range(3):
		var z := -float(i) * 13.0
		var body := MeshInstance3D.new()
		var bm := BoxMesh.new()
		bm.size = Vector3(3.0, 2.8, 12.0)
		body.mesh = bm
		body.position = Vector3(0, 1.4, z)
		var m := StandardMaterial3D.new()
		m.albedo_color = silver
		m.metallic = 0.3
		m.roughness = 0.35
		body.material_override = m
		add_child(body)
		var stripe := MeshInstance3D.new()
		var sm := BoxMesh.new()
		sm.size = Vector3(3.02, 0.4, 12.0)
		stripe.mesh = sm
		stripe.position = Vector3(0, 1.0, z)
		var smat := StandardMaterial3D.new()
		smat.albedo_color = green
		stripe.material_override = smat
		add_child(stripe)
		var win := MeshInstance3D.new()
		var wm := BoxMesh.new()
		wm.size = Vector3(3.02, 0.7, 11.0)
		win.mesh = wm
		win.position = Vector3(0, 2.0, z)
		var wmat := StandardMaterial3D.new()
		wmat.albedo_color = Color(0.12, 0.22, 0.32)
		win.material_override = wmat
		add_child(win)
		# Interior lights at night (lit windows).
		var lamp := OmniLight3D.new()
		lamp.position = Vector3(0, 2.2, z)
		lamp.light_color = Color(1.0, 0.9, 0.6)
		lamp.light_energy = 0.8
		lamp.omni_range = 6.0
		lamp.name = "CoachLight"
		add_child(lamp)
	# Headlight.
	var hl := SpotLight3D.new()
	hl.position = Vector3(0, 1.2, -19.5)
	hl.light_color = Color(1.0, 0.95, 0.75)
	hl.light_energy = 2.0
	hl.spot_range = 25.0
	hl.name = "TrainHeadlight"
	add_child(hl)
	# Boarding platform area (player stands here to ride).
	var area := Area3D.new()
	area.name = "BoardArea"
	var cs := CollisionShape3D.new()
	var shape := BoxShape3D.new()
	shape.size = Vector3(3.4, 3.0, 38.0)
	cs.shape = shape
	cs.position = Vector3(0, 1.5, -13.0)
	area.add_child(cs)
	add_child(area)
	var col := CollisionShape3D.new()
	var cshape := BoxShape3D.new()
	cshape.size = Vector3(3.2, 3.0, 39.0)
	col.shape = cshape
	col.position = Vector3(0, 1.5, -13.0)
	add_child(col)

func _build_stations() -> void:
	# Elevated station platforms + Bengali sign at each stop (separate nodes
	# in the world, so the player can find them even when the train is away).
	for i in range(STATIONS.size()):
		var s: Array = STATIONS[i]
		var st := Node3D.new()
		st.name = "Station_" + str(i)
		st.position = DhakaCoords.latlon_to_vec3(float(s[1]), float(s[2]), 0.0)
		get_parent().add_child.call_deferred(st)
		var plat := MeshInstance3D.new()
		var pm := BoxMesh.new()
		pm.size = Vector3(8.0, 1.0, 40.0)
		plat.mesh = pm
		plat.position = Vector3(0, TRACK_HEIGHT - 0.5, 0)
		var pmat := StandardMaterial3D.new()
		pmat.albedo_color = Color(0.55, 0.55, 0.58)
		plat.material_override = pmat
		st.add_child(plat)
		var sign := Label3D.new()
		sign.text = String(s[0])
		sign.font_size = 128
		sign.pixel_size = 0.01
		sign.position = Vector3(0, TRACK_HEIGHT + 3.0, 0)
		sign.modulate = Color(0.05, 0.45, 0.2)
		sign.outline_size = 12
		sign.outline_modulate = Color(1, 1, 1)
		st.add_child(sign)
		_station_labels.append(sign)

func station_name() -> String:
	return String(STATIONS[station_index][0])

func next_station_name() -> String:
	var ni := station_index + direction
	if ni < 0 or ni >= STATIONS.size():
		ni = station_index - direction
	return String(STATIONS[ni][0])

func _on_board_area_body_entered(body: Node3D) -> void:
	if body.is_in_group("player"):
		_rider = body

func _on_board_area_body_exited(body: Node3D) -> void:
	if body == _rider:
		_rider = null

func _physics_process(delta: float) -> void:
	if _points.size() < 2:
		return
	if moving:
		# Simple ping-pong along the polyline: advance segment by segment.
		var target_idx := _seg + direction
		if target_idx < 0 or target_idx >= _points.size():
			direction = -direction
			target_idx = _seg + direction
		var target: Vector3 = _points[target_idx]
		var to := target - global_position
		to.y = 0
		var dist := to.length()
		if dist < 1.0:
			_seg = target_idx
			station_index = target_idx
			moving = false
			stop_timer = STOP_TIME
		else:
			var dir := to.normalized()
			rotation.y = atan2(dir.x, dir.z)
			global_position += dir * SPEED * delta
			global_position.y = TRACK_HEIGHT
	else:
		stop_timer -= delta
		if stop_timer <= 0.0:
			moving = true
	# Carry the rider.
	if _rider != null and is_instance_valid(_rider):
		_rider.global_position = global_position + Vector3(0, 3.0, -13.0)
