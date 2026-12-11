"""Find and stop WoWGrok processes that belong to this app bundle (macOS).

Why this exists (0.1.40 quit fix):
- Menu-bar Quit calls ``rumps.quit_application()`` -> ``NSApplication.terminate_``,
  which ends the process inside AppKit. Code placed *after* the menu loop
  (the old ``_kill_sibling_wowgrok_pids()`` call) never ran on Quit.
- The old cleanup also searched with ``pgrep -f``. On macOS, pgrep never lists
  itself or its ancestors, so a supervisor that ran it could not see itself,
  and the bridge could not see its supervisor.
- The old cleanup only sent SIGTERM and never checked or escalated.

This module lists processes with ``ps`` (no ancestor exclusion), matches only
processes whose executable is this app's ``WoWGrok`` binary, sends SIGTERM,
waits briefly, then SIGKILLs anything still alive.
"""
from __future__ import annotations

import os
import re
import signal
import subprocess
import sys
import time
from dataclasses import dataclass
from typing import Callable, Iterable

HELPER_FLAGS = ("--run-capture-mac", "--run-capture-win", "--no-supervisor", "--onboard-setup")
CAPTURE_FLAGS = ("--run-capture-mac", "--run-capture-win")

_PS = "/bin/ps"


@dataclass(frozen=True)
class Proc:
    pid: int
    ppid: int
    args: str

    @property
    def is_capture(self) -> bool:
        return any(f" {flag}" in f" {self.args}" for flag in CAPTURE_FLAGS)

    def orphaned(self, init_pid: int = 1) -> bool:
        """True when the parent is gone and the process was reparented.

        On macOS that parent is launchd (PID 1). ``init_pid`` lets callers pass
        the pid of the reaper (normally 1).
        """
        return self.ppid == init_pid


def bundle_executable() -> str | None:
    """Path of this app's ``WoWGrok`` binary when running frozen, else None."""
    if not getattr(sys, "frozen", False):
        return None
    return os.path.realpath(sys.executable)


def _exe_pattern(exe: str) -> re.Pattern[str]:
    # argv[0] is the binary path, followed by end of string or a space + args.
    # Also accept the unresolved path spelling.
    alts = {exe, os.path.realpath(exe)}
    joined = "|".join(re.escape(a) for a in sorted(alts))
    # argv[0] is the binary. When the same file is a script (tests), ps shows
    # "<interpreter> <script> args"; accept that form only for an interpreter.
    interp = r"(?:\S*/)?(?:python\S*|sh|bash|zsh)\s+"
    return re.compile("^(?:" + interp + ")?(?:" + joined + r")(?:\s|$)")


def parse_ps(output: str, exe: str) -> list[Proc]:
    pat = _exe_pattern(exe)
    procs: list[Proc] = []
    for line in output.splitlines():
        parts = line.strip().split(None, 2)
        if len(parts) < 3:
            continue
        pid_s, ppid_s, args = parts
        if not (pid_s.isdigit() and ppid_s.isdigit()):
            continue
        if not pat.match(args):
            continue
        procs.append(Proc(int(pid_s), int(ppid_s), args))
    return procs


def list_app_processes(
    exe: str | None = None,
    *,
    run: Callable[..., subprocess.CompletedProcess] = subprocess.run,
) -> list[Proc]:
    """All running processes started from this app's binary (any role)."""
    exe = exe or bundle_executable()
    if not exe:
        return []
    try:
        cp = run(
            [_PS, "-axo", "pid=,ppid=,command="],
            capture_output=True,
            text=True,
            timeout=10,
        )
    except (OSError, subprocess.SubprocessError):
        return []
    return parse_ps(cp.stdout or "", exe)


def _alive(pid: int, kill: Callable[[int, int], None]) -> bool:
    try:
        kill(pid, 0)
    except ProcessLookupError:
        return False
    except PermissionError:
        return True
    except OSError:
        return False
    # kill(pid, 0) succeeds for zombies too; treat a zombie as gone.
    try:
        cp = subprocess.run(
            [_PS, "-o", "stat=", "-p", str(pid)], capture_output=True, text=True, timeout=5
        )
        if "Z" in (cp.stdout or "").strip():
            return False
    except (OSError, subprocess.SubprocessError):
        pass
    return True


def terminate_pids(
    pids: Iterable[int],
    *,
    timeout: float = 3.0,
    kill: Callable[[int, int], None] = os.kill,
    sleep: Callable[[float], None] = time.sleep,
    log: Callable[[str], None] | None = None,
) -> list[int]:
    """SIGTERM each pid, wait up to ``timeout``, SIGKILL survivors.

    Returns pids still alive afterwards (normally empty). Never signals self.
    """
    me = os.getpid()
    targets = [p for p in dict.fromkeys(int(p) for p in pids) if p != me and p > 1]
    for pid in targets:
        try:
            kill(pid, signal.SIGTERM)
        except (ProcessLookupError, PermissionError, OSError):
            pass
    deadline = time.monotonic() + timeout
    alive = [p for p in targets if _alive(p, kill)]
    while alive and time.monotonic() < deadline:
        sleep(0.1)
        alive = [p for p in alive if _alive(p, kill)]
    for pid in alive:
        if log:
            log(f"pid {pid} still alive after SIGTERM; sending SIGKILL")
        try:
            kill(pid, signal.SIGKILL)
        except (ProcessLookupError, PermissionError, OSError):
            pass
    if alive:
        end = time.monotonic() + 2.0
        while alive and time.monotonic() < end:
            sleep(0.1)
            alive = [p for p in alive if _alive(p, kill)]
    return alive


def stop_other_app_processes(
    reason: str,
    *,
    exe: str | None = None,
    keep: Iterable[int] = (),
    only_capture: bool = False,
    log: Callable[[str], None] | None = None,
    timeout: float = 3.0,
) -> list[int]:
    """Stop every other process of this app (helpers, bridge, orphans with PPID 1).

    ``only_capture`` limits this to ``--run-capture-*`` helpers (used on launch,
    where a leftover capture helper is the thing that blocks a fresh start).
    Returns the pids that were targeted.
    """
    if sys.platform == "win32":
        return []
    exe = exe or bundle_executable()
    if not exe:
        return []
    skip = {os.getpid(), *keep}
    procs = [p for p in list_app_processes(exe) if p.pid not in skip]
    if only_capture:
        procs = [p for p in procs if p.is_capture]
    if not procs:
        return []
    desc = ", ".join(
        f"{p.pid}(ppid {p.ppid}{', capture' if p.is_capture else ''})" for p in procs
    )
    if log:
        log(f"[quit-fix] {reason}: stopping WoWGrok processes {desc}")
    left = terminate_pids([p.pid for p in procs], timeout=timeout, log=log)
    if left and log:
        log(f"[quit-fix] {reason}: still running after SIGKILL: {left}")
    return [p.pid for p in procs]


def clear_leftovers_on_launch(
    *,
    exe: str | None = None,
    log: Callable[[str], None] | None = None,
    init_pid: int = 1,
) -> list[int]:
    """On launch, end capture helpers and any WoWGrok process orphaned to PID 1.

    A live bridge/supervisor pair from a healthy running instance is not an
    orphan and is not a capture helper, so it is left alone.
    """
    if sys.platform == "win32":
        return []
    exe = exe or bundle_executable()
    if not exe:
        return []
    me = os.getpid()
    targets = [
        p
        for p in list_app_processes(exe)
        if p.pid != me and (p.is_capture or p.orphaned(init_pid))
    ]
    if not targets:
        return []
    desc = ", ".join(f"{p.pid}(ppid {p.ppid})" for p in targets)
    if log:
        log(f"[quit-fix] launch: ending leftover WoWGrok processes {desc}")
    terminate_pids([p.pid for p in targets], log=log)
    return [p.pid for p in targets]
