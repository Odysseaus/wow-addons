"""Unit tests for strip encode/decode (synthetic PNGs; no live capture)."""
from __future__ import annotations

import io
import tempfile
import unittest
from pathlib import Path

from PIL import Image, ImageFilter

from bridge_py import strip_codec as C
from bridge_py.capture_mac import main as mac_main


class TestEncodeDecode(unittest.TestCase):
    def test_roundtrip_simple(self):
        payload = "sess\x1fchat\x1f7\x1f.\x1f\x1fname\x1fhello"
        cells = C.encode_cells(7, payload)
        png = C.render_strip_png(cells, seed=1)
        img = Image.open(io.BytesIO(png)).convert("RGB")
        msg = C.decode_strip(img)
        self.assertEqual(msg, {"id": 7, "text": payload})

    def test_roundtrip_unicode(self):
        payload = 'héllo wörld ✓ — "quotes" & \\backslash\\'
        cells = C.encode_cells(42, payload)
        with tempfile.TemporaryDirectory() as td:
            path = Path(td) / "s.png"
            C.render_strip_png(cells, path=path, seed=2)
            msg = C.decode_png_file(path)
            self.assertEqual(msg["id"], 42)
            self.assertEqual(msg["text"], payload)

    def test_jitter_gamma(self):
        payload = "sess\x1f\x1f9\x1f\x1f\x1f\x1f" + ("ab " * 80)
        cells = C.encode_cells(9, payload)
        png = C.render_strip_png(cells, jitter=40, gamma=0.7, seed=99)
        img = Image.open(io.BytesIO(png)).convert("RGB")
        msg = C.decode_strip(img)
        self.assertIsInstance(msg, dict)
        self.assertEqual(msg.get("id"), 9)
        self.assertEqual(msg.get("text"), payload)

    def test_retina_scale_2(self):
        payload = "x"
        cells = C.encode_cells(1, payload)
        # Render at logical size then nearest-neighbor upscale 2×
        png = C.render_strip_png(cells, cell=4, cells_per_row=200, max_rows=48, seed=3)
        img = Image.open(io.BytesIO(png)).convert("RGB")
        big = img.resize((img.width * 2, img.height * 2), Image.NEAREST)
        scale = C.infer_scale(big.width, scale_hint=2)
        self.assertEqual(scale, 2)
        msg = C.decode_strip(big, scale=2)
        self.assertEqual(msg, {"id": 1, "text": payload})

    def test_magic_mismatch_returns_none(self):
        img = Image.new("RGB", (800, 192), (0x30, 0x30, 0x30))
        self.assertIsNone(C.decode_strip(img))

    def test_checksum_error(self):
        payload = "hi"
        cells = C.encode_cells(3, payload)
        # Flip last cell to corrupt trailing bits often enough to break checksum
        if cells:
            cells[-1] = (cells[-1] + 1) % 8
            if len(cells) > 1:
                cells[-2] = (cells[-2] + 3) % 8
        png = C.render_strip_png(cells, seed=4)
        img = Image.open(io.BytesIO(png)).convert("RGB")
        msg = C.decode_strip(img)
        # May be None (magic) or checksum/truncated depending on corruption
        self.assertTrue(msg is None or msg.get("error") in ("checksum", "truncated", "length"))

    def test_cell_rgb_bits(self):
        self.assertEqual(C.cell_rgb(0), (0, 0, 0))
        self.assertEqual(C.cell_rgb(7), (255, 255, 255))
        self.assertEqual(C.cell_rgb(4), (255, 0, 0))
        self.assertEqual(C.cell_rgb(2), (0, 255, 0))
        self.assertEqual(C.cell_rgb(1), (0, 0, 255))

    def test_cli_test_image(self):
        payload = "cli-ok"
        cells = C.encode_cells(100, payload)
        with tempfile.TemporaryDirectory() as td:
            path = Path(td) / "t.png"
            C.render_strip_png(cells, path=path, seed=5)
            # Capture stdout
            import io as _io
            import contextlib

            buf = _io.StringIO()
            with contextlib.redirect_stdout(buf):
                code = mac_main(["--test-image", str(path), "--cell", "4", "--cells", "200", "--max-rows", "48"])
            self.assertEqual(code, 0)
            line = buf.getvalue().strip().splitlines()[-1]
            import json

            ev = json.loads(line)
            self.assertEqual(ev["id"], 100)
            self.assertEqual(ev["text"], payload)



def _hello_cells(seq=575, text="hello from session test"):
    return C.encode_cells(seq, text), seq, text


def _place_strip(strip: Image.Image, *, canvas: tuple[int, int], offset: tuple[int, int], scale: float, blur: float = 0) -> Image.Image:
    """Paste a strip onto a canvas, optionally scaling (Retina / Looks-like) and blurring."""
    img = strip
    if scale != 1:
        nw = max(1, int(round(strip.width * scale)))
        nh = max(1, int(round(strip.height * scale)))
        img = strip.resize((nw, nh), Image.Resampling.BILINEAR if abs(scale - round(scale)) > 0.01 else Image.Resampling.NEAREST)
    if blur:
        img = img.filter(ImageFilter.GaussianBlur(radius=blur))
    bg = Image.new("RGB", canvas, (0x20, 0x20, 0x28))
    bg.paste(img, offset)
    return bg


class FinderAndLegacyDecodeTests(unittest.TestCase):
    def _decode(self, img, **kw):
        return C.decode_image(img, **kw)

    def _assert_hello(self, img, seq=575, text="hello from session test"):
        msg = self._decode(img)
        self.assertIsNotNone(msg, "decode returned None")
        self.assertNotIn("error", msg or {})
        self.assertEqual(msg.get("id"), seq)
        self.assertEqual(msg.get("text"), text)

    def test_finder_on_plain_strip(self):
        cells, seq, text = _hello_cells()
        png = C.render_strip_png_with_finder(cells)
        img = Image.open(io.BytesIO(png)).convert("RGB")
        loc = C.locate_finder(img)
        self.assertIsNotNone(loc)
        self.assertEqual(loc["x"], 0)
        self.assertEqual(loc["y"], 0)
        self.assertEqual(loc["cell"], 4)
        self._assert_hello(img, seq, text)

    def test_legacy_fallback_without_finder(self):
        cells, seq, text = _hello_cells()
        png = C.render_strip_png(cells)
        img = Image.open(io.BytesIO(png)).convert("RGB")
        self.assertIsNone(C.locate_finder(img))
        self._assert_hello(img, seq, text)

    def test_1800x1169_scale_2(self):
        cells, seq, text = _hello_cells()
        png = C.render_strip_png_with_finder(cells)
        strip = Image.open(io.BytesIO(png)).convert("RGB")
        # Top of an 1800x1169@2 framebuffer (3600 wide); full height unused.
        img = _place_strip(strip, canvas=(3600, 800), offset=(0, 0), scale=2.0)
        loc = C.locate_finder(img)
        self.assertIsNotNone(loc)
        self.assertEqual(loc["cell"], 8)
        self._assert_hello(img, seq, text)

    def test_1800x1169_scale_1_68(self):
        cells, seq, text = _hello_cells()
        png = C.render_strip_png_with_finder(cells)
        strip = Image.open(io.BytesIO(png)).convert("RGB")
        # 14-inch MBP "More Space": 1800x1169 points, native 3024x1964 (ratio 1.68).
        img = _place_strip(strip, canvas=(3024, 700), offset=(0, 0), scale=1.68)
        loc = C.locate_finder(img)
        self.assertIsNotNone(loc)
        self.assertGreaterEqual(loc["cell"], 6)
        self.assertLessEqual(loc["cell"], 8)
        self._assert_hello(img, seq, text)

    def test_3440x1440_scale_1(self):
        cells, seq, text = _hello_cells()
        png = C.render_strip_png_with_finder(cells)
        strip = Image.open(io.BytesIO(png)).convert("RGB")
        img = _place_strip(strip, canvas=(3440, 400), offset=(0, 0), scale=1.0)
        loc = C.locate_finder(img)
        self.assertEqual(loc["cell"], 4)
        self._assert_hello(img, seq, text)

    def test_2560x1440_scale_1(self):
        cells, seq, text = _hello_cells()
        png = C.render_strip_png_with_finder(cells)
        strip = Image.open(io.BytesIO(png)).convert("RGB")
        img = _place_strip(strip, canvas=(2560, 400), offset=(0, 0), scale=1.0)
        self._assert_hello(img, seq, text)

    def test_windowed_title_bar(self):
        cells, seq, text = _hello_cells()
        png = C.render_strip_png_with_finder(cells)
        strip = Image.open(io.BytesIO(png)).convert("RGB")
        # 22pt title bar at Retina 2x = 44 px, plus a 28pt variant.
        for bar in (22, 28, 44):
            img = _place_strip(strip, canvas=(1800, 600), offset=(0, bar), scale=1.0)
            loc = C.locate_finder(img)
            self.assertIsNotNone(loc, f"no finder with title bar {bar}")
            self.assertEqual(loc["y"], bar)
            self._assert_hello(img, seq, text)

    def test_ui_scale_variants(self):
        cells, seq, text = _hello_cells()
        for ui, expect_lo, expect_hi in ((0.8, 3, 4), (1.0, 4, 4), (1.2, 4, 6)):
            png = C.render_strip_png_with_finder(cells, cell=4)
            strip = Image.open(io.BytesIO(png)).convert("RGB")
            img = _place_strip(strip, canvas=(1600, 500), offset=(0, 0), scale=ui)
            loc = C.locate_finder(img)
            self.assertIsNotNone(loc, f"no finder at ui scale {ui}")
            self.assertGreaterEqual(loc["cell"], expect_lo, f"cell at ui {ui}: {loc}")
            self.assertLessEqual(loc["cell"], expect_hi, f"cell at ui {ui}: {loc}")
            self._assert_hello(img, seq, text)

    def test_mild_blur_and_jitter(self):
        cells, seq, text = _hello_cells()
        png = C.render_strip_png_with_finder(cells, jitter=18, seed=11)
        strip = Image.open(io.BytesIO(png)).convert("RGB")
        img = _place_strip(strip, canvas=(2000, 500), offset=(0, 0), scale=2.0, blur=0.6)
        self._assert_hello(img, seq, text)

    def test_letterboxed_not_at_origin(self):
        cells, seq, text = _hello_cells()
        png = C.render_strip_png_with_finder(cells)
        strip = Image.open(io.BytesIO(png)).convert("RGB")
        img = _place_strip(strip, canvas=(1920, 800), offset=(40, 60), scale=1.0)
        loc = C.locate_finder(img)
        self.assertEqual((loc["x"], loc["y"]), (40, 60))
        self._assert_hello(img, seq, text)

    def test_legacy_800x192_scale_1_and_2(self):
        cells, seq, text = _hello_cells()
        png = C.render_strip_png(cells)
        strip = Image.open(io.BytesIO(png)).convert("RGB")
        self._assert_hello(strip, seq, text)
        big = strip.resize((strip.width * 2, strip.height * 2), Image.Resampling.NEAREST)
        self._assert_hello(big, seq, text)




class TestInferScale(unittest.TestCase):
    def test_generous_1x_crop_is_not_treated_as_2x(self):
        # 0.1.38 capture region is 1200px wide; logical strip is 200*4=800.
        self.assertEqual(C.infer_scale(1200, cells=200, cell=4, scale_hint=1.0), 1)
        self.assertEqual(C.infer_scale(1200, cells=200, cell=4), 1)

    def test_true_2x_still_infers_2(self):
        self.assertEqual(C.infer_scale(1600, cells=200, cell=4, scale_hint=2), 2)
        self.assertEqual(C.infer_scale(1600, cells=200, cell=4), 2)

    def test_exact_logical_width_is_1(self):
        self.assertEqual(C.infer_scale(800, cells=200, cell=4, scale_hint=1), 1)
        self.assertEqual(C.infer_scale(800, cells=200, cell=4), 1)

if __name__ == "__main__":
    unittest.main()
