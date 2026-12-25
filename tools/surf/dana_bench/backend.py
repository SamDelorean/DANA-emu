"""Dana test-bench backend: builds the dana-diag command line and manages the process.

Everything the Palm UK1.5 launcher (tools/run-palm-uk15.sh) does is reproduced here:
fixed NOR/SDIRQ profile, original ROM, native SDL window with the pen as light gun.
"""
import hashlib
import os
import shutil
import subprocess
import tempfile
import urllib.request
from dataclasses import dataclass, field
from pathlib import Path

ROOT = Path(os.environ.get("DANA_BENCH_ROOT", Path(__file__).resolve().parents[2]))
BIN = ROOT / "bin" / "dana-diag"
REPO = ROOT / "source" / "DANA-emu"
PROFILE_DIR = REPO / "config" / "palm-uk15"
DEFAULT_ROM = ROOT / "roms" / "asmdana" / "UK15_private.raw"
UK15_SHA256 = "2f607705738e470d892bfefb9a5dcae1fb3c4195d070c358224e20c93bf365e3"
IMAGES = ROOT / "images"
CAPTURES = ROOT / "captures"
LOGS = ROOT / "logs"
WORK = ROOT / "work"
EMUTOS_SHA256 = "efb055e5ac02526db069aec23c4b71b092fc48317aa4305e93a4a2f4e369243c"
DANARUN_URL = ("https://raw.githubusercontent.com/davidgiven/emutos/"
               "9c42ef0f2c2fa9d1e217fced9da68901b2326e8b/tools/danarun/danarun.prc")
DANARUN_BLOB_SHA1 = "37bb786229b6aafa0965750291b52b50e66f2d76"


@dataclass
class Options:
    rom: Path = DEFAULT_ROM
    sd1: Path | None = None
    sd2: Path | None = None
    sd_write: bool = False          # SD images are write-protected unless asked
    bootstrap_low: bool = False     # hold EMUBRK low at reset (silicon UART bootstrap)
    brec: Path | None = None        # B-record file loaded through the quickload device
    throttle: bool = True
    extra: list = field(default_factory=list)


def sha256(path: Path) -> str:
    h = hashlib.sha256()
    with open(path, "rb") as f:
        for chunk in iter(lambda: f.read(1 << 20), b""):
            h.update(chunk)
    return h.hexdigest()


def problems(o: Options) -> list:
    """Return human-readable reasons why the bench cannot start (empty = ready)."""
    out = []
    if not BIN.is_file() or not os.access(BIN, os.X_OK):
        out.append(f"Missing executable: {BIN}")
    if not (PROFILE_DIR / "asmdana.cfg").is_file():
        out.append(f"Missing boot profile: {PROFILE_DIR}/asmdana.cfg")
    if o.brec is None:
        if not Path(o.rom).is_file():
            out.append(f"Missing original UK1.5 firmware: {o.rom}")
    elif not Path(o.brec).is_file():
        out.append(f"Missing B-record file: {o.brec}")
    for name, p in (("SD1", o.sd1), ("SD2", o.sd2)):
        if p is not None and not Path(p).is_file():
            out.append(f"Missing {name} image: {p}")
    return out


def build_cfg(dest: Path, o: Options) -> None:
    """Copy the canonical profile and add the optional switches (verified, never guessed)."""
    text = (PROFILE_DIR / "asmdana.cfg").read_text(encoding="utf-8")
    must = ('tag=":NOR_PROFILE"', 'tag=":NOR_FACTORY"')
    if any(m not in text for m in must) or text.count('tag=":SDIRQ"') != 2:
        raise RuntimeError("Unexpected Palm UK1.5 boot profile")
    anchor = '      <port tag=":SDIRQ" type="CONFIG" mask="8" defvalue="8" value="0" />\n'
    if text.count(anchor) != 1:
        raise RuntimeError("Profile anchor not found")
    add = ""
    if o.bootstrap_low:
        add += '      <port tag=":EMUBRK" type="CONFIG" mask="1" defvalue="1" value="0" />\n'
    if o.sd_write:
        add += '      <port tag=":SDWRITE" type="CONFIG" mask="1" defvalue="0" value="1" />\n'
    dest.mkdir(parents=True, exist_ok=True)
    (dest / "asmdana.cfg").write_text(text.replace(anchor, anchor + add, 1), encoding="utf-8")
    shutil.copyfile(PROFILE_DIR / "default.cfg", dest / "default.cfg")


def command(o: Options, cfg_dir: Path) -> list:
    cmd = [str(BIN), "asmdana", "-cfg_directory", str(cfg_dir),
           "-snapshot_directory", str(CAPTURES), "-nvram_directory", str(ROOT / "nvram"),
           "-window", "-nomaximize", "-lightgun", "-lightgun_device", "lightgun",
           "-lightgunprovider", "sdl", "-nomouse", "-ui_active", "-skip_gameinfo",
           "-nowriteconfig", "-throttle" if o.throttle else "-nothrottle"]
    if o.brec is None:
        cmd += ["-rom", str(o.rom)]
    else:
        cmd += ["-quik", str(o.brec)]
    if o.sd1:
        cmd += ["-sd1", str(o.sd1)]
    if o.sd2:
        cmd += ["-sd2", str(o.sd2)]
    return cmd + list(o.extra)


class Session:
    def __init__(self):
        self.proc = None
        self.log = None
        self.cfg_tmp = None

    def running(self) -> bool:
        return self.proc is not None and self.proc.poll() is None

    def start(self, o: Options) -> Path:
        if self.running():
            raise RuntimeError("Already running")
        bad = problems(o)
        if bad:
            raise RuntimeError("\n".join(bad))
        for d in (CAPTURES, LOGS, WORK, ROOT / "nvram"):
            d.mkdir(parents=True, exist_ok=True)
        self.cfg_tmp = Path(tempfile.mkdtemp(prefix=".cfg.", dir=WORK))
        build_cfg(self.cfg_tmp, o)
        self.log = LOGS / "dana-bench.log"
        env = dict(os.environ, DANA_REPO_ROOT=str(REPO))
        with open(self.log, "w") as lf:
            lf.write("COMMAND: " + " ".join(command(o, self.cfg_tmp)) + "\n")
            self.proc = subprocess.Popen(command(o, self.cfg_tmp), cwd=WORK, env=env,
                                         stdout=lf, stderr=subprocess.STDOUT)
        return self.log

    def stop(self):
        if self.running():
            self.proc.terminate()
            try:
                self.proc.wait(5)
            except subprocess.TimeoutExpired:
                self.proc.kill()
        if self.cfg_tmp:
            shutil.rmtree(self.cfg_tmp, ignore_errors=True)
            self.cfg_tmp = None


def make_cards(emutos_rom: Path, outdir: Path = IMAGES) -> tuple:
    """Create DANAPALM.img (EmuTOS + DanaRun) and DANATOS.img with the repo tool."""
    if sha256(emutos_rom) != EMUTOS_SHA256:
        raise RuntimeError("emutos-dana.rom does not match the known SHA-256")
    outdir.mkdir(parents=True, exist_ok=True)
    prc = WORK / "danarun.prc"
    WORK.mkdir(parents=True, exist_ok=True)
    if not prc.is_file():
        with urllib.request.urlopen(DANARUN_URL, timeout=60) as r:
            prc.write_bytes(r.read())
    data = prc.read_bytes()
    blob = hashlib.sha1(b"blob %d\0" % len(data) + data).hexdigest()
    if blob != DANARUN_BLOB_SHA1:
        prc.unlink()
        raise RuntimeError("danarun.prc does not match the known blob hash")
    hello = WORK / "HELLO.TXT"
    hello.write_text("DANA-emu TOS card\n")
    tool = REPO / "tools" / "make_dana_boot_sd.py"
    run = lambda *a: subprocess.run(["python3", "-I", str(tool), *map(str, a)], check=True,
                                    capture_output=True, text=True)
    palm, tos = outdir / "DANAPALM.img", outdir / "DANATOS.img"
    run(palm, "DANAPALM", f"{emutos_rom}=/KERNEL.IMG", f"{prc}=/PALM/LAUNCHER/DANARUN.PRC")
    run(tos, "DANATOS", f"{hello}=/HELLO.TXT")
    return palm, tos
