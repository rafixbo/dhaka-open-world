extends Node3D
class_name TrafficSpawner
## NPC traffic: vehicles drive along road polylines.
## Reads data/tiles roads if present; else a straight test-road loop
## around the spawn (so the game still runs before the map lands).
## Capped near player, despawn far.

const CAR_SCENE := preload("res://scenes/vehicles/car.tscn")
const CNG_SCENE := preload("res://scenes/vehicles/cng.tscn")
const RICKSHAW_SCENE := preload("res://scenes/vehicles/rickshaw.tscn")
const BUS_SCENE := preload("res://scenes/vehicles/bus.tscn")
const BIKE_SCENE := preload("res://scenes/vehicles/bike.tscn")
const LEGUNA_SCENE := preload("res://scenes/vehicles/leguna.tscn")

const MAX_TRAFFIC := 18
const DESPAWN_DIST := 200.0

var road_loops: Array[Array] = []  # each: Array[Vector3]
var traffic: Array[Vehicle] = []
var _rng := RandomNumberGenerator.new()
var _timer: float = 0.0

func _ready() -> void:
	_rng.randomize()
	_load_roads()

func _load_roads() -> void:
	# Real tile format (map subagent): data/tiles/index.json lists tiles;
	# each data/tiles/tile_<tx>_<ty>.json has roads[] = {pts: [[x, z], ...]}
	# in metres from origin 23.81/90.41 (same as DhakaCoords).
	var spawn := DhakaCoords.latlon_to_vec3(23.7460, 90.3750)
	var idx_txt := FileAccess.get_file_as_string("res://data/tiles/index.json")
	var idx: Variant = JSON.parse_string(idx_txt) if idx_txt != "" else null
	if idx is Dictionary:
		var tiles: Array = idx.get("tiles", [])
		for t in tiles:
			if road_loops.size() >= 24:
				break
			var b: Dictionary = t.get("bounds_m", {})
			var cx := (float(b.get("x_min", 0.0)) + float(b.get("x_max", 0.0))) * 0.5
			var cz := (float(b.get("z_min", 0.0)) + float(b.get("z_max", 0.0))) * 0.5
			if Vector2(cx, cz).distance_to(Vector2(spawn.x, spawn.z)) > 6000.0:
				continue  # only roads near the spawn area (streaming covers the rest)
			var data: Variant = JSON.parse_string(FileAccess.get_file_as_string("res://data/tiles/tile_" + String(t["tile"]) + ".json"))
			if not (data is Dictionary):
				continue
			for road in data.get("roads", []):
				var loop: Array[Vector3] = []
				for pt in road.get("pts", []):
					loop.append(Vector3(float(pt[0]), 0.1, float(pt[1])))
				if loop.size() >= 3:
					loop.append(loop[0])  # close the loop so traffic circulates
					road_loops.append(loop)
	if road_loops.is_empty():
		road_loops = [_test_loop()]

func _test_loop() -> Array[Vector3]:
	# Rectangle loop around Dhanmondi spawn, ~600 x 400 m, plus a cross street.
	var c := DhakaCoords.latlon_to_vec3(23.7460, 90.3750)
	var loop: Array[Vector3] = []
	loop.append(c + Vector3(-300, 0.1, -200))
	loop.append(c + Vector3(300, 0.1, -200))
	loop.append(c + Vector3(300, 0.1, 200))
	loop.append(c + Vector3(-300, 0.1, 200))
	loop.append(c + Vector3(-300, 0.1, -200))
	return loop

func test_road_points() -> Array[Vector3]:
	if road_loops.is_empty():
		return []
	return road_loops[0]

func _process(delta: float) -> void:
	_timer -= delta
	if _timer > 0.0:
		return
	_timer = 1.5
	var player := get_tree().get_first_node_in_group("player") as Node3D
	if player == null:
		return
	for i in range(traffic.size() - 1, -1, -1):
		var v := traffic[i]
		if not is_instance_valid(v):
			traffic.remove_at(i)
			continue
		if v.is_driven_by_player():
			continue
		if v.global_position.distance_to(player.global_position) > DESPAWN_DIST:
			v.queue_free()
			traffic.remove_at(i)
	var want := MAX_TRAFFIC
	# Less traffic late at night.
	var dn := get_tree().get_first_node_in_group("day_night")
	if dn != null and "hour_of_day" in dn and (float(dn.hour_of_day) < 5.0 or float(dn.hour_of_day) >= 23.0):
		want = 6
	var guard := 0
	while traffic.size() < want and guard < 3:
		guard += 1
		_spawn_one(player.global_position)

func _spawn_one(player_pos: Vector3) -> void:
	if road_loops.is_empty():
		return
	var loop: Array = road_loops[_rng.randi_range(0, road_loops.size() - 1)]
	var idx := _rng.randi_range(0, loop.size() - 1)
	var pos: Vector3 = loop[idx]
	if pos.distance_to(player_pos) > 150.0:
		return
	var roll := _rng.randf()
	var v: Vehicle
	if roll < 0.40:
		v = CAR_SCENE.instantiate() as Vehicle
	elif roll < 0.60:
		v = CNG_SCENE.instantiate() as Vehicle
	elif roll < 0.78:
		v = RICKSHAW_SCENE.instantiate() as Vehicle
	elif roll < 0.86:
		v = BUS_SCENE.instantiate() as Vehicle
	elif roll < 0.94:
		v = BIKE_SCENE.instantiate() as Vehicle
	else:
		v = LEGUNA_SCENE.instantiate() as Vehicle
	v.auto_drive = true
	v.path = loop
	v.path_index = idx
	add_child(v)
	v.global_position = pos + Vector3(_rng.randf_range(-1.5, 1.5), 0.2, 0)
	if idx + 1 < loop.size():
		var nxt: Vector3 = loop[idx + 1]
		v.rotation.y = atan2(nxt.x - pos.x, nxt.z - pos.z)
	traffic.append(v)
