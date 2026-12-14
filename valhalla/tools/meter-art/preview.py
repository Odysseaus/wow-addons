#!/usr/bin/env python3
"""Box-only preview renderer for Valhalla's Threat & DPS Meter.

Composites the shipped TGAs (Valhalla/Meter/Media) at the layout in Valhalla/Meter/Layout.lua with example data,
mirroring Meter/View.lua's anchoring, so the art can be judged before an install.
Usage: preview.py VALHALLA_ADDON_DIR OUTDIR [lua]
Not shipped and never run on the Mac. Fonts are stand-ins (Cinzel / Marcellus for MORPHEUS / FRIZQT__). The Valhalla
theme's heavy bronze art is the game's atlases (extracted earlier, /workspace/valhalla/v042-data/pieces: arg 4).
"""
import json, math, os, subprocess, sys
import numpy as np
from PIL import Image, ImageDraw, ImageFont, ImageChops, ImageFilter

ADDON, OUT = sys.argv[1], sys.argv[2]
LUA = sys.argv[3] if len(sys.argv) > 3 else "lua"
HERE = os.path.dirname(os.path.abspath(__file__))
L = json.loads(subprocess.check_output([LUA, os.path.join(HERE, "layout_json.lua"), os.path.join(ADDON, "Meter", "Layout.lua")]))
MEDIA = os.path.join(ADDON, "Meter", "Media")
S = 2  # render scale (a high-DPI look; the game draws the same art at its UI scale)
G = "/usr/share/fonts/truetype/sand-box/google/"
def fpath(*names):
    for n in names:
        for root, _, files in os.walk(G):
            if n in files:
                return os.path.join(root, n)
    return None
TITLE_FONT = fpath("Cinzel-Bold.ttf", "Cinzel[wght].ttf", "Marcellus-Regular.ttf")   # stands in for MORPHEUS.TTF
BODY_FONT = fpath("Marcellus-Regular.ttf", "EBGaramond-SemiBold.ttf", "DejaVuSans.ttf")  # stands in for FRIZQT__.TTF
NUM_FONT = fpath("Marcellus-Regular.ttf", "DejaVuSans-Bold.ttf")
_tex = {}
def tex(name):
    if name not in _tex:
        _tex[name] = Image.open(os.path.join(MEDIA, name + ".tga")).convert("RGBA")
    return _tex[name]
def font(path, size):
    return ImageFont.truetype(path, int(size * S))

CLASS = {"WARRIOR": (0.78, 0.61, 0.43), "MAGE": (0.25, 0.78, 0.92), "ROGUE": (1.0, 0.96, 0.41), "WARLOCK": (0.53, 0.53, 0.93),
         "HUNTER": (0.67, 0.83, 0.45), "PRIEST": (1.0, 1.0, 1.0), "PALADIN": (0.96, 0.55, 0.73), "DRUID": (1.0, 0.49, 0.04), "SHAMAN": (0.0, 0.44, 0.87)}
PULL = 100  # scaled threat %: whoever reaches it takes aggro (the tank sits at 100) - View.lua's PULL_AT
SAMPLE = [("Thargan", "WARRIOR"), ("You", "MAGE"), ("Vexxin", "ROGUE"), ("Malzerek", "WARLOCK"), ("Korrash", "HUNTER"), ("Seliora", "PRIEST")]
THREAT = [(100, 1742), (86, 1498), (78, 1359), (64, 1115), (51, 888), (32, 557)]
DPS = [(1820, 109200), (1610, 96600), (1207, 72400), (982, 58900), (885, 53100), (630, 37800)]

def short(v):
    """D.Short"""
    if v >= 1e6: return "%.1fM" % (v / 1e6)
    if v >= 1e5: return "%.0fk" % (v / 1e3)
    if v >= 1e3: return "%.1fk" % (v / 1e3)
    return "%d" % v

def C(*v):
    return tuple(int(round(x * 255)) for x in v)

class Canvas:
    def __init__(self, w, h, bg=(10, 8, 7)):
        self.w, self.h = w, h
        self.img = Image.new("RGBA", (w * S, h * S), bg + (255,))
    def put(self, im, x, y, w, h, tint=None, alpha=1.0, add=False, crop=None, flipx=False):
        if w <= 0 or h <= 0:
            return
        if crop:
            W, H = im.size
            im = im.crop((int(crop[0] * W), int(crop[2] * H), int(crop[1] * W), int(crop[3] * H)))
        if flipx:
            im = im.transpose(Image.FLIP_LEFT_RIGHT)
        im = im.resize((max(1, int(round(w * S))), max(1, int(round(h * S)))), Image.LANCZOS)
        if tint:
            r, g, b, a = im.split()
            r = r.point(lambda v: int(v * tint[0])); g = g.point(lambda v: int(v * tint[1])); b = b.point(lambda v: int(v * tint[2]))
            im = Image.merge("RGBA", (r, g, b, a))
        if alpha < 1:
            im.putalpha(im.split()[3].point(lambda v: int(v * alpha)))
        X, Y = int(round(x * S)), int(round(y * S))
        if add:  # SetBlendMode("ADD"): dst + src*alpha
            r, g, b, a = im.split()
            src = Image.merge("RGB", (r, g, b))
            src = ImageChops.multiply(src, Image.merge("RGB", (a, a, a)))
            region = (X, Y, X + im.size[0], Y + im.size[1])
            # (on this layer's transparent pixels: light with a matching alpha, so it adds onto what lies below)
            base = np.asarray(self.img.crop(region), dtype=np.float32) / 255
            add = np.asarray(src, dtype=np.float32) / 255
            ba = base[..., 3:4]
            lit = base[..., :3] * ba + add                      # premultiplied: dst + src*alpha
            oa = np.clip(np.maximum(ba, lit.max(axis=2, keepdims=True)), 0, 1)
            rgb = np.clip(lit / np.maximum(oa, 1e-6), 0, 1)
            out = np.concatenate([rgb, oa], axis=2)
            self.img.paste(Image.fromarray((out * 255 + 0.5).astype(np.uint8), "RGBA"), region[:2])
        else:
            self.img.alpha_composite(im, (X, Y)) if X >= 0 and Y >= 0 else self._paste_clip(im, X, Y)
    def _paste_clip(self, im, X, Y):
        layer = Image.new("RGBA", self.img.size, (0, 0, 0, 0))
        layer.paste(im, (X, Y))
        self.img.alpha_composite(layer)
    def rect(self, x, y, w, h, col, alpha=1.0):
        layer = Image.new("RGBA", self.img.size, (0, 0, 0, 0))
        ImageDraw.Draw(layer).rectangle([x * S, y * S, (x + w) * S - 1, (y + h) * S - 1], fill=C(*col) + (int(alpha * 255),))
        self.img.alpha_composite(layer)
    def outline(self, x, y, w, h, col, width=1, alpha=1.0, glow=0):
        layer = Image.new("RGBA", self.img.size, (0, 0, 0, 0))
        ImageDraw.Draw(layer).rectangle([x * S, y * S, (x + w) * S - 1, (y + h) * S - 1], outline=C(*col) + (int(alpha * 255),), width=int(width * S))
        if glow:
            g = layer.filter(ImageFilter.GaussianBlur(glow * S))
            self.img.alpha_composite(g); self.img.alpha_composite(g)
        self.img.alpha_composite(layer)
    def text(self, s, x, y, fnt, col, anchor="lm", shadow=None, outline=0):
        d = ImageDraw.Draw(self.img)
        X, Y = x * S, y * S
        if shadow:
            sc, ox, oy, sa = shadow
            layer = Image.new("RGBA", self.img.size, (0, 0, 0, 0))
            ImageDraw.Draw(layer).text((X + ox * S, Y + oy * S), s, font=fnt, fill=C(*sc) + (int(sa * 255),), anchor=anchor)
            self.img.alpha_composite(layer)
        if outline:
            d.text((X, Y), s, font=fnt, fill=C(*col), anchor=anchor, stroke_width=int(outline * S), stroke_fill=(0, 0, 0, 255))
        else:
            d.text((X, Y), s, font=fnt, fill=C(*col), anchor=anchor)


def nine(cv, prefix, x, y, w, h, c, tint=None, alpha=1.0, center=True, add=False):
    """View.lua's Nine: corners c x c, edges c thick between them, the centre inside"""
    t = lambda k: tex(prefix + "_" + k)
    put = lambda k, *a: cv.put(t(k), *a, tint=tint, alpha=alpha, add=add)
    if center:
        put("C", x + c, y + c, w - 2 * c, h - 2 * c)
    put("T", x + c, y, w - 2 * c, c); put("B", x + c, y + h - c, w - 2 * c, c)
    put("L", x, y + c, c, h - 2 * c); put("R", x + w - c, y + c, c, h - 2 * c)
    put("TL", x, y, c, c); put("TR", x + w - c, y, c, c); put("BL", x, y + h - c, c, c); put("BR", x + w - c, y + h - c, c, c)

def three(cv, name, x, y, w, h, cap, tint=None, alpha=1.0):
    im = tex(name)
    capw = min(h * (im.size[0] * cap) / im.size[1], w / 2)
    cv.put(im, x, y, capw, h, tint, alpha, crop=(0, cap, 0, 1))
    cv.put(im, x + capw, y, w - 2 * capw, h, tint, alpha, crop=(cap, 1 - cap, 0, 1))
    cv.put(im, x + w - capw, y, capw, h, tint, alpha, crop=(1 - cap, 1, 0, 1))

def class_icon(cv, cls, cx, cy, size):
    """the painted class emblem (Class_<CLASS>.tga), as View.lua draws it"""
    cv.put(tex("Class_" + cls), cx - size / 2, cy - size / 2, size, size)

# ---- Valhalla's Norse look (UI/Style.lua): the game's heavy bronze atlases, extracted earlier on the box
VH_PIECES = sys.argv[4] if len(sys.argv) > 4 else "/workspace/valhalla/v042-data/pieces"
_vh = {}
def vh(name):
    if name not in _vh:
        _vh[name] = Image.open(os.path.join(VH_PIECES, name + ".png")).convert("RGBA")
    return _vh[name]
NORSE = dict(top=(0.25, 0.22, 0.19), bottom=(0.10, 0.09, 0.08), edge=(0.69, 0.5, 0.25), edgeOn=(1, 0.8, 0.35),
             glow=(1, 0.72, 0.25, 0.22), selected=(1, 0.95, 0.72), dim=(0.7, 0.62, 0.45), tile=(0.11, 0.1, 0.09, 0.95))

def gradient(cv, x, y, w, h, top, bottom):
    W, H = max(1, int(w * S)), max(1, int(h * S))
    g = Image.new("RGBA", (1, H))
    for i in range(H):
        k = i / max(1, H - 1)
        g.putpixel((0, i), C(*[top[j] * (1 - k) + bottom[j] * k for j in range(3)]) + (255,))
    cv.img.alpha_composite(g.resize((W, H)), (int(x * S), int(y * S)))

def iron(cv, x, y, w, h, lit, dim):
    """Style.lua's Iron(): dark iron, a bevel line, a bronze edge; the chosen one a gold edge and a glow"""
    top, bottom = NORSE["top"], NORSE["bottom"]
    if dim:
        top, bottom = tuple(c * 0.7 for c in top), tuple(c * 0.7 for c in bottom)
    gradient(cv, x, y, w, h, top, bottom)
    cv.rect(x + 2, y + 2, w - 4, 1, (1, 0.9, 0.7), 0.12)
    e = NORSE["edgeOn"] if lit else NORSE["edge"]
    k = 0.6 if dim else 1
    cv.outline(x, y, w, h, tuple(c * k for c in e), 1, 1.0)
    if lit:
        g = NORSE["glow"]
        cv.put(Image.new("RGBA", (4, 4), C(*g[:3]) + (255,)), x + 1, y + 1, w - 2, h - 2, alpha=g[3], add=True)

CLASS = {"WARRIOR": (0.78, 0.61, 0.43), "MAGE": (0.41, 0.8, 0.94), "ROGUE": (1.0, 0.96, 0.41), "WARLOCK": (0.58, 0.51, 0.79),
         "HUNTER": (0.67, 0.83, 0.45), "PRIEST": (1.0, 1.0, 1.0), "PALADIN": (0.96, 0.55, 0.73), "DRUID": (1.0, 0.49, 0.04), "SHAMAN": (0.0, 0.44, 0.87)}
SAMPLE = [("Thargan", "WARRIOR"), ("You", "MAGE"), ("Vexxin", "ROGUE"), ("Malzerek", "WARLOCK"), ("Korrash", "HUNTER"), ("Seliora", "PRIEST")]
def lighter(c, k): return tuple(k + (1 - k) * v for v in c)

SELF = {"dungeonfire": ((1, 0.78, 0.35), 1), "emberforge": ((1, 0.55, 0.12), 2), "arcanering": ((0.72, 0.42, 1), 1),
        "valhalla": ((1, 0.8, 0.35), 1)}
def self_hl(cv, theme, x, y, w, h):
    """View.lua's LayoutSelf: your row's outline (the look's colour), a softer 4 px one outside, a faint ADD glow"""
    col, lw = SELF[theme]
    cv.put(Image.new("RGBA", (4, 4), C(*col) + (255,)), x + 2, y + 2, w - 4, h - 4, alpha=0.1, add=True)
    cv.outline(x, y, w, h, col, 4, 0.3)
    cv.outline(x + 2, y + 2, w - 4, h - 4, col, lw, 1.0)

def tab_row(cv, theme, x, y, tabs, session, mode, sesname, right_x):
    """the Threat / DPS tabs and (DPS tab) the Current / Overall pill whose right edge is right_x"""
    lit_tint = {"dungeonfire": None, "emberforge": (1.0, 0.62, 0.36), "arcanering": (1.0, 0.92, 1.0)}.get(theme)
    off_tint = {"dungeonfire": None, "emberforge": (0.8, 0.8, 0.8), "arcanering": (0.45, 0.38, 0.62)}.get(theme)
    for i, (key, label) in enumerate((("threat", "Threat"), ("dps", "DPS"))):
        tx = x + i * (tabs["w"] + tabs["gap"])
        lit = key == mode
        if theme == "valhalla":
            iron(cv, tx, y, tabs["w"], tabs["h"], lit, not lit)
            cv.text(label, tx + tabs["w"] / 2, y + tabs["h"] / 2 + 1, font(TITLE_FONT, tabs["text"]), NORSE["selected"] if lit else NORSE["dim"],
                    "mm", shadow=((0, 0, 0), 1, 1, 0.8))
            continue
        three(cv, "TabOn" if lit and theme != "arcanering" else "TabOff", tx, y, tabs["w"], tabs["h"], tabs["cap"], lit_tint if lit else off_tint)
        cv.text(label, tx + tabs["w"] / 2, y + tabs["h"] / 2, font(BODY_FONT, tabs["text"]), (1, 1, 1) if lit else (1, 0.82, 0.45), "mm",
                outline=0.7 if lit else 0, shadow=None if lit else ((0, 0, 0), 1, 1, 0.55))
    if session and mode == "dps":
        sw, sh = session["w"], session["h"]
        sx, sy = right_x - sw, y + (tabs["h"] - sh) / 2
        if theme == "valhalla":
            iron(cv, sx, sy, sw, sh, False, False)
        else:
            three(cv, "TabOff", sx, sy, sw, sh, tabs.get("cap", 0.085), off_tint)
        sf = font(BODY_FONT, session["text"])
        for i, (key, label) in enumerate((("current", "Current"), ("overall", "Overall"))):
            on = key == sesname
            if theme == "valhalla":
                col = NORSE["selected"] if on else NORSE["dim"]
            else:
                col = (1, 0.86, 0.5) if on else (0.62, 0.6, 0.56)
            cv.text(label, sx + sw * (0.25 + 0.5 * i), sy + sh / 2, sf, col, "mm", shadow=((0, 0, 0), 1, 1, 0.5))
        cv.rect(sx + sw / 2, sy + 6, 1, sh - 12, (0.55, 0.45, 0.3), 0.8)

def lock(cv, lk, W, H, locked=True):
    cx = (W if "RIGHT" in lk["point"] else 0) + lk["x"]
    cy = (0 if "TOP" in lk["point"] else H) - lk["y"]
    s = lk["size"]
    cv.put(tex("Locked" if locked else "Unlocked"), cx - s / 2, cy - s / 2, s, s)

THREAT = [(100, 1742), (86, 1498), (78, 1359), (64, 1115), (51, 888), (32, 557)]
DPS = [(1820, 109200), (1610, 96600), (1207, 72400), (982, 58900), (885, 53100), (630, 37800)]
def rows_for(mode):
    out = []
    for i, (name, cls) in enumerate(SAMPLE):
        if mode == "threat":
            pct, raw = THREAT[i]
            out.append(dict(name=name, cls=cls, value=pct, big="%d%%" % pct, small="{:,}".format(raw), total=raw, you=name == "You"))
        else:
            dps, total = DPS[i]
            out.append(dict(name=name, cls=cls, value=dps, big="{:,}".format(dps), small=short(total), total=total, you=name == "You"))
    return out

def flame(cv, cx, bottom, size, frame=5):
    """two additive passes of one atlas frame (View.lua's flame and flame2)"""
    im = tex("Flame")
    col, row = frame % 4, frame // 4
    for _ in range(2):
        cv.put(im, cx - size / 2, bottom - size, size, size, add=True, crop=(col / 4, (col + 1) / 4, row / 4, (row + 1) / 4))

def vmax_for(rows, mode, ring=False):
    if mode == "threat":
        v = max(PULL * 1.15, rows[0]["value"] + 5)
        return max(PULL, v / 1.15) if ring else v
    return rows[0]["value"] * (1 if ring else 1.08)

def thick_rows(cv, theme, R, rows, mode, W, n, flame_on):
    """the 'thick' rows (Dungeon Fire, Valhalla): emblem, a thick textured bar with the name inside, values stacked"""
    vmax = vmax_for(rows, mode)
    bar_x_rel = R["ring"] + 8
    bar_w = W - R["x"] - R["right"] - R["valueW"] - bar_x_rel
    edge, edge_a = ((0.5, 0.36, 0.18), 0.9) if theme == "valhalla" else ((0.32, 0.25, 0.16), 0.45)
    track_a = 0.92 if theme == "valhalla" else 0.4
    tips = []
    for i, r in enumerate(rows[:n]):
        y = R["y"] + i * (R["h"] + R["gap"])
        col = CLASS[r["cls"]]
        if theme == "valhalla":
            t = NORSE["tile"]; k = 0.8 if (i + 1) % 2 == 0 else 1
            cv.rect(R["x"], y, W - R["x"] - R["right"], R["h"], tuple(c * k for c in t[:3]), t[3])
        bx = R["x"] + bar_x_rel
        by = y + (R["h"] - R["barH"]) / 2
        if r["you"]:
            self_hl(cv, theme, R["x"], y, W - R["x"] - R["right"], R["h"])
        cv.rect(bx - 1, by - 1, bar_w + 2, R["barH"] + 2, edge, edge_a)
        cv.rect(bx, by, bar_w, R["barH"], (0, 0, 0), track_a)
        fw = (bar_w - 2) * min(1, r["value"] / vmax)
        cv.put(tex("BarFill"), bx + 1, by + 1, fw, R["barH"] - 2, tint=col)
        class_icon(cv, r["cls"], R["x"] + R["ring"] / 2, y + R["h"] / 2, R["icon"])
        cv.text(r["name"], bx + 10, by + R["barH"] / 2, font(NAME_FONT, R["name"]), (1, 1, 1), "lm", outline=1.0)
        tip = bx + 1 + fw
        cv.put(tex("Spark"), tip - R["spark"] / 2, by + R["barH"] / 2 - R["spark"] / 2, R["spark"], R["spark"], add=True, tint=lighter(col, 0.55))
        vx = W - R["right"] - 6
        big, small = (r["big"], r["small"]) if mode == "threat" else (r["big"], r["small"])
        cv.text(big, vx, y + R["h"] / 2 + 1, font(NUM_FONT, R["pct"]), lighter(col, 0.4), "rs", outline=0.8)
        cv.text(small, vx, y + R["h"] / 2 + 2, font(NUM_FONT, R["raw"]), (0.86, 0.84, 0.8), "ra", outline=0.8)
        tips.append((tip, by, R["barH"]))
    if flame_on and tips:
        tip, by, bh = tips[0]
        flame(cv, tip - R["flame"] * 0.3, by + bh / 2 + bh * 0.45, R["flame"])
    return vmax, R["x"] + bar_x_rel, bar_w

def pull_line(cv, T, R, body, vmax, bx, bw):
    x = bx + 1 + (bw - 2) * PULL / vmax
    y1, y2 = R["y"] - 6, R["y"] + body + 6
    cv.rect(x - 1, y1, 2, y2 - y1, (0.85, 0.08, 0.05), 0.9)
    cv.put(tex("Spark"), x - 20, y2 - 20, 40, 40, add=True, tint=(1, 0.15, 0.1))
    cv.put(tex("Gem"), x - 11, y2 - 11, 22, 22)
    cv.text("PULL AGGRO", x - 14, y2, font(BODY_FONT, T["pull"]["label"]), (1, 0.22, 0.16), "rm", shadow=((0, 0, 0), 1, 1, 0.8))

def body_h(R, n): return 2 * R["h"] if n <= 0 else n * (R["h"] + R["gap"]) - R["gap"]

def empty_text(cv, W, R, body, col):
    cv.text("No hostile target", W / 2, R["y"] + body / 2 - 8, font(TITLE_FONT, 16), col, "mm", shadow=((0, 0, 0), 1, 1, 0.8))
    cv.text("Target an enemy to see the threat on it", W / 2, R["y"] + body / 2 + 14, font(BODY_FONT, 12), (0.66, 0.62, 0.56), "mm")

def framed(W, H, pad, bg=(10, 8, 7)):
    cv = Canvas(W + 2 * pad, H + 2 * pad, bg)
    sub = Canvas(W, H); sub.img = Image.new("RGBA", (W * S, H * S), (0, 0, 0, 0))
    return cv, sub

def dungeonfire(mode, empty=False, locked=True):
    T = L["dungeonfire"]; W = T["width"]; R = T["rows"]
    n = 0 if empty else 5
    body = body_h(R, n)
    H = R["y"] + body + (T["pull"]["below"] if mode == "threat" else T["footer"]["h"]) + T["bottom"]
    pad = 44
    cv, sub = framed(W, H, pad)
    nine(sub, "DF", 0, 0, W, H, T["corner"])
    B = T["banner"]
    sub.put(tex("Banner"), B["x"], B["y"], W - 2 * B["x"], B["h"])
    sub.text("Threat Meter" if mode == "threat" else "DPS Meter", W / 2, B["y"] + B["h"] / 2 + 1, font(TITLE_FONT, B["title"]),
             (0.17, 0.10, 0.04), "mm", shadow=((1, 0.94, 0.78), 1, 1, 0.45))
    tab_row(sub, "dungeonfire", T["tabs"]["x"], T["tabs"]["y"], T["tabs"], T["session"], mode, "current", W - T["session"]["right"])
    lock(sub, T["lock"], W, H, locked)
    if empty:
        empty_text(sub, W, R, body, (0.93, 0.8, 0.55))
    else:
        vmax, bx, bw = thick_rows(sub, "dungeonfire", R, rows_for(mode), mode, W, n, True)
        # (the tabs and the pill sit above the flame)
        tab_row(sub, "dungeonfire", T["tabs"]["x"], T["tabs"]["y"], T["tabs"], T["session"], mode, "current", W - T["session"]["right"])
        lock(sub, T["lock"], W, H, locked)
        if mode == "threat":
            pull_line(sub, T, R, body, vmax, bx, bw)
        else:
            fy = R["y"] + body + T["footer"]["h"] / 2
            sub.text("Group Total", R["x"] + 6, fy, font(BODY_FONT, T["footer"]["text"]), (0.75, 0.72, 0.66), "lm")
            sub.text("428k   7,134 DPS", W - R["right"], fy, font(NUM_FONT, T["footer"]["value"]), (1, 0.72, 0.3), "rm", outline=0.6)
    cv.img.alpha_composite(sub.img, (pad * S, pad * S))
    E = T["emblemTop"]
    cv.put(tex("DF_EmblemTop"), pad + (W - E["w"]) / 2, pad + E["y"], E["w"], E["h"])
    E = T["emblemBottom"]
    cv.put(tex("DF_EmblemBottom"), pad + (W - E["w"]) / 2, pad + H + E["y"] - E["h"], E["w"], E["h"])
    return cv

def emberforge(mode, empty=False, locked=True):
    T = L["emberforge"]; W = T["width"]; R = T["rows"]; Hd = T["header"]
    n = 0 if empty else 5
    body = body_h(R, n)
    H = R["y"] + body + 8 + T["footer"]["h"] + T["bottom"]
    pad = 24
    cv, sub = framed(W, H, pad)
    nine(sub, "EF", 0, 0, W, H, T["corner"])
    nine(sub, "EFG", 0, 0, W, H, T["corner"], alpha=T.get("glow", 0.85), center=False, add=True)
    class_icon(sub, "WARRIOR", Hd["emblemX"] + Hd["emblem"] / 2, Hd["emblemY"] + Hd["emblem"] / 2, Hd["emblem"])
    sub.text("Threat Meter" if mode == "threat" else "DPS Meter", Hd["titleX"] + 6, Hd["titleY"], font(TITLE_FONT, Hd["title"]),
             (0.93, 0.9, 0.85), "lm", shadow=((0, 0, 0), 1, 2, 0.9))
    cx = W + Hd["clockX"] - Hd["clockW"]
    three(sub, "TabOff", cx, Hd["clockY"], Hd["clockW"], Hd["clockH"], 0.085, (0.6, 0.6, 0.6))
    sub.text("Fight Time:", cx + Hd["clockW"] / 2 + 16, Hd["clockY"] + Hd["clockH"] / 2, font(BODY_FONT, Hd["clock"]), (0.8, 0.78, 0.72), "rm")
    sub.text("1:00", cx + Hd["clockW"] / 2 + 20, Hd["clockY"] + Hd["clockH"] / 2, font(NUM_FONT, Hd["clock"] + 1), (1, 0.72, 0.25), "lm")
    tab_row(sub, "emberforge", T["tabs"]["x"], T["tabs"]["y"], T["tabs"], T["session"], mode, "current", W - T["session"]["right"])
    lock(sub, T["lock"], W, H, locked)
    rows = rows_for(mode)
    if empty:
        empty_text(sub, W, R, body, (1, 0.7, 0.35))
    else:
        vmax = vmax_for(rows, mode)
        x0 = R["x"]
        for i, r in enumerate(rows[:n]):
            y = R["y"] + i * (R["h"] + R["gap"])
            col = CLASS[r["cls"]]
            nine(sub, "EF", x0, y, W - 2 * x0, R["h"], R["panelCorner"], tint=(0.75, 0.75, 0.75))
            sub.rect(x0 + 4, y + 4, W - 2 * x0 - 8, R["h"] - 8, (0.03, 0.025, 0.02), 0.85)
            if r["you"]:
                self_hl(sub, "emberforge", x0, y, W - 2 * x0, R["h"])
            class_icon(sub, r["cls"], x0 + 10 + R["ring"] / 2, y + R["h"] / 2, R["icon"])
            nx = x0 + 18 + R["ring"]
            bw = W - x0 - 12 - R["valueW"] - nx
            sub.text(r["name"], nx, y + R["h"] / 2 - 2, font(NAME_FONT, R["name"]), lighter(col, 0.35), "ls", outline=0.8)
            by = y + R["h"] / 2 + 6
            sub.rect(nx, by, bw, R["barH"], (0, 0, 0), 0.95)
            fw = bw * min(1, r["value"] / vmax)
            sub.put(tex("BarFill"), nx, by, fw, R["barH"], tint=col)
            sub.put(tex("Spark"), nx + fw - R["spark"] / 2, by + R["barH"] / 2 - R["spark"] / 2, R["spark"], R["spark"], add=True, tint=lighter(col, 0.55))
            vx = W - x0 - 14
            v1 = r["big"] if mode == "threat" else short(r["total"])
            v2 = (r["small"] + " threat") if mode == "threat" else (r["big"] + " DPS")
            sub.text(v1, vx, y + R["h"] / 2 + 1, font(NUM_FONT, R["pct"]), (1, 1, 1), "rs", outline=0.7)
            sub.text(v2, vx, y + R["h"] / 2 + 2, font(NUM_FONT, R["raw"]), (0.78, 0.76, 0.72), "ra", outline=0.7)
    fy = R["y"] + body + 8 + T["footer"]["h"] / 2 - 4
    if mode == "threat" and not empty:
        sub.text("Target", R["x"] + 6, fy, font(BODY_FONT, T["footer"]["text"]), (0.75, 0.72, 0.66), "lm")
        sub.text("Boss", R["x"] + 120, fy, font(NUM_FONT, T["footer"]["value"]), (1, 0.6, 0.2), "lm", outline=0.6)
    elif mode == "dps":
        sub.text("Group Total", R["x"] + 6, fy, font(BODY_FONT, T["footer"]["text"]), (0.75, 0.72, 0.66), "lm")
        sub.text("428k   7,134 DPS", R["x"] + 120, fy, font(NUM_FONT, T["footer"]["value"]), (1, 0.6, 0.2), "lm", outline=0.6)
    cv.img.alpha_composite(sub.img, (pad * S, pad * S))
    return cv

def arcanering(mode, empty=False, locked=True):
    T = L["arcanering"]; W, H = T["width"], T["height"]; Rg = T["ring"]; P = T["panel"]; R = T["rows"]
    cv, sub = framed(W, H, 20, (6, 4, 10))
    tw = 2 * T["tabs"]["w"] + T["tabs"]["gap"]
    tab_row(sub, "arcanering", (W - tw) / 2, T["tabs"]["y"], T["tabs"], None, mode, "current", W)
    if mode == "dps":
        S2 = T["session"]; sx = 18; sy = T["tabs"]["y"] + (T["tabs"]["h"] - S2["h"]) / 2
        three(sub, "TabOff", sx, sy, S2["w"], S2["h"], 0.085, (0.45, 0.38, 0.62))
        for i, label in enumerate(("Current", "Overall")):
            sub.text(label, sx + S2["w"] * (0.25 + 0.5 * i), sy + S2["h"] / 2, font(BODY_FONT, S2["text"]), (1, 0.86, 0.5) if i == 0 else (0.62, 0.6, 0.56), "mm")
        sub.rect(sx + S2["w"] / 2, sy + 6, 1, S2["h"] - 12, (0.55, 0.45, 0.3), 0.8)
    lock(sub, T["lock"], W, H, locked)
    rows = rows_for(mode)
    you = next(r for r in rows if r["you"])
    es = Rg["size"] * Rg["energy"]; ex = Rg["x"] + (Rg["size"] - es) / 2; ey = Rg["y"] + (Rg["size"] - es) / 2
    sub.put(tex("Energy"), ex, ey, es, es, alpha=0.9, add=True)
    sub.put(tex("Energy"), ex, ey, es, es, alpha=0.6, add=True, flipx=True)
    sub.put(tex("Ring"), Rg["x"], Rg["y"], Rg["size"], Rg["size"])
    sub.put(tex("Ring"), Rg["x"], Rg["y"], Rg["size"], Rg["size"], alpha=Rg.get("ringGlow", 0.35), add=True)
    ccx, ccy = Rg["x"] + Rg["size"] / 2, Rg["y"] + Rg["size"] / 2
    if empty:
        big, label = "--", "No target"
    else:
        big, label = you["big"], ("Threat" if mode == "threat" else "DPS")
    size = Rg["value"] if (mode == "threat" or empty) else Rg["value"] * 0.72
    sub.text(big, ccx, ccy - 6, font(TITLE_FONT, size), (1, 1, 1), "mm", shadow=((0.1, 0.02, 0.2), 1, 1, 0.9))
    sub.text(label, ccx, ccy + 30, font(TITLE_FONT, Rg["label"]), (0.8, 0.66, 1.0), "mm", shadow=((0, 0, 0), 1, 1, 0.8))
    lw = 60 if label == "Threat" else 50
    sub.rect(ccx - lw - 34, ccy + 30, 34, 1, (0.6, 0.45, 0.9), 0.8); sub.rect(ccx + lw, ccy + 30, 34, 1, (0.6, 0.45, 0.9), 0.8)
    sub.rect(P["x"], P["y"], P["w"], P["h"], (0.035, 0.02, 0.06), 0.92)
    sub.outline(P["x"], P["y"], P["w"], P["h"], (0.55, 0.42, 0.24), 1, 0.9)
    c = P["corner"]
    for k, (x, y) in {"TL": (P["x"] - 3, P["y"] - 3), "TR": (P["x"] + P["w"] - c + 3, P["y"] - 3),
                      "BL": (P["x"] - 3, P["y"] + P["h"] - c + 3), "BR": (P["x"] + P["w"] - c + 3, P["y"] + P["h"] - c + 3)}.items():
        sub.put(tex("DF_" + k), x, y, c, c)
    sub.text("TOP THREAT" if mode == "threat" else "TOP DAMAGE", P["x"] + P["w"] / 2, P["y"] + 20, font(TITLE_FONT, P["title"]), (0.95, 0.82, 0.55), "mm")
    sub.rect(P["x"] + 24, P["y"] + 34, P["w"] - 48, 1, (0.55, 0.42, 0.24), 0.7)
    if empty:
        sub.text("Waiting for combat", P["x"] + P["w"] / 2, P["y"] + P["h"] / 2, font(BODY_FONT, 13), (0.66, 0.6, 0.72), "mm")
    else:
        top3 = rows[:3]
        vmax = vmax_for(top3, mode, ring=True)
        for i, r in enumerate(top3):
            y = R["y"] + i * (R["h"] + R["gap"])
            col = CLASS[r["cls"]]
            three(sub, "TabOff", R["x"], y, R["w"], R["h"], 0.085, (0.78, 0.55, 1.0) if r["you"] else (0.5, 0.42, 0.72))
            ink = (0.16, 0.06, 0.28, 0.7) if r["you"] else (0.02, 0.01, 0.04, 0.55)
            sub.rect(R["x"] + 8, y + 6, R["w"] - 16, R["h"] - 12, ink[:3], ink[3])
            if r["you"]:
                self_hl(sub, "arcanering", R["x"], y, R["w"], R["h"])
            class_icon(sub, r["cls"], R["x"] + 12 + R["ring"] / 2, y + R["h"] / 2, R["icon"])
            nx = R["x"] + 22 + R["ring"]
            sub.text(r["name"], nx, y + R["h"] / 2, font(NAME_FONT, R["name"]), (1, 1, 1), "ls", outline=0.7)
            sub.text(r["big"], R["x"] + R["w"] - 16, y + R["h"] / 2, font(NUM_FONT, R["pct"]), (1, 1, 1), "rs", outline=0.7)
            bw = R["x"] + R["w"] - 16 - nx
            by = y + R["h"] / 2 + 4
            sub.rect(nx, by, bw, R["barH"], (0, 0, 0), 0.95)
            fw = bw * min(1, r["value"] / vmax)
            sub.put(tex("BarFill"), nx, by, fw, R["barH"], tint=col)
            sub.put(tex("Spark"), nx + fw - 12, by + R["barH"] / 2 - 12, 24, 24, add=True, tint=lighter(col, 0.55))
        sub.text("Updated live in combat", P["x"] + P["w"] / 2, P["y"] + P["h"] - 16, font(BODY_FONT, 11), (0.6, 0.55, 0.68), "mm")
    cv.img.alpha_composite(sub.img, (20 * S, 20 * S))
    return cv

def valhalla(mode, empty=False, locked=True):
    T = L["valhalla"]; W = T["width"]; R = T["rows"]; Hd = T["header"]
    n = 0 if empty else 5
    body = body_h(R, n)
    H = R["y"] + body + (T["pull"]["below"] if mode == "threat" else T["footer"]["h"]) + T["bottom"]
    pad = 30
    cv, sub = framed(W, H, pad)
    i0 = T["inset"]
    # View.lua's ApplyValhallaFrame (Style.lua's Norse frame): background, shade, title band, rule
    sub.put(vh("heavybronze-frame-background-c60"), i0, i0, W - 2 * i0, H - 2 * i0)
    sub.rect(i0, i0, W - 2 * i0, H - 2 * i0, (0, 0, 0), 0.12)
    sub.rect(i0, i0, W - 2 * i0, Hd["rule"] - i0 - 2, (0, 0, 0), 0.35)
    sub.rect(14, Hd["rule"], W - 28, 1, NORSE["edge"], 0.8)
    sub.text("Threat Meter" if mode == "threat" else "DPS Meter", W / 2, Hd["titleY"], font(TITLE_FONT, Hd["title"]), (1, 0.82, 0), "mm",
             shadow=((0, 0, 0), 1, 1, 0.9))
    tab_row(sub, "valhalla", T["tabs"]["x"], T["tabs"]["y"], T["tabs"], T["session"], mode, "current", W - T["session"]["right"])
    if empty:
        empty_text(sub, W, R, body, (1, 0.82, 0))
    else:
        vmax, bx, bw = thick_rows(sub, "valhalla", R, rows_for(mode), mode, W, n, False)
        if mode == "threat":
            pull_line(sub, T, R, body, vmax, bx, bw)
        else:
            fy = R["y"] + body + T["footer"]["h"] / 2
            sub.text("Group Total", R["x"] + 6, fy, font(BODY_FONT, T["footer"]["text"]), (0.85, 0.8, 0.7), "lm")
            sub.text("428k   7,134 DPS", W - R["right"], fy, font(NUM_FONT, T["footer"]["value"]), (1, 0.82, 0), "rm", outline=0.6)
    cv.img.alpha_composite(sub.img, (pad * S, pad * S))
    # the heavy bronze border (9-slice of the 80 px art, cut at 30%) and brackets, as Style.lua draws them
    s = T["cornerPx"]; art = vh("heavybronze-frame-basic-c60"); cut = [0, 0.3, 0.7, 1]
    ox, oy = pad, pad
    for x in (1, 2, 3):
        for y in (1, 2, 3):
            if x == 2 and y == 2:
                continue
            px = {1: -4, 2: s - 4, 3: W - s + 4}[x]; pw = W - 2 * (s - 4) if x == 2 else s
            py = {1: -4, 2: s - 4, 3: H - s + 4}[y]; ph = H - 2 * (s - 4) if y == 2 else s
            cv.put(art, ox + px, oy + py, pw, ph, crop=(cut[x - 1], cut[x], cut[y - 1], cut[y]))
    bp = T["bracketPx"]
    for k, (bx_, by_) in {"tl": (-8, -8), "tr": (W - bp + 8, -8), "bl": (-8, H - bp + 8), "br": (W - bp + 8, H - bp + 8)}.items():
        cv.put(vh("heavybronze-horz-cornerbracket-%s-c60" % k), ox + bx_, oy + by_, bp, bp)
    lk = T["lock"]
    cv.put(tex("Locked" if locked else "Unlocked"), ox + W + lk["x"] - lk["size"] / 2, oy - lk["y"] - lk["size"] / 2, lk["size"], lk["size"])
    return cv

NAME_FONT = BODY_FONT   # names: FRIZQT__ with an outline in game

os.makedirs(OUT, exist_ok=True)
jobs = {}
for th, fn in (("dungeonfire", dungeonfire), ("emberforge", emberforge), ("arcanering", arcanering), ("valhalla", valhalla)):
    jobs[th + "-threat"] = (lambda fn=fn: fn("threat"))
    jobs[th + "-dps"] = (lambda fn=fn: fn("dps"))
    jobs[th + "-empty"] = (lambda fn=fn: fn("threat", empty=True))
for name, fn in jobs.items():
    fn().img.convert("RGB").save(os.path.join(OUT, name + ".png"))

# side by side: the concept (or, for Valhalla, the existing Valhalla window) on the left, the preview on the right
REFS = {"dungeonfire": "concept-1-dungeonfire.jpg", "arcanering": "concept-2-arcanering.jpg", "emberforge": "concept-3-emberforge.jpg"}
REF_DIR = os.environ.get("METER_REFS", "/workspace/meter-art-src")
VH_REF = os.environ.get("VALHALLA_WINDOW", "/workspace/valhalla/ui-previews/option-C-norse.png")
for th in ("dungeonfire", "arcanering", "emberforge", "valhalla"):
    ref = Image.open(os.path.join(REF_DIR, REFS[th]) if th in REFS else VH_REF).convert("RGB")
    pv = Image.open(os.path.join(OUT, th + "-threat.png")).convert("RGB")
    h = 900
    ref = ref.resize((int(ref.size[0] * h / ref.size[1]), h), Image.LANCZOS)
    pv = pv.resize((int(pv.size[0] * h / pv.size[1]), h), Image.LANCZOS)
    out = Image.new("RGB", (ref.size[0] + pv.size[0] + 30, h + 50), (18, 16, 14))
    out.paste(ref, (0, 50)); out.paste(pv, (ref.size[0] + 30, 50))
    d = ImageDraw.Draw(out)
    lf = ImageFont.truetype(BODY_FONT, 26)
    d.text((10, 12), "Existing Valhalla window (Norse look render)" if th == "valhalla" else "Concept", font=lf, fill=(230, 210, 170))
    d.text((ref.size[0] + 40, 12), "Meter preview (shipped TGAs, real layout)", font=lf, fill=(230, 210, 170))
    out.save(os.path.join(OUT, "compare-" + th + ".png"))
print("wrote", len(jobs), "previews and 4 comparisons to", OUT)
