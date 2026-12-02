#!/usr/bin/env python3
"""
generate_map.py — Convert extracted Dhaka GeoJSON into Godot-ready tiles.

Input : data/extracted/*.geojson (lon/lat, from extract_dhaka.py)
Output: data/tiles/tile_X_Y.json + data/tiles/index.json

Projection (equirectangular, origin Dhaka centre lat 23.81 lon 90.41):
  x = (lon - 90.41) * 102000          (east, metres)
  z = -(lat - 23.81) * 110540         (Godot: -Z is north, metres)
Tiles are ~2 km x 2 km. Tile X grows east, Y grows south (z grows).

Per building the tile stores:
  pts    footprint points [[x, z], ...] (local metres, 1 decimal)
  h      height in metres
  color  hex facade tint (from OSM building:colour, else by type)
  type   OSM building value
  roof   roof:shape
  shop   true when ground floor is a shop front (commercial/market tile)
  tank   true when a roof water tank is drawn (deterministic ~35%)
  name / name_bn when present

Roads store polylines + width by class (lanes tag wins when present).
Water / green store polygons. Rail stores polylines + kind (metro vs rail).
Crowd zones per tile: density 0..1 + zone label, from markets / transport
/ university / commercial / park / residential presence in the tile.

Quality note (Rafi: 1-2 GB game is OK, best quality first): footprints are
kept at 0.5 m simplify tolerance from the extractor, coordinates are kept
at 0.1 m precision, and NO tile is dropped for size — the whole Dhaka bbox
is tiled. Streaming/LOD in map_loader.gd keeps runtime memory bounded.
"""
import argparse
import hashlib
import json
import math
import os
import sys
import time

import ijson

# ---------------------------------------------------------------- config
ORIGIN_LAT, ORIGIN_LON = 23.81, 90.41
M_PER_DEG_LAT = 110540.0
M_PER_DEG_LON = 102000.0
BBOX = {"lat_min": 23.68, "lat_max": 23.92, "lon_min": 90.33, "lon_max": 90.50}
TILE_M = 2000.0
# Tiles are only created inside the Dhaka bbox plus ONE tile of margin.
# (Roads/rivers run past the bbox edge; without this clamp their far
# points spawn empty fringe tiles kilometres outside the city.)
import math as _math
_TX_MIN = _math.floor((BBOX["lon_min"] - ORIGIN_LON) * M_PER_DEG_LON / TILE_M) - 1
_TX_MAX = _math.floor((BBOX["lon_max"] - ORIGIN_LON) * M_PER_DEG_LON / TILE_M) + 1
_TY_MIN = _math.floor(-(BBOX["lat_max"] - ORIGIN_LAT) * M_PER_DEG_LAT / TILE_M) - 1
_TY_MAX = _math.floor(-(BBOX["lat_min"] - ORIGIN_LAT) * M_PER_DEG_LAT / TILE_M) + 1
MAX_BUILDINGS_PER_TILE = 12000  # honest cap: only the densest Old Dhaka
# tiles exceed it; the smallest footprints are dropped, counted in stdout.


def tile_allowed(tx, ty):
    return _TX_MIN <= tx <= _TX_MAX and _TY_MIN <= ty <= _TY_MAX


def shoelace_area_m2(pts):
    a = 0.0
    for i in range(len(pts)):
        x1, z1 = pts[i]
        x2, z2 = pts[(i + 1) % len(pts)]
        a += x1 * z2 - x2 * z1
    return abs(a) * 0.5

# Road width (metres) by OSM highway class. lanes tag overrides: lanes*3.2.
ROAD_WIDTH = {
    "motorway": 14.0, "motorway_link": 7.0, "trunk": 12.0, "trunk_link": 7.0,
    "primary": 10.0, "primary_link": 7.0, "secondary": 8.0, "secondary_link": 6.0,
    "tertiary": 7.0, "tertiary_link": 5.0, "unclassified": 6.0,
    "residential": 5.0, "living_street": 5.0, "service": 4.0,
    "pedestrian": 6.0, "footway": 2.0, "path": 1.5, "cycleway": 2.0,
    "steps": 2.0, "track": 3.0, "road": 5.0, "corridor": 2.0,
    "busway": 7.0, "construction": 5.0,
}
RAIL_WIDTH = {"rail": 3.0, "subway": 4.0, "light_rail": 3.5, "tram": 3.0,
              "monorail": 3.0, "narrow_gauge": 2.5}

# Facade palette (hex). OSM building:colour wins when it parses; otherwise
# the type below is used, with a deterministic per-building shade shift.
NAMED_COLOURS = {
    "white": "#E8E4DA", "grey": "#8A8D90", "gray": "#8A8D90",
    "red": "#A63A2E", "brick": "#9E4A38", "brown": "#7A5A44",
    "yellow": "#D9B44A", "beige": "#CDBFA3", "cream": "#E3D6B8",
    "green": "#5E7D5A", "blue": "#4A6E8A", "pink": "#C98A8A",
    "orange": "#C97A3A", "black": "#3A3A3A", "silver": "#B9BDC0",
}
TYPE_COLOURS = {
    "residential": ["#C9BFA9", "#B7A98C", "#D8CDB4", "#A8A094", "#C4B49A"],
    "apartments": ["#C9BFA9", "#B7A98C", "#D8CDB4", "#C4B49A", "#B0A284"],
    "house": ["#C9BFA9", "#B7A98C", "#D8CDB4"],
    "commercial": ["#8A9BA8", "#A8B0B8", "#7A8A94", "#C9BFA9", "#9AA5A0"],
    "retail": ["#C9A227", "#B08D57", "#8A9BA8", "#C98A8A"],
    "office": ["#7A8A94", "#8A9BA8", "#6E7F88"],
    "industrial": ["#8A8D90", "#7A7D80", "#9AA0A3"],
    "warehouse": ["#8A8D90", "#7A7D80"],
    "school": ["#D9B44A", "#C9BFA9", "#E3D6B8"],
    "university": ["#A63A2E", "#C9BFA9", "#8A2E2E"],
    "hospital": ["#E8E4DA", "#C9D6DE", "#FFFFFF"],
    "hotel": ["#C9BFA9", "#8A9BA8", "#D9B44A"],
    "mosque": ["#5E7D5A", "#E8E4DA", "#3E6B4F"],
    "church": ["#E8E4DA", "#C9BFA9"],
    "temple": ["#A63A2E", "#D9B44A"],
    "train_station": ["#8A2E2E", "#7A7D80"],
    "default": ["#C9BFA9", "#B7A98C", "#D8CDB4", "#A8A094", "#8A8D90"],
}


def stable_hash(*parts):
    h = hashlib.md5("|".join(str(p) for p in parts).encode("utf-8")).hexdigest()
    return int(h[:8], 16)


def shade(hexcol, factor):
    """Lighten (>1) or darken (<1) a #RRGGBB colour."""
    r = int(hexcol[1:3], 16); g = int(hexcol[3:5], 16); b = int(hexcol[5:7], 16)
    r = max(0, min(255, int(r * factor)))
    g = max(0, min(255, int(g * factor)))
    b = max(0, min(255, int(b * factor)))
    return "#%02X%02X%02X" % (r, g, b)


def parse_colour(raw, btype, seed):
    if raw:
        s = raw.strip().lower()
        if s.startswith("#") and len(s) in (4, 7):
            try:
                if len(s) == 4:
                    s = "#" + "".join(c * 2 for c in s[1:])
                int(s[1:], 16)
                return s.upper()
            except ValueError:
                pass
        if s in NAMED_COLOURS:
            return NAMED_COLOURS[s]
    palette = TYPE_COLOURS.get(btype, TYPE_COLOURS["default"])
    base = palette[seed % len(palette)]
    return shade(base, 0.92 + (seed % 17) / 100.0)  # +-8% deterministic shade


def building_height(props, area_m2, seed):
    h = props.get("height_m")
    if h and 2.0 <= h <= 200.0:
        return round(float(h), 1)
    levels = props.get("levels")
    if levels and 1 <= levels <= 60:
        return round(levels * 3.0, 1)
    # No tag: floors by footprint area (Dhaka reality: big plots go higher).
    if area_m2 >= 600:
        floors = 5 + (seed % 4)          # 5-8 floors
    elif area_m2 >= 250:
        floors = 3 + (seed % 3)          # 3-5 floors
    elif area_m2 >= 100:
        floors = 2 + (seed % 2)          # 2-3 floors
    else:
        floors = 1 + (seed % 2)          # 1-2 floors
    return round(floors * 3.0, 1)


def lonlat_to_xz(lon, lat):
    return ((lon - ORIGIN_LON) * M_PER_DEG_LON, -(lat - ORIGIN_LAT) * M_PER_DEG_LAT)


def _is_famous_place(name):
    """Places that get a hand-made landmark mesh + Bengali sign in-game,
    even when their OSM kind is market/transport, not landmark.
    OSM names both Latin and Bengali script (malls are mapped in Bengali)."""
    low = (name or "").lower()
    return any(s in low for s in (
        "new market", "gausia", "bashundhara city", "jamuna future park",
        "karwan bazar", "karwanbazar", "sadarghat", "ahsan manzil",
        "curzon hall", "jatiya sangsad", "national parliament",
        "kamalapur", "hatirjheel", "hatir jheel", "lalbagh",
        "chawkbazar", "bongobazar", "bangabazar",
        "নিউ মার্কেট", "গাউছিয়া", "বসুন্ধরা সিটি", "যমুনা ফিউচার পার্ক",
        "কারওয়ান বাজার", "সদরঘাট", "আহসান মঞ্জিল", "কার্জন হল",
        "জাতীয় সংসদ ভবন", "কমলাপুর", "হাতিরঝিল", "লালবাগ",
    ))


def _is_big_market(props):
    """A famous market / mall / marketplace (crowd 0.9). A neighbourhood
    kacha bazar is busy but local (crowd 0.6)."""
    if props.get("shop") == "mall" or props.get("amenity") == "marketplace":
        return True
    name = (props.get("name") or "").lower()
    return any(s in name for s in (
        "new market", "gausia", "bashundhara city", "jamuna future park",
        "karwan bazar", "karwanbazar", "chawkbazar", "chawk bazar",
        "bongobazar", "bangabazar", "mouchak", "sadarghat", "islampur",
        "baitul mukarram", "chandni chawk", "super market",
        "shopping mall", "shopping complex", "city market",
        "নিউ মার্কেট", "গাউছিয়া", "বসুন্ধরা সিটি", "যমুনা ফিউচার পার্ক",
        "কারওয়ান বাজার", "সদরঘাট", "বাইতুল মুকাররম",
    ))


def tile_index_for(x, z):
    return (int(math.floor(x / TILE_M)), int(math.floor(z / TILE_M)))


def tile_key(tx, ty):
    return f"{tx}_{ty}"


def clip_polyline_to_tile(pts, tx, ty):
    """Keep points inside (or near) the tile; drop segments fully outside.
    Simple point filter + keep one point of margin so ribbons don't gap at
    tile borders (neighbouring tile draws its own half)."""
    x0, x1 = tx * TILE_M - 60, (tx + 1) * TILE_M + 60
    z0, z1 = ty * TILE_M - 60, (ty + 1) * TILE_M + 60
    return [[x, z] for x, z in pts if x0 <= x <= x1 and z0 <= z <= z1]


class Tile:
    def __init__(self, tx, ty):
        self.tx, self.ty = tx, ty
        self.buildings = []
        self.roads = []
        self.water = []
        self.green = []
        self.rail = []
        self.places = []
        self.landmarks = []
        self.has_market = False
        self.has_big_market = False   # famous market / mall / marketplace
        self.has_local_market = False  # neighbourhood kacha bazar
        self.has_transport = False
        self.has_university = False
        self.has_commercial = False
        self.has_park = False
        self.has_residential = False

    def crowd(self):
        """density 0..1 + zone label. The famous markets / transport hubs
        are the busiest places in Dhaka; a neighbourhood kacha bazar is
        busy but not New-Market busy; residential lanes are quiet."""
        if self.has_big_market or self.has_transport:
            return 0.9, "market_transport"
        if self.has_university:
            return 0.85, "university"
        if self.has_commercial:
            return 0.7, "commercial"
        if self.has_local_market:
            return 0.6, "local_market"
        if self.has_park:
            return 0.5, "park"
        if self.has_residential:
            return 0.25, "residential"
        return 0.35, "mixed"

    def to_dict(self):
        density, zone = self.crowd()
        return {
            "tile": tile_key(self.tx, self.ty),
            "tx": self.tx, "ty": self.ty,
            "bounds_m": {"x_min": self.tx * TILE_M, "x_max": (self.tx + 1) * TILE_M,
                         "z_min": self.ty * TILE_M, "z_max": (self.ty + 1) * TILE_M},
            "counts": {"buildings": len(self.buildings), "roads": len(self.roads),
                       "water": len(self.water), "green": len(self.green),
                       "rail": len(self.rail), "places": len(self.places)},
            "crowd": {"density": density, "zone": zone,
                      "rush_hour_mult": 1.3 if zone in ("market_transport", "commercial", "local_market") else 1.1,
                      "night_mult": 0.15 if zone in ("market_transport", "commercial") else 0.3},
            "buildings": self.buildings,
            "roads": self.roads,
            "water": self.water,
            "green": self.green,
            "rail": self.rail,
            "places": self.places,
            "landmarks": self.landmarks,
        }


def stream_features(path):
    with open(path, "rb") as f:
        yield from ijson.items(f, "features.item", use_float=True)


def main():
    ap = argparse.ArgumentParser()
    ap.add_argument("--extracted", default=os.path.expanduser(
        "~/workspace/dhaka-open-world/data/extracted"))
    ap.add_argument("--out", default=os.path.expanduser(
        "~/workspace/dhaka-open-world/data/tiles"))
    args = ap.parse_args()
    t0 = time.time()
    os.makedirs(args.out, exist_ok=True)

    tiles = {}

    def get_tile(x, z):
        tx, ty = tile_index_for(x, z)
        if not tile_allowed(tx, ty):
            return None
        key = tile_key(tx, ty)
        if key not in tiles:
            tiles[key] = Tile(tx, ty)
        return tiles[key]

    def get_tile_by_key(tx, ty):
        if not tile_allowed(tx, ty):
            return None
        key = tile_key(tx, ty)
        if key not in tiles:
            tiles[key] = Tile(tx, ty)
        return tiles[key]

    # -- buildings -----------------------------------------------------
    n_b = 0
    for feat in stream_features(os.path.join(args.extracted, "buildings.geojson")):
        ring = feat["geometry"]["coordinates"][0]
        pts = [lonlat_to_xz(lon, lat) for lon, lat in ring]
        if len(pts) < 4:
            continue
        cx = sum(p[0] for p in pts) / len(pts)
        cz = sum(p[1] for p in pts) / len(pts)
        props = feat["properties"]
        seed = stable_hash(props.get("osm_id"), cx, cz)
        tile = get_tile(cx, cz)
        if tile is None:
            continue
        btype = props.get("building", "yes")
        rec = {
            "pts": [[round(x, 1), round(z, 1)] for x, z in pts],
            "h": building_height(props, props.get("area_m2", 100), seed),
            "color": parse_colour(props.get("colour", ""), btype, seed),
            "type": btype,
            "roof": props.get("roof_shape", ""),
            "shop": False,  # decided after crowd zones are known
            "tank": (seed % 100) < 35,
        }
        if props.get("name"):
            rec["name"] = props["name"]
            rec["name_bn"] = props.get("name_bn", "")
        tile.buildings.append(rec)
        n_b += 1
    print(f"buildings tiled: {n_b}")

    # -- roads (full network, clipped per tile) -----------------------
    n_r = 0
    for feat in stream_features(os.path.join(args.extracted, "roads.geojson")):
        pts = [lonlat_to_xz(lon, lat) for lon, lat in feat["geometry"]["coordinates"]]
        if len(pts) < 2:
            continue
        props = feat["properties"]
        hw = props.get("highway", "road")
        width = ROAD_WIDTH.get(hw, 5.0)
        if props.get("lanes"):
            width = max(2.0, min(24.0, props["lanes"] * 3.2))
        # A road can cross many tiles: assign each tile the clipped part.
        seen_tiles = set()
        for x, z in pts:
            tx, ty = tile_index_for(x, z)
            key = tile_key(tx, ty)
            if key in seen_tiles:
                continue
            seen_tiles.add(key)
            clipped = clip_polyline_to_tile(pts, tx, ty)
            if len(clipped) < 2:
                continue
            tile = get_tile_by_key(tx, ty)
            if tile is None:
                continue
            tile.roads.append({
                "pts": [[round(a, 1), round(b, 1)] for a, b in clipped],
                "width": round(width, 1), "cls": hw,
                "name": props.get("name", ""),
                "oneway": bool(props.get("oneway")),
            })
            n_r += 1
    print(f"road segments tiled: {n_r}")

    # -- water polygons + lines --------------------------------------
    n_w = 0
    for feat in stream_features(os.path.join(args.extracted, "water.geojson")):
        props = feat["properties"]
        geom = feat["geometry"]
        if geom["type"] == "Polygon":
            rings = geom["coordinates"]
            pts = [lonlat_to_xz(lon, lat) for lon, lat in rings[0]]
            if len(pts) < 4:
                continue
            cx = sum(p[0] for p in pts) / len(pts)
            cz = sum(p[1] for p in pts) / len(pts)
            tile = get_tile(cx, cz)
            if tile is None:
                continue
            tile.water.append({
                "pts": [[round(x, 1), round(z, 1)] for x, z in pts],
                "name": props.get("name", ""),
            })
            n_w += 1
        else:  # LineString river/canal: ribbon like a road, wider
            pts = [lonlat_to_xz(lon, lat) for lon, lat in geom["coordinates"]]
            if len(pts) < 2:
                continue
            width = props.get("width_m", 8.0)
            seen_tiles = set()
            for x, z in pts:
                tx, ty = tile_index_for(x, z)
                key = tile_key(tx, ty)
                if key in seen_tiles:
                    continue
                seen_tiles.add(key)
                clipped = clip_polyline_to_tile(pts, tx, ty)
                if len(clipped) < 2:
                    continue
                tile = get_tile_by_key(tx, ty)
                if tile is None:
                    continue
                tile.water.append({
                    "pts": [[round(a, 1), round(b, 1)] for a, b in clipped],
                    "ribbon": True, "width": round(width, 1),
                    "name": props.get("name", ""),
                })
                n_w += 1
    print(f"water features tiled: {n_w}")

    # -- green --------------------------------------------------------
    n_g = 0
    for feat in stream_features(os.path.join(args.extracted, "green.geojson")):
        rings = feat["geometry"]["coordinates"]
        pts = [lonlat_to_xz(lon, lat) for lon, lat in rings[0]]
        if len(pts) < 4:
            continue
        cx = sum(p[0] for p in pts) / len(pts)
        cz = sum(p[1] for p in pts) / len(pts)
        tile = get_tile(cx, cz)
        if tile is None:
            continue
        tile.has_park = True
        tile.green.append({
            "pts": [[round(x, 1), round(z, 1)] for x, z in pts],
            "name": feat["properties"].get("name", ""),
            "kind": feat["properties"].get("kind", ""),
        })
        n_g += 1
    print(f"green polys tiled: {n_g}")

    # -- landuse (crowd zones) ---------------------------------------
    for feat in stream_features(os.path.join(args.extracted, "landuse.geojson")):
        rings = feat["geometry"]["coordinates"]
        pts = [lonlat_to_xz(lon, lat) for lon, lat in rings[0]]
        if len(pts) < 4:
            continue
        cx = sum(p[0] for p in pts) / len(pts)
        cz = sum(p[1] for p in pts) / len(pts)
        tile = get_tile(cx, cz)
        if tile is None:
            continue
        lu = feat["properties"].get("landuse", "")
        if lu in ("commercial", "retail"):
            tile.has_commercial = True
        elif lu == "residential":
            tile.has_residential = True
        elif lu in ("university", "college"):
            tile.has_university = True

    # -- rail ---------------------------------------------------------
    rail_routes = []
    routes_path = os.path.join(args.extracted, "rail_routes.json")
    if os.path.exists(routes_path):
        with open(routes_path, encoding="utf-8") as f:
            rail_routes = json.load(f)
    metro_way_ids = set()
    for route in rail_routes:
        if route.get("route") in ("subway", "light_rail", "monorail"):
            metro_way_ids.update(route.get("member_way_ids", []))
    n_rail = 0
    for feat in stream_features(os.path.join(args.extracted, "rail.geojson")):
        pts = [lonlat_to_xz(lon, lat) for lon, lat in feat["geometry"]["coordinates"]]
        if len(pts) < 2:
            continue
        props = feat["properties"]
        is_metro = (props.get("railway") in ("subway", "light_rail", "monorail")
                    or props.get("osm_id") in metro_way_ids
                    or "mrt" in (props.get("name", "") + props.get("ref", "")).lower())
        width = RAIL_WIDTH.get(props.get("railway", "rail"), 3.0)
        seen_tiles = set()
        for x, z in pts:
            tx, ty = tile_index_for(x, z)
            key = tile_key(tx, ty)
            if key in seen_tiles:
                continue
            seen_tiles.add(key)
            clipped = clip_polyline_to_tile(pts, tx, ty)
            if len(clipped) < 2:
                continue
            tile = get_tile_by_key(tx, ty)
            if tile is None:
                continue
            tile.rail.append({
                "pts": [[round(a, 1), round(b, 1)] for a, b in clipped],
                "width": width, "kind": "metro" if is_metro else "rail",
                "name": props.get("name", "") or props.get("ref", ""),
            })
            n_rail += 1
    print(f"rail segments tiled: {n_rail} (metro ways: {len(metro_way_ids)})")

    # -- places (markets / landmarks / stations / universities) ------
    n_p = 0
    for feat in stream_features(os.path.join(args.extracted, "places.geojson")):
        lon, lat = feat["geometry"]["coordinates"]
        x, z = lonlat_to_xz(lon, lat)
        tile = get_tile(x, z)
        if tile is None:
            continue
        props = feat["properties"]
        kind = props.get("kind", "")
        rec = {"x": round(x, 1), "z": round(z, 1), "name": props.get("name", ""),
               "name_bn": props.get("name_bn", ""), "kind": kind,
               "source": props.get("source", "")}
        tile.places.append(rec)
        if kind == "market":
            tile.has_market = True
            if _is_big_market(props):
                tile.has_big_market = True
            else:
                tile.has_local_market = True
        elif kind == "transport":
            tile.has_transport = True
        elif kind == "university":
            tile.has_university = True
        if kind == "landmark" or _is_famous_place(props.get("name", "")):
            tile.landmarks.append(rec)
        n_p += 1
    print(f"places tiled: {n_p}")

    # -- per-tile building cap: keep the largest footprints --------
    n_capped = 0
    for tile in tiles.values():
        if len(tile.buildings) > MAX_BUILDINGS_PER_TILE:
            tile.buildings.sort(key=lambda b: shoelace_area_m2(b["pts"]),
                                reverse=True)
            n_capped += len(tile.buildings) - MAX_BUILDINGS_PER_TILE
            tile.buildings = tile.buildings[:MAX_BUILDINGS_PER_TILE]
    print(f"buildings capped per tile (smallest dropped): {n_capped}")

    # -- shop fronts: retail/commercial buildings, plus a minority of
    # buildings in busy market/commercial tiles (not 60% of everything).
    n_shop = 0
    for tile in tiles.values():
        density, zone = tile.crowd()
        for b in tile.buildings:
            if b["type"] in ("retail", "commercial"):
                b["shop"] = True
                n_shop += 1
            elif zone in ("market_transport", "commercial") \
                    and (stable_hash(b["pts"][0]) % 100) < 25:
                b["shop"] = True
                n_shop += 1
    print(f"shop-front buildings: {n_shop}")

    # -- write tiles --------------------------------------------------
    total_bytes = 0
    index = {"origin": {"lat": ORIGIN_LAT, "lon": ORIGIN_LON},
             "tile_m": TILE_M,
             "bbox": BBOX,
             "tiles": []}
    for key in sorted(tiles):
        tile = tiles[key]
        data = tile.to_dict()
        path = os.path.join(args.out, f"tile_{key}.json")
        with open(path, "w", encoding="utf-8") as f:
            json.dump(data, f, ensure_ascii=False, separators=(",", ":"))
        size = os.path.getsize(path)
        total_bytes += size
        index["tiles"].append({
            "tile": key, "tx": tile.tx, "ty": tile.ty,
            "bounds_m": data["bounds_m"], "counts": data["counts"],
            "crowd": data["crowd"], "bytes": size,
        })
    with open(os.path.join(args.out, "index.json"), "w", encoding="utf-8") as f:
        json.dump(index, f, ensure_ascii=False, indent=1)

    print(f"tiles written: {len(tiles)}  total {total_bytes/1e6:.1f} MB  "
          f"in {time.time()-t0:.1f}s")
    print(f"index: {os.path.join(args.out, 'index.json')}")
    return 0


if __name__ == "__main__":
    sys.exit(main())
