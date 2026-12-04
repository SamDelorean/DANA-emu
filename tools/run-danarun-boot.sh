#!/usr/bin/env bash
# One headless campaign: Palm OS UK1.5 + two SD images -> DanaRun -> EmuTOS.
# usage: run-danarun-boot.sh WORKDIR   (needs rclone remote gdrive:)
set -euo pipefail
ROOT="$(cd -- "$(dirname -- "${BASH_SOURCE[0]}")/.." && pwd -P)"
W="$(mkdir -p "$1" && cd "$1" && pwd -P)"
OUT="$W/out_$(date +%Y%m%d_%H%M)"; mkdir -p "$W/in" "$OUT"
cd "$W/in"
[[ -s emutos-dana.rom ]] || rclone backend copyid gdrive: 1pouN8wdPGZz_dPz94w18IxqsS8ZPl5PL ./
echo "efb055e5ac02526db069aec23c4b71b092fc48317aa4305e93a4a2f4e369243c  emutos-dana.rom" | sha256sum -c -
[[ -s danarun.prc ]] || curl -fsSL -o danarun.prc https://raw.githubusercontent.com/davidgiven/emutos/9c42ef0f2c2fa9d1e217fced9da68901b2326e8b/tools/danarun/danarun.prc
[[ "$( (printf 'blob %d\0' "$(stat -c%s danarun.prc)"; cat danarun.prc) | sha1sum | cut -d' ' -f1)" == 37bb786229b6aafa0965750291b52b50e66f2d76 ]]
echo "DANA-emu TOS card" > HELLO.TXT
python3 "$ROOT/tools/make_dana_boot_sd.py" "$OUT/DANAPALM.img" DANAPALM emutos-dana.rom=/KERNEL.IMG danarun.prc=/PALM/LAUNCHER/DANARUN.PRC
python3 "$ROOT/tools/make_dana_boot_sd.py" "$OUT/DANATOS.img" DANATOS HELLO.TXT=/HELLO.TXT
export DANA_REPO_ROOT="$ROOT" DANA_LCD_DUMP_DIR="$OUT" SDL_VIDEODRIVER=dummy SDL_AUDIODRIVER=dummy
rm -f "$ROOT/runtime/diag/error.log"
rc=0
timeout 1500 "$ROOT/tools/run-palm-uk15.sh" -video none -sound none -nothrottle -skip_gameinfo -nowriteconfig -log \
 -sd1 "$OUT/DANAPALM.img" -sd2 "$OUT/DANATOS.img" \
 -autoboot_script "$ROOT/tests/palm_uk15_danarun_boot.lua" -autoboot_delay 0 >"$OUT/run.log" 2>&1 || rc=$?
echo "rc=$rc" >>"$OUT/run.log"
if [[ -f "$ROOT/runtime/diag/error.log" ]]; then
 { grep -a -m60 'DANA_' "$ROOT/runtime/diag/error.log" || true; echo ---- TAIL; tail -n 60 "$ROOT/runtime/diag/error.log"; } >"$OUT/error_excerpt.txt"
fi
python3 - "$OUT" <<'PY'
import glob, struct, sys, zlib
def chunk(t, d): return struct.pack(">I", len(d)) + t + d + struct.pack(">I", zlib.crc32(t + d))
for f in glob.glob(sys.argv[1] + "/f_*.bin"):
    b = open(f, "rb").read()
    raw = b"".join(b"\0" + bytes(255 ^ c for c in b[y*70:(y+1)*70]) for y in range(160))
    open(f[:-3] + "png", "wb").write(b"\x89PNG\r\n\x1a\n" + chunk(b"IHDR", struct.pack(">IIBBBBB", 560, 160, 1, 0, 0, 0, 0)) + chunk(b"IDAT", zlib.compress(raw)) + chunk(b"IEND", b""))
PY
rclone copy "$OUT" "gdrive:TMP_DANA_VONTAR/danarun/$(basename "$OUT")" --exclude '*.img' --exclude '*.bin'
echo "DONE $OUT rc=$rc"
