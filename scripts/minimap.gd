extends Control
class_name Minimap
## Top-down minimap: player arrow, mission marker, metro stations,
## roads (from tile data if present, else the test loop). Drawn with draw_*.

var player: Node3D = null
var mission_target: Vector3 = Vector3.ZERO
var has_mission_target: bool = false
var roads: Array[Array] = []
var stations: Array[Vector3] = []
var _range_m: float = 400.0

func _ready() -> void:
	var spawner := get_tree().get_first_node_in_group("traffic_spawner") as TrafficSpawner
	if spawner != null:
		roads = spawner.road_loops
	var metro := get_tree().get_first_node_in_group("metro") as MetroTrain
	if metro != null:
		for s in MetroTrain.STATIONS:
			stations.append(DhakaCoords.latlon_to_vec3(float(s[1]), float(s[2])))

func _to_map(world: Vector3, centre: Vector3) -> Vector2:
	var rel := world - centre
	var s := size.x / (2.0 * _range_m)
	return Vector2(size.x / 2.0 + rel.x * s, size.y / 2.0 + rel.z * s)

func _draw() -> void:
	if player == null:
		player = get_tree().get_first_node_in_group("player") as Node3D
		if player == null:
			return
	draw_circle(size / 2.0, size.x / 2.0, Color(0.05, 0.08, 0.12, 0.75))
	var centre := player.global_position
	for loop in roads:
		for i in range(loop.size() - 1):
			draw_line(_to_map(loop[i], centre), _to_map(loop[i + 1], centre), Color(0.6, 0.6, 0.65, 0.9), 2.0)
	for st in stations:
		draw_circle(_to_map(st, centre), 4.0, Color(0.1, 0.8, 0.3))
	if has_mission_target:
		var mp := _to_map(mission_target, centre)
		draw_circle(mp, 7.0, Color(1.0, 0.8, 0.1))
		draw_circle(mp, 3.0, Color(1.0, 0.2, 0.2))
	# Player arrow (rotates with heading).
	var c := size / 2.0
	var fwd := Vector2(sin(player.rotation.y), cos(player.rotation.y))
	var right := Vector2(fwd.y, -fwd.x)
	draw_colored_polygon(PackedVector2Array([c + fwd * 10.0, c - fwd * 7.0 + right * 6.0, c - fwd * 7.0 - right * 6.0]), Color(0.85, 0.2, 0.37))

func _process(_delta: float) -> void:
	queue_redraw()
