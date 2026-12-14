#!/usr/bin/env python3
"""Bake Valhalla 1.2.88 meter art (original, generated on the box; no game art copied).
Usage: bake_meter_art.py OUTDIR [PREVIEWDIR]"""
import os, sys, math
import numpy as np
from PIL import Image

OUT = sys.argv[1]; PREV = sys.argv[2] if len(sys.argv) > 2 else None
os.makedirs(OUT, exist_ok=True)
rng = np.random.default_rng(1288)

def save(arr, name):
    a = np.clip(arr, 0, 255).astype(np.uint8)
    Image.fromarray(a, "RGBA").save(os.path.join(OUT, name + ".tga"), format="TGA", rle=False)
    if PREV:
        os.makedirs(PREV, exist_ok=True)
        im = Image.fromarray(a, "RGBA"); bg = Image.new("RGBA", im.size, (40, 40, 48, 255)); bg.alpha_composite(im)
        bg.convert("RGB").save(os.path.join(PREV, name + ".png"))

def fbm(w, h, oct=5, seed=0, tile=True):
    r = np.random.default_rng(seed); out = np.zeros((h, w)); amp = 1.0; tot = 0
    for o in range(oct):
        n = 2 ** (o + 2)
        g = r.random((n, n))
        img = Image.fromarray((g * 255).astype(np.uint8)).resize((w, h), Image.BICUBIC)
        out += np.asarray(img, float) / 255 * amp; tot += amp; amp *= 0.5
    return out / tot

def rgba(h, w): return np.zeros((h, w, 4), float)

# ---- Flame: 4x4 flipbook of 64x64, Fireplace-style tongues (yellow core, orange edge), 16-frame loop
FW = 64; FR = 16
noise = fbm(128, 128, 5, 3)
flame = rgba(256, 256)
yy, xx = np.mgrid[0:FW, 0:FW].astype(float)
u = (xx - 31.5) / 32.0; v = 1 - yy / 63.0          # v=0 bottom, 1 top
for f in range(FR):
    t = f / FR * 2 * math.pi
    ny = ((yy * 1.0 + f * 128 / FR * 2) % 128).astype(int)   # noise scrolls up 2x per loop (seamless)
    nx = ((xx * 1.6 + 8 * math.sin(t)) % 128).astype(int)
    n = noise[ny, nx]
    # three tongues licking slowly
    width = np.zeros_like(u)
    for k, (cx, amp, ph, hgt) in enumerate([(-0.36, 0.36, 0.0, 0.72), (0.0, 0.55, 2.1, 0.97), (0.38, 0.34, 4.2, 0.64), (-0.15, 0.3, 3.3, 0.5), (0.18, 0.3, 1.2, 0.55)]):
        sway = cx + 0.08 * np.sin(t + ph + v * 3.0) * v
        h = hgt * (0.9 + 0.1 * math.sin(t * 1 + ph))
        prof = amp * np.clip(1 - v / h, 0, 1) ** 0.7
        width = np.maximum(width, prof - np.abs(u - sway))
    heat = np.clip(width * 2.6, 0, 1) * (0.55 + 0.9 * n)
    heat = np.clip(heat, 0, 1)
    heat *= np.clip(v * 6, 0, 1)
    a = np.clip(heat * 2.2, 0, 1) * (width > 0)
    r = 255 * np.clip(0.6 + heat * 0.8, 0, 1)
    g = 255 * np.clip(heat * 1.25 - 0.1, 0, 1) ** 1.2
    b = 255 * np.clip(heat * 2 - 1.3, 0, 1)
    cell = np.dstack([r, g, b, a * 255])
    cy, cxp = (f // 4) * FW, (f % 4) * FW
    flame[cy:cy + FW, cxp:cxp + FW] = cell
save(flame, "Flame")

# ---- Spark: soft star glow, white (tinted in game, ADD)
S = 64; y, x = np.mgrid[0:S, 0:S].astype(float); dx = (x - 31.5) / 31.5; dy = (y - 31.5) / 31.5
rad = np.sqrt(dx * dx + dy * dy)
core = np.exp(-rad * rad * 18)
rays = np.exp(-np.abs(dx) * 22) * np.exp(-np.abs(dy) * 2.2) + np.exp(-np.abs(dy) * 22) * np.exp(-np.abs(dx) * 2.2)
glow = np.exp(-rad * 3.5) * 0.45
al = np.clip(core + rays * 0.8 + glow, 0, 1) * np.clip(1 - rad, 0, 1)
save(np.dstack([np.full_like(al, 255), np.full_like(al, 255), np.full_like(al, 255), al * 255]), "Spark")

# ---- Stone: dark carved stone, 256x128 (frame + well material)
n1 = fbm(256, 128, 6, 11); n2 = fbm(256, 128, 3, 12)
cracks = np.clip(1 - np.abs(n2 - 0.5) * 40, 0, 1) * 0.5
base = 30 + n1 * 45 - cracks * 25
save(np.dstack([base * 1.0, base * 0.96, base * 0.9, np.full_like(base, 255)]), "Stone")

# ---- Iron: dark iron plate with rivets, 256x128
n1 = fbm(256, 128, 6, 21); y, x = np.mgrid[0:128, 0:256].astype(float)
base = 26 + n1 * 30
for cx in range(16, 256, 48):
    for cy in (10, 117):
        d = np.sqrt((x - cx) ** 2 + (y - cy) ** 2)
        base += np.clip(1 - d / 5, 0, 1) * 60 - np.clip(1 - np.abs(d - 5.5) / 1.2, 0, 1) * 15
save(np.dstack([base * 1.0, base * 1.02, base * 1.08, np.full_like(base, 255)]), "Iron")

# ---- Embers: glowing seams on transparent, 256x64 (ADD)
n = fbm(256, 64, 4, 31); n2 = fbm(256, 64, 5, 32)
seam = np.clip(1 - np.abs(n - 0.5) * 22, 0, 1) * np.clip((n2 - 0.35) * 3, 0, 1)
save(np.dstack([np.full_like(seam, 255), 110 + seam * 120, 20 + seam * 30, seam * 255]), "Embers")

# ---- Parchment header, 256x64, torn edges
n = fbm(256, 64, 6, 41); y, x = np.mgrid[0:64, 0:256].astype(float)
edge = fbm(256, 64, 4, 42)
mx = np.minimum(np.minimum(x, 255 - x), np.minimum(y, 63 - y) * 4)
al = np.clip((mx - 4 - edge * 10) / 3, 0, 1)
tone = 0.75 + n * 0.3 - np.clip(1 - mx / 30, 0, 1) * 0.25
save(np.dstack([215 * tone, 190 * tone, 140 * tone, al * 255]), "Parchment")

# ---- Gold corner bracket 64x64 (top-left orientation; flipped by texcoords)
y, x = np.mgrid[0:64, 0:64].astype(float); n = fbm(64, 64, 4, 51)
arm = ((x < 12) & (y < 60)) | ((y < 12) & (x < 60))
inner = ((x > 3) & (x < 9) & (y > 3) & (y < 56)) | ((y > 3) & (y < 9) & (x > 3) & (x < 56))
d = np.sqrt((x - 16) ** 2 + (y - 16) ** 2); boss = d < 9
al = (arm | boss).astype(float)
lum = np.where(inner | (d < 5), 1.0, 0.65) * (0.8 + n * 0.4)
save(np.dstack([235 * lum, 180 * lum, 80 * lum, al * 255]), "Corner")

# ---- Emblem 64x64: carved stone skull-shield for the top centre
y, x = np.mgrid[0:64, 0:64].astype(float); n = fbm(64, 64, 4, 61)
shield = (np.abs(x - 31.5) < 26 - np.clip(y - 34, 0, 99) * 0.9) & (y > 4) & (y < 62)
skull = ((x - 31.5) ** 2 / 15 ** 2 + (y - 28) ** 2 / 14 ** 2) < 1
jaw = (np.abs(x - 31.5) < 9) & (y > 36) & (y < 46)
eyes = (((x - 25) ** 2 + (y - 28) ** 2) < 16) | (((x - 38) ** 2 + (y - 28) ** 2) < 16)
lum = np.where(shield, 70 + n * 40, 0)
lum = np.where(skull | jaw, 150 + n * 50, lum); lum = np.where(eyes, 15, lum)
save(np.dstack([lum, lum * 0.95, lum * 0.88, (shield | skull | jaw).astype(float) * 255]), "Emblem")

# ---- Ring track 256x256: bronze rim + dark well + rune ticks (centre transparent)
S = 256; y, x = np.mgrid[0:S, 0:S].astype(float); dx = x - 127.5; dy = y - 127.5
r = np.sqrt(dx * dx + dy * dy); ang = np.arctan2(dy, dx); n = fbm(S, S, 5, 71)
rim = np.clip(1 - np.abs(r - 118) / 8, 0, 1)
inner_rim = np.clip(1 - np.abs(r - 84) / 3, 0, 1)
well = ((r > 86) & (r < 112)).astype(float)
ticks = ((np.abs(np.sin(ang * 20)) > 0.97) & (r > 106) & (r < 112)).astype(float)
R = rim * (150 + n * 60) + inner_rim * 140 + well * 12 + ticks * 140
G = rim * (110 + n * 40) + inner_rim * 100 + well * 8 + ticks * 80
B = rim * (55 + n * 20) + inner_rim * 60 + well * 22 + ticks * 230
A = np.clip(rim + inner_rim + well * 0.92 + ticks, 0, 1)
save(np.dstack([R, G, B, A * 255]), "RingTrack")

# ---- Ring segment 128x128: one wedge pointing up (white; tinted, rotated in game). 40 segments = 9 deg; wedge 7.2 deg
S = 128; y, x = np.mgrid[0:S, 0:S].astype(float); dx = x - 63.5; dy = 63.5 - y
r = np.sqrt(dx * dx + dy * dy) / 63.5 * 128; ang = np.degrees(np.arctan2(dx, dy))
wedge = np.clip(1 - (np.abs(ang) - 3.0) / 0.8, 0, 1) * np.clip(1 - np.abs(r - 99) / 12, 0, 1)
save(np.dstack([np.full_like(r, 255), np.full_like(r, 255), np.full_like(r, 255), wedge * 255]), "RingSeg")

# ---- Glow 128x128: soft violet halo ring (ADD)
r = np.sqrt((x - 63.5) ** 2 + (y - 63.5) ** 2) / 63.5
g = np.exp(-((r - 0.78) / 0.14) ** 2) + np.exp(-r * 2.5) * 0.25
save(np.dstack([np.full_like(r, 190), np.full_like(r, 120), np.full_like(r, 255), np.clip(g, 0, 1) * 255]), "Glow")
print("baked", sorted(os.listdir(OUT)))
