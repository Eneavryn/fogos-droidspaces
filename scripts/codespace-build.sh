#!/bin/bash
# SPDX-License-Identifier: MIT
# Full Sweet Spot + KernelSU-Next build pipeline for GitHub Codespaces (or any
# fresh Linux workspace). Resumable: completed steps are skipped on re-run.
# Environment: WORKSPACE (default: parent of this repo checkout's parent dir,
# i.e. codespace /workspaces layout), KSU_REF (default v3.4.0-legacy).
set -euo pipefail
ROOT="$(cd "$(dirname "$0")/.." && pwd)"
WORKSPACE="${WORKSPACE:-$(dirname "$ROOT")}"
KERNEL_SRC="${KERNEL_SRC:-$WORKSPACE/kernel-src}"
KSU_SRC="${KSU_SRC:-$WORKSPACE/KernelSU-Next}"
KSU_REF="${KSU_REF:-v3.4.0-legacy}"
OUT="${OUT:-$WORKSPACE/fogos-out}"
CLANG_HOME="${CLANG_HOME:-$HOME/.cache/fogos-droidspaces/clang-r596125}"
KERNEL_URL="https://github.com/LineageOS/android_kernel_motorola_sm6375"
KERNEL_COMMIT="d38029118fc8af277fd95b6ad0b3c98609fc85e0"
KSU_URL="https://github.com/KernelSU-Next/KernelSU-Next"
LOGDIR="$WORKSPACE/fogos-build-logs"
mkdir -p "$LOGDIR"
T0=$SECONDS
step() { echo "[$(date +%T)] $*"; }

step "host: $(nproc) cores, $(free -g | awk '/^Mem:/{print $2}') GB RAM, $(uname -m)"
if ! command -v bc >/dev/null || ! command -v flex >/dev/null || ! aarch64-linux-gnu-objcopy --help >/dev/null 2>&1; then
  step "installing build dependencies via apt"
  sudo apt-get update -qq
  sudo DEBIAN_FRONTEND=noninteractive apt-get install -y -qq --no-install-recommends \
    build-essential ca-certificates bc flex bison libssl-dev libelf-dev openssl \
    python3 python3-dev git rsync cpio xz-utils zstd lz4 kmod perl libncurses-dev m4 \
    binutils-aarch64-linux-gnu >/dev/null
fi

if [ ! -d "$KERNEL_SRC/.git" ]; then
  step "cloning LineageOS kernel (blobless, pinned commit)"
  git clone --depth 1 --filter=blob:none --single-branch -b lineage-24.0 "$KERNEL_URL" "$KERNEL_SRC"
  git -C "$KERNEL_SRC" checkout -q "$KERNEL_COMMIT"
else
  step "kernel checkout exists at $(git -C "$KERNEL_SRC" rev-parse HEAD)"
fi

if [ ! -d "$KSU_SRC/.git" ]; then
  step "cloning KernelSU-Next (legacy branch, blobless)"
  git clone --depth 1 --filter=blob:none --sparse -b legacy "$KSU_URL" "$KSU_SRC"
  # kernel/include/uapi is a symlink to the repo-root uapi/ dir; both are required.
  git -C "$KSU_SRC" sparse-checkout set kernel uapi
fi

step "applying FogOS KABI patches"
KERNEL_SRC="$KERNEL_SRC" "$ROOT/scripts/apply-patches.sh"

step "integrating KernelSU-Next ($KSU_REF)"
KERNEL_SRC="$KERNEL_SRC" KSU_SRC="$KSU_SRC" KSU_REF="$KSU_REF" "$ROOT/scripts/apply-kernelsu-next.sh"

step "provisioning pinned Clang toolchain"
CLANG_HOME="$CLANG_HOME" "$ROOT/scripts/provision-toolchain.sh"

step "configuring (profile ksu-sweet-spot)"
KERNEL_SRC="$KERNEL_SRC" OUT="$OUT" CLANG_HOME="$CLANG_HOME" PROFILE=ksu-sweet-spot "$ROOT/scripts/configure.sh"

step "building Image + modules + DTBs"
T_BUILD=$SECONDS
KERNEL_SRC="$KERNEL_SRC" OUT="$OUT" CLANG_HOME="$CLANG_HOME" "$ROOT/scripts/build.sh"
T_BUILD_ELAPSED=$((SECONDS - T_BUILD))

{
  echo "codespace_build_seconds=$T_BUILD_ELAPSED"
  echo "total_script_seconds=$((SECONDS - T0))"
  echo "machine_cores=$(nproc)"
  echo "machine_ram_gb=$(free -g | awk '/^Mem:/{print $2}')"
  echo "kernel_commit=$(git -C "$KERNEL_SRC" rev-parse HEAD)"
  echo "ksu_commit=$(git -C "$KSU_SRC" rev-parse HEAD)"
  echo "clang=$($CLANG_HOME/bin/clang --version | head -1)"
  sha256sum "$OUT/arch/arm64/boot/Image" "$OUT/Module.symvers" "$OUT/.config"
} > "$LOGDIR/BUILD-INFO.txt"
step "done in ${T_BUILD_ELAPSED}s compile; info at $LOGDIR/BUILD-INFO.txt"
cat "$LOGDIR/BUILD-INFO.txt"
