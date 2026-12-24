#!/bin/bash
# SPDX-License-Identifier: MIT
# FogOS KernelSU-Next one-command build (Moto G34 5G / fogos only), run INSIDE
# the kernelsu-next builder container — the same fashion as ../start.sh.
# All dependencies live in the image; the host only gains the gitignored
# ./kernel-src + ./build-out mounts and the output image.
#
# Copy-paste usage (on the host):
#   cp .env.example .env
#   docker compose -f kernelsu-next/compose.yaml up -d --build
#   docker compose -f kernelsu-next/compose.yaml exec builder ./kernelsu-next/next-start.sh
#   docker compose -f kernelsu-next/compose.yaml down
# (Podman: add -f compose.podman.yaml to every compose command.)
#
# Defaults fetch the LATEST LineageOS 24.0 fogos kernel source and the latest
# matching nightly OTA (for the stock ramdisk), build Standard + built-in
# KernelSU-Next (legacy, kprobe hooks), repack with the stock ramdisk, and
# produce the image below. No APatch patching (KSU is built in).
#
# Zero required configuration. Optional overrides:
#   KERNEL_BRANCH   kernel branch             (default lineage-24.0)
#   KERNEL_COMMIT   exact kernel commit       (default: branch tip)
#   KSU_REF         KernelSU-Next ref         (default v3.4.0-legacy)
#   OTA_DATE        OTA build date YYYYMMDD   (default: latest nightly found)
#   OTA_ZIP         local OTA zip path or URL (overrides OTA_DATE probing)
#   OUTPUT          final boot.img path       (default ./output/fogos-kernelsu-next-boot.img)
#   JOBS            parallel make jobs        (default nproc)
#
# Manager pairing: pinned legacy kernel is UAPI 4 — pair with the KernelSU-Next
# manager v3.4.0 (see README.md in this directory). The script never flashes:
#   fastboot flash boot output/fogos-kernelsu-next-boot.img && fastboot reboot
set -euo pipefail

SCRIPT_DIR="$(cd "$(dirname "$0")" && pwd)"
ROOT="$(cd "$SCRIPT_DIR/.." && pwd)"
KERNEL_SRC="${KERNEL_SRC:-/src/kernel}"
KSU_SRC="${KSU_SRC:-/src/kernelsu-next-src}"
OUT="${OUT:-/src/out}"
CLANG_HOME="${CLANG_HOME:-/opt/clang-r596125}"
CACHE="${CACHE:-$OUT/quickstart-ksu}"
PDG_VERSION="${PDG_VERSION:-2.1.0}"
OUTPUT="${OUTPUT:-$ROOT/output/fogos-kernelsu-next-boot.img}"
mkdir -p "$CACHE" "$(dirname "$OUTPUT")"
step() { echo "[fogos-ksu] $*"; }

# --- 0. dependencies come from the container image -------------------------
for c in bc flex bison python3 git curl unzip aarch64-linux-gnu-objcopy; do
  command -v "$c" >/dev/null || { echo "ERROR: missing $c — run this inside the builder container (see header)" >&2; exit 1; }
done

# --- 1. clone, patch, integrate, configure, build (via scripts/build.sh) ---
step "building Standard + KernelSU-Next (legacy, built-in, kprobe hooks)"
KERNEL_SRC="$KERNEL_SRC" KSU_SRC="$KSU_SRC" OUT="$OUT" CLANG_HOME="$CLANG_HOME" \
  WORKSPACE="${WORKSPACE:-$(dirname "$ROOT")}" \
  "$SCRIPT_DIR/scripts/build.sh"
IMAGE="$OUT/arch/arm64/boot/Image"
test -f "$IMAGE" || { echo "ERROR: built Image not found at $IMAGE" >&2; exit 1; }

# --- 2. stock ramdisk from the matching OTA -------------------------------
fetch_googlesource() { curl -fsSL "$1" | base64 -d > "$2"; }
mkdir -p "$CACHE/tools" "$CACHE/ota"
if [ -n "${OTA_ZIP:-}" ]; then
  if [ -f "$OTA_ZIP" ]; then OTA_FILE="$OTA_ZIP";
  else OTA_FILE="$CACHE/$(basename "$OTA_ZIP")"; curl -L -C - -o "$OTA_FILE" "$OTA_ZIP"; fi
else
  OTA_DATE_SET="${OTA_DATE:-}"
  if [ -z "$OTA_DATE_SET" ]; then
    for i in 0 1 2 3 4 5 6; do
      d=$(date -u -d "-$i days" +%Y%m%d 2>/dev/null || date -u +%Y%m%d)
      url="https://download.lineageos.org/fogos/lineage-24.0-$d-NIGHTLY-fogos.zip"
      code=$(curl -s -o /dev/null -w '%{http_code}' -I "$url")
      if [ "$code" = 200 ]; then OTA_DATE_SET="$d"; OTA_URL="$url"; break; fi
    done
  fi
  [ -n "$OTA_DATE_SET" ] || { echo "ERROR: no nightly OTA found in the last week" >&2; exit 1; }
  OTA_FILE="$CACHE/lineage-24.0-$OTA_DATE_SET-NIGHTLY-fogos.zip"
  OTA_URL="${OTA_URL:-https://download.lineageos.org/fogos/lineage-24.0-$OTA_DATE_SET-NIGHTLY-fogos.zip}"
  step "downloading nightly OTA $OTA_DATE_SET (one-time, ~1.5 GB, resumable)"
  curl -L -C - -o "$OTA_FILE" "$OTA_URL"
fi
OTA_DIR="$CACHE/ota/$(basename "$OTA_FILE" .zip)"
mkdir -p "$OTA_DIR"
if [ ! -f "$OTA_DIR/payload.bin" ]; then
  step "extracting payload.bin from OTA"
  unzip -o -q "$OTA_FILE" payload.bin -d "$OTA_DIR"
fi
PDG="$CACHE/tools/payload-dumper-go"
if [ ! -x "$PDG" ]; then
  case "$(uname -m)" in
    x86_64) pdg_arch=amd64 ;;
    aarch64|arm64) pdg_arch=arm64 ;;
    *) echo "ERROR: unsupported host arch $(uname -m) for payload-dumper-go" >&2; exit 1 ;;
  esac
  step "fetching payload-dumper-go $PDG_VERSION"
  curl -fsSL -o "$CACHE/tools/pdg.tar.gz" \
    "https://github.com/ssut/payload-dumper-go/releases/download/$PDG_VERSION/payload-dumper-go_${PDG_VERSION}_linux_${pdg_arch}.tar.gz"
  tar xzf "$CACHE/tools/pdg.tar.gz" -C "$CACHE/tools" payload-dumper-go
  chmod +x "$PDG"
fi
if [ ! -f "$OTA_DIR/boot.img" ]; then
  step "extracting stock boot.img from payload"
  "$PDG" -p boot -o "$OTA_DIR" "$OTA_DIR/payload.bin"
fi
STOCK_BOOT="$OTA_DIR/boot.img"
test -f "$STOCK_BOOT" || { echo "ERROR: stock boot.img not extracted" >&2; exit 1; }

# --- 3. repack: KSU kernel + stock ramdisk/header values -------------------
step "repacking boot image (KSU kernel, stock ramdisk)"
MKBOOTIMG_SRC="$CACHE/tools/mkbootimg-src"
if [ ! -f "$MKBOOTIMG_SRC/mkbootimg.py" ]; then
  # sparse clone: mkbootimg.py imports its sibling gki/ package, so a lone file is not enough
  git clone --depth 1 --filter=blob:none --sparse https://android.googlesource.com/platform/system/tools/mkbootimg "$MKBOOTIMG_SRC"
  git -C "$MKBOOTIMG_SRC" sparse-checkout set gki
  git -C "$MKBOOTIMG_SRC" checkout -q HEAD
fi
fetch_googlesource "https://android.googlesource.com/platform/external/avb/+/refs/heads/main/avbtool.py?format=TEXT" "$CACHE/tools/avbtool.py"
python3 - "$STOCK_BOOT" "$CACHE/ota" <<'PY'
import struct, sys, math
src, outdir = sys.argv[1], sys.argv[2]
d = open(src, 'rb').read()
assert d[:8] == b'ANDROID!', 'not an Android boot image'
ksize, rsize, osver = struct.unpack_from('<III', d, 8)
page = 4096
roff = page + math.ceil(ksize / page) * page
open(outdir + '/ramdisk', 'wb').write(d[roff:roff + rsize])
cmdline = d[44:44 + 1536].split(b'\0')[0].decode('utf-8', 'replace')
major = (osver >> 25) & 0x7F; minor = (osver >> 18) & 0x7F; patch = (osver >> 11) & 0x7F
year = 2000 + ((osver >> 4) & 0x7F); month = osver & 0xF
open(outdir + '/os_version.txt', 'w').write(f"{major}.{minor}.{patch}")
open(outdir + '/os_patch_level.txt', 'w').write(f"{year}-{month:02d}")
open(outdir + '/cmdline.txt', 'w').write(cmdline)
print(f"stock header: kernel={ksize} ramdisk={rsize} os={major}.{minor}.{patch} patch={year}-{month:02d} cmdline={cmdline!r}")
PY
OS_VERSION="$(cat "$CACHE/ota/os_version.txt")"
OS_PATCH_LEVEL="$(cat "$CACHE/ota/os_patch_level.txt")"
CMDLINE="$(cat "$CACHE/ota/cmdline.txt")"
python3 "$MKBOOTIMG_SRC/mkbootimg.py" --header_version 3 \
  --os_version "$OS_VERSION" --os_patch_level "$OS_PATCH_LEVEL" \
  --kernel "$IMAGE" --ramdisk "$CACHE/ota/ramdisk" --cmdline "$CMDLINE" -o "$OUTPUT"
python3 "$CACHE/tools/avbtool.py" add_hash_footer --image "$OUTPUT" \
  --partition_name boot --partition_size "$(stat -c%s "$STOCK_BOOT")" --algorithm NONE

# --- 4. summary -------------------------------------------------------------
step "kernel commit : $(git -C "$KERNEL_SRC" rev-parse HEAD)"
step "ksu commit    : $(git -C "$KSU_SRC" rev-parse HEAD)"
step "final image   : $OUTPUT"
sha256sum "$OUTPUT"
echo
echo "Flash it on the host (boot partition only; no APatch in this image):"
echo "  adb reboot bootloader"
echo "  fastboot flash boot ./output/$(basename "$OUTPUT")"
echo "  fastboot reboot"
echo "Then use the KernelSU-Next manager v3.4.0 (UAPI 4 pairing, see README.md)."
