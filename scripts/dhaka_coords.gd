class_name DhakaCoords
extends RefCounted
## Dhaka lat/lon <-> Godot XZ conversion. Origin = 23.81 N, 90.41 E (central Dhaka).
## 1 unit = 1 metre. X = east, -Z = north (Godot forward is -Z).
## NOTE: the map subagent must use these SAME constants in map_loader.gd.
const ORIGIN_LAT := 23.81
const ORIGIN_LON := 90.41
const M_PER_DEG_LAT := 110994.0
const M_PER_DEG_LON := 101751.0  # 111320 * cos(23.81deg)

static func latlon_to_xz(lat: float, lon: float) -> Vector2:
	return Vector2((lon - ORIGIN_LON) * M_PER_DEG_LON, -(lat - ORIGIN_LAT) * M_PER_DEG_LAT)

static func latlon_to_vec3(lat: float, lon: float, y: float = 0.0) -> Vector3:
	var xz := latlon_to_xz(lat, lon)
	return Vector3(xz.x, y, xz.y)

static func xz_to_latlon(pos: Vector3) -> Vector2:
	return Vector2(ORIGIN_LAT - pos.z / M_PER_DEG_LAT, ORIGIN_LON + pos.x / M_PER_DEG_LON)
