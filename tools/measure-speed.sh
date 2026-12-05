#!/usr/bin/env bash
# Speed of dana-diag with window and sound, without -log. Same DanaRun campaign.
# A: normal throttle (everyday use). B: -nothrottle (headroom).
set -uo pipefail
D=/home/spc/projects/dana; R=$D/DANA-emu; OUT=$D/speed/out_$(date +%Y%m%d_%H%M); mkdir -p "$OUT"
export DISPLAY="${DISPLAY:-:0}" XDG_RUNTIME_DIR="${XDG_RUNTIME_DIR:-/run/user/$(id -u)}"
[[ -n "${XAUTHORITY:-}" || ! -f $HOME/.Xauthority ]] || export XAUTHORITY=$HOME/.Xauthority
# Pick an X authority that really opens the display; abort instead of hanging.
command -v xset >/dev/null || { echo "ERROR: xset not available for display check" >&2; exit 1; }
ok=
for a in "${XAUTHORITY:-}" "$HOME/.Xauthority" "$XDG_RUNTIME_DIR/gdm/Xauthority" \
 $(for e in /proc/[0-9]*/environ; do [[ -O $e && -r $e ]] && tr '\0' '\n' <"$e" 2>/dev/null | sed -n 's/^XAUTHORITY=//p'; done | sort -u); do
 [[ -n "$a" && -r "$a" ]] || continue
 if XAUTHORITY="$a" timeout 5 xset q >/dev/null 2>&1; then export XAUTHORITY="$a"; ok=1; break; fi
done
[[ $ok ]] || { echo "ERROR: no usable X authority for DISPLAY=$DISPLAY" >&2; exit 1; }
SD=$(ls -td $D/danarun/out_* | head -1)
host(){ echo "$1 $(date +%T) load=$(cut -d' ' -f1-3 /proc/loadavg) khz=$(cat /sys/devices/system/cpu/cpu*/cpufreq/scaling_cur_freq 2>/dev/null | tr '\n' ' ') gov=$(cat /sys/devices/system/cpu/cpu0/cpufreq/scaling_governor 2>/dev/null) mC=$(cat /sys/class/thermal/thermal_zone0/temp 2>/dev/null)"; }
{ echo "DISPLAY=$DISPLAY nproc=$(nproc) SD=$SD"; host idle; ps -eo pcpu,comm --sort=-pcpu | head -6; } > "$OUT/host.txt"
run(){
  local n=$1; shift; mkdir -p "$OUT/$n/nvram"
  [[ -d $R/runtime/diag/nvram ]] && cp -r $R/runtime/diag/nvram/. "$OUT/$n/nvram/"
  ( sleep 60; host "$n-60s"; ps -eo pcpu,comm --sort=-pcpu | head -6 ) >> "$OUT/host.txt" & local w=$!
  DANA_REPO_ROOT=$R DANA_LCD_DUMP_DIR="$OUT/$n" timeout -k 10 600 $R/tools/run-palm-uk15.sh -skip_gameinfo -nowriteconfig \
    -nvram_directory "$OUT/$n/nvram" -sd1 "$SD/DANAPALM.img" -sd2 "$SD/DANATOS.img" \
    -autoboot_script $R/tests/palm_uk15_danarun_boot.lua -autoboot_delay 0 "$@" > "$OUT/$n/run.log" 2>&1
  echo "rc=$?" >> "$OUT/$n/run.log"; kill $w 2>/dev/null
  python3 - "$OUT/$n" <<'PY'
import glob, struct, sys, zlib
def chunk(t, d): return struct.pack(">I", len(d)) + t + d + struct.pack(">I", zlib.crc32(t + d))
fs = sorted(glob.glob(sys.argv[1] + "/f_*.bin"))
if fs:
    b = open(fs[-1], "rb").read()
    raw = b"".join(b"\0" + bytes(255 ^ c for c in b[y*70:(y+1)*70]) for y in range(160))
    open(sys.argv[1] + "/final.png", "wb").write(b"\x89PNG\r\n\x1a\n" + chunk(b"IHDR", struct.pack(">IIBBBBB", 560, 160, 1, 0, 0, 0, 0)) + chunk(b"IDAT", zlib.compress(raw)) + chunk(b"IEND", b""))
PY
  { echo "== $n"; cat "$OUT/$n/run.log"; grep -E 'VEC80=|DANARUN_TAPPED|END' "$OUT/$n/danarun.txt" | tail -5; } >> "$OUT/summary_$n.txt"
  rclone copy "$OUT" "gdrive:TMP_DANA_VONTAR/speed/$(basename "$OUT")" --exclude '*.bin' --exclude 'nvram/**'
}
run A_normal
run B_nothrottle -nothrottle
echo "DONE $(date +%T)" > "$OUT/DONE.txt"
rclone copy "$OUT" "gdrive:TMP_DANA_VONTAR/speed/$(basename "$OUT")" --exclude '*.bin' --exclude 'nvram/**'
