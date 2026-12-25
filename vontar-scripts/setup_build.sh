#!/usr/bin/env bash
set -euo pipefail
B=/home/spc/projects/dana; P=$B/DANA-emu; S=$P/runtime/diag/source; W=$P/runtime/diag/work/uk15_qualify_20261025
L=$B/dana_vontar_build.log; R=
for r in gdrive: googledrive:; do if rclone backend copyid $r 1LY_Ykm3RysWe4vutxWeFRnwSTCxlIcFg $B/dl/ ; then R=$r; break; fi; done
up(){ [ -n "$R" ] && rclone copyto $L ${R}TMP_DANA_VONTAR/dana_vontar_build.log || true; }
trap 'rc=$?; echo "FIN rc=$rc $(date)"; up' EXIT
echo "INICIO $(date) remote=$R"; [ -n "$R" ]
[ -d $P/.git ] || git clone -q https://github.com/SamDelorean/DANA-emu $P
git -C $P log -1 --oneline
mkdir -p $W $P/runtime/diag/bin
python3 -I - $B/dl $W/UK15_private.raw <<'PY'
import sys,io,zipfile,struct,hashlib,pathlib
def find(z):
    for n in z.namelist():
        if n.endswith('ROMUpdater_enUK150R1.prc'): return z.read(n)
        if n.lower().endswith('.zip'):
            r=find(zipfile.ZipFile(io.BytesIO(z.read(n))))
            if r: return r
d=find(zipfile.ZipFile(next(pathlib.Path(sys.argv[1]).glob('*.zip'))))
c=struct.unpack_from('>H',d,76)[0]
e=[struct.unpack_from('>4sHI',d,78+10*i) for i in range(c)]
o=[x[2] for x in e]+[len(d)]
f=sorted((x[1],d[o[i]:o[i+1]]) for i,x in enumerate(e) if x[0]==b'Flas')
assert all(sum(v[:-4])&0xffffffff==int.from_bytes(v[-4:],'big') for _,v in f)
raw=b''.join(v[:-4] for _,v in f)
h=hashlib.sha256(raw).hexdigest(); print('ROM',len(raw),h)
assert h=='2f607705738e470d892bfefb9a5dcae1fb3c4195d070c358224e20c93bf365e3'
pathlib.Path(sys.argv[2]).write_bytes(raw)
PY
echo ROM_OK; up
if [ ! -f $S/makefile ]; then
 git init -q $S; git -C $S fetch -q --depth 1 https://github.com/SamDelorean/mame-as3k c4e48388ca620472643110db2941ce70aa5f3c07; git -C $S checkout -q FETCH_HEAD
 cp -r $P/src/. $S/src/
 python3 -I - $S/src/mame/mame.lst <<'PY'
import sys
p=sys.argv[1];s=open(p,'rb').read();a=b'@source:skeleton/alphasma.cpp\n'
assert s.count(a)==1 and b'asmdana' not in s
open(p,'wb').write(s.replace(a,b'@source:skeleton/alphasdana.cpp\nasmdana\n\n'+a,1))
PY
 for p in 025_dana_host_cursor_blink_sdl2 026_dana_cursor_as2k_writer_380_190; do git -C $S apply $P/patches/$p.patch; echo "patch $p OK"; done
fi
echo FUENTE_OK; up
cd $S
(sleep 120; up) &
make -j2 TARGET=mame SUBTARGET=danadiag SOURCES=src/mame/skeleton/alphasdana.cpp BUILDDIR=build/dana-diag DEBUG=1 PRECOMPILE=0 TOOLS=0 USE_QTDEBUG=0 REGENIE=1 NOWERROR=1 || make -j1 TARGET=mame SUBTARGET=danadiag SOURCES=src/mame/skeleton/alphasdana.cpp BUILDDIR=build/dana-diag DEBUG=1 PRECOMPILE=0 TOOLS=0 USE_QTDEBUG=0 REGENIE=1 NOWERROR=1
mv $S/danadiagd $P/runtime/diag/bin/dana-diag
sha256sum $P/runtime/diag/bin/dana-diag
$P/runtime/diag/bin/dana-diag -validate asmdana && echo VALIDATE_OK
bash /home/spc/projects/dana/test_boot.sh
