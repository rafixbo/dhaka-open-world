extends Node3D
class_name Weapon
## Pistol + rifle. Raycast shooting, ammo + reload, muzzle flash,
## crosshair via HUD, shooting raises wanted level. No gore.

signal ammo_changed(mag: int, reserve: int, weapon_name: String)
signal shot_fired

const WEAPONS := {
	"pistol": {"name_bn": "পিস্তল", "damage": 25, "mag": 12, "reserve": 60, "rate": 0.28, "range": 60.0, "auto": false},
	"rifle": {"name_bn": "রাইফেল", "damage": 40, "mag": 30, "reserve": 120, "rate": 0.11, "range": 120.0, "auto": true},
}

var current: String = "pistol"
var mag: int = 12
var reserve: int = 60
var _cooldown: float = 0.0
var _flash: OmniLight3D = null
var _flash_timer: float = 0.0
var _model: MeshInstance3D = null
var _camera: Camera3D = null

func _ready() -> void:
	_build_model()
	_flash = OmniLight3D.new()
	_flash.light_color = Color(1.0, 0.8, 0.3)
	_flash.light_energy = 0.0
	_flash.omni_range = 6.0
	_flash.position = Vector3(0, 0, -0.8)
	add_child(_flash)
	_emit_ammo()

func _build_model() -> void:
	_model = MeshInstance3D.new()
	var bm := BoxMesh.new()
	bm.size = Vector3(0.08, 0.12, 0.45)
	_model.mesh = bm
	var m := StandardMaterial3D.new()
	m.albedo_color = Color(0.12, 0.12, 0.13)
	m.metallic = 0.6
	m.roughness = 0.35
	_model.material_override = m
	_model.position = Vector3(0.25, -0.2, -0.4)
	add_child(_model)

func switch_weapon() -> void:
	current = "rifle" if current == "pistol" else "pistol"
	var w: Dictionary = WEAPONS[current]
	mag = int(w["mag"])
	reserve = int(w["reserve"])
	if current == "rifle":
		(_model.mesh as BoxMesh).size = Vector3(0.09, 0.14, 0.9)
	else:
		(_model.mesh as BoxMesh).size = Vector3(0.08, 0.12, 0.45)
	_emit_ammo()

func _emit_ammo() -> void:
	var w: Dictionary = WEAPONS[current]
	ammo_changed.emit(mag, reserve, String(w["name_bn"]))

func reload() -> void:
	if reserve <= 0 or mag == int(WEAPONS[current]["mag"]):
		return
	var need: int = int(WEAPONS[current]["mag"]) - mag
	var take := mini(need, reserve)
	mag += take
	reserve -= take
	_emit_ammo()

func can_shoot() -> bool:
	return _cooldown <= 0.0 and mag > 0

func shoot(from: Vector3, dir: Vector3) -> bool:
	if not can_shoot():
		return false
	var w: Dictionary = WEAPONS[current]
	_cooldown = float(w["rate"])
	mag -= 1
	_flash.light_energy = 4.0
	_flash_timer = 0.06
	shot_fired.emit()
	var query := PhysicsRayQueryParameters3D.create(from, from + dir * float(w["range"]))
	query.exclude = [get_parent().get_rid()] if get_parent() is CollisionObject3D else []
	var space := get_world_3d().direct_space_state
	var hit := space.intersect_ray(query)
	if not hit.is_empty():
		var collider: Object = hit["collider"]
		if collider is NPC:
			(collider as NPC).flee_from(from)
			_spawn_hit_marker(hit["position"])
		elif collider is Vehicle:
			_spawn_hit_marker(hit["position"])
		else:
			_spawn_hit_marker(hit["position"])
	_emit_ammo()
	# Shooting raises wanted (handled by main via shot_fired signal).
	return true

func _spawn_hit_marker(pos: Vector3) -> void:
	var s := MeshInstance3D.new()
	var sm := SphereMesh.new()
	sm.radius = 0.12
	sm.height = 0.24
	s.mesh = sm
	var m := StandardMaterial3D.new()
	m.albedo_color = Color(1.0, 0.85, 0.2)
	m.emission_enabled = true
	m.emission = Color(1.0, 0.8, 0.1)
	s.material_override = m
	s.position = pos
	var scene_root: Node = get_tree().current_scene
	if scene_root == null:
		scene_root = get_tree().root
	scene_root.add_child(s)
	var tw := get_tree().create_tween()
	tw.tween_property(s, "scale", Vector3(0.01, 0.01, 0.01), 0.4)
	tw.tween_callback(s.queue_free)

func _process(delta: float) -> void:
	_cooldown = max(0.0, _cooldown - delta)
	if _flash_timer > 0.0:
		_flash_timer -= delta
		if _flash_timer <= 0.0:
			_flash.light_energy = 0.0
