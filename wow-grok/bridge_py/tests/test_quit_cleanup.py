"""Quit must stop every WoWGrok helper, and launch must clear orphaned helpers.

Regression for 2026-12-11: after menu-bar Quit, capture helper PID 96444
(started Dec 3, PPID 1) kept running, and macOS then treated it as the running
WoWGrok, so reopening the app did nothing.
"""
from __future__ import annotations

import os
import shutil
import signal
import subprocess
import sys
import tempfile
import time
import unittest
from pathlib import Path
from unittest import mock

from bridge_py import proc_cleanup
from bridge_py.proc_cleanup import Proc

EXE = "/Applications/WoWGrok.app/Contents/MacOS/WoWGrok"


class TestParsePs(unittest.TestCase):
    def test_matches_only_this_app_binary(self):
        out = "\n".join(
            [
                f"  100     1 {EXE}",
                f"  101   100 {EXE} --no-supervisor",
                f"  102     1 {EXE} --run-capture-mac --cell 4 --cells 200 --max-rows 48 --interval-ms 250 --process-name World of Warcraft",
                "  103     1 /Applications/WoWGrok.app/Contents/MacOS/WoWGrokHelper --run-capture-mac",
                f"  104   500 /usr/bin/grep {EXE}",
                "  105     1 /Applications/Other.app/Contents/MacOS/WoWGrok",
                f"  106   100 {EXE} --onboard-setup",
            ]
        )
        procs = proc_cleanup.parse_ps(out, EXE)
        self.assertEqual([p.pid for p in procs], [100, 101, 102, 106])
        by_pid = {p.pid: p for p in procs}
        self.assertTrue(by_pid[102].is_capture)
        self.assertTrue(by_pid[102].orphaned())
        self.assertFalse(by_pid[101].is_capture)
        self.assertFalse(by_pid[101].orphaned())


class TestTerminateEscalation(unittest.TestCase):
    def test_sigterm_then_sigkill_for_survivor(self):
        sent: list[tuple[int, int]] = []
        alive = {11: True, 12: True}

        def fake_kill(pid: int, sig: int) -> None:
            if sig == 0:
                if not alive.get(pid):
                    raise ProcessLookupError
                return
            sent.append((pid, sig))
            if pid == 11 and sig == signal.SIGTERM:
                alive[11] = False
            if sig == signal.SIGKILL:
                alive[pid] = False

        clock = {"t": 0.0}

        def fake_sleep(s: float) -> None:
            clock["t"] += s

        with mock.patch.object(proc_cleanup.time, "monotonic", lambda: clock["t"]), \
                mock.patch.object(proc_cleanup.subprocess, "run", lambda *a, **k: subprocess.CompletedProcess(a, 0, "", "")):
            left = proc_cleanup.terminate_pids(
                [11, 12], timeout=1.0, kill=fake_kill, sleep=fake_sleep
            )
        self.assertEqual(left, [])
        self.assertIn((11, signal.SIGTERM), sent)
        self.assertIn((12, signal.SIGTERM), sent)
        self.assertNotIn((11, signal.SIGKILL), sent)
        self.assertIn((12, signal.SIGKILL), sent)

    def test_never_signals_self(self):
        sent = []
        proc_cleanup.terminate_pids([os.getpid()], kill=lambda p, s: sent.append((p, s)))
        self.assertEqual([s for s in sent if s[1] != 0], [])


@unittest.skipIf(sys.platform == "win32", "uses POSIX ps and signals")
@unittest.skipUnless(Path("/bin/sleep").exists() and Path("/bin/ps").exists(), "needs /bin/sleep and ps")
class TestQuitThenRelaunchWithOrphan(unittest.TestCase):
    """Real processes: an orphaned 'capture helper' whose parent already exited."""

    def setUp(self):
        self.tmp = Path(tempfile.mkdtemp(prefix="wowgrok-quit-"))
        self.exe = self.tmp / "WoWGrok.app" / "Contents" / "MacOS" / "WoWGrok"
        self.exe.parent.mkdir(parents=True)
        self.spawned: list[int] = []
        # A script, so extra helper flags are accepted (GNU sleep rejects them).
        self.exe.write_text("#!" + sys.executable + "\nimport time\ntime.sleep(300)\n")
        os.chmod(self.exe, 0o755)
        self.init_pid = os.getppid() if os.getppid() != os.getpid() else 1
        # Who reaps orphans here: PID 1 on macOS/launchd; on Linux a subreaper
        # (containers) may adopt them instead. Detect from our own orphan.
        self.init_pid = self._reaper_pid()


    def tearDown(self):
        for pid in self.spawned:
            try:
                os.kill(pid, signal.SIGKILL)
            except OSError:
                pass
        shutil.rmtree(self.tmp, ignore_errors=True)

    def _reaper_pid(self) -> int:
        code = (
            "import subprocess,sys;"
            f"p=subprocess.Popen([{str(self.exe)!r},'--run-capture-mac'], stdout=subprocess.DEVNULL, stderr=subprocess.DEVNULL);"
            "print(p.pid, flush=True)"
        )
        pid = int(subprocess.check_output([sys.executable, "-c", code], text=True).strip())
        self.spawned.append(pid)
        time.sleep(0.3)
        ppid = subprocess.run(["/bin/ps", "-o", "ppid=", "-p", str(pid)], capture_output=True, text=True).stdout.strip()
        try:
            os.kill(pid, signal.SIGKILL)
        except OSError:
            pass
        return int(ppid) if ppid.isdigit() else 1

    def _spawn_orphan_capture(self) -> int:
        # Child starts the helper and exits, so the helper is reparented to PID 1.
        code = (
            "import subprocess,sys;"
            f"p=subprocess.Popen([{str(self.exe)!r},'--run-capture-mac','--cell','4','300'], stdout=subprocess.DEVNULL, stderr=subprocess.DEVNULL);"
            "print(p.pid, flush=True)"
        )
        out = subprocess.check_output([sys.executable, "-c", code], text=True)
        pid = int(out.strip())
        self.spawned.append(pid)
        for _ in range(50):
            procs = {p.pid: p for p in proc_cleanup.list_app_processes(str(self.exe))}
            if pid in procs and procs[pid].ppid == self.init_pid:
                return pid
            time.sleep(0.1)
        self.fail("helper did not become an orphan (PPID 1)")

    def _running(self, pid: int) -> bool:
        try:
            os.kill(pid, 0)
        except OSError:
            return False
        st = subprocess.run(["/bin/ps", "-o", "stat=", "-p", str(pid)], capture_output=True, text=True).stdout.strip()
        return bool(st) and not st.startswith("Z")

    def test_quit_stops_orphaned_capture_helper(self):
        orphan = self._spawn_orphan_capture()
        helper = subprocess.Popen([str(self.exe), "--run-capture-mac", "300"])
        bridge_child = subprocess.Popen([str(self.exe), "--no-supervisor", "300"])
        self.spawned += [helper.pid, bridge_child.pid]
        with mock.patch.object(sys, "platform", "darwin"):
            stopped = proc_cleanup.stop_other_app_processes("menu Quit", exe=str(self.exe))
        self.assertIn(orphan, stopped)
        self.assertIn(helper.pid, stopped)
        self.assertIn(bridge_child.pid, stopped)
        for pid in (orphan, helper.pid, bridge_child.pid):
            self.assertFalse(self._running(pid), f"pid {pid} survived quit")

    def test_relaunch_clears_orphan_then_app_can_start(self):
        orphan = self._spawn_orphan_capture()
        self.assertTrue(self._running(orphan))
        with mock.patch.object(sys, "platform", "darwin"):
            cleared = proc_cleanup.clear_leftovers_on_launch(exe=str(self.exe), init_pid=self.init_pid)
        self.assertIn(orphan, cleared)
        self.assertFalse(self._running(orphan))
        # Relaunch: nothing from this app is left to be mistaken for a running instance.
        self.assertEqual(proc_cleanup.list_app_processes(str(self.exe)), [])

    def test_launch_leaves_healthy_bridge_alone_but_ends_capture(self):
        # A bridge with a live parent (not PID 1) is not a leftover.
        bridge = subprocess.Popen([str(self.exe), "--no-supervisor", "300"])
        cap = subprocess.Popen([str(self.exe), "--run-capture-mac", "300"])
        self.spawned += [bridge.pid, cap.pid]
        time.sleep(0.2)
        with mock.patch.object(sys, "platform", "darwin"):
            cleared = proc_cleanup.clear_leftovers_on_launch(exe=str(self.exe), init_pid=self.init_pid)
        self.assertIn(cap.pid, cleared)
        self.assertNotIn(bridge.pid, cleared)
        self.assertTrue(self._running(bridge.pid))

    def test_quit_escalates_to_sigkill_when_sigterm_ignored(self):
        code = (
            "import signal,time;"
            "signal.signal(signal.SIGTERM, signal.SIG_IGN);"
            "time.sleep(300)"
        )
        stub = subprocess.Popen([sys.executable, "-c", code])
        self.spawned.append(stub.pid)
        time.sleep(0.3)
        left = proc_cleanup.terminate_pids([stub.pid], timeout=0.5)
        self.assertEqual(left, [])
        stub.wait(timeout=5)
        self.assertEqual(stub.returncode, -signal.SIGKILL)


class TestQuitWiring(unittest.TestCase):
    def test_menu_quit_cleans_before_terminate(self):
        src = (Path(__file__).resolve().parents[1] / "bridge.py").read_text()
        body = src[src.index("    def on_quit() -> None:"):]
        body = body[: body.index("signal.signal(signal.SIGINT")]
        self.assertIn("stop_other_app_processes", body)
        menubar = (Path(__file__).resolve().parents[1] / "menubar.py").read_text()
        self.assertIn("_do_quit()", menubar)

    def test_supervisor_sweeps_on_exit(self):
        src = (Path(__file__).resolve().parents[1] / "supervisor.py").read_text()
        self.assertGreaterEqual(src.count("_sweep_app_processes("), 3)

    def test_launch_clears_leftovers(self):
        src = (Path(__file__).resolve().parents[1] / "__main__.py").read_text()
        self.assertIn("clear_leftovers_on_launch", src)

    def test_capture_helper_exits_when_orphaned(self):
        src = (Path(__file__).resolve().parents[1] / "capture_mac.py").read_text()
        self.assertIn("os.getppid() == 1", src)


if __name__ == "__main__":
    unittest.main()
