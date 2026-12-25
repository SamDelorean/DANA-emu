#!/usr/bin/env bash
B=/home/spc/projects/dana; P=$B/DANA-emu; O=$B/alphaword_$(date +%Y%m%d_%H%M); mkdir -p $O $P/runtime/diag/work
R=gdrive:TMP_DANA_VONTAR/alphaword
echo "INICIO $(date) salida=$O"
cd $P
SDL_VIDEODRIVER=dummy SDL_AUDIODRIVER=dummy DANA_REPO_ROOT=$P DANA_LCD_DUMP_DIR=$O DANA_TRACE_FILE=$O/trace.txt DANA_CALENDAR_PROBE=$O/calendar.txt \
 timeout 1500 ./tools/run-palm-uk15.sh -video none -nothrottle -skip_gameinfo -nowriteconfig -autoboot_script $P/tests/palm_uk15_keyboard_native.lua -autoboot_delay 0 > $O/run.out 2>&1
echo "PRUEBA rc=$? $(date)" | tee -a $O/run.out
python3 -I - $O <<'PY'
import sys,glob,zlib,struct
def chunk(t,d): return struct.pack('>I',len(d))+t+d+struct.pack('>I',zlib.crc32(t+d))
for f in glob.glob(sys.argv[1]+'/calib_*.bin'):
    d=open(f,'rb').read()
    if len(d)!=11200: continue
    raw=b''.join(b'\0'+bytes(v^255 for v in d[y*70:y*70+70]) for y in range(160))
    open(f[:-4]+'.png','wb').write(b'\x89PNG\r\n\x1a\n'+chunk(b'IHDR',struct.pack('>IIBBBBB',560,160,1,0,0,0,0))+chunk(b'IDAT',zlib.compress(raw))+chunk(b'IEND',b''))
PY
ls $O
rclone copy $O $R --include '*.png' --include '*.txt' --include run.out && echo SUBIDO
echo "FIN $(date)"
rclone copyto $B/alphaword.log $R/alphaword.log
