#!/usr/bin/env python3
"""Build a 64 MiB MBR/FAT16 raw SD image (8.3 names only, stdlib only).
usage: make_dana_boot_sd.py OUT.img LABEL [SRC=/CARD/PATH ...]"""
import os, struct, sys

# DANA_SD_MIB: card size in MiB (default 64). A smaller card makes test images
# quicker to build, copy and check; it no longer affects SD write speed.
SEC, START, SPC, ROOTENT = 512, 2048, 4, 512
TOTAL = int(os.environ.get("DANA_SD_MIB", "64")) * 2048
FATSZ = 128 if TOTAL == 131072 else ((TOTAL // SPC + 2) * 2 + SEC - 1) // SEC
PSIZE = TOTAL - START
ROOTSEC = ROOTENT * 32 // SEC
DATA = 1 + 2 * FATSZ + ROOTSEC          # first data sector inside partition
CLUSTERS = (PSIZE - DATA) // SPC
CSIZE = SPC * SEC
assert 4085 <= CLUSTERS < 65525 and (CLUSTERS + 2) * 2 <= FATSZ * SEC

def name83(n):
    base, _, ext = n.upper().partition(".")
    assert 0 < len(base) <= 8 and len(ext) <= 3, n
    return (base.ljust(8) + ext.ljust(3)).encode("ascii")

def entry(raw, attr, cluster, size):
    date = ((2026 - 1980) << 9) | (1 << 5) | 1
    return struct.pack("<11sBBBHHHHHHHI", raw, attr, 0, 0, 0, date, date, 0, 0, date, cluster, size)

def build(out, label, files):
    img = bytearray(TOTAL * SEC)
    fat = [0] * (CLUSTERS + 2)
    fat[0], fat[1] = 0xFFF8, 0xFFFF
    nxt = [2]
    def alloc(data):
        n = max(1, (len(data) + CSIZE - 1) // CSIZE)
        first = nxt[0]; nxt[0] += n
        for i in range(n):
            c = first + i
            fat[c] = 0xFFFF if i == n - 1 else c + 1
            off = (START + DATA + (c - 2) * SPC) * SEC
            part = data[i * CSIZE:(i + 1) * CSIZE]
            img[off:off + len(part)] = part
        return first
    tree = {}
    for src, dst in files:
        parts = [p for p in dst.split("/") if p]
        node = tree
        for p in parts[:-1]:
            node = node.setdefault(p.upper(), {})
        node[parts[-1].upper()] = open(src, "rb").read()
    def emit(node, me, parent):
        out_ = []
        for n, v in node.items():
            if isinstance(v, dict):
                c = alloc(bytes(CSIZE))                      # one cluster per directory
                body = entry(b".          ", 0x10, c, 0) + entry(b"..         ", 0x10, me, 0)
                body += emit(v, c, me)
                assert len(body) <= CSIZE
                off = (START + DATA + (c - 2) * SPC) * SEC
                img[off:off + len(body)] = body
                out_.append(entry(name83(n), 0x10, c, 0))
            else:
                out_.append(entry(name83(n), 0x20, alloc(v) if v else 0, len(v)))
        return b"".join(out_)
    lab = label.upper().ljust(11)[:11].encode("ascii")
    root = entry(lab, 0x08, 0, 0) + emit(tree, 0, 0)
    r = (START + 1 + 2 * FATSZ) * SEC
    img[r:r + len(root)] = root
    table = struct.pack("<%dH" % len(fat), *fat)
    for k in range(2):
        off = (START + 1 + k * FATSZ) * SEC
        img[off:off + len(table)] = table
    boot = bytearray(SEC)
    boot[0:3] = b"\xeb\x3c\x90"; boot[3:11] = b"MSDOS5.0"
    struct.pack_into("<HBHBHHBHHHII", boot, 11, SEC, SPC, 1, 2, ROOTENT, 0, 0xF8, FATSZ, 63, 255, START, PSIZE)
    struct.pack_into("<BBBI11s8s", boot, 36, 0x80, 0, 0x29, 0x44414E41, lab, b"FAT16   ")
    boot[510:512] = b"\x55\xaa"
    img[START * SEC:(START + 1) * SEC] = boot
    struct.pack_into("<B3sB3sII", img, 446, 0x00, b"\x20\x21\x00", 0x06, b"\xfe\xff\xff", START, PSIZE)
    img[510:512] = b"\x55\xaa"
    open(out, "wb").write(img)

if __name__ == "__main__":
    build(sys.argv[1], sys.argv[2], [a.split("=", 1) for a in sys.argv[3:]])
