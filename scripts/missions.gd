extends Node
class_name Missions
## 5 Bengali missions from data/missions.json: markers, timer, reward in ৳.
## Start from markers / phone menu (HUD mission button). Success/fail + reward.

signal mission_started(m: Dictionary)
signal mission_updated(text: String, time_left: float)
signal mission_finished(success: bool, reward: int, title: String)

var missions: Array = []
var active: Dictionary = {}
var time_left: float = 0.0
var _marker: MeshInstance3D = null
var _marker_label: Label3D = null
var _coins: Array[Node3D] = []
var _coins_collected: int = 0
var _player: Node3D = null

func _ready() -> void:
	var txt := FileAccess.get_file_as_string("res://data/missions.json")
	var parsed: Variant = JSON.parse_string(txt)
	if parsed is Array:
		missions = parsed
	_build_marker()

func _build_marker() -> void:
	_marker = MeshInstance3D.new()
	var cm := CylinderMesh.new()
	cm.top_radius = 1.2
	cm.bottom_radius = 1.2
	cm.height = 6.0
	_marker.mesh = cm
	var m := StandardMaterial3D.new()
	m.albedo_color = Color(1.0, 0.8, 0.1, 0.45)
	m.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	m.emission_enabled = true
	m.emission = Color(1.0, 0.75, 0.1)
	_marker.material_override = m
	_marker.visible = false
	# Parent (Main) is valid in _ready; current_scene can be null in
	# headless -s test runs, so never rely on it here.
	get_parent().add_child.call_deferred(_marker)
	_marker_label = Label3D.new()
	_marker_label.font_size = 96
	_marker_label.pixel_size = 0.008
	_marker_label.visible = false
	get_parent().add_child.call_deferred(_marker_label)

func start_mission(index: int) -> void:
	if not active.is_empty():
		return
	if index < 0 or index >= missions.size():
		return
	active = missions[index].duplicate()
	time_left = float(active["time_limit"])
	_coins_collected = 0
	var target := DhakaCoords.latlon_to_vec3(float(active["target_lat"]), float(active["target_lon"]), 0.0)
	_marker.global_position = target + Vector3(0, 3.0, 0)
	_marker.visible = true
	_marker_label.text = String(active["target_bn"])
	_marker_label.global_position = target + Vector3(0, 8.0, 0)
	_marker_label.visible = true
	if String(active["id"]) == "escape":
		var wanted := get_tree().get_first_node_in_group("wanted") as WantedSystem
		if wanted:
			wanted.set_stars(2)
	if String(active["id"]) == "coins":
		_spawn_coins(target)
	mission_started.emit(active)

func _spawn_coins(centre: Vector3) -> void:
	_clear_coins()
	var rng := RandomNumberGenerator.new()
	rng.randomize()
	for i in range(8):
		var a := rng.randf() * TAU
		var d := rng.randf_range(10.0, 60.0)
		var coin := MeshInstance3D.new()
		var cm := CylinderMesh.new()
		cm.top_radius = 0.5
		cm.bottom_radius = 0.5
		cm.height = 0.08
		coin.mesh = cm
		coin.rotation.x = PI / 2.0
		var m := StandardMaterial3D.new()
		m.albedo_color = Color(1.0, 0.85, 0.1)
		m.metallic = 0.8
		m.roughness = 0.2
		m.emission_enabled = true
		m.emission = Color(0.9, 0.7, 0.1)
		coin.material_override = m
		coin.position = centre + Vector3(cos(a) * d, 1.0, sin(a) * d)
		get_parent().add_child(coin)
		_coins.append(coin)

func _clear_coins() -> void:
	for c in _coins:
		if is_instance_valid(c):
			c.queue_free()
	_coins.clear()

func cancel_mission() -> void:
	active = {}
	_marker.visible = false
	_marker_label.visible = false
	_clear_coins()

func _finish(success: bool) -> void:
	var reward := 0
	var title := String(active.get("title_bn", "মিশন"))
	if success:
		reward = int(active.get("reward", 0))
		var player := get_tree().get_first_node_in_group("player") as Player
		if player:
			player.add_money(reward)
	if String(active.get("id", "")) == "escape":
		var wanted := get_tree().get_first_node_in_group("wanted") as WantedSystem
		if wanted:
			wanted.clear()
	active = {}
	_marker.visible = false
	_marker_label.visible = false
	_clear_coins()
	mission_finished.emit(success, reward, title)

func _process(delta: float) -> void:
	if active.is_empty():
		return
	var player := get_tree().get_first_node_in_group("player") as Node3D
	if player == null:
		return
	time_left -= delta
	var target := DhakaCoords.latlon_to_vec3(float(active["target_lat"]), float(active["target_lon"]), 0.0)
	var dist := player.global_position.distance_to(target)
	# Coin pickup.
	if String(active["id"]) == "coins":
		for i in range(_coins.size() - 1, -1, -1):
			var c := _coins[i]
			if is_instance_valid(c) and c.global_position.distance_to(player.global_position) < 2.0:
				c.queue_free()
				_coins.remove_at(i)
				_coins_collected += 1
		if _coins_collected >= 8:
			_finish(true)
			return
		mission_updated.emit("কয়েন: %d/৮  •  সময়: %d সেকেন্ড" % [_coins_collected, int(time_left)], time_left)
	elif String(active["id"]) == "escape":
		mission_updated.emit("ধরা না পড়ে থাকো!  •  সময়: %d সেকেন্ড" % int(time_left), time_left)
		if time_left <= 0.0:
			_finish(true)
			return
	else:
		mission_updated.emit("%s  •  দূরত্ব: %d মি  •  সময়: %d সেকেন্ড" % [String(active["target_bn"]), int(dist), int(time_left)], time_left)
		if dist < 8.0:
			if String(active["id"]) == "metro":
				# Metro mission: also need to board the train — reaching the
				# station completes it (boarding is the bonus ride).
				_finish(true)
				return
			_finish(true)
			return
	if time_left <= 0.0:
		_finish(false)
