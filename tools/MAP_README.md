# Dhaka Map — OSM extraction + Godot tiles

Real Dhaka from real OpenStreetMap. Built 2026-12-02 by the map pipeline
(`tools/extract_dhaka.py` → `tools/generate_map.py` → `scripts/map_loader.gd`).

## Source data

- **PBF:** Geofabrik Bangladesh `bangladesh-latest.osm.pbf`, downloaded
  2026-12-02 — **356,290,732 bytes**, 66,238,244 nodes, 12,813,550 ways,
  12,140,510 areas, 7,787 relations. Stored at
  `.osm-cache/bangladesh-latest.osm.pbf` — **never commit it** (gitignored).
- **Bounding box:** lat **23.68–23.92**, lon **90.33–90.50**
  (central Dhaka: Uttara edge to Sadarghat, Mirpur to Badda/Jatrabari).
- **Projection:** equirectangular, origin Dhaka centre lat 23.81, lon 90.41;
  1° lat = 110,540 m, 1° lon = 102,000 m. Godot +X = east, −Z = north.
- **Extractor runtime:** 783 s on the VM (streaming pyosmium, disk-backed
  sparse node-location index — the index file is ~1.1 GB during the run and
  must live on the big disk, never `/tmp`, which is a 512 MB tmpfs).

## Real counts (extraction, 2026-12-02)

| Layer | Count |
|---|---|
| Buildings seen / kept | 630,605 / **538,699** |
| Buildings dropped (< 30 m²) | 91,906 (bad geometry: 0) |
| Roads (FULL network, nothing dropped) | **34,707** |
| Water polygons / river & canal lines | 2,188 / 1,922 |
| Parks / green polygons | 1,357 |
| Land-use polygons | 762 |
| Railway ways / route relations | 218 / 6 |
| Places (markets, landmarks, stations, universities, shops) | **9,066** |

Places by kind: market 729, landmark 154, university 275, shop 7,767,
transport 141. Rail routes found include **MRT-6** (two `route=subway`
relations, ref 6, "এমআরটি লাইন ৬", 9 ways) and MRT Line 5 (4 ways).

## Tiles (`data/tiles/`)

- **180 tiles, 2 km × 2 km**, `tile_X_Y.json` + `index.json` — **103.2 MB**
  total. Tile range tx −6…5, ty −8…8 (bbox + 1 tile of margin so roads and
  rivers don't dead-end at the edge).
- Buildings in tiles: **533,683** (538,699 extracted − 5,016 capped, see below).
  Road segments 37,803 (roads split where they cross tile borders),
  water features 4,365 (2,188 polys + 2,177 river ribbons),
  green 1,357, rail segments 310 (of which **88 metro**), places 9,066.
- Largest tile: 12,000 buildings, 2.4 MB. Whole map + textures ≈ **105 MB**,
  well inside Rafi's 1–2 GB budget — the budget was spent on texture and
  facade detail, not on loading the whole city at once (see streaming).

## What was simplified (honest list)

- Buildings **< 30 m² dropped** (91,906 — sheds, kiosks, slivers).
- Footprints simplified to **0.5 m tolerance** (shapely, topology preserved),
  max 64 points per footprint. Footprint holes (courtyards) are kept in the
  GeoJSON but the Godot triangulation uses the outer ring only.
- **Per-tile cap: 12,000 buildings** — only the 5 densest Old Dhaka tiles
  hit it; the 5,016 smallest footprints there were dropped (largest kept).
- Road network is **FULL** — no road was dropped or simplified.
- **Road layout and building footprints are real OSM.** The exact facade of
  every house is **NOT in OSM** and is not claimed: facades are procedural
  Dhaka-style (concrete grey, brick red, yellow plaster, green, blue +
  window grids, floor bands, balconies, grime) with per-building colour from
  `building:colour` when tagged, else by building type + deterministic shade.
  Height = `height` tag, else `building:levels × 3 m`, else 1–8 floors by
  footprint area. ~35% of buildings get a roof water tank; retail/commercial
  buildings and 25% of buildings in busy tiles get a shop-front ground floor
  (110,165 shop fronts).
- **Landmarks are hand-made low-poly meshes + Bengali Label3D signs**, not
  OSM geometry: Ahsan Manzil (pink palace + dome), Kamalapur station (long
  hall + sloped shell roof), Jatiya Sangsad Bhaban (concrete block),
  Hatirjheel (viewing deck; the lake itself is real OSM water), Sadarghat
  terminal (shed + pontoon), Bashundhara City & Jamuna Future Park
  (glass-blue mall towers), Curzon Hall (red brick), Lalbagh Fort (walled
  square + towers), markets (roofed shed on posts). All placed at real OSM
  coordinates.

## Markets & landmarks (verified OSM positions)

| Place | Lat, Lon | Source |
|---|---|---|
| New Market | 23.7334, 90.3840 | OSM node |
| Gausia Market | 23.7343, 90.3849 | OSM node |
| Karwan Bazar (Fish Market) | 23.7514, 90.3971 | OSM node |
| Mirpur New Market | 23.7996, 90.3538 | OSM area |
| Sadarghat (BIWTA River Port) | 23.7059, 90.4093 | OSM node |
| বসুন্ধরা সিটি (Bashundhara City) | 23.7513, 90.3906 | OSM way (Bengali name) |
| যমুনা ফিউচার পার্ক (Jamuna Future Park) | 23.8134, 90.4237 | OSM way (Bengali name) |
| Ahsan Manzil | 23.7086, 90.4061 | OSM |
| Lalbagh Fort | 23.7186, 90.3882 | OSM |
| Hatirjheel | ~23.7733, 90.4156 | OSM (lake + places) |
| Kamalapur Railway Station | ~23.7315, 90.4257 | OSM |

**Fallbacks (approximate coords, marked `source: "fallback-approx"`):**
only **Curzon Hall** (23.7283, 90.4007) and **Jatiya Sangsad Bhaban**
(23.7625, 90.3783) — no OSM object with those names was found in the bbox,
so the hand-made meshes sit at these public-knowledge coordinates.
Mirpur/Uttara markets other than Mirpur New Market were not found as named
OSM objects; the tiles still contain their real kacha bazars (729 market
places total, e.g. Adabor / Adam Ali / Agargaon kacha bazars).

## Crowd density rule (per tile, in `data/tiles/index.json`)

The NPC spawner reads this via `MapLoader.get_crowd_density_at(pos)`.

| Zone | Density | Rule |
|---|---|---|
| `market_transport` | **0.9** | famous market/mall (New Market, Gausia, Bashundhara City, Jamuna Future Park, Karwan Bazar, …) or transport hub (railway station, bus terminal, Sadarghat) in tile |
| `university` | 0.85 | university/college in tile |
| `commercial` | 0.7 | commercial/retail land-use in tile |
| `local_market` | 0.6 | neighbourhood kacha bazar only |
| `park` | 0.5 | park/green in tile |
| `mixed` | 0.35 | default |
| `residential` | 0.25 | residential land-use in tile |

Tile counts: 69 × 0.9, 5 × 0.85, 1 × 0.7, 7 × 0.6, 17 × 0.5, 74 × 0.35,
7 × 0.25. Rush-hour multiplier 1.3 for market/commercial/local-market
tiles (else 1.1); night multiplier 0.15 for market/commercial tiles
(else 0.3). Time-of-day / rush-hour behaviour itself is the NPC system's job;
the tile only carries the multipliers.

## Godot side

- `scripts/map_loader.gd` — streams tiles near the player (load radius
  2.6 km, unload beyond 3.0 km). Buildings are `MultiMeshInstance3D`: **one
  shared box mesh per facade variant, one instance per building**, with
  per-instance colour tint — never one node per building. Roof tanks are a
  second MultiMesh. Roads are flat ribbon meshes (asphalt over a wider
  sidewalk ribbon), water/green are triangulated flat meshes, metro rail
  draws green (MRT-6), normal rail dark grey. No player/vehicle dependency:
  with no player assigned it loads tiles around the origin, so
  `scenes/map/dhaka_map.tscn` (MapLoader + ground plane + placeholder sky +
  sun) runs standalone and `main.tscn` can instance it.
- `scenes/map/textures/` — 11 procedural PNGs (1.6 MB): ground, asphalt,
  sidewalk pavers, grass, water, 6 facade variants incl. shop-front.
- Facade texture stretches with building size (one BoxMesh UV 0–1 per face);
  that is the deliberate stylised look, not a bug.
- Validated 2026-12-02 with Godot **4.4.1 stable headless**: script parses
  clean, `dhaka_map.tscn` loads on the real tiles (16 tiles / 118,583
  building instances around the origin, 12 landmark nodes, zero errors),
  crowd density reads 0.9 at New Market and at the origin.

## How to re-run

```bash
# 1. Extract (needs the PBF; ~13 min, ~2 GB RAM peak, ~1.1 GB scratch index)
.venv/bin/python tools/extract_dhaka.py \
  --idx "sparse_file_array,$HOME/workspace/.osm-work/node_locations.store"
# 2. Tile (streaming, ~45 s)
.venv/bin/python tools/generate_map.py
# 3. Textures (system python3, has PIL)
python3 tools/generate_textures.py
```

Outputs: `data/extracted/*.geojson` + `data/dhaka_stats.json` (intermediate,
195 MB — not shipped to the game) and `data/tiles/*.json` (103 MB, shipped).

## Known limitations (do not paper over)

- Two places use fallback coordinates (Curzon Hall, Jatiya Sangsad Bhaban).
- The tile `landmarks` array (188 entries) also contains a few small
  businesses whose OSM names matched a landmark substring (e.g. a biriyani
  house with "Shahjalal" in the name, "ZOOM AUTO Service" matching "zoo");
  they render as a small plinth + sign. The 12 required landmarks are all
  correct; the noise is cosmetic.
- `landuse=residential` polygons are rare in OSM Dhaka, so most residential
  areas read as `mixed` (0.35) rather than `residential` (0.25).
- MRT-6 in OSM is 9 ways in 2 relations + 4 ways for Line 5; the in-game
  metro ribbon follows those ways exactly — station positions come from
  OSM station nodes, not a hand-placed list.
- Sky in `dhaka_map.tscn` is a placeholder `ProceduralSkyMaterial` + sun;
  the real day/night sky system is separate work.
- No collision shapes are generated for buildings/roads yet (physics is the
  gameplay side's job).
