# Dhaka Open World — Gameplay (Arlo / gameplay subagent)

Godot 4.4.1, GDScript only, Mobile renderer, Android APK first.
Map pipeline (`tools/extract_dhaka.py`, `tools/generate_map.py`, `data/tiles/`,
`scripts/map_loader.gd`, `scenes/map/`) and the GitHub workflow are owned by
the parent / map subagent — NOT touched here.

## Quality budget
Rafi: 1-2 GB is OK, best quality is the priority — do NOT over-compress.
So: 60 s stereo 44.1 kHz radio loops (5 stations), city ambience, rain,
train, siren, horn, bell, gunshot SFX; detailed NPC/vehicle geometry
(outfit parts, faces, seats, steering wheels, bus interior); real sky.
Phone-safety comes from CAPS, not from tiny assets: max 60 NPCs, 18 traffic
vehicles, despawn far / spawn near player, ProceduralSkyMaterial (no
volumetric clouds), shared low-poly meshes.
Asset sizes (2026-12-02, measured): audio 59 MB (5× 60 s stereo 44.1 kHz
radio loops at 10.6 MB each + ambience 5.3 MB + rain/train/siren/SFX),
fonts 412 KB, scripts 300 KB. Total gameplay assets ~60 MB — well inside
the 1-2 GB budget; the map tiles + textures (map subagent) will use most
of the rest. Do NOT shrink the radio loops to save space.

## What is implemented vs stubbed
- Player: walk/run/jump, limb swing, enter/exit vehicle (E / button). DONE.
- Vehicles: car, CNG, rickshaw (pedalling driver + bell), bus, bike, leguna.
  Arcade physics (custom, not VehicleBody3D). DONE. Police car chases at
  wanted >= 2; its body uses the normal car palette + light bar/siren
  (dedicated white/blue livery is a TODO, not a blocker).
- Traffic: drives road polylines from data/tiles `*_roads.json` if present,
  else the Dhanmondi test loop. DONE.
- Metro MRT-6: 5 stations, 15 s stops, ping-pong loop, boarding area carries
  the player. DONE (visual stations are built by metro_train.gd).
  Railway: Kamalapur loop, 20 s stops. DONE, no interior/tickets (stub).
- Weapon: pistol + rifle (Q switch), raycast, ammo/reload (R), muzzle flash,
  hit marker, shooting raises wanted. DONE. No gore.
- Police + wanted: 0-5 stars, "পুলিশ খুঁজছে", on-foot chase + police car,
  decay when out of sight, busted screen "ধরা পড়েছো!" + respawn (100 ৳ fine).
  DONE. Touch brake button is a no-op (brake is keyboard S / joystick back);
  wire it to vehicle braking in a follow-up if Rafi wants it.
- Missions: 5 from data/missions.json, marker + timer + ৳ reward. DONE.
  Mission menu is a cycle button (press = next mission); a full phone menu
  UI is a stub.
- FM radio: 5 stations, generated local loops, on/off (R / 📻), next station
  on the same button press, volume, remembers last station, stops on exit.
  NOT live FM — no URLs. DONE.
- NPCs: stylised low-poly humans (NOT photorealistic — see human_body.gd),
  11 outfits, varied height/build/skin, faces, walk/run/idle/talk/phone/
  wait/shop, flee gunfire & fast cars, crowd zones + time-of-day multiplier.
  DONE. NPCs wander near spawn zones; true sidewalk paths need map data.
- Touch + PC: joystick + 7 buttons; WASD/Space/E/Shift/R/F/Q, mouse aim
  (click to capture — note: mouse capture is only wired via _unhandled_input;
  click the game window first on PC). DONE.
- HUD + minimap + day/night: Bengali HUD, minimap (player/mission/roads/
  metro), day/night cycle with ProceduralSkyMaterial sun+moon, moving
  clouds, stars, Dhaka sunset colours, street lights + headlights at night,
  weather clear/cloudy/rain/fog (G cycles weather, T +2h, Y night, U morning).
  DONE. Wet-road look for rain is a stub (rain particles + sound only);
  building-window lights exist as emissive strips in test ground only.
- Main scene: map if present else test ground + road loop, spawn Dhanmondi,
  2 cars + 1 CNG + 1 rickshaw + 1 bus near spawn. DONE.

## How to test (after APK / editor run)
- Enter car: walk to a car, press E / 🚗 button, drive with WASD / joystick.
- Radio: in a car press R (or 📻) — station shows on HUD; press again for
  next station; exit the car — radio stops.
- Crowd: go to New Market (mission 1 target) at 08:00 or 18:00 — dense;
  at 02:00 — quiet. Change time with T (or wait).
- Metro: mission 4 target = Farmgate station; stand on the platform area
  when the train stops, ride it.
- Wanted: shoot (click / 🔫) — stars appear; police chase; hide 8+ s out
  of sight — stars decay; get caught — "ধরা পড়েছো!" → respawn.
- Night: press Y — street lights, headlights, stars, lit train windows.
- Weather: press G — clear → cloudy → rain → fog (morning fog at 05:00-09:00).
- Missions: press the "মিশন" button — cycles through the 5 missions.

## Verification
VERIFIED 2026-12-02 with real Godot 4.4.1 (linux.x86_64, headless):
`--import` clean (0 errors), main scene runs 600 frames with 0 script
errors, and a scripted smoke run (`/tmp/smoke.gd`, not in repo) exercised
enter-vehicle, radio on/next-station, mission start, wanted 2 stars,
police spawn (2), busted + respawn, metro moving — all passed, 0 script
errors (NPCs 9, vehicles 7 spawned in the first seconds). Known benign
output: MapLoader "tile index not found" warning (data/tiles not generated
yet — map subagent's job) and headless-exit resource-leak warnings.
Still NOT phone-proven: do NOT claim it runs on a phone until the APK is
built via GitHub Actions and Rafi tests it.
