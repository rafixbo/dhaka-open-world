#!/usr/bin/env python3
"""
extract_dhaka.py — Clip Dhaka from a Bangladesh OSM PBF and extract map layers.

Input : Bangladesh OSM PBF (Geofabrik, ~200-300 MB)
Output: data/extracted/*.geojson (lon/lat, WGS84) + data/dhaka_stats.json

Layers extracted (Dhaka bbox lat 23.68-23.92, lon 90.33-90.50):
  buildings  - footprint polygons (ways + multipolygon relations via area())
  roads      - highway ways (FULL network, no simplification)
  water      - natural=water / waterway=riverbank polygons + river/canal lines
  green      - parks, grass, meadow, wood
  landuse    - commercial / retail / residential / industrial / university
  rail       - railway ways + route relations (incl. MRT-6 metro line)
  places     - markets, landmarks, stations (nodes/ways/areas by name + tags)

Memory: streaming via pyosmium with a disk-backed sparse node-location
index (idx='sparse_file_array'), so the ~1 GB-free VM survives a full
country PBF. Areas (multipolygons + closed ways) are assembled by osmium,
which scans the file twice internally.

Buildings < 30 m^2 are dropped (honest simplification, counted in stats).
Footprints are simplified to 0.5 m tolerance in projected metres.
Nothing else is dropped: the road network is kept FULL.

Never commit the raw PBF to git (see .gitignore note in MAP_README.md).
"""
import argparse
import json
import logging
import math
import os
import re
import sys
import time

import osmium
import shapely.geometry

# ---------------------------------------------------------------- config
BBOX = {"lat_min": 23.68, "lat_max": 23.92, "lon_min": 90.33, "lon_max": 90.50}
ORIGIN_LAT, ORIGIN_LON = 23.81, 90.41
M_PER_DEG_LAT = 110540.0
M_PER_DEG_LON = 102000.0
MIN_BUILDING_AREA_M2 = 30.0
FOOTPRINT_SIMPLIFY_M = 0.5
MAX_FOOTPRINT_POINTS = 64

# Name search (lowercase substrings) for markets / landmarks / stations.
# ONLY names that are themselves a market / landmark — NEVER bare
# neighbourhood names (mirpur, uttara, dhanmondi, gulshan ...): matching
# those made every named shop/school in the neighbourhood a "market"
# (1107 false markets on the first run) and wrecked crowd zones.
MARKET_NAMES = [
    "new market", "gausia", "bashundhara city", "jamuna future park",
    "karwan bazar", "karwanbazar", "sadarghat", "chawkbazar",
    "chawk bazar", "islampur", "baitul mukarram", "bongobazar",
    "bangabazar", "mouchak market", "thatari bazar", "nazira bazar",
    "babu bazar", "chandni chawk", "kacha bazar", "kaccha bazar",
    "super market", "shopping mall", "shopping complex", "city market",
    "bazar", " bazaar",
]
LANDMARK_NAMES = [
    "ahsan manzil", "curzon hall", "jatiya sangsad", "national parliament",
    "kamalapur", "lalbagh fort", "lalbagh", "hatirjheel", "hatir jheel",
    "dhaka university", "suhrawardy udyan", "ramna park",
    "national mosque", "baitul mukarram", "star mosque", "dhakeswari",
    "national stadium", "zoo", "botanical garden",
    "hazrat shahjalal", "sadarghat", "bashundhara city",
    "jamuna future park", "parliament",
]

# Fallback coordinates (approximate, used ONLY if the name is not found in
# OSM at all). Marked source="fallback-approx" in the output so the game
# can show them honestly. Coordinates are public-knowledge city locations.
FALLBACK_PLACES = [
    # name_en, name_bn, kind, lat, lon
    ("New Market", "নিউ মার্কেট", "market", 23.7333, 90.3854),
    ("Gausia Market", "গাউছিয়া মার্কেট", "market", 23.7267, 90.3945),
    ("Bashundhara City", "বসুন্ধরা সিটি", "market", 23.7465, 90.3928),
    ("Jamuna Future Park", "যমুনা ফিউচার পার্ক", "market", 23.8136, 90.4222),
    ("Karwan Bazar", "কারওয়ান বাজার", "market", 23.7513, 90.3937),
    ("Sadarghat Terminal", "সদরঘাট টার্মিনাল", "transport", 23.7097, 90.4105),
    ("Mirpur 1 Market", "মিরপুর ১ বাজার", "market", 23.8045, 90.3662),
    ("Mirpur 10 Market", "মিরপুর ১০ বাজার", "market", 23.8069, 90.3687),
    ("Uttara Market", "উত্তরা বাজার", "market", 23.8700, 90.3900),
    ("Ahsan Manzil", "আহসান মঞ্জিল", "landmark", 23.7086, 90.4061),
    ("Curzon Hall", "কার্জন হল", "landmark", 23.7283, 90.4007),
    ("Jatiya Sangsad Bhaban", "জাতীয় সংসদ ভবন", "landmark", 23.7625, 90.3783),
    ("Kamalapur Railway Station", "কমলাপুর রেলওয়ে স্টেশন", "transport", 23.7315, 90.4257),
    ("Hatirjheel", "হাতিরঝিল", "landmark", 23.7733, 90.4156),
    ("Lalbagh Fort", "লালবাগ কেল্লা", "landmark", 23.7186, 90.3882),
]

BN_NAMES = {
    "new market": "নিউ মার্কেট",
    "gausia": "গাউছিয়া মার্কেট",
    "bashundhara city": "বসুন্ধরা সিটি",
    "jamuna future park": "যমুনা ফিউচার পার্ক",
    "karwan bazar": "কারওয়ান বাজার",
    "sadarghat": "সদরঘাট",
    "ahsan manzil": "আহসান মঞ্জিল",
    "curzon hall": "কার্জন হল",
    "jatiya sangsad": "জাতীয় সংসদ ভবন",
    "national parliament": "জাতীয় সংসদ ভবন",
    "kamalapur": "কমলাপুর রেলওয়ে স্টেশন",
    "hatirjheel": "হাতিরঝিল",
    "lalbagh": "লালবাগ কেল্লা",
    "mirpur": "মিরপুর",
    "uttara": "উত্তরা",
}

RAIL_KINDS = {"rail", "subway", "light_rail", "tram", "monorail", "narrow_gauge"}
WATER_LINE_WIDTH = {"river": 15.0, "canal": 8.0, "stream": 3.0, "drain": 2.0, "ditch": 1.5}


def in_bbox(lon, lat):
    return (BBOX["lon_min"] <= lon <= BBOX["lon_max"]
            and BBOX["lat_min"] <= lat <= BBOX["lat_max"])


def to_local(lon, lat):
    return ((lon - ORIGIN_LON) * M_PER_DEG_LON, (lat - ORIGIN_LAT) * M_PER_DEG_LAT)


def parse_float(text):
    """Parse '12', '12 m', '12.5' -> float or None."""
    if text is None:
        return None
    m = re.search(r"[-+]?\d+(?:\.\d+)?", str(text).replace(",", "."))
    return float(m.group(0)) if m else None


def parse_int(text):
    v = parse_float(text)
    return int(v) if v is not None else None


def round_coords(coords, nd=6):
    return [[round(lon, nd), round(lat, nd)] for lon, lat in coords]


def project_ring_m(ring_lonlat):
    return [to_local(lon, lat) for lon, lat in ring_lonlat]


# Bengali-script names in OSM, transliterated for matching (malls are
# mapped in Bengali: "বসুন্ধরা সিটি" = Bashundhara City).
BN_TO_LATIN = {
    "নিউ মার্কেট": "new market", "গাউছিয়া": "gausia",
    "বসুন্ধরা সিটি": "bashundhara city", "যমুনা ফিউচার পার্ক": "jamuna future park",
    "কারওয়ান বাজার": "karwan bazar", "সদরঘাট": "sadarghat",
    "আহসান মঞ্জিল": "ahsan manzil", "কার্জন হল": "curzon hall",
    "জাতীয় সংসদ ভবন": "jatiya sangsad", "কমলাপুর": "kamalapur",
    "হাতিরঝিল": "hatirjheel", "লালবাগ": "lalbagh",
    "বাইতুল মুকাররম": "baitul mukarram", "চকবাজার": "chawkbazar",
}


def latin_name(name):
    """Lowercase Latin form of a name for substring matching."""
    low = (name or "").lower()
    for bn, lat in BN_TO_LATIN.items():
        if bn in low:
            return low.replace(bn, lat)
    return low


def bn_name_for(name_en):
    # OSM names are often Bengali-script already ("বসুন্ধরা সিটি") — then
    # the name IS the Bengali name; otherwise map a known Latin name.
    if any("\u0980" <= ch <= "\u09ff" for ch in (name_en or "")):
        return name_en
    low = (name_en or "").lower()
    for key, bn in BN_NAMES.items():
        if key in low:
            return bn
    return ""


# ---------------------------------------------------------------- handler
class DhakaHandler(osmium.SimpleHandler):
    def __init__(self):
        super().__init__()
        self.buildings = []   # GeoJSON features
        self.roads = []
        self.water = []
        self.green = []
        self.landuse = []
        self.rail = []
        self.places = []
        self.rail_routes = []  # route relations: {name, ref, kind, member_way_ids}
        self.stats = {
            "buildings_seen": 0, "buildings_kept": 0, "buildings_dropped_small": 0,
            "buildings_dropped_bad_geom": 0, "roads_seen": 0, "roads_kept": 0,
            "water_polys": 0, "water_lines": 0, "green_polys": 0,
            "landuse_polys": 0, "rail_ways": 0, "rail_routes": 0,
            "places_nodes": 0, "places_ways": 0, "places_areas": 0,
            "nodes_total": 0, "ways_total": 0, "areas_total": 0, "relations_total": 0,
        }
        self._seen_place_keys = set()

    # -- helpers ------------------------------------------------------
    def _place_key(self, name, kind):
        return (name or "").strip().lower() + "|" + kind

    def _add_place(self, name, kind, lon, lat, source, extra=None):
        if not name and kind not in ("station",):
            return
        key = self._place_key(name, kind)
        if key in self._seen_place_keys:
            return
        self._seen_place_keys.add(key)
        props = {"name": name, "name_bn": bn_name_for(name), "kind": kind,
                 "source": source}
        if extra:
            props.update(extra)
        self.places.append({
            "type": "Feature",
            "geometry": {"type": "Point", "coordinates": [round(lon, 6), round(lat, 6)]},
            "properties": props,
        })

    def _classify_place(self, tags, lon, lat, source):
        """Return True if tags describe a market/landmark/station worth recording."""
        name = tags.get("name") or tags.get("name:en") or ""
        low = latin_name(name)
        is_market_name = any(s in low for s in MARKET_NAMES)
        is_landmark_name = any(s in low for s in LANDMARK_NAMES)
        shop = tags.get("shop", "")
        amenity = tags.get("amenity", "")
        tourism = tags.get("tourism", "")
        railway = tags.get("railway", "")
        building = tags.get("building", "")

        if railway in ("station", "halt") or tags.get("public_transport") == "station":
            self._add_place(name or "Railway Station", "transport", lon, lat, source,
                            {"railway": railway})
            return True
        if amenity in ("bus_station", "ferry_terminal") or building == "train_station":
            self._add_place(name or amenity, "transport", lon, lat, source,
                            {"amenity": amenity})
            return True
        if shop == "mall" or amenity == "marketplace" or is_market_name:
            self._add_place(name or shop or amenity, "market", lon, lat, source,
                            {"shop": shop, "amenity": amenity})
            return True
        if tourism in ("attraction", "museum", "viewpoint") or is_landmark_name:
            self._add_place(name or tourism, "landmark", lon, lat, source,
                            {"tourism": tourism})
            return True
        if amenity in ("university", "college"):
            self._add_place(name or amenity, "university", lon, lat, source,
                            {"amenity": amenity})
            return True
        if shop:
            # Any named shop inside the bbox is useful for shop-front flavour.
            if name:
                self._add_place(name, "shop", lon, lat, source, {"shop": shop})
                return True
        return False

    # -- osmium callbacks ---------------------------------------------
    def node(self, n):
        self.stats["nodes_total"] += 1
        if self.stats["nodes_total"] % 5000000 == 0:
            logging.getLogger("extract_dhaka").info(
                "nodes scanned: %dM", self.stats["nodes_total"] // 1000000)
        loc = n.location
        if not loc.valid():
            return
        lon, lat = loc.lon, loc.lat
        if not in_bbox(lon, lat):
            return
        if not n.tags:
            return
        if self._classify_place(n.tags, lon, lat, "osm-node"):
            self.stats["places_nodes"] += 1

    def way(self, w):
        self.stats["ways_total"] += 1
        tags = w.tags
        if not tags:
            return
        # Roads / rail / water-lines only here. Area-like tags (building,
        # water polygons, landuse, parks) are handled in area() to avoid
        # double counting closed ways.
        highway = tags.get("highway")
        railway = tags.get("railway")
        waterway = tags.get("waterway")
        if not highway and not railway and not waterway:
            # Still check for point-like places on ways (malls, stations).
            if tags.get("shop") == "mall" or tags.get("amenity") in (
                    "marketplace", "bus_station", "ferry_terminal", "university"):
                pts = [(nd.location.lon, nd.location.lat) for nd in w.nodes
                       if nd.location.valid()]
                pts = [(lo, la) for lo, la in pts if in_bbox(lo, la)]
                if pts:
                    cx = sum(p[0] for p in pts) / len(pts)
                    cy = sum(p[1] for p in pts) / len(pts)
                    if self._classify_place(tags, cx, cy, "osm-way"):
                        self.stats["places_ways"] += 1
            return
        pts = [(nd.location.lon, nd.location.lat) for nd in w.nodes
               if nd.location.valid()]
        if len(pts) < 2:
            return
        pts_in = [(lo, la) for lo, la in pts if in_bbox(lo, la)]
        if not pts_in:
            return
        coords = round_coords(pts)

        if highway:
            self.stats["roads_seen"] += 1
            self.roads.append({
                "type": "Feature",
                "geometry": {"type": "LineString", "coordinates": coords},
                "properties": {
                    "osm_id": w.id, "highway": highway,
                    "name": tags.get("name", ""), "name_bn": bn_name_for(tags.get("name", "")),
                    "lanes": parse_int(tags.get("lanes")),
                    "oneway": tags.get("oneway", "") in ("yes", "true", "1"),
                    "surface": tags.get("surface", ""),
                    "maxspeed": parse_int(tags.get("maxspeed")),
                },
            })
            self.stats["roads_kept"] += 1
        if railway in RAIL_KINDS:
            self.stats["rail_ways"] += 1
            self.rail.append({
                "type": "Feature",
                "geometry": {"type": "LineString", "coordinates": coords},
                "properties": {
                    "osm_id": w.id, "railway": railway,
                    "name": tags.get("name", ""), "ref": tags.get("ref", ""),
                    "electrified": tags.get("electrified", ""),
                    "usage": tags.get("usage", ""),
                },
            })
        if waterway in WATER_LINE_WIDTH:
            self.stats["water_lines"] += 1
            self.water.append({
                "type": "Feature",
                "geometry": {"type": "LineString", "coordinates": coords},
                "properties": {
                    "osm_id": w.id, "kind": "line", "waterway": waterway,
                    "name": tags.get("name", ""),
                    "width_m": WATER_LINE_WIDTH[waterway],
                },
            })

    def area(self, a):
        self.stats["areas_total"] += 1
        tags = a.tags
        if not tags:
            return
        try:
            outer = list(a.outer_rings())
        except Exception:
            return
        if not outer:
            return
        ring = outer[0]
        pts = [(nr.location.lon, nr.location.lat) for nr in ring
               if nr.location.valid()]
        if len(pts) < 4:
            return
        pts_in = [(lo, la) for lo, la in pts if in_bbox(lo, la)]
        if not pts_in:
            return
        # Inner rings (holes) kept in GeoJSON; generator uses outer ring.
        inners = []
        try:
            for ir in a.inner_rings():
                ip = [(nr.location.lon, nr.location.lat) for nr in ir
                      if nr.location.valid()]
                if len(ip) >= 4:
                    inners.append(round_coords(ip))
        except Exception:
            pass

        building = tags.get("building")
        natural = tags.get("natural")
        waterway = tags.get("waterway")
        leisure = tags.get("leisure")
        landuse = tags.get("landuse")

        if building and building != "no":
            self.stats["buildings_seen"] += 1
            m_pts = project_ring_m(pts)
            try:
                poly = shapely.geometry.Polygon(m_pts)
                if not poly.is_valid:
                    poly = poly.buffer(0)
                area_m2 = poly.area
            except Exception:
                self.stats["buildings_dropped_bad_geom"] += 1
                return
            if area_m2 < MIN_BUILDING_AREA_M2:
                self.stats["buildings_dropped_small"] += 1
                return
            # Simplify footprint in metres (0.5 m tolerance), cap points.
            try:
                simp = poly.simplify(FOOTPRINT_SIMPLIFY_M, preserve_topology=True)
                if simp.geom_type == "Polygon":
                    m_pts = list(simp.exterior.coords)
                elif simp.geom_type == "MultiPolygon":
                    biggest = max(simp.geoms, key=lambda g: g.area)
                    m_pts = list(biggest.exterior.coords)
            except Exception:
                pass
            if len(m_pts) > MAX_FOOTPRINT_POINTS:
                step = math.ceil(len(m_pts) / MAX_FOOTPRINT_POINTS)
                m_pts = m_pts[::step]
            lonlat = [[ORIGIN_LON + x / M_PER_DEG_LON,
                       ORIGIN_LAT + y / M_PER_DEG_LAT] for x, y in m_pts]
            name = tags.get("name", "")
            self.buildings.append({
                "type": "Feature",
                "geometry": {"type": "Polygon",
                             "coordinates": [round_coords(lonlat)]},
                "properties": {
                    "osm_id": a.id, "building": building,
                    "name": name, "name_bn": bn_name_for(name),
                    "height_m": parse_float(tags.get("height")),
                    "levels": parse_int(tags.get("building:levels")),
                    "colour": tags.get("building:colour", ""),
                    "material": tags.get("building:material", ""),
                    "roof_shape": tags.get("roof:shape", ""),
                    "area_m2": round(area_m2, 1),
                },
            })
            self.stats["buildings_kept"] += 1
            if name:
                self._classify_place(tags, pts_in[0][0], pts_in[0][1], "osm-area")
            return

        if natural == "water" or waterway == "riverbank" or tags.get("landuse") == "reservoir":
            self.stats["water_polys"] += 1
            self.water.append({
                "type": "Feature",
                "geometry": {"type": "Polygon",
                             "coordinates": [round_coords(pts)] + inners},
                "properties": {
                    "osm_id": a.id, "kind": "polygon",
                    "name": tags.get("name", ""), "natural": natural or "",
                    "water": tags.get("water", ""),
                },
            })
            if tags.get("name"):
                self._classify_place(tags, pts_in[0][0], pts_in[0][1], "osm-area")
            return

        if leisure in ("park", "garden", "nature_reserve", "playground") \
                or landuse in ("grass", "meadow", "recreation_ground") \
                or natural in ("wood", "scrub", "grassland"):
            self.stats["green_polys"] += 1
            self.green.append({
                "type": "Feature",
                "geometry": {"type": "Polygon",
                             "coordinates": [round_coords(pts)] + inners},
                "properties": {
                    "osm_id": a.id, "kind": leisure or landuse or natural,
                    "name": tags.get("name", ""),
                },
            })
            return

        if landuse in ("commercial", "retail", "residential", "industrial"):
            self.stats["landuse_polys"] += 1
            self.landuse.append({
                "type": "Feature",
                "geometry": {"type": "Polygon",
                             "coordinates": [round_coords(pts)] + inners},
                "properties": {
                    "osm_id": a.id, "landuse": landuse,
                    "name": tags.get("name", ""),
                },
            })
            return

        if tags.get("amenity") in ("university", "college", "school"):
            self.stats["landuse_polys"] += 1
            self.landuse.append({
                "type": "Feature",
                "geometry": {"type": "Polygon",
                             "coordinates": [round_coords(pts)] + inners},
                "properties": {
                    "osm_id": a.id, "landuse": tags.get("amenity"),
                    "name": tags.get("name", ""),
                },
            })
            cx = sum(p[0] for p in pts_in) / len(pts_in)
            cy = sum(p[1] for p in pts_in) / len(pts_in)
            if self._classify_place(tags, cx, cy, "osm-area"):
                self.stats["places_areas"] += 1
            return

        # Named places on any other area (mall buildings, stations, etc.)
        name = tags.get("name", "")
        if name:
            cx = sum(p[0] for p in pts_in) / len(pts_in)
            cy = sum(p[1] for p in pts_in) / len(pts_in)
            if self._classify_place(tags, cx, cy, "osm-area"):
                self.stats["places_areas"] += 1

    def relation(self, r):
        self.stats["relations_total"] += 1
        tags = r.tags
        if not tags:
            return
        if tags.get("type") == "route" and tags.get("route") in (
                "train", "subway", "light_rail", "monorail", "tram"):
            member_ids = [m.ref for m in r.members if m.type == "w"]
            if not member_ids:
                return
            self.stats["rail_routes"] += 1
            self.rail_routes.append({
                "name": tags.get("name", ""), "ref": tags.get("ref", ""),
                "route": tags.get("route"), "member_way_ids": member_ids,
            })


# ---------------------------------------------------------------- main
def write_geojson(path, features):
    with open(path, "w", encoding="utf-8") as f:
        json.dump({"type": "FeatureCollection", "features": features}, f,
                  ensure_ascii=False, separators=(",", ":"))
    return os.path.getsize(path)


def main():
    ap = argparse.ArgumentParser()
    ap.add_argument("--pbf", default=os.path.expanduser(
        "~/workspace/dhaka-open-world/.osm-cache/bangladesh-latest.osm.pbf"))
    ap.add_argument("--out", default=os.path.expanduser(
        "~/workspace/dhaka-open-world/data/extracted"))
    ap.add_argument("--stats", default=os.path.expanduser(
        "~/workspace/dhaka-open-world/data/dhaka_stats.json"))
    ap.add_argument("--log", default=os.path.expanduser(
        "~/workspace/dhaka-open-world/tools/extract_dhaka.log"))
    ap.add_argument("--idx", default="sparse_file_array",
                    help="pyosmium location index, e.g. "
                    "sparse_file_array,/path/to/node_locations.store")
    args = ap.parse_args()

    os.makedirs(args.out, exist_ok=True)
    logging.basicConfig(
        level=logging.INFO, format="%(asctime)s %(levelname)s %(message)s",
        handlers=[logging.FileHandler(args.log, mode="w"),
                  logging.StreamHandler(sys.stdout)])
    log = logging.getLogger("extract_dhaka")
    t0 = time.time()

    if not os.path.exists(args.pbf):
        log.error("PBF not found: %s", args.pbf)
        return 2
    log.info("PBF: %s (%.1f MB)", args.pbf, os.path.getsize(args.pbf) / 1e6)
    log.info("BBox lat %.2f-%.2f lon %.2f-%.2f", BBOX["lat_min"], BBOX["lat_max"],
             BBOX["lon_min"], BBOX["lon_max"])
    log.info("Min building area %.0f m2, footprint simplify %.1f m",
             MIN_BUILDING_AREA_M2, FOOTPRINT_SIMPLIFY_M)

    handler = DhakaHandler()
    # Disk-backed sparse node-location index: keeps RAM low on the VM.
    # The store path MUST be on the big disk (/home/hatch), never /tmp
    # (512 MB tmpfs): the sparse file grows with the node-ID range.
    log.info("Location index: %s", args.idx)
    handler.apply_file(args.pbf, locations=True, idx=args.idx)
    log.info("Scan done in %.1fs", time.time() - t0)

    # Fallback places for required markets/landmarks missing from OSM.
    found = {(p["properties"]["name"] or "").lower()
             for p in handler.places}
    fallbacks_used = []
    for name, name_bn, kind, lat, lon in FALLBACK_PLACES:
        if name.lower() not in found and not any(
                name.lower().split()[0] in f for f in found if f):
            handler.places.append({
                "type": "Feature",
                "geometry": {"type": "Point",
                             "coordinates": [round(lon, 6), round(lat, 6)]},
                "properties": {"name": name, "name_bn": name_bn, "kind": kind,
                               "source": "fallback-approx"},
            })
            fallbacks_used.append(name)
    log.info("Fallback places added (%d): %s", len(fallbacks_used), fallbacks_used)

    sizes = {}
    sizes["buildings.geojson"] = write_geojson(
        os.path.join(args.out, "buildings.geojson"), handler.buildings)
    sizes["roads.geojson"] = write_geojson(
        os.path.join(args.out, "roads.geojson"), handler.roads)
    sizes["water.geojson"] = write_geojson(
        os.path.join(args.out, "water.geojson"), handler.water)
    sizes["green.geojson"] = write_geojson(
        os.path.join(args.out, "green.geojson"), handler.green)
    sizes["landuse.geojson"] = write_geojson(
        os.path.join(args.out, "landuse.geojson"), handler.landuse)
    sizes["rail.geojson"] = write_geojson(
        os.path.join(args.out, "rail.geojson"), handler.rail)
    sizes["places.geojson"] = write_geojson(
        os.path.join(args.out, "places.geojson"), handler.places)
    with open(os.path.join(args.out, "rail_routes.json"), "w", encoding="utf-8") as f:
        json.dump(handler.rail_routes, f, ensure_ascii=False, indent=1)
    sizes["rail_routes.json"] = os.path.getsize(
        os.path.join(args.out, "rail_routes.json"))

    stats = dict(handler.stats)
    stats.update({
        "bbox": BBOX,
        "pbf_bytes": os.path.getsize(args.pbf),
        "elapsed_s": round(time.time() - t0, 1),
        "places_total": len(handler.places),
        "fallbacks_used": fallbacks_used,
        "rail_routes_total": len(handler.rail_routes),
        "output_files_bytes": sizes,
        "min_building_area_m2": MIN_BUILDING_AREA_M2,
        "footprint_simplify_m": FOOTPRINT_SIMPLIFY_M,
    })
    with open(args.stats, "w", encoding="utf-8") as f:
        json.dump(stats, f, ensure_ascii=False, indent=2)

    log.info("buildings kept=%d dropped_small=%d dropped_bad_geom=%d",
             stats["buildings_kept"], stats["buildings_dropped_small"],
             stats["buildings_dropped_bad_geom"])
    log.info("roads=%d water_polys=%d water_lines=%d green=%d landuse=%d rail_ways=%d rail_routes=%d places=%d",
             stats["roads_kept"], stats["water_polys"], stats["water_lines"],
             stats["green_polys"], stats["landuse_polys"], stats["rail_ways"],
             stats["rail_routes"], stats["places_total"])
    log.info("output bytes: %s", sizes)
    log.info("TOTAL %.1fs — stats: %s", time.time() - t0, args.stats)
    return 0


if __name__ == "__main__":
    sys.exit(main())
