#!/bin/bash
# SPDX-License-Identifier: MIT
# Build Image + modules + DTBs. Requires configure.sh to have produced $OUT/.config.
# Environment: KERNEL_SRC, OUT, CLANG_HOME as in configure.sh. JOBS defaults to nproc.
set -euo pipefail
ROOT="$(cd "$(dirname "$0")/.." && pwd)"
KERNEL_SRC="${KERNEL_SRC:-$ROOT/kernel-src}"
OUT="${OUT:-$ROOT/build-out/kernel}"
CLANG_HOME="${CLANG_HOME:-/opt/clang-r596125}"
export PATH="$CLANG_HOME/bin:$PATH"
export LD_LIBRARY_PATH="$CLANG_HOME/lib64${LD_LIBRARY_PATH:+:$LD_LIBRARY_PATH}"
test -f "$OUT/.config" || { echo "no config at $OUT/.config - run scripts/configure.sh first" >&2; exit 1; }
make -C "$KERNEL_SRC" O="$OUT" ARCH=arm64 CLANG_TRIPLE=aarch64-linux-gnu- \
  CROSS_COMPILE=aarch64-linux-gnu- CC=clang LD=ld.lld Image modules dtbs -j"${JOBS:-$(nproc)}" \
  2>&1 | tee "$OUT/build.log"
echo "built: $OUT/arch/arm64/boot/Image"
ls -lh "$OUT/arch/arm64/boot/Image" "$OUT/Module.symvers"
