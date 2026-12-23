#!/usr/bin/env python3
# SPDX-License-Identifier: MIT
"""Compare two Module.symvers files: CRC changes, added and removed symbols.

Usage: abi-compare.py REFERENCE.symvers CANDIDATE.symvers [--detail-out FILE]
Exit code: 0 always (report only); inspect the printed counts.
"""
import argparse
import collections
import sys


def parse(path: str) -> dict:
    symbols = {}
    with open(path) as fh:
        for line in fh:
            parts = line.rstrip("\n").split("\t")
            if len(parts) >= 2:
                symbols[parts[1]] = (parts[0].lower(), parts[2] if len(parts) > 2 else "")
    return symbols


def main() -> int:
    ap = argparse.ArgumentParser()
    ap.add_argument("reference")
    ap.add_argument("candidate")
    ap.add_argument("--detail-out", default=None)
    args = ap.parse_args()

    ref = parse(args.reference)
    cand = parse(args.candidate)
    common = set(ref) & set(cand)
    changed = sorted(s for s in common if ref[s][0] != cand[s][0])
    added = sorted(set(cand) - set(ref))
    removed = sorted(set(ref) - set(cand))

    print(f"reference symbols: {len(ref)}")
    print(f"candidate symbols: {len(cand)}")
    print(f"common: {len(common)}  changed-CRC: {len(changed)}  added: {len(added)}  removed: {len(removed)}")
    by_module = collections.Counter(ref[s][1] for s in changed)
    if by_module:
        print("changed CRCs by exporting module:", dict(by_module.most_common()))

    if args.detail_out:
        with open(args.detail_out, "w") as fh:
            fh.write(f"changed ({len(changed)}):\n")
            for s in changed:
                fh.write(f"{s}\t{ref[s][0]}\t{cand[s][0]}\t{ref[s][1]}\n")
            fh.write(f"\nadded ({len(added)}):\n")
            for s in added:
                fh.write(f"{s}\t{cand[s][0]}\t{cand[s][1]}\n")
            fh.write(f"\nremoved ({len(removed)}):\n")
            for s in removed:
                fh.write(f"{s}\t{ref[s][0]}\t{ref[s][1]}\n")
        print(f"detail written to {args.detail_out}")
    return 0


if __name__ == "__main__":
    sys.exit(main())
