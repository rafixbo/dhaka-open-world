class_name HumanBody
extends RefCounted
## Shared low-poly human builder for player + NPCs.
## HONEST NOTE: these are stylised low-poly humans built from boxes/capsules
## with simple faces (eyes/nose/mouth as small dark boxes) — NOT photorealistic.
## Quality budget (1-2 GB game): extra parts per outfit (panjabi collar, sari drape,
## hijab, lungi, school tie, police cap/badge, rickshaw vest, shoes, hair styles)
## are modelled as real geometry here, not flat textures.

const SKIN_TONES: Array[Color] = [
	Color(0.55, 0.38, 0.26), Color(0.62, 0.44, 0.30), Color(0.48, 0.32, 0.22),
	Color(0.70, 0.52, 0.36), Color(0.40, 0.27, 0.18), Color(0.58, 0.40, 0.28),
]
const SHIRT_COLORS: Array[Color] = [
	Color(0.85, 0.22, 0.37), Color(0.12, 0.23, 0.37), Color(0.95, 0.95, 0.95),
	Color(0.12, 0.63, 0.32), Color(0.95, 0.75, 0.15), Color(0.55, 0.25, 0.65),
	Color(0.95, 0.45, 0.10), Color(0.20, 0.55, 0.75), Color(0.30, 0.30, 0.32),
]
const PANJABI_COLORS: Array[Color] = [
	Color(0.95, 0.93, 0.85), Color(0.75, 0.85, 0.95), Color(0.95, 0.80, 0.55),
	Color(0.60, 0.85, 0.70), Color(0.90, 0.90, 0.90),
]
const SARI_COLORS: Array[Color] = [
	Color(0.85, 0.10, 0.25), Color(0.10, 0.45, 0.75), Color(0.95, 0.55, 0.05),
	Color(0.55, 0.15, 0.55), Color(0.05, 0.60, 0.35),
]
const OUTFITS: Array[String] = [
	"panjabi", "shirt_pant", "tshirt", "sari", "salwar_kameez", "hijab",
	"lungi", "school", "police", "rickshaw_vest", "office",
]

static func _mat(color: Color) -> StandardMaterial3D:
	var m := StandardMaterial3D.new()
	m.albedo_color = color
	m.roughness = 0.85
	return m

static func _box(parent: Node3D, size: Vector3, pos: Vector3, color: Color, node_name: String = "") -> MeshInstance3D:
	var mi := MeshInstance3D.new()
	var bm := BoxMesh.new()
	bm.size = size
	mi.mesh = bm
	mi.position = pos
	mi.material_override = _mat(color)
	if node_name != "":
		mi.name = node_name
	parent.add_child(mi)
	return mi

static func _capsule(parent: Node3D, radius: float, height: float, pos: Vector3, color: Color, node_name: String = "") -> MeshInstance3D:
	var mi := MeshInstance3D.new()
	var cm := CapsuleMesh.new()
	cm.radius = radius
	cm.height = height
	mi.mesh = cm
	mi.position = pos
	mi.material_override = _mat(color)
	if node_name != "":
		mi.name = node_name
	parent.add_child(mi)
	return mi

## Builds a full human under `root`. Returns a dict of limb nodes for animation:
## {head, torso, arm_l, arm_r, leg_l, leg_r, body_root}
## outfit: one of OUTFITS (or "player"). height_scale ~0.9-1.1, build ~0.9-1.2.
## rng: RandomNumberGenerator (pass one for varied NPCs, or null for defaults).
static func build(root: Node3D, outfit: String, height_scale: float, build_scale: float, rng: RandomNumberGenerator) -> Dictionary:
	var r := rng
	if r == null:
		r = RandomNumberGenerator.new()
		r.seed = 12345
	var skin: Color = SKIN_TONES[r.randi_range(0, SKIN_TONES.size() - 1)]
	var h := height_scale
	var wdt := build_scale
	var body := Node3D.new()
	body.name = "Body"
	root.add_child(body)
	var is_female := outfit == "sari" or outfit == "salwar_kameez" or outfit == "hijab"
	var top_color: Color
	var bottom_color: Color
	match outfit:
		"panjabi":
			top_color = PANJABI_COLORS[r.randi_range(0, PANJABI_COLORS.size() - 1)]
			bottom_color = Color(0.95, 0.95, 0.92)
		"sari":
			top_color = SARI_COLORS[r.randi_range(0, SARI_COLORS.size() - 1)]
			bottom_color = top_color.darkened(0.25)
		"salwar_kameez":
			top_color = SHIRT_COLORS[r.randi_range(0, SHIRT_COLORS.size() - 1)]
			bottom_color = top_color.darkened(0.3)
		"hijab":
			top_color = SHIRT_COLORS[r.randi_range(0, SHIRT_COLORS.size() - 1)]
			bottom_color = Color(0.15, 0.15, 0.18)
		"lungi":
			top_color = Color(0.92, 0.92, 0.88)
			bottom_color = Color(0.25, 0.45, 0.75)  # checked lungi tone
		"school":
			top_color = Color(0.95, 0.95, 0.95)
			bottom_color = Color(0.12, 0.20, 0.38)
		"police":
			top_color = Color(0.10, 0.25, 0.45)
			bottom_color = Color(0.10, 0.25, 0.45)
		"rickshaw_vest":
			top_color = Color(0.95, 0.65, 0.05)  # hi-vis orange vest
			bottom_color = Color(0.30, 0.30, 0.32)
		"office":
			top_color = Color(0.85, 0.88, 0.92)
			bottom_color = Color(0.12, 0.12, 0.14)
		_:
			top_color = SHIRT_COLORS[r.randi_range(0, SHIRT_COLORS.size() - 1)]
			bottom_color = Color(0.15, 0.18, 0.25)
	# Legs (pivots at hip y=0.85*h so they can swing)
	var leg_l := Node3D.new()
	leg_l.name = "LegL"
	leg_l.position = Vector3(-0.11 * wdt, 0.85 * h, 0)
	body.add_child(leg_l)
	var leg_r := Node3D.new()
	leg_r.name = "LegR"
	leg_r.position = Vector3(0.11 * wdt, 0.85 * h, 0)
	body.add_child(leg_r)
	var leg_len := 0.82 * h
	if outfit == "sari" or outfit == "lungi":
		# long skirt / lungi covers legs: one wide cloth instead of two legs
		_box(body, Vector3(0.42 * wdt, 0.80 * h, 0.26), Vector3(0, 0.44 * h, 0), bottom_color, "Skirt")
		_box(leg_l, Vector3(0.13 * wdt, leg_len, 0.15), Vector3(0, -leg_len * 0.5, 0), Color(0.10, 0.10, 0.12), "LegMeshL")
		_box(leg_r, Vector3(0.13 * wdt, leg_len, 0.15), Vector3(0, -leg_len * 0.5, 0), Color(0.10, 0.10, 0.12), "LegMeshR")
	else:
		_box(leg_l, Vector3(0.15 * wdt, leg_len, 0.17), Vector3(0, -leg_len * 0.5, 0), bottom_color, "LegMeshL")
		_box(leg_r, Vector3(0.15 * wdt, leg_len, 0.17), Vector3(0, -leg_len * 0.5, 0), bottom_color, "LegMeshR")
	# Shoes
	_box(leg_l, Vector3(0.15 * wdt, 0.06, 0.26), Vector3(0, -leg_len + 0.03, 0.05), Color(0.08, 0.08, 0.09), "ShoeL")
	_box(leg_r, Vector3(0.15 * wdt, 0.06, 0.26), Vector3(0, -leg_len + 0.03, 0.05), Color(0.08, 0.08, 0.09), "ShoeR")
	# Torso
	var torso := Node3D.new()
	torso.name = "Torso"
	torso.position = Vector3(0, 0.85 * h, 0)
	body.add_child(torso)
	var torso_h := 0.55 * h
	if outfit == "panjabi":
		_box(torso, Vector3(0.46 * wdt, torso_h + 0.12 * h, 0.26), Vector3(0, torso_h * 0.5, 0), top_color, "TorsoMesh")
		_box(torso, Vector3(0.10, 0.05, 0.02), Vector3(0, torso_h + 0.05 * h, 0.14), top_color.darkened(0.2), "Collar")
	elif outfit == "sari":
		_box(torso, Vector3(0.44 * wdt, torso_h, 0.26), Vector3(0, torso_h * 0.5, 0), top_color, "TorsoMesh")
		# sari drape over shoulder (diagonal band)
		var drape := _box(torso, Vector3(0.14, torso_h * 0.9, 0.28), Vector3(-0.12 * wdt, torso_h * 0.5, 0), bottom_color, "Drape")
		drape.rotation.z = 0.25
	elif outfit == "school":
		_box(torso, Vector3(0.44 * wdt, torso_h, 0.26), Vector3(0, torso_h * 0.5, 0), top_color, "TorsoMesh")
		_box(torso, Vector3(0.07, 0.30 * h, 0.02), Vector3(0, torso_h * 0.55, 0.14), Color(0.12, 0.20, 0.38), "Tie")
	elif outfit == "police":
		_box(torso, Vector3(0.46 * wdt, torso_h, 0.27), Vector3(0, torso_h * 0.5, 0), top_color, "TorsoMesh")
		_box(torso, Vector3(0.08, 0.06, 0.02), Vector3(0.10, torso_h * 0.75, 0.14), Color(0.95, 0.80, 0.10), "Badge")
		_box(torso, Vector3(0.30 * wdt, 0.05, 0.28), Vector3(0, 0.08, 0), Color(0.05, 0.05, 0.06), "Belt")
	elif outfit == "rickshaw_vest":
		_box(torso, Vector3(0.46 * wdt, torso_h, 0.27), Vector3(0, torso_h * 0.5, 0), top_color, "TorsoMesh")
		_box(torso, Vector3(0.46 * wdt, 0.06, 0.28), Vector3(0, torso_h * 0.5, 0), Color(0.95, 0.95, 0.95), "VestStripe")
	else:
		_box(torso, Vector3(0.44 * wdt, torso_h, 0.26), Vector3(0, torso_h * 0.5, 0), top_color, "TorsoMesh")
	# Arms (pivots at shoulder)
	var arm_l := Node3D.new()
	arm_l.name = "ArmL"
	arm_l.position = Vector3(-0.27 * wdt, torso_h * 0.92, 0)
	torso.add_child(arm_l)
	var arm_r := Node3D.new()
	arm_r.name = "ArmR"
	arm_r.position = Vector3(0.27 * wdt, torso_h * 0.92, 0)
	torso.add_child(arm_r)
	var arm_len := 0.58 * h
	var sleeve := top_color if outfit != "sari" else skin
	_box(arm_l, Vector3(0.12 * wdt, arm_len, 0.14), Vector3(0, -arm_len * 0.5, 0), sleeve, "ArmMeshL")
	_box(arm_r, Vector3(0.12 * wdt, arm_len, 0.14), Vector3(0, -arm_len * 0.5, 0), sleeve, "ArmMeshR")
	_box(arm_l, Vector3(0.11 * wdt, 0.10, 0.13), Vector3(0, -arm_len, 0), skin, "HandL")
	_box(arm_r, Vector3(0.11 * wdt, 0.10, 0.13), Vector3(0, -arm_len, 0), skin, "HandR")
	# Head (pivot at neck)
	var head := Node3D.new()
	head.name = "Head"
	head.position = Vector3(0, torso_h + 0.10 * h, 0)
	torso.add_child(head)
	var head_r := 0.13 * h
	_capsule(head, head_r, head_r * 2.1, Vector3(0, head_r + 0.02, 0), skin, "HeadMesh")
	# Face: eyes / nose / mouth — small dark boxes on the +Z (forward) face
	var dark := Color(0.08, 0.06, 0.05)
	_box(head, Vector3(0.025, 0.03, 0.01), Vector3(-0.05, head_r + 0.06, head_r + 0.01), dark, "EyeL")
	_box(head, Vector3(0.025, 0.03, 0.01), Vector3(0.05, head_r + 0.06, head_r + 0.01), dark, "EyeR")
	_box(head, Vector3(0.02, 0.05, 0.01), Vector3(0, head_r + 0.01, head_r + 0.015), skin.darkened(0.25), "Nose")
	_box(head, Vector3(0.06, 0.015, 0.01), Vector3(0, head_r - 0.06, head_r + 0.01), Color(0.45, 0.15, 0.12), "Mouth")
	# Hair / head cover
	if outfit == "hijab":
		_capsule(head, head_r + 0.02, head_r * 2.6, Vector3(0, head_r - 0.02, -0.02), Color(0.15, 0.10, 0.35), "Hijab")
		_box(head, Vector3(0.20, 0.30 * h, 0.05), Vector3(0, -0.05, -0.10), Color(0.15, 0.10, 0.35), "HijabBack")
	elif outfit == "police":
		_box(head, Vector3(0.30, 0.06, 0.30), Vector3(0, head_r * 2 + 0.02, 0.02), Color(0.10, 0.25, 0.45), "PoliceCap")
		_box(head, Vector3(0.30, 0.02, 0.08), Vector3(0, head_r * 2 + 0.01, 0.16), Color(0.05, 0.05, 0.06), "CapBrim")
	elif is_female:
		_capsule(head, head_r + 0.015, head_r * 1.6, Vector3(0, head_r + 0.10, -0.03), Color(0.10, 0.08, 0.06), "Hair")
		_box(head, Vector3(0.10, 0.35 * h, 0.08), Vector3(0, -0.02, -0.13), Color(0.10, 0.08, 0.06), "HairBack")
	else:
		var style := r.randi_range(0, 2)
		if style == 0:
			_capsule(head, head_r + 0.01, head_r * 1.2, Vector3(0, head_r + 0.13, -0.02), Color(0.08, 0.06, 0.05), "Hair")
		elif style == 1:
			_box(head, Vector3(0.26, 0.05, 0.26), Vector3(0, head_r * 2 + 0.01, 0), Color(0.95, 0.95, 0.92), "Topi")
		else:
			_box(head, Vector3(0.28, 0.04, 0.28), Vector3(0, head_r * 2 + 0.01, 0), Color(0.60, 0.20, 0.15), "Cap")
	return {"body": body, "head": head, "torso": torso, "arm_l": arm_l, "arm_r": arm_r, "leg_l": leg_l, "leg_r": leg_r}

## Procedural limb animation. state: "idle" | "walk" | "run" | "talk" | "phone" | "sit"
## phase advances with time; call every frame from the owner.
static func animate(parts: Dictionary, state: String, phase: float, speed: float) -> void:
	var swing := 0.0
	var arm_swing := 0.0
	match state:
		"walk":
			swing = sin(phase) * 0.55
			arm_swing = sin(phase) * 0.45
		"run":
			swing = sin(phase) * 0.85
			arm_swing = sin(phase) * 0.9
		"talk":
			swing = 0.0
			arm_swing = sin(phase * 0.7) * 0.35
		"phone":
			swing = 0.0
			arm_swing = 0.0
		"sit":
			swing = -1.35
			arm_swing = 0.15
		_:
			swing = sin(phase * 0.5) * 0.03
			arm_swing = sin(phase * 0.5) * 0.03
	(parts["leg_l"] as Node3D).rotation.x = swing
	(parts["leg_r"] as Node3D).rotation.x = -swing
	if state == "phone":
		(parts["arm_r"] as Node3D).rotation.x = -2.2
		(parts["arm_r"] as Node3D).rotation.z = -0.4
		(parts["arm_l"] as Node3D).rotation.x = 0.1
	elif state == "talk":
		(parts["arm_r"] as Node3D).rotation.x = -0.9 + arm_swing
		(parts["arm_l"] as Node3D).rotation.x = -0.3 - arm_swing * 0.5
	elif state == "sit":
		(parts["arm_l"] as Node3D).rotation.x = -0.6
		(parts["arm_r"] as Node3D).rotation.x = -0.6
	else:
		(parts["arm_l"] as Node3D).rotation.x = -arm_swing
		(parts["arm_r"] as Node3D).rotation.x = arm_swing
	# slight torso bob while moving
	var bob := 0.0
	if state == "walk" or state == "run":
		bob = abs(sin(phase)) * 0.04 * speed
	(parts["torso"] as Node3D).position.y = 0.85 + bob
