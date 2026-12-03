extends SceneTree
## v2 regression test — run: godot --headless --path . -s res://scripts/test_v2.gd
## v1's "smoke test" never asserted anything about the floor, so the
## fall-through shipped. THIS test fails the build if the player falls.
## Checks: (1) player Y stays on ground for 10 s, (2) joystick walk moves
## him, (3) enter vehicle + drive + brake without falling, (4) NPCs don't
## fall, (5) world scale numbers (player 1.7 m vs buildings), (6) touch
## control sizes (design units) are phone-big. Prints PASS/FAIL + quit code.

var _failures: Array[String] = []

func _check(cond: bool, label: String) -> void:
	if cond:
		print("[PASS] ", label)
	else:
		print("[FAIL] ", label)
		_failures.append(label)

func _init() -> void:
	_run.call_deferred()

func _run() -> void:
	print("=== Dhaka GTA v2 regression test ===")
	var ps: PackedScene = load("res://scenes/main.tscn")
	var main = ps.instantiate()
	root.add_child(main)
	# Let _ready() run + first physics frames settle.
	for i in range(30):
		await physics_frame
	var player: Player = main.get("player") as Player
	if player == null:
		_check(false, "player exists")
		_finish()
		return
	# Diagnostic: is the v2 ground collision actually in the scene tree?
	var map_node: Node = null
	for c in main.get_children():
		if String(c.name) == "DhakaMap" or String(c.name) == "TestGround":
			map_node = c
	if map_node != null:
		var gc := map_node.get_node_or_null("GroundCollision") as StaticBody3D
		var shape_ok := false
		if gc != null:
			var cs := gc.get_node_or_null("CollisionShape3D") as CollisionShape3D
			shape_ok = cs != null and cs.shape != null
		print("map node: ", map_node.name, ", GroundCollision present: ", gc != null,
			", shape present: ", shape_ok, ", layer: ", gc.collision_layer if gc != null else -1)
		_check(gc != null and shape_ok, "GroundCollision StaticBody with shape exists in map")
	else:
		_check(false, "map node (DhakaMap/TestGround) exists under Main")
	# --- 1. Stay on the ground for 10 s (600 physics frames) ---
	var min_y := 1e9
	var max_y := -1e9
	var floor_frames := 0
	var samples := 0
	for i in range(600):
		await physics_frame
		var y: float = player.global_position.y
		min_y = minf(min_y, y)
		max_y = maxf(max_y, y)
		if player.is_on_floor():
			floor_frames += 1
		samples += 1
	print("player Y over 10s: min=", snappedf(min_y, 0.01), " max=", snappedf(max_y, 0.01),
		" final=", snappedf(player.global_position.y, 0.01),
		" on_floor_frames=", floor_frames, "/", samples)
	_check(min_y > -5.0, "player never falls below -5 m (min Y %.2f)" % min_y)
	_check(max_y < 3.0, "player never flies up (max Y %.2f)" % max_y)
	_check(floor_frames > samples * 0.8, "player on floor >80% of frames")
	_check(player.is_on_floor(), "player is_on_floor at end of 10 s")
	# --- 2. Joystick walk moves him ---
	var start: Vector3 = player.global_position
	player.move_input = Vector2(0, -1)  # push stick up = forward
	for i in range(120):
		await physics_frame
	player.move_input = Vector2.ZERO
	var walked: float = player.global_position.distance_to(start)
	print("walked %.2f m in 2 s with joystick up" % walked)
	_check(walked > 3.0, "joystick walk moves player >3 m (%.2f m)" % walked)
	_check(player.global_position.y > -5.0, "player still above ground after walking")
	# --- 3. Enter vehicle, drive, brake, exit ---
	var nearest: Vehicle = null
	var best := 1e9
	for v in get_nodes_in_group("vehicles"):
		var d := (v as Node3D).global_position.distance_to(player.global_position)
		if d < best:
			best = d
			nearest = v as Vehicle
	_check(nearest != null, "a vehicle exists near spawn (nearest %.1f m)" % best)
	if nearest != null:
		player.global_position = nearest.global_position + Vector3(3, 0.5, 0)
		player.velocity = Vector3.ZERO
		for i in range(10):
			await physics_frame
		main._try_enter_exit()
		_check(player.in_vehicle == nearest, "enter vehicle works via _try_enter_exit")
		if player.in_vehicle != null:
			var vstart: Vector3 = nearest.global_position
			player.move_input = Vector2(0, -1)
			for i in range(120):
				await physics_frame
			player.move_input = Vector2.ZERO
			var drove := nearest.global_position.distance_to(vstart)
			print("drove %.2f m in 2 s, vehicle Y=%.2f speed=%.1f km/h" % [
				drove, nearest.global_position.y, nearest.speed_kmh()])
			_check(drove > 2.0, "joystick drives vehicle >2 m (%.2f m)" % drove)
			_check(nearest.global_position.y > -5.0, "vehicle never falls (Y %.2f)" % nearest.global_position.y)
			# Brake: hold touch brake via main._touch_brake (main._process
			# overwrites Vehicle.brake_touch every frame, so setting the
			# vehicle flag directly would be undone — this is the real path
			# the Brake button takes: signal -> _touch_brake -> vehicle).
			var spd_before := nearest.speed_kmh()
			main.set("_touch_brake", true)
			for i in range(120):
				await physics_frame
			main.set("_touch_brake", false)
			print("brake: %.1f -> %.1f km/h" % [spd_before, nearest.speed_kmh()])
			_check(nearest.speed_kmh() < 1.0, "touch brake stops the car (%.1f km/h)" % nearest.speed_kmh())
			main._try_enter_exit()
			for i in range(60):
				await physics_frame
			_check(player.in_vehicle == null, "exit vehicle works")
			_check(player.is_on_floor(), "player on floor after exiting vehicle")
	# --- 4. NPCs exist and don't fall ---
	var npcs: Array = get_nodes_in_group("npcs")
	print("NPCs alive: ", npcs.size())
	if not npcs.is_empty():
		var worst_y := 1e9
		for n in npcs:
			worst_y = minf(worst_y, (n as Node3D).global_position.y)
		print("lowest NPC Y: ", snappedf(worst_y, 0.01))
		_check(worst_y > -5.0, "no NPC below -5 m (lowest %.2f)" % worst_y)
	else:
		print("[WARN] no NPCs spawned yet in headless run (spawner may need more time)")
	# --- 5. Scale numbers (1 unit = 1 m; player 1.7 m; buildings real metres) ---
	var cap := player.get_node_or_null("CollisionShape3D") as CollisionShape3D
	var cap_h := 0.0
	if cap != null and cap.shape is CapsuleShape3D:
		cap_h = (cap.shape as CapsuleShape3D).height
	var spring := player.get_node_or_null("SpringArm3D") as SpringArm3D
	var cam := player.get_node_or_null("SpringArm3D/Camera3D") as Camera3D
	print("player capsule height: ", cap_h, " m (expect 1.7)")
	print("camera spring: ", spring.spring_length if spring else -1, " m, FOV: ", cam.fov if cam else -1)
	var tile_text := FileAccess.get_file_as_string("res://data/tiles/tile_0_0.json")
	var tile = JSON.parse_string(tile_text)
	var heights: Array = []
	if typeof(tile) == TYPE_DICTIONARY:
		for b in tile.get("buildings", []):
			heights.append(float(b.get("h", 0.0)))
	heights.sort()
	var med_h := 0.0
	if not heights.is_empty():
		med_h = float(heights[heights.size() / 2])
	print("tile_0_0 buildings: ", heights.size(), ", median height: ", med_h, " m")
	_check(absf(cap_h - 1.7) < 0.01, "player is 1.7 m tall")
	_check(med_h >= 5.0 and med_h <= 25.0, "median building height is real metres (%.1f m)" % med_h)
	_check(spring != null and spring.spring_length <= 6.0, "camera is close (spring %.1f m)" % (spring.spring_length if spring else -1))
	# --- 6. Touch control sizes (design units, 1280x720 canvas) ---
	var tc_ps: PackedScene = load("res://scenes/touch_controls.tscn")
	var tc = tc_ps.instantiate()
	root.add_child(tc)
	await process_frame
	await process_frame
	var base := tc.get_node("LeftSide/JoystickBase") as Control
	var jump_btn := tc.get_node("RightSide/JumpButton") as Button
	var base_w := base.offset_right - base.offset_left
	var btn_w := jump_btn.offset_right - jump_btn.offset_left
	var btn_h := jump_btn.offset_bottom - jump_btn.offset_top
	print("joystick base: %.0f px, jump button: %.0fx%.0f px" % [base_w, btn_w, btn_h])
	_check(base_w >= 180.0, "joystick base >= 180 px (%.0f)" % base_w)
	_check(btn_w >= 140.0 and btn_h >= 60.0, "buttons >= 140x60 px (%.0fx%.0f)" % [btn_w, btn_h])
	# Landscape orientation (the v1 portrait bug).
	var orient := int(ProjectSettings.get_setting("display/window/handheld/orientation", -1))
	print("handheld orientation: ", orient, " (0 = landscape)")
	_check(orient == 0, "game orientation is landscape (0)")
	_finish()

func _finish() -> void:
	if _failures.is_empty():
		print("=== V2 TEST PASS ===")
		quit(0)
	else:
		print("=== V2 TEST FAIL (%d) ===" % _failures.size())
		for f in _failures:
			print("  - ", f)
		quit(1)
