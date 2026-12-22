# SD writes: per-64 KiB chunk hashes instead of whole-image hashes

2026-12-18. **IMPLEMENTED / NATIVE PASS** (OS3K Dana SD Manager backup).
Files: `src/mame/skeleton/alphasdana_sd_image.h`, `tools/make_dana_boot_sd.py`.

## Problem

D7.5 ([D7_5_SD_WRITE_PERSISTENCE.md](D7_5_SD_WRITE_PERSISTENCE.md)) verified
every committed 512-byte sector by streaming the **whole** SD image three
times: current SHA1 plus predicted SHA1 before the write, and resulting SHA1
after it. On a 64 MiB card that is about 200 MB read per sector. A 4.6 MB OS3K
Dana backup (ROM.BIN 4 MiB + RAM.BIN 512 KiB + text files) took about
**5 hours**.

These hashes are an **emulator-only host-file guard**. They detect an image
file changed outside the emulator, a host write that did not land as
predicted, and a saved state that no longer matches its medium. A real SD card
does nothing similar: the Dana sends the block over SPI and the card programs
it. Real write speed depends on the SPI clock and the card, not on this guard.

## Change

- **Mount:** one pass computes the whole-image SHA1 (saved-state identity) and
  one SHA1 per 64 KiB chunk (the last chunk may be shorter).
- **Write:** only the chunk holding the sector is read. It must match its
  recorded hash before the write (`MEDIA_CHANGED_BEFORE_WRITE`) and must hash
  exactly as predicted with the new 512 bytes after it
  (`MEDIA_CHANGED_DURING_WRITE`). Write, `flush()` and 512-byte readback
  (`BACKEND_READBACK`) are unchanged. Any failure still quarantines the slot.
- **Whole-image SHA1** is marked stale after a write and recomputed only in
  the saved-state pre-save/post-load hooks. Before saving, every chunk is also
  compared with the recorded table: any outside change refuses the save. After
  loading, the state's SHA1 must match the medium, as before.
- Per-write cost goes from ~200 MB to 64 KiB. Guest-visible behaviour (data
  responses, busy, LBA advance, protection, quarantine) is unchanged.
- The chunk table costs 20 bytes per 64 KiB (10 MiB at the 32 GiB geometry
  maximum).

An intermediate test-only switch (`DANA_SD_FAST_WRITE=1`, skipping the hashes)
was used on 2026-12-18 and then **removed**: with chunk hashes the default
path is fast enough, so testing needs no switch.

`tools/make_dana_boot_sd.py` accepts `DANA_SD_MIB` (card size in MiB, default
64, FAT16). It only makes test images quicker to build and copy; it no longer
affects write speed.

## Evidence

| Date | Run | Result |
|---|---|---|
| 2026-12-18 | OS3K Dana SD Manager full backup on a 12 MiB card (`DANA_SD_MIB=12`), default write path: `backup/OS3K-20261218-095601` with ROM.BIN 4194304 B, RAM.BIN 524288 B, F1/F4.TXT, INFO.TXT 162 B; no `DANA_SD_WRITE_ERROR` | PASS, whole run 20 min (previously ~5 h) |

Built as `danadiagd` (`SUBTARGET=danadiag DEBUG=1`) on the Vontar and
installed as `runtime/diag/bin/dana-diag` there. Previous binaries were kept
beside it.
