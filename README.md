# ঢাকা GTA — Dhaka Open World (Godot 4.4.1)

GTA-like open-world game in **Godot 4.4.1** — the whole of **Dhaka city from real OpenStreetMap**, Bengali UI, metro train, FM radio, missions, police, rickshaws, markets and crowds that match the place.

Repo: https://github.com/rafixbo/dhaka-open-world

## v2 (2026-12-03) — ফোনে ভাঙা ছিল, ঠিক করা হয়েছে

Rafi ফোনে খেলে জানিয়েছিল: খেললেই নিচে পড়ে যাওয়া, সব ছোট লাগা, কন্ট্রোল ভাঙা। কারণ কোডে পাওয়া গেছে:

1. **নিচে পড়ে যাওয়া:** আসল ম্যাপে (scenes/map/dhaka_map.tscn + scripts/map_loader.gd) **কোনো collision-ই ছিল না** — শুধু দেখার মতো mesh। একমাত্র মাটির collision ছিল TestGround-এ, কিন্তু আসল ম্যাপ থাকলে সেটা ব্যবহারই হতো না। তাই player, গাড়ি, NPC — সবাই চিরকাল পড়তেই থাকত। ঠিক: ম্যাপে অসীম y=0 মাটির collision (WorldBoundaryShape3D) + প্রতি tile-এ বড় ৮০টি building-এর collision box। আর safety net: কেউ y < −10 গেলে Dhanmondi spawn-এ ফিরিয়ে আনা হয়।
2. **সব ছোট:** ম্যাপের scale ঠিকই ছিল (১ ইউনিট = ১ মিটার, player ১.৭ মিটার, building ৬–২১ মিটার) — কিন্তু গেম portrait orientation-এ চলত, আর ক্যামেরা ছিল ৭ মিটার দূরে, FOV ৭০। ঠিক: landscape orientation (project + Android export preset), ক্যামেরা ৫.২ মিটার, FOV ৬২।
3. **কন্ট্রোল:** জয়স্টিক ছিল ১৪০px, বোতাম ১১০×৫২px — আঙুলে চাপা যেত না; ব্রেক বোতামের কোডে লেখা ছিল `pass` (কিছুই করত না); বোতাম চাপলেই ক্যামেরা ঘুরত। ঠিক: জয়স্টিক ২০০px, বোতাম ১৬০×৬৮px, বড় বাংলা লেখা, ব্রেক এখন hold করলে গাড়ি থামে, বোতামের টাচ আর ক্যামেরা ঘোরায় না।
4. **আরেকটা ভাঙা জিনিস ধরা পড়েছে:** `.tscn` ফাইলে `#` দিয়ে comment লেখা যায় না — ওতে scene parse ভেঙে যেত (touch_controls.tscn v1-এ লোডই হতো না, player-এর spring_length-ও ডিফল্ট হয়ে যেত)। সব `#` comment `;` করা হয়েছে।

**পরীক্ষা (scripts/test_v2.gd, Godot 4.4.1 headless): V2 TEST PASS** — 10 সেকেন্ড player Y 0.0, 600/600 ফ্রেম মাটিতে; জয়স্টিক দিয়ে ২ সেকেন্ডে ৩.১৭ মিটার হাঁটা; গাড়িতে উঠে ৭.৫৬ মিটার চালানো, গাড়ির Y −০.১০; ব্রেক ১৮ → ০ কিমি/ঘণ্টা; ২৫ NPC, সর্বনিম্ন Y −০.৬৪। ফোনে আসল পরীক্ষা এখনো Rafi-ই করবে।

## ডাউনলোড (APK)

The APK is built by GitHub Actions (Godot 4.4.1, Mobile renderer) — not by hand:
1. Open **Actions** on this repo → latest **"Export Dhaka GTA"** run.
2. Download the artifact **dhaka-gta-android-apk** → `dhaka-gta.apk`.
3. Install on your phone (allow "install unknown apps"). It's a debug-signed test APK — no real keystore is committed; CI generates a throwaway debug keystore for signing.

Windows build (if the run produced it): artifact **dhaka-gta-windows**.

## কিভাবে খেলবে (How to play)

- **হাঁটা / গাড়ি:** বাম দিকে ভার্চুয়াল জয়স্টিক দিয়ে হাঁটো/চালাও। গাড়ির কাছে গিয়ে 🚗 বোতাম (PC: `E`) দিয়ে ওঠো/নামো।
- **বন্দুক:** 🔫 বোতাম / PC: মাউস ক্লিক দিয়ে গুলি, `R` রিলোড, `Q` অস্ত্র বদল (পিস্তল/রাইফেল)। গুলি করলে wanted বাড়ে।
- **পুলিশ:** Wanted ০–৫ তারা। পুলিশ গাড়ি + পায়ে হেঁটে পুলিশ তাড়া করে। লুকিয়ে থাকলে wanted কমে। ধরা পড়লে **"ধরা পড়েছো!"** — জরিমানা দিয়ে respawn।
- **মিশন (৫টি):** 📋 বোতাম দিয়ে মিশন বদলাও — ১) ট্যাক্সি: যাত্রী নিয়ে যাও ২) ডেলিভারি: পার্সেল পৌঁছে দাও ৩) পুলিশের হাত থেকে পালাও ৪) মেট্রো: সময়মতো স্টেশনে পৌঁছাও ৫) কয়েন/প্যাকেজ সংগ্রহ। পুরস্কার ৳।
- **মেট্রো:** ফার্মগেট/মতিঝিল স্টেশনে গিয়ে ট্রেনে ওঠো — MRT-6 উত্তরা উত্তর → মতিঝিল, প্রতি স্টেশনে ১৫ সেকেন্ড থামে। কমলাপুর রেলওয়ে ট্রেনও আছে।
- **FM রেডিও (গাড়িতে):** গাড়িতে উঠলেই রেডিও UI আসে। 📻 / `R` দিয়ে চালু/বন্ধ, ⏭ দিয়ে স্টেশন বদলাও। স্টেশন: ঢাকা এফএম ৯০.৪, রেডিও ফুর্তি ৮৮.০, রেডিও টুডে ৮৯.৬, ভূমি ৯২.৮, ঢাকা মিউজিক ৯৪.০। **এগুলো গেমের ভেতরে বানানো গান (simulated) — লাইভ FM সম্প্রচার নয়**, কোনো লাইভ stream URL নেই, অফলাইনে চলে। গাড়ি থেকে নামলে রেডিও থামে, স্টেশন মনে থাকে।
- **আকাশ / সময়:** দিন-রাত চক্র — সূর্য/চাঁদ, চলন্ত মেঘ, সন্ধ্যার কমলা আকাশ, রাতে তারা, সকালের কুয়াশা, বৃষ্টি। রাতে স্ট্রিট লাইট, জানালার আলো, হেডলাইট জ্বলে। PC ডিবাগ: `T` +২ ঘণ্টা, `Y` রাত, `U` সকাল, `G` আবহাওয়া বদল।
- **PC controls:** WASD হাঁটা/চালানো, Space লাফ, Shift দৌড়, E গাড়িতে ওঠা, F হর্ন, R রেডিও/রিলোড, Q অস্ত্র, Esc পজ।

## ঢাকার ম্যাপ — আসল OSM, কতটুকু "same-as-same"

- **BBox:** lat 23.68–23.92, lon 90.33–90.50 (পুরো ঢাকা শহর)। Source: Geofabrik Bangladesh OSM PBF (356,290,732 B; 66.2M nodes, 12.8M ways) — raw PBF git-এ নেই।
- **আসল সংখ্যা (extraction log থেকে):** buildings 630,605 দেখা → **538,699 রাখা** (91,906 বাদ, <30 m²); **roads 34,707 — পুরো নেটওয়ার্ক, একটাও বাদ দেওয়া হয়নি**; water 2,188 polygon + 1,922 line; green 1,357; rail 218 ways + 6 routes (MRT-6 সহ); places 9,066 (729 markets, 154 landmarks, 275 universities, 141 transport, 7,767 shops)।
- **Tiles:** 180টি 2 km × 2 km টাইল, 103.2 MB, 533,683 buildings (Old Dhaka-র ৫ টাইলে 12,000/tile cap-এ 5,016 ছোট building বাদ), 37,803 road segment, 4,365 water, 310 rail segment (88 metro)। টাইল streaming: খেলোয়াড়ের কাছে 2.6 km লোড, 3.0 km দূরে unload — পুরো ঢাকা একবারে লোড হয় না, নইলে ফোন crash করতো।
- **সত্যি কথা (honest limit):** রাস্তার layout + building-এর footprint/অবস্থান/উচ্চতা আসল OSM (same-as-same layout)। কিন্তু প্রত্যেক বাড়ির exact facade/texture OSM-এ নেই — তাই OSM-এর `building:levels`/`height`/`building:colour`/type থেকে উচ্চতা, রং, ছাদ, জানালা, দোকানের front, ছাদের পানির ট্যাংক procedurally বানানো হয়েছে (ঢাকার রং: কংক্রিট ধূসর, ইটের লাল, হলুদ, সবুজ, নীল)। বিখ্যাত জায়গাগুলো হাতে বানানো low-poly + বাংলা সাইন: হাতিরঝিল, আহসান মঞ্জিল, কমলাপুর, সদরঘাট, বসুন্ধরা সিটি, যমুনা ফিউচার পার্ক, কার্জন হল, জাতীয় সংসদ ভবন (বাইরে থেকে), লালবাগ কেল্লা।
- **বাজার (আসল জায়গায়, বাংলা সাইন):** নিউ মার্কেট, গাউছিয়া, বসুন্ধরা সিটি, যমুনা ফিউচার পার্ক, কারওয়ান বাজার, সদরঘাট/ইসলামপুর, মিরপুর-১/মিরপুর-১০, উত্তরা বাজার, ধানমন্ডি/বনানী বাজার। বাজার এলাকায় দোকান, ছাউনি, স্টল, জিনিসপত্র, ভিড় — সাধারণ রাস্তার চেয়ে ব্যস্ত।
- **ভিড় ঠিক জায়গামতো:** OSM landuse/amenity দিয়ে crowd density — বাজার/পরিবহন হাব/বিশ্ববিদ্যালয়/সদরঘাট = খুব ভিড়, মূল রাস্তা = ব্যস্ত ট্রাফিক, আবাসিক গলি = শান্ত, পার্ক/লেক = মাঝারি। সময় অনুযায়ী: সকাল+সন্ধ্যার rush = বেশি ভিড়, দুপুর = মাঝারি, গভীর রাত = শান্ত। পথচারীরা ফুটপাত/বাজারের গলিতে হাঁটে, স্টেশন/বাস স্টপে জড়ো হয়। ফোনের জন্য খেলোয়াড়ের কাছে NPC সংখ্যা capped (৬০ জন), দূরের NPC despawn হয় — কিন্তু বাজার বনাম শান্ত গলির density ratio চোখে দেখা যায়।
- **NPC:** detailed stylised মানুষ, photorealistic নয় (ফোনে শত শত photoreal মানুষ 60fps-এ চলবে না)। ১১ রকম পোশাক (পাঞ্জাবি, শাড়ি, সালোয়ার-কামিজ, হিজাব/বোরখা, লুঙ্গি, স্কুল ইউনিফর্ম, পুলিশ, রিকশাচালকের ভেস্ট, অফিস), নানা উচ্চতা/গায়ের রং/বয়স, চুল/টুপি, মুখ (চোখ/নাক/মুখ), হাঁটা/দৌড়/দাঁড়ানো/আড্ডা/ফোন দেখা animation, গাড়ি/গুলির শব্দে সরে যায়/পালায়।
- **যানবাহন:** সেডান গাড়ি, CNG/মিশুক, সাইকেল-রিকশা (রঙিন হুড, প্যাডেল করা চালক, ঘণ্টা), বাস, বাইক, লেগুনা/টেম্পো — রিকশা ও CNG ট্রাফিকেও আছে, চালানোও যায়। বাংলা নম্বর প্লেট।
- **আকার/কোয়ালিটি:** রাফি ১–২ GB অনুমোদন করেছে — best quality-ই লক্ষ্য। ম্যাপ টাইল ১০৩ MB + অডিও ৫৯ MB (৫× ৬০ সেকেন্ড রেডিও লুপ) + টেক্সচার। মোট APK সাইজ Actions run-এ দেখা যাবে; ২ GB ছাড়ালে কী কাটা হয়েছে README-তে লেখা হবে।

## প্রজেক্ট গঠন

- `project.godot` — Godot 4.4.1, Mobile renderer, main scene `scenes/main.tscn`
- `tools/extract_dhaka.py` — OSM PBF → GeoJSON (streaming, Dhaka bbox)
- `tools/generate_map.py` — GeoJSON → 2 km tiles (`data/tiles/`)
- `tools/generate_textures.py` — procedural textures (asphalt, facades, water…)
- `scripts/map_loader.gd` — tile streaming + MultiMesh buildings
- `scripts/` — player, vehicles, metro_train, weapon, police/wanted, missions, radio, npc, hud/minimap, day_night, touch_controls
- `data/tiles/index.json` + `tile_*.json`, `data/missions.json`, `data/dhaka_stats.json`
- `fonts/NotoSansBengali-*.ttf` (OFL) — সব UI বাংলায়
- `.github/workflows/export.yml` — Godot 4.4.1 + export templates, headless import, Android APK + Windows export

## ফোনে টেস্ট (Rafi)

1. APK install করো → গেম খুললে ধানমন্ডি থেকে শুরু।
2. গাড়িতে উঠে 📻 রেডিও চালাও, স্টেশন বদলাও।
3. নিউ মার্কেটে যাও সকাল/সন্ধ্যায় — ভিড় দেখো; রাত ২টায় শান্ত দেখো।
4. ফার্মগেট স্টেশনে মেট্রোতে ওঠো।
5. মিশন 📋 দিয়ে ট্যাক্সি মিশন করো, গুলি করে wanted বাড়াও, লুকিয়ে কমাও।
6. `Y` দিয়ে রাত করে স্ট্রিট লাইট/হেডলাইট দেখো (PC-তে)।

## জানা সীমা (v1)

- পুলিশ গাড়ির dedicated সাদা/নীল livery এখনো নেই (সাধারণ গাড়ি + লাইট বার/সাইরেন)।
- Touch Brake বোতাম এখনো no-op (ব্রেক = জয়স্টিক পেছনে / PC-তে S)।
- বৃষ্টিতে ভেজা রাস্তার look এখনো নেই (বৃষ্টি + শব্দ আছে)।
- রেলওয়ের ভেতর/টিকিট নেই; building-এর জানালার আলো শুধু test ground-এ।
- NPC-রা জোনের কাছে ঘোরে — map-এর আসল ফুটপাত ধরে হাঁটা পরের ধাপ।
