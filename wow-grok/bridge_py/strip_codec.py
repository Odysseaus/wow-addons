"""WoWGrok pixel-strip codec (matches Codec.lua + capture-mac.js / capture.ps1).

Frame: [0xC7 0x1A] [id hi,lo] [len hi,lo] [payload…] [fletcher s1,s2]
Checksum covers id..payload. Bytes pack MSB-first into 3-bit cells; each cell's
R/G/B channels are fully on or off (bit2=R, bit1=G, bit0=B).
"""
from __future__ import annotations

import io
import math
import random
from pathlib import Path
from typing import Any

from PIL import Image

MAGIC1, MAGIC2 = 0xC7, 0x1A
BITS = 3
MAX_PAYLOAD = 3200

# Visual finder painted above the payload (addon 0.1.38+). Two rows of a
# white/black ruler plus an RGBW origin key. The decoder locates this pattern
# and measures cell size in captured pixels so Retina, "Looks like" 1.68x,
# title bars and UI scale do not need to be assumed.
FINDER_ROWS = 2
FINDER_RULER_CELLS = 16
FINDER_KEY = (4, 2, 1, 7)  # red, green, blue, white
FINDER_MIN_CELL = 3


def fletcher16(data: list[int] | bytes, from_idx: int, to_idx_inclusive: int) -> tuple[int, int]:
    """0-based inclusive range (Lua Fletcher16 from=3,to=6+len → here 2..5+len)."""
    s1 = s2 = 0
    for i in range(from_idx, to_idx_inclusive + 1):
        s1 = (s1 + data[i]) % 255
        s2 = (s2 + s1) % 255
    return s1, s2


def encode_cells(id_: int, payload: str | bytes) -> list[int]:
    """Encode id+payload into 3-bit cell values (0..7), same as Codec.lua Encode."""
    if isinstance(payload, str):
        raw = payload.encode("utf-8")
    else:
        raw = bytes(payload)
    length = len(raw)
    if length > MAX_PAYLOAD:
        raise ValueError(f"payload too long: {length} > {MAX_PAYLOAD}")
    data: list[int] = [
        MAGIC1,
        MAGIC2,
        (id_ // 256) % 256,
        id_ % 256,
        (length // 256) % 256,
        length % 256,
        *raw,
    ]
    s1, s2 = fletcher16(data, 2, 5 + length)
    data.append(s1)
    data.append(s2)

    base = 1 << BITS
    cells: list[int] = []
    acc = 0
    nbits = 0
    for b in data:
        acc = (acc << 8) | b
        nbits += 8
        while nbits >= BITS:
            shift = nbits - BITS
            cells.append((acc >> shift) % base)
            nbits = shift
            acc &= (1 << nbits) - 1 if nbits else 0
    if nbits > 0:
        cells.append((acc << (BITS - nbits)) % base)
    return cells


def cell_rgb(v: int) -> tuple[int, int, int]:
    r = ((v // 4) % 2) * 255
    g = ((v // 2) % 2) * 255
    b = (v % 2) * 255
    return r, g, b


def sample_cell(img: Image.Image, c: int, r: int, cell_px: int, scale: int = 1) -> int:
    """Sample center of cell (c,r); channel >= 128 counts as on."""
    side = cell_px * scale
    x = min(img.width - 1, max(0, c * side + side // 2))
    y = min(img.height - 1, max(0, r * side + side // 2))
    px = img.getpixel((x, y))
    if isinstance(px, int):
        R = G = B = px
    else:
        R, G, B = px[0], px[1], px[2]
    v = 0
    if R >= 128:
        v += 4
    if G >= 128:
        v += 2
    if B >= 128:
        v += 1
    return v


def decode_strip(
    img: Image.Image,
    *,
    cell: int = 4,
    cells: int = 200,
    max_rows: int = 48,
    scale: int = 1,
) -> dict[str, Any] | None:
    """Decode strip from a Pillow image. None = magic miss; dict may be error or {id,text}."""
    acc = 0
    nbits = 0
    out: list[int] = []
    needed = 6
    total = cells * max_rows
    for i in range(total):
        c = i % cells
        r = i // cells
        v = sample_cell(img, c, r, cell, scale)
        acc = (acc << 3) | v
        nbits += 3
        while nbits >= 8:
            out.append((acc >> (nbits - 8)) & 0xFF)
            nbits -= 8
            acc &= (1 << nbits) - 1 if nbits else 0
            if len(out) == 2:
                if out[0] != MAGIC1 or out[1] != MAGIC2:
                    return None
            if len(out) == 6:
                length = (out[4] * 256) + out[5]
                needed = 8 + length
                if needed > (total * 3) // 8:
                    return {"error": "length"}
            if len(out) >= needed:
                break
        if len(out) >= needed:
            break
    if len(out) < needed:
        return {"error": "truncated"}
    length = (out[4] * 256) + out[5]
    s1, s2 = fletcher16(out, 2, 5 + length)
    if out[6 + length] != s1 or out[7 + length] != s2:
        return {"error": "checksum"}
    text = bytes(out[6 : 6 + length]).decode("utf-8", errors="replace")
    return {"id": (out[2] * 256) + out[3], "text": text}


def infer_scale(
    img_width: int,
    cells: int = 200,
    cell: int = 4,
    scale_hint: float | int | None = None,
) -> int:
    """Integer Retina scale for legacy (no-finder) sampling.

    A capture can be wider than the strip (0.1.38 uses a 1200px-wide crop) without
    being 2×. Only treat the bitmap as scale N when its width is close to
    N * cells * cell (or the caller’s scale_hint).
    """
    logical_w = cells * cell
    if not logical_w:
        return 1
    ratio = img_width / logical_w
    if scale_hint and scale_hint > 1 and abs(ratio - float(scale_hint)) <= 0.2:
        return int(round(float(scale_hint)))
    nearest = max(1, int(round(ratio)))
    if abs(ratio - nearest) <= 0.2:
        return nearest
    return 1


def render_strip_png(
    cells_vals: list[int],
    *,
    cell: int = 4,
    cells_per_row: int = 200,
    max_rows: int = 48,
    path: str | Path | None = None,
    jitter: float = 0,
    gamma: float = 1.0,
    seed: int | None = None,
) -> bytes:
    """Render cell values to an RGB PNG (bg 0x30). Optional jitter/gamma for robustness tests."""
    rng = random.Random(seed)
    w = cells_per_row * cell
    h = max_rows * cell
    img = Image.new("RGB", (w, h), (0x30, 0x30, 0x30))
    px = img.load()
    for i, v in enumerate(cells_vals):
        c = i % cells_per_row
        r = i // cells_per_row
        if r >= max_rows:
            break
        base = cell_rgb(v)
        for dy in range(cell):
            for dx in range(cell):
                rgb = []
                for ch in base:
                    val = float(ch)
                    if gamma != 1.0 and val > 0:
                        val = 255.0 * math.pow(val / 255.0, gamma)
                    if jitter:
                        val += rng.uniform(-jitter, jitter)
                    rgb.append(max(0, min(255, int(round(val)))))
                px[c * cell + dx, r * cell + dy] = (rgb[0], rgb[1], rgb[2])
    buf = io.BytesIO()
    img.save(buf, format="PNG")
    data = buf.getvalue()
    if path is not None:
        Path(path).write_bytes(data)
    return data


def decode_png_file(
    path: str | Path,
    *,
    cell: int = 4,
    cells: int = 200,
    max_rows: int = 48,
    scale_hint: float | int | None = None,
) -> dict[str, Any]:
    img = Image.open(path).convert("RGB")
    msg = decode_image(img, cell=cell, cells=cells, max_rows=max_rows, scale_hint=scale_hint)
    if msg is None:
        return {"error": "no valid strip in image"}
    return msg


def finder_row_values() -> list[int]:
    """One finder row: 16-cell W/B ruler, then R,G,B,W."""
    row = [7 if i % 2 == 0 else 0 for i in range(FINDER_RULER_CELLS)]
    row.extend(FINDER_KEY)
    return row


def _quantize_rgb(px: tuple[int, ...] | int) -> tuple[int, int, int]:
    if isinstance(px, int):
        r = g = b = px
    else:
        r, g, b = px[0], px[1], px[2]
    return (255 if r >= 128 else 0, 255 if g >= 128 else 0, 255 if b >= 128 else 0)


def _rgb_to_cell(rgb: tuple[int, int, int]) -> int:
    v = 0
    if rgb[0] >= 128:
        v += 4
    if rgb[1] >= 128:
        v += 2
    if rgb[2] >= 128:
        v += 1
    return v


def _row_runs(img: Image.Image, y: int, px=None) -> list[tuple[int, int, int]]:
    """Return (cell_value, start_x, length) runs along row y, dropping 1px noise."""
    raw: list[tuple[int, int, int]] = []
    w = img.width
    if px is None:
        px = img.load()
    prev = None
    start = 0
    length = 0
    for x in range(w):
        v = _rgb_to_cell(_quantize_rgb(px[x, y]))
        if prev is None:
            prev, start, length = v, x, 1
        elif v == prev:
            length += 1
        else:
            raw.append((prev, start, length))
            prev, start, length = v, x, 1
    if prev is not None:
        raw.append((prev, start, length))
    # Drop isolated 1px runs (downsample edges) by merging into the next run.
    cleaned: list[tuple[int, int, int]] = []
    i = 0
    while i < len(raw):
        v, s, n = raw[i]
        if n == 1 and cleaned:
            pv, ps, pn = cleaned[-1]
            # absorb into previous
            cleaned[-1] = (pv, ps, pn + 1)
            i += 1
            continue
        cleaned.append((v, s, n))
        i += 1
    return cleaned


def _median_int(vals: list[int]) -> int:
    s = sorted(vals)
    n = len(s)
    if n == 0:
        return 0
    if n % 2:
        return s[n // 2]
    return int(round((s[n // 2 - 1] + s[n // 2]) / 2.0))


def _match_finder_runs(runs: list[tuple[int, int, int]]) -> tuple[int, float] | None:
    """If runs contain the finder pattern, return (origin_x, cell_px)."""
    needed = finder_row_values()
    m = len(needed)
    if len(runs) < m:
        return None
    for i in range(0, len(runs) - m + 1):
        chunk = runs[i : i + m]
        if [c[0] for c in chunk] != needed:
            continue
        lengths = [c[2] for c in chunk]
        cell = _median_int(lengths)
        if cell < FINDER_MIN_CELL:
            continue
        slop = max(2, int(0.45 * cell) + 1)
        if all(abs(L - cell) <= slop for L in lengths):
            start = chunk[0][1]
            end = chunk[-1][1] + chunk[-1][2]
            # Float period from the whole ruler — rounded integer cells drift
            # across 200 columns at 1.68x (4*1.68=6.72, median 7).
            cell_f = (end - start) / float(m)
            return start, cell_f
    return None


def locate_finder(img: Image.Image) -> dict[str, int | float] | None:
    """Find the addon finder in a captured image.

    Returns ``{"x", "y", "cell"}`` in captured pixels, or None.
    """
    if img.mode != "RGB":
        img = img.convert("RGB")
    h = img.height
    px = img.load()
    y0 = x0 = None
    c0 = None
    y1 = None
    cells_f: list[float] = []
    for y in range(h):
        found = _match_finder_runs(_row_runs(img, y, px))
        if found:
            x, c = found
            if y0 is None:
                y0, x0, c0, y1 = y, x, c, y
                cells_f = [c]
            elif y == y1 + 1 and abs(x - x0) <= 2 and abs(c - c0) <= 2:
                y1 = y
                cells_f.append(c)
            elif y0 is not None and y > y1 + 1:
                break
        elif y0 is not None and y1 is not None and y > y1 + 1:
            break
    if y0 is None:
        return None
    cell = sum(cells_f) / len(cells_f)
    return {"x": int(x0), "y": int(y0), "cell": cell}


def sample_px(img: Image.Image, x: int, y: int) -> int:
    """Sample a cell center, majority-voting a 3x3 to survive mild blur."""
    w, h = img.size
    x = min(w - 1, max(0, x))
    y = min(h - 1, max(0, y))
    votes: list[int] = []
    for dy in (-1, 0, 1):
        for dx in (-1, 0, 1):
            xx, yy = x + dx, y + dy
            if 0 <= xx < w and 0 <= yy < h:
                votes.append(_rgb_to_cell(_quantize_rgb(img.getpixel((xx, yy)))))
    if not votes:
        return 0
    # Majority; tie -> center pixel.
    counts: dict[int, int] = {}
    for v in votes:
        counts[v] = counts.get(v, 0) + 1
    best = max(counts.items(), key=lambda kv: kv[1])
    if best[1] >= 5:
        return best[0]
    return _rgb_to_cell(_quantize_rgb(img.getpixel((x, y))))


def decode_strip_at(
    img: Image.Image,
    *,
    origin_x: int,
    origin_y: int,
    cell_px: int,
    cells: int = 200,
    max_rows: int = 48,
    row_offset: int = 0,
) -> dict[str, Any] | None:
    """Decode payload starting at (origin_x, origin_y) with measured cell size.

    ``row_offset`` skips finder rows (FINDER_ROWS for a 0.1.38 strip).
    """
    if cell_px < FINDER_MIN_CELL:
        return None
    acc = 0
    nbits = 0
    out: list[int] = []
    needed = 6
    total = cells * max_rows
    for i in range(total):
        c = i % cells
        r = i // cells
        x = int(round(origin_x + (c + 0.5) * cell_px))
        y = int(round(origin_y + (r + row_offset + 0.5) * cell_px))
        if x >= img.width or y >= img.height:
            if len(out) < needed:
                return {"error": "truncated"}
            break
        v = sample_px(img, x, y)
        acc = (acc << 3) | v
        nbits += 3
        while nbits >= 8:
            out.append((acc >> (nbits - 8)) & 0xFF)
            nbits -= 8
            acc &= (1 << nbits) - 1 if nbits else 0
            if len(out) == 2:
                if out[0] != MAGIC1 or out[1] != MAGIC2:
                    return None
            if len(out) == 6:
                length = (out[4] * 256) + out[5]
                needed = 8 + length
                if needed > (total * 3) // 8:
                    return {"error": "length"}
            if len(out) >= needed:
                break
        if len(out) >= needed:
            break
    if len(out) < needed:
        return {"error": "truncated"}
    length = (out[4] * 256) + out[5]
    s1, s2 = fletcher16(out, 2, 5 + length)
    if out[6 + length] != s1 or out[7 + length] != s2:
        return {"error": "checksum"}
    text = bytes(out[6 : 6 + length]).decode("utf-8", errors="replace")
    return {"id": (out[2] * 256) + out[3], "text": text}


def decode_image(
    img: Image.Image,
    *,
    cell: int = 4,
    cells: int = 200,
    max_rows: int = 48,
    scale_hint: float | int | None = None,
) -> dict[str, Any] | None:
    """Decode a captured frame: finder first, then legacy 0,0 + infer_scale."""
    if img.mode != "RGB":
        img = img.convert("RGB")
    found = locate_finder(img)
    if found:
        last: dict[str, Any] | None = None
        cell0 = float(found["cell"])
        for cell_px in (cell0, cell0 - 0.05, cell0 + 0.05):
            for dx, dy in ((0, 0), (0, -1), (0, 1), (-1, 0), (1, 0)):
                msg = decode_strip_at(
                    img,
                    origin_x=int(found["x"]) + dx,
                    origin_y=int(found["y"]) + dy,
                    cell_px=cell_px,
                    cells=cells,
                    max_rows=max_rows,
                    row_offset=FINDER_ROWS,
                )
                if msg and "id" in msg:
                    return msg
                if msg:
                    last = msg
        if last:
            return last
    scale = infer_scale(img.width, cells=cells, cell=cell, scale_hint=scale_hint)
    return decode_strip(img, cell=cell, cells=cells, max_rows=max_rows, scale=scale)


def render_strip_png_with_finder(
    cells_vals: list[int],
    *,
    cell: int = 4,
    cells_per_row: int = 200,
    max_rows: int = 48,
    path: str | Path | None = None,
    jitter: float = 0,
    gamma: float = 1.0,
    seed: int | None = None,
) -> bytes:
    """Render finder rows plus payload, same cell size, dark background."""
    rng = random.Random(seed)
    header = finder_row_values()
    rows_total = FINDER_ROWS + max_rows
    w = cells_per_row * cell
    h = rows_total * cell
    img = Image.new("RGB", (w, h), (0x30, 0x30, 0x30))
    px = img.load()

    def paint_cell(col: int, row: int, v: int) -> None:
        base = cell_rgb(v)
        for dy in range(cell):
            for dx in range(cell):
                rgb = []
                for ch in base:
                    val = float(ch)
                    if gamma != 1.0 and val > 0:
                        val = 255.0 * math.pow(val / 255.0, gamma)
                    if jitter:
                        val += rng.uniform(-jitter, jitter)
                    rgb.append(max(0, min(255, int(round(val)))))
                px[col * cell + dx, row * cell + dy] = (rgb[0], rgb[1], rgb[2])

    for r in range(FINDER_ROWS):
        for c, v in enumerate(header):
            paint_cell(c, r, v)
    for i, v in enumerate(cells_vals):
        c = i % cells_per_row
        r = i // cells_per_row
        if r >= max_rows:
            break
        paint_cell(c, r + FINDER_ROWS, v)
    buf = io.BytesIO()
    img.save(buf, format="PNG")
    data = buf.getvalue()
    if path is not None:
        Path(path).write_bytes(data)
    return data
