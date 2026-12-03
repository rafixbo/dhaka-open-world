extends Node3D
## MapLoader — streams real-OSM Dhaka tiles around the player.
##
## Data: res://data/tiles/tile_X_Y.json (2 km x 2 km tiles, produced by
## tools/generate_map.py from OpenStreetMap). Origin = Dhaka centre
## lat 23.81, lon 90.41. Godot +X = east, -Z = north, 1 unit = 1 metre.
##
## Performance (phone): buildings are drawn as MultiMeshInstance3D — ONE
## shared box mesh per facade variant, one instance per building, with a
## per-instance colour tint. No node-per-building. Tiles farther than
## unload_distance are freed; only tiles near the player stay loaded.
## Quality (Rafi: 1-2 GB game is OK, best quality first): facade textures,
## roof water tanks, shop-front ground floors in market/commercial tiles,
## textured roads / sidewalks / grass / water, hand-made landmark meshes
## with Bengali Label3D signs. Detail lives in textures, not in loading
## the whole city at once.
##
## Standalone: this scene does NOT depend on player / vehicle / mission
## scripts. With no player assigned it loads tiles around the origin
## (Dhaka centre) so the map can be inspected on its own.
##
## Helpers for other systems:
##   get_crowd_density_at(world_pos) -> float  (NPC spawner reads this)
##   get_tile_key_at(world_pos) -> String

const TILE_M := 2000.0
# 2.6 km load radius / 3.0 km unload: in dense central Dhaka ~13-17 tiles
# (~90k building instances worst case) stay loaded; the rest streams.
# The loader only ever holds tiles near the player — never all Dhaka.
const DEFAULT_LOAD_RADIUS := 2600.0
const DEFAULT_UNLOAD_DIST := 3000.0

@export var tile_dir := "res://data/tiles"
@export var player_path: NodePath = NodePath("")
@export var load_radius := DEFAULT_LOAD_RADIUS
@export var unload_distance := DEFAULT_UNLOAD_DIST
@export var update_interval := 0.5

var _tiles: Dictionary = {}          # "tx_ty" -> Node3D
var _index: Dictionary = {}
var _index_density: Dictionary = {}  # "tx_ty" -> crowd density (all tiles)
var _tile_bounds: Dictionary = {}    # "tx_ty" -> Rect2 (x,z metres)
var _player: Node3D = null
var _timer := 0.0
var _origin := Vector3.ZERO

# Shared resources, built once.
var _box_mesh: BoxMesh = null
# v2: unit box shape shared by every building CollisionShape3D (scaled via
# the shape node's transform). Buildings need collision or the player walks
# straight through them — v1 had visual-only MultiMesh buildings.
var _unit_box_shape: BoxShape3D = null
# v2: how many of the largest buildings per tile get a real collision box.
# Capped on purpose — 5,000 boxes/tile would kill a phone; the 80 biggest
# cover the buildings a player actually walks into. Ground collision is the
# infinite plane in dhaka_map.tscn, not here.
const BUILDING_COLLISION_PER_TILE := 80
var _facade_mats: Dictionary = {}    # variant -> StandardMaterial3D
var _facade_meshes: Dictionary = {}  # variant -> MultiMesh (per tile, rebuilt)
var _asphalt_mat: StandardMaterial3D = null
var _sidewalk_mat: StandardMaterial3D = null
var _grass_mat: StandardMaterial3D = null
var _water_mat: StandardMaterial3D = null
var _rail_mat: StandardMaterial3D = null
var _metro_mat: StandardMaterial3D = null
var _tank_mat: StandardMaterial3D = null
var _landmark_mats: Dictionary = {}  # colour hex -> StandardMaterial3D
var _bengali_font: Font = null

const FACADE_VARIANTS := ["concrete", "brick", "yellow", "green", "blue", "shop"]


func _ready() -> void:
	_build_shared_resources()
	_load_index()
	if player_path != NodePath(""):
		_player = get_node_or_null(player_path) as Node3D
	_update_tiles()


func _process(delta: float) -> void:
	_timer += delta
	if _timer < update_interval:
		return
	_timer = 0.0
	_update_tiles()


# ------------------------------------------------------------------ setup
func _tex(path: String) -> Texture2D:
	if ResourceLoader.exists(path):
		return load(path) as Texture2D
	return null


func _std_mat(albedo: Color, tex_path: String = "", roughness: float = 0.9) -> StandardMaterial3D:
	var m := StandardMaterial3D.new()
	m.albedo_color = albedo
	m.roughness = roughness
	if tex_path != "":
		var t := _tex(tex_path)
		if t != null:
			m.albedo_texture = t
	return m


func _build_shared_resources() -> void:
	_box_mesh = BoxMesh.new()
	_box_mesh.size = Vector3.ONE
	_unit_box_shape = BoxShape3D.new()
	_unit_box_shape.size = Vector3.ONE
	_facade_mats["concrete"] = _std_mat(Color.WHITE, "res://scenes/map/textures/facade_concrete.png", 0.85)
	_facade_mats["brick"] = _std_mat(Color.WHITE, "res://scenes/map/textures/facade_brick.png", 0.9)
	_facade_mats["yellow"] = _std_mat(Color.WHITE, "res://scenes/map/textures/facade_yellow.png", 0.85)
	_facade_mats["green"] = _std_mat(Color.WHITE, "res://scenes/map/textures/facade_green.png", 0.85)
	_facade_mats["blue"] = _std_mat(Color.WHITE, "res://scenes/map/textures/facade_blue.png", 0.6)
	_facade_mats["shop"] = _std_mat(Color.WHITE, "res://scenes/map/textures/facade_shop.png", 0.85)
	_asphalt_mat = _std_mat(Color(0.32, 0.32, 0.34), "res://scenes/map/textures/asphalt.png", 0.95)
	_sidewalk_mat = _std_mat(Color(0.66, 0.62, 0.56), "res://scenes/map/textures/sidewalk.png", 0.95)
	_grass_mat = _std_mat(Color(0.36, 0.52, 0.26), "res://scenes/map/textures/grass.png", 1.0)
	_water_mat = _std_mat(Color(0.16, 0.38, 0.52), "res://scenes/map/textures/water.png", 0.15)
	_water_mat.metallic = 0.1
	_rail_mat = _std_mat(Color(0.22, 0.22, 0.24), "", 0.7)
	_metro_mat = _std_mat(Color(0.12, 0.63, 0.33), "", 0.6)  # MRT-6 green line
	_tank_mat = _std_mat(Color(0.15, 0.15, 0.16), "", 0.9)
	if ResourceLoader.exists("res://fonts/NotoSansBengali-Regular.ttf"):
		_bengali_font = load("res://fonts/NotoSansBengali-Regular.ttf") as Font


func _load_index() -> void:
	var path := tile_dir + "/index.json"
	if not FileAccess.file_exists(path):
		push_warning("MapLoader: tile index not found: " + path)
		return
	var text := FileAccess.get_file_as_string(path)
	var data = JSON.parse_string(text)
	if typeof(data) != TYPE_DICTIONARY:
		push_warning("MapLoader: bad tile index JSON")
		return
	_index = data
	for t in data.get("tiles", []):
		var b = t["bounds_m"]
		_tile_bounds[t["tile"]] = Rect2(b["x_min"], b["z_min"],
			b["x_max"] - b["x_min"], b["z_max"] - b["z_min"])
		_index_density[t["tile"]] = float(t.get("crowd", {}).get("density", 0.35))


# ------------------------------------------------------------------ update
func _focus_pos() -> Vector3:
	if _player != null and is_instance_valid(_player):
		return _player.global_position
	return _origin


func _update_tiles() -> void:
	var focus := _focus_pos()
	var ctx := int(floor(focus.x / TILE_M))
	var ctz := int(floor(focus.z / TILE_M))
	var radius_tiles := int(ceil(load_radius / TILE_M))
	var wanted: Dictionary = {}
	for dx in range(-radius_tiles, radius_tiles + 1):
		for dz in range(-radius_tiles, radius_tiles + 1):
			var tx := ctx + dx
			var tz := ctz + dz
			var key := "%d_%d" % [tx, tz]
			if not _tile_bounds.has(key):
				continue
			var centre := Vector2((tx + 0.5) * TILE_M, (tz + 0.5) * TILE_M)
			if centre.distance_to(Vector2(focus.x, focus.z)) > load_radius + TILE_M:
				continue
			wanted[key] = Vector2i(tx, tz)
	for key in wanted:
		if not _tiles.has(key):
			_load_tile(wanted[key].x, wanted[key].y)
	var unload: Array = []
	for key in _tiles:
		if wanted.has(key):
			continue
		var b: Rect2 = _tile_bounds.get(key, Rect2())
		var centre := b.get_center()
		if centre.distance_to(Vector2(focus.x, focus.z)) > unload_distance + TILE_M:
			unload.append(key)
	for key in unload:
		_unload_tile(key)


func _load_tile(tx: int, tz: int) -> void:
	var key := "%d_%d" % [tx, tz]
	var path := "%s/tile_%s.json" % [tile_dir, key]
	if not FileAccess.file_exists(path):
		return
	var data = JSON.parse_string(FileAccess.get_file_as_string(path))
	if typeof(data) != TYPE_DICTIONARY:
		push_warning("MapLoader: bad tile JSON: " + path)
		return
	var node := Node3D.new()
	node.name = "Tile_" + key
	node.set_meta("crowd_density", float(data.get("crowd", {}).get("density", 0.35)))
	add_child(node)
	_build_buildings(node, data.get("buildings", []))
	_build_ribbons(node, data.get("roads", []), true)
	_build_water(node, data.get("water", []))
	_build_green(node, data.get("green", []))
	_build_rail(node, data.get("rail", []))
	_build_landmarks(node, data.get("landmarks", []))
	_tiles[key] = node


func _unload_tile(key: String) -> void:
	var node = _tiles.get(key)
	if node != null and is_instance_valid(node):
		node.queue_free()
	_tiles.erase(key)


# ------------------------------------------------------------------ helpers
func get_tile_key_at(world_pos: Vector3) -> String:
	return "%d_%d" % [int(floor(world_pos.x / TILE_M)), int(floor(world_pos.z / TILE_M))]


func get_crowd_density_at(world_pos: Vector3) -> float:
	# Density comes from the tile index, so it works for unloaded tiles
	# too (NPC spawning asks about places the player hasn't visited).
	var key := get_tile_key_at(world_pos)
	if _index_density.has(key):
		return float(_index_density[key])
	if _tiles.has(key):
		var node = _tiles[key]
		if node.has_meta("crowd_density"):
			return float(node.get_meta("crowd_density"))
	return 0.35


func _safe_color(raw: String, fallback: String = "#C9BFA9") -> Color:
	# Some OSM rows carry an empty/broken color string; Color.html("") prints
	# "Invalid color code" errors on every tile load. Guard it once here.
	var s := raw.strip_edges()
	if s.length() < 4 or not s.begins_with("#"):
		s = fallback
	return Color.html(s)

func _facade_variant_for(b: Dictionary) -> String:
	if bool(b.get("shop", false)):
		return "shop"
	var c := _safe_color(String(b.get("color", "#C9BFA9")))
	var r := c.r
	var g := c.g
	var bl := c.b
	if r > 0.55 and g < 0.42 and bl < 0.35:
		return "brick"
	if r > 0.7 and g > 0.6 and bl < 0.4:
		return "yellow"
	if g > r * 1.08 and g > 0.4:
		return "green"
	if bl > r * 1.15 and bl > 0.4:
		return "blue"
	return "concrete"


func _longest_edge_angle(pts: Array) -> float:
	var best_len := -1.0
	var best_ang := 0.0
	for i in range(pts.size()):
		var a: Array = pts[i]
		var b: Array = pts[(i + 1) % pts.size()]
		var dx := float(b[0]) - float(a[0])
		var dz := float(b[1]) - float(a[1])
		var l := dx * dx + dz * dz
		if l > best_len:
			best_len = l
			best_ang = atan2(dz, dx)
	return best_ang


func _landmark_mat(hexcol: String) -> StandardMaterial3D:
	if _landmark_mats.has(hexcol):
		return _landmark_mats[hexcol]
	var m := _std_mat(Color.html(hexcol), "", 0.85)
	_landmark_mats[hexcol] = m
	return m


func _box(parent: Node3D, size: Vector3, pos: Vector3, mat: Material,
		rot_y: float = 0.0) -> MeshInstance3D:
	var mi := MeshInstance3D.new()
	mi.mesh = _box_mesh
	mi.material_override = mat
	var basis := Basis(Vector3.UP, rot_y).scaled(size)
	mi.transform = Transform3D(basis, pos)
	parent.add_child(mi)
	return mi


func _label(parent: Node3D, text: String, pos: Vector3, size_px: float = 0.05) -> void:
	if text == "":
		return
	var l := Label3D.new()
	l.text = text
	if _bengali_font != null:
		l.font = _bengali_font
	l.font_size = 128
	l.pixel_size = size_px
	l.billboard = BaseMaterial3D.BILLBOARD_ENABLED
	l.modulate = Color(1, 1, 1)
	l.outline_size = 16
	l.outline_modulate = Color(0.1, 0.1, 0.1)
	l.position = pos
	parent.add_child(l)


# ------------------------------------------------------------------ builders
func _build_buildings(parent: Node3D, buildings: Array) -> void:
	if buildings.is_empty():
		return
	# Bucket by facade variant: one MultiMesh per variant per tile.
	var buckets: Dictionary = {}
	var tanks: Array = []
	for b in buildings:
		var variant := _facade_variant_for(b)
		if not buckets.has(variant):
			buckets[variant] = []
		buckets[variant].append(b)
	for variant in buckets:
		var list: Array = buckets[variant]
		var mm := MultiMesh.new()
		mm.transform_format = MultiMesh.TRANSFORM_3D
		mm.use_colors = true
		mm.mesh = _box_mesh
		mm.instance_count = list.size()
		var i := 0
		for b in list:
			var pts: Array = b["pts"]
			var min_x := 1e9
			var max_x := -1e9
			var min_z := 1e9
			var max_z := -1e9
			var cx := 0.0
			var cz := 0.0
			for p in pts:
				var px := float(p[0])
				var pz := float(p[1])
				min_x = min(min_x, px)
				max_x = max(max_x, px)
				min_z = min(min_z, pz)
				max_z = max(max_z, pz)
				cx += px
				cz += pz
			cx /= pts.size()
			cz /= pts.size()
			var w := maxf(max_x - min_x, 2.0)
			var d := maxf(max_z - min_z, 2.0)
			var h := maxf(float(b.get("h", 9.0)), 2.5)
			var ang := _longest_edge_angle(pts)
			# Box local X runs along the longest footprint edge.
			var basis := Basis(Vector3.UP, -ang).scaled(Vector3(w, h, d))
			mm.set_instance_transform(i, Transform3D(basis, Vector3(cx, h * 0.5, cz)))
			mm.set_instance_color(i, _safe_color(String(b.get("color", "#C9BFA9"))))
			if bool(b.get("tank", false)):
				tanks.append([Vector3(cx, h, cz), w, d])
			i += 1
		var mmi := MultiMeshInstance3D.new()
		mmi.multimesh = mm
		mmi.material_override = _facade_mats[variant]
		parent.add_child(mmi)
	# v2: collision for the largest buildings in this tile (see header note).
	# One StaticBody3D, one CollisionShape3D per building, all sharing the
	# unit BoxShape3D — the shape node transform carries size/rotation.
	var scored: Array = []
	for b in buildings:
		var pts: Array = b["pts"]
		var min_x := 1e9
		var max_x := -1e9
		var min_z := 1e9
		var max_z := -1e9
		var cx := 0.0
		var cz := 0.0
		for p in pts:
			var px := float(p[0])
			var pz := float(p[1])
			min_x = min(min_x, px)
			max_x = max(max_x, px)
			min_z = min(min_z, pz)
			max_z = max(max_z, pz)
			cx += px
			cz += pz
		cx /= pts.size()
		cz /= pts.size()
		var w := maxf(max_x - min_x, 2.0)
		var d := maxf(max_z - min_z, 2.0)
		var h := maxf(float(b.get("h", 9.0)), 2.5)
		scored.append({"area": w * d, "w": w, "d": d, "h": h,
			"ang": _longest_edge_angle(pts), "cx": cx, "cz": cz})
	scored.sort_custom(func(a: Dictionary, b: Dictionary) -> bool: return float(a["area"]) > float(b["area"]))
	var body := StaticBody3D.new()
	body.name = "BuildingCollision"
	parent.add_child(body)
	var n_col := 0
	for s in scored:
		if n_col >= BUILDING_COLLISION_PER_TILE:
			break
		var cs := CollisionShape3D.new()
		cs.shape = _unit_box_shape
		var basis := Basis(Vector3.UP, -float(s["ang"])).scaled(
			Vector3(float(s["w"]), float(s["h"]), float(s["d"])))
		cs.transform = Transform3D(basis,
			Vector3(float(s["cx"]), float(s["h"]) * 0.5, float(s["cz"])))
		body.add_child(cs)
		n_col += 1
	# Roof water tanks: one shared small-box MultiMesh for the whole tile.
	if not tanks.is_empty():
		var tmm := MultiMesh.new()
		tmm.transform_format = MultiMesh.TRANSFORM_3D
		tmm.mesh = _box_mesh
		tmm.instance_count = tanks.size()
		var i := 0
		for t in tanks:
			var pos: Vector3 = t[0]
			var tw := minf(float(t[1]) * 0.22, 1.6)
			var td := minf(float(t[2]) * 0.22, 1.6)
			var basis := Basis().scaled(Vector3(tw, 1.1, td))
			tmm.set_instance_transform(i, Transform3D(basis,
				Vector3(pos.x + tw * 0.5, pos.y + 0.55, pos.z + td * 0.5)))
			i += 1
		var tmmi := MultiMeshInstance3D.new()
		tmmi.multimesh = tmm
		tmmi.material_override = _tank_mat
		parent.add_child(tmmi)


func _ribbon_mesh(items: Array, y: float, mat: Material, width_key: String = "width",
		uv_repeat: float = 8.0) -> MeshInstance3D:
	var verts := PackedVector3Array()
	var normals := PackedVector3Array()
	var uvs := PackedVector2Array()
	var indices := PackedInt32Array()
	var vi := 0
	for item in items:
		var pts: Array = item["pts"]
		if pts.size() < 2:
			continue
		var half := float(item.get(width_key, 5.0)) * 0.5
		var dist := 0.0
		for s in range(pts.size() - 1):
			var ax := float(pts[s][0])
			var az := float(pts[s][1])
			var bx := float(pts[s + 1][0])
			var bz := float(pts[s + 1][1])
			var dx := bx - ax
			var dz := bz - az
			var seg_len := sqrt(dx * dx + dz * dz)
			if seg_len < 0.01:
				continue
			var nx := -dz / seg_len
			var nz := dx / seg_len
			verts.append(Vector3(ax + nx * half, y, az + nz * half))
			verts.append(Vector3(ax - nx * half, y, az - nz * half))
			verts.append(Vector3(bx + nx * half, y, bz + nz * half))
			verts.append(Vector3(bx - nx * half, y, bz - nz * half))
			for k in range(4):
				normals.append(Vector3.UP)
			var u0 := dist / uv_repeat
			var u1 := (dist + seg_len) / uv_repeat
			uvs.append(Vector2(u0, 0))
			uvs.append(Vector2(u0, 1))
			uvs.append(Vector2(u1, 0))
			uvs.append(Vector2(u1, 1))
			indices.append(vi)
			indices.append(vi + 1)
			indices.append(vi + 2)
			indices.append(vi + 2)
			indices.append(vi + 1)
			indices.append(vi + 3)
			vi += 4
			dist += seg_len
	if verts.is_empty():
		return null
	var arrays: Array = []
	arrays.resize(Mesh.ARRAY_MAX)
	arrays[Mesh.ARRAY_VERTEX] = verts
	arrays[Mesh.ARRAY_NORMAL] = normals
	arrays[Mesh.ARRAY_TEX_UV] = uvs
	arrays[Mesh.ARRAY_INDEX] = indices
	var mesh := ArrayMesh.new()
	mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays)
	var mi := MeshInstance3D.new()
	mi.mesh = mesh
	mi.material_override = mat
	return mi


func _build_ribbons(parent: Node3D, roads: Array, with_sidewalk: bool) -> void:
	if roads.is_empty():
		return
	if with_sidewalk:
		# Wider, lighter ribbon underneath = pavement / shoulder.
		var wide: Array = []
		for r in roads:
			var c: Dictionary = r.duplicate()
			c["width"] = float(r.get("width", 5.0)) + 2.0
			wide.append(c)
		var sw := _ribbon_mesh(wide, 0.02, _sidewalk_mat)
		if sw != null:
			parent.add_child(sw)
	var mi := _ribbon_mesh(roads, 0.06, _asphalt_mat)
	if mi != null:
		parent.add_child(mi)


func _poly_mesh(polys: Array, y: float, mat: Material) -> MeshInstance3D:
	var verts := PackedVector3Array()
	var normals := PackedVector3Array()
	var uvs := PackedVector2Array()
	var indices := PackedInt32Array()
	var vi := 0
	for poly in polys:
		var pts: Array = poly["pts"]
		if pts.size() < 3:
			continue
		var flat := PackedVector2Array()
		for p in pts:
			flat.append(Vector2(float(p[0]), float(p[1])))
		var tris := Geometry2D.triangulate_polygon(flat)
		if tris.is_empty():
			continue
		for p in pts:
			verts.append(Vector3(float(p[0]), y, float(p[1])))
			normals.append(Vector3.UP)
			uvs.append(Vector2(float(p[0]) * 0.08, float(p[1]) * 0.08))
		for t in tris:
			indices.append(vi + t)
		vi += pts.size()
	if verts.is_empty():
		return null
	var arrays: Array = []
	arrays.resize(Mesh.ARRAY_MAX)
	arrays[Mesh.ARRAY_VERTEX] = verts
	arrays[Mesh.ARRAY_NORMAL] = normals
	arrays[Mesh.ARRAY_TEX_UV] = uvs
	arrays[Mesh.ARRAY_INDEX] = indices
	var mesh := ArrayMesh.new()
	mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays)
	var mi := MeshInstance3D.new()
	mi.mesh = mesh
	mi.material_override = mat
	return mi


func _build_water(parent: Node3D, water: Array) -> void:
	var polys: Array = []
	var ribbons: Array = []
	for w in water:
		if bool(w.get("ribbon", false)):
			ribbons.append(w)
		else:
			polys.append(w)
	var mi := _poly_mesh(polys, 0.04, _water_mat)
	if mi != null:
		parent.add_child(mi)
	var rm := _ribbon_mesh(ribbons, 0.04, _water_mat)
	if rm != null:
		parent.add_child(rm)


func _build_green(parent: Node3D, green: Array) -> void:
	var mi := _poly_mesh(green, 0.03, _grass_mat)
	if mi != null:
		parent.add_child(mi)


func _build_rail(parent: Node3D, rail: Array) -> void:
	var normal: Array = []
	var metro: Array = []
	for r in rail:
		if String(r.get("kind", "rail")) == "metro":
			metro.append(r)
		else:
			normal.append(r)
	var mi := _ribbon_mesh(normal, 0.07, _rail_mat)
	if mi != null:
		parent.add_child(mi)
	var mm := _ribbon_mesh(metro, 0.08, _metro_mat)
	if mm != null:
		parent.add_child(mm)


# ------------------------------------------------------------------ landmarks
func _build_landmarks(parent: Node3D, landmarks: Array) -> void:
	for lm in landmarks:
		var name := String(lm.get("name", ""))
		var bn := String(lm.get("name_bn", ""))
		var label := bn if bn != "" else name
		var pos := Vector3(float(lm.get("x", 0.0)), 0.0, float(lm.get("z", 0.0)))
		var low := name.to_lower()
		var holder := Node3D.new()
		holder.name = "Landmark_" + name.replace(" ", "_")
		holder.position = pos
		parent.add_child(holder)
		if "ahsan" in low or "আহসান" in low:
			# Pink palace on the Buriganga bank: wide pink block + dome.
			_box(holder, Vector3(46, 12, 18), Vector3(0, 6, 0), _landmark_mat("#D96C8A"))
			_box(holder, Vector3(20, 8, 14), Vector3(0, 16, 0), _landmark_mat("#E88AA5"))
			var dome := MeshInstance3D.new()
			var sm := SphereMesh.new()
			sm.radius = 5.0
			sm.height = 10.0
			dome.mesh = sm
			dome.material_override = _landmark_mat("#F2E6C9")
			dome.position = Vector3(0, 20, 0)
			holder.add_child(dome)
			_label(holder, label, Vector3(0, 30, 0))
		elif "kamalapur" in low or "কমলাপুর" in low:
			# Station: long hall + pointed shell roof (two sloped boxes).
			_box(holder, Vector3(90, 10, 26), Vector3(0, 5, 0), _landmark_mat("#C9BFA9"))
			_box(holder, Vector3(92, 1.5, 14), Vector3(0, 12, -5), _landmark_mat("#8A2E2E"), 0.45)
			_box(holder, Vector3(92, 1.5, 14), Vector3(0, 12, 5), _landmark_mat("#8A2E2E"), -0.45)
			_label(holder, label, Vector3(0, 22, 0))
		elif "sangsad" in low or "parliament" in low or "সংসদ" in low:
			# Jatiya Sangsad Bhaban: massive concrete block + lake edge.
			_box(holder, Vector3(70, 26, 50), Vector3(0, 13, 0), _landmark_mat("#B9BDC0"))
			_box(holder, Vector3(30, 34, 30), Vector3(0, 17, 0), _landmark_mat("#A8A094"))
			_label(holder, label, Vector3(0, 44, 0))
		elif "hatirjheel" in low or "হাতিরঝিল" in low:
			# Lake overlook: viewing deck + sign (the water is OSM geometry).
			_box(holder, Vector3(24, 1.5, 10), Vector3(0, 1, 0), _landmark_mat("#8A9BA8"))
			_box(holder, Vector3(2, 6, 2), Vector3(-10, 4, 0), _landmark_mat("#5E7D5A"))
			_box(holder, Vector3(2, 6, 2), Vector3(10, 4, 0), _landmark_mat("#5E7D5A"))
			_label(holder, label, Vector3(0, 14, 0))
		elif "sadarghat" in low or "সদরঘাট" in low:
			# River terminal: long shed + pontoons.
			_box(holder, Vector3(70, 8, 20), Vector3(0, 4, 0), _landmark_mat("#7A8A94"))
			_box(holder, Vector3(60, 2, 26), Vector3(0, 1, 14), _landmark_mat("#4A3A28"))
			_label(holder, label, Vector3(0, 16, 0))
		elif "bashundhara" in low or "jamuna" in low or "বসুন্ধরা" in low or "যমুনা" in low:
			# Big mall: glass-blue tower block + podium.
			_box(holder, Vector3(80, 14, 60), Vector3(0, 7, 0), _landmark_mat("#8A9BA8"))
			_box(holder, Vector3(50, 40, 40), Vector3(0, 34, 0), _landmark_mat("#4A6E8A"))
			_box(holder, Vector3(56, 3, 46), Vector3(0, 55, 0), _landmark_mat("#C9BFA9"))
			_label(holder, label, Vector3(0, 64, 0))
		elif "curzon" in low or "কার্জন" in low:
			# Red-brick hall with arched front.
			_box(holder, Vector3(56, 12, 18), Vector3(0, 6, 0), _landmark_mat("#A63A2E"))
			_box(holder, Vector3(20, 16, 16), Vector3(0, 8, 0), _landmark_mat("#8A2E2E"))
			_label(holder, label, Vector3(0, 24, 0))
		elif "lalbagh" in low or "লালবাগ" in low:
			# Fort: walled square + corner towers.
			_box(holder, Vector3(60, 6, 60), Vector3(0, 3, 0), _landmark_mat("#9E4A38"))
			for sx in [-28, 28]:
				for sz in [-28, 28]:
					_box(holder, Vector3(8, 14, 8), Vector3(sx, 7, sz), _landmark_mat("#7A3A28"))
			_label(holder, label, Vector3(0, 22, 0))
		elif "market" in low or "bazar" in low or "bazaar" in low or "gausia" in low or "গাউছিয়া" in low or "বাজার" in low or "মার্কেট" in low:
			# Market shed: big flat roof on posts + sign (New Market,
			# Gausia, Karwan Bazar ...). The shop fronts + crowd below
			# are real OSM buildings; the shed just marks the place.
			for sx in [-13, 13]:
				for sz in [-8, 8]:
					_box(holder, Vector3(1.5, 6, 1.5), Vector3(sx, 3, sz), _landmark_mat("#6E6258"))
			_box(holder, Vector3(30, 1.2, 20), Vector3(0, 6.6, 0), _landmark_mat("#C9A227"))
			_label(holder, label, Vector3(0, 12, 0))
		else:
			# Generic landmark: plinth + sign.
			_box(holder, Vector3(14, 3, 14), Vector3(0, 1.5, 0), _landmark_mat("#C9BFA9"))
			_label(holder, label, Vector3(0, 12, 0))
