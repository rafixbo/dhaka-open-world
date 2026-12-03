extends Node3D
## Main scene orchestrator: map (or test ground), player spawn at
## Dhanmondi / Hatirjheel, vehicles near spawn, HUD + touch + radio,
## police / wanted wiring, mission menu, busted / respawn.

const PLAYER_SCENE := preload("res://scenes/player.tscn")
const CAR_SCENE := preload("res://scenes/vehicles/car.tscn")
const CNG_SCENE := preload("res://scenes/vehicles/cng.tscn")
const RICKSHAW_SCENE := preload("res://scenes/vehicles/rickshaw.tscn")
const BUS_SCENE := preload("res://scenes/vehicles/bus.tscn")
const POLICE_CAR_SCENE := preload("res://scenes/vehicles/police_car.tscn")
const POLICE_SCENE := preload("res://scenes/police.tscn")
const METRO_SCENE := preload("res://scenes/metro_train.tscn")
const RAILWAY_SCENE := preload("res://scenes/railway_train.tscn")

var player: Player = null
var hud: HUD = null
var radio: Radio = null
var wanted: WantedSystem = null
var missions: Missions = null
var day_night: DayNight = null
var touch: TouchControls = null
var weapon: Weapon = null
var _busted: bool = false
var _mission_menu_open: bool = false
# v2: touch brake held state (from TouchControls.brake_held_changed).
var _touch_brake: bool = false

func _ready() -> void:
	# 1. Map or fallback test ground.
	var map_node: Node = null
	if ResourceLoader.exists("res://scenes/map/dhaka_map.tscn"):
		var map_scene := load("res://scenes/map/dhaka_map.tscn") as PackedScene
		map_node = map_scene.instantiate()
		add_child(map_node)
		# The map scene ships a static WorldEnvironment + Sun; DayNight owns
		# the sky, so remove the static ones (map files themselves untouched).
		var map_env := map_node.get_node_or_null("WorldEnvironment")
		if map_env:
			map_env.queue_free()
		var map_sun := map_node.get_node_or_null("Sun")
		if map_sun:
			map_sun.queue_free()
	else:
		var tg := TestGround.new()
		tg.name = "TestGround"
		add_child(tg)
	# 2. Core systems.
	day_night = DayNight.new()
	day_night.name = "DayNight"
	add_child(day_night)
	wanted = WantedSystem.new()
	wanted.name = "Wanted"
	wanted.add_to_group("wanted")
	add_child(wanted)
	radio = Radio.new()
	radio.name = "Radio"
	add_child(radio)
	missions = Missions.new()
	missions.name = "Missions"
	add_child(missions)
	var traffic := TrafficSpawner.new()
	traffic.name = "TrafficSpawner"
	traffic.add_to_group("traffic_spawner")
	add_child(traffic)
	var crowd := NPCSpawner.new()
	crowd.name = "NPCSpawner"
	crowd.day_night = day_night
	add_child(crowd)
	# 3. Metro + railway.
	var metro := METRO_SCENE.instantiate() as MetroTrain
	metro.name = "MetroTrain"
	add_child(metro)
	var railway := RAILWAY_SCENE.instantiate()
	railway.name = "RailwayTrain"
	add_child(railway)
	# 4. Player at Dhanmondi (near Hatirjheel side).
	player = PLAYER_SCENE.instantiate() as Player
	player.name = "Player"
	add_child(player)
	player.global_position = DhakaCoords.latlon_to_vec3(23.7460, 90.3750, 0.2)
	# v2: record the safe spawn for the fall safety net (player.gd).
	player.spawn_pos = player.global_position + Vector3(0, 0.8, 0)
	weapon = player.get_node_or_null("Weapon") as Weapon
	# Point the map tile streamer at the player (map_loader only reads
	# player_path in _ready, so set its internal player directly).
	if map_node != null and map_node.has_method("get_crowd_density_at"):
		map_node.set("_player", player)
	# 5. Spawn vehicles near player: 2 cars + 1 CNG + 1 rickshaw.
	_spawn_vehicle(CAR_SCENE, player.global_position + Vector3(6, 0.2, -4), 0.3)
	_spawn_vehicle(CAR_SCENE, player.global_position + Vector3(-8, 0.2, 6), -0.5)
	_spawn_vehicle(CNG_SCENE, player.global_position + Vector3(4, 0.2, 8), 1.2)
	_spawn_vehicle(RICKSHAW_SCENE, player.global_position + Vector3(-4, 0.2, -8), 2.0)
	var bus := _spawn_vehicle(BUS_SCENE, player.global_position + Vector3(14, 0.2, 12), 0.0)
	bus.auto_drive = true
	bus.path = traffic.test_road_points()
	# 6. UI.
	hud = load("res://scenes/hud.tscn").instantiate() as HUD
	add_child(hud)
	touch = load("res://scenes/touch_controls.tscn").instantiate() as TouchControls
	add_child(touch)
	var radio_ui := load("res://scenes/radio_ui.tscn").instantiate() as Control
	hud.add_child(radio_ui)
	touch.visible = DisplayServer.is_touchscreen_available()
	# City ambience loop.
	var amb := AudioStreamPlayer.new()
	var amb_stream := load("res://audio/city_ambience.wav") as AudioStream
	if amb_stream:
		amb.stream = amb_stream
		amb.volume_db = -14.0
		add_child(amb)
		amb.play()
	_connect_signals()
	hud.set_money(player.money)
	hud.set_health(player.health)
	hud.show_toast("ঢাকায় স্বাগতম! গাড়ির কাছে গিয়ে E চাপো / বোতাম টিপো", 5.0)

func _spawn_vehicle(scene: PackedScene, pos: Vector3, yaw: float) -> Vehicle:
	var v := scene.instantiate() as Vehicle
	add_child(v)
	v.global_position = pos
	v.rotation.y = yaw
	return v

func _connect_signals() -> void:
	player.money_changed.connect(hud.set_money)
	player.health_changed.connect(hud.set_health)
	player.entered_vehicle.connect(_on_entered_vehicle)
	player.exited_vehicle.connect(_on_exited_vehicle)
	wanted.stars_changed.connect(hud.set_stars)
	missions.mission_started.connect(func(m: Dictionary) -> void: hud.set_mission(String(m["title_bn"]) + " — শুরু!"))
	missions.mission_updated.connect(func(text: String, _t: float) -> void: hud.set_mission(text))
	missions.mission_finished.connect(_on_mission_finished)
	radio.station_changed.connect(hud.set_radio)
	if weapon:
		weapon.ammo_changed.connect(hud.set_ammo)
		weapon.shot_fired.connect(func() -> void: wanted.add_stars(1))
	touch.joystick_changed.connect(func(v: Vector2) -> void: player.move_input = v)
	touch.button_pressed.connect(_on_touch_button)
	# v2: brake hold — the touch Brake button finally brakes the car.
	touch.brake_held_changed.connect(func(held: bool) -> void: _touch_brake = held)
	day_night.hour_changed.connect(func(h: float) -> void: hud.set_time(h, day_night.weather))

func _on_entered_vehicle(v: Node) -> void:
	radio.enter_car()
	hud.show_toast("গাড়িতে উঠেছো — রেডিও চালাতে R / 📻 বোতাম", 3.0)

func _on_exited_vehicle(_v: Node) -> void:
	radio.exit_car()

func _on_mission_finished(success: bool, reward: int, title: String) -> void:
	if success:
		hud.show_toast("মিশন সফল! +" + HUD.bn_num(reward) + " ৳ — " + title, 5.0)
		hud.set_mission("মিশন শেষ: " + title)
	else:
		hud.show_toast("মিশন ব্যর্থ — " + title, 4.0)
		hud.set_mission("কোনো মিশন চলছে না")

func _on_touch_button(action: String) -> void:
	match action:
		"jump":
			if player.in_vehicle == null and player.is_on_floor():
				player.velocity.y = Player.JUMP_VELOCITY
		"enter":
			_try_enter_exit()
		"shoot":
			_try_shoot()
		"horn":
			if player.in_vehicle is Vehicle:
				(player.in_vehicle as Vehicle).horn()
		"brake":
			# v2: was literally `pass` — the touch brake did nothing.
			# Real braking is the HOLD signal (brake_held_changed -> _touch_brake
			# -> Vehicle.brake_touch); a tap alone only flashes the button.
			pass
		"radio":
			radio.toggle()
			if radio.is_on:
				radio.next_station()
		"camera":
			player.look_yaw += PI * 0.5
			player.rotation.y = player.look_yaw

func _try_enter_exit() -> void:
	if player.in_vehicle != null:
		player.exit_vehicle()
		return
	var nearest: Vehicle = null
	var best := 6.0
	for v in get_tree().get_nodes_in_group("vehicles"):
		var d := (v as Node3D).global_position.distance_to(player.global_position)
		if d < best:
			best = d
			nearest = v as Vehicle
	if nearest != null:
		player.enter_vehicle(nearest)
	else:
		hud.show_toast("কাছে কোনো গাড়ি নেই", 2.0)

func _try_shoot() -> void:
	if weapon == null or player.in_vehicle != null:
		return
	var cam := player.get_node_or_null("SpringArm3D/Camera3D") as Camera3D
	if cam == null:
		return
	weapon.shoot(cam.global_position, -cam.global_transform.basis.z)

func on_busted() -> void:
	if _busted:
		return
	_busted = true
	hud.show_busted()
	get_tree().paused = true

func respawn_player() -> void:
	_busted = false
	get_tree().paused = false
	hud.hide_busted()
	wanted.clear()
	if player.in_vehicle != null:
		player.exit_vehicle()
	player.global_position = DhakaCoords.latlon_to_vec3(23.7460, 90.3750, 0.2)
	player.spawn_pos = player.global_position + Vector3(0, 0.8, 0)
	player.health = 100
	player.dead = false
	player.heal(100)
	# Pay a small fine, GTA-style.
	player.money = maxi(0, player.money - 100)
	hud.set_money(player.money)
	# Police despawn.
	for p in get_tree().get_nodes_in_group("police"):
		(p as Node).queue_free()

func show_mission_menu() -> void:
	# Simple cycle: pressing the mission button starts the next mission.
	# (Full phone menu UI is a stub — see README_GAMEPLAY.md.)
	var idx := 0
	if not missions.active.is_empty():
		hud.show_toast("মিশন চলছে — শেষ হলে আবার চাপো", 3.0)
		return
	var used := get_meta("last_mission", -1) as int
	idx = (used + 1) % missions.missions.size()
	set_meta("last_mission", idx)
	missions.start_mission(idx)
	hud.show_toast("মিশন: " + String(missions.missions[idx]["title_bn"]), 4.0)

func _unhandled_input(event: InputEvent) -> void:
	if event.is_action_pressed("enter_vehicle"):
		_try_enter_exit()
	if event.is_action_pressed("reload"):
		if player.in_vehicle != null:
			radio.toggle()
		elif weapon != null:
			weapon.reload()
	if event.is_action_pressed("weapon_switch") and weapon != null:
		weapon.switch_weapon()
	if event.is_action_pressed("shoot"):
		_try_shoot()
	if event.is_action_pressed("horn"):
		if player.in_vehicle is Vehicle:
			(player.in_vehicle as Vehicle).horn()
	# Debug time keys (PC only): T = +2 h, Y = set night, U = set morning.
	if event is InputEventKey and (event as InputEventKey).pressed:
		var k := (event as InputEventKey).keycode
		if k == KEY_T:
			day_night.set_time(day_night.hour_of_day + 2.0)
		elif k == KEY_Y:
			day_night.set_time(21.0)
		elif k == KEY_U:
			day_night.set_time(7.0)
		elif k == KEY_G:
			# Cycle weather: clear -> cloudy -> rain -> fog.
			var order := ["clear", "cloudy", "rain", "fog"]
			var i := order.find(day_night.weather_kind)
			day_night.set_weather(order[(i + 1) % order.size()])

func _process(_delta: float) -> void:
	# HUD live values.
	if player.in_vehicle is Vehicle:
		# v2: feed the touch brake hold into the driven vehicle every frame.
		(player.in_vehicle as Vehicle).brake_touch = _touch_brake
		hud.set_speed((player.in_vehicle as Vehicle).speed_kmh())
	else:
		hud.set_speed(Vector2(player.velocity.x, player.velocity.z).length() * 3.6)
	# Spawn police when wanted rises.
	if wanted.stars >= 1 and get_tree().get_nodes_in_group("police").size() < wanted.stars:
		_spawn_police()
	# Wanted decays handled by WantedSystem.

func _spawn_police() -> void:
	var wanted_level := wanted.stars
	if wanted_level >= 2 and get_tree().get_nodes_in_group("police").size() < 2:
		var pc := _spawn_vehicle(POLICE_CAR_SCENE, player.global_position + Vector3(20, 0.2, 10), 0.0)
		pc.add_to_group("police")
	else:
		var p := POLICE_SCENE.instantiate() as Police
		add_child(p)
		p.global_position = player.global_position + Vector3(12, 0.2, 8)
