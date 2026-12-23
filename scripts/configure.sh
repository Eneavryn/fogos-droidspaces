#!/bin/bash
# SPDX-License-Identifier: MIT
# Configure the kernel using the exact validated LineageOS merge chain, plus this
# project's fragments. Environment:
#   KERNEL_SRC   LineageOS kernel checkout (default ./kernel-src)
#   OUT          output directory (default ./build-out/kernel)
#   CLANG_HOME   toolchain dir containing bin/clang (default /opt/clang-r596125)
#   PROFILE      core|extended|sweet-spot|final|ksu-sweet-spot (default sweet-spot)
set -euo pipefail
ROOT="$(cd "$(dirname "$0")/.." && pwd)"
KERNEL_SRC="${KERNEL_SRC:-$ROOT/kernel-src}"
OUT="${OUT:-$ROOT/build-out/kernel}"
CLANG_HOME="${CLANG_HOME:-/opt/clang-r596125}"
PROFILE="${PROFILE:-sweet-spot}"
export PATH="$CLANG_HOME/bin:$PATH"
export LD_LIBRARY_PATH="$CLANG_HOME/lib64${LD_LIBRARY_PATH:+:$LD_LIBRARY_PATH}"
MK="make -C $KERNEL_SRC O=$OUT ARCH=arm64 CLANG_TRIPLE=aarch64-linux-gnu- CROSS_COMPILE=aarch64-linux-gnu- CC=clang LD=ld.lld"

mkdir -p "$OUT"
cp "$KERNEL_SRC/arch/arm64/configs/vendor/holi-qgki_defconfig" "$OUT/.config"
$MK olddefconfig
merge() {
  local frag_path=$1
  ( cd "$OUT" && "$KERNEL_SRC/scripts/kconfig/merge_config.sh" -m -O "$OUT" "$OUT/.config" "$frag_path" )
  $MK olddefconfig
}
merge "$KERNEL_SRC/arch/arm64/configs/vendor/ext_config/lineage_moto-holi.config"
merge "$KERNEL_SRC/arch/arm64/configs/vendor/ext_config/moto-holi-fogos.config"
merge "$ROOT/configs/droidspaces-core.config"
case "$PROFILE" in
  core) ;;
  extended) merge "$ROOT/configs/droidspaces-extended.config" ;;
  sweet-spot)
    merge "$ROOT/configs/droidspaces-extended.config"
    merge "$ROOT/configs/droidspaces-sweet-spot.config"
    ;;
  final)
    merge "$ROOT/configs/droidspaces-extended.config"
    merge "$ROOT/configs/droidspaces-final.config"
    ;;
  ksu-sweet-spot)
    merge "$ROOT/configs/droidspaces-extended.config"
    merge "$ROOT/configs/droidspaces-sweet-spot.config"
    merge "$ROOT/configs/kernelsu-next.config"
    ;;
  *) echo "unknown PROFILE=$PROFILE (core|extended|sweet-spot|final|ksu-sweet-spot)" >&2; exit 1 ;;
esac
echo "configured: $OUT/.config (profile=$PROFILE)"
grep -E '^CONFIG_(SYSVIPC|POSIX_MQUEUE|IPC_NS|PID_NS|DEVTMPFS|USER_NS)=' "$OUT/.config" || true
