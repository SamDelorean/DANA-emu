#!/bin/sh
# Install the built dana-diag and the GTK launcher inside dana-stable (user level, no sudo).
# Refuses to replace a working binary unless the new one passes -validate.
set -eu
ROOT=/home/user/Projects/alphasmart/dana-stable
STAGE="$ROOT/scripts/stage/tools/surf"   # extracted from branch surf-bench-20261224
NEW="$ROOT/bin/dana-diag.new"
[ -x "$NEW" ] || { echo "BLOCKED_NO_NEW_BINARY (run build_dana_surf.sh first)"; exit 2; }
"$NEW" -validate asmdana
if [ -f "$ROOT/bin/dana-diag" ]; then
  mkdir -p "$ROOT/bin/archive"
  mv "$ROOT/bin/dana-diag" "$ROOT/bin/archive/dana-diag.$(date -u +%Y%m%dT%H%M%SZ)"
fi
mv "$NEW" "$ROOT/bin/dana-diag"
mkdir -p "$ROOT/tools" "$ROOT/images" "$HOME/.local/share/applications"
rm -rf "$ROOT/tools/dana_bench"
cp -r "$STAGE/dana_bench" "$ROOT/tools/dana_bench"
cp "$STAGE/dana-bench-launcher" "$ROOT/dana-bench-launcher"
chmod +x "$ROOT/dana-bench-launcher"
sed "s#@ROOT@#$ROOT#" "$STAGE/dana-bench.desktop.in" > "$HOME/.local/share/applications/dana-bench.desktop"
python3 -B -m py_compile "$ROOT/tools/dana_bench/backend.py" "$ROOT/tools/dana_bench/frontend.py"
python3 -c 'import gi; gi.require_version("Gtk","3.0"); from gi.repository import Gtk'
sed -i 's/^BUILD=.*/BUILD=PASS/; s/^INSTALL=.*/INSTALL=PASS/' "$ROOT/source-manifest.txt" 2>/dev/null || true
echo "DANA_SURF_INSTALL_PASS"
