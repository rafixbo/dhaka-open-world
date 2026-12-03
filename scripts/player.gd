extends CharacterBody3D
class_name Player
## Third-person player: walk / run / jump, enter-exit vehicles, health, money.
## Camera is a child SpringArm3D + Camera3D built in _ready (see player.tscn too).

signal health_changed(value: int)
signal money_changed(value: int)
signal entered_vehicle(vehicle: Node)
signal exited_vehicle(vehicle: Node)

const WALK_SPEED := 4.0
const RUN_SPEED := 8.0
const JUMP_VELOCITY := 6.5
const ACCEL := 18.0

var health: int = 100
var money: int = 500  # starting ৳500
# v2 safety net: last known good ground position. main.gd sets this right
# after spawning the player. If the player ever falls below the world
# (y < -10 — the v1 bug), he is teleported back here instead of falling
# forever. Default = Dhanmondi spawn, so it is valid even if main forgets.
var spawn_pos: Vector3 = DhakaCoords.latlon_to_vec3(23.7460, 90.3750, 1.0)
var in_vehicle: Node = null
var current_vehicle: Node = null  # nearest vehicle, set by main.gd / proximity
var move_input: Vector2 = Vector2.ZERO  # touch joystick feeds this
var look_yaw: float = 0.0
var _phase: float = 0.0
var _parts: Dictionary = {}
var _camera: Camera3D
var _spring: SpringArm3D
var _weapon: Node = null
var dead: bool = false

func _ready() -> void:
	add_to_group("player")
	var rng := RandomNumberGenerator.new()
	rng.seed = 777
	_parts = HumanBody.build(self, "shirt_pant", 1.0, 1.0, rng)
	# Recolour the player shirt pink (After Class pink) so he stands out.
	var torso_mesh: MeshInstance3D = _parts["torso"].get_node_or_null("TorsoMesh")
	if torso_mesh:
		var m := StandardMaterial3D.new()
		m.albedo_color = Color(0.85, 0.20, 0.37)
		m.roughness = 0.8
		torso_mesh.material_override = m
	_camera = get_node_or_null("SpringArm3D/Camera3D") as Camera3D
	_spring = get_node_or_null("SpringArm3D") as SpringArm3D
	_weapon = get_node_or_null("Weapon")

func add_money(amount: int) -> void:
	money += amount
	money_changed.emit(money)

func take_damage(amount: int) -> void:
	if dead:
		return
	health = max(0, health - amount)
	health_changed.emit(health)
	if health <= 0:
		dead = true
		# Busted / death is handled by main.gd via wanted system; respawn there.

func heal(amount: int) -> void:
	health = min(100, health + amount)
	health_changed.emit(health)

func enter_vehicle(vehicle: Node) -> void:
	if in_vehicle != null or vehicle == null:
		return
	in_vehicle = vehicle
	vehicle.set_driver(self)
	visible = false
	set_physics_process(false)
	entered_vehicle.emit(vehicle)

func exit_vehicle() -> void:
	if in_vehicle == null:
		return
	var v: Node = in_vehicle
	in_vehicle = null
	v.clear_driver()
	var side := global_transform.basis.x * 2.2
	global_position = v.global_position + side + Vector3(0, 0.5, 0)
	visible = true
	set_physics_process(true)
	exited_vehicle.emit(v)

func _unhandled_input(event: InputEvent) -> void:
	if in_vehicle != null:
		return
	if event is InputEventMouseMotion and Input.mouse_mode == Input.MOUSE_MODE_CAPTURED:
		look_yaw -= (event as InputEventMouseMotion).relative.x * 0.004
		rotation.y = look_yaw
		if _spring:
			_spring.rotation.x = clamp(_spring.rotation.x - (event as InputEventMouseMotion).relative.y * 0.004, -0.9, 0.5)

func _physics_process(delta: float) -> void:
	if in_vehicle != null:
		return
	if dead:
		return
	# v2 safety net (v1: player fell through the void forever, no floor).
	if global_position.y < -10.0:
		global_position = spawn_pos
		velocity = Vector3.ZERO
		return
	var input_dir := Vector2.ZERO
	input_dir.x = Input.get_axis("move_left", "move_right")
	input_dir.y = Input.get_axis("move_forward", "move_back")
	if move_input.length() > 0.05:
		input_dir = move_input
	var running := Input.is_action_pressed("run") or move_input.length() > 0.92
	var speed := RUN_SPEED if running else WALK_SPEED
	var dir := Vector3.ZERO
	if input_dir.length() > 0.05:
		var cam_basis := Vector3.ZERO
		if _camera:
			cam_basis = -_camera.global_transform.basis.z
			cam_basis.y = 0
			cam_basis = cam_basis.normalized()
		var right := Vector3.ZERO
		if _camera:
			right = _camera.global_transform.basis.x
			right.y = 0
			right = right.normalized()
		dir = (right * input_dir.x - cam_basis * input_dir.y).normalized()
		# Face movement direction (third person).
		var target_yaw := atan2(dir.x, dir.z)
		rotation.y = lerp_angle(rotation.y, target_yaw, 12.0 * delta)
		look_yaw = rotation.y
	velocity.x = move_toward(velocity.x, dir.x * speed, ACCEL * delta)
	velocity.z = move_toward(velocity.z, dir.z * speed, ACCEL * delta)
	if not is_on_floor():
		velocity.y -= 22.0 * delta
	elif Input.is_action_just_pressed("jump"):
		velocity.y = JUMP_VELOCITY
	move_and_slide()
	# Animate limbs.
	var moving := Vector2(velocity.x, velocity.z).length()
	if moving > 0.5:
		_phase += delta * moving * 1.6
		HumanBody.animate(_parts, "run" if running and moving > 5.0 else "walk", _phase, moving / RUN_SPEED)
	else:
		_phase += delta * 2.0
		HumanBody.animate(_parts, "idle", _phase, 0.0)
