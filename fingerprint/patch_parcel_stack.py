#!/usr/bin/env python3
"""Work around Android 15 vendor libbinder Parcel size growth for legacy blobs.

Android 7.1-era blobs put `android::Parcel` objects (104 bytes) on the stack.
Android 15's Parcel constructor writes through x0+104, so a 104-byte slot is
8 bytes too small and overwrites the stack canary/caller locals.  For each
Binder proxy method that constructs two stack Parcels, grow the stack frame by
16 bytes, move the reply Parcel up by 8 bytes (112-byte slot), and move the
canary slot up by 16 bytes.
"""
import re
import struct
import subprocess
import sys


def disassemble(path):
    out = subprocess.check_output(
        ["aarch64-linux-gnu-objdump", "-d", path], text=True, errors="replace"
    )
    funcs = re.split(r"\n(?=[0-9a-f]+ <[^>]+>:)", out)
    result = []
    for f in funcs:
        hdr = re.match(r"([0-9a-f]+) <([^>]+)>:", f)
        if not hdr:
            continue
        ins = []
        for line in f.splitlines():
            m = re.match(r"^\s*([0-9a-f]+):\s+([0-9a-f]{8})\s+(.*)", line)
            if m:
                ins.append((int(m.group(1), 16), int(m.group(2), 16), m.group(3).strip()))
        result.append((hdr.group(2), ins))
    return result


def patch_word(word, kind):
    if kind == "stp_pre":
        # STP x29,x30,[sp,#-N]! -> imm7 -= 2 (N += 16)
        imm7 = (word >> 15) & 0x7F
        return (word & ~(0x7F << 15)) | (((imm7 - 2) & 0x7F) << 15)
    if kind == "ldp_post":
        # LDP x29,x30,[sp],#N -> imm7 += 2 (N += 16)
        imm7 = (word >> 15) & 0x7F
        return (word & ~(0x7F << 15)) | (((imm7 + 2) & 0x7F) << 15)
    if kind == "uimm12":
        # LDR/STR x,[x29,#X] -> imm12 += 2 (X += 16)
        imm12 = (word >> 10) & 0xFFF
        return (word & ~(0xFFF << 10)) | (((imm12 + 2) & 0xFFF) << 10)
    if kind == "add12":
        # ADD x, x29, #Y -> imm12 += 8 (Y += 8)
        imm12 = (word >> 10) & 0xFFF
        return (word & ~(0xFFF << 10)) | (((imm12 + 8) & 0xFFF) << 10)
    raise ValueError(kind)


def text_offset(path, addr):
    out = subprocess.check_output(["readelf", "-SW", path], text=True)
    for line in out.splitlines():
        m = re.match(r"\s*\[\s*\d+\]\s+\.text\s+\S+\s+([0-9a-f]+)\s+([0-9a-f]+)", line)
        if m:
            vaddr, off = int(m.group(1), 16), int(m.group(2), 16)
            if addr < vaddr:
                raise RuntimeError(f"{path}: {addr:x} before .text")
            return addr - vaddr + off
    raise RuntimeError("no .text")


def patch_file(path, dry_run=False):
    funcs = disassemble(path)
    patches = []
    func_count = 0
    for name, ins in funcs:
        if "ParcelC1Ev" not in " ".join(t for _, _, t in ins):
            continue
        if name.endswith("ParcelC1Ev@plt"):
            continue
        pro_idx = epi_idx = None
        pro = epi = None
        for i, (pc, w, t) in enumerate(ins):
            m = re.match(r"stp\s+x29, x30, \[sp, #-(\d+)\]!", t)
            if m:
                pro_idx, pro = i, int(m.group(1))
                break
        for i in range(len(ins) - 1, -1, -1):
            m = re.match(r"ldp\s+x29, x30, \[sp\], #(\d+)", ins[i][2])
            if m:
                epi_idx, epi = i, int(m.group(1))
                break
        if pro is None or epi is None or pro != epi:
            raise RuntimeError(f"{path} {name}: bad frame {pro} {epi}")
        first_parcel_call = min(
            i for i, (_, _, t) in enumerate(ins) if "ParcelC1Ev@plt" in t
        )
        reply_adds = []
        for i, (pc, w, t) in enumerate(ins):
            m = re.match(r"add\s+x\d+, x29, #(0x[0-9a-f]+|\d+)", t)
            if m and int(m.group(1), 0) == pro - 112:
                reply_adds.append(i)
        # The Parcel slot add is the one before the constructor call; later ones
        # (if any) are unrelated temporaries reusing the same stack slot after
        # Parcel destruction and must stay in place.
        reply_candidates = [i for i in reply_adds if i < first_parcel_call]
        canary = []
        for i, (_, _, t) in enumerate(ins):
            if not re.match(r"^(str|ldr)\s", t):
                continue
            m = re.search(r"\[x29, #(0x[0-9a-f]+|\d+)\]", t)
            if m and int(m.group(1), 0) == pro - 8:
                canary.append(i)
        if len(reply_candidates) != 1 or len(canary) != 2:
            raise RuntimeError(
                f"{path} {name}: unexpected layout adds={reply_adds} canary={canary}"
            )
        to_patch = [
            (pro_idx, "stp_pre"),
            (reply_candidates[0], "add12"),
            (min(canary), "uimm12"),
            (max(canary), "uimm12"),
            (epi_idx, "ldp_post"),
        ]
        for idx, kind in to_patch:
            pc, w, t = ins[idx]
            nw = patch_word(w, kind)
            if nw == w:
                raise RuntimeError(f"{path} {name}: no-op patch at {pc:x} {t}")
            patches.append((pc, w, nw, kind, name, t))
        func_count += 1
    print(f"{path}: {func_count} functions, {len(patches)} instructions")
    if dry_run:
        for p in patches[:8]:
            print(f"  {p[0]:x}: {p[1]:08x} -> {p[2]:08x} ({p[3]}) {p[4]} :: {p[5]}")
        return
    data = bytearray(open(path, "rb").read())
    for pc, w, nw, kind, name, t in patches:
        off = text_offset(path, pc)
        old = struct.unpack_from("<I", data, off)[0]
        if old != w:
            raise RuntimeError(f"{path}: bytes mismatch at {pc:x}: {old:08x} != {w:08x}")
        struct.pack_into("<I", data, off, nw)
    open(path, "wb").write(data)


if __name__ == "__main__":
    dry = "--dry-run" in sys.argv
    for path in [a for a in sys.argv[1:] if not a.startswith("--")]:
        patch_file(path, dry_run=dry)
