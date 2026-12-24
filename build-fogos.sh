#!/bin/bash
# SPDX-License-Identifier: MIT
# FogOS one-command build (Moto G34 5G / fogos only).
#
# Copy-paste usage (no environment setup needed):
#   git clone https://github.com/Eneavryn/fogos-droidspaces.git && cd fogos-droidspaces
#   ./build-fogos.sh
#
# Defaults fetch the LATEST LineageOS 24.0 fogos kernel source and the latest
# matching nightly OTA (for the stock ramdisk), then produce:
#   ./fogos-boot.img   Standard-profile kernel, repacked with the stock ramdisk
#                      and APatch-patched if a SuperKey is provided.
#
# Zero required configuration. Everything below is optional:
#   KERNEL_BRANCH   kernel branch             (default lineage-24.0)
#   KERNEL_COMMIT   exact kernel commit       (default: branch tip)
#   REFRESH=1       re-fetch branch tip even if a checkout already exists
#   PROFILE         config profile            (default standard)
#   OTA_DATE        OTA build date YYYYMMDD   (default: latest nightly found)
#   OTA_ZIP         local OTA zip path or URL (overrides OTA_DATE probing)
#   SUPERKEY        APatch SuperKey           (default: prompt if interactive,
#                                              otherwise skip APatch patching)
#   KP_VERSION      KernelPatch release       (default 0.14.0, needs kptools)
#   JOBS            parallel make jobs        (default nproc, via scripts/build.sh)
#
# The script never flashes anything. Final step is yours:
#   fastboot flash boot fogos-boot.img && fastboot reboot
set -euo pipefail

ROOT="$(cd "$(dirname "$0")" && pwd)"
KERNEL_SRC="${KERNEL_SRC:-$ROOT/kernel-src}"
KERNEL_BRANCH="${KERNEL_BRANCH:-lineage-24.0}"
KERNEL_COMMIT="${KERNEL_COMMIT:-}"
OUT="${OUT:-$ROOT/build-out/kernel}"
CLANG_HOME="${CLANG_HOME:-$ROOT/build-out/clang-r596125}"
PROFILE="${PROFILE:-standard}"
CACHE="${CACHE:-$ROOT/build-out/quickstart}"
KP_VERSION="${KP_VERSION:-0.14.0}"
PDG_VERSION="${PDG_VERSION:-2.1.0}"
FINAL_IMG="${FINAL_IMG:-$ROOT/fogos-boot.img}"
mkdir -p "$CACHE" "$ROOT/build-out"
step() { echo "[fogos] $*"; }

# --- 0. host dependencies -------------------------------------------------
need_pkgs=""
for c in bc flex bison python3 git curl unzip; do command -v "$c" >/dev/null || need_pkgs="$need_pkgs $c"; done
command -v aarch64-linux-gnu-objcopy >/dev/null || need_pkgs="$need_pkgs binutils-aarch64-linux-gnu"
if [ -n "$need_pkgs" ]; then
  if command -v apt-get >/dev/null; then
    step "installing missing build dependencies:$need_pkgs"
    sudo apt-get update -qq
    sudo DEBIAN_FRONTEND=noninteractive apt-get install -y -qq --no-install-recommends \
      build-essential ca-certificates bc flex bison libssl-dev libelf-dev openssl \
      python3 python3-dev git rsync cpio xz-utils zstd lz4 kmod perl libncurses-dev m4 \
      binutils-aarch64-linux-gnu curl unzip >/dev/null
  else
    echo "ERROR: missing tools:$need_pkgs and no apt-get to install them" >&2; exit 1
  fi
fi

# --- 1. kernel source: latest by default ----------------------------------
if [ ! -d "$KERNEL_SRC/.git" ]; then
  step "cloning LineageOS kernel ($KERNEL_BRANCH, blobless)"
  git clone --depth 1 --filter=blob:none --single-branch -b "$KERNEL_BRANCH" \
    https://github.com/LineageOS/android_kernel_motorola_sm6375 "$KERNEL_SRC"
fi
checkout_ref=""
[ -n "$KERNEL_COMMIT" ] && checkout_ref="$KERNEL_COMMIT"
[ "${REFRESH:-}" = "1" ] && [ -z "$checkout_ref" ] && checkout_ref="$KERNEL_BRANCH"
if [ -n "$checkout_ref" ]; then
  step "updating kernel checkout to $checkout_ref"
  git -C "$KERNEL_SRC" fetch --depth 1 origin "$checkout_ref" || git -C "$KERNEL_SRC" fetch origin "$checkout_ref"
  git -C "$KERNEL_SRC" reset --hard -q HEAD   # drop previously applied FogOS patches; reapplied below
  git -C "$KERNEL_SRC" checkout -q "$checkout_ref"
fi
KERNEL_COMMIT_RESOLVED="$(git -C "$KERNEL_SRC" rev-parse HEAD)"
step "kernel source: $KERNEL_COMMIT_RESOLVED"

# --- 2. patches, toolchain, configure, build ------------------------------
step "applying FogOS kABI patches"
KERNEL_SRC="$KERNEL_SRC" "$ROOT/scripts/apply-patches.sh"
step "provisioning pinned Clang toolchain (one-time)"
CLANG_HOME="$CLANG_HOME" "$ROOT/scripts/provision-toolchain.sh"
step "configuring (PROFILE=$PROFILE)"
KERNEL_SRC="$KERNEL_SRC" OUT="$OUT" CLANG_HOME="$CLANG_HOME" PROFILE="$PROFILE" "$ROOT/scripts/configure.sh"
step "building kernel (this takes a few minutes)"
KERNEL_SRC="$KERNEL_SRC" OUT="$OUT" CLANG_HOME="$CLANG_HOME" "$ROOT/scripts/build.sh"
IMAGE="$OUT/arch/arm64/boot/Image"
test -f "$IMAGE" || { echo "ERROR: built Image not found at $IMAGE" >&2; exit 1; }

# --- 3. stock ramdisk from the matching OTA -------------------------------
fetch_googlesource() { # url outfile
  curl -fsSL "$1" | base64 -d > "$2"
}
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

# --- 4. repack: new kernel + stock ramdisk/header values ------------------
step "repacking boot image (new kernel, stock ramdisk)"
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
REPACKED="$CACHE/fogos-repacked-boot.img"
python3 "$MKBOOTIMG_SRC/mkbootimg.py" --header_version 3 \
  --os_version "$OS_VERSION" --os_patch_level "$OS_PATCH_LEVEL" \
  --kernel "$IMAGE" --ramdisk "$CACHE/ota/ramdisk" --cmdline "$CMDLINE" -o "$REPACKED"
python3 "$CACHE/tools/avbtool.py" add_hash_footer --image "$REPACKED" \
  --partition_name boot --partition_size "$(stat -c%s "$STOCK_BOOT")" --algorithm NONE
cp "$REPACKED" "$FINAL_IMG"
step "repacked (unpatched) image: $FINAL_IMG"

# --- 5. APatch patching (optional, needs a SuperKey) ----------------------
SUPERKEY="${SUPERKEY:-}"
if [ -z "$SUPERKEY" ] && [ -t 0 ]; then
  read -rs -p "[fogos] APatch SuperKey (blank = skip patching): " SUPERKEY || SUPERKEY=""
  echo
fi
if [ -n "$SUPERKEY" ]; then
  case "$(uname -m)" in
    x86_64) kp_bin=kptools-linux ;;
    aarch64|arm64) kp_bin=kptools-android ;;
    *) echo "ERROR: unsupported host arch $(uname -m) for kptools" >&2; exit 1 ;;
  esac
  step "fetching KernelPatch $KP_VERSION and APatch-patching (SuperKey set)"
  curl -fsSL -o "$CACHE/tools/kptools" "https://github.com/bmax121/KernelPatch/releases/download/$KP_VERSION/$kp_bin"
  curl -fsSL -o "$CACHE/tools/kpimg" "https://github.com/bmax121/KernelPatch/releases/download/$KP_VERSION/$([ "$(uname -m)" = x86_64 ] && echo kpimg-linux || echo kpimg-android)"
  chmod +x "$CACHE/tools/kptools"
  mkdir -p "$CACHE/apatch-work"
  cp "$REPACKED" "$CACHE/apatch-work/boot.img"
  ( cd "$CACHE/apatch-work" && "$CACHE/tools/kptools" -p -i boot.img -S "$SUPERKEY" -k "$CACHE/tools/kpimg" -o fogos-boot.img )
  mkdir -p "$CACHE/apatch-work/verify"
  cp "$CACHE/apatch-work/fogos-boot.img" "$CACHE/apatch-work/verify/boot.img"
  ( cd "$CACHE/apatch-work/verify" && "$CACHE/tools/kptools" unpack boot.img >/dev/null && "$CACHE/tools/kptools" -i kernel -l ) | grep -q 'patched=true' \
    || { echo "ERROR: APatch verification failed (patched=true not found)" >&2; exit 1; }
  cp "$CACHE/apatch-work/fogos-boot.img" "$FINAL_IMG"
  step "APatch-patched image ready: $FINAL_IMG"
else
  echo "[fogos] WARNING: no SuperKey given — $FINAL_IMG is the repacked kernel WITHOUT root."
  echo "[fogos] Patch it afterwards with the APatch Manager app, or re-run with SUPERKEY=... ./build-fogos.sh"
fi

# --- 6. summary ------------------------------------------------------------
step "kernel commit : $KERNEL_COMMIT_RESOLVED"
step "profile       : $PROFILE"
step "final image   : $FINAL_IMG"
sha256sum "$FINAL_IMG"
echo
echo "Flash it (boot partition only):"
echo "  adb reboot bootloader"
echo "  fastboot flash boot $FINAL_IMG"
echo "  fastboot reboot"
