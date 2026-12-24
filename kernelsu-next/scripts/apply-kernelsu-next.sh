#!/bin/bash
# SPDX-License-Identifier: MIT
# Integrate KernelSU-Next (built-in) into a LineageOS kernel tree, equivalent to
# upstream kernel/setup.sh without its self-cloning: symlink drivers/kernelsu to
# the KSU-Next kernel/ directory, add the Makefile object line, and source its
# Kconfig from drivers/Kconfig.
#
# Environment:
#   KERNEL_SRC  kernel checkout (default <repo>/kernel-src)
#   KSU_SRC     KernelSU-Next checkout (default <repo>/KernelSU-Next)
#   KSU_REF     ref to check out in KSU_SRC (default v3.4.0-legacy)
set -euo pipefail
ROOT="$(cd "$(dirname "$0")/../.." && pwd)"
KERNEL_SRC="${KERNEL_SRC:-$ROOT/kernel-src}"
KSU_SRC="${KSU_SRC:-$ROOT/KernelSU-Next}"
KSU_REF="${KSU_REF:-v3.4.0-legacy}"

test -d "$KERNEL_SRC/drivers" || { echo "KERNEL_SRC not found: $KERNEL_SRC" >&2; exit 1; }
test -d "$KSU_SRC/kernel" || { echo "KSU_SRC not found: $KSU_SRC (clone KernelSU-Next first)" >&2; exit 1; }

echo "checking out KernelSU-Next ref $KSU_REF in $KSU_SRC"
git -C "$KSU_SRC" fetch --tags --depth 1 origin "$KSU_REF" 2>/dev/null || git -C "$KSU_SRC" fetch --tags origin "$KSU_REF"
git -C "$KSU_SRC" checkout -q "$KSU_REF"
# KSU_VERSION is derived from `git rev-list --count HEAD`; a shallow clone
# reports a bogus low version and the manager then demands a kernel update.
# Unshallow (blobless is fine) so the count matches the pinned ref.
if [ -f "$KSU_SRC/.git/shallow" ]; then
  git -C "$KSU_SRC" fetch --unshallow origin "$KSU_REF"
  git -C "$KSU_SRC" checkout -q "$KSU_REF"
fi
echo "KernelSU-Next at $(git -C "$KSU_SRC" rev-parse HEAD)"

TARGET="$KERNEL_SRC/drivers/kernelsu"
REL_TARGET="$(realpath --relative-to="$KERNEL_SRC/drivers" "$KSU_SRC/kernel")"
ln -sfn "$REL_TARGET" "$TARGET"
echo "symlinked drivers/kernelsu -> $REL_TARGET"

grep -qx 'obj-$(CONFIG_KSU) += kernelsu/' "$KERNEL_SRC/drivers/Makefile" \
  || printf '\nobj-$(CONFIG_KSU) += kernelsu/\n' >> "$KERNEL_SRC/drivers/Makefile"
echo "drivers/Makefile entry present"

if ! grep -q 'source "drivers/kernelsu/Kconfig"' "$KERNEL_SRC/drivers/Kconfig"; then
  awk '{lines[NR]=$0} END {
         # insert before the LAST endmenu line
         idx=NR; for (i=NR;i>=1;i--) if (lines[i]=="endmenu") { idx=i; break }
         for (i=1;i<idx;i++) print lines[i]
         print "source \"drivers/kernelsu/Kconfig\""
         print ""
         for (i=idx;i<=NR;i++) print lines[i]
       }' "$KERNEL_SRC/drivers/Kconfig" > "$KERNEL_SRC/drivers/Kconfig.tmp"
  mv "$KERNEL_SRC/drivers/Kconfig.tmp" "$KERNEL_SRC/drivers/Kconfig"
  echo "drivers/Kconfig source line inserted"
else
  echo "drivers/Kconfig source line already present"
fi
echo "KernelSU-Next integration applied (config symbol: CONFIG_KSU in kernelsu-next/configs/kernelsu-next.config)."
