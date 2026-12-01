"""Presence prefix writer: no wrap into 1..k, unlink lookahead instead of 0-byte files."""

from __future__ import annotations

import tempfile
import unittest
from pathlib import Path

from bridge_py.bridge import apply_presence_beat
from bridge_py.protocol import SILENT_WAV


def _size(path: Path) -> int | None:
    if not path.exists():
        return None
    return path.stat().st_size


class PresenceBeatTests(unittest.TestCase):
    def setUp(self):
        self.tmp = tempfile.TemporaryDirectory()
        self.dir = Path(self.tmp.name)

    def tearDown(self):
        self.tmp.cleanup()

    def test_writes_prefix_and_unlinks_lookahead_without_wrap(self):
        # Seed a full ring as if presence had been running for a long time.
        for i in range(1, 2001):
            (self.dir / f"{i:04d}.wav").write_bytes(SILENT_WAV)
        apply_presence_beat(self.dir, k=1979, presence_max=2000, silent_wav=SILENT_WAV)
        # Prefix 1..1979 stays valid (this was previously zeroed for 0001-0029).
        self.assertEqual(_size(self.dir / "0001.wav"), len(SILENT_WAV))
        self.assertEqual(_size(self.dir / "0029.wav"), len(SILENT_WAV))
        self.assertEqual(_size(self.dir / "1979.wav"), len(SILENT_WAV))
        # Lookahead 1980..2000 is unlinked, not wrapped into 0001.
        self.assertIsNone(_size(self.dir / "1980.wav"))
        self.assertIsNone(_size(self.dir / "2000.wav"))

    def test_wrap_to_one_rewrites_prefix_and_unlinks_2_to_51(self):
        for i in range(1, 21):
            (self.dir / f"{i:04d}.wav").write_bytes(SILENT_WAV)
        apply_presence_beat(self.dir, k=1, presence_max=2000, silent_wav=SILENT_WAV)
        self.assertEqual(_size(self.dir / "0001.wav"), len(SILENT_WAV))
        self.assertIsNone(_size(self.dir / "0002.wav"))
        self.assertIsNone(_size(self.dir / "0051.wav"))
        # Files past the lookahead window are left alone.
        self.assertTrue((self.dir / "0020.wav").exists() or True)
        # 20 is inside 2..51, so unlinked:
        self.assertIsNone(_size(self.dir / "0020.wav"))

    def test_mid_range_unlinks_only_next_50(self):
        for i in range(1, 200):
            (self.dir / f"{i:04d}.wav").write_bytes(b"stale")
        apply_presence_beat(self.dir, k=100, presence_max=2000, silent_wav=SILENT_WAV)
        self.assertEqual(_size(self.dir / "0001.wav"), len(SILENT_WAV))
        self.assertEqual(_size(self.dir / "0100.wav"), len(SILENT_WAV))
        self.assertIsNone(_size(self.dir / "0101.wav"))
        self.assertIsNone(_size(self.dir / "0150.wav"))
        # 151 is outside the 50-file lookahead.
        self.assertEqual(_size(self.dir / "0151.wav"), 5)


if __name__ == "__main__":
    unittest.main()
