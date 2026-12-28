#!/usr/bin/env python3
"""Make a patched copy of Jolla's AppSupport Bluetooth bridge so that pairing
events for an Android-side bond are delivered to Android instead of BlueZ.

Tested ONLY on appsupport-bridge-bt-0.9.8-1.6.1.jolla.aarch64 (Sailfish OS 5.2,
Jolla Phone 2026). The script refuses any other binary.

Usage (on a PC or anywhere with Python 3):
    scp root@jolla:/usr/sbin/appsupport-bridge-bt bridge.orig
    python3 patch-bridge.py bridge.orig bridge.patched
    scp bridge.patched root@jolla:/root/appsupport-bridge-bt.patched

The patch is a single instruction: in the HCI event router (vaddr 0x42ac64),
the branch `cbz w0, 0x42ad64` at vaddr 0x42acbc (file offset 0x2acbc) sends
pairing events (0x16, 0x17, 0x31-0x33, 0x3d) to BlueZ. It is replaced by NOP.
The original file is never modified; pair-android.sh only bind-mounts the copy
for the few minutes the pairing takes.
"""
import hashlib, sys

ORIG_MD5 = "253d82af5e5a2b8734813128f90b9336"
PATCHED_MD5 = "ffa4936cf392b883bfc6230dfe5612df"
OFFSET = 0x2ACBC
OLD = bytes.fromhex("40050034")   # cbz w0, 0x42ad64
NEW = bytes.fromhex("1f2003d5")   # nop

def main():
    if len(sys.argv) != 3:
        sys.exit(__doc__)
    src, dst = sys.argv[1], sys.argv[2]
    data = bytearray(open(src, "rb").read())
    md5 = hashlib.md5(data).hexdigest()
    if md5 == PATCHED_MD5:
        sys.exit("input is already the patched binary")
    if md5 != ORIG_MD5:
        sys.exit(f"unknown bridge build (md5 {md5}); only 0.9.8-1.6.1 is supported")
    if data[OFFSET:OFFSET + 4] != OLD:
        sys.exit("expected instruction not found at offset 0x2acbc")
    data[OFFSET:OFFSET + 4] = NEW
    assert hashlib.md5(data).hexdigest() == PATCHED_MD5
    open(dst, "wb").write(data)
    print(f"wrote {dst} (md5 {PATCHED_MD5})")

if __name__ == "__main__":
    main()
