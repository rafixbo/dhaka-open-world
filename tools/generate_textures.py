#!/usr/bin/env python3
"""
generate_textures.py — Procedural Dhaka map textures (PIL, no external assets).

Quality note (Rafi: 1-2 GB game is OK, best quality first): the map uses
real texture detail instead of flat colours — noisy asphalt, paver
sidewalks, grass, water, and six facade variants with window grids,
floor bands, balconies and grime. Textures are small (256x512 / 512x512)
and shared across the whole city, so they cost a few MB total while the
tile streaming in map_loader.gd keeps runtime memory bounded.

Output: scenes/map/textures/*.png
Run with system python3 (has PIL):  python3 tools/generate_textures.py
"""
import os
import random
import sys

from PIL import Image, ImageDraw

OUT = os.path.expanduser("~/workspace/dhaka-open-world/scenes/map/textures")
random.seed(20261202)


def noise(img, amount, mono=True):
    px = img.load()
    w, h = img.size
    for y in range(h):
        for x in range(w):
            r, g, b = px[x, y][:3]
            n = random.randint(-amount, amount)
            px[x, y] = (max(0, min(255, r + n)), max(0, min(255, g + n)),
                        max(0, min(255, b + n)))
    return img


def ground_base():
    img = Image.new("RGB", (512, 512), (122, 116, 100))
    d = ImageDraw.Draw(img)
    for _ in range(900):
        x, y = random.randint(0, 511), random.randint(0, 511)
        s = random.randint(2, 14)
        c = random.choice([(110, 104, 90), (134, 128, 112), (100, 110, 88),
                           (140, 132, 110)])
        d.ellipse([x, y, x + s, y + s], fill=c)
    return noise(img, 8)


def asphalt():
    img = Image.new("RGB", (512, 512), (58, 58, 62))
    d = ImageDraw.Draw(img)
    for _ in range(2600):
        x, y = random.randint(0, 511), random.randint(0, 511)
        c = random.randint(40, 85)
        d.point((x, y), fill=(c, c, c + 4))
    for _ in range(24):  # patches / repairs
        x, y = random.randint(0, 480), random.randint(0, 480)
        w, h = random.randint(20, 90), random.randint(12, 50)
        c = random.randint(44, 66)
        d.rectangle([x, y, x + w, y + h], fill=(c, c, c + 3))
    return noise(img, 6)


def sidewalk():
    img = Image.new("RGB", (512, 512), (168, 160, 144))
    d = ImageDraw.Draw(img)
    s = 64
    for y in range(0, 512, s):
        for x in range(0, 512, s):
            c = random.randint(150, 180)
            d.rectangle([x + 2, y + 2, x + s - 2, y + s - 2], fill=(c, c - 6, c - 18))
    return noise(img, 7)


def grass():
    img = Image.new("RGB", (512, 512), (86, 128, 62))
    d = ImageDraw.Draw(img)
    for _ in range(5200):
        x, y = random.randint(0, 511), random.randint(0, 511)
        g = random.randint(100, 165)
        d.point((x, y), fill=(random.randint(55, 95), g, random.randint(40, 70)))
    for _ in range(40):
        x, y = random.randint(0, 500), random.randint(0, 500)
        d.ellipse([x, y, x + 22, y + 14], fill=(70, 110, 52))
    return noise(img, 8)


def water():
    img = Image.new("RGB", (256, 256), (38, 96, 128))
    d = ImageDraw.Draw(img)
    for _ in range(26):  # soft wave bands
        y = random.randint(0, 255)
        c = random.randint(50, 80)
        d.line([(0, y), (256, y + random.randint(-8, 8))], fill=(c, 110 + c, 150), width=3)
    for _ in range(500):
        x, y = random.randint(0, 255), random.randint(0, 255)
        c = random.randint(90, 140)
        d.point((x, y), fill=(c - 40, c, c + 30))
    return noise(img, 6)


def facade(base, win, frame, label, shop=False):
    """256x512 facade: 4 floors x 3 windows, floor bands, grime at bottom.
    BoxMesh maps the whole texture to each face, so windows stretch with
    the building — a deliberate stylised look, not photoreal."""
    img = Image.new("RGB", (256, 512), base)
    d = ImageDraw.Draw(img)
    # subtle vertical grime streaks
    for _ in range(28):
        x = random.randint(0, 255)
        d.line([(x, random.randint(0, 200)), (x, 512)], fill=(0, 0, 0), width=2)
    # floor bands
    for fy in (0, 128, 256, 384):
        d.rectangle([0, fy, 256, fy + 5], fill=frame)
    # windows: 3 per floor
    for floor in range(4):
        y0 = floor * 128 + 26
        for col in range(3):
            x0 = 18 + col * 78
            d.rectangle([x0, y0, x0 + 46, y0 + 62], fill=frame)
            d.rectangle([x0 + 4, y0 + 4, x0 + 42, y0 + 58], fill=win)
            # glass shine
            d.polygon([(x0 + 6, y0 + 56), (x0 + 20, y0 + 6), (x0 + 30, y0 + 6),
                       (x0 + 14, y0 + 56)], fill=(200, 220, 235))
            # balcony rail under some windows
            if (floor + col) % 2 == 0:
                for ry in range(y0 + 66, y0 + 80, 5):
                    d.line([(x0, ry), (x0 + 46, ry)], fill=(40, 40, 40), width=2)
    if shop:
        # ground-floor shop front: shutter + sign band
        d.rectangle([0, 384, 256, 512], fill=(52, 44, 38))
        d.rectangle([0, 392, 256, 428], fill=(196, 42, 60))
        d.rectangle([10, 436, 246, 500], fill=(70, 66, 60))
        for sx in range(16, 246, 14):
            d.line([(sx, 436), (sx, 500)], fill=(48, 44, 40), width=3)
    else:
        # plain ground floor with door
        d.rectangle([104, 440, 152, 512], fill=(48, 40, 34))
    return noise(img, 5)


def main():
    os.makedirs(OUT, exist_ok=True)
    jobs = [
        ("ground_base.png", ground_base),
        ("asphalt.png", asphalt),
        ("sidewalk.png", sidewalk),
        ("grass.png", grass),
        ("water.png", water),
        ("facade_concrete.png", lambda: facade((196, 188, 168), (70, 90, 110), (120, 112, 96), "concrete")),
        ("facade_brick.png", lambda: facade((158, 74, 56), (60, 80, 100), (110, 50, 38), "brick")),
        ("facade_yellow.png", lambda: facade((217, 180, 74), (70, 100, 120), (170, 140, 50), "yellow")),
        ("facade_green.png", lambda: facade((94, 125, 90), (220, 225, 200), (66, 92, 64), "green")),
        ("facade_blue.png", lambda: facade((74, 110, 138), (30, 50, 70), (52, 82, 104), "blue")),
        ("facade_shop.png", lambda: facade((201, 162, 39), (70, 90, 110), (150, 120, 30), "shop", shop=True)),
    ]
    total = 0
    for name, fn in jobs:
        img = fn()
        path = os.path.join(OUT, name)
        img.save(path, optimize=True)
        size = os.path.getsize(path)
        total += size
        print(f"{name}: {img.size[0]}x{img.size[1]} {size/1024:.0f} KB")
    print(f"total textures: {total/1e6:.2f} MB in {OUT}")
    return 0


if __name__ == "__main__":
    sys.exit(main())
