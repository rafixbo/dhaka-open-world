extends Node3D
class_name TestGround
## Fallback ground used ONLY when the real map (scenes/map/dhaka_map.tscn)
## is not present yet. Flat ground + a road loop + a few landmark blocks
## (New Market / Dhanmondi signposts) so the game still runs and is testable.

func _ready() -> void:
	_build_ground()
	_build_roads.call_deferred()
	_build_blocks()

func _mat(color: Color) -> StandardMaterial3D:
	var m := StandardMaterial3D.new()
	m.albedo_color = color
	m.roughness = 0.95
	return m

func _box(size: Vector3, pos: Vector3, color: Color, node_name: String = "") -> MeshInstance3D:
	var mi := MeshInstance3D.new()
	var bm := BoxMesh.new()
	bm.size = size
	mi.mesh = bm
	mi.position = pos
	mi.material_override = _mat(color)
	if node_name != "":
		mi.name = node_name
	add_child(mi)
	return mi

func _build_ground() -> void:
	var ground := MeshInstance3D.new()
	var pm := PlaneMesh.new()
	pm.size = Vector2(1400, 1400)
	ground.mesh = pm
	ground.material_override = _mat(Color(0.35, 0.45, 0.30))
	add_child(ground)
	var col := StaticBody3D.new()
	var cs := CollisionShape3D.new()
	var shape := WorldBoundaryShape3D.new()
	cs.shape = shape
	col.add_child(cs)
	add_child(col)
	# Hatirjheel lake strip (visual only).
	var lake := MeshInstance3D.new()
	var lm := PlaneMesh.new()
	lm.size = Vector2(500, 90)
	lake.mesh = lm
	lake.position = DhakaCoords.latlon_to_vec3(23.7740, 90.4150, 0.05)
	lake.material_override = _mat(Color(0.15, 0.35, 0.55))
	add_child(lake)

func _build_roads() -> void:
	var spawner := get_tree().get_first_node_in_group("traffic_spawner") as TrafficSpawner
	var pts: Array[Vector3] = []
	if spawner != null:
		pts = spawner.test_road_points()
	for i in range(pts.size() - 1):
		var a: Vector3 = pts[i]
		var b: Vector3 = pts[i + 1]
		var mid := (a + b) / 2.0
		var length := a.distance_to(b)
		var road := MeshInstance3D.new()
		var rm := BoxMesh.new()
		rm.size = Vector3(10.0, 0.1, length)
		road.mesh = rm
		road.position = Vector3(mid.x, 0.08, mid.z)
		road.rotation.y = atan2(b.x - a.x, b.z - a.z)
		road.material_override = _mat(Color(0.16, 0.16, 0.18))
		add_child(road)

func _build_blocks() -> void:
	# Simple building blocks + Bengali signs near Dhanmondi / New Market.
	var rng := RandomNumberGenerator.new()
	rng.seed = 7
	var spots: Array = [
		["নিউ মার্কেট", 23.7333, 90.3854, Color(0.85, 0.45, 0.15)],
		["ধানমন্ডি", 23.7460, 90.3750, Color(0.75, 0.75, 0.72)],
		["গাউসিয়া", 23.7260, 90.3970, Color(0.60, 0.25, 0.30)],
		["কারওয়ান বাজার", 23.7500, 90.3930, Color(0.40, 0.55, 0.70)],
	]
	for s in spots:
		var base := DhakaCoords.latlon_to_vec3(float(s[1]), float(s[2]), 0.0)
		for i in range(4):
			var h := rng.randf_range(8.0, 30.0)
			var b := _box(Vector3(rng.randf_range(10, 18), h, rng.randf_range(10, 18)),
				base + Vector3(rng.randf_range(-40, 40), h / 2.0, rng.randf_range(-40, 40)),
				Color(s[3]), "Building")
			# Lit windows at night: emissive strip (cheap, one material).
			var win := _box(Vector3(0.2, h * 0.7, b.mesh.size.z + 0.1),
				b.position + Vector3(0, 0, 0), Color(1.0, 0.85, 0.4), "Windows")
			var wm := StandardMaterial3D.new()
			wm.albedo_color = Color(1.0, 0.85, 0.4)
			wm.emission_enabled = true
			wm.emission = Color(1.0, 0.8, 0.35)
			wm.emission_energy_multiplier = 0.0  # DayNight raises this at night — see note below.
			win.material_override = wm
			win.name = "LitWindows"
		var sign := Label3D.new()
		sign.text = String(s[0])
		sign.font_size = 128
		sign.pixel_size = 0.012
		sign.position = base + Vector3(0, 12.0, 0)
		sign.modulate = Color(0.85, 0.2, 0.37)
		sign.outline_size = 10
		sign.outline_modulate = Color(1, 1, 1)
		add_child(sign)
