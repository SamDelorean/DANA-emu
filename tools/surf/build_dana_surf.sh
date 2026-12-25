#!/bin/sh
# Build dana-diag natively on Surf (ARMv7, musl) in an isolated tree.
# Recipe = Vontar's setup_build.sh (MAME base, overlay, patches) + the Surf
# musl profile proven for AS2K/ASPRO/AS3K/Writer. One make job, low priority.
# Usage: sh build_dana_surf.sh        (run detached: setsid nohup sh ... &)
set -eu
umask 077

ROOT=/home/user/Projects/alphasmart/dana-stable
REPO="$ROOT/source/DANA-emu"
MAME_REF=/home/user/Projects/alphasmart/as2k-surf-native/sources/mame-as3k
MAME_COMMIT=c4e48388ca620472643110db2941ce70aa5f3c07
MAME_URL=https://github.com/SamDelorean/mame-as3k.git
DRIVER_REL=src/mame/skeleton/alphasdana.cpp
BUILD_ROOT="$ROOT/build/mame-armv7"
SRC="$BUILD_ROOT/source"
LOG="$ROOT/logs/build-dana.log"
STATUS="$ROOT/status/build-dana.status"
LOCK="$ROOT/status/build-dana.lock"

mkdir -p "$ROOT/logs" "$ROOT/status" "$ROOT/build"
[ ! -e "$LOCK" ] || { echo "BLOCKED_BUILD_LOCK_EXISTS: $LOCK"; exit 20; }
mkdir "$LOCK"
STEP=PREFLIGHT
exec >"$LOG" 2>&1
finish() {
  rc=$?
  trap - EXIT HUP INT TERM
  { echo "TASK=DANA_SURF_ARMV7_BUILD"; echo "STEP=$STEP"; echo "EXIT=$rc";
    if [ "$rc" -eq 0 ]; then echo "STATUS=PASS"; else echo "STATUS=FAIL"; fi
    echo "END=$(date -u +%Y-%m-%dT%H:%M:%SZ)"; } >"$STATUS"
  rmdir "$LOCK" 2>/dev/null || true
  echo "BUILD_END step=$STEP exit=$rc"
  exit "$rc"
}
trap finish EXIT HUP INT TERM

echo "DANA_SURF_BUILD_START=$(date -u +%Y-%m-%dT%H:%M:%SZ)"
[ "$(uname -m)" = armv7l ] || { echo "BLOCKED_WRONG_ARCH"; exit 2; }
for t in git make gcc g++ python3 tar sha256sum; do
  command -v "$t" >/dev/null 2>&1 || { echo "BLOCKED_MISSING_TOOL=$t"; exit 2; }
done
[ -d "$REPO/.git" ] || { echo "BLOCKED_DANA_SOURCE_MISSING"; exit 2; }
[ "$(git -C "$REPO" remote get-url origin)" = "https://github.com/SamDelorean/DANA-emu.git" ] || { echo "BLOCKED_ORIGIN"; exit 3; }
if ps -eo comm | grep -E '^(cc1plus|make|g\+\+)$' >/dev/null 2>&1; then echo "BLOCKED_COMPILER_ACTIVE"; exit 5; fi
[ ! -e "$SRC" ] || { echo "BLOCKED_BUILD_TREE_EXISTS (move it to build/mame-armv7/archive first)"; exit 6; }
[ "$(df -Pk "$ROOT" | awk 'NR==2{print $4}')" -gt 3145728 ] || { echo "BLOCKED_DISK_NEEDS_OVER_3_GIB"; exit 4; }
MEM_KB=$(awk '/MemAvailable:/ {print $2}' /proc/meminfo)
[ "$MEM_KB" -gt 900000 ] || { echo "BLOCKED_MEMORY_NEEDS_OVER_900MB MEM_KB=$MEM_KB"; exit 4; }

STEP=SYNC_DANA_SOURCE
# Never trust an existing clone: compare with origin before using it.
git -C "$REPO" diff --quiet && git -C "$REPO" diff --cached --quiet || { echo "BLOCKED_SOURCE_HAS_LOCAL_EDITS"; exit 3; }
BRANCH="${DANA_BRANCH:-main}"
git -C "$REPO" fetch --depth 1 origin "$BRANCH"
git -C "$REPO" checkout -q -B "$BRANCH" FETCH_HEAD
DANA_COMMIT=$(git -C "$REPO" rev-parse HEAD)
echo "DANA_COMMIT=$DANA_COMMIT BRANCH=$BRANCH"
echo "DRIVER_SHA256=$(sha256sum "$REPO/$DRIVER_REL" | awk '{print $1}')"

STEP=EXPORT_MAME_BASE
mkdir -p "$SRC"
if [ -d "$MAME_REF/.git" ] && git -C "$MAME_REF" cat-file -e "$MAME_COMMIT^{commit}" 2>/dev/null; then
  git -C "$MAME_REF" archive --format=tar "$MAME_COMMIT" | tar -xf - -C "$SRC"
else
  T="$BUILD_ROOT/fetch.git"
  git init -q --bare "$T"
  git -C "$T" fetch -q --depth 1 "$MAME_URL" "$MAME_COMMIT"
  git -C "$T" archive --format=tar FETCH_HEAD | tar -xf - -C "$SRC"
  rm -rf "$T"
fi
[ -s "$SRC/makefile" ] || { echo "BLOCKED_MAME_EXPORT_INCOMPLETE"; exit 7; }
echo "$MAME_COMMIT" >"$BUILD_ROOT/mame-base-commit.txt"

STEP=OVERLAY_DANA
cp -r "$REPO/src/." "$SRC/src/"
python3 -B - "$SRC/src/mame/mame.lst" <<'PY'
import sys
p=sys.argv[1]; s=open(p,'rb').read(); a=b'@source:skeleton/alphasma.cpp\n'
if s.count(a)!=1 or b'asmdana' in s: raise SystemExit('BLOCKED_MAME_LST_LAYOUT')
open(p,'wb').write(s.replace(a,b'@source:skeleton/alphasdana.cpp\nasmdana\n\n'+a,1))
print('MAME_LST_OK')
PY
cd "$SRC"
for p in 025_dana_host_cursor_blink_sdl2 026_dana_cursor_as2k_writer_380_190; do
  git apply "$REPO/patches/$p.patch" || { echo "BLOCKED_PATCH_$p"; exit 8; }
  echo "patch $p OK"
done

STEP=MUSL_BX_PATCH
BX="$SRC/3rdparty/bx"
python3 -B - "$BX/include/bx/platform.h" "$BX/src/file.cpp" "$BX/src/thread.cpp" <<'PY'
from pathlib import Path
import sys
platform,file_cpp,thread_cpp=map(Path,sys.argv[1:])
def sub(txt,old,new,why):
    if txt.count(old)!=1: raise SystemExit('BLOCKED '+why)
    return txt.replace(old,new,1)
p=platform.read_text()
p=sub(p,"#define BX_CRT_NEWLIB 0\n","#define BX_CRT_NEWLIB 0\n#define BX_CRT_MUSL   0\n","platform decl")
old="#\telif BX_PLATFORM_BSD\n#\t\tundef  BX_CRT_BSD\n#\t\tdefine BX_CRT_BSD 1"
p=sub(p,old,old+"\n#\telif BX_PLATFORM_LINUX && !defined(__GLIBC__)\n#\t\tundef  BX_CRT_MUSL\n#\t\tdefine BX_CRT_MUSL 1","platform detect")
p=sub(p,"\t&& !BX_CRT_NEWLIB","\t&& !BX_CRT_NEWLIB \\\n\t&& !BX_CRT_MUSL","platform none")
p=sub(p,"#elif BX_CRT_NEWLIB\n","#elif BX_CRT_MUSL\n#\tdefine BX_CRT_NAME \"musl libc\"\n#elif BX_CRT_NEWLIB\n","platform name")
f=file_cpp.read_text()
old="#\telif 0                   \\\n"
f=sub(f,old,"#\telif BX_CRT_MUSL\n#\t\tdefine fseeko64 fseeko\n#\t\tdefine ftello64 ftello\n"+old,"file.cpp")
t=thread_cpp.read_text()
old="#\tinclude <pthread.h>\n#\tif BX_PLATFORM_BSD"
t=sub(t,old,"#\tinclude <pthread.h>\n#\tif BX_CRT_MUSL && BX_PLATFORM_LINUX\n#\t\tinclude <sys/prctl.h>\n#\tendif\n#\tif BX_PLATFORM_BSD","thread.cpp")
platform.write_text(p); file_cpp.write_text(f); thread_cpp.write_text(t)
print('BX_MUSL_PATCH_APPLIED')
PY
printf '#include <bx/platform.h>\n#if BX_CRT_NONE || !BX_CRT_MUSL\n#error BX musl detection failed\n#endif\n' | c++ -E -x c++ -I"$BX/include" - >/dev/null
printf '#include <sys/types.h>\nstatic_assert(sizeof(off_t)==8,"off_t");\n' | c++ -std=c++17 -fsyntax-only -x c++ -

STEP=COMPILE_ARMV7_J1
export MAKEFLAGS='ARCHITECTURE='
export PLATFORM=arm NOASM=1 FORCE_DRC_C_BACKEND=1 NO_OPENGL=1 NO_USE_XINPUT=1 NO_USE_PORTAUDIO=1 NO_USE_PULSEAUDIO=1 NO_USE_PIPEWIRE=1 NO_USE_MIDI=1 USE_QTDEBUG=0 NOWERROR=1 OPTIMIZE=1 REGENIE=1
echo "BUILD_COMMAND=make -j1 TARGET=mame SUBTARGET=danadiag SOURCES=$DRIVER_REL BUILDDIR=build/dana-diag DEBUG=1 PRECOMPILE=0 TOOLS=0 OSD=sdl"
nice -n 10 make -C "$SRC" -j1 TARGET=mame SUBTARGET=danadiag SOURCES="$DRIVER_REL" BUILDDIR=build/dana-diag DEBUG=1 PRECOMPILE=0 TOOLS=0 USE_QTDEBUG=0 REGENIE=1 NOWERROR=1 OSD=sdl
[ -x "$SRC/danadiagd" ] || { echo "BLOCKED_BINARY_MISSING"; exit 9; }

STEP=VALIDATE_AND_STAGE
"$SRC/danadiagd" -validate asmdana
mkdir -p "$ROOT/bin"
cp "$SRC/danadiagd" "$ROOT/bin/dana-diag.new"
{ echo "DANA_COMMIT=$DANA_COMMIT"; echo "MAME_BASE=$MAME_COMMIT";
  echo "BIN_SHA256=$(sha256sum "$ROOT/bin/dana-diag.new" | awk '{print $1}')";
  echo "BUILT=$(date -u +%Y-%m-%dT%H:%M:%SZ)"; echo "INSTALL=NOT_PERFORMED (run install_dana_surf.sh)"; } >"$ROOT/bin/dana-diag.manifest"
STEP=COMPLETE
echo "DANA_SURF_BUILD_PASS"
