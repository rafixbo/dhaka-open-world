extends Node3D
class_name NPCSpawner
## Crowd spawner: density by zone (market very high, residential low),
## time-of-day multiplier (rush hours high, late night low), cap near player.
## Reads data/tiles crowd zones if present, else falls back to built-in
## Dhaka landmark zones (New Market, Gausia, Bashundhara City, Jamuna Future
## Park, Karwan Bazar, Sadarghat, Dhaka University, Dhanmondi, Hatirjheel).

const NPC_SCENE := preload("res://scenes/npc.tscn")
const MAX_NPCS := 60          # hard cap near player (phone-safe)
const DESPAWN_DIST := 160.0
const SPAWN_DIST := 90.0

var zones: Array[Dictionary] = []
var npcs: Array[NPC] = []
var day_night: Node = null
var _rng := RandomNumberGenerator.new()
var _timer: float = 0.0

func _ready() -> void:
	_rng.randomize()
	_load_zones()

func _load_zones() -> void:
	# Built-in landmark zones: [lat, lon, radius_m, density 0..1, kind]
	var builtin := [
		[23.7333, 90.3854, 220.0, 1.0, "market"],    # New Market
		[23.7260, 90.3970, 180.0, 1.0, "market"],    # Gausia
		[23.8075, 90.4197, 250.0, 0.95, "market"],   # Bashundhara City
		[23.8130, 90.4230, 300.0, 0.95, "market"],   # Jamuna Future Park
		[23.7500, 90.3930, 220.0, 0.9, "market"],    # Karwan Bazar
		[23.7100, 90.4100, 200.0, 0.85, "market"],   # Sadarghat
		[23.7330, 90.3950, 260.0, 0.9, "university"],# Dhaka University
		[23.7460, 90.3750, 300.0, 0.55, "residential"], # Dhanmondi
		[23.7740, 90.4150, 280.0, 0.5, "park"],      # Hatirjheel
		[23.8100, 90.4120, 260.0, 0.6, "residential"], # Uttara
		[23.7800, 90.4000, 240.0, 0.7, "market"],    # Farmgate
		[23.7270, 90.4100, 200.0, 0.6, "station"],   # Motijheel / metro
	]
	for z in builtin:
		zones.append({"pos": DhakaCoords.latlon_to_vec3(z[0], z[1]), "radius": z[2], "density": z[3], "kind": z[4]})
	# Tile override: real tile format — each tile_<k>.json has
	# crowd {density 0..1, zone} + bounds_m; zone centre = tile centre.
	# These zones are ADDED to the builtin landmark zones above.
	var idx_txt := FileAccess.get_file_as_string("res://data/tiles/index.json")
	var idx: Variant = JSON.parse_string(idx_txt) if idx_txt != "" else null
	if idx is Dictionary:
		var count := 0
		for t in idx.get("tiles", []):
			if count >= 80:
				break
			count += 1
			var b: Dictionary = t.get("bounds_m", {})
			var cx := (float(b.get("x_min", 0.0)) + float(b.get("x_max", 0.0))) * 0.5
			var cz := (float(b.get("z_min", 0.0)) + float(b.get("z_max", 0.0))) * 0.5
			var cr: Dictionary = t.get("crowd", {})
			zones.append({"pos": Vector3(cx, 0, cz), "radius": 900.0, "density": float(cr.get("density", 0.35)), "kind": String(cr.get("zone", "mixed"))})

func crowd_multiplier() -> float:
	# Time-of-day multiplier. DayNight exposes hour_of_day (0-24).
	var hour := 12.0
	if day_night != null and "hour_of_day" in day_night:
		hour = float(day_night.hour_of_day)
	if hour >= 7.0 and hour < 10.0:
		return 1.0   # morning rush
	if hour >= 17.0 and hour < 21.0:
		return 1.0   # evening rush
	if hour >= 10.0 and hour < 17.0:
		return 0.65
	if hour >= 21.0 and hour < 23.0:
		return 0.4
	return 0.15     # late night: quiet

func _map_loader() -> Node:
	var main := get_tree().current_scene
	if main == null:
		return null
	return main.get_node_or_null("DhakaMap")

func target_count(player_pos: Vector3) -> int:
	var mult := crowd_multiplier()
	# Prefer the live map tile density (map_loader.get_crowd_density_at)
	# when the real map is loaded; builtin zones are the fallback.
	var ml := _map_loader()
	if ml != null and ml.has_method("get_crowd_density_at"):
		var d: float = ml.get_crowd_density_at(player_pos)
		return mini(int(45.0 * d * mult), MAX_NPCS)
	var total := 0
	for z in zones:
		var d: float = (z["pos"] as Vector3).distance_to(player_pos)
		if d < float(z["radius"]) + SPAWN_DIST:
			total += int(18.0 * float(z["density"]) * mult)
	return mini(total, MAX_NPCS)

func _process(delta: float) -> void:
	_timer -= delta
	if _timer > 0.0:
		return
	_timer = 1.0
	var player := get_tree().get_first_node_in_group("player") as Node3D
	if player == null:
		return
	# Despawn far NPCs.
	for i in range(npcs.size() - 1, -1, -1):
		var n := npcs[i]
		if not is_instance_valid(n):
			npcs.remove_at(i)
			continue
		if n.global_position.distance_to(player.global_position) > DESPAWN_DIST:
			n.queue_free()
			npcs.remove_at(i)
	# Spawn up to target.
	var want := target_count(player.global_position)
	var guard := 0
	while npcs.size() < want and guard < 6:
		guard += 1
		_spawn_one(player.global_position)

func _spawn_one(player_pos: Vector3) -> void:
	# Pick a zone weighted by density, near the player.
	var near: Array[Dictionary] = []
	for z in zones:
		if (z["pos"] as Vector3).distance_to(player_pos) < float(z["radius"]) + SPAWN_DIST:
			near.append(z)
	if near.is_empty():
		return
	var z: Dictionary = near[_rng.randi_range(0, near.size() - 1)]
	var centre: Vector3 = z["pos"]
	var a := _rng.randf() * TAU
	var r := _rng.randf() * float(z["radius"]) * 0.7
	var pos := centre + Vector3(cos(a) * r, 0, sin(a) * r)
	pos.y = 0.1
	var npc := NPC_SCENE.instantiate() as NPC
	var outfit := _pick_outfit(z["kind"])
	var h := _rng.randf_range(0.92, 1.10)
	if outfit == "school":
		h = _rng.randf_range(0.78, 0.92)
	var b := _rng.randf_range(0.9, 1.2)
	npc.setup(outfit, h, b, _rng.randi())
	add_child(npc)
	npc.global_position = pos
	# Some NPCs wait at stations / shop at markets / talk in pairs.
	var roll := _rng.randf()
	if z["kind"] == "station" and roll < 0.4:
		npc.set_state("wait", _rng.randf_range(8.0, 25.0))
	elif z["kind"] == "market" and roll < 0.35:
		npc.set_state("shop", _rng.randf_range(6.0, 18.0))
	elif roll < 0.15:
		npc.set_state("talk", _rng.randf_range(6.0, 15.0))
	npcs.append(npc)

func _pick_outfit(kind: String) -> String:
	var roll := _rng.randf()
	if kind == "university" or kind == "station":
		if roll < 0.25:
			return "school"
		if roll < 0.45:
			return "panjabi"
	if kind == "market":
		if roll < 0.20:
			return "sari"
		if roll < 0.32:
			return "hijab"
		if roll < 0.45:
			return "lungi"
		if roll < 0.55:
			return "salwar_kameez"
	var all: Array[String] = HumanBody.OUTFITS
	return all[_rng.randi_range(0, all.size() - 1)]

func scare_nearby(pos: Vector3, radius: float) -> void:
	for n in npcs:
		if is_instance_valid(n) and n.global_position.distance_to(pos) < radius:
			n.flee_from(pos)
