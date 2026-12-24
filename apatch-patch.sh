#!/bin/bash
# SPDX-License-Identifier: MIT
# APatch-patch a boot image (standalone; for images built without a SuperKey,
# e.g. the unpatched output of ./start.sh). Runs on the host — only needs curl.
#
# Usage:
#   ./apatch-patch.sh <boot.img> <output-dir>
#   SUPERKEY=... ./apatch-patch.sh output/fogos-boot.img output
#
# Writes <output-dir>/apatch-<boot.img basename> (APatch-patched, verified).
# SuperKey: from SUPERKEY env, or prompted interactively. Never flashes.
# Optional: KP_VERSION (KernelPatch release, default 0.14.0).
set -euo pipefail

[ $# -eq 2 ] || { echo "usage: $0 <boot.img> <output-dir>" >&2; exit 2; }
BOOT_IMG="$1"
OUT_DIR="$2"
KP_VERSION="${KP_VERSION:-0.14.0}"
CACHE="${XDG_CACHE_HOME:-$HOME/.cache}/fogos-droidspaces-apatch/$KP_VERSION"
step() { echo "[apatch-patch] $*"; }

[ -f "$BOOT_IMG" ] || { echo "ERROR: boot image not found: $BOOT_IMG" >&2; exit 1; }
[ "$(head -c 8 "$BOOT_IMG")" = "ANDROID!" ] || { echo "ERROR: not an Android boot image: $BOOT_IMG" >&2; exit 1; }

SUPERKEY="${SUPERKEY:-}"
if [ -z "$SUPERKEY" ]; then
  if [ -t 0 ]; then
    read -rs -p "[apatch-patch] APatch SuperKey: " SUPERKEY || SUPERKEY=""
    echo
  fi
fi
[ -n "$SUPERKEY" ] || { echo "ERROR: empty SuperKey (set SUPERKEY=... or run interactively)" >&2; exit 1; }

case "$(uname -m)" in
  x86_64) kp_bin=kptools-linux; kp_img=kpimg-linux ;;
  aarch64|arm64) kp_bin=kptools-android; kp_img=kpimg-android ;;
  *) echo "ERROR: unsupported host arch $(uname -m) for kptools" >&2; exit 1 ;;
esac
mkdir -p "$CACHE" "$OUT_DIR"
if [ ! -x "$CACHE/kptools" ]; then
  step "fetching KernelPatch $KP_VERSION ($kp_bin)"
  curl -fsSL -o "$CACHE/kptools" "https://github.com/bmax121/KernelPatch/releases/download/$KP_VERSION/$kp_bin"
  curl -fsSL -o "$CACHE/kpimg" "https://github.com/bmax121/KernelPatch/releases/download/$KP_VERSION/$kp_img"
  chmod +x "$CACHE/kptools"
fi

OUT_ABS="$(cd "$OUT_DIR" && pwd)/apatch-$(basename "$BOOT_IMG")"
WORK="$(mktemp -d)"
trap 'rm -rf "$WORK"' EXIT
cp "$BOOT_IMG" "$WORK/boot.img"
step "patching with KernelPatch $KP_VERSION ..."
( cd "$WORK" && "$CACHE/kptools" -p -i boot.img -S "$SUPERKEY" -k "$CACHE/kpimg" -o "$OUT_ABS" )

mkdir -p "$WORK/verify"
cp "$OUT_ABS" "$WORK/verify/boot.img"
( cd "$WORK/verify" && "$CACHE/kptools" unpack boot.img >/dev/null && "$CACHE/kptools" -i kernel -l ) | grep -q 'patched=true' \
  || { echo "ERROR: APatch verification failed (patched=true not found)" >&2; exit 1; }

step "done (verified patched=true): $OUT_ABS"
sha256sum "$OUT_ABS"
echo "Flash it (boot partition only): fastboot flash boot $OUT_ABS"
