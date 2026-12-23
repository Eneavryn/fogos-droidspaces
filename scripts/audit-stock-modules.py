#!/usr/bin/env python3
# SPDX-License-Identifier: MIT
"""Audit actual stock .ko files against a candidate kernel's Module.symvers.

Reads each module's recorded import CRCs from its __versions section
(64-byte records: u64 CRC + 56-byte name) via llvm-objcopy, then compares
them with the candidate kernel's exported CRCs. A module is incompatible
iff any recorded import is missing or has a different CRC.

Usage:
  audit-stock-modules.py --modules-dir DIR --symvers KERNEL.symvers
      [--llvm-objcopy PATH] [--detail-out FILE]

Exit code: 0 if every module is compatible, 1 otherwise.
"""
import argparse
import struct
import subprocess
import sys
import tempfile
from pathlib import Path


def parse_symvers(path: str) -> dict:
    symbols = {}
    with open(path) as fh:
        for line in fh:
            parts = line.rstrip("\n").split("\t")
            if len(parts) >= 2:
                symbols[parts[1]] = parts[0].lower()
    return symbols


def read_versions(module: Path, objcopy: str) -> dict:
    with tempfile.NamedTemporaryFile(delete=False, suffix=".bin") as tf:
        tmp = tf.name
    try:
        result = subprocess.run(
            [objcopy, f"--dump-section", f"__versions={tmp}", str(module)],
            capture_output=True, text=True)
        if result.returncode != 0:
            return {}
        data = open(tmp, "rb").read()
    finally:
        try:
            Path(tmp).unlink()
        except FileNotFoundError:
            pass
    out = {}
    for off in range(0, len(data) // 64 * 64, 64):
        crc, name = struct.unpack("<Q56s", data[off:off + 64])
        sym = name.split(b"\x00")[0].decode(errors="replace")
        if sym:
            out[sym] = f"0x{crc:08x}"
    return out


def main() -> int:
    ap = argparse.ArgumentParser()
    ap.add_argument("--modules-dir", required=True)
    ap.add_argument("--symvers", required=True)
    ap.add_argument("--llvm-objcopy", default="llvm-objcopy")
    ap.add_argument("--detail-out", default=None)
    args = ap.parse_args()

    kernel_crcs = parse_symvers(args.symvers)
    modules = sorted(Path(args.modules_dir).rglob("*.ko"))
    if not modules:
        print(f"no .ko files found under {args.modules_dir}", file=sys.stderr)
        return 2

    total_bad = 0
    incompatible = []
    detail_lines = []
    for module in modules:
        recorded = read_versions(module, args.llvm_objcopy)
        bad = []
        for sym, expected in sorted(recorded.items()):
            actual = kernel_crcs.get(sym)
            if actual is None:
                bad.append(f"{sym}\tmodule={expected}\tkernel=MISSING")
            elif actual.lower() != expected.lower():
                bad.append(f"{sym}\tmodule={expected}\tkernel={actual}")
        if bad:
            incompatible.append(module.name)
            total_bad += len(bad)
            detail_lines.append(f"{module.name}: {len(bad)} mismatched import(s)")
            detail_lines.extend(f"  {line}" for line in bad)

    print(f"modules checked: {len(modules)}")
    print(f"incompatible modules: {len(incompatible)}")
    print(f"mismatched imports: {total_bad}")
    if args.detail_out:
        with open(args.detail_out, "w") as fh:
            fh.write("\n".join(detail_lines) + "\n")
        print(f"detail written to {args.detail_out}")
    return 1 if incompatible else 0


if __name__ == "__main__":
    sys.exit(main())
