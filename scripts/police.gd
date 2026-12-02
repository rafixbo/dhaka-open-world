extends CharacterBody3D
class_name Police
## On-foot police officer: chases the player when wanted >= 1,
## catches (busted) on contact. Police car variant spawns via PoliceCar
## (a Car with siren + police livery) — see police_car.gd.

var chase_speed: float = 5.2
var _parts: Dictionary = {}
var _rng := RandomNumberGenerator.new()
var _phase: float = 0.0

func _ready() -> void:
	add_to_group("police")
	_rng.randomize()
	_parts = HumanBody.build(self, "police", 1.02, 1.05, _rng)
	_phase = _rng.randf() * 10.0

func _physics_process(delta: float) -> void:
	var wanted := get_tree().get_first_node_in_group("wanted") as WantedSystem
	var player := get_tree().get_first_node_in_group("player") as Node3D
	if wanted == null or player == null or wanted.stars < 1:
		velocity = Vector3.ZERO
		HumanBody.animate(_parts, "idle", _phase, 0.0)
		_phase += delta * 2.0
		return
	var to := player.global_position - global_position
	to.y = 0
	var dist := to.length()
	if dist < 1.6:
		# Busted!
		var main := get_tree().current_scene
		if main != null and main.has_method("on_busted"):
			main.on_busted()
		return
	if dist < 60.0:
		var dir := to.normalized()
		rotation.y = lerp_angle(rotation.y, atan2(dir.x, dir.z), 8.0 * delta)
		velocity.x = dir.x * chase_speed
		velocity.z = dir.z * chase_speed
	else:
		velocity.x = 0.0
		velocity.z = 0.0
	if not is_on_floor():
		velocity.y -= 22.0 * delta
	else:
		velocity.y = -0.5
	move_and_slide()
	_phase += delta * 10.0
	var moving := Vector2(velocity.x, velocity.z).length()
	HumanBody.animate(_parts, "run" if moving > 1.0 else "idle", _phase, moving / 5.0)

func _process(_delta: float) -> void:
	pass
