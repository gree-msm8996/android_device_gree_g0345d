#!/usr/bin/env python3
"""Rewrite legacy system properties read by stock G0345D fingerprint blobs to
vendor-owned properties, so vendor domains never access default_prop /
system_prop under SELinux enforcing.

All replacements fit inside the original NUL-terminated string slot, keeping
the binary layout (and therefore every code/data offset) unchanged.
"""
import sys

MAP = {
    b"sys.boot_completed": b"vendor.boot_done",
    b"ro.template.count": b"vendor.fp.tcount",
    b"persist.sys.fp.goodix": b"vendor.fp.goodix",
    b"persist.sys.fp.vendor": b"vendor.fp.vendor",
    b"persist.sys.fp.onstart": b"vendor.fp.onstart",
    b"persist.sys.fp.key": b"vendor.fp.key",
    b"persist.sys.fp.auth": b"vendor.fp.auth",
    b"goodix.fp.debug": b"vendor.fp.debug",
    b"ro.register.count": b"vendor.fp.regcnt",
}


def patch(path):
    data = bytearray(open(path, "rb").read())
    changed = 0
    for old, new in MAP.items():
        assert len(new) <= len(old)
        needle = old + b"\0"
        repl = new + b"\0" * (len(needle) - len(new))
        start = 0
        while True:
            i = data.find(needle, start)
            if i < 0:
                break
            data[i:i + len(needle)] = repl
            changed += 1
            start = i + len(needle)
            print(f"{path}: {old.decode()} -> {new.decode()} @ {i:#x}")
    if changed:
        open(path, "wb").write(data)
    print(f"{path}: {changed} strings patched")


if __name__ == "__main__":
    for p in sys.argv[1:]:
        patch(p)
