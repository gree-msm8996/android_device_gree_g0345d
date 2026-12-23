#!/usr/bin/env python3
"""Convert G0345D stock Goodix HAL `fingerprint_enumerate` (legacy HAL 2.1
async callback signature `int enumerate(fingerprint_device_t *dev)`) into the
synchronous HAL 1.0/2.0 signature expected by LineageOS'
hardware/lineage/interfaces/biometrics/fingerprint/2.0 wrapper:

    int fingerprint_enumerate(fingerprint_device_t *dev,
                              fingerprint_finger_id_t *results,
                              uint32_t *max_size);

The stock async implementation returns 0 without touching results/max_size;
the Lineage wrapper then reports 100 uninitialised fid=0 templates, and
framework's InternalCleanupClient removes them and clears the enrolled
fingerprints on every boot.

The replacement calls the exported stock helper
goodix_sensor_fp_enumerate(results, &size_bytes), returns the real template
pairs, and emits the single fid=0 placeholder required by the HIDL wrapper
when no template exists (otherwise EnumerateClient waits forever).

Source assembly is kept in fp_enumerate_sync.s for review.  Patching is
byte-for-byte in-place in .text (vaddr == file offset == 0x836c for both the
stock library and the patchelf-processed fingerprint.qcom.so).
"""
import argparse
import struct
import sys

BASE = 0x836C
TARGET = 0xCC50  # goodix_sensor_fp_enumerate
ORIG_PROLOGUE = struct.pack("<4I", 0xA9BD7BFD, 0xB00000C2, 0x910003FD, 0xA9025BF5)

WORDS = [
    0xA9BD7BFD,  # stp x29, x30, [sp, #-48]!
    0x910003FD,  # mov x29, sp
    0xA90153F3,  # stp x19, x20, [sp, #16]
    0xF90013F5,  # str x21, [sp, #32]
    0xAA0103F3,  # mov x19, x1          // results
    0xAA0203F4,  # mov x20, x2          // max_size ptr
    0xB9400055,  # ldr w21, [x2]        // max entries
    0x34000215,  # cbz w21, zero_out
    0x528000A3,  # mov w3, #5           // stock helper uses 40-byte buffer
    0x6B0302BF,  # cmp w21, w3
    0x1A8392B5,  # csel w21, w21, w3, ls
    0x531D72B5,  # lsl w21, w21, #3     // bytes
    0xB9002BF5,  # str w21, [sp, #40]
    0xAA1303E0,  # mov x0, x19
    0x9100A3E1,  # add x1, sp, #40
    0x94000000,  # bl goodix_sensor_fp_enumerate (filled below)
    0x35000200,  # cbnz w0, fail
    0xB9402BF5,  # ldr w21, [sp, #40]
    0x34000115,  # cbz w21, empty
    0x53037EB5,  # lsr w21, w21, #3     // bytes -> template count
    0xB9000295,  # str w21, [x20]
    0x52800000,  # mov w0, #0
    0x1400000B,  # b out
    0xB900029F,  # zero_out: str wzr, [x20]
    0x52800000,  # mov w0, #0
    0x14000008,  # b out
    0xB900027F,  # empty: str wzr, [x19]
    0xB900067F,  # str wzr, [x19, #4]
    0x52800035,  # mov w21, #1
    0xB9000295,  # str w21, [x20]
    0x52800000,  # mov w0, #0
    0x14000002,  # b out
    0xB900029F,  # fail: str wzr, [x20]
    0xF94013F5,  # out: ldr x21, [sp, #32]
    0xA94153F3,  # ldp x19, x20, [sp, #16]
    0xA8C37BFD,  # ldp x29, x30, [sp], #48
    0xD65F03C0,  # ret
]

BL_INDEX = 15
bl_pc = BASE + BL_INDEX * 4
BL_WORD = 0x94000000 | (((TARGET - bl_pc) >> 2) & 0x03FFFFFF)
WORDS[BL_INDEX] = BL_WORD
CODE = struct.pack("<%dI" % len(WORDS), *WORDS)


def patch(path, dry_run=False):
    data = bytearray(open(path, "rb").read())
    if bytes(data[BASE:BASE + len(CODE)]) == CODE:
        print(f"{path}: enumerate patch already applied")
        return True
    if bytes(data[BASE:BASE + 16]) != ORIG_PROLOGUE:
        print(f"{path}: unexpected bytes at {BASE:#x}: {bytes(data[BASE:BASE+16]).hex()}")
        return False
    if BASE + len(CODE) > 0x843C:
        raise SystemExit("patch overflows stock enumerate() body")
    if not dry_run:
        data[BASE:BASE + len(CODE)] = CODE
        open(path, "wb").write(data)
    print(f"{path}: patched fingerprint_enumerate @ {BASE:#x} ({len(CODE)} bytes, bl={BL_WORD:#010x})")
    return True


if __name__ == "__main__":
    ap = argparse.ArgumentParser()
    ap.add_argument("--dry-run", action="store_true")
    ap.add_argument("files", nargs="+")
    a = ap.parse_args()
    ok = True
    for p in a.files:
        ok = patch(p, a.dry_run) and ok
    sys.exit(0 if ok else 1)