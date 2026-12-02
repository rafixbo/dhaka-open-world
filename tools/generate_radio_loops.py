#!/usr/bin/env python3
"""Generate rich, longer FM-radio loops + SFX for Dhaka Open World.
Quality budget (1-2 GB game): 60 s stereo 44.1 kHz 16-bit loops per station,
each with its own scale / tempo / instrumentation (sine melody + bass +
soft pad + simple percussion). Also: bell, horn, gunshot, siren, train
rumble, city ambience, rain. No live FM, no stream URLs — all local.
Run: python3 tools/generate_radio_loops.py
"""
import math, os, struct, wave
import numpy as np

SR = 44100
BASE = os.path.dirname(os.path.dirname(os.path.abspath(__file__)))
OUT = os.path.join(BASE, "audio", "radio")
os.makedirs(OUT, exist_ok=True)
os.makedirs(os.path.join(BASE, "audio"), exist_ok=True)

def note(freq, t):
    return np.sin(2 * np.pi * freq * t)

def write_wav(path, data):
    data = np.clip(data, -1.0, 1.0)
    pcm = (data * 32767).astype(np.int16)
    if pcm.ndim == 1:
        pcm = np.stack([pcm, pcm], axis=1)
    with wave.open(path, "wb") as w:
        w.setnchannels(2)
        w.setsampwidth(2)
        w.setframerate(SR)
        w.writeframes(pcm.tobytes())
    print("wrote", path, f"{os.path.getsize(path)/1e6:.1f} MB")

def melody_loop(duration, bpm, scale, root=220.0, seed=0, pad=True, bass=True, drums=True):
    rng = np.random.default_rng(seed)
    t = np.arange(int(SR * duration)) / SR
    out = np.zeros_like(t)
    beat = 60.0 / bpm
    # Melody: pentatonic-ish walk over the scale.
    idx = len(scale) // 2
    pos = 0.0
    while pos < duration:
        step_len = beat * float(rng.choice([0.5, 1.0, 1.0, 2.0]))
        idx = int(np.clip(idx + int(rng.choice([-2, -1, -1, 1, 1, 2])), 0, len(scale) - 1))
        f = root * (2 ** (scale[idx] / 12.0))
        s = int(pos * SR)
        e = min(len(t), int((pos + step_len * 0.9) * SR))
        tt = t[s:e] - pos
        env = np.exp(-tt * 2.5) * (1 - np.exp(-tt * 60))
        # Lead: sine + soft 2nd harmonic (flute-like).
        out[s:e] += (note(f, tt) * 0.30 + note(f * 2, tt) * 0.08) * env
        # Harmony third.
        f2 = root * (2 ** (scale[(idx + 2) % len(scale)] / 12.0))
        out[s:e] += note(f2, tt) * 0.08 * env
        pos += step_len
    if bass:
        # Bass on beats 1 & 3.
        pos = 0.0
        while pos < duration:
            f = root / 2 * (2 ** (scale[0] / 12.0))
            s = int(pos * SR)
            e = min(len(t), int((pos + beat * 0.9) * SR))
            tt = t[s:e] - pos
            out[s:e] += note(f, tt) * 0.22 * np.exp(-tt * 1.5)
            pos += beat * 2
    if pad:
        for semis in (0, 7, 12):
            f = root * (2 ** (semis / 12.0))
            out += note(f, t) * 0.03 + note(f * 1.005, t) * 0.03
    if drums:
        # Soft hat tick every beat, low thump every 2 beats.
        pos = 0.0
        while pos < duration:
            s = int(pos * SR)
            e = min(len(t), s + int(0.05 * SR))
            out[s:e] += rng.normal(0, 0.05, e - s)
            pos += beat
    # Gentle fade in/out so the loop is seamless-ish.
    fade = int(SR * 0.5)
    out[:fade] *= np.linspace(0, 1, fade)
    out[-fade:] *= np.linspace(1, 0, fade)
    return out

STATIONS = [
    ("dhaka_fm_904.wav", 100, [0, 2, 4, 7, 9], 220.0, 1),   # major, bright pop
    ("furti_880.wav", 122, [0, 3, 5, 7, 10], 196.0, 2),     # minor, upbeat adda
    ("today_896.wav", 80, [0, 2, 5, 7], 174.0, 3),          # calm talk-bed
    ("bhumi_928.wav", 88, [0, 3, 5, 7, 10], 164.0, 4),     # folk / Bhatiali
    ("music_940.wav", 128, [0, 2, 4, 7, 9, 12], 233.0, 5), # dance / city beat
]
for fname, bpm, scale, root, seed in STATIONS:
    write_wav(os.path.join(OUT, fname), melody_loop(60.0, bpm, scale, root, seed))

def tone(path, dur, fn):
    t = np.arange(int(SR * dur)) / SR
    write_wav(path, fn(t))

# Rickshaw bell: bright "tring-tring" (two strikes of 1568 + 2093 Hz).
def bell(t):
    out = np.zeros_like(t)
    for start in (0.0, 0.35):
        s = int(start * SR); e = min(len(t), s + int(0.3 * SR))
        tt = t[s:e] - start
        out[s:e] += (np.sin(2*np.pi*1568*tt) + np.sin(2*np.pi*2093*tt)) * 0.4 * np.exp(-tt*12)
    return out
tone(os.path.join(BASE, "audio", "bell.wav"), 0.8, bell)

# Car horn: two-tone 370 + 466 Hz.
tone(os.path.join(BASE, "audio", "horn.wav"), 0.7,
     lambda t: (np.sin(2*np.pi*370*t) + np.sin(2*np.pi*466*t)) * 0.35 * np.minimum(1, t*40))

# Gunshot: noise burst + low thump.
def gun(t):
    rng = np.random.default_rng(7)
    return rng.normal(0, 0.9, len(t)) * np.exp(-t*55) + np.sin(2*np.pi*90*t) * 0.5 * np.exp(-t*30)
tone(os.path.join(BASE, "audio", "gunshot.wav"), 0.35, gun)

# Police siren: 2 s wail 600 -> 1200 Hz (loops in-game).
tone(os.path.join(BASE, "audio", "siren.wav"), 2.0,
     lambda t: np.sin(2*np.pi*(600 + 600*np.abs(np.sin(np.pi*t)))*t) * 0.3)

# Train rumble: filtered noise + rhythmic clack.
def train(t):
    rng = np.random.default_rng(11)
    n = rng.normal(0, 0.25, len(t))
    out = np.convolve(n, np.ones(40)/40, mode="same")
    for start in np.arange(0, len(t)/SR, 0.55):
        s = int(start*SR); e = min(len(t), s+int(0.05*SR))
        out[s:e] += 0.5
    return out
tone(os.path.join(BASE, "audio", "train.wav"), 4.0, train)

# City ambience: soft brown-ish noise + distant horns (30 s loop).
def ambience(t):
    rng = np.random.default_rng(21)
    n = rng.normal(0, 0.08, len(t))
    out = np.convolve(n, np.ones(400)/400, mode="same")
    for start in (4.0, 13.0, 22.0):
        s = int(start*SR); e = min(len(t), s+int(0.4*SR))
        tt = t[s:e]-start
        out[s:e] += (np.sin(2*np.pi*370*tt)+np.sin(2*np.pi*466*tt))*0.08*np.exp(-tt*4)
    return out
tone(os.path.join(BASE, "audio", "city_ambience.wav"), 30.0, ambience)

# Rain: steady filtered noise (10 s loop).
def rain(t):
    rng = np.random.default_rng(31)
    n = rng.normal(0, 0.35, len(t))
    return np.convolve(n, np.ones(12)/12, mode="same")
tone(os.path.join(BASE, "audio", "rain.wav"), 10.0, rain)
print("done")
