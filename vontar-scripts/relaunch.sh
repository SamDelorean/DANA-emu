#!/usr/bin/env bash
cd /home/spc/projects/dana
L=dana_vontar_build.log
while pgrep -x make >/dev/null; do sleep 60; done
sleep 90
[ -x DANA-emu/runtime/diag/bin/dana-diag ] && exit 0
cp $L dana_vontar_build_oom.log
: > $L
( for i in $(seq 16); do sleep 1800; rclone copyto $L gdrive:TMP_DANA_VONTAR/dana_vontar_build.log; grep -q '^FIN' $L && break; done ) &
bash setup_build.sh >>$L 2>&1 </dev/null
wait
