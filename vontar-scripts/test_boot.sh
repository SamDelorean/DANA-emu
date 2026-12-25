#!/usr/bin/env bash
B=/home/spc/projects/dana; P=$B/DANA-emu; D=$P/runtime/diag
C=$(mktemp -d $D/work/cfg.XXXXXX); cp $P/config/palm-uk15/*.cfg $C/
cd $D; echo "PRUEBA_ARRANQUE $(date)"
timeout 1200 ./bin/dana-diag asmdana -rom $D/work/uk15_qualify_20261025/UK15_private.raw -cfg_directory $C -snapshot_directory $B/snap -video none -sound none -nothrottle -skip_gameinfo -seconds_to_run 30 2>&1 | tail -n 60
echo "PRUEBA rc=${PIPESTATUS[0]} $(date)"
for f in $(find $B/snap -name '*.png' -newer $B/test_boot.sh); do rclone copyto $f gdrive:TMP_DANA_VONTAR/dana_boot_30s.png && echo PNG_SUBIDO $f; done
rm -rf $C
