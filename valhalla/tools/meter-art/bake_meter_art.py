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

def nine(rgba, box, c, prefix, edge_px=(512, 64), corner_px=128, mirror_right=False, clean=None, centre_px=(64, 64)):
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
    if centre_px:
        save(centre, prefix + "_C", centre_px)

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
ring_a = lum_alpha(ring[0:1024, 0:1024], 20, 60)   # (the art's near-black backdrop drops out)
# the floating rune glyphs around the ring, cut from the Arcane Ring concept board (purple on black) and laid into
# the ring texture's empty margin: same art, no new texture. The concept's ring (centre 347,426; its gems 257-270 px
# out) is this ring at 1/1.36 (centre 512,486 here), so the runes land where the concept has them.
c2 = load("concept-2-arcanering.jpg")
CX, CY, K, TCX, TCY = 347.0, 426.0, 1.36, 512.0, 486.0
rr, gg, bb = c2[..., 0], c2[..., 1], c2[..., 2]
ra = np.clip(((bb - gg) - 25) / 50.0, 0, 1) * np.clip(((rr - gg) - 5) / 35.0, 0, 1)
yy, xx = np.mgrid[0:c2.shape[0], 0:c2.shape[1]]
ra[np.hypot(xx - CX, yy - CY) < 292] = 0          # not the ring, its gems or the energy inside it
ra[(xx > 640) | (yy < 80)] = 0                    # not the Top Threat panel or the tabs
rc = np.clip(c2 * 1.7, 0, 255)                    # (brighter: they glow in the concept)
runes = Image.fromarray(np.dstack([rc, ra * 255]).astype(np.uint8), "RGBA").transform(
    (1024, 1024), Image.AFFINE, (1 / K, 0, CX - TCX / K, 0, 1 / K, CY - TCY / K), resample=Image.BICUBIC)
runes = np.asarray(runes).astype(np.float32)
fa, ba_ = runes[..., 3:4] / 255, ring_a[..., 3:4] / 255
oa = fa + ba_ * (1 - fa)
ring_rgb = (runes[..., :3] * fa + ring_a[..., :3] * ba_ * (1 - fa)) / np.maximum(oa, 1e-6)
save(np.dstack([ring_rgb, oa * 255]), "Ring", (512, 512))
en = load("arcane-energy.jpg")
def lum_glow(rgb, black=6):
    """alpha = brightness, colour boosted back: draws right with normal blending (the Cooldown swipe) and ADD"""
    c = np.clip((rgb - black) * 255.0 / (255 - black), 0, 255)
    a = c.max(axis=2, keepdims=True)
    col = np.where(a > 0, c * 255.0 / np.maximum(a, 1), 0)
    return np.dstack([col, a[..., 0]])
save(lum_glow(en[0:1024, 0:1024]), "Energy", (256, 256))

# ---- drawn: a gold ring for the class icons, padlocks (locked / open)
# ---- drawn: padlocks (locked / open)
# ---- the red gem at the foot of Dungeon Fire's pull line, cut from its concept board
c1 = load("concept-1-dungeonfire.jpg")[706:762, 861:917]
gy, gx = np.mgrid[0:56, 0:56]
diamond = np.clip((25.0 - (np.abs(gx - 28) + np.abs(gy - 27))) / 3.0, 0, 1)
ga = np.clip((c1[..., 0] - 35) / 90.0, 0, 1) * diamond
save(np.dstack([np.clip(c1 * 1.15, 0, 255), ga * 255]), "Gem", (64, 64))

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

# ---- Ember Forge's ember cracks alone, for an additive glow pass over the frame (stronger cracks)
efr = load("emberforge-frame.jpg")
hot = np.clip((efr[..., 0] - efr[..., 1] * 1.25 - 12) / 50.0, 0, 1)[..., None]
efg = np.dstack([np.clip(efr * hot * 1.6, 0, 255), np.full(hot.shape[:2], 255.0)])
nine(efg, (34, 18, 1128, 834), 150, "EFG", edge_px=(256, 32), corner_px=64, mirror_right=True, centre_px=None)

# ---- class emblems (3x3 sheet): round, gold-ringed; circular alpha
CLASS_GRID = [["WARRIOR", "PALADIN", "HUNTER"], ["ROGUE", "PRIEST", "SHAMAN"], ["MAGE", "WARLOCK", "DRUID"]]
EMB_BOX = {(0, 0): (23, 15, 321, 318), (0, 1): (361, 14, 658, 318), (0, 2): (699, 15, 995, 319),
           (1, 0): (23, 349, 321, 669), (1, 1): (361, 349, 658, 669), (1, 2): (699, 349, 995, 669),
           (2, 0): (23, 690, 320, 987), (2, 1): (361, 690, 657, 987), (2, 2): (698, 690, 994, 987)}
cem = load("class-emblems-3x3.jpg")
for (rr, cc), (x0, y0, x1, y1) in EMB_BOX.items():
    cx, cy = (x0 + x1) / 2.0, (y0 + y1) / 2.0
    rad = min(x1 - x0, y1 - y0) / 2.0 + 1
    half = int(rad + 2)
    crop = cem[int(cy) - half:int(cy) + half, int(cx) - half:int(cx) + half]
    yy, xx = np.mgrid[0:crop.shape[0], 0:crop.shape[1]].astype(np.float32)
    d = np.sqrt((xx - (cx - int(cx) + half)) ** 2 + (yy - (cy - int(cy) + half)) ** 2)
    a = np.clip(rad - d, 0, 1) * 255
    save(np.dstack([crop, a]), "Class_" + CLASS_GRID[rr][cc], (128, 128))

# ---- bar fill from the rich strips: each strip's texture (grain, highlight, bevel) relative to its own colour,
# averaged into one neutral strip to tint per class
bars = load("bars-rich.jpg")
strips = [(71, 159), (196, 279), (312, 395), (428, 510), (544, 626)]
H = 80
acc = np.zeros((H, 1140), np.float32)
for ya, yb in strips:
    st = bars[ya:yb, 70:1210].mean(axis=2)
    st = np.asarray(Image.fromarray(st.astype(np.float32), "F").resize((1140, H), Image.BILINEAR))
    col = nd.uniform_filter1d(st.mean(axis=0), 151, mode="nearest")      # the strip's left-right lighting
    acc += st / np.maximum(col, 1)[None, :]
acc /= len(strips)
row = acc.mean(axis=1, keepdims=True)                                     # the bevel (top light, dark lip)
grain = acc / row
bev = 1 + (row / np.median(row) - 1) * 2.2                               # a stronger bevel: painted, not flat
shade = np.linspace(1.08, 0.82, H)[:, None]                              # light from above
fill = np.clip(205 * bev * shade * (1 + (grain - 1) * 2.0), 0, 255)
save(np.dstack([fill, fill, fill, np.full(fill.shape, 255.0)]), "BarFill", (512, 64))

total = sum(os.path.getsize(os.path.join(OUT, n + ".tga")) for n in written)
print("wrote %d textures, %.2f MB" % (len(written), total / 1048576.0))
print(" ".join(written))
