#!/usr/bin/env python3
"""Two Danas in dana-diag, in step and joined by their infrared ports.

Usage: irda_two_danas.py OUTDIR FRAMES LAUNCHER DRIVE_LUA NVRAM_A NVRAM_B STEPS_A STEPS_B

Each emulator's infrared peer (:serial1:stream) is a socket; this program passes
the bytes from one to the other and writes them to OUTDIR/wire.txt. irda_two_danas.lua
keeps both at the same frame and the peer at the speed of the guest.
"""
import os
import select
import socket
import subprocess
import sys
import time
from pathlib import Path

HERE = Path(__file__).resolve().parent


def main():
    out, frames, launcher, drive, nv_a, nv_b, steps_a, steps_b = sys.argv[1:]
    out = Path(out).resolve()
    out.mkdir(parents=True, exist_ok=True)
    for name in ("ab", "ba"):
        if not (out / name).exists():
            os.mkfifo(out / name)
    servers, procs = [], []
    for me, nv, steps in (("a", nv_a, steps_a), ("b", nv_b, steps_b)):
        s = socket.create_server(("127.0.0.1", 0))
        servers.append(s)
        (out / me).mkdir(exist_ok=True)
        env = dict(os.environ, NOR_WORK="1", PALM_NVRAM=nv, DANA_LCD_DUMP_DIR=str(out / me), OS3K_FRAMES=frames,
                   STEPS=steps, DRIVE_LUA=drive, IR_ME=me, IR_SYNC=str(out), IR_PORT=str(s.getsockname()[1]),
                   SDL_VIDEODRIVER="dummy", SDL_AUDIODRIVER="dummy")
        # SIGPIPE stays ignored in the emulators: the first to finish closes its pipe.
        procs.append(subprocess.Popen(
            [launcher, "-video", "none", "-sound", "none", "-nothrottle", "-skip_gameinfo", "-nowriteconfig",
             "-autoboot_script", str(HERE / "irda_two_danas.lua"), "-autoboot_delay", "0"],
            env=env, stdout=open(out / me / "run.log", "w"), stderr=subprocess.STDOUT, restore_signals=False))
    ends = {}
    with open(out / "wire.txt", "w", buffering=1) as log:
        start = time.time()
        while any(p.poll() is None for p in procs):
            ready, _, _ = select.select(servers + list(ends.values()), [], [], 1)
            for s in ready:
                if s in servers:
                    ends[servers.index(s)] = s.accept()[0]
                    continue
                i = next(k for k, v in ends.items() if v is s)
                try:
                    data = s.recv(4096)
                except OSError:
                    data = b""
                if not data:
                    del ends[i]
                    continue
                log.write(f"{time.time() - start:.3f} {'ab'[i]} {data.hex()}\n")
                if 1 - i in ends:
                    try:
                        ends[1 - i].sendall(data)
                    except OSError:
                        pass
    print("TWO_DONE", [p.returncode for p in procs], flush=True)


if __name__ == "__main__":
    main()
