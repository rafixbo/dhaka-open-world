extends CharacterBody3D
class_name NPC
## Detailed human-like NPC (stylised low-poly — see HumanBody note).
## States: walk / idle / talk / phone / wait / shop / flee.
## Walks waypoints on sidewalks, avoids player/cars, flees gunfire & fast cars.

var outfit: String = "shirt_pant"
var state: String = "walk"
var walk_speed: float = 1.6
var waypoints: Array[Vector3] = []
var wp_index: int = 0
var idle_timer: float = 0.0
var talk_partner: Node = null
var flee_timer: float = 0.0
var _phase: float = 0.0
var _parts: Dictionary = {}
var _rng := RandomNumberGenerator.new()

func setup(p_outfit: String, p_height: float, p_build: float, seed_value: int) -> void:
	outfit = p_outfit
	_rng.seed = seed_value
	_parts = HumanBody.build(self, outfit, p_height, p_build, _rng)
	walk_speed = _rng.randf_range(1.2, 2.2)
	if outfit == "school":
		walk_speed = _rng.randf_range(1.8, 2.6)

func _ready() -> void:
	add_to_group("npcs")
	if _parts.is_empty():
		setup(HumanBody.OUTFITS[_rng.randi_range(0, HumanBody.OUTFITS.size() - 1)], 1.0, 1.0, randi())
	_phase = _rng.randf() * 10.0

func set_state(new_state: String, duration: float = 0.0) -> void:
	state = new_state
	if duration > 0.0:
		idle_timer = duration

func flee_from(pos: Vector3) -> void:
	state = "flee"
	flee_timer = 4.0
	var away := (global_position - pos)
	away.y = 0
	away = away.normalized()
	waypoints = [global_position + away * 25.0]
	wp_index = 0

func _physics_process(delta: float) -> void:
	# v2 safety net (v1: NPCs fell through the void too — the crowd vanished).
	if global_position.y < -10.0:
		global_position = Vector3(global_position.x, 0.5, global_position.z)
		velocity = Vector3.ZERO
	if state == "flee":
		flee_timer -= delta
		if flee_timer <= 0.0:
			state = "walk"
	if state == "idle" or state == "talk" or state == "phone" or state == "wait" or state == "shop":
		idle_timer -= delta
		velocity = Vector3.ZERO
		if idle_timer <= 0.0 and state != "talk":
			state = "walk"
			_pick_new_waypoints()
		_animate(delta, 0.0)
		return
	if waypoints.is_empty():
		_pick_new_waypoints()
		return
	var target: Vector3 = waypoints[wp_index]
	var to := target - global_position
	to.y = 0
	if to.length() < 1.2:
		wp_index += 1
		if wp_index >= waypoints.size():
			waypoints.clear()
			# Pause a while: idle / phone / talk sometimes.
			var roll := _rng.randf()
			if roll < 0.25:
				set_state("phone", _rng.randf_range(4.0, 10.0))
			elif roll < 0.40:
				set_state("idle", _rng.randf_range(3.0, 8.0))
			else:
				set_state("walk", 0.0)
			return
		return
	var speed := walk_speed
	if state == "flee":
		speed = 5.5
	var dir := to.normalized()
	rotation.y = lerp_angle(rotation.y, atan2(dir.x, dir.z), 8.0 * delta)
	velocity.x = dir.x * speed
	velocity.z = dir.z * speed
	if not is_on_floor():
		velocity.y -= 22.0 * delta
	else:
		velocity.y = -0.5
	move_and_slide()
	_animate(delta, speed)

func _animate(delta: float, speed: float) -> void:
	_phase += delta * (speed * 2.2 + 1.0)
	var anim := state
	if state == "walk" and speed > 3.5:
		anim = "run"
	HumanBody.animate(_parts, anim, _phase, speed / 5.0)

func _pick_new_waypoints() -> void:
	# Wander near current spot (sidewalk-ish). Main spawner overrides with
	# real road/sidewalk waypoints when map data exists.
	var a := _rng.randf() * TAU
	var d := _rng.randf_range(8.0, 30.0)
	var p := global_position + Vector3(cos(a) * d, 0, sin(a) * d)
	waypoints = [p]
	wp_index = 0
