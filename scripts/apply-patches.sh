#!/bin/bash
# SPDX-License-Identifier: MIT
# Apply FogOS KABI patches to a LineageOS kernel checkout (idempotent check first).
# Environment: KERNEL_SRC (default ./kernel-src)
set -euo pipefail
ROOT="$(cd "$(dirname "$0")/.." && pwd)"
KERNEL_SRC="${KERNEL_SRC:-$ROOT/kernel-src}"
for p in "$ROOT"/patches/*.patch; do
  # shellcheck disable=SC2012
  if git -C "$KERNEL_SRC" apply --reverse --check "$p" 2>/dev/null; then
    echo "already applied: $(basename "$p")"
  else
    git -C "$KERNEL_SRC" apply --check "$p"
    git -C "$KERNEL_SRC" apply "$p"
    echo "applied: $(basename "$p")"
  fi
done
echo "kernel tree now has uncommitted FogOS patches (Uts will report -dirty, as validated)."
