"""Ack/sig wavs: unlink when off, rising-edge write, clear leftover idle slots."""

from __future__ import annotations

import tempfile
import unittest
from pathlib import Path

from bridge_py.bridge import apply_signal_wav, unlink_idle_signal_wavs
from bridge_py.protocol import SILENT_WAV, slot_number


def _size(path: Path) -> int | None:
    if not path.exists():
        return None
    return path.stat().st_size


class SignalWavTests(unittest.TestCase):
    def setUp(self):
        self.tmp = tempfile.TemporaryDirectory()
        self.root = Path(self.tmp.name)
        self.ack = self.root / "WoWGrok" / "ack"
        self.sig = self.root / "WoWGrok" / "sig"
        self.ack.mkdir(parents=True)
        self.sig.mkdir(parents=True)

    def tearDown(self):
        self.tmp.cleanup()

    def test_on_unlinks_then_writes_silent_wav(self):
        path = self.ack / "010.wav"
        path.write_bytes(b"stale-not-silent")
        apply_signal_wav(path, True, SILENT_WAV)
        self.assertEqual(path.read_bytes(), SILENT_WAV)
        # Off then on is a missing-to-valid edge (no leftover 0-byte file in between).
        apply_signal_wav(path, False, SILENT_WAV)
        self.assertFalse(path.exists())
        apply_signal_wav(path, True, SILENT_WAV)
        self.assertEqual(path.read_bytes(), SILENT_WAV)

    def test_off_unlinks_and_does_not_leave_a_zero_byte_file(self):
        path = self.ack / "010.wav"
        path.write_bytes(SILENT_WAV)
        apply_signal_wav(path, False, SILENT_WAV)
        self.assertFalse(path.exists())

    def test_off_is_fine_when_missing(self):
        path = self.ack / "010.wav"
        apply_signal_wav(path, False, SILENT_WAV)
        self.assertFalse(path.exists())

    def test_startup_cleanup_unlinks_all_leftovers_when_no_jobs(self):
        for i in (1, 10, 200):
            (self.ack / f"{i:03d}.wav").write_bytes(SILENT_WAV)
            (self.sig / f"{i:03d}.wav").write_bytes(SILENT_WAV)
        unlink_idle_signal_wavs(self.root, keep_ids=set(), slots=200)
        self.assertEqual(list(self.ack.glob("*.wav")), [])
        self.assertEqual(list(self.sig.glob("*.wav")), [])

    def test_cleanup_keeps_in_flight_slot_and_drops_the_rest(self):
        # Id 610 uses slot 10; leave a leftover on slot 9 and 10 and 11.
        for i in (9, 10, 11):
            (self.ack / f"{i:03d}.wav").write_bytes(SILENT_WAV)
            (self.sig / f"{i:03d}.wav").write_bytes(SILENT_WAV)
        self.assertEqual(slot_number(610, 200), 10)
        unlink_idle_signal_wavs(self.root, keep_ids={610}, slots=200)
        self.assertEqual(_size(self.ack / "010.wav"), len(SILENT_WAV))
        self.assertEqual(_size(self.sig / "010.wav"), len(SILENT_WAV))
        self.assertIsNone(_size(self.ack / "009.wav"))
        self.assertIsNone(_size(self.sig / "009.wav"))
        self.assertIsNone(_size(self.ack / "011.wav"))
        self.assertIsNone(_size(self.sig / "011.wav"))

    def test_leftover_ack_on_slot_10_is_cleared_for_a_new_id_610(self):
        # The 0.1.38 stall: every ack slot already held SILENT_WAV, so Send of
        # #610 looked immediately acked and the strip was hidden.
        leftover = self.ack / "010.wav"
        leftover.write_bytes(SILENT_WAV)
        unlink_idle_signal_wavs(self.root, keep_ids=set(), slots=200)
        self.assertFalse(leftover.exists())
        apply_signal_wav(leftover, True, SILENT_WAV)
        self.assertEqual(_size(leftover), len(SILENT_WAV))


if __name__ == "__main__":
    unittest.main()
