#!/usr/bin/env python3
"""Valhalla 1.2.88 meter art: slice the HD source JPGs (AI art on black) into WoW-ready TGAs.

Usage: bake_meter_art.py SRCDIR OUTDIR
SRCDIR holds dungeonfire-frame.jpg, dungeonfire-parts.jpg, flame-sheet-4x3.jpg, arcane-ring.jpg,
arcane-energy.jpg, emberforge-frame.jpg (tools/meter-art/src/ in the repo). Every output is a 32-bit
uncompressed power-of-two TGA. Frames become 9-slice pieces (corners, edges, centre) with the outside black
keyed to alpha and the dark interior kept as a semi-opaque backdrop; glow art (flame, spark, energy) keeps its
colour on black for SetBlendMode("ADD"). The few small pieces with no source (icon ring, padlocks) are drawn here.
"""
import os, sys, math
import numpy as np
from PIL import Image
from scipy import ndimage as nd

SRC, OUT = sys.argv[1], sys.argv[2]
os.makedirs(OUT, exist_ok=True)
written = []

def load(name):
    return np.asarray(Image.open(os.path.join(SRC, name)).convert("RGB")).astype(np.float32)

def save(arr, name, size):
    im = Image.fromarray(np.clip(arr, 0, 255).astype(np.uint8), "RGBA")
    if im.size != size:
        im = im.resize(size, Image.LANCZOS)
    im.save(os.path.join(OUT, name + ".tga"), format="TGA", rle=False)
    written.append(name)

def keyed_frame(rgb, box, interior_alpha=0.9, lo=6, hi=26):
    """Outside the frame's outer box: alpha from brightness (keeps protruding emblems and ornaments, drops the
    black). Inside the box: the frame opaque, the dark interior a semi-opaque backdrop."""
    lum = rgb.max(axis=2)
    a = np.clip((lum - lo) / float(hi - lo), 0, 1)
    x0, y0, x1, y1 = box
    inner = np.zeros(lum.shape, bool)
    inner[y0:y1, x0:x1] = True
    a = np.where(inner, np.maximum(a, interior_alpha), a)
    return np.dstack([rgb, a * 255])

def glow(rgb, black=8):
    """colour on black for ADD blending: black level removed, alpha full"""
    c = np.clip((rgb - black) * 255.0 / (255 - black), 0, 255)
    return np.dstack([c, np.full(c.shape[:2], 255.0)])

def lum_alpha(rgb, lo=10, hi=60):
    lum = rgb.max(axis=2)
    a = np.clip((lum - lo) / (hi - lo), 0, 1)
    return np.dstack([rgb, a * 255])

def nine(rgba, box, c, prefix, edge_px=(512, 64), corner_px=128, mirror_right=False, clean=None):
    """9-slice: box = (x0, y0, x1, y1) outer frame; c = corner size (source px)."""
    x0, y0, x1, y1 = box
    crop = lambda a, b, cc, d: rgba[b:d, a:cc].copy()
    tl = crop(x0, y0, x0 + c, y0 + c)
    bl = crop(x0, y1 - c, x0 + c, y1)
    tr = tl[:, ::-1] if mirror_right else crop(x1 - c, y0, x1, y0 + c)
    br = bl[:, ::-1] if mirror_right else crop(x1 - c, y1 - c, x1, y1)
    top = crop(x0 + c, y0, x1 - c, y0 + c)
    bot = crop(x0 + c, y1 - c, x1 - c, y1)
    left = crop(x0, y0 + c, x0 + c, y1 - c)
    right = left[:, ::-1] if mirror_right else crop(x1 - c, y0 + c, x1, y1 - c)
    centre = crop(x0 + c, y0 + c, x1 - c, y1 - c)
    if clean:  # (a, b) source x-range of the emblem on top/bottom: fill it with copies of the clean edge left of it
        a, b = clean[0] - (x0 + c), clean[1] - (x0 + c)
        for strip in (top, bot):
            seg = strip[:, max(0, a - (b - a)):a].copy()
            w = seg.shape[1]
            x = a
            while x < b:
                n = min(w, b - x)
                strip[:, x:x + n] = seg[:, :n]
                x += n
    save(tl, prefix + "_TL", (corner_px, corner_px)); save(tr, prefix + "_TR", (corner_px, corner_px))
    save(bl, prefix + "_BL", (corner_px, corner_px)); save(br, prefix + "_BR", (corner_px, corner_px))
    save(top, prefix + "_T", edge_px); save(bot, prefix + "_B", edge_px)
    save(left, prefix + "_L", (edge_px[1], edge_px[0])); save(right, prefix + "_R", (edge_px[1], edge_px[0]))
    save(centre, prefix + "_C", (64, 64))

# ---- Dungeon Fire frame (1152x864): stone and gold, skull emblems top and bottom
DF_BOX, DF_C = (133, 70, 1033, 754), 112
df = keyed_frame(load("dungeonfire-frame.jpg"), (140, 78, 1026, 746), interior_alpha=0.9)
EMB = (386, 768)                          # the emblems' x-range
nine(df, DF_BOX, DF_C, "DF", clean=EMB)
def emblem(y0, y1, inner):
    """the emblem overlay: its part over the frame's dark interior is keyed by brightness, so only the carving stays"""
    e = df[y0:y1, EMB[0]:EMB[1]].copy()
    raw = load("dungeonfire-frame.jpg")[y0:y1, EMB[0]:EMB[1]].astype(float)
    lum = np.clip((raw.max(axis=2) - 16) / 24.0, 0, 1) * 255
    e[inner, :, 3] = np.minimum(e[inner, :, 3], lum[inner])
    return e
save(emblem(8, 132, slice(86 - 8, None)), "DF_EmblemTop", (256, 128))
save(emblem(690, 812, slice(None, 740 - 690)), "DF_EmblemBottom", (256, 128))

# ---- Ember Forge frame: iron with ember cracks; the baked-in X (top right) goes: the right side mirrors the left
ef = keyed_frame(load("emberforge-frame.jpg"), (40, 24, 1122, 828), interior_alpha=0.92)
nine(ef, (34, 18, 1128, 834), 150, "EF", mirror_right=True)

# ---- parts: parchment banner, tabs, a tintable bar strip, the spark
parts = load("dungeonfire-parts.jpg")
pk = keyed_frame(parts, (0, 0, 0, 0), interior_alpha=0.0, lo=8, hi=30)
save(pk[36:170, 100:1185], "Banner", (512, 64))
save(pk[192:281, 101:627], "TabOff", (256, 64))
save(pk[191:281, 654:1180], "TabOn", (256, 64))
bar = parts[604:654, 150:1000].mean(axis=2)
bar = bar / max(1.0, np.percentile(bar, 97)) * 255
save(np.dstack([bar, bar, bar, np.full(bar.shape, 255.0)]), "BarFill", (512, 64))
sp = parts.copy()
sp[305:372, :1097] = 0                    # the bar under the spark
spc = sp[331 - 90:331 + 90, 1114 - 90:1114 + 90].copy()
spc[:, :90] = spc[:, 179:89:-1]           # the left half (over the bar's end) mirrors the clean right half
yy, xx = np.mgrid[-90:90, -90:90]
fall = np.clip(1 - np.sqrt(xx ** 2 + yy ** 2) / 90.0, 0, 1)
keep = np.maximum(np.clip((44 - np.abs(yy)) / 10.0, 0, 1), np.clip((5 - np.abs(xx)) / 3.0, 0, 1))  # drop the next bar's edge
fall = (fall * keep)[..., None]
save(glow(spc * fall), "Spark", (128, 128))

# ---- flame: 12 frames (4x3) into a 4x4 atlas of 128x128 cells (ADD)
fl = np.pad(load("flame-sheet-4x3.jpg"), ((200, 200), (200, 200), (0, 0)))
cols = [(53, 210), (309, 461), (560, 713), (811, 965)]
rows = [(46, 312), (365, 631), (684, 950)]
atlas = np.zeros((512, 512, 4), np.float32)
for r, (ya, yb) in enumerate(rows):
    for c, (xa, xb) in enumerate(cols):
        cx = (xa + xb) // 2 + 200
        h = (yb - ya) + 8
        bot = yb + 200 + 4
        cell = fl[bot - h:bot, cx - h // 2:cx + h // 2]
        im = Image.fromarray(np.clip(cell, 0, 255).astype(np.uint8)).resize((128, 128), Image.LANCZOS)
        g = glow(np.asarray(im).astype(np.float32))
        i = r * 4 + c
        atlas[(i // 4) * 128:(i // 4) * 128 + 128, (i % 4) * 128:(i % 4) * 128 + 128] = g
save(atlas, "Flame", (512, 512))

# ---- Arcane Ring: the bronze ring (keyed by brightness) and the energy band (ADD)
ring = load("arcane-ring.jpg")
save(lum_alpha(ring[0:1024, 0:1024], 10, 50), "Ring", (512, 512))
en = load("arcane-energy.jpg")
def lum_glow(rgb, black=6):
    """alpha = brightness, colour boosted back: draws right with normal blending (the Cooldown swipe) and ADD"""
    c = np.clip((rgb - black) * 255.0 / (255 - black), 0, 255)
    a = c.max(axis=2, keepdims=True)
    col = np.where(a > 0, c * 255.0 / np.maximum(a, 1), 0)
    return np.dstack([col, a[..., 0]])
save(lum_glow(en[0:1024, 0:1024]), "Energy", (256, 256))

# ---- drawn: a gold ring for the class icons, padlocks (locked / open)
S = 128
y, x = np.mgrid[0:S, 0:S].astype(np.float32)
r = np.sqrt((x - 63.5) ** 2 + (y - 63.5) ** 2)
band = np.clip(1 - np.abs(r - 58) / 6.5, 0, 1)
shade = 0.75 + 0.35 * np.clip((63.5 - y) / 63.5, -1, 1)
inner = np.clip(1 - np.abs(r - 52.5) / 1.2, 0, 1) * 0.6
lit = np.clip(band * shade + inner * 0.3, 0, 1.2)
save(np.dstack([235 * lit, 185 * lit, 90 * lit, np.clip(band + inner, 0, 1) * 255]), "IconRing", (128, 128))

def padlock(open_):
    S = 64
    a = np.zeros((S, S)); y, x = np.mgrid[0:S, 0:S].astype(np.float32)
    body = (x > 14) & (x < 50) & (y > 28) & (y < 58)
    cx, cy = 32, 28
    rr = np.sqrt((x - cx) ** 2 + (y - cy) ** 2)
    shackle = (np.abs(rr - 11) < 3.2) & (y < cy + 1)
    if open_:
        shackle = (np.abs(np.sqrt((x - cx - 12) ** 2 + (y - cy + 4) ** 2) - 11) < 3.2) & (y < cy - 3)
    legs = ((np.abs(x - 21) < 3.2) | (np.abs(x - 43) < 3.2)) & (y >= cy) & (y < 32)
    if open_:
        legs = (np.abs(x - 43) < 3.2) & (y >= cy - 4) & (y < 32)
    hole = (np.sqrt((x - 32) ** 2 + (y - 41) ** 2) < 3.5) | ((np.abs(x - 32) < 1.5) & (y > 41) & (y < 49))
    m = (body | shackle | legs) & ~hole
    a = nd.gaussian_filter(m.astype(np.float32), 0.6)
    shade = 0.7 + 0.4 * (1 - y / S)
    return np.dstack([240 * shade, 200 * shade, 110 * shade, a * 255])
save(padlock(False), "Locked", (64, 64))
save(padlock(True), "Unlocked", (64, 64))

total = sum(os.path.getsize(os.path.join(OUT, n + ".tga")) for n in written)
print("wrote %d textures, %.2f MB" % (len(written), total / 1048576.0))
print(" ".join(written))
