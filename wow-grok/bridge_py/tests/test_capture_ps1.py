"""Windows capture reader (bridge_py/capture.ps1) must read both strip layouts.

Add-on 0.1.38+ paints a two-row finder header above the strip; 0.1.37 and older
start the strip at the top-left corner with magic C7 1A. The Windows script was
still on the old layout, so a 0.1.40 add-on could not be read on Windows.

The real script is run under PowerShell (pwsh, and Windows PowerShell 5.1 when
present) and its result is compared with strip_codec, the Mac decoder.
Skipped when no PowerShell is installed.
"""
from __future__ import annotations

import io
import json
import os
import re
import shutil
import subprocess
import sys
import tempfile
import unittest
from pathlib import Path

from PIL import Image

from bridge_py import strip_codec as C

PS1 = Path(__file__).resolve().parents[1] / "capture.ps1"
BG = (0x30, 0x30, 0x30)


def _shells() -> list[str]:
    found: list[str] = []
    env = os.environ.get("WOWGROK_PWSH")
    if env and Path(env).exists():
        found.append(env)
    for name in ("pwsh", "powershell"):
        p = shutil.which(name)
        if p and p not in found:
            found.append(p)
    return found


def _canvas(img: Image.Image, size=(1200, 320), at=(0, 0)) -> Image.Image:
    c = Image.new("RGB", size, BG)
    c.paste(img, at)
    return c


def _finder_png(cells: list[int]) -> Image.Image:
    return Image.open(io.BytesIO(C.render_strip_png_with_finder(cells))).convert("RGB")


def _legacy_png(cells: list[int]) -> Image.Image:
    return Image.open(io.BytesIO(C.render_strip_png(cells))).convert("RGB")


def _scaled(img: Image.Image, f: float) -> Image.Image:
    return img.resize((int(img.width * f), int(img.height * f)), Image.BILINEAR)


def _bgra(img: Image.Image) -> bytes:
    r, g, b = img.convert("RGB").split()
    a = Image.new("L", img.size, 255)
    return Image.merge("RGBA", (b, g, r, a)).tobytes()


class TestScriptShape(unittest.TestCase):
    """Cheap checks that run without PowerShell: constants must match the codec."""

    def setUp(self):
        self.src = PS1.read_text(encoding="utf-8")

    def test_constants_match_strip_codec(self):
        self.assertIn("const int Magic1 = 0x%X;" % C.MAGIC1, self.src)
        self.assertIn("const int Magic2 = 0x%X;" % C.MAGIC2, self.src)
        self.assertIn("const int FinderRows = %d;" % C.FINDER_ROWS, self.src)
        self.assertIn("const int RulerCells = %d;" % C.FINDER_RULER_CELLS, self.src)
        self.assertIn("const int FinderMinCell = %d;" % C.FINDER_MIN_CELL, self.src)
        key = ", ".join(str(v) for v in C.FINDER_KEY)
        self.assertIn("new int[] { %s }" % key, self.src)

    def test_reads_finder_and_keeps_legacy_fallback(self):
        self.assertIn("LocateFinder", self.src)
        self.assertIn("DecodeLegacy", self.src)
        self.assertIn("-TestImage", self.src)
        self.assertIn("-TestRaw", self.src)

    def test_no_newer_csharp_syntax(self):
        # Windows PowerShell 5.1 compiles Add-Type with C# 5.
        block = re.search(r'Add-Type -TypeDefinition @"\n(.*?)\n"@', self.src, re.S).group(1)
        self.assertNotIn('$"', block)
        self.assertNotIn("out var", block)
        self.assertNotIn("?.", block)
        self.assertNotIn("=>", block)


@unittest.skipUnless(_shells(), "needs PowerShell (pwsh or powershell)")
class TestCapturePs1Decoder(unittest.TestCase):
    @classmethod
    def setUpClass(cls):
        cls.tmp = Path(tempfile.mkdtemp(prefix="wowgrok-ps1-"))
        cls.msg = "Héllo wörld ✓ quest text. " * 6
        cls.cells = C.encode_cells(1234, cls.msg)

    @classmethod
    def tearDownClass(cls):
        shutil.rmtree(cls.tmp, ignore_errors=True)

    def _run(self, shell: str, img: Image.Image, name: str, use_png: bool = False) -> dict:
        img = img.convert("RGB")
        w, h = img.size
        if use_png:
            path = self.tmp / f"{name}.png"
            img.save(path)
            extra = ["-TestImage", str(path)]
        else:
            path = self.tmp / f"{name}.bin"
            path.write_bytes(_bgra(img))
            extra = ["-TestRaw", str(path), "-TestWidth", str(w), "-TestHeight", str(h)]
        cmd = [shell, "-NoProfile"]
        if os.name == "nt":
            cmd += ["-ExecutionPolicy", "Bypass"]
        cmd += ["-File", str(PS1), *extra]
        cp = subprocess.run(cmd, capture_output=True, timeout=180)
        out = cp.stdout.decode("utf-8", errors="replace").strip()
        self.assertTrue(out, f"no output from {shell}: {cp.stderr.decode(errors='replace')[:400]}")
        return json.loads(out.splitlines()[-1])

    def _python(self, img: Image.Image) -> dict:
        msg = C.decode_image(img.convert("RGB"))
        return msg if msg else {"error": "no valid strip in image"}

    def _check(self, name: str, img: Image.Image, expect_ok: bool = True):
        py = self._python(img)
        modes = [False] + ([True] if os.name == "nt" else [])
        for shell in _shells():
            for use_png in modes:
                with self.subTest(case=name, shell=Path(shell).name, png=use_png):
                    got = self._run(shell, img, name, use_png)
                    self.assertEqual(got, py)
                    if expect_ok:
                        self.assertEqual(got["id"], 1234)
                        self.assertEqual(got["text"], self.msg)

    def test_finder_strip_exact_size(self):
        self._check("finder_exact", _finder_png(self.cells))

    def test_finder_strip_in_capture_with_title_bar_offset(self):
        self._check("finder_offset", _canvas(_finder_png(self.cells), at=(37, 28)))

    def test_finder_strip_at_1_25x(self):
        self._check("finder_125", _canvas(_scaled(_finder_png(self.cells), 1.25), at=(3, 9)))

    def test_finder_strip_at_1_5x(self):
        self._check("finder_150", _canvas(_scaled(_finder_png(self.cells), 1.5), at=(0, 12)))

    def test_legacy_strip_exact_size(self):
        self._check("legacy_exact", _legacy_png(self.cells))

    def test_legacy_strip_in_1200x320_capture(self):
        self._check("legacy_1200", _canvas(_legacy_png(self.cells)))

    def test_finder_is_not_mistaken_for_legacy_payload(self):
        # Reading a finder frame as a legacy strip finds no magic; only the finder path decodes it.
        img = _canvas(_finder_png(self.cells))
        self.assertIsNone(C.decode_strip(img, scale=1))
        self._check("finder_not_legacy", img)

    def test_blank_frame_is_no_strip(self):
        img = Image.new("RGB", (1200, 320), BG)
        for shell in _shells():
            with self.subTest(shell=Path(shell).name):
                self.assertEqual(
                    self._run(shell, img, "blank"), {"error": "no valid strip in image"}
                )

    def test_corrupt_payload_is_rejected_not_decoded(self):
        bad = list(self.cells)
        bad[60] = (bad[60] + 1) % 8
        img = _canvas(_finder_png(bad), at=(0, 0))
        py = self._python(img)
        self.assertEqual(py, {"error": "checksum"})
        for shell in _shells():
            with self.subTest(shell=Path(shell).name):
                self.assertEqual(self._run(shell, img, "bad"), py)


if __name__ == "__main__":
    unittest.main()
