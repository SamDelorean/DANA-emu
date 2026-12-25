# Dana test bench on Surf (ARMv7 / musl)

Branch `surf-bench-20261224`. Adds only host tooling; no emulator source changes.

- `tools/surf/build_dana_surf.sh`: isolated native build of the single `dana-diag` on Surf.
  MAME base `c4e48388ca620472643110db2941ce70aa5f3c07` (`SamDelorean/mame-as3k`), the repo `src/` overlay,
  `mame.lst` registration, patches 025 and 026, the musl `bx` patch, one make job. Status in `status/build-dana.status`.
- `tools/surf/install_dana_surf.sh`: validates the new binary (`-validate asmdana`), archives the previous one, installs the launcher.
- `tools/surf/dana_bench/`: GTK3 launcher (firmware, SD1/SD2 images, bootstrap B-record, EMUBRK low, SD writes, throttle,
  DANAPALM/DANATOS card creation). It runs `dana-diag` in its own SDL window with the same Palm UK1.5 profile as `tools/run-palm-uk15.sh`.

The original UK1.5 firmware is private and must be copied to `roms/asmdana/UK15_private.raw`
(SHA-256 `2f607705738e470d892bfefb9a5dcae1fb3c4195d070c358224e20c93bf365e3`).
